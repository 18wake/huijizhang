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

class _Auto extends ChangeNotifier implements AutoRecordController {
  @override
  bool get enabled => true;
  @override
  bool get a11yEnabled => true;
  @override
  bool get a11yConnected => true;
  @override
  bool get overlayEnabled => true;
  @override
  bool get busy => false;
  @override
  DateTime? get lastSyncAt => null;
  @override
  int get lastSyncCount => 0;
  @override
  Future<void> refreshListenerStatus() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const export = bool.fromEnvironment('SETTINGS_PREVIEW');
  setUpAll(() async {
    if (export) {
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
      SharedPreferences.setMockInitialValues({});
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
              home: const SettingsPage())));
      await tester.pumpAndSettle();
      expect(find.text('设置'), findsOneWidget);
      expect(find.text('权限与图标设置'), findsOneWidget);
      expect(find.text('暗黑模式'), findsOneWidget);
      if (export && name != 'compact') {
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('../build/home-ui/settings-$name.png'));
      }
      await tester.drag(find.byType(ListView).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(find.text('立即同步'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      settings.dispose();
      auto.dispose();
    });
  }
}
