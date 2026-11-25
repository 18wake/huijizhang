import 'package:flutter/material.dart';

import '../../core/constants/categories.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/services/auto_record_service.dart';
import '../../state/custom_categories.dart';
import '../common/app_toast.dart';
import 'package:huijizhang/core/constants/app_icons.dart';

bool _panelGuard = false;

/// 「待补分类」面板（问题④兜底）：MIUI 等禁止后台弹窗时，支付记录按默认策略
/// 入账（分类是猜的），下次进 App 弹此面板让用户逐笔确认/修改分类。
Future<void> showPendingClassifyPanel(
  BuildContext context, {
  required TransactionRepository repo,
  VoidCallback? onChanged,
}) async {
  if (_panelGuard) return;
  _panelGuard = true;
  try {
    // 静默记账 = 用户明确不想被打扰：历史遗留的「待补分类」也不再弹面板，
    // 否则开关打开后仍会因旧记录而弹窗（与静默开关的承诺矛盾）。
    if (await AutoRecordService.isSilentRecordEnabled()) return;
    final items = await AutoRecordService.getPendingClassify();
    if (items.isEmpty || !context.mounted) return;
    await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => _PendingClassifyDialog(
      repo: repo,
      items: items,
      onChanged: onChanged,
    ),
  );
  } finally {
    _panelGuard = false;
  }
}

class _PendingClassifyDialog extends StatefulWidget {
  const _PendingClassifyDialog({
    required this.repo,
    required this.items,
    required this.onChanged,
  });

  final TransactionRepository repo;
  final List<Map<String, dynamic>> items;
  final VoidCallback? onChanged;

  @override
  State<_PendingClassifyDialog> createState() => _PendingClassifyDialogState();
}

class _PendingClassifyDialogState extends State<_PendingClassifyDialog> {
  late List<Map<String, dynamic>> _items = List.of(widget.items);
  int _type = TxType.expense;
  CategoryDef? _picked;
  int _updated = 0;

  Map<String, dynamic>? get _current => _items.isEmpty ? null : _items.first;

  Future<void> _save() async {
    final picked = _picked;
    final item = _current;
    if (picked == null || item == null) return;
    try {
      final id = (item['id'] as num?)?.toInt();
      final tx = id == null ? null : await widget.repo.byId(id);
      if (tx != null) {
        await widget.repo.update(
          tx.copyWith(
            categoryIcon: picked.key,
            categoryName: picked.name,
            type: picked.type,
          ),
        );
      }
      await AutoRecordService.removePendingClassifyId(id ?? -1);
      _updated++;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _items = List.of(_items)..removeAt(0);
      _picked = null;
    });
    if (_items.isEmpty) {
      Navigator.of(context).pop();
      if (_updated > 0) {
        AppToast.show(context, '已更新 $_updated 笔分类');
        widget.onChanged?.call();
      }
    }
  }

  Future<void> _dismiss() async {
    await AutoRecordService.clearPendingClassify();
    if (!mounted) return;
    Navigator.of(context).pop();
    if (_updated > 0) {
      AppToast.show(context, '已更新 $_updated 笔分类');
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final item = _current;
    if (item == null) return const SizedBox.shrink();
    final time = DateTime.fromMillisecondsSinceEpoch(
      (item['time'] as num?)?.toInt() ?? 0,
    );
    final gridCats = _type == TxType.income
        ? AppCategories.income
        : AppCategories.expense;
    return AlertDialog(
      title: const Text('补充支付记录分类'),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '上次支付时无法弹窗选分类，这笔记录分类是自动识别的，请确认或修改：',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    item['amountText'] as String? ?? '',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${time.month}月${time.day}日 ${time.hour}:${time.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final (t, label) in [
                  (TxType.expense, '支出'),
                  (TxType.income, '收入'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _type == t,
                      onSelected: (_) => setState(() {
                        _type = t;
                        _picked = null;
                      }),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Flexible(
              child: GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const ClampingScrollPhysics(),
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                childAspectRatio: 0.95,
                children: [
                  for (final def in gridCats)
                    _chip(context, def),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _dismiss,
          child: const Text('以后再说'),
        ),
        FilledButton(
          onPressed: _picked == null ? null : _save,
          child: Text(_items.length > 1 ? '保存并看下一笔' : '保存分类'),
        ),
      ],
    );
  }

  Widget _chip(BuildContext context, CategoryDef def) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _picked?.key == def.key;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _picked = def),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected
              ? scheme.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          border: Border.all(
            color: selected ? scheme.primary : Colors.transparent,
            width: 1.6,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CategoryIcon(
              name: CustomCategories.iconNameOfKey(def.key),
              size: 26,
            ),
            const SizedBox(height: 2),
            Text(
              def.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: scheme.onSurface),
            ),
          ],
        ),
      ),
    );
  }
}
