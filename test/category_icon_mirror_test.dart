import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/app_icons.dart';
import 'package:huijizhang/data/services/category_icon_mirror.dart';

/// 回归：切换图标包后，悬浮窗 PNG 镜像不能是全透明图。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<int> opaquePixels(Uint8List png) async {
    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    final data =
        await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final raw = data!.buffer.asUint8List();
    var count = 0;
    for (var i = 3; i < raw.length; i += 4) {
      if (raw[i] > 8) count++;
    }
    frame.image.dispose();
    codec.dispose();
    return count;
  }

  for (final pack in IconPack.values) {
    test('$pack 包分类图标镜像非空白', () async {
      AppIcons.packNotifier.value = pack;
      final png = await CategoryIconMirror.rasterize('hamburger');
      expect(png, isNotNull, reason: '$pack 栅格化失败');
      final opaque = await opaquePixels(png!);
      expect(opaque, greaterThan(100),
          reason: '$pack 产出了全透明 PNG（悬浮窗图标会消失）');
    });
  }
}
