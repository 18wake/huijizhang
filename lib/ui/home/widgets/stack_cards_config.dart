/// 首页三卡牌堆的显隐配置（收支 / 预算 / 总资产）。
///
/// 纯逻辑，便于单测：持久化由调用方写入 SharedPreferences
/// （stringList，存稳定 id：`income` / `budget` / `asset`）。
class StackCardsConfig {
  StackCardsConfig._(this.visible);

  /// 卡片稳定 id（持久化用）与展示名（配置面板用）。
  static const List<String> ids = <String>['income', 'budget', 'asset'];
  static const List<String> names = <String>['月度收支', '预算', '总资产'];
  static const String prefKey = 'home.stack_cards';

  /// 当前在堆中的卡片下标（按 ids 顺序排列）。
  final List<int> visible;

  /// 默认三张全显。
  static StackCardsConfig all() =>
      StackCardsConfig._(<int>[0, 1, 2]);

  /// 从持久化字符串恢复；空 / 全非法 / 只剩一张被误删时回退默认全显。
  factory StackCardsConfig.decode(List<String>? saved) {
    if (saved == null || saved.isEmpty) {
      return StackCardsConfig.all();
    }
    final Set<int> set = <int>{
      for (final String s in saved)
        if (ids.contains(s)) ids.indexOf(s),
    };
    if (set.isEmpty) {
      return StackCardsConfig.all();
    }
    return StackCardsConfig._(set.toList()..sort());
  }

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
