import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../home/home_palette.dart';
import 'settings_kit.dart';

class RecordLogEntry {
  const RecordLogEntry(this.time, this.message, this.raw);
  final DateTime? time;
  final String message;
  final String raw;

  static final _header =
      RegExp(r'^\[(\d\d-\d\d \d\d:\d\d:\d\d\.\d{3})\] ?', multiLine: true);
  static final _stamp = DateFormat('yyyy-MM-dd HH:mm:ss.SSS', 'en_US');

  static List<RecordLogEntry> diagnostics(String text, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final headers = _header.allMatches(text).toList();
    final rows = <RecordLogEntry>[];
    // 文件按字节数截断时，开头可能只剩半条记录。
    final fragment = text
        .substring(0, headers.isEmpty ? text.length : headers.first.start)
        .trim();
    if (fragment.isNotEmpty) rows.add(RecordLogEntry(null, fragment, fragment));
    for (final (i, header) in headers.indexed) {
      final end = i + 1 == headers.length ? text.length : headers[i + 1].start;
      final stamp = header[1]!;
      // Android 每天轮换文件，旧格式没有年份。元旦首次写入前仍可能读到去年日志。
      final year = int.parse(stamp.substring(0, 2)) > today.month
          ? today.year - 1
          : today.year;
      final time = _stamp.tryParseStrict('$year-$stamp');
      rows.add(RecordLogEntry(time, text.substring(header.end, end).trimRight(),
          text.substring(header.start, end).trimRight()));
    }
    return _newestFirst(rows.reversed);
  }

  static List<RecordLogEntry> skipped(List<Map<String, dynamic>> log) {
    return _newestFirst(log.map((row) {
      final millis = row['time'];
      final time = millis is int && millis.abs() <= 8640000000000000
          ? DateTime.fromMillisecondsSinceEpoch(millis)
          : null;
      final message = [row['reason'], row['title'], row['text']]
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .join('\n');
      return RecordLogEntry(time, message,
          time == null ? message : '[${_stamp.format(time)}] $message');
    }));
  }

  static List<RecordLogEntry> _newestFirst(Iterable<RecordLogEntry> entries) {
    final ordered = entries.indexed.toList()
      ..sort((a, b) {
        final x = a.$2.time, y = b.$2.time;
        final order = x == null
            ? (y == null ? 0 : 1)
            : y == null
                ? -1
                : y.compareTo(x);
        return order == 0 ? a.$1.compareTo(b.$1) : order;
      });
    return ordered.map((e) => e.$2).toList();
  }

  bool matches(DateTime? day, int? start, int? end) {
    final t = time;
    if (t == null) return day == null && start == null && end == null;
    if (day != null && !DateUtils.isSameDay(day, t)) return false;
    final minute = t.hour * 60 + t.minute;
    return start == null || (minute >= start && minute <= (end ?? start));
  }
}

class RecordLogPage extends StatefulWidget {
  const RecordLogPage(
      {super.key,
      required this.title,
      required this.entries,
      required this.clear,
      required this.hint});
  final String title, hint;
  final List<RecordLogEntry> entries;
  final Future<void> Function() clear;

  @override
  State<RecordLogPage> createState() => _RecordLogPageState();
}

