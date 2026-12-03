import 'dart:convert';

/// 通知粗筛与解析共用的规则。
///
/// JSON 是单一规则源，[builtIn] 由该文件生成并接受一致性测试校验；
/// Android 端直接读取同一份 JSON。
class NotificationFilterRules {
  const NotificationFilterRules({
    required this.adKeywords,
    required this.pendingKeywords,
    required this.paymentDoneKeywords,
  });

  static const assetPath = 'assets/rules/notification_filters.json';

  final List<String> adKeywords;
  final List<String> pendingKeywords;
  final List<String> paymentDoneKeywords;

  static const builtIn = NotificationFilterRules(
    adKeywords: <String>[
      "免费领取",
      "点击领取",
      "立即领取",
      "点击进入",
      "点击查看",
      "查看详情",
      "秒杀",
      "抢购",
      "限时",
      "特惠",
      "立减",
      "可省",
      "折扣",
      "优惠券",
      "代金券",
      "满减",
      "红包封面",
      "抽奖",
      "中奖",
      "恭喜",
      "砍价",
      "拼团",
      "邀请有礼",
      "新人",
      "福利",
      "专场",
      "直播间",
      "预售",
      "定金",
      "开抢",
      "上新",
      "补货",
      "积分兑换",
      "话费券",
      "体验课",
      "贷款",
      "借款",
      "额度",
      "提额",
      "0元购",
      "免费试用",
      "开通会员",
      "续费提醒",
      "下载",
      "安装",
      "打开App",
      "扫码领取",
      "关注",
      "报名",
      "广告",
      "推广"
    ],
    pendingKeywords: <String>[
      "待支付",
      "待付款",
      "未支付",
      "未付款",
      "去支付",
      "立即支付",
      "支付提醒",
      "付款提醒",
      "待还款",
      "还款提醒",
      "账单提醒",
      "逾期提醒",
      "应还",
      "最后还款日"
    ],
    paymentDoneKeywords: <String>[
      "成功",
      "已支付",
      "已付款",
      "已扣",
      "已收",
      "已还",
      "已退",
      "已充",
      "已缴",
      "到账",
      "已存",
      "已转",
      "交易提醒"
    ],
  );

  static NotificationFilterRules decode(String raw) {
    final value = jsonDecode(raw);
    if (value is! Map<String, dynamic>) {
      throw const FormatException('通知过滤规则必须是 JSON 对象');
    }
    return NotificationFilterRules(
      adKeywords: _readKeywords(value, 'adKeywords'),
      pendingKeywords: _readKeywords(value, 'pendingKeywords'),
      paymentDoneKeywords: _readKeywords(value, 'paymentDoneKeywords'),
    );
  }

  static List<String> _readKeywords(
    Map<String, dynamic> value,
    String key,
  ) {
    final items = value[key];
    if (items is! List) {
      throw FormatException('通知过滤规则缺少 $key');
    }
    final keywords = items
        .whereType<String>()
        .map((word) => word.trim())
        .where((word) => word.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (keywords.isEmpty) {
      throw FormatException('通知过滤规则 $key 不能为空');
    }
    return keywords;
  }
}
