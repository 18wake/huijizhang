import '../../core/constants/categories.dart';
import 'record_rules.dart';

/// 自动记账候选：从一条支付类通知解析出的账单草稿。
class AutoRecordCandidate {
  const AutoRecordCandidate({
    required this.amount,
    required this.type,
    required this.categoryKey,
    required this.merchant,
    required this.source,
    required this.time,
    required this.raw,
    this.needsConfirm = false,
    this.aiWalletHint,
    this.pageKind = PageKind.unknown,
    this.status = TxStatus.unknown,
    this.originalAmount,
    this.discountAmount,
    this.assetHint = '',
    this.tailDigits = '',
    this.cleanRemark = '',
    this.reimburseStatus = 0,
    this.billMark = '',
  });

  /// 金额（正数）。
  final double amount;

  /// 类型：TxType.expense / TxType.income / TxType.transfer。
  final int type;

  /// 分类 key（AppCategories 中的 key，如 restaurant）。
  final String categoryKey;

  /// 商户/对方名称，可能为空。
  final String merchant;

  /// 来源标签（微信支付/支付宝/银行通知…）。
  final String source;

  /// 通知时间（作为账单时间）。
  final DateTime time;

  /// 原始通知文本（title + body），供排查。
  final String raw;

  /// 方向为推测（默认支出）时为 true。首次直接入账不再显示「待确认」标记，
  /// 重复确认改由悬浮窗弹窗完成（见 NotificationListener / AutoRecordOverlay）。
  final bool needsConfirm;

  /// AI 增强给的支付钱包提示（wechat/alipay/other/unknown），可空。
  /// 仅在 AI 精析成功时由 AiService 设置，钱包最终以提示映射优先。
  final String? aiWalletHint;

  /// 页面类别（支付成功 / 账单详情 / 待确认）。
  final PageKind pageKind;

  /// 交易状态（成功 / 退款 / 失败 / 处理中）。
  final TxStatus status;

  /// 优惠前金额、优惠金额（用于「实付 = 原价 − 优惠」修正）。
  final double? originalAmount;
  final double? discountAmount;

  /// 账户线索与卡尾号（钱包匹配用）。
  final String assetHint;
  final String tailDigits;

  /// 清洗后的备注（过滤广告尾块与导航词）。
  final String cleanRemark;

  /// 0 不可报销 / 1 可报销。
  final int reimburseStatus;

  /// 去重标记：金额 + 方向 + 来源 + 分钟级时间。
  final String billMark;

  /// 生成修正副本（AI 智能匹配用）：未指定的字段全部沿用原值，
  /// 保证页面类别、账户线索、报销标记、去重标记等不因 AI 修正而丢失。
  AutoRecordCandidate copyWith({
    double? amount,
    int? type,
    String? categoryKey,
    String? merchant,
    String? source,
    DateTime? time,
    String? raw,
    bool? needsConfirm,
    String? aiWalletHint,
    PageKind? pageKind,
    TxStatus? status,
    double? originalAmount,
    double? discountAmount,
    String? assetHint,
    String? tailDigits,
    String? cleanRemark,
    int? reimburseStatus,
    String? billMark,
  }) =>
      AutoRecordCandidate(
        amount: amount ?? this.amount,
        type: type ?? this.type,
        categoryKey: categoryKey ?? this.categoryKey,
        merchant: merchant ?? this.merchant,
        source: source ?? this.source,
        time: time ?? this.time,
        raw: raw ?? this.raw,
        needsConfirm: needsConfirm ?? this.needsConfirm,
        aiWalletHint: aiWalletHint ?? this.aiWalletHint,
        pageKind: pageKind ?? this.pageKind,
        status: status ?? this.status,
        originalAmount: originalAmount ?? this.originalAmount,
        discountAmount: discountAmount ?? this.discountAmount,
        assetHint: assetHint ?? this.assetHint,
        tailDigits: tailDigits ?? this.tailDigits,
        cleanRemark: cleanRemark ?? this.cleanRemark,
        reimburseStatus: reimburseStatus ?? this.reimburseStatus,
        billMark: billMark ?? this.billMark,
      );

