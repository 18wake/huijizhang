import 'package:flutter/material.dart';

import '../../state/settings_controller.dart';
import '../home/home_palette.dart';
import 'settings_kit.dart';

/// 关于 · 开源与致谢（第三级内容）。
///
/// 一级是「汇记账」应用信息（图标 / 名字 / 版本号），二级是「开源与致谢」入口，
/// 本页列出所有用到的开源项目与许可以致谢。
class OpenSourcePage extends StatelessWidget {
  const OpenSourcePage({super.key});

  static const List<_OssEntry> _entries = <_OssEntry>[
    _OssEntry('flutter_miuix', 'Apache-2.0', 'MIUI 风格 UI 组件库（卡片 / 开关 / 弹层）'),
    _OssEntry('sqflite', 'BSD 2-Clause', '本地 SQLite 数据库，账单数据唯一存储'),
    _OssEntry('provider', 'MIT', '状态管理（主页 / 账本 / 自动记账控制器）'),
    _OssEntry('shared_preferences', 'BSD 3-Clause', '轻量偏好存储（主题 / 密码锁 / 设置项）'),
    _OssEntry('table_calendar', 'Apache-2.0', '日历账本的日历组件'),
    _OssEntry('lunar', 'MIT', '农历与节气显示'),
    _OssEntry('flutter_svg', 'MIT', 'SVG 图标渲染'),
    _OssEntry('Fluent Emoji（Microsoft）', 'MIT', '彩色分类 / 菜单图标库'),
    _OssEntry('path_provider', 'BSD 3-Clause', '应用文档目录（备份 / 图片存储）'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SettingsScreen(
        title: '开源与致谢',
        body: ListView(padding: settingsInsets, children: [
          SettingsNotice(Icons.code_rounded,
              '汇记账 ${SettingsController.appVersion} 以 MIT 协议开源。感谢以下项目的贡献者。'),
          SettingsGroup(title: '开源项目', indent: 16, children: [
            for (final entry in _entries)
              Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 5,
                            children: [
                              Text(entry.name,
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600)),
                              DecoratedBox(
                                  decoration: BoxDecoration(
                                      color: HomePalette.tint(context),
                                      borderRadius: BorderRadius.circular(7)),
                                  child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 3),
                                      child: Text(entry.license,
                                          style: TextStyle(
                                              color:
                                                  HomePalette.accent(context),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600)))),
                            ]),
                        const SizedBox(height: 5),
                        Text(entry.purpose,
                            style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 13,
                                height: 1.4)),
                      ])),
          ]),
        ]));
  }
}

class _OssEntry {
  const _OssEntry(this.name, this.license, this.purpose);

  final String name;
  final String license;
  final String purpose;
}
