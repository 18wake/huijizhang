import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/theme/app_theme.dart';
import 'package:huijizhang/ui/home/widgets/net_asset_card.dart';

void main() {
  for (final dark in [false, true]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('资产卡亮暗主题与长内容 dark=$dark scale=$scale', (tester) async {
        await tester.pumpWidget(MaterialApp(
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: Scaffold(
                body: Center(
                    child: SizedBox(
                        width: 280,
                        height: 190 + (scale - 1) * 58,
                        child: const Material(
                            child: NetAssetCard(
                                compact: true,
                                liquid: 6800,
                                total: 28600,
                                entries: [
                              AssetEntry('长期投资资产账户名称非常长', 15000),
                              AssetEntry('储蓄', 6800),
                              AssetEntry('其他', 1000)
                            ])))))));
        await tester.pumpAndSettle();
        expect(find.text('总资产'), findsOneWidget);
        expect(find.text('¥28,600.00'), findsOneWidget);
        expect(find.bySemanticsLabel('流动资产占总资产 24%'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
  testWidgets('总额为零时不显示比例', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 300,
                height: 190,
                child: NetAssetCard(compact: true, liquid: 0, total: 0)))));
    expect(find.bySemanticsLabel('资产概览'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
