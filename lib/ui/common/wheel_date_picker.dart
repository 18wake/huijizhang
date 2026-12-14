import 'package:flutter/material.dart';

/// 年 / 月 / 日 三列滚轮日期选择器（底部弹窗）。
///
/// 版式沿用最初的简版选择器：标题 + 滚轮 + 「今天 / 确定」按钮；
/// 与最初的差异：
/// 1. 支持完整「年月日」选择（调用方按钮仍只显示年月）；
/// 2. 滚轮平面化渲染（`diameterRatio` 极大 + 关闭放大镜），
///    上下滑动时**不再有字体变形**；
/// 3. 上下边缘改为**渐变淡出**（渐变遮罩），视觉柔和。
///
/// [showDay] 为 false 时只展示 年 / 月 两列（首页月份切换专用），
/// 其余场景一律 true 强制选到「日」。
Future<void> showWheelDatePicker({
  required BuildContext context,
  required DateTime initial,
  required ValueChanged<DateTime> onPicked,
  bool showDay = true,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: !showDay,
    backgroundColor: Colors.transparent,
    builder: (_) => _WheelDatePickerSheet(
      initial: initial,
      onPicked: onPicked,
      showDay: showDay,
    ),
  );
}

/// 年 / 月 两列滚轮选择器（首页顶部月份切换专用，不出现「日」列）。
Future<void> showWheelMonthPicker({
  required BuildContext context,
  required DateTime initial,
  required ValueChanged<DateTime> onPicked,
}) {
  return showWheelDatePicker(
    context: context,
    initial: DateTime(initial.year, initial.month),
    onPicked: (d) => onPicked(DateTime(d.year, d.month)),
    showDay: false,
  );
}

class _WheelDatePickerSheet extends StatefulWidget {
  const _WheelDatePickerSheet({
    required this.initial,
    required this.onPicked,
    this.showDay = true,
  });

  final DateTime initial;
  final ValueChanged<DateTime> onPicked;
  final bool showDay;

  @override
  State<_WheelDatePickerSheet> createState() => _WheelDatePickerSheetState();
}

class _WheelDatePickerSheetState extends State<_WheelDatePickerSheet> {
  static const int _minYear = 2020;
  static const int _maxYear = 2035;
  static const double _itemExtent = 44;

  late int _year = _bound(widget.initial.year, _minYear, _maxYear);
  late int _month = widget.initial.month;
  late int _day = widget.initial.day;

  late final FixedExtentScrollController _yearController =
      FixedExtentScrollController(initialItem: _year - _minYear);
  late final FixedExtentScrollController _monthController =
      FixedExtentScrollController(initialItem: _month - 1);
  late final FixedExtentScrollController _dayController =
      FixedExtentScrollController(initialItem: _day - 1);

  static int _bound(int value, int min, int max) =>
      value < min ? min : (value > max ? max : value);

  /// 当前年月的实际天数（处理 28/29/30/31）
  int get _daysInMonth => DateTime(_year, _month + 1, 0).day;

  @override
  void dispose() {
    _yearController.dispose();
    _monthController.dispose();
    _dayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color surface =
        isDark ? const Color(0xFF171C24) : Colors.white;
    final Color surfaceClear =
        isDark ? const Color(0x00171C24) : const Color(0x00FFFFFF);
    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : const Color(0xFFE6EAF0),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            widget.showDay ? '选择日期' : '选择年月',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF1F2733),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.showDay ? '滑动选择 年 / 月 / 日' : '滑动选择 年 / 月',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white54 : const Color(0xFF98A2B3),
            ),
          ),
          const SizedBox(height: 8),
          // 三列滚轮 + 上下渐变淡出
          SizedBox(
            height: _itemExtent * 5,
            child: Stack(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _wheel(
                        controller: _yearController,
                        itemCount: _maxYear - _minYear + 1,
                        labelOf: (index) => '${_minYear + index}年',
                        selectedValue: _year,
                        valueOf: (index) => _minYear + index,
                        onSelected: (index) => _onYearMonthChanged(
                          year: _minYear + index,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _wheel(
                        controller: _monthController,
                        itemCount: 12,
                        labelOf: (index) => '${index + 1}月',
                        selectedValue: _month,
                        valueOf: (index) => index + 1,
                        onSelected: (index) => _onYearMonthChanged(
                          month: index + 1,
                        ),
                      ),
                    ),
                    if (widget.showDay)
                      Expanded(
                        child: _wheel(
                          controller: _dayController,
                          itemCount: _daysInMonth,
                          labelOf: (index) => '${index + 1}日',
                          selectedValue: _day,
                          valueOf: (index) => index + 1,
                          onSelected: (index) =>
                              setState(() => _day = index + 1),
                        ),
                      ),
                  ],
                ),
                // 渐变遮罩：顶部淡出
                _fadeOverlay(top: true, color: surface, clearColor: surfaceClear),
                // 渐变遮罩：底部淡出
                _fadeOverlay(top: false, color: surface, clearColor: surfaceClear),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: _goToday,
                  child: Text(widget.showDay ? '今天' : '本月'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    widget.onPicked(
                      DateTime(_year, _month, widget.showDay ? _day : 1),
                    );
                    Navigator.of(context).pop();
                  },
                  child: const Text('确定'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 平面化滚轮：极大 diameterRatio + 关闭放大镜 → 滑动时字体不变形
  Widget _wheel({
    required FixedExtentScrollController controller,
    required int itemCount,
    required String Function(int index) labelOf,
    required int selectedValue,
    required int Function(int index) valueOf,
    required ValueChanged<int> onSelected,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: _itemExtent,
      physics: const FixedExtentScrollPhysics(),
      useMagnifier: false,
      diameterRatio: 100000, // 平面化，消除边缘透视变形
      onSelectedItemChanged: onSelected,
      childDelegate: ListWheelChildBuilderDelegate(
        childCount: itemCount,
        builder: (context, index) {
          final bool selected = valueOf(index) == selectedValue;
          return Center(
            child: Text(
              labelOf(index),
              style: TextStyle(
                fontSize: 16,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected
                    ? const Color(0xFF2F6BFF)
                    : (isDark ? Colors.white54 : const Color(0xFF98A2B3)),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 上下渐变淡出遮罩（替代滚轮圆柱透视的视觉处理）
  Widget _fadeOverlay({
    required bool top,
    required Color color,
    required Color clearColor,
  }) {
    return IgnorePointer(
      child: Align(
        alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: top ? Alignment.topCenter : Alignment.bottomCenter,
              end: top ? Alignment.bottomCenter : Alignment.topCenter,
              colors: <Color>[color, clearColor],
            ),
          ),
        ),
      ),
    );
  }

  /// 年 / 月 变化后修正日（如 1月31日 → 2月 变为 2月28/29日）
  void _onYearMonthChanged({int? year, int? month}) {
    setState(() {
      if (year != null) {
        _year = year;
      }
      if (month != null) {
        _month = month;
      }
      final int maxDay = _daysInMonth;
      if (_day > maxDay) {
        _day = maxDay;
      }
    });
    if (widget.showDay && _day - 1 != _dayController.selectedItem) {
      _dayController.jumpToItem(_day - 1);
    }
  }

  void _goToday() {
    final DateTime now = DateTime.now();
    setState(() {
      _year = _bound(now.year, _minYear, _maxYear);
      _month = now.month;
      _day = now.day;
    });
    _yearController.jumpToItem(_year - _minYear);
    _monthController.jumpToItem(_month - 1);
    if (widget.showDay) _dayController.jumpToItem(_day - 1);
  }
}
