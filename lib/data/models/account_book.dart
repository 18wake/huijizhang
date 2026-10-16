/// 账本（表 `account_books`）——多账本管理。
class AccountBook {
  AccountBook({
    this.id,
    required this.name,
    this.icon,
    this.sortOrder = 0,
    this.isDefault = false,
    this.isArchived = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.deletedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final int? id;
  final String name;
  final String? icon;
  final int sortOrder;
  final bool isDefault;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  factory AccountBook.fromMap(Map<String, Object?> map) => AccountBook(
        id: map['id'] as int?,
        name: map['name'] as String,
        icon: map['icon'] as String?,
        sortOrder: map['sort_order'] as int? ?? 0,
        isDefault: (map['is_default'] as int? ?? 0) == 1,
        isArchived: (map['is_archived'] as int? ?? 0) == 1,
        createdAt: _toDate(map['created_at']),
        updatedAt: _toDate(map['updated_at']),
        deletedAt: _toDate(map['deleted_at']),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        if (id != null) 'id': id,
        'name': name,
        'icon': icon,
        'sort_order': sortOrder,
        'is_default': isDefault ? 1 : 0,
        'is_archived': isArchived ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'deleted_at': deletedAt?.millisecondsSinceEpoch,
      };

  AccountBook copyWith({String? name, String? icon, bool? isDefault}) =>
      AccountBook(
        id: id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        sortOrder: sortOrder,
        isDefault: isDefault ?? this.isDefault,
        isArchived: isArchived,
        createdAt: createdAt,
        updatedAt: DateTime.now(),
        deletedAt: deletedAt,
      );

  static DateTime? _toDate(Object? value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(value as int);
}
