/// 首页牌堆显隐配置，以稳定 id 保存用户的选择。
class StackCardsConfig {
  StackCardsConfig._(this.visible);

  /// 卡片稳定 id（持久化用）与展示名（配置面板用）。
  static const int income = 0;
  static const int budget = 1;
  static const int asset = 2;
  static const int daily = 3;
  static const List<String> ids = <String>[
    'income',
    'budget',
    'asset',
    'daily'
  ];
  static const List<String> names = <String>['月度收支', '预算', '总资产', '每日消费'];
  static const String legacyPrefKey = 'home.stack_cards';
  static const String prefKey = 'home.stack_cards.v2';

  /// 当前在堆中的卡片下标（按 ids 顺序排列）。
  final List<int> visible;

  static StackCardsConfig defaults() => StackCardsConfig._([income, daily]);
  static StackCardsConfig all() =>
      StackCardsConfig._([income, budget, asset, daily]);

  /// 恢复当前配置。空或无效的配置使用新版默认牌堆。
  factory StackCardsConfig.decode(List<String>? saved) {
    if (saved == null || saved.isEmpty) {
      return StackCardsConfig.defaults();
    }
    final Set<int> set = <int>{
      for (final String s in saved)
        if (ids.contains(s)) ids.indexOf(s),
    };
    if (set.isEmpty) {
      return StackCardsConfig.defaults();
    }
    return StackCardsConfig._(set.toList()..sort());
  }

  factory StackCardsConfig.fromLegacy(List<String>? saved) =>
      StackCardsConfig.decode(saved).add(daily);

  /// 持久化字符串。
  List<String> encode() => <String>[for (final int i in visible) ids[i]];

  /// 是否在堆中。
  bool contains(int index) => visible.contains(index);

  /// 加回卡片（按 ids 固定顺序插入）；返回新配置。
  StackCardsConfig add(int index) {
    if (contains(index)) {
      return this;
    }
    return StackCardsConfig._(<int>[...visible, index]..sort());
  }

  /// 移出卡片；至少保留一张，最后一张不可移除。返回新配置（不可移除时原样返回）。
  StackCardsConfig remove(int index) {
    if (visible.length <= 1 || !contains(index)) {
      return this;
    }
    return StackCardsConfig._(<int>[...visible]..remove(index));
  }
}
