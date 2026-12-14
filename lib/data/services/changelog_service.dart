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

  /// 发布和应用内更新日志共用主仓库的同一份文件。
  static const String sourceRepo = '18wake/huijizhang';
  static const String assetPath = 'CHANGELOG.md';
  static const List<String> _sources = <String>[
    'https://raw.githubusercontent.com/$sourceRepo/main/$assetPath',
    'https://api.github.com/repos/$sourceRepo/contents/$assetPath',
  ];
  static const String _cacheKey = 'changelog.github.text';
  static const String _timeKey = 'changelog.github.time';
  static const Duration _timeout = Duration(seconds: 6);

  // 升级后，旧缓存或尚未刷新的 CDN 可能缺少随包发布的版本。
  static final _heading = RegExp(r'^## v\d+(?:\.\d+)+', multiLine: true);

  static bool _includesBundledRelease(String text, String bundled) {
    final version = _heading.firstMatch(bundled)?.group(0);
    return version != null &&
        _heading.allMatches(text).any((match) => match.group(0) == version);
  }

  /// 立即返回可展示内容（不等待网络）。
  static Future<ChangelogData> load() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    final cachedAt = _parseTime(prefs.getString(_timeKey));
    final bundled = await rootBundle.loadString(assetPath);
    if (cached != null && _includesBundledRelease(cached, bundled)) {
      return ChangelogData(
        text: cached,
        online: false,
        cached: true,
        fetchedAt: cachedAt,
      );
    }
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

  /// 依次尝试主仓库直链与 GitHub API 原始内容。
  static Future<String?> _fetchOnline() async {
    final bundled = await rootBundle.loadString(assetPath);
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
        if (_includesBundledRelease(body, bundled)) {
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
