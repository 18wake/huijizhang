import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/transaction.dart';
import '../../state/custom_categories.dart';
import '../../state/home_controller.dart';
import '../quick_entry/quick_entry_sheet.dart';

/// 点击账单条目 → 详情弹窗：编辑 / 删除 / 报销打标。
Future<void> showTransactionDetailSheet(
  BuildContext pageContext,
  Transaction tx,
) {
  return showModalBottomSheet<void>(
    context: pageContext,
    backgroundColor: Colors.transparent,
    builder: (_) => _TransactionDetailSheet(pageContext: pageContext, tx: tx),
  );
}

class _TransactionDetailSheet extends StatelessWidget {
  const _TransactionDetailSheet({required this.pageContext, required this.tx});

  /// 页面级 context：弹窗关闭后仍可用于继续弹出编辑页
  final BuildContext pageContext;
  final Transaction tx;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final secondary = isDark ? Colors.white54 : const Color(0xFF98A2B3);
    final amountColor = tx.isIncome
        ? AppTheme.income(isDark)
        : (tx.isExpense ? AppTheme.expense(isDark)
            : (isDark ? Colors.white : const Color(0xFF1F2733)));

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171C24) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : const Color(0xFFE6EAF0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: CategoryIcon(
                    name: CustomCategories.iconNameOfKey(tx.categoryIcon),
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      tx.categoryName,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      Fmt.ymdhm(tx.billTime),
                      style: TextStyle(fontSize: 12, color: secondary),
                    ),
                  ],
                ),
              ),
              Text(
                Fmt.signed(tx.type, tx.amount),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: amountColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _infoRow(context, '备注', tx.note?.isNotEmpty == true ? tx.note! : '（无）'),
          _infoRow(context, '账本', '账本 #${tx.accountBookId}'),
          _infoRow(context, '报销', _reimburseText(tx.reimburseStatus)),
          if (tx.isInstallment)
            _infoRow(
              context,
              '分期',
              tx.installmentNo == null ? '分期中' : '第 ${tx.installmentNo} 期',
            ),
          if (tx.imagePath != null && tx.imagePath!.isNotEmpty) ...[
            const SizedBox(height: 12),
            _BillImage(path: tx.imagePath!),
          ],
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _edit(context),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('编辑'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _toggleReimburse(context),
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: Text(_reimburseActionText()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _delete(context),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('删除'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoRow(BuildContext context, String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 52,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white54 : const Color(0xFF98A2B3),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white : const Color(0xFF3A4353),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _reimburseText(int status) {
    switch (status) {
      case 1:
        return '可报销';
      case 2:
        return '已报销';
      default:
        return '不可报销';
    }
  }

  String _reimburseActionText() {
    switch (tx.reimburseStatus) {
      case 0:
        return '可报销';
      case 1:
        return '已报销';
      default:
        return '取消报销';
    }
  }

  void _edit(BuildContext context) {
    final navigator = Navigator.of(context);
    navigator.pop();
    // 弹窗关闭动画结束后，用页面级 context 打开编辑（记一笔弹窗复用）
    Future<void>.delayed(const Duration(milliseconds: 180), () {
      if (pageContext.mounted) {
        showQuickEntrySheet(pageContext, editing: tx);
      }
    });
  }

  Future<void> _toggleReimburse(BuildContext context) async {
    final next = switch (tx.reimburseStatus) {
      0 => 1,
      1 => 2,
      _ => 0,
    };
    final controller = context.read<HomeController>();
    final navigator = Navigator.of(context);
    await controller.updateReimburseStatus(tx, next);
    navigator.pop();
  }

  Future<void> _delete(BuildContext context) async {
    final controller = context.read<HomeController>();
    final navigator = Navigator.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这笔账单？'),
        content: Text(
          '${tx.categoryName} ${Fmt.signed(tx.type, tx.amount)}\n删除后可在本地数据清理前恢复（软删除）。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await controller.removeTransaction(tx);
    navigator.pop();
  }
}

/// 账单图片展示（无障碍自动记账截图）。点击可全屏查看；文件缺失时静默不显示。
class _BillImage extends StatelessWidget {
  const _BillImage({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final file = File(path);
    if (!file.existsSync()) return const SizedBox.shrink();
    return GestureDetector(
      onTap: () => _showFullScreen(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          file,
          height: 180,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ),
    );
  }

  void _showFullScreen(BuildContext context) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, __, ___) => _FullScreenImage(path: path),
      ),
    );
  }
}

class _FullScreenImage extends StatelessWidget {
  const _FullScreenImage({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      child: Scaffold(
        backgroundColor: Colors.black87,
        body: Center(
          child: InteractiveViewer(
            child: Image.file(File(path), errorBuilder: (_, __, ___) => const SizedBox.shrink()),
          ),
        ),
      ),
    );
  }
}