  /// 账单备注：「来源·商户」。
  String get note {
    final parts = <String>[
      if (source.isNotEmpty) source,
      if (merchant.isNotEmpty) merchant,
    ];
    return parts.isEmpty ? '自动记账' : parts.join('·');
  }
}

/// 支付通知解析器（纯静态逻辑，便于 flutter test 覆盖）。
///
/// 尽量记录：金额无法确定时返回 null（跳过并记日志）；
/// 方向无法确定时默认记为支出并标「待确认」，不轻易丢掉一条支付通知。
class NotificationParser {
  /// 来源包名 → 展示标签（0.6.0：支付软件名一律进备注）。
  static const Map<String, String> sourceLabels = {
    'com.tencent.mm': '微信支付',
    'com.eg.android.AlipayGphone': '支付宝',
    'com.tencent.mobileqq': 'QQ钱包',
    'com.unionpay': '云闪付',
    'com.sankuai.meituan': '美团',
    'com.sankuai.meituan.takeoutnew': '美团外卖',
    'com.xunmeng.pinduoduo': '拼多多',
    'com.jingdong.app.mall': '京东',
    'com.taobao.taobao': '淘宝',
    'com.ss.android.ugc.aweme': '抖音',
    'me.ele': '饿了么',
    'cn.gov.pbc.dcep': '数字人民币',
  };

  /// 营销/推销广告词（0.6.0）：命中且无「交易完成」语义时跳过，不入账。
  /// 与 Kotlin 端 NotificationListener.AD_KEYWORDS 保持同源。
  static const List<String> adKeywords = [
    '免费领取', '点击领取', '立即领取', '点击进入', '点击查看', '查看详情',
    '秒杀', '抢购', '限时', '特惠', '立减', '可省', '折扣', '优惠券', '代金券',
    '满减', '红包封面', '抽奖', '中奖', '恭喜', '砍价', '拼团', '邀请有礼',
    '新人', '福利', '专场', '直播间', '预售', '定金', '开抢', '上新', '补货',
    '积分兑换', '话费券', '体验课', '贷款', '借款', '额度', '提额', '0元购',
    '免费试用', '开通会员', '续费提醒', '下载', '安装', '打开App',
    '扫码领取', // 「扫码」收窄（问题⑥：扫码支付0.01 曾被误过滤）
    '关注', '报名', '广告', '推广',
  ];

  /// 未发生的交易提醒（待支付 / 还款提醒 …）：不是真实账单，不入账。
  static const List<String> pendingKeywords = [
    '待支付',
    '待付款',
    '未支付',
    '未付款',
    '去支付',
    '立即支付',
    '支付提醒',
    '付款提醒',
    '待还款',
    '还款提醒',
    '账单提醒',
    '逾期提醒',
    '应还',
    '最后还款日',
  ];

  /// 交易完成语义：出现即认为是真实账单，广告/提醒词不再拦截。
  static const List<String> paymentDoneKeywords = [
    '成功',
    '已支付',
    '已付款',
    '已扣',
    '已收',
    '已还',
    '已退',
    '已充',
    '已缴',
    '到账',
    '已存',
    '已转',
  ];

  /// 是否应跳过该通知；返回跳过原因，不跳过返回 null。
  static String? skipReason(String text) {
    if (paymentDoneKeywords.any(text.contains)) return null;
    if (pendingKeywords.any(text.contains)) return '待支付/还款提醒（未发生交易）';
    if (adKeywords.any(text.contains)) return '广告/推销通知';
    return null;
  }

  /// 紧邻语义关键词的金额（优先）：关键词后 12 个非数字字符内的数字。
  /// 数字后须接单位/标点/空白/结尾，避免把「尾号1234」当金额。
  static final RegExp _amountNearKeyword = RegExp(
    r'(?:成功付款|付款成功|已付款|成功支付|支付成功|成功收款|收款成功|已收款|免密支付|代扣|扣费|代付|结息|入账|退回|返现|转出|转入|存入|支出|收入|消费|转账|退款|充值|缴费|扣款|到账|提现|还款|付款|收款)'
    r'[^0-9]{0,12}?[¥￥]?\s*(\d+(?:,\d{3})*(?:\.\d{1,2})?)(?:元|[，,。；;！!？?\s]|$)',
  );

