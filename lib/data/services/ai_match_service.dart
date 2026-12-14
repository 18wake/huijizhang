import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/categories.dart';
import 'ai_prompts.dart';
import 'ai_page_rules.dart';
import 'ai_service.dart';
import 'notification_parser.dart';
import 'record_rules.dart';

/// 一次智能匹配的决策结果（含可观测的诊断信息）。
class AiMatchOutcome {
  const AiMatchOutcome({
    required this.candidate,
    required this.applied,
    required this.stage,
    required this.localConfidence,
    required this.reason,
    this.aiConfidence,
    this.shouldRecord = true,
  });

  /// 最终采用的候选（未采纳 AI 时就是本地结果）。
  final AutoRecordCandidate candidate;

  /// 是否真的采纳了大模型结果。
  final bool applied;

  final bool shouldRecord;

  /// local / ai / rejected / failed / disabled。
  final String stage;

  final double localConfidence;
  final double? aiConfidence;
  final String reason;
}

/// AI 智能匹配：本地优先 → 置信度决策 → 大模型兜底 → 阈值采纳 → 失败静默回退。
///
/// 与旧的「开启 AI 就每次精析」不同：本地规则已高置信时不调用大模型
/// （省 token、避免误改）；模型结果必须达到置信度阈值且通过安全校验才采纳；
/// 任何失败都不影响记账主流程。
class AiMatchService {
  AiMatchService._();

  /// 智能匹配开关（独立于「AI 增强」总开关，默认开启）。
  static const String enabledKey = 'ai_smart_match_enabled';

  static const imageKey = 'ai_auto_receipt_image';
  static Future<bool> imagesEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(imageKey) ?? false;

  /// 本地置信度达到此值即跳过 AI。
  static const double localSkipThreshold = 0.8;

  /// 大模型结果采纳所需的最低置信度。
  static const double minAiConfidence = 0.6;

  /// AI 金额相对本地金额允许的最大偏差比例。
  static const double maxAmountDrift = 0.5;

  static Future<bool> isEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(enabledKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> setEnabled(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(enabledKey, value);
    } catch (_) {}
  }

  /// 有效状态：AI 增强主开关关闭时一律为 false（子功能不可绕过主开关）。
  static Future<bool> isEffectiveEnabled() async {
    if (!await AiService.enabled) return false;
    return isEnabled();
  }

  /// 本地置信度：金额证据 0.35 + 方向 0.25 + 页面 0.20 + 分类 0.20。
  static double localConfidence(AutoRecordCandidate c, RecordInsight insight) {
    var value = 0.0;
    var bestAmountScore = 0;
    for (final candidate in insight.candidates) {
      if (candidate.role == AmountRole.paid &&
          candidate.score > bestAmountScore) {
        bestAmountScore = candidate.score;
      }
    }
    if (bestAmountScore >= 60) {
      value += 0.35;
    } else if (bestAmountScore > 0) {
      value += 0.20;
    }
    if (insight.directionHint != null) value += 0.25;
    if (insight.pageKind == PageKind.success) {
      value += 0.20;
    } else if (insight.pageKind == PageKind.detail) {
      value += 0.10;
    }
    const fallbackKeys = <String>{
      'other_expense',
      'other_income',
      'transfer',
      'withdraw',
      'repay',
    };
    if (!fallbackKeys.contains(c.categoryKey)) value += 0.20;
    return double.parse(value.clamp(0.0, 1.0).toStringAsFixed(2));
  }

  static final Set<String> _validCategoryKeys = <String>{
    for (final type in const <int>[
      TxType.expense,
      TxType.income,
      TxType.transfer,
    ])
      for (final def in AppCategories.of(type)) def.key,
  };

  static String _localSummary(AutoRecordCandidate c) => '金额=${c.amount}, '
      '方向=${c.type}, 分类=${c.categoryKey}, 商户=${c.merchant}, '
      '账户线索=${c.assetHint}, 卡尾号=${c.tailDigits}, 备注=${c.cleanRemark}';

