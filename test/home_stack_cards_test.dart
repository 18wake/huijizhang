import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/data/models/user_asset.dart';
import 'package:huijizhang/ui/home/widgets/net_asset_card.dart';
import 'package:huijizhang/ui/home/widgets/stack_cards_config.dart';

/// 首页卡牌堆显隐配置 + 总资产卡右侧资产条目测试。
void main() {
  group('StackCardsConfig 卡牌堆显隐', () {
    test('新版默认显示月度收支与每日消费', () {
      final c = StackCardsConfig.defaults();
      expect(c.visible, <int>[0, 3]);
      expect(c.encode(), <String>['income', 'daily']);
    });

    test('decode：空与全非法回退默认全显', () {
      expect(StackCardsConfig.decode(null).visible, <int>[0, 3]);
      expect(StackCardsConfig.decode(<String>[]).visible, <int>[0, 3]);
      expect(
        StackCardsConfig.decode(<String>['x', 'y']).visible,
        <int>[0, 3],
      );
    });

    test('decode：合法子集按固定顺序恢复', () {
      final c = StackCardsConfig.decode(<String>['asset', 'income']);
      expect(c.visible, <int>[0, 2]);
      expect(c.contains(1), isFalse);
    });

    test('encode/decode 往返一致', () {
      final c = StackCardsConfig.all().remove(1);
      expect(StackCardsConfig.decode(c.encode()).encode(), c.encode());
    });

    test('add：去重并保持固定顺序', () {
      final c = StackCardsConfig.decode(<String>['asset']).add(0).add(0);
      expect(c.visible, <int>[0, 2]);
    });

    test('remove：正常移出', () {
      final c = StackCardsConfig.all().remove(1);
      expect(c.visible, <int>[0, 2, 3]);
    });

    test('remove：最后一张不可移除（原样返回）', () {
      final c = StackCardsConfig.decode(<String>['budget']);
      expect(identical(c.remove(1), c), isTrue);
      expect(c.visible, <int>[1]);
    });

    test('remove：不存在的卡原样返回', () {
      final c = StackCardsConfig.decode(<String>['income']).remove(2);
      expect(c.visible, <int>[0]);
      expect(c.contains(2), isFalse);
    });

    test('add 后 remove 再 add 顺序仍是 ids 固定顺序', () {
      final c = StackCardsConfig.all().remove(0).remove(1).remove(3);
      expect(c.visible, <int>[2]);
      final restored = c.add(1).add(0);
      expect(restored.visible, <int>[0, 1, 2]);
    });

    test('prefKey 与 ids/names 对齐', () {
      expect(StackCardsConfig.ids.length, StackCardsConfig.names.length);
      expect(
          StackCardsConfig.ids, <String>['income', 'budget', 'asset', 'daily']);
      expect(StackCardsConfig.names, <String>['月度收支', '预算', '总资产', '每日消费']);
      expect(StackCardsConfig.prefKey, 'home.stack_cards.v2');
    });
  });

  group('topAssetEntries 总资产卡右下角条目', () {
    test('仅用户资产、按金额降序（不含钱包）', () {
      final list = topAssetEntries(<UserAsset>[
        UserAsset(name: '黄金', value: 5000),
        UserAsset(name: '相机', value: 800),
        UserAsset(name: '基金', value: 2600),
      ]);
      expect(list.map((e) => e.name).toList(), <String>['黄金', '基金', '相机']);
      expect(list.first.value, 5000);
    });

    test('最多三条', () {
      final list = topAssetEntries(<UserAsset>[
        UserAsset(name: '房子', value: 9000),
        UserAsset(name: '车', value: 8000),
        UserAsset(name: '金条', value: 7000),
        UserAsset(name: '手表', value: 300),
      ]);
      expect(list.length, 3);
      expect(list.map((e) => e.name).toList(), <String>['房子', '车', '金条']);
    });

    test('无资产时空列表（卡右下角不占位）', () {
      expect(topAssetEntries(<UserAsset>[]), isEmpty);
    });

    test('自定义 limit', () {
      final list = topAssetEntries(<UserAsset>[UserAsset(name: 'B', value: 2)],
          limit: 1);
      expect(list.length, 1);
      expect(list.single.name, 'B');
    });
  });
}
