import 'package:flutter/material.dart';

import 'settings_kit.dart';
import '../home/home_palette.dart';
import '../../core/utils/formatters.dart';
import '../../data/services/changelog_service.dart';

/// 更新日志页：内容取自 GitHub 仓库 CHANGELOG.md，下拉或点右上角可刷新。
/// 拉取失败时显示上次缓存 / 随包内置版本，并在顶部标明来源。
class ChangelogPage extends StatefulWidget {
  const ChangelogPage({super.key});

  @override
  State<ChangelogPage> createState() => _ChangelogPageState();
}

class _ChangelogPageState extends State<ChangelogPage> {
  ChangelogData? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    // 先立即展示缓存 / 内置版本，再后台联网刷新，避免无网时白屏。
    final local = await ChangelogService.load();
    if (!mounted) return;
    setState(() {
      _data = local;
      _loading = false;
    });
    final fresh = await ChangelogService.refresh();
    if (!mounted) return;
    setState(() => _data = fresh);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final data = _data;
    return SettingsScreen(
      title: '更新日志',
      actions: <Widget>[
        IconButton(
          tooltip: '从 GitHub 刷新',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
      body: _loading && data == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: settingsInsets,
                physics: const AlwaysScrollableScrollPhysics(),
                children: <Widget>[
                  _sourceBanner(data),
                  const SizedBox(height: 10),
                  if (data != null) ..._render(data.text, scheme),
                ],
              ),
            ),
    );
  }

  Widget _sourceBanner(ChangelogData? data) {
    final String label;
    if (data == null) {
      label = '读取中';
    } else if (data.online) {
      label = '来源：GitHub · 刚刚更新';
    } else if (data.cached) {
      final at = data.fetchedAt;
      label = at == null
          ? '当前无法连接 GitHub · 显示上次缓存'
          : '当前无法连接 GitHub · 缓存于 ${Fmt.ymdhm(at)}';
    } else {
      label = '当前无法连接 GitHub · 显示随包内置版本';
    }
    return SettingsNotice(
        data?.online == true
            ? Icons.cloud_done_outlined
            : Icons.cloud_off_outlined,
        label);
  }

  List<Widget> _render(String text, ColorScheme scheme) {
    final groups = <Widget>[];
    String? title;
    var lines = <Widget>[];
    void commit() {
      if (title == null && lines.isEmpty) return;
      groups.add(Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SettingsGroup(children: [
            Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 7),
                            child: Text(title,
                                style: TextStyle(
                                    color: HomePalette.accent(context),
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700))),
                      ...lines,
                    ]))
          ])));
      lines = [];
    }

    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      if (line.startsWith('# ') || line.trim().isEmpty) continue;
      if (line.startsWith('## ')) {
        commit();
        title = line.substring(3).trim();
      } else {
        final heading = line.startsWith('### ');
        lines.add(Padding(
            padding: EdgeInsets.only(top: heading ? 8 : 4),
            child: Text(
                heading
                    ? line.substring(4)
                    : line.replaceFirst(RegExp(r'^- '), '• '),
                style: TextStyle(
                    fontSize: 13.5,
                    height: 1.55,
                    color: heading ? scheme.onSurface : scheme.onSurfaceVariant,
                    fontWeight:
                        heading ? FontWeight.w700 : FontWeight.normal))));
      }
    }
    commit();
    return groups;
  }
}
