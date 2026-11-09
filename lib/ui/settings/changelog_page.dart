import 'package:flutter/material.dart';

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
    return Scaffold(
      appBar: AppBar(
        title: const Text('更新日志'),
        actions: <Widget>[
          IconButton(
            tooltip: '从 GitHub 刷新',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading && data == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: <Widget>[
                  _sourceBanner(context, data, scheme),
                  const SizedBox(height: 10),
                  if (data != null) ..._render(data.text, scheme),
                ],
              ),
            ),
    );
  }

  Widget _sourceBanner(
      BuildContext context, ChangelogData? data, ColorScheme scheme) {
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            data?.online == true ? Icons.cloud_done_outlined : Icons.cloud_off,
            size: 16,
            color: scheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
          if (_loading)
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }

  /// 轻量排版：`## ` 行作版本标题，其余按正文渲染（不引入 Markdown 依赖）。
  List<Widget> _render(String text, ColorScheme scheme) {
    final widgets = <Widget>[];
    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: 6));
      } else if (line.startsWith('## ')) {
        widgets.add(const SizedBox(height: 10));
        widgets.add(Text(
          line.substring(3).trim(),
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: scheme.primary,
          ),
        ));
        widgets.add(const SizedBox(height: 4));
      } else if (line.startsWith('# ')) {
        // 文档一级标题不重复展示
        continue;
      } else {
        widgets.add(Text(
          line,
          style: TextStyle(
            fontSize: 13,
            height: 1.6,
            color: scheme.onSurfaceVariant,
          ),
        ));
      }
    }
    return widgets;
  }
}
