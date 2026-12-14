import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/categories.dart';
import 'ai_prompts.dart';
import 'notification_parser.dart';

/// AI 增强配置（设置 → AI 增强 里填写：提供商名称 + Token + 接口地址 + 模型名）。
///
/// 只调用 OpenAI 兼容的 `chat/completions` 接口，凭据仅存本机 SharedPreferences。
class AiConfig {
  const AiConfig({
    this.enabled = false,
    this.provider = '',
    this.baseUrl = '',
    this.token = '',
    this.model = '',
  });

  final bool enabled;
  final String provider;
  final String baseUrl;
  final String token;
  final String model;

  /// 三要素（接口地址 / Token / 模型名）都填了即算「已配置」，
  /// 与「AI 增强」开关无关——避免「填完保存却提示未完整」的误导。
  bool get configured =>
      baseUrl.isNotEmpty && token.isNotEmpty && model.isNotEmpty;

  /// 配置完整且开关打开才实际可用。
  bool get usable => enabled && configured;

  /// 常见提供商预设：填名称自动补接口地址与推荐模型。
  static const Map<String, Map<String, String>> presets =
      <String, Map<String, String>>{
    'deepseek': {
      'base': 'https://api.deepseek.com/v1',
      'model': 'deepseek-chat'
    },
    'openai': {'base': 'https://api.openai.com/v1', 'model': 'gpt-4o-mini'},
    'moonshot': {
      'base': 'https://api.moonshot.cn/v1',
      'model': 'moonshot-v1-8k'
    },
    'kimi': {'base': 'https://api.moonshot.cn/v1', 'model': 'moonshot-v1-8k'},
    'zhipu': {
      'base': 'https://open.bigmodel.cn/api/paas/v4',
      'model': 'glm-4-flash'
    },
    'glm': {
      'base': 'https://open.bigmodel.cn/api/paas/v4',
      'model': 'glm-4-flash'
    },
    'qwen': {
      'base': 'https://dashscope.aliyuncs.com/compatible-mode/v1',
      'model': 'qwen-turbo'
    },
    '千问': {
      'base': 'https://dashscope.aliyuncs.com/compatible-mode/v1',
      'model': 'qwen-turbo'
    },
    'doubao': {
      'base': 'https://ark.cn-beijing.volces.com/api/v3',
      'model': 'doubao-lite-4k'
    },
    '豆包': {
      'base': 'https://ark.cn-beijing.volces.com/api/v3',
      'model': 'doubao-lite-4k'
    },
  };

  /// 按提供商名找预设（不区分大小写）。
  static Map<String, String>? presetOf(String provider) {
    final key = provider.trim().toLowerCase();
    for (final entry in presets.entries) {
      if (key.contains(entry.key)) return entry.value;
    }
    return null;
  }

  AiConfig copyWith({
    bool? enabled,
    String? provider,
    String? baseUrl,
    String? token,
    String? model,
  }) =>
      AiConfig(
        enabled: enabled ?? this.enabled,
        provider: provider ?? this.provider,
        baseUrl: baseUrl ?? this.baseUrl,
        token: token ?? this.token,
        model: model ?? this.model,
      );
}

/// AI 图标注册表：名称 `ai:<id>` → SVG 源码。
///
/// 生成的 SVG 不进 assets（运行时产生），持久化在 SharedPreferences，
/// 启动时 [load] 一次，之后 [svgOf] 同步取用（CategoryIcon 渲染需要同步）。
class AiIconRegistry {
  AiIconRegistry._();

