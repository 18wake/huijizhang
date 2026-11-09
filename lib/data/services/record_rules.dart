import '../../core/constants/categories.dart';

/// 页面类别：只区分「该不该记账」，不还原任何第三方页面枚举。
enum PageKind {
  /// 明确的支付/收款/转账成功页。
  success,

  /// 账单详情页（可作为兜底，但需更严格的金额证据）。
  detail,

  /// 待确认 / 未完成 / 处理中页面，一律不记账。
  pending,

  unknown,
}

/// 交易状态：把「成功 / 退款 / 失败 / 处理中」与金额、方向解耦。
enum TxStatus {
  success,
  refunded,
  partialRefund,
  failed,
  processing,
  cancelled,
  unknown,
}

/// 金额候选的语义角色。
enum AmountRole { paid, original, discount, refund, unrelated }

/// 一个金额候选及其可信度。
class AmountCandidate {
  const AmountCandidate({
    required this.value,
    required this.score,
    required this.role,
    required this.start,
    required this.context,
  });

  final double value;
  final int score;
  final AmountRole role;
  final int start;
  final String context;
}

/// 通用规则分析结果（纯数据，便于单测）。
class RecordInsight {
  const RecordInsight({
    required this.clean,
    required this.pageKind,
    required this.status,
    required this.candidates,
    required this.paidAmount,
    required this.originalAmount,
    required this.discountAmount,
    required this.assetHint,
    required this.tailDigits,
    required this.remark,
    required this.reimburseStatus,
    required this.directionHint,
  });

  /// 归一后的文本（全角空格/负号/币种符号统一）。
  final String clean;

  final PageKind pageKind;
  final TxStatus status;

  /// 全部金额候选（诊断用，含被排除的）。
  final List<AmountCandidate> candidates;

  /// 语义上最可信的成交金额。
  final double? paidAmount;

  /// 优惠前金额（若存在明确原价/标价）。
  final double? originalAmount;

  /// 优惠金额（若存在）。
  final double? discountAmount;

  /// 付款/收款账户线索（零钱、余额宝、花呗、银行卡…）。
  final String assetHint;

  /// 银行卡尾号（4 位）。
  final String tailDigits;

  /// 清洗后的备注文本。
  final String remark;

  /// 0 不可报销 / 1 可报销。
  final int reimburseStatus;

  /// 方向提示：0 支出 / 1 收入 / 2 转账 / null 未判定。
  final int? directionHint;
}

/// 自研通用记账规则层。
///
/// 设计原则：不依赖「一长串场景正则」，而是扫描全部数字后按**上下文语义打分**
/// 选出最可信的成交金额；页面、状态、账户、备注各自独立成层，互不耦合。
/// 所有关键词均为通用中文支付语义词，可独立维护。
class RecordRules {
  RecordRules._();

  // ───────────────────────── 文本归一 ─────────────────────────

  static const Map<String, String> _normalizeMap = <String, String>{
    '\u3000': ' ', // 全角空格
    '−': '-',
    '–': '-',
    '﹣': '-',
    '－': '-',
    '￥': '¥',
    '，': ',',
    '：': ':',
  };

  /// 归一：全角空格、各类负号、货币符号、常见分隔符。
  static String normalize(String text) {
    var s = text;
    for (final entry in _normalizeMap.entries) {
      s = s.replaceAll(entry.key, entry.value);
    }
    // 连续空白压成单空格，保留换行作为行边界
    return s.replaceAll(RegExp(r'[ \t]{2,}'), ' ').trim();
  }

  // ───────────────────────── 页面 / 状态 ─────────────────────────

  static const List<String> _pendingWords = <String>[
    '待支付', '待付款', '未支付', '支付未完成', '支付结果确认中',
    '等待对方确认收货', '等待确认收货', '处理中', '交易失败', '已取消',
    '订单已取消', '请收款', '待你收款', '正在等待银行返回结果',
    '运营商处理中', '预约转账', '待确认收款',
  ];

  static const List<String> _detailWords = <String>[
    '账单详情', '交易详情', '订单详情', '转账详情', '收款详情',
    '交易快照', '余额明细详情', '云闪付交易详情', '银联交易详情',
  ];

  static const List<String> _successWords = <String>[
    '支付成功', '付款成功', '已付款', '成功付款', '收款成功', '已收款',
    '转账成功', '提现成功', '充值成功', '还款成功', '交易成功',
    '代付成功', '免密支付成功', '自动扣款成功', '极速支付成功',
    '入账成功', '已到账', '转入成功', '转出成功', '买单成功',
  ];

