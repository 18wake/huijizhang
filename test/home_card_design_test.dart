import 'dart:io';

import 'package:fluid_glass/fluid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/theme/app_theme.dart';
import 'package:huijizhang/data/models/budget.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/models/user_asset.dart';
import 'package:huijizhang/data/models/wallet.dart';
import 'package:huijizhang/data/repositories/asset_repository.dart';
import 'package:huijizhang/data/repositories/budget_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/data/repositories/wallet_repository.dart';
import 'package:huijizhang/state/home_controller.dart';
import 'package:huijizhang/ui/home/home_palette.dart';
import 'package:huijizhang/ui/home/widgets/home_top_bar.dart';
import 'package:huijizhang/ui/home/widgets/stack_cards_config.dart';
import 'package:huijizhang/ui/home/widgets/summary_stack.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Ledger extends Fake implements TransactionRepository {
  @override
  Future<List<Transaction>> byMonth(DateTime month, {int? bookId}) async => [
        for (var day = 1; day <= 28; day++)
          Transaction(
              amount: day == 16 ? 6300 : 12.5 + day * 37 % 121,
              type: day == 16 ? 1 : 0,
              categoryIcon: 'daily',
              categoryName: '日用',
              billTime: DateTime(month.year, month.month, day),
              accountBookId: 1)
      ];
}

class _Budgets extends Fake implements BudgetRepository {
  double? limit = 3000;
  double used = 0;
  bool failed = false;

  @override
  Future<BudgetReport> report(int accountBookId, String periodType,
      {DateTime? now}) async {
    if (failed) throw StateError('offline');
    return BudgetReport(
        periodType: periodType,
        periodStart: now!,
        periodEnd: DateTime(now.year, now.month + 1),
        budget: limit == null
            ? null
            : Budget(accountBookId: 1, periodType: periodType, amount: limit!),
        categoryBudgets: const [],
        totalUsed: used,
        categoryUsage: const []);
  }
}

class _Wallets extends Fake implements WalletRepository {
  double balance = 16825.50;
  @override
  Future<List<Wallet>> list() async => [Wallet(name: '银行卡', balance: balance)];
}

class _Assets extends Fake implements AssetRepository {
  bool failed = false;
  List<UserAsset> entries = [
    UserAsset(name: '定期存款', value: 30000),
    UserAsset(name: '基金', value: 9800),
    UserAsset(name: '黄金', value: 4200),
  ];
  @override
  Future<List<UserAsset>> list() async {
    if (failed) throw StateError('offline');
    return entries;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const export = bool.fromEnvironment('STACK_PREVIEW');
  const preview = ValueKey('preview');
  setUpAll(() async {
    if (!export) return;
    final bytes =
        File(const String.fromEnvironment('HOME_FONT')).readAsBytesSync();
    await (FontLoader('HomePreview')
          ..addFont(Future.value(ByteData.sublistView(bytes))))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  for (final (name, size, scale) in [
    ('light', const Size(390, 844), 1.0),
    ('dark', const Size(390, 844), 1.0),
    ('compact', const Size(320, 568), 1.5),
  ]) {
    testWidgets('首页四卡、重试与玻璃月份按钮 $name', (tester) async {
      final previous = debugDisableShadows;
      try {
        if (export) debugDisableShadows = false;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues(
            {StackCardsConfig.prefKey: StackCardsConfig.all().encode()});
        final home =
            HomeController(_Ledger(), bookId: 1, month: DateTime(2026, 11));
        await home.refresh();
        final budget = _Budgets()..used = home.monthExpense;
        final wallets = _Wallets();
        final assets = _Assets();
        final theme = name == 'dark' ? AppTheme.dark() : AppTheme.light();
        await tester.pumpWidget(MultiProvider(
            providers: [
              Provider<BudgetRepository>.value(value: budget),
              Provider<WalletRepository>.value(value: wallets),
              Provider<AssetRepository>.value(value: assets),
            ],
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: export
                    ? theme.copyWith(
                        textTheme:
                            theme.textTheme.apply(fontFamily: 'HomePreview'))
                    : theme,
                builder: (ctx, w) => MediaQuery(
                    data: MediaQuery.of(ctx)
                        .copyWith(textScaler: TextScaler.linear(scale)),
                    child: w!),
                home: Scaffold(
                    body: Builder(
                        builder: (context) => RepaintBoundary(
                            key: preview,
                            child: ColoredBox(
                                color: HomePalette.background(context),
                                child: ListenableBuilder(
                                    listenable: home,
                                    builder: (_, child) => Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              HomeTopBar(controller: home),
                                              SummaryStack(controller: home)
                                            ])))))))));
        await tester.pumpAndSettle();
        final date = find.byType(LiquidButton);
        Future<void> capture(String state) async {
          if (export) {
            await expectLater(find.byKey(preview),
                matchesGoldenFile('../build/home-ui/cards/$name-$state.png'));
          }
        }

        Future<void> refresh() async {
          await home.refresh();
          await tester.pumpAndSettle();
        }

        final colors = <Color?>{};
        for (final id in StackCardsConfig.all().visible) {
          final tab = find.text(StackCardsConfig.names[id]).last;
          await tester.ensureVisible(tab);
          await tester.tap(tab);
          await tester.pumpAndSettle();
          final card = find.byKey(ValueKey(id));
          final rect = tester.getRect(card);
          expect(rect.right, size.width - 20);
          expect(tester.getRect(date).right, rect.right);
          colors.add(tester
              .widget<Material>(find
                  .descendant(of: card, matching: find.byType(Material))
                  .first)
              .color);
          await capture(StackCardsConfig.ids[id]);
          if (id == StackCardsConfig.budget) {
            expect(find.text('剩余可用'), findsOneWidget);
            budget.used = 3810;
            await refresh();
            expect(find.text('已超支'), findsOneWidget);
            expect(find.text('127%'), findsOneWidget);
            await capture('over');
            budget.limit = null;
            await refresh();
            expect(find.text('设置月度预算'), findsOneWidget);
            await capture('unset');
            budget.failed = true;
            await refresh();
            await capture('budget-error');
            budget.failed = false;
            budget.limit = 999999999;
            await tester.tap(find.text('预算加载失败'));
            await tester.pumpAndSettle();
            expect(find.text('剩余可用'), findsOneWidget);
          }
          if (id == StackCardsConfig.asset) {
            expect(find.text('定期存款'), findsOneWidget);
            assets.entries = [];
            wallets.balance = 0;
            await refresh();
            expect(find.text('流动资产'), findsOneWidget);
            await capture('zero');
            assets.failed = true;
            await refresh();
            await capture('asset-error');
            assets.failed = false;
            await tester.tap(find.text('资产加载失败，重试'));
            await tester.pumpAndSettle();
            expect(find.text('流动资产'), findsOneWidget);
          }
        }
        expect(colors, hasLength(4));
        await tester.tap(date);
        await tester.pumpAndSettle();
        expect(find.text('选择年月'), findsOneWidget);
        await tester.tap(find.text('本月'));
        await tester.pumpAndSettle();
        final wheels = find.byType(ListWheelScrollView);
        expect(wheels, findsNWidgets(2));
        (tester.widget<ListWheelScrollView>(wheels.last).controller!
                as FixedExtentScrollController)
            .jumpToItem(8);
        await tester.pumpAndSettle();
        await tester.tap(find.text('确定'));
        await tester.pumpAndSettle();
        expect(home.month, DateTime(DateTime.now().year, 9));
      } finally {
        debugDisableShadows = previous;
      }
    });
  }
}