  /// 执行一次智能匹配，永不抛异常、永不阻塞记账失败路径。
  static Future<AiMatchOutcome> run({
    required AutoRecordCandidate fallback,
    required String title,
    required String pageText,
    String? pageType,
    bool userChoseCategory = false,
    bool fromNotification = false,
    List<String> walletNames = const [],
    Future<List<String>> Function()? loadWalletNames,
    void Function(String)? log,
  }) async {
    final insight =
        RecordRules.analyze('$title\n$pageText', pageType: pageType);
    final local = localConfidence(fallback, insight);

    String? skipReason;
    if (userChoseCategory) {
      skipReason = '用户已选分类';
    } else if (!await AiService.enabled) {
      skipReason = 'AI 增强未开启';
    } else if (!await isEffectiveEnabled()) {
      skipReason = '智能匹配已关闭';
    } else if (local >= localSkipThreshold &&
        !const {'other_expense', 'other_income'}
            .contains(fallback.categoryKey)) {
      skipReason = '本地置信度 $local 已足够';
    }
    if (skipReason != null) {
      log?.call('AI 智能匹配：跳过（$skipReason）');
      return AiMatchOutcome(
        candidate: fallback,
        applied: false,
        stage: 'local',
        localConfidence: local,
        reason: skipReason,
      );
    }

    var availableWallets = walletNames;
    if (loadWalletNames != null) {
      try {
        availableWallets = await loadWalletNames();
      } catch (_) {}
    }
    final validCategories = {
      ..._validCategoryKeys,
      for (final group in NotificationParser.customCategoryNames.values)
        for (final entry in group) entry.$1
    };
    final reply = await AiService.chat(
      AiPrompts.smartMatch(
        fromNotification: fromNotification,
        title: title,
        pageText:
            pageText.length > 4096 ? pageText.substring(0, 4096) : pageText,
        local: _localSummary(fallback),
        localConfidence: local,
        pageType: pageType,
        categories: [
          for (final type in const [
            TxType.expense,
            TxType.income,
            TxType.transfer
          ])
            for (final category in AppCategories.of(type))
              '${category.key}=${category.name}（${type == TxType.expense ? '支出' : type == TxType.income ? '收入' : '转账'}）',
          for (final group in NotificationParser.customCategoryNames.entries)
            for (final entry in group.value)
              '${entry.$1}=${entry.$2}（${group.key == TxType.expense ? '支出' : group.key == TxType.income ? '收入' : '转账'}）',
        ],
        wallets: availableWallets,
      ),
      timeout: const Duration(seconds: 12),
      maxTokens: 500,
      systemInstruction: AiPageRules.systemInstruction,
    );
    if (reply == null) {
      log?.call('AI 智能匹配：模型无响应，回退本地（置信度 $local）');
      return AiMatchOutcome(
        candidate: fallback,
        applied: false,
        stage: 'failed',
        localConfidence: local,
        reason: '模型无响应',
      );
    }

    try {
      final text = AiPrompts.stripFences(reply);
      final start = text.indexOf('{');
      final end = text.lastIndexOf('}');
      if (start < 0 || end <= start) throw const FormatException('no json');
      final map =
          jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;

      final amount = double.tryParse('${map['amount']}');
      final confidence = double.tryParse('${map['confidence']}') ?? 0;
      if (!confidence.isFinite || confidence < 0 || confidence > 1) {
        throw const FormatException('bad amount');
      }
      if (confidence < minAiConfidence) {
        return _reject(fallback, local, confidence,
            '置信度 ${confidence.toStringAsFixed(2)} 低于阈值', log);
      }
      final status = map['status'];
      if (status != null &&
          !const ['success', 'pending', 'failed', 'cancelled', 'unknown']
              .contains(status)) {
        throw const FormatException('bad status');
      }
      if (map['should_record'] == false ||
          const ['pending', 'failed', 'cancelled'].contains(status)) {
        return AiMatchOutcome(
            candidate: fallback,
            applied: false,
            stage: 'blocked',
            localConfidence: local,
            aiConfidence: confidence,
            shouldRecord: false,
            reason: '页面未证实交易完成');
      }
      if (map.containsKey('should_record') && map['should_record'] is! bool) {
        throw const FormatException('bad decision');
      }
      if (amount == null || !amount.isFinite || amount <= 0) {
        throw const FormatException('bad amount');
      }
      final drift = (amount - fallback.amount).abs() / fallback.amount;
      if (drift > maxAmountDrift) {
        return _reject(fallback, local, confidence,
            '金额偏差 ${(drift * 100).toStringAsFixed(0)}% 过大', log);
      }

      final typeText = '${map['type'] ?? ''}'.toLowerCase();
      if (!const ['expense', 'income', 'transfer'].contains(typeText)) {
        throw const FormatException('bad type');
      }
      final type = typeText == 'income'
          ? TxType.income
          : typeText == 'transfer'
              ? TxType.transfer
              : TxType.expense;

      if ((amount - fallback.amount).abs() > 0.005 &&
          !_amountEvidence(pageText, map['amount_evidence'], amount)) {
        return _reject(fallback, local, confidence, '金额修正缺少页面原文证据', log);
      }
      if (type != fallback.type &&
          !_typeEvidence(pageText, map['type_evidence'], type)) {
        return _reject(fallback, local, confidence, '方向修正缺少页面原文证据', log);
      }
      final typedCategories = <String>{
        for (final category in AppCategories.of(type)) category.key,
        for (final entry in NotificationParser.customCategoryNames[type] ??
            <(String, String)>[])
          entry.$1,
      };
      var category = '${map['category'] ?? ''}'.trim();
      if (!validCategories.contains(category) ||
          !typedCategories.contains(category)) {
        category = typedCategories.contains(fallback.categoryKey)
            ? fallback.categoryKey
            : type == TxType.income
                ? 'other_income'
                : type == TxType.transfer
                    ? 'transfer'
                    : 'other_expense';
      }
      final merchantText = '${map['merchant'] ?? ''}'.trim();
      final walletText = '${map['wallet'] ?? ''}'.trim();
      final wallet = availableWallets.contains(walletText)
          ? walletText
          : const ['wechat', 'alipay', 'other', 'unknown']
                  .contains(walletText.toLowerCase())
              ? walletText.toLowerCase()
              : '';
      final reason = '${map['reason'] ?? ''}'.trim();

      final refined = fallback.copyWith(
        amount: amount,
        type: type,
        categoryKey: category,
        merchant: merchantText.isEmpty ? fallback.merchant : merchantText,
        aiWalletHint: wallet.isEmpty ? fallback.aiWalletHint : wallet,
        needsConfirm: false,
      );
      log?.call('AI 智能匹配：采纳（置信度 '
          '${confidence.toStringAsFixed(2)}，$reason）');
      return AiMatchOutcome(
        candidate: refined,
        applied: true,
        stage: 'ai',
        localConfidence: local,
        aiConfidence: confidence,
        reason: reason.isEmpty ? '模型修正' : reason,
      );
    } catch (_) {
      log?.call('AI 智能匹配：结果非法，回退本地');
      return AiMatchOutcome(
        candidate: fallback,
        applied: false,
        stage: 'rejected',
        localConfidence: local,
        reason: '结果格式非法',
      );
    }
  }