class _RecordLogPageState extends State<RecordLogPage> {
  DateTime? day;
  int? start, end;
  final dates = DateFormat('yyyy-MM-dd', 'en_US');
  final timestamps = DateFormat('MM-dd HH:mm:ss.SSS', 'en_US');
  late final days = widget.entries
      .map((e) => e.time)
      .whereType<DateTime>()
      .map(DateUtils.dateOnly)
      .toSet();
  String clock(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

  Future<void> pick(bool isEnd) async {
    final latest = widget.entries
        .firstWhere((e) =>
            e.time != null && (day == null || DateUtils.isSameDay(day, e.time)))
        .time!;
    final initial =
        (isEnd ? end : null) ?? start ?? latest.hour * 60 + latest.minute;
    final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
        helpText: isEnd ? '选择结束时间' : '选择时间',
        cancelText: '取消',
        confirmText: '确定',
        hourLabelText: '时',
        minuteLabelText: '分',
        errorInvalidText: '请输入有效时间',
        builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
            child: child!));
    if (!mounted || picked == null) return;
    final minute = picked.hour * 60 + picked.minute;
    if (isEnd && minute < start!) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('结束时间不能早于开始时间')));
      return;
    }
    setState(() {
      if (isEnd) {
        end = minute;
      } else {
        start = minute;
        if (end != null && end! < minute) end = null;
      }
    });
  }

  Future<void> clearAll() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text('清空全部${widget.title}？'),
                content: const Text('包括筛选范围外的记录，清空后无法恢复。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('取消')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('清空全部')),
                ]));
    if (confirmed != true || !mounted) return;
    await widget.clear();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = day != null || start != null;
    final rows =
        widget.entries.where((e) => e.matches(day, start, end)).toList();
    return SettingsScreen(
        title: widget.title,
        actions: [
          IconButton(
              tooltip: '复制当前结果',
              icon: const Icon(Icons.copy_outlined),
              onPressed: rows.isEmpty
                  ? null
                  : () async {
                      await Clipboard.setData(ClipboardData(
                          text: rows.map((e) => e.raw).join('\n')));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('已复制 ${rows.length} 条记录')));
                      }
                    }),
          IconButton(
              tooltip: '清空全部',
              icon: const Icon(Icons.delete_outline),
              onPressed: widget.entries.isEmpty ? null : clearAll),
        ],
        body: ListView.builder(
            key: ValueKey((day, start, end)),
            padding: settingsInsets,
            itemCount: rows.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SettingsNotice(Icons.info_outline, widget.hint),
                      if (days.isNotEmpty)
                        Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              PopupMenuButton<DateTime>(
                                  tooltip: '选择日期',
                                  onSelected: (value) =>
                                      setState(() => day = value),
                                  itemBuilder: (_) => [
                                        for (final d in days)
                                          PopupMenuItem(
                                              value: d,
                                              child: Text(dates.format(d)))
                                      ],
                                  child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 14),
                                      child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                                Icons.calendar_today_outlined,
                                                size: 17),
                                            const SizedBox(width: 6),
                                            Text(day == null
                                                ? '全部日期'
                                                : dates.format(day!)),
                                            const Icon(Icons.arrow_drop_down)
                                          ]))),
                              OutlinedButton.icon(
                                  onPressed: () => pick(false),
                                  icon: const Icon(Icons.schedule, size: 18),
                                  label: Text(
                                      start == null ? '选择时间' : clock(start!))),
                              if (start != null)
                                OutlinedButton(
                                    onPressed: () => pick(true),
                                    child: Text(end == null
                                        ? '添加结束时间'
                                        : '至 ${clock(end!)}')),
                              if (filtered)
                                TextButton(
                                    onPressed: () => setState(() {
                                          day = null;
                                          start = end = null;
                                        }),
                                    child: const Text('重置')),
                            ]),
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text('最新在前 · ${rows.length} 条',
                              style: Theme.of(context).textTheme.bodySmall)),
                      if (rows.isEmpty)
                        Center(
                            child: Padding(
                                padding: const EdgeInsets.only(top: 40),
                                child: Text(filtered
                                    ? '该时间没有记录'
                                    : '暂无${widget.title}'))),
                    ]);
              }
              final entry = rows[index - 1];
              return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: HomePalette.surface(context),
                      borderRadius: BorderRadius.circular(16)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            entry.time == null
                                ? '时间未知'
                                : timestamps.format(entry.time!),
                            style: TextStyle(
                                color: HomePalette.accent(context),
                                fontWeight: FontWeight.w600,
                                fontSize: 13)),
                        const SizedBox(height: 6),
                        SelectableText(entry.message,
                            style: const TextStyle(fontSize: 13, height: 1.5)),
                      ]));
            }));
  }
}
