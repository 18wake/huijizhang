import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/constants/app_icons.dart';
import 'ai_service.dart';

/// 分类图标 PNG 镜像：把内置 / 自定义 / AI 生成的 SVG 图标栅格化成 PNG，
/// 写入原生 filesDir/cat_icons/，供支付悬浮窗（纯 Android View，无 Flutter
/// 引擎）直接用 BitmapFactory 渲染——这是悬浮窗里能看到 AI 图标的唯一通路。
class CategoryIconMirror {
  CategoryIconMirror._();

  static const MethodChannel _channel =
      MethodChannel('com.huijizhang.huiwanji/auto_record');

  static const int _px = 96;

  /// 镜像 [iconNames] 里的全部图标（自动去重；渲染失败的静默跳过）。
  static Future<void> sync(Iterable<String> iconNames) async {
    try {
      final icons = <String, String>{};
      for (final name in iconNames.toSet()) {
        if (name.isEmpty) continue;
        final png = await rasterize(name);
        if (png != null) icons[name] = base64Encode(png);
      }
      if (icons.isEmpty) return;
      await _channel.invokeMethod(
          'syncCategoryIcons', <String, Object?>{'json': jsonEncode(icons)});
    } catch (_) {}
  }

  /// 单个图标名 → ${_px}×${_px} PNG 字节；AI 占位未生成 / 渲染失败返回 null。
  static Future<Uint8List?> rasterize(String name) async {
    try {
      String? svg;
      ui.Color? tint;
      if (name.startsWith(AiIconRegistry.prefix) ||
          name.startsWith(AiIconRegistry.pendingPrefix)) {
        svg = AiIconRegistry.svgOf(name);
      } else {
        final resolved = AppIcons.has(name) ? name : AppIcons.fallback;
        final pack = AppIcons.pack;
        svg = AppIcons.lineSvg(resolved, iconPack: pack) ??
            await rootBundle
                .loadString(AppIcons.asset(resolved, iconPack: pack));
        final c = AppIcons.tintOf(resolved, iconPack: pack);
        tint = c == null ? null : ui.Color(c.toARGB32());
      }
      if (svg == null) return null;
      final info = await vg.loadPicture(SvgStringLoader(svg), null);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final size = info.size;
      final scale = size.width <= 0 || size.height <= 0
          ? 1.0
          : (_px * 0.86) /
              (size.width > size.height ? size.width : size.height);
      canvas.translate(
          (_px - size.width * scale) / 2, (_px - size.height * scale) / 2);
      canvas.scale(scale);
      if (tint != null) {
        // 品牌色 / 图标包着色：整层叠色滤镜（新版 drawPicture 不再收 paint 参数）。
        // bounds 必须为 null：saveLayer 的矩形是在「已 translate+scale」的局部
        // 坐标系里计算的，Material 图标 scale 仅 0.086，写死 96×96 会把图层裁到
        // 约 8×8 像素，产出全透明 PNG（悬浮窗图标消失）。
        final layer = ui.Paint()
          ..colorFilter = ui.ColorFilter.mode(tint, ui.BlendMode.srcIn);
        canvas.saveLayer(null, layer);
        canvas.drawPicture(info.picture);
        canvas.restore();
      } else {
        canvas.drawPicture(info.picture);
      }
      final image = await recorder.endRecording().toImage(_px, _px);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      info.picture.dispose();
      image.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }
}
