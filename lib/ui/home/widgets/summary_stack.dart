import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../state/home_controller.dart';
import '../../assets/assets_page.dart';
import '../home_palette.dart';
import 'budget_overview_card.dart';
import 'daily_spending_card.dart';
import 'month_summary_header.dart';
import 'net_asset_card.dart';
import 'stack_cards_config.dart';

class SummaryStack extends StatefulWidget {
  const SummaryStack({super.key, required this.controller});

  final HomeController controller;

  @override
  State<SummaryStack> createState() => _SummaryStackState();
}

class _SummaryStackState extends State<SummaryStack> {
  static const _peek = 16.0;
  StackCardsConfig _config = StackCardsConfig.defaults();
  SharedPreferences? _prefs;
  int _front = StackCardsConfig.income;
  double _drag = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPreferences());
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final saved = prefs.getStringList(StackCardsConfig.prefKey);
    setState(() {
      _prefs = prefs;
      _config = saved != null
          ? StackCardsConfig.decode(saved)
          : StackCardsConfig.fromLegacy(
              prefs.getStringList(StackCardsConfig.legacyPrefKey));
      if (!_config.contains(_front)) _front = _config.visible.first;
    });
  }

  void _endDrag(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    final distance = _drag;
    setState(() {
      _drag = 0;
      if (distance.abs() < 36 && speed.abs() < 220) return;
      final visible = _config.visible;
      final delta = (distance == 0 ? speed : distance) < 0 ? 1 : -1;
      _front = visible[(visible.indexOf(_front) + delta) % visible.length];
    });
  }

  void _openPicker() {
    final prefs = _prefs;
    if (prefs == null) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => StatefulBuilder(
          builder: (context, updateSheet) => ListView(
                shrinkWrap: true,
                children: [
                  const ListTile(title: Text('设置首页卡片')),
                  for (var index = 0;
                      index < StackCardsConfig.names.length;
                      index++)
                    SwitchListTile(
                      title: Text(StackCardsConfig.names[index]),
                      value: _config.contains(index),
                      onChanged: _config.visible.length == 1 &&
                              _config.contains(index)
                          ? null
                          : (enabled) {
                              setState(() {
                                _config = enabled
                                    ? _config.add(index)
                                    : _config.remove(index);
                                if (!_config.contains(_front)) {
                                  _front = _config.visible.first;
                                }
                              });
                              updateSheet(() {});
                              unawaited(prefs.setStringList(
                                  StackCardsConfig.prefKey, _config.encode()));
                            },
                    ),
                ],
              )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _config.visible;
    final start = visible.indexOf(_front);
    final order = [...visible.skip(start), ...visible.take(start)];
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cardHeight = 190 + (scale - 1).clamp(0.0, 2.0) * 58;
    final duration = MediaQuery.disableAnimationsOf(context) || _drag != 0
        ? Duration.zero
        : const Duration(milliseconds: 230);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: order.length > 1
              ? (details) => setState(() {
                    _drag = (_drag + details.delta.dy).clamp(-72.0, 72.0);
                  })
              : null,
          onVerticalDragEnd: order.length > 1 ? _endDrag : null,
          onVerticalDragCancel:
              order.length > 1 ? () => setState(() => _drag = 0) : null,
          onLongPress: _openPicker,
          child: SizedBox(
            height: cardHeight + _peek * (order.length - 1),
            child: Stack(clipBehavior: Clip.none, children: [
              for (var rank = order.length - 1; rank >= 0; rank--)
                AnimatedPositioned(
                  key: ValueKey(order[rank]),
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  top: rank * _peek,
                  left: rank * 9,
                  right: rank * 9,
                  height: cardHeight,
                  child: Transform.translate(
                    offset: Offset(0, _drag * (rank == 0 ? .82 : -.14)),
                    child: IgnorePointer(
                      ignoring: rank != 0,
                      child: ExcludeSemantics(
                        excluding: rank != 0,
                        child: Material(
                          color: _cardColor(context, order[rank]),
                          elevation: rank == 0 ? 2 : 0,
                          borderRadius: BorderRadius.circular(20),
                          clipBehavior: Clip.antiAlias,
                          child: rank == 0 || _drag != 0
                              ? _card(order[rank])
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        Row(children: [
          Expanded(
              child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final id in visible)
                Semantics(
                  selected: id == _front,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _front = id),
                    style: TextButton.styleFrom(
                      foregroundColor: id == _front
                          ? HomePalette.accent(context)
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    icon: Icon(Icons.fiber_manual_record,
                        size: id == _front ? 8 : 5),
                    label: Text(StackCardsConfig.names[id]),
                  ),
                ),
            ]),
          )),
          IconButton(
              tooltip: '设置首页卡片',
              onPressed: _openPicker,
              icon: const Icon(Icons.tune_rounded, size: 18)),
        ]),
        if (!_config.contains(StackCardsConfig.budget))
          BudgetOverviewCard(
              controller: widget.controller, outerPadding: false, strip: true),
      ]),
    );
  }

  Color _cardColor(BuildContext context, int id) => switch (id) {
        StackCardsConfig.income => HomePalette.summary(context),
        StackCardsConfig.daily => HomePalette.chart(context),
        StackCardsConfig.budget => HomePalette.budget(context),
        StackCardsConfig.asset => HomePalette.asset(context),
        _ => HomePalette.surface(context),
      };

  Widget _card(int id) => switch (id) {
        StackCardsConfig.income =>
          MonthSummaryHeader(controller: widget.controller),
        StackCardsConfig.daily =>
          DailySpendingCard(controller: widget.controller),
        StackCardsConfig.budget => BudgetOverviewCard(
            controller: widget.controller,
            outerPadding: false,
            compact: true,
            strip: true),
        _ => InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const AssetsPage(),
            )),
            child:
                LiveNetAssetCard(controller: widget.controller, compact: true),
          ),
      };
}
