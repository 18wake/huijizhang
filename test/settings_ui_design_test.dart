import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:huijizhang/core/theme/app_theme.dart';
import 'package:huijizhang/state/auto_record_controller.dart';
import 'package:huijizhang/state/settings_controller.dart';
import 'package:huijizhang/ui/settings/settings_page.dart';

import 'package:huijizhang/ui/settings/screenshot_ai_record_page.dart';

class _Auto extends ChangeNotifier implements AutoRecordController {
  @override
  bool enabled = true;
  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
    notifyListeners();
  }

  void setStatus({required bool granted, required bool connected}) {
    a11yEnabled = granted;
    overlayEnabled = granted;
    a11yConnected = connected;
    notifyListeners();
  }

  @override
  bool a11yEnabled = true;
  @override
  bool a11yConnected = true;
  @override
  bool overlayEnabled = true;
  @override
  bool get busy => false;
  @override
  DateTime? get lastSyncAt => null;
  @override
  int get lastSyncCount => 0;
  @override
  Future<void> refreshListenerStatus() async {}
  @override
  Future<String> loadDiagLog() async =>
      '[12-12 09:28:04.130] 示例 · 同步完成，新增 1 笔\n[12-12 09:28:01.222] 示例 · 已识别支付结果';
  @override
  Future<void> clearDiagLog() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const export = bool.fromEnvironment('SETTINGS_PREVIEW');
  setUpAll(() async {
    if (export) {
      SettingsController.appVersion = 'v9.0.0.1206';
      final b = File('C:/Windows/Fonts/msyh.ttc').readAsBytesSync();
      await (FontLoader('PreviewChinese')
            ..addFont(Future.value(ByteData.sublistView(b))))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    }
  });
  for (final (dark, size, scale, name) in [
    (false, const Size(390, 844), 1.0, 'light'),
    (true, const Size(390, 844), 1.0, 'dark'),
    (false, const Size(320, 568), 1.5, 'compact')
  ]) {
    testWidgets('设置页 $name 的入口和布局', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(
          {'changelog.github.text': File('CHANGELOG.md').readAsStringSync()});
      final settings =
          SettingsController(await SharedPreferences.getInstance());
      final auto = _Auto();
      final theme = dark ? AppTheme.dark() : AppTheme.light();
      await tester.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsController>.value(value: settings),
            ChangeNotifierProvider<AutoRecordController>.value(value: auto)
          ],
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: export
                  ? theme.copyWith(
                      filledButtonTheme: FilledButtonThemeData(
                          style: theme.filledButtonTheme.style?.copyWith(
                              textStyle: const WidgetStatePropertyAll(TextStyle(
                                  fontFamily: 'PreviewChinese',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600)))),
                      textTheme:
                          theme.textTheme.apply(fontFamily: 'PreviewChinese'))
                  : theme,
              builder: (c, w) => MediaQuery(
                  data: MediaQuery.of(c)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: MiuixTheme(
                      data:
                          dark ? MiuixThemeData.dark() : MiuixThemeData.light(),
                      child: w!)),
              home: const Scaffold(body: SizedBox.shrink()),
              initialRoute: '/settings',
              routes: {'/settings': (_) => const SettingsPage()})));
      await tester.pumpAndSettle();
      Future<void> capture(String page) async {
        if (!export) return;
        await tester.pumpAndSettle();
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('../build/home-ui/$page-$name.png'));
      }

      Future<void> tap(String title) async {
        await tester.tap(find.text(title).last);
        if (title == '自动记账') {
          await tester.pump();
          await tester.pump(const Duration(seconds: 3));
        }
        await tester.pumpAndSettle();
      }

      Future<void> back() async {
        Navigator.of(
                tester.element(find.byType(SettingsPage, skipOffstage: false)))
            .pop();
        await tester.pumpAndSettle();
      }

      // 每个测试都有独立的异步时钟，避免复用上一个测试缓存的 Future。
      rootBundle.evict('CHANGELOG.md');
      await tester.runAsync(() async {
        await precacheImage(const AssetImage('assets/icons/app_icon.png'),
            tester.element(find.byType(SettingsPage)));
      });
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('无障碍服务'), findsOneWidget);
      expect(find.text('悬浮窗权限'), findsOneWidget);
      expect(find.text('暗黑模式'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(AppBar), matching: find.text('关于汇记账')),
          findsNothing);
      expect(find.text('运行中'), findsOneWidget);
      expect(find.text('已授权'), findsOneWidget);
      await capture('settings');
      await tap('自动记账');
      expect(auto.enabled, isFalse);
      await capture('disabled');
      await tap('自动记账');
      expect(auto.enabled, isTrue);
      auto.setStatus(granted: false, connected: false);
      await tester.pumpAndSettle();
      expect(find.text('去授权'), findsNWidgets(2));
      await capture('permission');
      auto.setStatus(granted: true, connected: false);
      await tester.pumpAndSettle();
      expect(find.text('未连接'), findsOneWidget);
      await capture('offline');
      auto.setStatus(granted: true, connected: true);
      await tester.pumpAndSettle();
      Future<void> reveal(String title) async {
        await tester.scrollUntilVisible(find.text(title), 210,
            scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        expect(find.text(title).hitTestable(), findsOneWidget);
      }

      await reveal('深色');
      await tester.tap(find.text('深色'));
      await tester.pumpAndSettle();
      expect(settings.themeMode, ThemeMode.dark);
      await tester.tap(find.text('跟随系统'));
      await tester.pumpAndSettle();
      expect(settings.themeMode, ThemeMode.system);
      await reveal('密码锁');
      await tap('密码锁');
      expect(find.text('设置 4 位数字密码'), findsOneWidget);
      await capture('pin');
      await back();
      expect(settings.lockEnabled, isFalse);
      await reveal('立即同步');
      await capture('preferences');
      await reveal('应用识别例外');
      await tap('应用识别例外');
      await capture('exceptions');
      await tap('添加例外');
      expect(find.text('添加应用例外'), findsOneWidget);
      await capture('add-rule');
      await back();
      await back();
      await reveal('AI 服务配置');
      await tap('AI 服务配置');
      await capture('ai');
      expect(find.text('保存').hitTestable(), findsOneWidget);
      await back();
      await reveal('权限与图标设置');
      await reveal('诊断日志');
      await reveal('关于汇记账');
      expect(tester.getTopLeft(find.text('关于汇记账')).dy,
          greaterThan(tester.getTopLeft(find.text('诊断日志')).dy));
      expect(find.text(SettingsController.appVersion), findsOneWidget);
      await capture('tools');
      await tap('关于汇记账');
      expect(find.text('开源与致谢'), findsOneWidget);
      await capture('about');
      await tap('更新日志');
      await capture('changes');
      await back();
      await tester.ensureVisible(find.text('开源与致谢'));
      await tester.pumpAndSettle();
      await tap('开源与致谢');
      await capture('opensource');
      await back();
      await back();
      await tap('诊断日志');
      await capture('diagnostics');
      expect(find.text('选择时间'), findsOneWidget);
      await back();
      await reveal('跳过记录');
      await tap('跳过记录');
      await capture('skipped');
      await back();
      Navigator.of(tester.element(find.byType(SettingsPage))).push(
          MaterialPageRoute<void>(
              builder: (_) => const ScreenshotAiRecordPage()));
      await tester.pumpAndSettle();
      expect(find.text('选择截图'), findsOneWidget);
      await capture('screenshot');
      await back();
      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
      auto.dispose();
    });
  }
}
