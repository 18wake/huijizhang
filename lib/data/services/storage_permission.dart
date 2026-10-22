import 'package:flutter/services.dart';

/// 备份目录（内部存储 /huiji）所需的「所有文件访问」权限。
///
/// Android 11+ 对 /storage/emulated/0 根目录的读写需要 MANAGE_EXTERNAL_STORAGE
/// （MIUI 设置里显示为「所有文件访问」）；Android 10 及以下用 WRITE_EXTERNAL_STORAGE。
class StoragePermission {
  StoragePermission._();

  static const MethodChannel _channel =
      MethodChannel('com.huijizhang.huiwanji/auto_record');

  /// 权限是否已授予（未授权不能导出 / 导入备份）。
  static Future<bool> isGranted() async {
    try {
      final ok = await _channel.invokeMethod<bool>('isExternalStorageManager');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 跳系统「所有文件访问」授权页。
  static Future<void> request() async {
    try {
      await _channel.invokeMethod<bool>('openAllFilesAccessSettings');
    } catch (_) {}
  }
}