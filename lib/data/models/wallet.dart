/// 钱包（表 wallets）：支付方式 / 资产账户。
///
/// 内置「微信钱包」「支付宝钱包」，用户可自建（kind = custom）。
/// 账单通过 transactions.wallet（钱包名）归属到钱包，改名时同步更新账单。
class Wallet {
  Wallet({
    this.id,
    required this.name,
    this.kind = kindCustom,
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
  final int sortOrder;
  final DateTime createdAt;

  factory Wallet.fromMap(Map<String, Object?> map) => Wallet(
        id: map['id'] as int?,
        name: map['name'] as String,
        kind: map['kind'] as String? ?? kindCustom,
        sortOrder: map['sort_order'] as int? ?? 0,
        createdAt: map['created_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        if (id != null) 'id': id,
        'name': name,
        'kind': kind,
        'sort_order': sortOrder,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  @override
  String toString() => 'Wallet($name, $kind)';
}
