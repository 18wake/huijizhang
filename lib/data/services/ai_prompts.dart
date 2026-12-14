import 'ai_page_rules.dart';

/// AI 提示词通用模板（所有 AI 功能共用同一骨架）。
///
/// 模板骨架 v1：
///   【角色】你是……
///   【任务】……
///   【输入】……
///   【输出】……（严格 JSON / 仅 SVG 等）
///   【约束】……
///
/// 所有 AI 功能（通知精析、AI 图标）都必须通过 [buildPrompt] 生成提示词，
/// 新增 AI 功能时只需补一组 {role/task/input/output/constraints}，
/// 不要绕过模板直接拼字符串——保证口径统一、便于调优。
class AiPrompts {
  AiPrompts._();

  /// 通用骨架：把五个槽位拼成完整提示词。
  static String buildPrompt({
    required String role,
    required String task,
    required String input,
    required String output,
    required String constraints,
  }) {
    return '【角色】$role\n【任务】$task\n【输入】$input\n【输出】$output\n【约束】$constraints';
  }

  /// 支付页面精析：输出严格 JSON（字段见【输出】）。
  static String notification({
    required String title,
    required String body,
  }) {
    return buildPrompt(
      role: '你是记账 App 的支付信息解析引擎，擅长从支付页面文本中提取结构化记账信息。',
      task: '分析这段支付页面内容，提取金额、收支方向、消费分类、商户与支付钱包。',
      input: '来源：$title\n页面内容：$body',
      output: '严格输出一个 JSON 对象（不要多余文字、不要 markdown 代码块），字段：'
          '{"amount": 金额数字(正数,必填), '
          '"type": "expense|income|transfer"(必填), '
          '"category": "restaurant|bus|shopping|game|home|daily|phone|medical|education|gift|pet|salary|bonus|invest|redpacket|parttime|other_expense|other_income|transfer|repay|withdraw"(必填,按内容选最合适), '
          '"merchant": "商户或对方名称(可空字符串)", '
          '"wallet": "wechat|alipay|other|unknown", '
          '"reason": "一句话解释判断依据"}',
      constraints: '金额必须是数字且大于 0；'
          '方向依据动词判断（付款/消费/扣款=expense，收款/到账/红包=income，转账/提现=transfer）；'
          '分类必须来自给定枚举；无法确定的字段用默认值 expense / other_expense / 空串；'
          '只输出 JSON。',
    );
  }

  /// AI 智能匹配（无障碍自动记账内）：本地规则置信度不足时才调用，
  /// 直接把无障碍节点文本发给模型，输出带置信度的严格 JSON。
  ///
  /// 注意：本链路**不涉及截图与 OCR**。截图识别是另一个独立功能
  /// （见 [screenshotBill]）。
  static String smartMatch({
    required String title,
    required String pageText,
    required String local,
    required double localConfidence,
    String? pageType,
    bool fromNotification = false,
    List<String> categories = const [],
    List<String> wallets = const [],
  }) {
    return buildPrompt(
      role: '你是汇记账的辅助账单解析器，使用本 App 的分类、钱包和保守记账策略。',
      task: '结合支付页面与本地初步解析结果，判断金额、收支方向、消费分类、商户是否需要修正，'
          '并给出你对本次判断的置信度。',
      input: '来源：$title\n'
          "${fromNotification ? '支付通知文本' : '无障碍页面文本'}：$pageText\n"
          '本地初步结果：$local\n'
          '本地置信度：${localConfidence.toStringAsFixed(2)}\n'
          '本地页面类型：${pageType ?? 'unknown'}\n'
          '可选分类：${categories.join(', ')}\n可选账户：${wallets.join(', ')}\n'
          '汇记账业务场景：\n${AiPageRules.context(title, pageText, pageType)}',
      output: '严格输出一个 JSON 对象（不要多余文字、不要 markdown 代码块），字段：'
          '{"should_record": 是否为已完成且可记账交易的布尔值, '
          '"status": "success|pending|failed|cancelled|unknown", '
          '"amount": 金额数字(记账时为正数，不记账时可为null), '
          '"type": "expense|income|transfer"(必填), '
          '"category": "可选分类中等号前的键"(必填), '
          '"merchant": "商户或对方名称(可空字符串)", '
          '"wallet": "可选账户原名或unknown", '
          '"confidence": 0到1之间的数字(必填), '
          '"amount_evidence": "页面金额原文短句，未改金额可为空", '
          '"type_evidence": "页面方向原文短句，未改方向可为空", '
          '"reason": "一句话解释判断依据"}',
      constraints: '本地结果已比较可信时不要改动，只修正明显有误的字段；'
          '金额必须是数字且大于 0，若无法确认金额请直接沿用本地金额并把 confidence 设为低于 0.5；'
          '严禁把金额改成与本地结果相差超过一半的数值；'
          '分类优先使用可选分类中的键，无法确定时沿用本地分类；'
          'confidence 反映你对「本次整体判断」的把握，信息不足时必须低于 0.5；'
          '${AiPageRules.guidance}'
          '只输出 JSON。',
    );
  }

