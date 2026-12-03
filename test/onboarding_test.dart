import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:huijizhang/core/constants/app_icons.dart';
import 'package:huijizhang/state/auto_record_controller.dart';
import 'package:huijizhang/state/settings_controller.dart';
import 'package:huijizhang/state/custom_categories.dart';
import 'package:huijizhang/ui/onboarding/onboarding_page.dart';

class _AutoRecord extends Fake implements AutoRecordController {
  bool? saved;
  @override
  Future<void> setEnabled(bool value) async {
    saved = value;
  }
}

class _Categories extends CustomCategories {
  _Categories(super.prefs);
  @override
  Future<void> syncMirror() async {}
}

void main() {
  const channel = MethodChannel('com.huijizhang.huiwanji/auto_record');
  var granted = false;
  final calls = <String>[];
  late SettingsController settings;
  late _AutoRecord automatic;
  var completed = false;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    granted = false;
    completed = false;
    calls.clear();
    automatic = _AutoRecord();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method.startsWith('is')) return granted;
      return null;
    });
    settings = SettingsController(await SharedPreferences.getInstance());
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> show(WidgetTester tester,
      {double width = 390, double scale = 1}) async {
    tester.view.resetPhysicalSize();
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsController>.value(value: settings),
          InheritedProvider<AutoRecordController>.value(value: automatic),
          ChangeNotifierProvider<CustomCategories>.value(
              value: _Categories(prefs)),
        ],
        child: MaterialApp(
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: OnboardingPage(onComplete: () => completed = true))));
    await tester.pumpAndSettle();
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.text('下一步'));
    await tester.pumpAndSettle();
  }

  testWidgets('权限拒绝时可选择手动记账并完成引导', (tester) async {
    await show(tester);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await next(tester);
    await next(tester);
    await tester.tap(find.text('开始记账'));
    await tester.pumpAndSettle();
    expect(completed, isTrue);
    expect(automatic.saved, isFalse);
    expect(
        (await SharedPreferences.getInstance())
            .getBool(OnboardingPage.prefsKey),
        isTrue);
  });
  testWidgets('返回前台重新检查权限并解锁下一步', (tester) async {
    await show(tester);
    granted = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull);
    expect(calls, contains('isNotificationDisplayEnabled'));
  });
  testWidgets('新用户能看到通知发送与读取两种权限说明', (tester) async {
    granted = true;
    await show(tester);
    expect(find.text('通知读取 · 建议开启'), findsOneWidget);
    await next(tester);
    expect(find.text('允许发送通知'), findsOneWidget);
    final label = find.text('允许发送通知');
    await tester.ensureVisible(label);
    await tester.pumpAndSettle();
    final card =
        find.ancestor(of: label, matching: find.byType(DecoratedBox)).first;
    await tester.tap(find.descendant(of: card, matching: find.text('查看设置')));
    await tester.pumpAndSettle();
    expect(calls, contains('openNotificationSettings'));
  });
  testWidgets('小屏大字体可切换图标且没有布局溢出', (tester) async {
    granted = true;
    await show(tester, width: 320, scale: 1.6);
    expect(tester.takeException(), isNull);
    await next(tester);
    await next(tester);
    await tester.ensureVisible(find.text('简约浅蓝'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('简约浅蓝'));
    await tester.pumpAndSettle();
    expect(settings.iconPack, IconPack.material);
    expect(tester.takeException(), isNull);
  });
}