  /// 页面分类：优先用已识别的 pageType 字符串，其次看页面文本。
  static PageKind classifyPage(String clean, {String? pageType}) {
    final pt = (pageType ?? '').toLowerCase();
    if (pt.contains('waiting') || pt.contains('pending') ||
        pt.contains('password') || pt.contains('confirm')) {
      return PageKind.pending;
    }
    if (_pendingWords.any(clean.contains)) return PageKind.pending;
    if (pt.contains('detail') || _detailWords.any(clean.contains)) {
      return PageKind.detail;
    }
    if (pt.contains('success') || _successWords.any(clean.contains) ||
        pt.contains('pay') || pt.contains('transfer')) {
      return PageKind.success;
    }
    return PageKind.unknown;
  }

  /// 交易状态：退款优先于成功（「已退款」里也含「支付」语义）。
  static TxStatus detectStatus(String clean) {
    if (clean.contains('部分退款')) return TxStatus.partialRefund;
    if (clean.contains('已退款') || clean.contains('退款成功') ||
        clean.contains('已全额退款') || clean.contains('退回')) {
      return TxStatus.refunded;
    }
    if (clean.contains('交易失败') || clean.contains('支付失败') ||
        clean.contains('支付未完成')) {
      return TxStatus.failed;
    }
    if (clean.contains('已取消') || clean.contains('订单已取消')) {
      return TxStatus.cancelled;
    }
    if (clean.contains('处理中') || clean.contains('确认中') ||
        clean.contains('正在等待') || clean.contains('运营商处理中')) {
      return TxStatus.processing;
    }
    if (_successWords.any(clean.contains)) return TxStatus.success;
    return TxStatus.unknown;
  }

  // ───────────────────────── 金额候选打分 ─────────────────────────

  /// 通用数字（含千分位、¥、元、负号）。
  static final RegExp _number = RegExp(
    r'([+\-]?)\s*(¥)?\s*(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)\s*(元)?',
  );

  /// 紧贴数字前的排除词（中间仅 0~2 个分隔符）。
  static final RegExp _tightExclusion = RegExp(
    r'(?:余额|结余|剩余|可用|尾号|卡号|编号|单号|积分|京豆|件|笔|共)[^\d]{0,2}$',
  );

  static const List<String> _paidWords = <String>[
    '实付', '实际支付', '付款金额', '支付金额', '成交金额', '应付',
  ];
  static const List<String> _strongWords = <String>[
    '支付成功', '付款成功', '成功付款', '已付款', '成功支付', '收款成功',
    '已收款', '支出', '消费', '扣款', '人民币', '转账', '收款', '付款',
    '支付', '金额', '提现', '还款', '充值', '入账', '到账', '退款',
  ];
  static const List<String> _discountWords = <String>[
    '优惠', '立减', '抵扣', '已省', '共省', '券后', '专享', '福利金',
  ];
  static const List<String> _originalWords = <String>[
    '原价', '标价', '订单金额', '商品金额', '应付金额',
  ];
  static const List<String> _countWords = <String>[
    '共', '件', '笔', '积分', '京豆', '订单', '编号', '单号',
    '时间', '日期', '月', '日',
  ];
  static const List<String> _timeSuffix = <String>[
    '月', '日', '时', '分', '秒', ':', '%', '张', '个',
  ];

  static List<AmountCandidate> amountCandidates(String clean) {
    final out = <AmountCandidate>[];
    for (final m in _number.allMatches(clean)) {
      final raw = m.group(3)!;
      final value = double.tryParse(raw.replaceAll(',', ''));
      if (value == null || value <= 0) continue;

      final start = m.start;
      final end = m.end;
      final prefix = clean.substring(start > 10 ? start - 10 : 0, start);
      final tight = clean.substring(start > 3 ? start - 3 : 0, start);
      final suffix = clean.substring(end, end + 2 > clean.length ? clean.length : end + 2);
      final ctx = '$prefix【$raw】$suffix';

      // 时间 / 计数后缀（14:30、10月16日、共3件）不做金额
      if (_timeSuffix.any(suffix.startsWith)) {
        out.add(AmountCandidate(value: value, score: -100,
            role: AmountRole.unrelated, start: start, context: ctx));
        continue;
      }
      // 「余额123.45」「尾号1234」紧贴排除（保留「可用余额支付30元」）
      if (_tightExclusion.hasMatch(tight)) {
        out.add(AmountCandidate(value: value, score: -100,
            role: AmountRole.unrelated, start: start, context: ctx));
        continue;
      }
      // 不从数字中间起跳
      if (start > 0 && RegExp(r'[\d.]').hasMatch(clean[start - 1])) continue;

      var score = 0;
      var role = AmountRole.paid;

      if (_paidWords.any(prefix.contains)) {
        score += 90;
      } else if (_originalWords.any(prefix.contains)) {
        score += 40;
        role = AmountRole.original;
      } else if (_discountWords.any(prefix.contains)) {
        score -= 60;
        role = AmountRole.discount;
      } else if (_strongWords.any(prefix.contains)) {
        score += 55;
      } else if (_countWords.any(prefix.contains)) {
        score -= 30;
      }

      if (clean.contains('已退款') || clean.contains('退款') ||
          clean.contains('已退回')) {
        role = AmountRole.refund;
      }
      if (m.group(2) != null) score += 12; // ¥
      if (m.group(4) != null) score += 12; // 元
      if (raw.contains('.')) score += 6; // 有小数更像金额
      if (!raw.contains('.') && m.group(2) == null && m.group(4) == null) {
        score -= 25; // 纯整数无单位可能是编号
      }
      if (score < 0 && role != AmountRole.discount) score = 0;

      out.add(AmountCandidate(value: value, score: score, role: role,
          start: start, context: ctx));
    }
    return out;
  }

