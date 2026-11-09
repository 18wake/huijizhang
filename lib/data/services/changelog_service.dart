import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 更新日志内容 + 来源标记。
class ChangelogData {
  const ChangelogData({
    required this.text,
    required this.online,
    required this.cached,
    this.fetchedAt,
  });

  final String text;

  /// 本次是否成功从 GitHub 拉取。
  final bool online;

  /// 是否为上次成功拉取的缓存（区别于随包内置兜底）。
  final bool cached;

  final DateTime? fetchedAt;
}

/// 更新日志：从 GitHub 仓库的 CHANGELOG.md 拉取，成功后写本机缓存。
///
/// 读取分两步：[load] 立即给可展示的内容（缓存 / 随包内置），[refresh] 再联网
/// 刷新——避免无网络时白屏等待超时。若仓库为私有且未配置访问令牌，在线拉取
/// 会失败，此时始终有缓存或内置版本可用。
class ChangelogService {
  ChangelogService._();

  /// 日志源文件（放在 GitHub Pages 公开仓库，匿名可读）。
  static const String sourceRepo = '18wake/18wake.github.io';
  static const String sourcePath = 'huijizhang-changelog.md';
  static const List<String> _sources = <String>[
    'https://18wake.github.io/$sourcePath',
    'https://api.github.com/repos/$sourceRepo/contents/$sourcePath',
  ];
  static const String assetPath = 'CHANGELOG.md';
  static const String _cacheKey = 'changelog.github.text';
  static const String _timeKey = 'changelog.github.time';
  static const Duration _timeout = Duration(seconds: 6);

  /// 立即返回可展示内容（不等待网络）。
  static Future<ChangelogData> load() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    final cachedAt = _parseTime(prefs.getString(_timeKey));
    if (cached != null && cached.isNotEmpty) {
      return ChangelogData(
        text: cached,
        online: false,
        cached: true,
        fetchedAt: cachedAt,
      );
    }
    final bundled = await rootBundle.loadString(assetPath);
    return ChangelogData(
      text: bundled,
      online: false,
      cached: false,
    );
  }

  /// 联网刷新：成功返回在线内容并写缓存；失败回退到 [load] 的结果。
  static Future<ChangelogData> refresh() async {
    final prefs = await SharedPreferences.getInstance();
    final online = await _fetchOnline();
    if (online != null) {
      await prefs.setString(_cacheKey, online);
      await prefs.setString(_timeKey, DateTime.now().toIso8601String());
      return ChangelogData(
        text: online,
        online: true,
        cached: false,
        fetchedAt: DateTime.now(),
      );
    }
    return load();
  }

  static DateTime? _parseTime(String? raw) =>
      raw == null ? null : DateTime.tryParse(raw);

  /// 依次尝试 GitHub Pages 直链与 GitHub API 原始内容；任一成功即返回。
  static Future<String?> _fetchOnline() async {
    for (final url in _sources) {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = _timeout;
        final request = await client.getUrl(Uri.parse(url)).timeout(_timeout);
        final headers = <String, String>{'User-Agent': 'huijizhang-app'};
        // contents API 用 raw 媒体类型直接拿正文，避免解析 base64
        if (url.contains('api.github.com')) {
          headers['Accept'] = 'application/vnd.github.raw+json';
        }
        for (final entry in headers.entries) {
          request.headers.set(entry.key, entry.value, preserveHeaderCase: true);
        }
        final response = await request.close().timeout(_timeout);
        if (response.statusCode != 200) continue;
        final body =
            await response.transform(utf8.decoder).join().timeout(_timeout);
        // 防拿到 404 页面 / 无关内容
        if (body.contains('## v') && body.length > 40) {
          return body.trim();
        }
      } catch (_) {
        // 无网络 / 超时 / DNS 失败：交给下一个源，最终由缓存与内置兜底
      } finally {
        client?.close(force: true);
      }
    }
    return null;
  }
}
