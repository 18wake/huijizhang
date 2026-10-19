import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 一言（[hitokoto.cn](https://hitokoto.cn)，MIT 开源项目）：
/// 随机一句文艺短语，侧边栏标题下与首页月份位置共用同一句（同一时刻全局一致）。
///
/// 离线兜底：启动先读本机缓存，拉取失败或无网络时使用内置备用句；
/// 拉取成功后写缓存，下次冷启动无网也有句子可看。
class HitokotoService extends ChangeNotifier {
  HitokotoService(this._prefs) {
    _restore();
  }

  static const String _cacheKey = 'hitokoto.current';
  static const Duration _timeout = Duration(seconds: 8);

  /// 内置备用句（无网无缓存时的兜底，保持文艺调性）。
  static const List<List<String>> _fallbackQuotes = <List<String>>[
    <String>['生活明朗，万物可爱。', '佚名'],
    <String>['愿你眼中总有光芒，活成你想要的模样。', '佚名'],
    <String>['把每一天都当作生命中的最后一天去生活。', '佚名'],
    <String>['凡是过往，皆为序章。', '莎士比亚'],
    <String>['且将新火试新茶，诗酒趁年华。', '苏轼'],
    <String>['山中何事？松花酿酒，春水煎茶。', '张可久'],
  ];

  final SharedPreferences _prefs;

  String _text = '';
  String _source = '';
  bool _loading = false;

  /// 当前句子。
  String get text => _text;

  /// 出处。
  String get source => _source;

  /// 是否正在拉取。
  bool get loading => _loading;

  /// 展示文案：「句子」；出处单独小字。
  String get display => _text.isEmpty ? '' : _text;

  static Future<HitokotoService> load() async =>
      HitokotoService(await SharedPreferences.getInstance());

  void _restore() {
    final cached = _prefs.getString(_cacheKey);
    if (cached != null && cached.contains('|')) {
      final parts = cached.split('|');
      _text = parts.first;
      _source = parts.sublist(1).join('|');
    } else {
      _useFallback();
    }
  }

  void _useFallback() {
    final pick = DateTime.now().millisecondsSinceEpoch % _fallbackQuotes.length;
    _text = _fallbackQuotes[pick][0];
    _source = _fallbackQuotes[pick][1];
  }

  /// 拉取新句子（启动调用一次即可；失败保留当前句）。
  Future<void> refresh() async {
    if (_loading) {
      return;
    }
    _loading = true;
    notifyListeners();
    try {
      final client = HttpClient()..connectionTimeout = _timeout;
      final request =
          await client.getUrl(Uri.parse('https://v1.hitokoto.cn/?encode=json'))
              .timeout(_timeout);
      final response = await request.close().timeout(_timeout);
      final body = await response.transform(utf8.decoder).join().timeout(_timeout);
      client.close(force: true);
      final json = jsonDecode(body) as Map<String, dynamic>;
      final text = (json['hitokoto'] ?? '') as String;
      if (text.trim().isNotEmpty) {
        _text = text.trim();
        _source = ((json['from'] ?? '') as String).trim();
        await _prefs.setString(
            _cacheKey, '$_text|$_source');
      }
    } catch (_) {
      // 无网络 / 超时 / 解析失败：保留现有句子（缓存或内置备用句）。
    }
    _loading = false;
    notifyListeners();
  }
}
