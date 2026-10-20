import 'package:flutter/material.dart';

import '../../state/settings_controller.dart';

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
    return Scaffold(
      appBar: AppBar(title: const Text('开源与致谢')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    '汇记账 ${SettingsController.appVersion} 以 MIT 协议开源',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'github.com/18wake/huijizhang',
                    style: TextStyle(fontSize: 13, color: scheme.primary),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '本项目基于以下开源项目构建，谨向各项目作者致谢：',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: <Widget>[
                for (int i = 0; i < _entries.length; i++) ...<Widget>[
                  if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    title: Text(
                      _entries[i].name,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${_entries[i].purpose} · ${_entries[i].license}',
                      style: const TextStyle(fontSize: 12.5, height: 1.4),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _OssEntry {
  const _OssEntry(this.name, this.license, this.purpose);

  final String name;
  final String license;
  final String purpose;
}
