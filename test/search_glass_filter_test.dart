import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:fluid_glass/fluid_glass.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/ui/search/search_page.dart';

class _SearchRepository extends Fake implements TransactionRepository {
  final List<int?> types = [];
  @override
  Future<List<Transaction>> search(
      {String? keyword,
      DateTime? from,
      DateTime? to,
      int? type,
      int? bookId,
      List<int>? reimburseStatuses,
      int limit = 200}) async {
    types.add(type);
    return [];
  }
}

void main() {
  testWidgets('玻璃筛选支持点按和拖拽切换', (tester) async {
    final repository = _SearchRepository();
    await tester.pumpWidget(Provider<TransactionRepository>.value(
        value: repository, child: const MaterialApp(home: SearchPage())));
    await tester.pumpAndSettle();
    var bar = tester.getRect(find.byType(LiquidBottomTabs).first);
    await tester.tapAt(Offset(bar.left + bar.width * 2.5 / 4, bar.center.dy));
    await tester.pumpAndSettle();
    expect(repository.types.last, 1);
    expect(
        tester
            .widget<LiquidBottomTabs>(find.byType(LiquidBottomTabs).first)
            .selectedTabIndex,
        2);
    bar = tester.getRect(find.byType(LiquidBottomTabs).first);
    final start = Offset(bar.left + bar.width * 2.5 / 4, bar.center.dy);
    await tester.dragFrom(start, Offset(-bar.width / 4, 0));
    await tester.pumpAndSettle();
    expect(repository.types.last, 0);
    expect(
        tester
            .widget<LiquidBottomTabs>(find.byType(LiquidBottomTabs).first)
            .selectedTabIndex,
        1);
  });
}
