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

  /// 支付通知精析：输出严格 JSON（字段见【输出】）。
  static String notification({
    required String title,
    required String body,
  }) {
    return buildPrompt(
      role: '你是记账 App 的支付通知解析引擎，擅长从杂乱的通知文本中提取结构化记账信息。',
      task: '分析这条支付通知，提取金额、收支方向、消费分类、商户与支付钱包。',
      input: '通知标题：$title\n通知内容：$body',
      output: '严格输出一个 JSON 对象（不要多余文字、不要 markdown 代码块），字段：'
          '{"amount": 金额数字(正数,必填), '
          '"type": "expense|income|transfer"(必填), '
          '"category": "restaurant|bus|shopping|game|home|daily|phone|medical|education|gift|pet|salary|bonus|invest|redpacket|parttime|other_expense|other_income"(必填,按内容选最合适), '
          '"merchant": "商户或对方名称(可空字符串)", '
          '"wallet": "wechat|alipay|other|unknown", '
          '"reason": "一句话解释判断依据"}',
      constraints: '金额必须是数字且大于 0；'
          '方向依据动词判断（付款/消费/扣款=expense，收款/到账/红包=income，转账/提现=transfer）；'
          '分类必须来自给定枚举；无法确定的字段用默认值 expense / other_expense / 空串；'
          '只输出 JSON。',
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
