import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluid_glass/fluid_glass.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:huijizhang/core/theme/app_theme.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/state/books_controller.dart';
import 'package:huijizhang/state/custom_categories.dart';
import 'package:huijizhang/state/home_controller.dart';
import 'package:huijizhang/ui/home/home_page.dart';
import 'package:huijizhang/ui/quick_entry/quick_entry_sheet.dart';

class _Books extends Fake implements AccountBookRepository {}

class _BookNames extends BooksController {
  _BookNames(super.repository);
  @override
  String get currentBookName => '日常账本';
}

class _Ledger extends Fake implements TransactionRepository {
  @override
  Future<List<Transaction>> byMonth(DateTime month, {int? bookId}) async {
    Transaction row(int day, int hour, String name, String key, double amount,
            String source, [int type = 0]) =>
        Transaction(
            categoryName: name,
            categoryIcon: key,
            amount: amount,
            type: type,
            sourcePlatform: source,
            aiAssisted: key == 'restaurant',
            note: '测试备注',
            billTime: DateTime(month.year, month.month, day, hour, 24),
            accountBookId: 1);
    return [
      row(28, 18, '餐饮', 'restaurant', 38.5, '微信支付'),
      row(28, 8, '交通', 'bus', 6, '支付宝'),
      row(27, 16, '购物', 'shopping', 126, '支付宝'),
      row(27, 9, '工资', 'salary', 6300, '', 1),
      for (final day in [25, 24, 22, 19, 17, 15, 14, 12, 10, 8, 5, 3, 1])
        row(day, 12, '日用', 'daily', 25.0 + (day * 37) % 120, '微信支付')
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const export = bool.fromEnvironment('HOME_PREVIEW');
  setUpAll(() async {
    if (export) {
      final bytes =
          File(const String.fromEnvironment('HOME_FONT')).readAsBytesSync();
      await (FontLoader('HomePreview')
            ..addFont(Future.value(ByteData.sublistView(bytes))))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    }
  });
  for (final (name, size, scale, dark) in [
    ('light', const Size(390, 844), 1.0, false),
    ('dark', const Size(390, 844), 1.0, true),
    ('compact', const Size(320, 568), 1.5, false),
  ]) {
    testWidgets('首页 $name 保留流水和记账入口', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final books = _Books();
      final repo = _Ledger();
      final home = HomeController(repo, month: DateTime(2026, 11));
      await home.refresh();
      final prefs = await SharedPreferences.getInstance();
      final categories = CustomCategories(prefs);
      final theme = dark ? AppTheme.dark() : AppTheme.light();
      await tester.pumpWidget(MultiProvider(
          providers: [
            Provider<AccountBookRepository>.value(value: books),
            Provider<TransactionRepository>.value(value: repo),
            ChangeNotifierProvider<BooksController>(
                create: (_) => _BookNames(books)),
            ChangeNotifierProvider<HomeController>.value(value: home),
            ChangeNotifierProvider<CustomCategories>.value(value: categories),
          ],
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: export
                  ? theme.copyWith(
                      textTheme:
                          theme.textTheme.apply(fontFamily: 'HomePreview'),
                      primaryTextTheme: theme.primaryTextTheme
                          .apply(fontFamily: 'HomePreview'))
                  : theme,
              builder: (ctx, w) => MediaQuery(
                  data: MediaQuery.of(ctx)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: w!),
              home: const RepaintBoundary(
                  key: ValueKey('preview'), child: HomePage()))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('home_action_add')), findsWidgets);
      expect(find.text('日常账本'), findsNothing);
      expect(find.byTooltip('截图 AI 记账').hitTestable(), findsOneWidget);
      if (name == 'light') {
        expect(find.text('AI'), findsOneWidget);
        await tester.tap(find.byTooltip('截图 AI 记账'));
        await tester.pumpAndSettle();
        expect(find.text('选择截图'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      if (name != 'compact') {
        expect(find.text('· 微信支付').first.hitTestable(), findsOneWidget);
        if (export) {
          await expectLater(
            find.byKey(const ValueKey('preview')),
            matchesGoldenFile('../build/home-ui/$name.png'),
          );
        }
      }
      if (name == 'light') {
        expect(
          tester
              .widget<LiquidBottomTabs>(find.byType(LiquidBottomTabs))
              .selectedTabIndex,
          1,
        );
        var bar = tester.getRect(find.byType(LiquidBottomTabs));
        await tester.tapAt(
          Offset(bar.left + bar.width / 6, bar.center.dy),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('关闭侧边栏'), findsOneWidget);
        await tester.tap(find.byTooltip('关闭侧边栏'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<LiquidBottomTabs>(find.byType(LiquidBottomTabs))
              .selectedTabIndex,
          0,
        );

        bar = tester.getRect(find.byType(LiquidBottomTabs));
        await tester.tapAt(Offset(bar.center.dx, bar.center.dy));
        await tester.pumpAndSettle();
        expect(find.text('记一笔'), findsOneWidget);
        expect(tester.getSize(find.byType(QuickEntrySheet)).height,
            lessThan(size.height));
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
        await tester.tapAt(Offset(bar.center.dx, bar.center.dy));
        await tester.pumpAndSettle();
        expect(find.text('记一笔'), findsOneWidget);
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();

        await tester.tapAt(Offset(bar.left + bar.width / 6, bar.center.dy));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('关闭侧边栏'));
        await tester.pumpAndSettle();

        bar = tester.getRect(find.byType(LiquidBottomTabs));
        final start = Offset(bar.left + bar.width / 6, bar.center.dy);
        final target = Offset(bar.left + bar.width / 2, bar.center.dy);
        final gesture = await tester.startGesture(start);
        await gesture.moveTo(target);
        await tester.pump();
        expect(find.byKey(const ValueKey('home_action_add')), findsOneWidget);
        expect(
          tester.getSize(find.byKey(const ValueKey('home_action_add'))).width,
          24,
        );
        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.text('记一笔'), findsOneWidget);
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<LiquidBottomTabs>(find.byType(LiquidBottomTabs))
              .selectedTabIndex,
          1,
        );
      }
      expect(find.text('测试备注'), findsNothing);
      await tester.tap(find.byTooltip('更多工具'));
      await tester.pumpAndSettle();
      expect(find.text('存钱计划').hitTestable(), findsOneWidget);
    });
  }
}
