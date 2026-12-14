import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// 存钱计划图片服务：系统图片选择器挑图 → 拷贝到应用私有目录 → 返回本地绝对路径。
///
/// 全程本地，不联网、不上传；取消选择返回 null。
class ImagePickService {
  ImagePickService._();

  static const MethodChannel _channel =
      MethodChannel('com.huijizhang.huiwanji/auto_record');

  /// 图片子目录（应用私有文档目录下）。
  static const String dirName = 'savings_images';

  /// 打开系统图片选择器（支持多选）。返回持久化后的绝对路径列表。
  static Future<List<String>?> pickImages(
      {bool single = false, void Function(String)? onError}) async {
    try {
      final raw = await _channel
          .invokeMethod<List<Object?>>('pickImageFiles', {'single': single});
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory('${docs.path}${Platform.pathSeparator}$dirName');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      final paths = <String>[];
      var seq = DateTime.now().millisecondsSinceEpoch;
      for (final item in raw.take(single ? 1 : raw.length)) {
        if (item is! Map) {
          continue;
        }
        final map = item.cast<String, Object?>();
        final bytes = map['bytes'];
        if (bytes is! List<int>) {
          continue;
        }
        final name = (map['name'] as String?) ?? 'image.bin';
        final file = File(
          '${dir.path}${Platform.pathSeparator}img_$seq${_extOf(name)}',
        );
        await file.writeAsBytes(bytes, flush: true);
        paths.add(file.path);
        seq += 1;
      }
      return paths.isEmpty ? null : paths;
    } on PlatformException {
      onError?.call('未能读取图片，请重新选择本机截图');
      return null;
    } on MissingPluginException {
      onError?.call('当前设备不支持图片选择');
      return null;
    } on FileSystemException {
      onError?.call('截图保存失败，请检查可用空间');
      return null;
    }
  }

  /// 删除一张已保存的图片（尽力而为）。
  static Future<void> deleteImage(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // 忽略：文件可能已被系统清理
    }
  }

  static String _extOf(String name) {
    final i = name.lastIndexOf('.');
    if (i <= 0 || i == name.length - 1 || name.length - i > 5) {
      return '.img';
    }
    return name.substring(i).toLowerCase();
  }
}
