import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/state/custom_categories.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('原生新建分类同步可重试，同名分类保留现有图标', () async {
    SharedPreferences.setMockInitialValues({
      'custom_categories.0': ['差旅|airplane'],
    });
    const channel = MethodChannel('com.huijizhang.huiwanji/auto_record');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final pending = {'custom:0:差旅', 'custom:1:退款:平台'};
    var failFirstMirror = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getOverlayCustomCategories') return pending.toList();
      if (call.method == 'syncCustomCategories') {
        if (failFirstMirror) {
          failFirstMirror = false;
          throw PlatformException(code: 'io');
        }
        final args = call.arguments as Map;
        final mirror = jsonDecode(args['json'] as String) as List<dynamic>;
        final imported = args['importedKeys'] as List<dynamic>;
        expect(mirror.where((entry) => entry['key'] == 'custom:1:退款:平台'),
            hasLength(1));
        pending.removeAll(imported.cast<String>());
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final categories = await CustomCategories.load();
    addTearDown(categories.dispose);
    await categories.importOverlayCategories();
    expect(pending, hasLength(2));
    await categories.importOverlayCategories();
    expect(pending, isEmpty);
    expect(categories.of(TxType.expense).single.iconName, 'airplane');
    expect(categories.of(TxType.income).single.name, '退款:平台');
  });
}
