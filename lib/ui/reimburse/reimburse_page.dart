import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/transaction.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../state/home_controller.dart';
import '../home/widgets/bill_list.dart';

/// ★ 报销管理（二期）：汇总「可报销 / 已报销」账单，看板 + 分组流水。
///
/// 点击账单进入详情弹窗，可在弹窗里打标（可报销 / 已报销 / 取消报销）。
class ReimbursePage extends StatefulWidget {
  const ReimbursePage({super.key});

  @override
  State<ReimbursePage> createState() => _ReimbursePageState();
}

class _ReimbursePageState extends State<ReimbursePage> {
  late final TransactionRepository _repository;

  /// 0 全部 / 1 待报销 / 2 已报销
  int _tab = 0;

  List<Transaction> _all = <Transaction>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repository = context.read<TransactionRepository>();
    _load();
  }

  Future<void> _load() async {
    final list = await _repository.search(
      reimburseStatuses: const <int>[1, 2],
      limit: 500,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _all = list;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pending =
        _all.where((tx) => tx.reimburseStatus == 1).toList(growable: false);
    final done =
        _all.where((tx) => tx.reimburseStatus == 2).toList(growable: false);
    final pendingSum = pending.fold<double>(0, (sum, tx) => sum + tx.amount);
    final doneSum = done.fold<double>(0, (sum, tx) => sum + tx.amount);

    final visible = switch (_tab) {
      1 => pending,
      2 => done,
      _ => _all,
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('报销管理'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(46),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: <Widget>[
                _tabChip(isDark, '全部', 0, _all.length),
                const SizedBox(width: 8),
                _tabChip(isDark, '待报销', 1, pending.length),
                const SizedBox(width: 8),
                _tabChip(isDark, '已报销', 2, done.length),
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _summaryCard(
                    context,
                    title: '待报销',
                    count: pending.length,
                    amount: pendingSum,
                    color: AppTheme.expense(isDark),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _summaryCard(
                    context,
                    title: '已报销',
                    count: done.length,
                    amount: doneSum,
                    color: AppTheme.income(isDark),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                    ? const _EmptyHint()
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: BillList(
                          sections: HomeController.groupByDay(visible),
                          onChanged: _load,
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _tabChip(bool isDark, String label, int value, int count) {
    final selected = _tab == value;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _tab = value),
        child: Container(
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppTheme.primary : AppTheme.iconBackground(isDark),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$label $count',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppTheme.iconForeground(isDark),
            ),
          ),
        ),
      ),
    );
  }

  Widget _summaryCard(
    BuildContext context, {
    required String title,
    required int count,
    required double amount,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 6),
          Text(
            Fmt.money(amount),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$count 笔',
            style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.receipt_long, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          const Text('暂无报销账单', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 4),
          Text(
            '在账单详情里把账单标为「可报销」后会出现在这里',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }
}
