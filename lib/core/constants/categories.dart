import 'package:flutter/material.dart';

/// 账单类型：0 支出 / 1 收入 / 2 转账（与 `transactions.type` 一致）。
abstract class TxType {
  static const int expense = 0;
  static const int income = 1;
  static const int transfer = 2;

  static const List<String> labels = <String>['支出', '收入', '转账'];
}

/// 一个记账分类：[key] 存入 `category_icon`，[name] 存入 `category_name`。
/// [iconName] 为彩色图标名（Fluent Emoji Flat 资产名），自定义分类可自选；
/// 空表示按 [key] 查内置映射。
class CategoryDef {
  const CategoryDef(this.key, this.name, this.icon,
      [this.type = TxType.expense, this.iconName]);

  final String key;
  final String name;
  final IconData icon;
  final int type;
  final String? iconName;
}

/// 分类字典（本地常量，不依赖网络配置）。
abstract class AppCategories {
  static const List<CategoryDef> expense = <CategoryDef>[
    CategoryDef('restaurant', '餐饮', Icons.restaurant_outlined),
    CategoryDef('bus', '交通', Icons.directions_bus_outlined),
    CategoryDef('shopping', '购物', Icons.shopping_bag_outlined),
    CategoryDef('game', '娱乐', Icons.sports_esports_outlined),
    CategoryDef('home', '居住', Icons.home_outlined),
    CategoryDef('daily', '日用', Icons.local_mall_outlined),
    CategoryDef('phone', '通讯', Icons.phone_android_outlined),
    CategoryDef('medical', '医疗', Icons.medical_services_outlined),
    CategoryDef('education', '教育', Icons.school_outlined),
    CategoryDef('gift', '人情', Icons.card_giftcard_outlined),
    CategoryDef('pet', '宠物', Icons.pets_outlined),
    CategoryDef('other_expense', '其他', Icons.more_horiz_outlined),
  ];

  static const List<CategoryDef> income = <CategoryDef>[
    CategoryDef(
        'salary', '工资', Icons.account_balance_wallet_outlined, TxType.income),
    CategoryDef('bonus', '奖金', Icons.emoji_events_outlined, TxType.income),
    CategoryDef('invest', '理财', Icons.show_chart_outlined, TxType.income),
    CategoryDef('redpacket', '红包', Icons.redeem_outlined, TxType.income),
    CategoryDef('parttime', '兼职', Icons.work_outline, TxType.income),
    CategoryDef(
        'other_income', '其他收入', Icons.more_horiz_outlined, TxType.income),
  ];

  static const List<CategoryDef> transfer = <CategoryDef>[
    CategoryDef('transfer', '转账', Icons.swap_horiz_outlined, TxType.transfer),
    CategoryDef('repay', '还款', Icons.credit_card_outlined, TxType.transfer),
    CategoryDef('withdraw', '提现', Icons.atm_outlined, TxType.transfer),
  ];

  /// 按账单类型取分类表。
  static List<CategoryDef> of(int type) {
    if (type == TxType.income) {
      return income;
    }
    if (type == TxType.transfer) {
      return transfer;
    }
    return expense;
  }

  /// 分类图标 key → IconData（找不到时给中性兜底图标）。
  static IconData iconOf(String? key) {
    final def = _byKey[key ?? ''];
    return def?.icon ?? Icons.label_outline_rounded;
  }

  static CategoryDef? _byKeyOf(String? key) => _byKey[key ?? ''];

  static final Map<String, CategoryDef> _byKey = <String, CategoryDef>{
    for (final def in <CategoryDef>[
      ...expense,
      ...income,
      ...transfer,
    ])
      def.key: def,
  };

  /// 依据图标 key + 名称找回分类（编辑账单时预选用）。
  static CategoryDef? find(String? key, String? name) {
    final hit = _byKeyOf(key);
    if (hit != null) {
      return hit;
    }
    if (key != null && key.startsWith('custom:')) {
      final separator = key.indexOf(':', 'custom:'.length);
      if (separator != -1) {
        final type = int.tryParse(key.substring('custom:'.length, separator));
        final label = key.substring(separator + 1);
        if (type != null &&
            type >= TxType.expense &&
            type <= TxType.transfer &&
            label.trim().isNotEmpty) {
          return CategoryDef(key, label, Icons.label_outline_rounded, type);
        }
      }
    }
    for (final def in <CategoryDef>[...expense, ...income, ...transfer]) {
      if (def.name == name) {
        return def;
      }
    }
    return null;
  }
}
