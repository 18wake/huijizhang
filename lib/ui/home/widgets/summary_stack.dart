import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_theme.dart';
import '../../../state/home_controller.dart';
import '../../assets/assets_page.dart';
import 'budget_overview_card.dart';
import 'month_summary_header.dart';
import 'net_asset_card.dart';
import 'stack_cards_config.dart';

/// 首页概览支持标签切换、横滑与自定义显示卡片。
class SummaryStack extends StatefulWidget {
  const SummaryStack({super.key, required this.controller});

  final HomeController controller;

  @override
  State<SummaryStack> createState() => _SummaryStackState();
}

class _SummaryStackState extends State<SummaryStack> {
  /// 堆中卡片显隐配置（用户长按可自主增减，持久化）。
  StackCardsConfig _config = StackCardsConfig.all();

  SharedPreferences? _prefs;

  /// 当前在最前的卡片在 [StackCardsConfig.visible] 中的位置。
  int _front = 0;

  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (!mounted) {
      return;
    }
    setState(() {
      _prefs = prefs;
      _config = StackCardsConfig.decode(
          prefs.getStringList(StackCardsConfig.prefKey));
      _front = _front.clamp(0, _config.visible.length - 1);
    });
  }

  Future<void> _saveConfig() async {
    await _prefs?.setStringList(StackCardsConfig.prefKey, _config.encode());
  }

  void _bringToFront(int position) {
    if (!mounted || position == _front) return;
    setState(() => _front = position);
  }

  /// 上滑（dir=1）下一张，下滑（dir=2）上一张。
  void _cycle(int dir) {
    if (!mounted) return;
    setState(() => _front = (_front + dir) % _config.visible.length);
  }

  /// 长按：卡片配置面板，自主增减堆中卡片。
  /// 风格对齐全 App 统一的动作单（showAppActionSheet）：透明底 +
  /// 悬浮圆角卡片 + 独立「取消」按钮，明暗两套配色。
  void _openCardPicker() {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final Color titleColor = isDark ? Colors.white54 : const Color(0xFF98A2B3);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder:
              (BuildContext context, void Function(void Function()) setSheet) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Row(
                              children: <Widget>[
                                Text('首页卡片',
                                    style: TextStyle(
                                        fontSize: 13, color: titleColor)),
                                const Spacer(),
                                Text('至少保留一张',
                                    style: TextStyle(
                                        fontSize: 12, color: titleColor)),
                              ],
                            ),
                          ),
                          for (int i = 0; i < StackCardsConfig.ids.length; i++)
                            _cardToggleRow(i, isDark, setSheet),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: cardColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 15),
                        ),
                        onPressed: () => Navigator.pop(sheetContext),
                        child: Text(
                          '取消',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color:
                                isDark ? Colors.white : const Color(0xFF1F2733),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _cardToggleRow(
      int index, bool isDark, void Function(void Function()) setSheet) {
    final bool on = _config.contains(index);
    // 最后一张不可移除（开关锁定）
    final bool locked = on && _config.visible.length <= 1;
    final Color nameColor = on
        ? (isDark ? Colors.white : const Color(0xFF1F2733))
        : (isDark ? Colors.white38 : const Color(0xFF98A2B3));
    return InkWell(
      onTap: locked
          ? null
          : () {
              final StackCardsConfig next =
                  on ? _config.remove(index) : _config.add(index);
              if (identical(next, _config)) {
                return;
              }
              setState(() {
                _config = next;
                _front = _front.clamp(0, _config.visible.length - 1);
              });
              setSheet(() {});
              _saveConfig();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    StackCardsConfig.names[index],
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                      color: nameColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    locked ? '至少保留一张，暂不可关闭' : (on ? '在首页卡片堆中显示' : '已隐藏'),
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white38 : const Color(0xFF98A2B3),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 30,
              width: 46,
              child: Switch(
                value: on,
                activeThumbColor: AppTheme.primary,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: locked
                    ? null
                    : (bool v) {
                        final StackCardsConfig next =
                            v ? _config.add(index) : _config.remove(index);
                        if (identical(next, _config)) {
                          return;
                        }
                        setState(() {
                          _config = next;
                          _front = _front.clamp(0, _config.visible.length - 1);
                        });
                        setSheet(() {});
                        _saveConfig();
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openSheet() {
    if (_opening) return;
    _opening = true;
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '本月收支与预算',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (sheetContext, animation, _) =>
          _SummarySheet(controller: widget.controller, animation: animation),
    ).whenComplete(() => _opening = false);
  }

  void _openAssets() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AssetsPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _config.visible[_front];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          onHorizontalDragEnd: (d) {
            final speed = d.primaryVelocity ?? 0;
            if (speed.abs() > 100) {
              _cycle(speed < 0 ? 1 : _config.visible.length - 1);
            }
          },
          onLongPress: _openCardPicker,
          onTap: _frontAction(selected),
          child: switch (selected) {
            0 => MonthSummaryHeader(
                controller: widget.controller, padding: EdgeInsets.zero),
            1 => BudgetOverviewCard(
                controller: widget.controller,
                outerPadding: false,
                compact: true),
            _ => LiveNetAssetCard(controller: widget.controller, compact: true),
          },
        ),
        Row(children: [
          Expanded(
              child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final id in _config.visible)
                      Semantics(
                          selected: id == selected,
                          child: TextButton(
                            onPressed: () =>
                                _bringToFront(_config.visible.indexOf(id)),
                            style: TextButton.styleFrom(
                                foregroundColor: id == selected
                                    ? Theme.of(context).colorScheme.onSurface
                                    : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant),
                            child: Row(children: [
                              if (id == selected) ...[
                                const Icon(Icons.circle, size: 6),
                                const SizedBox(width: 5)
                              ],
                              Text(StackCardsConfig.names[id],
                                  style: TextStyle(
                                      fontWeight: id == selected
                                          ? FontWeight.bold
                                          : FontWeight.normal)),
                            ]),
                          ))
                  ]))),
          IconButton(
              tooltip: '设置首页卡片',
              onPressed: _openCardPicker,
              icon: const Icon(Icons.tune_rounded, size: 18)),
        ]),
      ]),
    );
  }

  VoidCallback? _frontAction(int index) => switch (index) {
        0 => _openSheet,
        2 => _openAssets,
        _ => null,
      };
}

