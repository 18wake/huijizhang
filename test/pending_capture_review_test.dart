import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/state/custom_categories.dart';
import 'package:huijizhang/ui/common/pending_capture_review.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Transactions extends Fake implements TransactionRepository {}

class _Books extends Fake implements AccountBookRepository {}

void main() {
  testWidgets('待确认弹窗默认折叠，选择和重新展开自定义分类不丢失', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      'custom_categories.1': ['稿酬|star'],
    });
    const channel = MethodChannel('com.huijizhang.huiwanji/auto_record');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'getPending') return null;
      return jsonEncode([
        {
          'action': 'review',
          'title': '微信支付',
          'text': '已付款 38.50 元',
          'ruleAmount': 38.5,
          'category': 'restaurant',
        },
      ]);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final categories = await CustomCategories.load();
    addTearDown(categories.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: categories,
      child: const MaterialApp(home: Scaffold(body: Text('账单'))),
    ));
    final review = showPendingCaptureReview(tester.element(find.text('账单')),
        transactions: _Transactions(), books: _Books());
    await tester.pumpAndSettle();
    expect(find.text('新建分类'), findsNothing);
    expect(find.text('记账').hitTestable(), findsOneWidget);
    Future<void> tap(String title) async {
      await tester.tap(find.text(title).last);
      await tester.pumpAndSettle();
    }

    await tap('支出 · 餐饮');
    expect(find.text('新建分类').hitTestable(), findsOneWidget);
    await tap('收入');
    await tester.tap(find.byType(DropdownButton<CategoryDef>));
    await tester.pumpAndSettle();
    await tap('稿酬');
    expect(find.text('新建分类'), findsNothing);
    await tap('收入 · 稿酬');
    expect(find.text('稿酬'), findsOneWidget);
    await tap('稍后');
    await review;
    expect(tester.takeException(), isNull);
  });
}