  /// 打分选优：只在「成交」角色里取最高分，>0 才算有效。
  static double? bestPaid(List<AmountCandidate> candidates) {
    AmountCandidate? best;
    for (final c in candidates) {
      if (c.role != AmountRole.paid) continue;
      if (best == null || c.score > best.score) best = c;
    }
    return best != null && best.score > 0 ? best.value : null;
  }

  static double? _bestRole(List<AmountCandidate> candidates, AmountRole role) {
    AmountCandidate? best;
    for (final c in candidates) {
      if (c.role != role) continue;
      if (best == null || c.score > best.score) best = c;
    }
    return best?.value;
  }

  // ───────────────────────── 字段提取 ─────────────────────────

  static const List<String> _assetLabels = <String>[
    '付款账号:', '收款账号:', '到账账户:', '到账银行卡:', '提现银行:',
    '从哪转出:', '转入到:', '付款方式:', '支付方式:',
  ];

  static String extractAssetHint(String clean) {
    for (final label in _assetLabels) {
      final i = clean.indexOf(label);
      if (i < 0) continue;
      final rest = clean.substring(i + label.length).trim();
      final m = RegExp(r'([^\s,，。;；]{2,20})').firstMatch(rest);
      if (m != null) return m.group(1)!;
    }
    for (final word in <String>['微信零钱', '零钱通', '余额宝', '花呗',
        '支付宝余额', '零钱', '余额', '银行卡', '储蓄卡', '信用卡']) {
      if (clean.contains(word)) return word;
    }
    return '';
  }

  /// 卡尾号：尾号 1234 / (1234) / ****1234。
  static String extractTailDigits(String clean) {
    final patterns = <RegExp>[
      RegExp(r'尾号[:：]?\s*(\d{4})'),
      RegExp(r'[（(](\d{4})[）)]'),
      RegExp(r'\*{2,}(\d{4})'),
      RegExp(r'\d{3}\*{4}(\d{4})'),
    ];
    for (final p in patterns) {
      final m = p.firstMatch(clean);
      if (m != null) return m.group(1)!;
    }
    return '';
  }

  // ───────────────────────── 备注清洗 / OCR 截断 ─────────────────────────

  static const List<String> _invalidRemarkLines = <String>[
    '每日必减', '预计送达', '已提前', '开场', '立即领取', '点击领取',
    '推荐服务', '更多服务', '服务保障', '活动规则', '适用规则',
    '了解红包封面', '查看扣款顺序', '查看订单', '联系商家',
    '对此订单有疑问', '对订单有疑惑', '对账单有疑问', '申请电子交易凭证',
    '管理自动扣款', '管理扣费服务', '支付有礼', '刷新通知栏',
  ];

  /// OCR 页面尾部导航词：命中后截掉该行及其后所有内容。
  static const List<String> _ocrTailAnchors = <String>[
    '首页', '我的', '返回', '客服', '更多', '发现', '消息', '购物车',
  ];

  static String cleanRemark(String text) {
    final normalized = normalize(text);
    final lines = normalized.split(RegExp(r'[\r\n]'));
    final kept = <String>[];
    for (final line in lines) {
      final t = line.trim();
      if (t.isEmpty) continue;
      if (_ocrTailAnchors.any((a) => t == a || t.startsWith('$a '))) break;
      if (_invalidRemarkLines.any(t.contains)) continue;
      if (RegExp(r'^共\d+件$|^×\d+$|^限时领\d+').hasMatch(t)) continue;
      kept.add(t);
    }
    return kept.join(' ').trim();
  }

  // ───────────────────────── 方向 / 报销 ─────────────────────────

