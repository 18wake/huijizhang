import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/data/services/auto_record_service.dart';
import 'package:huijizhang/ui/settings/silent_record_preference.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final consent in [true, false]) {
    testWidgets('首次开启静默询问一次，重开后保留选择 $consent', (tester) async {
      SharedPreferences.setMockInitialValues({});
      Future<void> open() async {
        await tester.pumpWidget(const MaterialApp(
            home: Scaffold(body: Material(child: SilentRecordPreference()))));
        await tester.pumpAndSettle();
      }

      Future<void> tap(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await open();
      await tap('静默记账');
      expect(await AutoRecordService.isSilentRecordEnabled(), isFalse);
      await tap(consent ? '允许 AI 补分类' : '仅本地分类');
      expect(await AutoRecordService.isSilentRecordEnabled(), isTrue);
      expect(await AutoRecordService.silentAiConsent(), consent);
      await tap('静默记账');
      await tester.pumpWidget(const SizedBox());
      await open();
      await tap('静默记账');
      expect(find.text('允许 AI 补分类'), findsNothing);
      expect(await AutoRecordService.isSilentRecordEnabled(), isTrue);
      expect(await AutoRecordService.silentAiConsent(), consent);
      await tap('静默记账 AI 补分类');
      expect(await AutoRecordService.silentAiConsent(), !consent);
    });
  }
}
