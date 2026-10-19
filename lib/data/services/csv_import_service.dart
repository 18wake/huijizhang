import '../../core/constants/categories.dart';

/// 一条解析完成、待落库的账单（CSV 导入用）。
class CsvImportEntry {
  const CsvImportEntry({
    required this.billTime,
    required this.amount,
    required this.type,
    required this.categoryKey,
    required this.categoryName,
    required this.note,
    required this.categoryGuessed,
    required this.rowNumber,
  });

  final DateTime billTime;

  /// 正数，方向由 [type] 决定（与 [Transaction] 约定一致）。
  final double amount;
  final int type;

  /// 内置分类 key（存 `category_icon` 列）。
  final String categoryKey;
  final String categoryName;
  final String note;

  /// 原文件里的分类没有匹配到内置分类，已归入「其他」。
  final bool categoryGuessed;

  /// 源文件行号（含表头，1 起），跳过行排查用。
  final int rowNumber;
}

/// CSV 解析结果：可导入条目 + 被跳过行及原因。
class CsvImportResult {
  const CsvImportResult({
    required this.entries,
    required this.skipped,
    required this.totalRows,
  });

  final List<CsvImportEntry> entries;

  /// 「第 N 行：原因」。
  final List<String> skipped;

  /// 数据行总数（不含表头，含跳过行）。
  final int totalRows;

  int countOfType(int type) =>
      entries.where((CsvImportEntry e) => e.type == type).length;

  int get guessedCount =>
      entries.where((CsvImportEntry e) => e.categoryGuessed).length;

  bool get isEmpty => entries.isEmpty;
}

/// 通用记账 CSV 导入器（纯 Dart，方便单测）。
///
/// 兼容本 App 自己导出的备份 CSV，以及随手记 / 钱迹等同类记账 App 的
/// 导出文件：识别表头别名（时间 / 金额 / 收支 / 分类 / 备注），金额支持
/// ¥ ￥、千分位、括号负数，时间支持「2026-10-19 12:30:00」「2026/10/19」
/// 「2026年10月19日」等写法；表头缺列时按金额符号推断收支。
abstract class CsvImportService {
  /// 各字段的表头别名（小写比较；先精确后包含）。
  static const List<String> timeHeaders = <String>[
    '交易时间', '记账时间', '账单时间', '交易日期', '时间', '日期', 'date', 'time',
  ];
  static const List<String> amountHeaders = <String>[
    '交易金额', '金额', '发生额', 'money', 'amount',
  ];
  static const List<String> typeHeaders = <String>[
    '收支类型', '收/支', '收支', '类型', '方向', 'type',
  ];
  static const List<String> categoryHeaders = <String>[
    '交易分类', '分类', '类别', 'category',
  ];
  static const List<String> noteHeaders = <String>[
    '商品说明', '商品', '备注', '摘要', '说明', '描述', 'title', 'note', 'memo', 'desc',
  ];

