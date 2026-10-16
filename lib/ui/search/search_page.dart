import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/categories.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/transaction.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../state/home_controller.dart';
import '../home/widgets/bill_list.dart';

/// ★ 搜索账单（二期）：关键词 + 类型 + 时间范围组合检索，结果按日分组。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _keyword = TextEditingController();
  Timer? _debounce;

  late final TransactionRepository _repository;

  /// 类型过滤：null 全部 / 0 支出 / 1 收入 / 2 转账
  int? _type;

  /// 时间范围：0 全部 / 1 本月 / 2 近三月 / 3 今年
  int _range = 0;

  List<Transaction> _results = <Transaction>[];
  bool _loading = true;

  static const List<String> _typeLabels = <String>['全部', '支出', '收入', '转账'];
  static const List<String> _rangeLabels = <String>['全部', '本月', '近三月', '今年'];

  @override
  void initState() {
    super.initState();
    _repository = context.read<TransactionRepository>();
    _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() => _loading = true);
    final now = DateTime.now();
    DateTime? from;
    DateTime? to;
    switch (_range) {
      case 1:
        from = DateTime(now.year, now.month);
        to = DateTime(now.year, now.month + 1);
      case 2:
        from = DateTime(now.year, now.month - 2);
        to = DateTime(now.year, now.month + 1);
      case 3:
        from = DateTime(now.year);
        to = DateTime(now.year + 1);
    }
    final list = await _repository.search(
      keyword: _keyword.text,
      from: from,
      to: to,
      type: _type,
      limit: 500,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _results = list;
      _loading = false;
    });
  }

  void _onKeywordChanged(String _) {
    setState(() {}); // 刷新清除按钮显隐
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  @override
  Widget build(BuildContext context) {
    final expense = _results
        .where((tx) => tx.type == TxType.expense)
        .fold<double>(0, (sum, tx) => sum + tx.amount);
    final income = _results
        .where((tx) => tx.type == TxType.income)
        .fold<double>(0, (sum, tx) => sum + tx.amount);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _keyword,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _onKeywordChanged,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            hintText: '搜索备注 / 分类名',
            border: InputBorder.none,
            suffixIcon: _keyword.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear, size: 20),
                    onPressed: () {
                      _keyword.clear();
                      _search();
                    },
                  ),
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _filterRow(
              _typeLabels,
              _type == null ? 0 : _type! + 1,
              (index) {
                setState(() => _type = index == 0 ? null : index - 1);
                _search();
              },
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _filterRow(
              _rangeLabels,
              _range,
              (index) {
                setState(() => _range = index);
                _search();
              },
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '共 ${_results.length} 笔 · 支出 ${Fmt.money(expense)} · 收入 ${Fmt.money(income)}',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.iconForeground(isDark),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _results.isEmpty
                    ? const _EmptyHint()
                    : RefreshIndicator(
                        onRefresh: _search,
                        child: BillList(
                          sections: HomeController.groupByDay(_results),
                          onChanged: _search,
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _filterRow(
    List<String> labels,
    int selected,
    ValueChanged<int> onSelected,
  ) {
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: labels.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final isSelected = index == selected;
          return ChoiceChip(
            label: Text(labels[index]),
            selected: isSelected,
            onSelected: (_) => onSelected(index),
            labelStyle: TextStyle(
              fontSize: 13,
              color: isSelected ? Colors.white : null,
            ),
            selectedColor: AppTheme.primary,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          );
        },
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
          Icon(Icons.search_off, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          const Text('没有找到相关账单', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 4),
          Text(
            '试试换个关键词，或调整类型 / 时间筛选',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }
}
