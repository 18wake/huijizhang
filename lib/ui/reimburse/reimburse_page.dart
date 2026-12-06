import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/formatters.dart';
import '../../data/models/transaction.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../state/home_controller.dart';
import '../common/hero_kit.dart';
import '../home/widgets/bill_list.dart';
import '../home/home_palette.dart';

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
        title: const Text(''),
        backgroundColor: Colors.transparent,
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  '报销管理',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 14),
                AnimatedSegmentedControl(
                  labels: <String>[
                    '全部 ${_all.length}',
                    '待报销 ${pending.length}',
                    '已报销 ${done.length}',
                  ],
                  index: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _summaryCard(
                    title: '待报销',
                    count: pending.length,
                    amount: pendingSum,
                    highlight: true,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _summaryCard(
                    title: '已报销',
                    count: done.length,
                    amount: doneSum,
                    highlight: false,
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

  Widget _summaryCard({
    required String title,
    required int count,
    required double amount,
    required bool highlight,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = highlight ? Colors.white : scheme.onSurface;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: highlight
            ? HomePalette.summary(context)
            : HomePalette.tint(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: TextStyle(
                fontSize: 12, color: foreground.withValues(alpha: .72))),
        const SizedBox(height: 10),
        FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(Fmt.money(amount),
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: foreground))),
        const SizedBox(height: 6),
        Text('$count 笔',
            style: TextStyle(
                fontSize: 12, color: foreground.withValues(alpha: .72))),
      ]),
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