  /// 解析整份 CSV 文本。
  ///
  /// 表头缺时间或金额列时抛 [FormatException]；单行坏数据只跳过不中断，
  /// 原因进 [CsvImportResult.skipped]。
  static CsvImportResult parse(String text) {
    var content = text;
    if (content.startsWith('\uFEFF')) {
      content = content.substring(1);
    }
    final lines = content
        .split(RegExp(r'\r?\n'))
        .where((String l) => l.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      throw const FormatException('CSV 内容为空');
    }
    final delim = _detectDelim(lines.first);
    final header = _splitRow(lines.first, delim);
    final idxTime = _matchColumn(header, timeHeaders);
    final idxAmount = _matchColumn(header, amountHeaders);
    if (idxTime < 0 || idxAmount < 0) {
      throw FormatException('无法识别表头，至少需要「时间」与「金额」两列：'
          '${lines.first.trim()}');
    }
    final idxType = _matchColumn(header, typeHeaders);
    final idxCategory = _matchColumn(header, categoryHeaders);
    final idxNote = _matchColumn(header, noteHeaders);

    final entries = <CsvImportEntry>[];
    final skipped = <String>[];
    var totalRows = 0;
    for (var i = 1; i < lines.length; i++) {
      final row = _splitRow(lines[i], delim);
      if (row.every((String c) => c.trim().isEmpty)) {
        continue;
      }
      totalRows++;
      String cell(int idx) =>
          (idx >= 0 && idx < row.length) ? row[idx].trim() : '';
      final lineNo = i + 1;

      final time = parseTime(cell(idxTime));
      if (time == null) {
        skipped.add('第 $lineNo 行：时间无法识别「${cell(idxTime)}」');
        continue;
      }
      final signed = parseAmount(cell(idxAmount));
      if (signed == null) {
        skipped.add('第 $lineNo 行：金额无法识别「${cell(idxAmount)}」');
        continue;
      }
      // 方向：优先取收支列，缺列 / 认不出时按金额符号推断。
      var type = parseType(cell(idxType));
      type ??= signed < 0 ? TxType.expense : TxType.income;

      final rawCategory = cell(idxCategory);
      final resolved = resolveCategory(type, rawCategory);
      var note = cell(idxNote);
      if (note.isEmpty && rawCategory.isNotEmpty) {
        note = rawCategory;
      }
      entries.add(CsvImportEntry(
        billTime: time,
        amount: signed.abs(),
        type: type,
        categoryKey: resolved.key,
        categoryName: resolved.name,
        note: note,
        categoryGuessed: rawCategory.isNotEmpty &&
            resolved.name != rawCategory &&
            !rawCategory.contains(resolved.name),
        rowNumber: lineNo,
      ));
    }
    return CsvImportResult(
      entries: entries,
      skipped: skipped,
      totalRows: totalRows,
    );
  }

  /// 分类名 → 内置分类：精确 → 包含（长名优先）→ 「其他」兜底。
  ///
  /// 返回的 [CategoryDef] 一定属于 [type] 对应的分类表。
  static CategoryDef resolveCategory(int type, String raw) {
    final defs = AppCategories.of(type);
    final name = raw.trim();
    if (name.isEmpty) {
      return _fallback(type, defs);
    }
    for (final CategoryDef def in defs) {
      if (def.name == name) {
        return def;
      }
    }
    final byContains = defs
        .where((CategoryDef d) => name.contains(d.name))
        .toList()
      ..sort((CategoryDef a, CategoryDef b) =>
          b.name.length.compareTo(a.name.length));
    if (byContains.isNotEmpty) {
      return byContains.first;
    }
    return _fallback(type, defs);
  }

  static CategoryDef _fallback(int type, List<CategoryDef> defs) {
    final key = type == TxType.income
        ? 'other_income'
        : type == TxType.transfer
            ? 'transfer'
            : 'other_expense';
    return defs.firstWhere((CategoryDef d) => d.key == key,
        orElse: () => defs.last);
  }

  /// 金额：¥ ￥ $、千分位、全角逗号、括号负数、首尾空格都接受。
  static double? parseAmount(String raw) {
    var s = raw.trim();
    if (s.isEmpty) {
      return null;
    }
    var neg = false;
    if (s.startsWith('(') && s.endsWith(')')) {
      neg = true;
      s = s.substring(1, s.length - 1);
    }
    s = s.replaceAll(RegExp(r'[¥￥\$\s\u00a0,，元]'), '');
    if (s.startsWith('-')) {
      neg = true;
      s = s.substring(1);
    } else if (s.startsWith('+')) {
      s = s.substring(1);
    }
    final v = double.tryParse(s);
    if (v == null) {
      return null;
    }
    return neg ? -v.abs() : v.abs();
  }