  /// 兜底：¥30.00（支持千分位 ¥1,234.56）。
  static final RegExp _yenAmount =
      RegExp(r'[¥￥]\s*(\d+(?:,\d{3})*(?:\.\d{1,2})?)');

  /// 兜底：30.00元（支持千分位 1,234.56元）。
  static final RegExp _yuanAmount =
      RegExp(r'(\d+(?:,\d{3})*(?:\.\d{1,2})?)\s*元');

  /// 视为余额等干扰数字的前缀词（命中则跳过该数字）。
  static const List<String> _amountExclusions = ['余额', '结余', '剩余', '可用'];

  /// 干扰词须紧贴数字（中间至多 2 个分隔符），避免误伤
  /// 「可用余额支付30元」这类真金额（其前一词是「支付」）。
  static final RegExp _balanceAdjacent =
      RegExp('(?:${_amountExclusions.join('|')})[\\s:：¥￥,.，。]{0,2}\$');

  static const List<String> _incomeKeywords = [
    '成功收款',
    '收款成功',
    '已收款',
    '收款',
    '收入',
    '到账',
    '存入',
    '转入',
    '退款',
    '红包',
    '收益',
    '利息',
    '结息',
    '入账',
    '退回',
    '返现',
    '打款',
    '汇入',
  ];
  static const List<String> _expenseKeywords = [
    '成功付款',
    '付款成功',
    '已付款',
    '成功支付',
    '支付成功',
    '支出',
    '消费',
    '转出',
    '扣款',
    '缴费',
    '充值',
    '付款',
    '免密支付',
    '代扣',
    '扣费',
    '代付',
    '代缴',
  ];
  static const List<String> _transferKeywords = ['转账', '提现', '还款'];

  /// 支出分类关键词（顺序即优先级，命中第一个为准）。
  static const Map<String, List<String>> _expenseCategoryKeywords = {
    'restaurant': [
      '餐',
      '饭',
      '食',
      '咖啡',
      '奶茶',
      '外卖',
      '美团',
      '饿了么',
      '肯德基',
      '麦当劳',
      '星巴克',
      '小吃',
      '餐厅',
      '食堂',
      '火锅',
      '烧烤',
      '蛋糕',
      '烘焙',
      '早餐',
      '午餐',
      '晚餐',
      '夜宵'
    ],
    'bus': [
      '地铁',
      '公交',
      '交通',
      '打车',
      '滴滴',
      '出行',
      '加油',
      '停车',
      '火车',
      '高铁',
      '机票',
      '航空',
      '12306',
      '高速',
      '客运'
    ],
    'shopping': [
      '商场',
      '超市',
      '淘宝',
      '天猫',
      '京东',
      '拼多多',
      '购物',
      '商城',
      '服装',
      '鞋',
      '数码',
      '电器',
      '唯品会',
      '亚马逊',
      '专卖'
    ],
    'game': [
      '电影',
      '游戏',
      '娱乐',
      'KTV',
      '健身',
      '运动',
      '旅游',
      '门票',
      '演出',
      '音乐',
      '会员',
      '视频',
      '网吧'
    ],
    'home': ['房租', '水费', '电费', '燃气', '物业', '宽带', '家政', '家具', '装修', '采暖'],
    'medical': ['医院', '药', '诊所', '体检', '口腔', '眼科', '医疗', '挂号'],
    'education': ['书店', '学费', '培训', '课程', '教育', '图书', '文具', '考试'],
    'phone': ['话费', '流量', '移动', '联通', '电信', '通讯'],
    'daily': ['日用', '百货', '洗衣', '理发', '快递', '便利', '零食', '母婴', '宠物'],
    'gift': ['红包', '份子', '礼金', '礼物', '人情'],
  };

  /// 收入分类关键词。
  static const Map<String, List<String>> _incomeCategoryKeywords = {
    'salary': ['工资', '薪资', '月薪', '薪酬'],
    'bonus': ['奖金', '年终奖', '绩效', '提成'],
    'invest': ['收益', '利息', '理财', '分红', '基金', '股票', '收益'],
    'redpacket': ['红包'],
    'parttime': ['兼职', '稿费', '劳务', '外快', '稿酬'],
  };

