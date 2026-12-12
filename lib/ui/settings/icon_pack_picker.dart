import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_icons.dart';
import '../../state/custom_categories.dart';
import '../../state/settings_controller.dart';
import '../home/home_palette.dart';

class AppearancePicker extends StatelessWidget {
  const AppearancePicker({super.key});
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    return _PreviewChoices<ThemeMode>(
      title: '暗黑模式',
      selected: settings.themeMode,
      choices: const {
        ThemeMode.light: '浅色',
        ThemeMode.dark: '深色',
        ThemeMode.system: '跟随系统'
      },
      onSelect: (mode) => settings.themeMode = mode,
      preview: (mode) => SizedBox(
          height: 48,
          width: 80,
          child: CustomPaint(painter: _ThemeSample(mode))),
    );
  }
}

class IconPackPicker extends StatelessWidget {
  const IconPackPicker({super.key});
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    return _PreviewChoices<IconPack>(
      title: '图标包',
      selected: settings.iconPack,
      choices: const {
        IconPack.fluent: '彩色经典',
        IconPack.material: '简约浅蓝',
        IconPack.line: '清晰线条'
      },
      onSelect: (pack) {
        if (settings.iconPack == pack) return;
        settings.iconPack = pack;
        unawaited(context.read<CustomCategories>().syncMirror());
      },
      preview: (pack) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final name in ['hamburger', 'bus', 'shopping-bags'])
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: CategoryIcon(name: name, iconPack: pack, size: 23)),
          ])),
    );
  }
}

class _PreviewChoices<T> extends StatelessWidget {
  const _PreviewChoices(
      {required this.title,
      required this.selected,
      required this.choices,
      required this.preview,
      required this.onSelect});
  final String title;
  final T selected;
  final Map<T, String> choices;
  final Widget Function(T) preview;
  final ValueChanged<T> onSelect;
  @override
  Widget build(BuildContext context) {
    final accent = HomePalette.accent(context);
    final large = MediaQuery.textScalerOf(context).scale(12) * 4 + 34 >
        (MediaQuery.sizeOf(context).width - 76) / 3;
    return Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          IntrinsicHeight(
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                for (final (i, entry) in choices.entries.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                      child: Semantics(
                          selected: entry.key == selected,
                          button: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(13),
                            onTap: () => onSelect(entry.key),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              decoration: BoxDecoration(
                                  color: entry.key == selected
                                      ? HomePalette.tint(context)
                                      : HomePalette.background(context),
                                  border: Border.all(
                                      color: entry.key == selected
                                          ? accent
                                          : HomePalette.border(context),
                                      width: 1.35),
                                  borderRadius: BorderRadius.circular(13)),
                              padding: EdgeInsets.symmetric(
                                  horizontal: large ? 2 : 5, vertical: 9),
                              child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    ExcludeSemantics(child: preview(entry.key)),
                                    const SizedBox(height: 7),
                                    Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          if (entry.key == selected &&
                                              !large) ...[
                                            Icon(Icons.check_circle_rounded,
                                                color: accent, size: 14),
                                            const SizedBox(width: 3)
                                          ],
                                          Flexible(
                                              child: Text(entry.value,
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          entry.key == selected
                                                              ? FontWeight.w700
                                                              : FontWeight.w500,
                                                      color:
                                                          entry.key == selected
                                                              ? accent
                                                              : null))),
                                        ]),
                                  ]),
                            ),
                          ))),
                ],
              ])),
        ]));
  }
}

class _ThemeSample extends CustomPainter {
  const _ThemeSample(this.mode);
  final ThemeMode mode;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 80, size.height / 48);
    void draw(bool dark) {
      void rect(double x, double y, double w, double h, double r, Color color) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
            Paint()..color = color);
      }

      rect(1, 0, 78, 48, 7,
          dark ? const Color(0xff192338) : const Color(0xffdae4fa));
      rect(6, 5, 68, 20, 4,
          dark ? const Color(0xff3954a1) : const Color(0xff315eea));
      rect(11, 10, 15, 2, 1, Colors.white60);
      rect(11, 15, 25, 5, 2, Colors.white);
      rect(6, 29, 68, 14, 4, dark ? const Color(0xff2d3a56) : Colors.white);
      rect(10, 32, 8, 8, 4, const Color(0xff7da6ff));
      rect(22, 34, 18, 3, 1.5, dark ? Colors.white54 : const Color(0xffb1bfd8));
      rect(55, 34, 14, 3, 1.5, const Color(0xff44beaa));
    }

    draw(mode == ThemeMode.dark);
    if (mode == ThemeMode.system) {
      canvas.save();
      canvas.clipPath(Path()
        ..moveTo(47, 0)
        ..lineTo(80, 0)
        ..lineTo(80, 48)
        ..lineTo(33, 48)
        ..close());
      draw(true);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ThemeSample oldDelegate) => mode != oldDelegate.mode;
}