  static const String prefix = 'ai:';
  static const String _prefsKey = 'ai_icons_json';
  static const int _maxIcons = 40;
  static Map<String, String> _icons = <String, String>{};

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        _icons = <String, String>{
          for (final e in map.entries) e.key: e.value as String,
        };
      }
    } catch (_) {}
  }

  /// 「生成中」占位图标名前缀：先给用户一个星形占位，后台生成完成后换真图。
  static const String pendingPrefix = 'ai-pending:';

  /// 图标内容变更通知（占位被真实 SVG 替换时 +1，UI 监听后原地重绘）。
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// 新建一个「生成中」占位图标名，立即可用（先显示星形占位）。
  static String newPendingName() =>
      '$pendingPrefix${DateTime.now().microsecondsSinceEpoch}';

  /// 按描述生成**确定性**占位图标名：同一描述永远映射到同一个名字。
  ///
  /// 这是「生成完成自动替换」的关键一环——旧版每次生成都用时间戳新建名字，
  /// 一旦某次生成失败，引用旧占位名的分类就成了永远填不上的孤儿（重试生成的
  /// 是新名字，旧名字的星形永远不变）。改成按描述哈希命名后：
  ///   重试同一描述 → 同名 → 成功后旧分类自动回填成成品；
  ///   相同描述重复生成 → 覆盖同名 SVG → 所有引用处一起换新图。
  /// 哈希用 FNV-1a 手写（Dart 的 String.hashCode 不保证跨次启动稳定）。
  static String pendingNameFor(String description) {
    final d = description.trim();
    if (d.isEmpty) {
      return newPendingName();
    }
    var h = 0x811c9dc5;
    for (final cu in d.codeUnits) {
      h ^= cu;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return '$pendingPrefix$h';
  }

  /// 后台生成完成后用真实 SVG 替换占位名，UI 自动换成成品。
  static Future<void> resolvePending(String pendingName, String svg) async {
    _icons[pendingName] = svg;
    if (_icons.length > _maxIcons) {
      final excess = _icons.length - _maxIcons;
      for (final key in _icons.keys.take(excess).toList()) {
        _icons.remove(key);
      }
    }
    await _persist();
    revision.value++;
  }

  static String? svgOf(String name) => _icons[name];

  /// 已生成的 AI 图标名列表（供图标选择器展示复用）。
  static List<String> get names => _icons.keys.toList();

  static bool has(String name) =>
      _icons.containsKey(name) || name.startsWith(pendingPrefix);

  /// 注册一段 SVG，返回图标名（`ai:<id>`）。
  static Future<String> add(String svg) async {
    final id = '$prefix${DateTime.now().microsecondsSinceEpoch.toString()}';
    _icons[id] = svg;
    if (_icons.length > _maxIcons) {
      // 超量时按插入顺序丢最老的
      final excess = _icons.length - _maxIcons;
      for (final key in _icons.keys.take(excess).toList()) {
        _icons.remove(key);
      }
    }
    await _persist();
    return id;
  }

  static Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(_icons));
    } catch (_) {}
  }
}

/// AI 增强服务：支付页面精析（无障碍自动记账）+ AI 图标生成（OpenAI 兼容接口）。
///
/// 所有失败路径都返回 null 让调用方回退原逻辑，绝不影响记账主流程。
class AiService {
  AiService._();

  static const String _prefsEnabled = 'ai_enabled';
  static const String _prefsProvider = 'ai_provider';
  static const String _prefsBaseUrl = 'ai_base_url';
  static const String _prefsToken = 'ai_token';
  static const String _prefsModel = 'ai_model';
  static AiConfig? _cached;

  static Future<AiConfig> config() async {
    if (_cached != null) return _cached!;
    try {
      final prefs = await SharedPreferences.getInstance();
      _cached = AiConfig(
        enabled: prefs.getBool(_prefsEnabled) ?? false,
        provider: prefs.getString(_prefsProvider) ?? '',
        baseUrl: prefs.getString(_prefsBaseUrl) ?? '',
        token: prefs.getString(_prefsToken) ?? '',
        model: prefs.getString(_prefsModel) ?? '',
      );
    } catch (_) {
      _cached = const AiConfig();
    }
    return _cached!;
  }

