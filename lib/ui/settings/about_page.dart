import 'package:flutter/material.dart';

import '../../state/settings_controller.dart';
import '../home/home_palette.dart';
import 'changelog_page.dart';
import 'open_source_page.dart';

/// 关于 · 「汇记账」一级页（问题③）。
///
/// 设置页只保留「汇记账」一行；点进来本页展示应用图标 / 名字 / 版本 / 简介，
/// 「开源与致谢」作为本页的**二级菜单**（点进去才显示开源项目列表）。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('汇记账')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        children: <Widget>[
          // ── 应用信息卡 ──
          Card(
            color: HomePalette.tint(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              child: Column(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/icons/app_icon.png',
                      width: 76,
                      height: 76,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '汇记账',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '版本 ${SettingsController.appVersion}',
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'MIT 开源',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // ── 二级入口 ──
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: Icon(
                    Icons.favorite_outline,
                    size: 22,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: const Text('开源与致谢'),
                  subtitle: const Text('flutter_miuix、sqflite、provider 等开源项目'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const OpenSourcePage(),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: Icon(
                    Icons.history_outlined,
                    size: 22,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: const Text('更新日志'),
                  subtitle: const Text('查看各版本改动记录'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ChangelogPage(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