  /// 截图 AI 识别记账（独立功能，需 OCR/视觉能力）：
  /// 输入一张支付截图，模型同时给出识别出的文字与结构化账单。
  static String screenshotBill() {
    return buildPrompt(
      role: '你是记账 App 的截图识别引擎，能读出支付截图里的文字并整理成账单。',
      task: '先识别截图中的文字，再提取金额、收支方向、消费分类与商户，并给出置信度。',
      input: '输入为一张支付 / 收款 / 转账结果截图。',
      output: '严格输出一个 JSON 对象（不要多余文字、不要 markdown 代码块），字段：'
          '{"amount": 金额数字(正数,必填), '
          '"type": "expense|income|transfer"(必填), '
          '"category": "restaurant|bus|shopping|game|home|daily|phone|medical|education|gift|pet|salary|bonus|invest|redpacket|parttime|other_expense|other_income|transfer|repay|withdraw"(必填), '
          '"merchant": "商户或对方名称(可空字符串)", '
          '"ocrText": "截图中识别到的关键文字(可空字符串)", '
          '"confidence": 0到1之间的数字(必填), '
          '"reason": "一句话解释判断依据"}',
      constraints: '金额必须是数字且大于 0；截图模糊或金额无法确定时把 confidence 设为低于 0.5；'
          '方向依据动词判断；分类必须来自给定枚举，无法确定时用 other_expense / other_income；'
          'ocrText 只保留与交易有关的文字，不要复述界面广告；只输出 JSON。',
    );
  }

  /// 截图文字已由用户手动录入时的解析（无视觉模型时的兜底）。
  static String screenshotBillFromText(String text) {
    return buildPrompt(
      role: '你是记账 App 的账单解析引擎，从支付截图的文字记录中提取结构化账单。',
      task: '把这段截图文字整理成金额、收支方向、消费分类与商户，并给出置信度。',
      input: '截图文字：$text',
      output: '严格输出一个 JSON 对象（不要多余文字、不要 markdown 代码块），字段：'
          '{"amount": 金额数字(正数,必填), '
          '"type": "expense|income|transfer"(必填), '
          '"category": "restaurant|bus|shopping|game|home|daily|phone|medical|education|gift|pet|salary|bonus|invest|redpacket|parttime|other_expense|other_income|transfer|repay|withdraw"(必填), '
          '"merchant": "商户或对方名称(可空字符串)", '
          '"ocrText": "原文摘录", '
          '"confidence": 0到1之间的数字(必填), '
          '"reason": "一句话解释判断依据"}',
      constraints: '金额必须是数字且大于 0；信息不足时 confidence 低于 0.5；'
          '分类必须来自给定枚举；只输出 JSON。',
    );
  }

  /// AI 图标生成：输出仅 SVG 源码。
  static String icon({required String description}) {
    return buildPrompt(
      role: '你是扁平风 App 图标设计师，输出干净、现代、可缩放的 SVG 图标。',
      task: '根据用户描述画一个记账 App 用的小图标。',
      input: '图标描述：$description',
      output: '只输出一段完整 SVG 源码（不要 markdown 代码块、不要解释文字），'
          '格式：<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">…</svg>',
      constraints: 'viewBox 固定 0 0 64 64；透明背景；扁平风、圆角、色块清晰，'
          '颜色不超过 4 种，主体颜色要鲜明（如 #2E7D6B、#F5A524、#D3455B、#2F6BFF）；'
          '在 22px 小尺寸下仍可辨认；只用 <path> <circle> <rect> <g> 等基本元素；'
          '严禁文字与外链图片。',
    );
  }

  /// 从模型回复里抠出正文（去掉可能的 markdown 代码块包装）。
  static String stripFences(String text) {
    var t = text.trim();
    t = t.replaceAll(RegExp(r'```[a-zA-Z]*'), '').trim();
    return t;
  }
}
