import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/categories.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/account_book_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/services/auto_record_service.dart';
import '../../state/custom_categories.dart';
import '../home/home_palette.dart';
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
      final categories = context.read<CustomCategories>();
      final decision = await showDialog<({bool record, String? category})>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _PaymentReviewCard(item: item, categories: categories),
      );
      if (decision == null) return;
      try {
        final count = await AutoRecordService.resolvePendingReview(item,
            record: decision.record,
            selectedCategory: decision.category,
            transactions: transactions,
            books: books);
        if (decision.record && count == 0) {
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

class _PaymentReviewCard extends StatefulWidget {
  const _PaymentReviewCard({required this.item, required this.categories});

  final RawNotificationItem item;
  final CustomCategories categories;

  @override
  State<_PaymentReviewCard> createState() => _PaymentReviewCardState();
}

class _PaymentReviewCardState extends State<_PaymentReviewCard> {
  late int _type = AppCategories.find(widget.item.category, null)?.type ??
      widget.item.ruleType?.clamp(TxType.expense, TxType.transfer) ??
      TxType.expense;
  late CategoryDef? _selection = AppCategories.find(widget.item.category, null);
  bool _expanded = false;

  void _select(CategoryDef category) {
    setState(() {
      _selection = category;
      _expanded = false;
    });
  }

  List<CategoryDef> get _choices =>
      [...AppCategories.of(_type), ...widget.categories.of(_type)];

  Future<void> _addCategory() async {
    final type = _type;
    final form = GlobalKey<FormState>();
    var name = '';
    void submit(BuildContext context) {
      if (form.currentState?.validate() == true) Navigator.pop(context, name);
    }

    final added = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('新建${TxType.labels[type]}分类'),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            maxLength: 16,
            decoration: const InputDecoration(hintText: '分类名称'),
            onChanged: (value) => name = value.trim(),
            validator: (value) {
              final label = (value ?? '').trim();
              if (label.isEmpty) return '请输入分类名称';
              return label.contains('|') ? '分类名称不能包含竖线' : null;
            },
            autovalidateMode: AutovalidateMode.onUserInteraction,
            onFieldSubmitted: (_) => submit(dialogContext),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => submit(dialogContext),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (added == null || !mounted) return;
    final existing = _choices.where((item) => item.name == added).firstOrNull;
    try {
      if (existing == null) await widget.categories.add(type, added);
      if (mounted) {
        _select(existing ?? _choices.firstWhere((item) => item.name == added));
      }
    } catch (_) {
      if (mounted) AppToast.show(context, '分类保存失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final amount = item.ruleAmount;
    final scheme = Theme.of(context).colorScheme;
    final selection = _selection;
    final choices = _expanded ? _choices : const <CategoryDef>[];
    return AlertDialog(
      constraints: const BoxConstraints(maxWidth: 336),
      insetPadding: const EdgeInsets.all(20),
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      actionsPadding: const EdgeInsets.fromLTRB(8, 4, 12, 8),
      backgroundColor: HomePalette.surface(context),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: HomePalette.summary(context),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (amount != null)
                        Expanded(
                          child: Text(Fmt.money(amount),
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700)),
                        ),
                      const Text('确认这笔支付',
                          style: TextStyle(color: Colors.white, fontSize: 13)),
                    ],
                  ),
                  if (item.title.isNotEmpty)
                    Text(item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 13)),
                ],
              ),
            ),
          ),
          if (item.text.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(item.text,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13)),
          ],
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: scheme.primaryContainer.withValues(alpha: .5),
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => setState(() {
              _expanded = !_expanded;
              if (_expanded && selection != null) _type = selection.type;
            }),
            child: Row(children: [
              Expanded(
                  child: Text(
                      selection == null
                          ? '按识别结果分类'
                          : '${TxType.labels[selection.type]} · ${selection.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis)),
              Icon(_expanded ? Icons.expand_less : Icons.expand_more),
            ]),
          ),
          if (_expanded) ...[
            Wrap(
              spacing: 6,
              children: [
                for (final type in [
                  TxType.expense,
                  TxType.income,
                  TxType.transfer
                ])
                  ChoiceChip(
                    showCheckmark: false,
                    label: Text(TxType.labels[type]),
                    selected: _type == type,
                    onSelected: (selected) {
                      if (!selected || _type == type) return;
                      setState(() => _type = type);
                    },
                  ),
              ],
            ),
            Row(children: [
              Expanded(
                  child: DropdownButton<CategoryDef>(
                isExpanded: true,
                hint: const Text('选择分类'),
                value: choices
                    .where((item) => item.key == selection?.key)
                    .firstOrNull,
                items: [
                  for (final category in choices)
                    DropdownMenuItem(
                        value: category,
                        child: Text(category.name,
                            overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (item) {
                  if (item != null) _select(item);
                },
              )),
              TextButton.icon(
                onPressed: _addCategory,
                icon: const Icon(Icons.add),
                label: const Text('新建分类'),
              ),
            ]),
          ],
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('稍后')),
        TextButton(
            onPressed: () =>
                Navigator.pop(context, (record: false, category: null)),
            child: const Text('忽略')),
        FilledButton(
            onPressed: () => Navigator.pop(
                context, (record: true, category: selection?.key)),
            child: const Text('记账')),
      ],
    );
  }
}
