import 'dart:convert';
import 'dart:io';

import '../../core/constants/categories.dart';
import 'ai_prompts.dart';
import 'ai_service.dart';
import 'notification_parser.dart';
import 'record_rules.dart';

/// 截图识别出来的一笔账单草稿。
class ScreenshotBill {
  const ScreenshotBill({
    required this.amount,
    required this.type,
    required this.categoryKey,
    required this.merchant,
    required this.ocrText,
    required this.confidence,
    required this.reason,
  });

  final double amount;
  final int type;
  final String categoryKey;
  final String merchant;
  final String ocrText;
  final double confidence;
  final String reason;

  bool get usable => confidence >= ScreenshotAiService.minConfidence;
}

/// 截图 AI 识别记账（**独立功能**）。
///
/// 与「AI 智能匹配」是两条不同链路：
/// - AI 智能匹配：无障碍自动记账内，直接把节点文本发给模型，不截图、不 OCR；
/// - 本功能：用户主动选/截一张支付结果图 → 识别文字 → 结构化账单 → 确认入账。
///
/// 识别采用用户已配置的多模态大模型（OpenAI 兼容 `image_url`），
/// **不内置本地 OCR 模型、不增加 APK 体积**；模型不支持视觉时可由
/// [recognizeText] 走「手动录入截图文字」兜底。
class ScreenshotAiService {
  ScreenshotAiService._();

  /// 低于该置信度的结果交由用户复核，不直接入账。
  static const double minConfidence = 0.5;

  /// 有效状态：必须同时开启「AI 增强」主开关，本功能才可用。
  static Future<bool> isEffectiveEnabled() async =>
      AiService.enabled; // 本功能没有独立开关，主开关即总闸

  static final Set<String> _validCategoryKeys = <String>{
    for (final type in const <int>[
      TxType.expense,
      TxType.income,
      TxType.transfer,
    ])
      for (final def in AppCategories.of(type)) def.key,
  };

  /// 解析模型回复（公开便于单测）；非法结果返回 null。
  static ScreenshotBill? parseReply(String reply) {
    try {
      final text = AiPrompts.stripFences(reply);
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
      var category = '${map['category'] ?? ''}'.trim();
      if (!_validCategoryKeys.contains(category)) {
        category = type == TxType.income ? 'other_income' : 'other_expense';
      }
      return ScreenshotBill(
        amount: amount,
        type: type,
        categoryKey: category,
        merchant: '${map['merchant'] ?? ''}'.trim(),
        ocrText: '${map['ocrText'] ?? ''}'.trim(),
        confidence: ((map['confidence'] as num?)?.toDouble() ?? 0)
            .clamp(0.0, 1.0),
        reason: '${map['reason'] ?? ''}'.trim(),
      );
    } catch (_) {
      return null;
    }
  }

  static String _mimeOf(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  /// 识别一张本地图片；未开启 AI / 文件不存在 / 模型不支持视觉 → null。
  static Future<ScreenshotBill?> recognize(String imagePath) async {
    if (!await isEffectiveEnabled()) return null;
    try {
      final file = File(imagePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final reply = await AiService.chatWithImage(
        AiPrompts.screenshotBill(),
        bytes,
        mimeType: _mimeOf(imagePath),
      );
      if (reply == null) return null;
      return parseReply(reply);
    } catch (_) {
      return null;
    }
  }

  /// 手动录入截图文字的兜底解析（模型不支持视觉时用）。
  static Future<ScreenshotBill?> recognizeText(String text) async {
    if (text.trim().isEmpty || !await isEffectiveEnabled()) return null;
    final reply =
        await AiService.chat(AiPrompts.screenshotBillFromText(text.trim()));
    if (reply == null) return null;
    return parseReply(reply);
  }

  /// 转成记账候选：复用规则层的页面/状态类型，标注来源与识别文本。
  static AutoRecordCandidate toCandidate(
    ScreenshotBill bill, {
    DateTime? time,
  }) {
    final now = time ?? DateTime.now();
    return AutoRecordCandidate(
      amount: bill.amount,
      type: bill.type,
      categoryKey: bill.categoryKey,
      merchant: bill.merchant,
      source: '截图识别',
      time: now,
      raw: bill.ocrText.isEmpty ? bill.reason : bill.ocrText,
      needsConfirm: !bill.usable,
      pageKind: PageKind.detail,
      status: TxStatus.success,
      cleanRemark: bill.ocrText,
      billMark: '${bill.type}|${bill.amount.toStringAsFixed(2)}|截图识别|'
          '${now.millisecondsSinceEpoch ~/ 60000}',
    );
  }
}
