import 'package:flutter/material.dart';

import '../../data/repositories/account_book_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/services/auto_record_service.dart';
import 'app_toast.dart';

bool _reviewOpen = false;

/// 系统拒绝展示悬浮窗时，疑似重复付款必须交给用户裁决。
Future<void> showPendingCaptureReview(
  BuildContext context, {
  required TransactionRepository transactions,
  required AccountBookRepository books,
  VoidCallback? onChanged,
}) async {
  if (_reviewOpen) return;
  _reviewOpen = true;
  try {
    final pending = await AutoRecordService.getPendingReview();
    for (final item in pending) {
      if (!context.mounted) return;
      final record = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('确认这笔支付'),
          content: Text(
              '${item.title}\n${item.text}\n\n这笔支付尚未入账，请确认是否记录。',
              maxLines: 8,
              overflow: TextOverflow.ellipsis),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('稍后')),
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('忽略')),
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('记账')),
          ],
        ),
      );
      if (record == null) return;
      try {
        final count = await AutoRecordService.resolvePendingReview(item,
            record: record, transactions: transactions, books: books);
        if (record && count == 0) {
          if (context.mounted) AppToast.show(context, '暂未新增账单，请稍后查看流水');
          return;
        }
        onChanged?.call();
      } catch (_) {
        if (context.mounted) AppToast.show(context, '处理未完成，请稍后重试');
        return;
      }
    }
  } finally {
    _reviewOpen = false;
  }
}