  static bool _quoteEvidence(String page, Object? quote) =>
      quote is String &&
      quote.trim().isNotEmpty &&
      quote.length <= 120 &&
      page.contains(quote.trim());

  static bool _amountEvidence(String page, Object? quote, double amount) {
    if (!_quoteEvidence(page, quote)) return false;
    final text = quote as String;
    // 只在支付金额语境中接受修正，余额和优惠数字不能单独证明成交金额。
    if (!RegExp(r'实付|实际支付|支付金额|支付成功|收款金额|到账金额|退款金额|扣款|转账金额').hasMatch(text)) {
      return false;
    }
    return RegExp(
            r'(?:实付(?:金额|款)?|实际支付|支付金额|支付成功|收款金额|到账金额|退款金额|扣款|转账金额)[：:\s]*[¥￥]?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)')
        .allMatches(text)
        .any((match) =>
            ((double.tryParse(match.group(1)!.replaceAll(',', '')) ?? -1) -
                    amount)
                .abs() <
            0.005);
  }

  static bool _typeEvidence(String page, Object? quote, int type) {
    if (!_quoteEvidence(page, quote)) return false;
    final pattern = type == TxType.income
        ? r'收款成功|已收款|收入|收到|到账|退款'
        : type == TxType.transfer
            ? r'提现|充值|本人账户|还款|转入余额|转出余额'
            : r'支付成功|付款成功|支出|转给|已扣款|扣款成功';
    return RegExp(pattern).hasMatch(quote as String);
  }

  static AiMatchOutcome _reject(
    AutoRecordCandidate fallback,
    double local,
    double confidence,
    String reason,
    void Function(String)? log,
  ) {
    log?.call('AI 智能匹配：不采纳（$reason），回退本地');
    return AiMatchOutcome(
      candidate: fallback,
      applied: false,
      stage: 'rejected',
      localConfidence: local,
      aiConfidence: confidence,
      reason: reason,
    );
  }
}
