import 'package:flutter/foundation.dart';

import '../core/utils/formatters.dart';
import '../data/models/transaction.dart';
import '../data/repositories/transaction_repository.dart';

/// 一天的账单分组（主页流水按日倒序展示）。
class DaySection {
  const DaySection({
    required this.day,
    required this.label,
    required this.items,
    required this.expense,
    required this.income,
  });

  final DateTime day;
  final String label;

  /// 当天账单，已按 bill_time 倒序
  final List<Transaction> items;

  /// 当日支出小计
  final double expense;

  /// 当日收入小计
  final double income;

  double get balance => income - expense;
}

/// 分类支出排行（统计弹窗）。
class CategoryStat {
  const CategoryStat({
    required this.icon,
    required this.name,
    required this.amount,
  });

  final String icon;
  final String name;
  final double amount;
}

/// ★ 主页业务逻辑：月度过滤、按日倒序分组、日小计 / 月汇总、增删改编排。
///
/// 纯 Dart + Repository，可脱离 UI 直接单测。
class HomeController extends ChangeNotifier {
  HomeController(this._repository, {int? bookId, DateTime? month})
      : _bookId = bookId,
        _month = _firstDay(month ?? DateTime.now());

  final TransactionRepository _repository;

  /// 当前账本过滤（null = 不过滤），可通过 [setBook] 切换。
  int? _bookId;

  int? get bookId => _bookId;

  DateTime _month;
  List<DaySection> _sections = const <DaySection>[];
  List<Transaction> _records = const <Transaction>[];
  bool _loading = true;
  String? _error;
  double _monthExpense = 0;
  double _monthIncome = 0;

  DateTime get month => _month;
  List<DaySection> get sections => _sections;
  List<Transaction> get records => _records;
  bool get isLoading => _loading;
  String? get errorMessage => _error;
  bool get isEmpty => !_loading && _sections.isEmpty;

  /// 当月总支出
  double get monthExpense => _monthExpense;

  /// 当月总收入
  double get monthIncome => _monthIncome;

  /// 当月结余
  double get monthBalance => _monthIncome - _monthExpense;

  /// 当月账单笔数
  int get monthCount => _records.length;

  /// 载入某个月（月份选择器 / 上下月切换统一入口）。
  Future<void> loadMonth(DateTime month) async {
    _month = _firstDay(month);
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final rows = await _repository.byMonth(_month, bookId: _bookId);
      _records = rows;
      _sections = groupByDay(rows);
      var expense = 0.0;
      var income = 0.0;
      for (final tx in rows) {
        if (tx.isExpense) {
          expense += tx.amount;
        }
        if (tx.isIncome) {
          income += tx.amount;
        }
      }
      _monthExpense = expense;
      _monthIncome = income;
    } catch (e) {
      // 本地库读取异常：给出可重试的错误态，不白屏
      _error = '本地数据读取失败：$e';
      _records = const <Transaction>[];
      _sections = const <DaySection>[];
      _monthExpense = 0;
      _monthIncome = 0;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// 下拉刷新 / 增删改后刷新
  Future<void> refresh() => loadMonth(_month);

  /// 切换账本过滤（我的账本页选择账本后调用），切完立即重载当前月。
  Future<void> setBook(int? bookId) async {
    _bookId = bookId;
    await loadMonth(_month);
  }

  Future<void> goPreviousMonth() =>
      loadMonth(DateTime(_month.year, _month.month - 1));

  Future<void> goNextMonth() =>
      loadMonth(DateTime(_month.year, _month.month + 1));

  Future<void> pickMonth(DateTime month) => loadMonth(month);

  /// 记一笔 / 编辑一笔（由快速记账弹窗调用）。
  Future<void> saveTransaction(Transaction tx, {Transaction? editing}) async {
    if (editing?.id != null) {
      await _repository.update(tx.copyWith(id: editing!.id));
    } else {
      await _repository.insert(tx);
    }
    await loadMonth(_month);
  }

  /// 删除账单（软删除，事务内完成）。
  Future<void> removeTransaction(Transaction tx) async {
    final id = tx.id;
    if (id == null) {
      return;
    }
    await _repository.softDelete(id);
    await loadMonth(_month);
  }

  /// 报销打标：1 可报销 / 2 已报销 / 0 取消。
  Future<void> updateReimburseStatus(Transaction tx, int status) async {
    final id = tx.id;
    if (id == null) {
      return;
    }
    await _repository.setReimburseStatus(id, status);
    await loadMonth(_month);
  }

  /// 分类支出排行（默认前 5），数据来自已加载的当月账单，零额外 IO。
  List<CategoryStat> topCategories({int limit = 5}) {
    final totals = <String, double>{};
    final names = <String, String>{};
    for (final tx in _records) {
      if (!tx.isExpense) {
        continue;
      }
      totals[tx.categoryIcon] = (totals[tx.categoryIcon] ?? 0) + tx.amount;
      names[tx.categoryIcon] = tx.categoryName;
    }
    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries
        .take(limit)
        .map((e) => CategoryStat(
              icon: e.key,
              name: names[e.key] ?? '',
              amount: e.value,
            ))
        .toList();
  }

  /// 按日期分组：输入需按 bill_time 倒序（仓储已保证），
  /// 用有序 Map 聚合，输出天然保持「最近的花费在最上面」。
  static List<DaySection> groupByDay(List<Transaction> sorted) {
    final grouped = <String, List<Transaction>>{};
    for (final tx in sorted) {
      grouped.putIfAbsent(Fmt.ymd(tx.billTime), () => <Transaction>[]).add(tx);
    }
    final sections = <DaySection>[];
    for (final entry in grouped.entries) {
      final items = entry.value;
      var expense = 0.0;
      var income = 0.0;
      for (final tx in items) {
        if (tx.isExpense) {
          expense += tx.amount;
        }
        if (tx.isIncome) {
          income += tx.amount;
        }
      }
      final first = items.first.billTime;
      final day = DateTime(first.year, first.month, first.day);
      sections.add(DaySection(
        day: day,
        label: Fmt.dayLabel(day),
        items: items,
        expense: expense,
        income: income,
      ));
    }
    return sections;
  }

  /// 归一到当月 1 号 00:00。
  static DateTime _firstDay(DateTime date) => DateTime(date.year, date.month);
}
