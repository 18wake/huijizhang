import 'dart:async';

import 'package:flutter/material.dart';
import 'package:fluid_glass/fluid_glass.dart';
import 'package:provider/provider.dart';

import '../../core/constants/categories.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/transaction.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../state/home_controller.dart';
import '../home/widgets/bill_list.dart';
import '../home/home_palette.dart';
import '../common/hero_kit.dart';

/// ★ 搜索账单（二期）：关键词 + 类型 + 时间范围组合检索，结果按日分组。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _keyword = TextEditingController();
  final LayerBackdrop _backdrop = LayerBackdrop();
  Timer? _debounce;

  late final TransactionRepository _repository;

  /// 类型过滤：null 全部 / 0 支出 / 1 收入 / 2 转账
  int? _type;

  /// 时间范围：0 全部 / 1 本月 / 2 近三月 / 3 今年
  int _range = 0;

  List<Transaction> _results = <Transaction>[];
  bool _loading = true;
  int _request = 0;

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
    final request = ++_request;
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
    if (!mounted || request != _request) {
      return;
    }
    setState(() {
      _results = list;
      _loading = false;
    });
  }

  void _onKeywordChanged(String _) {
    _request++;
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
        title: const Text('搜索账单'),
        backgroundColor: Colors.transparent,
      ),
      body: Stack(children: [
        Positioned.fill(
            child: BackdropLayer(
                backdrop: _backdrop,
                child: ColoredBox(color: HomePalette.background(context)))),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: TextField(
                      controller: _keyword,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onChanged: _onKeywordChanged,
                      onSubmitted: (_) => _search(),
                      decoration: InputDecoration(
                        hintText: '搜索备注 / 分类名',
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        prefixIcon: const Icon(Icons.search, size: 20),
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
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: _glassFilter(
                labels: _typeLabels,
                index: _type == null ? 0 : _type! + 1,
                height: 42,
                onChanged: (index) {
                  setState(() => _type = index == 0 ? null : index - 1);
                  _search();
                },
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _glassFilter(
                labels: _rangeLabels,
                index: _range,
                height: 40,
                onChanged: (index) {
                  setState(() => _range = index);
                  _search();
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
              child: HeroCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                radius: 18,
                colors: isDark
                    ? const [Color(0xFF273957), Color(0xFF354A68)]
                    : const [Color(0xFFEAF1FF), Color(0xFFF5F8FF)],
                child: Row(
                  children: [
                    Expanded(
                        child: _summaryMetric(
                            context, '找到账单', '${_results.length} 笔', isDark)),
                    _summaryDivider(isDark),
                    Expanded(
                        child: _summaryMetric(
                            context, '支出', Fmt.money(expense), isDark)),
                    _summaryDivider(isDark),
                    Expanded(
                        child: _summaryMetric(
                            context, '收入', Fmt.money(income), isDark)),
                  ],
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
      ]),
    );
  }

  Widget _glassFilter(
      {required List<String> labels,
      required int index,
      required double height,
      required ValueChanged<int> onChanged}) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors =
        LiquidGlassColors.forBrightness(Theme.of(context).brightness).copyWith(
      accent: HomePalette.accent(context),
      container:
          HomePalette.surface(context).withValues(alpha: dark ? .42 : .55),
      content: scheme.onSurface,
    );
    return LiquidGlassTheme(
      colors: colors,
      child: LiquidBottomTabs(
        backdrop: _backdrop,
        selectedTabIndex: index,
        tabsCount: labels.length,
        height: height,
        isInteractive: !MediaQuery.disableAnimationsOf(context),
        onTabSelected: onChanged,
        children: [
          for (var i = 0; i < labels.length; i++)
            LiquidBottomTab(onPressed: () => onChanged(i), children: [
              Text(labels[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          i == index ? FontWeight.w700 : FontWeight.w500,
                      color: scheme.onSurface)),
            ]),
        ],
      ),
    );
  }

  Widget _summaryMetric(
          BuildContext context, String label, String value, bool isDark) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(
                fontSize: 11, color: AppTheme.iconForeground(isDark))),
        const SizedBox(height: 4),
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface)),
      ]);

  Widget _summaryDivider(bool isDark) => Container(
        width: 1,
        height: 30,
        margin: const EdgeInsets.symmetric(horizontal: 10),
        color: AppTheme.iconForeground(isDark).withValues(alpha: 0.18),
      );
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
