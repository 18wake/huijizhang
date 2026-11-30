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

  /// 测试连通：用给定配置（不传则用已保存配置）发一条最小消息，
  /// 返回中文结果说明（成功 / 失败原因），不改动任何已保存配置。
  static Future<String> testConnection([AiConfig? override]) async {
    final c = override ?? await config();
    final missing = <String>[
      if (c.baseUrl.isEmpty) '接口地址',
      if (c.token.isEmpty) 'Token',
      if (c.model.isEmpty) '模型名',
    ];
    if (missing.isNotEmpty) {
      return '配置未填完整：缺少 ${missing.join('、')}';
    }
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final base = c.baseUrl.endsWith('/')
          ? c.baseUrl.substring(0, c.baseUrl.length - 1)
          : c.baseUrl;
      final req = await client
          .postUrl(Uri.parse('$base/chat/completions'))
          .timeout(const Duration(seconds: 15));
      req.headers.set('Content-Type', 'application/json');
      req.headers.set('Authorization', 'Bearer ${c.token}');
      req.add(utf8.encode(jsonEncode(<String, Object?>{
        'model': c.model,
        'messages': <Map<String, String>>[
          <String, String>{'role': 'user', 'content': '请只回复两个字母：OK'},
        ],
        'max_tokens': 5,
      })));
      final resp = await req.close().timeout(const Duration(seconds: 15));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode == 200) {
        return '连接成功，模型 ${c.model} 响应正常';
      }
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        return '连接失败：Token 无效或没有权限（HTTP ${resp.statusCode}）';
      }
      if (resp.statusCode == 404) {
        return '连接失败：接口地址或模型名不对（HTTP 404）';
      }
      // 尽量带上服务端错误信息
      String hint = '';
      try {
        final json = jsonDecode(body) as Map<String, dynamic>;
        final err = json['error'];
        if (err is Map && err['message'] != null) {
          hint = '：${err['message']}';
        }
      } catch (_) {}
      return '连接失败：HTTP ${resp.statusCode}$hint';
    } on TimeoutException {
      return '连接超时：接口 15 秒内没响应（网络慢或服务未启动）';
    } catch (e) {
      // 带上原始异常便于定位（如 SocketException/HandshakeException），
      // 并给最常见的三类原因提示：未联网 / 地址写错 / 系统省电限制。
      return '连接失败：$e（请检查：①手机已联网 ②接口地址以 http(s):// 开头且无多余空格 ③系统省电设置未限制本应用联网）';
    } finally {
      client?.close(force: true);
    }
  }

  /// 通用对话调用（模板提示词入口）：返回首个回复文本，失败返回 null。
  static Future<String?> chat(
    String prompt, {
    Duration timeout = const Duration(seconds: 15),
    int? maxTokens,
    String? systemInstruction,
  }) async {
    final c = await config();
    if (!c.usable) return null;
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final base = c.baseUrl.endsWith('/')
          ? c.baseUrl.substring(0, c.baseUrl.length - 1)
          : c.baseUrl;
      final req = await client
          .postUrl(Uri.parse('$base/chat/completions'))
          .timeout(timeout);
      req.headers.set('Content-Type', 'application/json');
      req.headers.set('Authorization', 'Bearer ${c.token}');
      final payload = <String, Object?>{
        'model': c.model,
        'messages': <Map<String, String>>[
          if (systemInstruction != null)
            <String, String>{'role': 'system', 'content': systemInstruction},
          <String, String>{'role': 'user', 'content': prompt},
        ],
        'temperature': 0.2,
      };
      if (maxTokens != null) payload['max_tokens'] = maxTokens;
      req.add(utf8.encode(jsonEncode(payload)));
      final resp = await req.close().timeout(timeout);
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) return null;
      final json = jsonDecode(body) as Map<String, dynamic>;
      final choices = json['choices'] as List<dynamic>?;
      if (choices == null || choices.isEmpty) return null;
      final message = (choices.first as Map<String, dynamic>)['message']
          as Map<String, dynamic>?;
      final content = message?['content'];
      return content is String && content.trim().isNotEmpty ? content : null;
    } catch (_) {
      return null;
    } finally {
      client?.close(force: true);
    }
  }

  /// 多模态对话：把一张图片连同提示词发给「截图 AI 识别记账」用。
  ///
  /// 采用 OpenAI 兼容的 `image_url` + data URL 格式，不内置任何本地 OCR 模型，
  /// 因此 APK 体积不变；模型不支持视觉时会返回 null，调用方需降级到手动文本输入。
  static Future<String?> chatWithImage(
    String prompt,
    Uint8List imageBytes, {
    String mimeType = 'image/jpeg',
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final c = await config();
    if (!c.usable) return null;
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final base = c.baseUrl.endsWith('/')
          ? c.baseUrl.substring(0, c.baseUrl.length - 1)
          : c.baseUrl;
      final req = await client
          .postUrl(Uri.parse('$base/chat/completions'))
          .timeout(timeout);
      req.headers.set('Content-Type', 'application/json');
      req.headers.set('Authorization', 'Bearer ${c.token}');
      final payload = <String, Object?>{
        'model': c.model,
        'messages': <Map<String, Object?>>[
          <String, Object?>{
            'role': 'user',
            'content': <Object>[
              <String, Object?>{'type': 'text', 'text': prompt},
              <String, Object?>{
                'type': 'image_url',
                'image_url': <String, Object?>{
                  'url': 'data:$mimeType;base64,${base64Encode(imageBytes)}',
                },
              },
            ],
          },
        ],
        'temperature': 0.1,
        'max_tokens': 600,
      };
      req.add(utf8.encode(jsonEncode(payload)));
      final resp = await req.close().timeout(timeout);
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) return null;
      final json = jsonDecode(body) as Map<String, dynamic>;
      final choices = json['choices'] as List<dynamic>?;
      if (choices == null || choices.isEmpty) return null;
      final message = (choices.first as Map<String, dynamic>)['message']
          as Map<String, dynamic>?;
      final content = message?['content'];
      return content is String && content.trim().isNotEmpty ? content : null;
    } catch (_) {
      return null;
    } finally {
      client?.close(force: true);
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
