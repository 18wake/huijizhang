import '../constants/categories.dart';

/// 金额 / 日期 / 分组文案格式化（纯本地实现，无国际化包依赖）。
class Fmt {
  const Fmt._();

  static String two(int n) => n < 10 ? '0$n' : '$n';

  /// 1234.5 -> `¥1,234.50`
  static String money(double value, {bool symbol = true}) {
    final negative = value < 0;
    final text = value.abs().toStringAsFixed(2);
    final parts = text.split('.');
    final intPart = parts[0];
    final buffer = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      if (i > 0 && (intPart.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(intPart[i]);
    }
    return '${negative ? '-' : ''}${symbol ? '¥' : ''}$buffer.${parts[1]}';
  }

  /// 带符号金额：支出 `-¥12.00`、收入 `+¥12.00`、转账 `¥12.00`。
  static String signed(int type, double amount) {
    if (type == TxType.expense) {
      return '-${money(amount)}';
    }
    if (type == TxType.income) {
      return '+${money(amount)}';
    }
    return money(amount);
  }

  /// `2026-10`
  static String month(DateTime date) => '${date.year}-${two(date.month)}';

  /// `2026年10月`
  static String monthCN(DateTime date) => '${date.year}年${date.month}月';

  /// `2026-10-18`
  static String ymd(DateTime date) =>
      '${date.year}-${two(date.month)}-${two(date.day)}';

  /// `09:26`
  static String hm(DateTime date) => '${two(date.hour)}:${two(date.minute)}';

  /// `2026-10-18 09:26`
  static String ymdhm(DateTime date) => '${ymd(date)} ${hm(date)}';

  /// 日期分组文案：`今天` / `昨天` / `10月14日` / `2025年12月3日`。
  static String dayLabel(DateTime date, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final todayKey = DateTime(today.year, today.month, today.day);
    final day = DateTime(date.year, date.month, date.day);
    final diff = todayKey.difference(day).inDays;
    if (diff <= 0) {
      return '今天';
    }
    if (diff == 1) {
      return '昨天';
    }
    if (day.year == today.year) {
      return '${day.month}月${day.day}日';
    }
    return '${day.year}年${day.month}月${day.day}日';
  }
}
