import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/state/home_controller.dart';
import 'package:huijizhang/ui/calendar/calendar_ledger_page.dart';

class _Ledger extends Fake implements TransactionRepository {
  @override
  Future<List<Transaction>> byMonth(DateTime month, {int? bookId}) async => [
        Transaction(
            categoryName: '餐饮',
            categoryIcon: 'restaurant',
            amount: 38,
            type: 0,
            sourcePlatform: '',
            billTime: DateTime(month.year, month.month, 1),
            accountBookId: 1)
      ];
}

void main() {
  testWidgets('日历只显示公历和每日结余', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _Ledger();
    final home = HomeController(repo, bookId: 1, month: DateTime(2026, 11));
    await tester.pumpWidget(MultiProvider(
        providers: [
          Provider<TransactionRepository>.value(value: repo),
          ChangeNotifierProvider<HomeController>.value(value: home)
        ],
        child: MaterialApp(
            home: CalendarLedgerPage(initialDate: DateTime(2026, 11, 1)))));
    await tester.pumpAndSettle();
    expect(find.text('本月结余'), findsOneWidget);
    expect(find.text('初一'), findsNothing);
    expect(find.text('-38.00'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    home.dispose();
  });
}