  /// 商户/对方名称提取模式。
  static final List<RegExp> _merchantPatterns = [
    RegExp(r'收款方[:：]?\s*([^\s,，。；;、!！?？]{2,20})'),
    RegExp(r'商户[:：]?\s*([^\s,，。；;、!！?？]{2,20})'),
    RegExp(r'付款给\s*([^\s,，。；;、!！?？]{2,20})'),
    RegExp(r'给\s*([^\s,，。；;、!！?？]{2,20})\s*付款'),
    RegExp(r'向\s*([^\s,，。；;、!！?？]{2,20})\s*(?:转账|付款)'),
  ];

  /// 解析一条通知；无法确定金额时返回 null（跳过并记日志）。
  /// 方向无法确定时默认记为支出并标「待确认」（尽量记录）。
  static AutoRecordCandidate? parse({
    required String packageName,
    required String title,
    required String body,
    required DateTime time,
    String? pageType,
  }) {
    final text = ('$title\n$body').trim();
    if (text.isEmpty) return null;

    // 广告 / 待支付提醒不入账（0.6.0）。
    if (skipReason(text) != null) return null;

    // 通用规则层：页面类别、交易状态、金额候选打分、账户与备注清洗。
    final insight = RecordRules.analyze(text, pageType: pageType);
    // 非成功页（待确认 / 处理中 / 失败 / 取消）不产生账单。
    if (insight.pageKind == PageKind.pending ||
        insight.status == TxStatus.failed ||
        insight.status == TxStatus.processing ||
        insight.status == TxStatus.cancelled) {
      return null;
    }

    // 自研打分优先，取不到时回退原有三条正则，保持「宁可不记不误记」。
    final amount = RecordRules.effectiveAmount(insight) ?? _extractAmount(text);
    if (amount == null || amount <= 0) return null;

    final detected = insight.directionHint ?? _detectType(text);
    // 尽量记录：方向不明不再整条丢弃，默认支出并标「待确认」。
    final type = detected ?? TxType.expense;
    final needsConfirm = detected == null;

    final categoryKey = _guessCategory(insight.clean, type);
    final merchant = _extractMerchant(insight.clean);
    final source = sourceLabels[packageName] ?? _fallbackSource(title);

    return AutoRecordCandidate(
      amount: amount,
      type: type,
      categoryKey: categoryKey,
      merchant: merchant,
      source: source,
      time: time,
      raw: text,
      needsConfirm: needsConfirm,
      pageKind: insight.pageKind,
      status: insight.status,
      originalAmount: insight.originalAmount,
      discountAmount: insight.discountAmount,
      assetHint: insight.assetHint,
      tailDigits: insight.tailDigits,
      cleanRemark: insight.remark,
      reimburseStatus: insight.reimburseStatus,
      billMark: _billMark(amount, type, source, time),
    );
  }

  /// 去重标记：方向 + 金额 + 来源 + 分钟级时间（第一道去重）。
  static String _billMark(
      double amount, int type, String source, DateTime time) {
    final minute = time.millisecondsSinceEpoch ~/ 60000;
    return '$type|${amount.toStringAsFixed(2)}|$source|$minute';
  }

  /// 金额提取：优先取语义关键词紧邻的数字，其次 ¥ 形式，最后「N元」形式。
  /// 跳过「余额/结余/剩余/可用」后的数字，也不从数字中间起跳（宁可不记不误记）。
  static double? _extractAmount(String text) {
    final digitEdge = RegExp(r'[\d.]');
    for (final pattern in <RegExp>[
      _amountNearKeyword,
      _yenAmount,
      _yuanAmount,
    ]) {
      for (final m in pattern.allMatches(text)) {
        // group(1) 在整个匹配中的偏移（前缀里无数字，indexOf 即准）。
        final g1 = m.group(1)!;
        final start = m.start + m.group(0)!.indexOf(g1);
        // 不从数字中间起跳（如「余额123.45」中的 23.45）。
        if (start > 0 && digitEdge.hasMatch(text[start - 1])) continue;
        // 数字前紧邻「余额/结余/剩余/可用」视为干扰数字（如「余额123.45」）；
        // 仅在排除词紧贴数字时跳过，「可用余额支付30元」的 30 照常记录。
        final head = text.substring(0, start);
        if (_balanceAdjacent.hasMatch(head)) continue;
        // 千分位逗号去掉再解析（¥1,234.56 → 1234.56）。
        final v = double.tryParse(m.group(1)!.replaceAll(',', ''));
        if (v != null && v > 0) return v;
      }
    }
    return null;
  }

