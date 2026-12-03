import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:huijizhang/core/theme/app_theme.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/state/books_controller.dart';
import 'package:huijizhang/state/home_controller.dart';
import 'package:huijizhang/ui/home/home_page.dart';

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
      final theme = dark ? AppTheme.dark() : AppTheme.light();
      await tester.pumpWidget(MultiProvider(
          providers: [
            Provider<AccountBookRepository>.value(value: books),
            Provider<TransactionRepository>.value(value: repo),
            ChangeNotifierProvider<BooksController>(
                create: (_) => _BookNames(books)),
            ChangeNotifierProvider<HomeController>.value(value: home),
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
      expect(find.text('记一笔').hitTestable(), findsOneWidget);
      expect(find.text('测试备注'), findsNothing);
      if (name != 'compact') {
        expect(find.text('· 微信支付').first.hitTestable(), findsOneWidget);
        if (export) {
          await expectLater(find.byKey(const ValueKey('preview')),
              matchesGoldenFile('../build/home-ui/$name.png'));
        }
      }
      await tester.tap(find.byTooltip('更多工具'));
      await tester.pumpAndSettle();
      expect(find.text('存钱计划').hitTestable(), findsOneWidget);
    });
  }
}
