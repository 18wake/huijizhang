/// 用户资产（表 assets）：用户认为有价值的资产（名称 / 价值 / 购买年月 / 备注）。
class UserAsset {
  UserAsset({
    this.id,
    required this.name,
    required this.value,
    this.purchaseTime = '',
    this.note = '',
    this.icon = 'gem-stone',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? _epochZero;

  static final DateTime _epochZero = DateTime.now();

  final int? id;
  final String name;
  final double value;

  /// 购买年月，形如 2025-03（自由文本，兼容 2025-03-15）。
  final String purchaseTime;
  final String note;
  final String icon;
  final DateTime createdAt;

  factory UserAsset.fromMap(Map<String, Object?> map) => UserAsset(
        id: map['id'] as int?,
        name: map['name'] as String,
        value: (map['value'] as num?)?.toDouble() ?? 0,
        purchaseTime: map['purchase_time'] as String? ?? '',
        note: map['note'] as String? ?? '',
        icon: map['icon'] as String? ?? 'gem-stone',
        createdAt: map['created_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        if (id != null) 'id': id,
        'name': name,
        'value': value,
        'purchase_time': purchaseTime,
        'note': note,
        'icon': icon,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  UserAsset copyWith({
    String? name,
    double? value,
    String? purchaseTime,
    String? note,
    String? icon,
  }) =>
      UserAsset(
        id: id,
        name: name ?? this.name,
        value: value ?? this.value,
        purchaseTime: purchaseTime ?? this.purchaseTime,
        note: note ?? this.note,
        icon: icon ?? this.icon,
        createdAt: createdAt,
      );

  @override
  String toString() => 'UserAsset($name, $value)';
}
