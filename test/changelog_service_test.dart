import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/data/services/changelog_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('升级后旧缓存缺少当前版本时展示随包日志', () async {
    SharedPreferences.setMockInitialValues({
      'changelog.github.text': '## v9.0.2.1105\n旧版更新',
    });
    final result = await ChangelogService.load();
    expect(result.cached, isFalse);
    expect(
        result.text, await rootBundle.loadString(ChangelogService.assetPath));
  });

  test('缓存包含随包版本和后续更新时保留后续内容', () async {
    final bundled = await rootBundle.loadString(ChangelogService.assetPath);
    final newer = '## v99.0.0.0101\n后续更新\n$bundled';
    SharedPreferences.setMockInitialValues({'changelog.github.text': newer});
    final result = await ChangelogService.load();
    expect(result.cached, isTrue);
    expect(result.text, newer);
  });
}
