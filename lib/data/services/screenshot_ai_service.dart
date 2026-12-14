import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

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

/// 图片模型无法解析时，在设备上提取文字，兼容纯文本模型。
class ScreenshotAiService {
  ScreenshotAiService._();

  /// 低于该置信度的结果交由用户复核，不直接入账。
  static const double minConfidence = 0.5;

  /// 有效状态：必须同时开启「AI 增强」主开关，本功能才可用。
  static Future<bool> isEffectiveEnabled() async =>
      AiService.enabled; // 本功能没有独立开关，主开关即总闸

  static const _channel = MethodChannel('com.huijizhang.huiwanji/auto_record');

  static Future<String?> localText(String path) async {
    try {
      final text = await _channel.invokeMethod<String>(
          'receiptOcr', {'path': path}).timeout(const Duration(seconds: 8));
      return text?.trim();
    } catch (_) {
      return null;
    }
  }

  /// 解析模型回复（公开便于单测）；非法结果返回 null。
  static ScreenshotBill? parseReply(String reply) {
    try {
      final text = AiPrompts.stripFences(reply);
      final start = text.indexOf('{');
      final end = text.lastIndexOf('}');
      if (start < 0 || end <= start) return null;
      final map =
          jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
      final amount = double.tryParse(
          '${map['amount']}'.replaceAll(RegExp(r'[¥￥,元\s]'), ''));
      if (amount == null || !amount.isFinite || amount <= 0) return null;
      final type = switch ('${map['type']}'.trim().toLowerCase()) {
        'income' || '收入' || '1' => TxType.income,
        'transfer' || '转账' || '2' => TxType.transfer,
        'expense' || '支出' || '0' => TxType.expense,
        _ => null,
      };
      if (type == null) return null;
      final key = '${map['category'] ?? ''}'.trim();
      final defs = AppCategories.of(type);
      final category = defs
          .firstWhere((def) => def.key == key || def.name == key,
              orElse: () => type == TxType.transfer ? defs.first : defs.last)
          .key;
      final confidence = double.tryParse('${map['confidence']}') ?? 0;
      return ScreenshotBill(
        amount: amount,
        type: type,
        categoryKey: category,
        merchant: '${map['merchant'] ?? ''}'.trim(),
        ocrText: '${map['ocrText'] ?? ''}'.trim(),
        confidence: confidence.isFinite && confidence >= 0 && confidence <= 1
            ? confidence
            : 0,
        reason: '${map['reason'] ?? ''}'.trim(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<ScreenshotBill?> recognize(String imagePath,
      {void Function(String)? onError,
      Future<bool> Function()? stillAllowed,
      Future<String?> Function(String) extractText = localText}) async {
    if (!(await AiService.config()).usable) return null;
    final file = File(imagePath);
    String? error;
    try {
      if (!await file.exists()) return null;
      if (await file.length() <= 8 * 1024 * 1024) {
        final bytes = await file.readAsBytes();
        final mime = bytes.length >= 4 && bytes[0] == 137 && bytes[1] == 80
            ? 'image/png'
            : bytes.length >= 12 &&
                    ascii.decode(bytes.sublist(8, 12), allowInvalid: true) ==
                        'WEBP'
                ? 'image/webp'
                : bytes.isNotEmpty && bytes.first == 71
                    ? 'image/gif'
                    : 'image/jpeg';
        if (stillAllowed != null && !await stillAllowed()) return null;
        final reply = await AiService.chatWithImage(
            AiPrompts.screenshotBill(), bytes,
            mimeType: mime, onError: (reason) => error = reason);
        final bill = reply == null ? null : parseReply(reply);
        if (bill != null) return bill;
      }
      final text = await extractText(imagePath);
      if (text != null && text.isNotEmpty) {
        if (stillAllowed != null && !await stillAllowed()) return null;
        final result =
            await recognizeText(text, onError: (reason) => error = reason);
        if (result != null) return result;
      }
    } catch (_) {
      error = '读取截图失败';
    }
    onError?.call(error ?? '未识别到有效的交易金额和方向');
    return null;
  }

  /// 手动录入截图文字的兜底解析（模型不支持视觉时用）。
  static Future<ScreenshotBill?> recognizeText(String text,
      {void Function(String)? onError}) async {
    if (text.trim().isEmpty || !await isEffectiveEnabled()) return null;
    final trimmed = text.trim();
    final reply = await AiService.chat(
        AiPrompts.screenshotBillFromText(
            trimmed.length > 4096 ? trimmed.substring(0, 4096) : trimmed),
        onError: onError);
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
