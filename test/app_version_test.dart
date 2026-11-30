import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/state/settings_controller.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  void packageVersion(String version, String code) =>
      PackageInfo.setMockInitialValues(
          appName: '汇记账',
          packageName: 'com.huijizhang.huiwanji',
          version: version,
          buildNumber: code,
          buildSignature: '');

  test('启动加载设置时必须读取实际安装包版本', () async {
    SettingsController.appVersion = 'v9.0.0.1125';
    packageVersion('9.0.4.1130', '26113004');
    await SettingsController.load();
    expect(SettingsController.appVersion, 'v9.0.4.1130');
  });

  test('安装包未提供版本时不显示上次版本', () async {
    SettingsController.appVersion = 'v9.0.0.1125';
    packageVersion('', '');
    await SettingsController.load();
    expect(SettingsController.appVersion, '未知');
  });
}