/// 全屏毛玻璃弹层：三张完整卡居中弹出，无额外文字。
///
/// 必须用 [AnimatedBuilder] 监听路由动画——StatelessWidget 直接读
/// `animation.value` 不会重建，弹层会停在 t=0（全透明）吃掉点击，表现为卡死。
/// 模糊 sigma 用常量，避免每帧重建 ImageFilter 造成掉帧 / ANR。
class _SummarySheet extends StatelessWidget {
  const _SummarySheet({required this.controller, required this.animation});

  final HomeController controller;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final curve =
        CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: FadeTransition(
        opacity: curve,
        child: Container(
          color: Colors.black.withValues(alpha: 0.32),
          alignment: Alignment.center,
          child: GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            behavior: HitTestBehavior.opaque,
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: GestureDetector(
                  onTap: () {},
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.92, end: 1).animate(curve),
                    alignment: Alignment.center,
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Align(
                            alignment: Alignment.topRight,
                            child: _CloseButton(
                              onTap: () => Navigator.of(context).pop(),
                            ),
                          ),
                          const SizedBox(height: 4),
                          MonthSummaryHeader(
                            controller: controller,
                            padding: EdgeInsets.zero,
                          ),
                          const SizedBox(height: 14),
                          BudgetOverviewCard(
                            controller: controller,
                            outerPadding: false,
                          ),
                          const SizedBox(height: 14),
                          LiveNetAssetCard(
                            controller: controller,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 圆形关闭按钮（唯一非卡片元素）。
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.06),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.close, size: 18),
      ),
    );
  }
}
