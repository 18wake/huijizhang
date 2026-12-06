import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_icons.dart';
import '../../state/custom_categories.dart';
import '../../state/settings_controller.dart';
import '../home/home_palette.dart';

/// 图标包选择器：彩色经典（Fluent Emoji）/ 简约浅蓝（Material Symbols）。
///
/// 两个包各以「餐饮」图标作为展示样本，点选即全局切换：
/// App 内图标经 AppIcons.packNotifier 原地重绘，支付悬浮窗的 PNG 镜像
/// 通过 CustomCategories.syncMirror() 按新包重新栅格化。
///
/// 放在独立文件里，避免和 settings_page.dart 的大段代码一起被编辑器旧缓冲区覆盖。
class IconPackPicker extends StatelessWidget {
  const IconPackPicker({super.key});

  static const Map<IconPack, (String, String)> _meta =
      <IconPack, (String, String)>{
    IconPack.fluent: ('彩色经典', 'Fluent Emoji · 全彩扁平'),
    IconPack.material: ('简约浅蓝', 'Material Symbols · 单色'),
    IconPack.line: ('清晰线条', '蓝色线条'),
  };

  @override
  Widget build(BuildContext context) {
    final current = context.watch<SettingsController>().iconPack;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.palette_outlined,
                  size: 18,
                  color: Color(0xFF0EA5E9),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '图标包',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '切换分类与功能图标的整体风格',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final pack in IconPack.values)
                  SizedBox(
                    width: (constraints.maxWidth - 16) / 3,
                    child: _option(context, pack, current == pack, scheme),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _option(
    BuildContext context,
    IconPack pack,
    bool selected,
    ColorScheme scheme,
  ) {
    final (name, desc) = _meta[pack]!;
    final accent = HomePalette.accent(context);
    return InkWell(
      onTap: () => _pick(context, pack),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.08) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? accent
                : scheme.onSurfaceVariant.withValues(alpha: 0.25),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          children: <Widget>[
            SizedBox(
              width: 44,
              height: 44,
              child: Center(child: _showcase(pack)),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Flexible(
                    child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? accent : scheme.onSurface,
                  ),
                )),
                if (selected) ...<Widget>[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.check_circle,
                    size: 14,
                    color: accent,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              desc,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 展示样本：两个包统一用「餐饮」图标，直观对比同 key 的两套视觉。
  Widget _showcase(IconPack pack) {
    if (pack == IconPack.line) {
      return const CategoryIcon(
          name: 'hamburger',
          size: 40,
          iconPack: IconPack.line,
          lineBadge: true);
    }
    if (pack == IconPack.material) {
      return SvgPicture.asset(
        'assets/icons/material/hamburger.svg',
        width: 40,
        height: 40,
        colorFilter: const ColorFilter.mode(
          AppIcons.materialTint,
          BlendMode.srcIn,
        ),
      );
    }
    return SvgPicture.asset(
      'assets/icons/fluent/hamburger.svg',
      width: 40,
      height: 40,
    );
  }

  void _pick(BuildContext context, IconPack pack) {
    final settings = context.read<SettingsController>();
    if (settings.iconPack == pack) return;
    settings.iconPack = pack;
    // 悬浮窗 PNG 镜像按新包重新栅格化（App 内图标经 packNotifier 原地刷新）。
    unawaited(context.read<CustomCategories>().syncMirror());
  }
}