  static const List<String> _incomeScenes = <String>[
    '收款成功', '已收款', '转账-来自', '商家转账-来自', '经营收款-来自',
    '收益到账', '充值到账', '已到账', '入账成功', '工资', '红包-来自',
    'AA收款', '二维码收款', '合计收款', '退款成功',
  ];
  static const List<String> _expenseScenes = <String>[
    '支付成功', '付款成功', '已付款', '成功付款', '消费', '扣款',
    '免密支付', '自动扣款', '先用后付', '代付成功', '付款给',
    '红包-发给', '扫二维码付款', '已消费',
  ];
  static const List<String> _transferScenes = <String>[
    '提现', '还款', '向本人卡转账', '零钱充值', '余额提现',
    '转入成功', '转出成功', '转账到',
  ];

  static int? detectDirection(String clean, TxStatus status, PageKind kind) {
    if (status == TxStatus.refunded || status == TxStatus.partialRefund) {
      return TxType.income;
    }
    if (status == TxStatus.failed || status == TxStatus.processing ||
        status == TxStatus.cancelled || kind == PageKind.pending) {
      return null;
    }
    if (_transferScenes.any(clean.contains)) return TxType.transfer;
    if (_incomeScenes.any(clean.contains)) return TxType.income;
    if (_expenseScenes.any(clean.contains)) return TxType.expense;
    return null;
  }

  static const List<String> _reimburseWords = <String>[
    '可报销', '待报销', '报销', '差旅', '公务', '公司', '发票',
  ];

  // ───────────────────────── 汇总 ─────────────────────────

  static RecordInsight analyze(String rawText, {String? pageType}) {
    final clean = normalize(rawText);
    final pageKind = classifyPage(clean, pageType: pageType);
    final status = detectStatus(clean);
    final candidates = amountCandidates(clean);
    final paid = bestPaid(candidates);
    final original = _bestRole(candidates, AmountRole.original);
    final discount = _bestRole(candidates, AmountRole.discount);

    final direction = detectDirection(clean, status, pageKind);
    return RecordInsight(
      clean: clean,
      pageKind: pageKind,
      status: status,
      candidates: candidates,
      paidAmount: paid,
      originalAmount: original,
      discountAmount: discount,
      assetHint: extractAssetHint(clean),
      tailDigits: extractTailDigits(clean),
      remark: cleanRemark(rawText),
      reimburseStatus: _reimburseWords.any(clean.contains) ? 1 : 0,
      directionHint: direction,
    );
  }

  /// 优惠修正：有原价与优惠时，成交金额取「原价 − 优惠」。
  static double? effectiveAmount(RecordInsight insight) {
    if (insight.paidAmount != null) return insight.paidAmount;
    final original = insight.originalAmount;
    final discount = insight.discountAmount;
    if (original != null && discount != null && original > discount) {
      return double.parse((original - discount).toStringAsFixed(2));
    }
    return null;
  }
}

/// 本地文本相似度（字符 bigram Dice 系数）。
/// 用于分类名 / 账户名的模糊匹配，低于阈值不采纳。
class TextSimilarity {
  TextSimilarity._();

  static String _normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[\s,，。.;；:：、\-_/（）()]'), '')
      .trim();

  static Set<String> _bigrams(String s) {
    final out = <String>{};
    if (s.length < 2) return out;
    for (var i = 0; i < s.length - 1; i++) {
      out.add(s.substring(i, i + 2));
    }
    return out;
  }

  /// 0~1 相似度：完全相同 1，包含关系 0.85。
  static double score(String a, String b) {
    final x = _normalize(a);
    final y = _normalize(b);
    if (x.isEmpty || y.isEmpty) return 0;
    if (x == y) return 1;
    if (x.contains(y) || y.contains(x)) return 0.85;
    final bx = _bigrams(x);
    final by = _bigrams(y);
    if (bx.isEmpty || by.isEmpty) return 0;
    var inter = 0;
    for (final g in bx) {
      if (by.contains(g)) inter++;
    }
    return 2.0 * inter / (bx.length + by.length);
  }

  /// 候选集中最相似项；低于 [threshold] 返回 null。
  /// [bonuses] 给特定候选额外加分（如银行名、卡尾号一致）。
  static ({String key, double score})? bestMatch(
    Map<String, String> candidates,
    String text, {
    double threshold = 0.55,
    Map<String, double> bonuses = const <String, double>{},
  }) {
    ({String key, double score})? best;
    for (final entry in candidates.entries) {
      final s = (score(text, entry.value) + (bonuses[entry.key] ?? 0))
          .clamp(0.0, 1.0);
      if (best == null || s > best.score) best = (key: entry.key, score: s);
    }
    return best != null && best.score >= threshold ? best : null;
  }
}