  /// 方向判定：比较三类关键词最早出现位置，最早者胜；都没有则无法判定。
  static int? _detectType(String text) {
    final incomeIdx = _earliestIndex(text, _incomeKeywords);
    final expenseIdx = _earliestIndex(text, _expenseKeywords);
    final transferIdx = _earliestIndex(text, _transferKeywords);

    if (incomeIdx == null && expenseIdx == null && transferIdx == null) {
      return null;
    }
    if (expenseIdx != null &&
        (incomeIdx == null || expenseIdx <= incomeIdx) &&
        (transferIdx == null || expenseIdx <= transferIdx)) {
      return TxType.expense;
    }
    if (incomeIdx != null &&
        (expenseIdx == null || incomeIdx < expenseIdx) &&
        (transferIdx == null || incomeIdx <= transferIdx)) {
      return TxType.income;
    }
    return TxType.transfer;
  }

  static int? _earliestIndex(String text, List<String> keywords) {
    int? best;
    for (final k in keywords) {
      final i = text.indexOf(k);
      if (i >= 0 && (best == null || i < best)) best = i;
    }
    return best;
  }

  /// 自定义分类名索引（type → [(key, name)]），由 CustomCategories 启动时注入。
  /// 让「打车」「宠物」这类用户自建分类也能被自动记账命中。
  static final Map<int, List<(String, String)>> customCategoryNames =
      <int, List<(String, String)>>{};

  /// 分类猜测：自定义分类名优先（长名先匹配），再按内置关键词表顺序。
  static String _guessCategory(String text, int type) {
    if (type == TxType.transfer) {
      if (text.contains('提现')) return 'withdraw';
      if (text.contains('还款')) return 'repay';
      return 'transfer';
    }
    final customs = customCategoryNames[type];
    if (customs != null && customs.isNotEmpty) {
      // ① 精确包含：长名优先，避免短名抢走长名。
      final sorted = List<(String, String)>.from(customs)
        ..sort((a, b) => b.$2.length.compareTo(a.$2.length));
      for (final entry in sorted) {
        if (entry.$2.length >= 2 && text.contains(entry.$2)) return entry.$1;
      }
      // ② 相似度兜底：文本有错字或简写时仍能命中自建分类。
      final index = <String, String>{
        for (final entry in customs) entry.$1: entry.$2,
      };
      final similar = TextSimilarity.bestMatch(index, text, threshold: 0.6);
      if (similar != null) return similar.key;
    }
    final table = type == TxType.income
        ? _incomeCategoryKeywords
        : _expenseCategoryKeywords;
    for (final entry in table.entries) {
      for (final kw in entry.value) {
        if (text.contains(kw)) return entry.key;
      }
    }
    return type == TxType.income ? 'other_income' : 'other_expense';
  }

  /// 商户/对方名称提取。
  static String _extractMerchant(String text) {
    for (final p in _merchantPatterns) {
      final m = p.firstMatch(text);
      if (m != null) {
        final v = m.group(1)!.trim();
        if (v.length >= 2) return v;
      }
    }
    return '';
  }

  /// 无包名映射时的来源标签：优先识别银行名，其次取标题（去掉常见前后缀）。
  /// 保证非空——支付软件/来源一律进备注（0.6.0）。
  static String _fallbackSource(String title) {
    var t = title.trim();
    for (final s in ['【', '】', '[', ']']) {
      t = t.replaceAll(s, '');
    }
    final bank = RegExp(
      '((?:工商|建设|农业|中国|招商|交通|邮储|浦发|中信|光大|民生|兴业|平安|广发|华夏|北京|上海)银行)',
    ).firstMatch(t);
    if (bank != null) return bank.group(1)!;
    if (t.isEmpty) return '支付通知';
    return t.length > 8 ? t.substring(0, 8) : t;
  }
}
