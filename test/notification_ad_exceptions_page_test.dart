import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/data/services/notification_ad_exceptions.dart';
import 'package:huijizhang/ui/settings/notification_ad_exceptions_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('编辑例外时不能覆盖另一个已配置应用', (tester) async {
    const alipay = 'com.eg.android.AlipayGphone';
    const wechat = 'com.tencent.mm';
    final initial = jsonEncode(<String, List<String>>{
      alipay: const <String>['积分'],
      wechat: const <String>['红包'],
    });
    SharedPreferences.setMockInitialValues(<String, Object>{
      NotificationAdExceptions.key: initial,
    });

    await tester.pumpWidget(const MaterialApp(
      home: NotificationAdExceptionsPage(),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('支付宝'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('微信支付').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(find.text('该应用已经有例外配置'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(NotificationAdExceptions.key), initial);
  });
}