  static Future<void> save(AiConfig c) async {
    _cached = c;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsEnabled, c.enabled);
      await prefs.setString(_prefsProvider, c.provider);
      await prefs.setString(_prefsBaseUrl, c.baseUrl);
      await prefs.setString(_prefsToken, c.token);
      await prefs.setString(_prefsModel, c.model);
    } catch (_) {}
  }

  static Future<bool> get enabled async => (await config()).enabled;

  static Future<void> reload() async {
    await (await SharedPreferences.getInstance()).reload();
    _cached = null;
  }

  static Uri _endpoint(String address) {
    final uri = Uri.parse(address.trim());
    if (!const ['http', 'https'].contains(uri.scheme) || uri.host.isEmpty) {
      throw const FormatException('接口地址无效');
    }
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return uri.replace(
        path: path.endsWith('/chat/completions')
            ? path
            : '$path/chat/completions');
  }

  static Future<String> testConnection([AiConfig? override]) async {
    final c = override ?? await config();
    final missing = [
      if (c.baseUrl.isEmpty) '接口地址',
      if (c.token.isEmpty) 'Token',
      if (c.model.isEmpty) '模型名',
    ];
    if (missing.isNotEmpty) return '配置未填完整：缺少 ${missing.join('、')}';
    String? error;
    final response = await _request(c, '请只回复 OK', const Duration(seconds: 15),
        maxTokens: 128, onError: (reason) => error = reason);
    return response == null ? '连接失败：$error' : '连接成功，模型 ${c.model} 文本响应正常';
  }

  static Future<String?> chat(
    String prompt, {
    Duration timeout = const Duration(seconds: 15),
    int? maxTokens,
    String? systemInstruction,
    void Function(String)? onError,
  }) async {
    final c = await config();
    if (!c.usable) return null;
    return _request(c, prompt, timeout,
        maxTokens: maxTokens,
        systemInstruction: systemInstruction,
        onError: onError);
  }

  static Future<String?> chatWithImage(
    String prompt,
    Uint8List imageBytes, {
    String mimeType = 'image/jpeg',
    Duration timeout = const Duration(seconds: 30),
    void Function(String)? onError,
  }) async {
    final c = await config();
    if (!c.usable) return null;
    return _request(
        c,
        [
          {'type': 'text', 'text': prompt},
          {
            'type': 'image_url',
            'image_url': {
              'url': 'data:$mimeType;base64,${base64Encode(imageBytes)}'
            }
          },
        ],
        timeout,
        maxTokens: 1024,
        onError: onError);
  }

  static Future<String?> _request(AiConfig c, Object content, Duration timeout,
      {int? maxTokens,
      String? systemInstruction,
      void Function(String)? onError}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    String? fail(String reason) {
      onError?.call(reason);
      return null;
    }

    Future<String?> send() async {
      final req = await client.postUrl(_endpoint(c.baseUrl));
      req.headers.contentType = ContentType.json;
      req.headers.set('Authorization', 'Bearer ${c.token.trim()}');
      req.add(utf8.encode(jsonEncode({
        'model': c.model.trim(),
        'messages': [
          if (systemInstruction != null)
            {'role': 'system', 'content': systemInstruction},
          {'role': 'user', 'content': content},
        ],
        if (maxTokens != null) 'max_tokens': maxTokens,
      })));
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) {
        return fail(switch (resp.statusCode) {
          401 || 403 => 'Token 无效或没有权限（HTTP ${resp.statusCode}）',
          404 => '请检查接口地址和模型名（HTTP 404）',
          429 => '请求过多或额度不足（HTTP 429）',
          _ => '模型请求失败（HTTP ${resp.statusCode}）',
        });
      }
      final json = jsonDecode(body);
      final choices = json is Map ? json['choices'] : null;
      final first =
          choices is List && choices.isNotEmpty ? choices.first : null;
      final message = first is Map ? first['message'] : null;
      final value = message is Map ? message['content'] : null;
      final text = value is List
          ? value
              .whereType<Map>()
              .map((part) => part['text'])
              .whereType<String>()
              .join()
          : value;
      return text is String && text.trim().isNotEmpty
          ? text.trim()
          : fail('模型未返回有效内容');
    }

    try {
      return await send().timeout(timeout);
    } on TimeoutException {
      return fail('模型响应超时');
    } on FormatException {
      return fail('接口地址或返回格式有误');
    } catch (_) {
      return fail('请检查网络和接口地址');
    } finally {
      client.close(force: true);
    }
  }

  /// 支付页面精析（仅无障碍抓取的页面文本）：AI 返回修正后的候选；
  /// 未开启 / 调用失败 / 结果非法 → null（回退规则解析）。
  static Future<AutoRecordCandidate?> refineNotification({
    required String title,
    required String body,
    required AutoRecordCandidate fallback,
  }) async {
    if (!(await enabled)) return null;
    final reply = await chat(AiPrompts.notification(title: title, body: body));
    if (reply == null) return null;
    try {
      var text = AiPrompts.stripFences(reply);
      final start = text.indexOf('{');
      final end = text.lastIndexOf('}');
      if (start < 0 || end <= start) return null;
      final map =
          jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;

      final amount = (map['amount'] as num?)?.toDouble();
      if (amount == null || amount <= 0) return null;

      final typeText = '${map['type'] ?? ''}'.toLowerCase();
      final type = typeText.contains('income')
          ? TxType.income
          : typeText.contains('transfer')
              ? TxType.transfer
              : TxType.expense;

      // 分类只认内置枚举，防止模型瞎编 key 污染分类体系。
      final categoryText = '${map['category'] ?? ''}'.trim();
      final categoryKey = _validCategoryKeys.contains(categoryText)
          ? categoryText
          : fallback.categoryKey;

      final merchantText = '${map['merchant'] ?? ''}'.trim();
      final walletText = '${map['wallet'] ?? ''}'.trim().toLowerCase();

      return AutoRecordCandidate(
        amount: amount,
        type: type,
        categoryKey: categoryKey,
        merchant: merchantText.isEmpty ? fallback.merchant : merchantText,
        source: fallback.source,
        time: fallback.time,
        raw: fallback.raw,
        needsConfirm: fallback.needsConfirm,
        aiWalletHint: walletText,
      );
    } catch (_) {
      return null;
    }
  }

  /// AI 图标生成：返回可渲染的 SVG 源码，失败返回 null。
  ///
  /// 修复「生成了但不自动替换」：
  /// 1. maxTokens 2048→4096——SVG 动辄超 2000 token，截断的 SVG 解析不过；
  /// 2. 入库前用 flutter_svg 实际解析校验——坏 SVG 不入库（存进去只会渲染空白，
  ///    占位星形都回不来）；解析不过时诚实返回 null，由调用方提示重试；
  /// 3. 全程 debugPrint 诊断（模型无响应 / 无 svg 标签 / 解析失败），便于排查。
  static Future<String?> generateIcon(String description) async {
    if (!(await enabled)) return null;
    final reply = await chat(
      AiPrompts.icon(description: description),
      timeout: const Duration(seconds: 60),
      maxTokens: 4096,
    );
    if (reply == null) {
      debugPrint('[AiIcon] 生成失败：模型无响应 / 超时（60s）');
      return null;
    }
    var svg = AiPrompts.stripFences(reply).trim();
    // 个别模型把 SVG 裹在 JSON 里返回：{"svg": "<svg ..."}
    if (svg.startsWith('{')) {
      try {
        final map = jsonDecode(svg) as Map<String, dynamic>;
        for (final v in map.values) {
          if (v is String && v.toLowerCase().contains('<svg')) {
            svg = v.trim();
            break;
          }
        }
      } catch (_) {}
    }
    final lower = svg.toLowerCase();
    final start = lower.indexOf('<svg');
    if (start < 0) {
      debugPrint('[AiIcon] 生成失败：回复无 <svg> 标签（前 120 字：'
          '${reply.substring(0, reply.length.clamp(0, 120))}）');
      return null;
    }
    if (start > 0) svg = svg.substring(start);
    final end = svg.toLowerCase().indexOf('</svg>');
    if (end >= 0) {
      svg = svg.substring(0, end + 6);
    } else {
      // 结果被截断（缺闭合标签）：补上闭合尽量救活，而不是整段丢弃
      svg = '$svg</svg>';
    }
    // 渲染校验：与显示端同一条解析通路，解析不过的一律拒绝入库
    if (!await isValidSvg(svg)) {
      debugPrint('[AiIcon] 生成失败：SVG 解析不过（长度 ${svg.length}，'
          '疑似截断后补合仍无效），已拒绝入库');
      return null;
    }
    return svg;
  }

  /// SVG 渲染校验：能否被 flutter_svg 真正解析。
  /// 占位图标的最终归宿是 SvgPicture 渲染，这里用同一条解析通路提前验货。
  static Future<bool> isValidSvg(String svg) async {
    try {
      final info = await vg.loadPicture(SvgStringLoader(svg), null);
      info.picture.dispose();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// AI 可输出的分类 key 白名单（与悬浮窗 / 分类体系一致）。
  static const Set<String> _validCategoryKeys = <String>{
    'restaurant',
    'bus',
    'shopping',
    'game',
    'home',
    'daily',
    'phone',
    'medical',
    'education',
    'gift',
    'pet',
    'other_expense',
    'salary',
    'bonus',
    'invest',
    'redpacket',
    'parttime',
    'other_income',
  };
}
