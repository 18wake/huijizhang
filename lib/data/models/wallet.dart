/// 钱包（表 wallets）：支付方式 / 资产账户。
///
/// 内置「微信钱包」「支付宝钱包」，用户可自建（kind = custom）。
/// 账单通过 transactions.wallet（钱包名）归属到钱包，改名时同步更新账单。
class Wallet {
  Wallet({
    this.id,
    required this.name,
    this.kind = kindCustom,
    this.icon = '',
    this.balance = 0,
    this.sortOrder = 0,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? _epochZero;

  static const String kindWechat = 'wechat';
  static const String kindAlipay = 'alipay';
  static const String kindCustom = 'custom';

  static final DateTime _epochZero = DateTime.now();

  final int? id;
  final String name;

  /// wechat / alipay / custom
  final String kind;

  /// 自定义图标名（AppIcons 图库 key / brand-*）；空则按 kind 兜底。
  final String icon;

  /// 用户自定义余额（当前余额快照，资产页可改）。
  final double balance;

  final int sortOrder;
  final DateTime createdAt;

  /// 展示用图标名：显式设置优先，微信/支付宝兜底品牌图标，其余 money-bag。
  String get iconName {
    if (icon.isNotEmpty) return icon;
    if (kind == kindWechat) return 'brand-wechat';
    if (kind == kindAlipay) return 'brand-alipay';
    return 'money-bag';
  }

  factory Wallet.fromMap(Map<String, Object?> map) => Wallet(
        id: map['id'] as int?,
        name: map['name'] as String,
        kind: map['kind'] as String? ?? kindCustom,
        icon: map['icon'] as String? ?? '',
        balance: (map['balance'] as num?)?.toDouble() ?? 0,
        sortOrder: map['sort_order'] as int? ?? 0,
        createdAt: map['created_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        if (id != null) 'id': id,
        'name': name,
        'kind': kind,
        'icon': icon,
        'balance': balance,
        'sort_order': sortOrder,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  Wallet copyWith({String? name, String? icon, double? balance}) => Wallet(
        id: id,
        name: name ?? this.name,
        kind: kind,
        icon: icon ?? this.icon,
        balance: balance ?? this.balance,
        sortOrder: sortOrder,
        createdAt: createdAt,
      );

  @override
  String toString() => 'Wallet($name, $kind)';
}