  /// 时间：`2026-10-19 12:30:00` / `2026/10/19 12:30` / `2026年10月19日` /
  /// `2026.10.19` / `20261019` / ISO 字符串。
  static DateTime? parseTime(String raw) {
    final s = raw.trim();
    if (s.isEmpty) {
      return null;
    }
    final date = RegExp(r'(\d{4})[-/年.](\d{1,2})[-/月.](\d{1,2})').firstMatch(s);
    if (date != null) {
      final y = int.parse(date.group(1)!);
      final mo = int.parse(date.group(2)!);
      final d = int.parse(date.group(3)!);
      var hh = 0;
      var mi = 0;
      var ss = 0;
      final clock =
          RegExp(r'(\d{1,2}):(\d{2})(?::(\d{2}))?').firstMatch(s);
      if (clock != null) {
        hh = int.parse(clock.group(1)!);
        mi = int.parse(clock.group(2)!);
        ss = clock.group(3) != null ? int.parse(clock.group(3)!) : 0;
      }
      final dt = DateTime(y, mo, d, hh, mi, ss);
      if (dt.year == y && dt.month == mo && dt.day == d) {
        return dt;
      }
      return null;
    }
    final compact =
        RegExp(r'^(\d{4})(\d{2})(\d{2})(?:(\d{2})(\d{2})(\d{2})?)?\$')
            .firstMatch(s.replaceAll(RegExp(r'\s'), ''));
    if (compact != null) {
      return DateTime(
        int.parse(compact.group(1)!),
        int.parse(compact.group(2)!),
        int.parse(compact.group(3)!),
        int.tryParse(compact.group(4) ?? '') ?? 0,
        int.tryParse(compact.group(5) ?? '') ?? 0,
        int.tryParse(compact.group(6) ?? '') ?? 0,
      );
    }
    return DateTime.tryParse(s);
  }

  /// 收支方向：转账类词优先，其次收入，其次支出；认不出返回 null。
  static int? parseType(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.isEmpty) {
      return null;
    }
    if (s == '支' || s == '出') {
      return TxType.expense;
    }
    if (s == '收') {
      return TxType.income;
    }
    if (s == '收/支' || s == '转') {
      return TxType.transfer;
    }
    const List<String> transfer = <String>[
      '转账', '提现', '还款', 'transfer',
    ];
    const List<String> income = <String>[
      '收入', '入账', '转入', '收款', '退款', '工资', 'income', 'credit', 'refund',
    ];
    const List<String> expense = <String>[
      '支出', '消费', '付款', '支付', '扣款', '扣费', '借记', '转出', 'expense',
      'debit', 'pay',
    ];
    for (final String k in transfer) {
      if (s.contains(k)) {
        return TxType.transfer;
      }
    }
    for (final String k in income) {
      if (s.contains(k)) {
        return TxType.income;
      }
    }
    for (final String k in expense) {
      if (s.contains(k)) {
        return TxType.expense;
      }
    }
    return null;
  }

  /// 分隔符探测：数表头行里 , ; \t 三选一（引号内不计）。
  static String _detectDelim(String headerLine) {
    var best = ',';
    var bestCount = -1;
    for (final String cand in <String>[',', ';', '\t']) {
      var count = 0;
      var inQuotes = false;
      for (var i = 0; i < headerLine.length; i++) {
        final ch = headerLine[i];
        if (ch == '"') {
          inQuotes = !inQuotes;
        } else if (ch == cand && !inQuotes) {
          count++;
        }
      }
      if (count > bestCount) {
        bestCount = count;
        best = cand;
      }
    }
    return best;
  }

  /// 引号感知的单行切分（支持 `""` 转义引号）。
  static List<String> _splitRow(String line, String delim) {
    final out = <String>[];
    final sb = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < line.length && line[i + 1] == '"') {
            sb.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          sb.write(ch);
        }
      } else if (ch == '"') {
        inQuotes = true;
      } else if (ch == delim) {
        out.add(sb.toString());
        sb.clear();
      } else {
        sb.write(ch);
      }
    }
    out.add(sb.toString());
    return out;
  }

  /// 表头匹配：先精确后包含，小写比较。
  static int _matchColumn(List<String> headers, List<String> aliases) {
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < headers.length; i++) {
        final h = headers[i].trim().toLowerCase();
        if (h.isEmpty) {
          continue;
        }
        for (final String alias in aliases) {
          final a = alias.toLowerCase();
          if (pass == 0 ? h == a : h.contains(a)) {
            return i;
          }
        }
      }
    }
    return -1;
  }
}
