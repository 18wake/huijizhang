import 'package:flutter/material.dart';

/// 「悬浮块」视觉规范：白色圆角卡片 + 柔和投影（深色模式深灰卡片）。
///
/// 存钱计划的列表卡片、新建 / 详情 / 编辑弹层全部采用同一设计，
/// 保证「悬浮块」风格在应用内统一。

Color _blockColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF262A30)
        : Colors.white;

List<BoxShadow> _blockShadow(BuildContext context) => <BoxShadow>[
      BoxShadow(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0x59000000)
            : const Color(0x1A0B1220),
        blurRadius: 20,
        offset: const Offset(0, 8),
      ),
    ];

/// 页面内的悬浮块卡片（可点按）。
class FloatingBlock extends StatelessWidget {
  const FloatingBlock({
    super.key,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    required this.child,
  });

  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _blockColor(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: _blockShadow(context),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// 居中悬浮块弹层：标题 + 内容 + 操作按钮，淡入缩放。
///
/// 与 [FloatingBlock] 卡片同视觉；用于新建 / 编辑 / 详情 / 操作菜单。
Future<T?> showFloatingBlock<T>(
  BuildContext context, {
  String? title,
  Widget? titleWidget,
  required Widget child,
  List<Widget>? actions,
  bool dismissible = true,
  EdgeInsetsGeometry padding = const EdgeInsets.fromLTRB(20, 4, 20, 16),
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierColor: Colors.black.withValues(alpha: 0.38),
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360, maxHeight: 580),
        child: _FloatingBlockBody(
          title: title,
          titleWidget: titleWidget,
          padding: padding,
          actions: actions,
          child: child,
        ),
      ),
    ),
  );
}

class _FloatingBlockBody extends StatelessWidget {
  const _FloatingBlockBody({
    required this.title,
    required this.titleWidget,
    required this.padding,
    required this.actions,
    required this.child,
  });

  final String? title;
  final Widget? titleWidget;
  final EdgeInsetsGeometry padding;
  final List<Widget>? actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleBar = (titleWidget != null || title != null)
        ? Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: titleWidget ??
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
          )
        : const SizedBox(height: 14);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _blockColor(context),
        borderRadius: BorderRadius.circular(22),
        boxShadow: _blockShadow(context),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          titleBar,
          Flexible(
            child: SingleChildScrollView(
              padding: padding,
              child: child,
            ),
          ),
          if (actions != null && actions!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: actions!,
              ),
              ),
          if (actions == null || actions!.isEmpty) const SizedBox(height: 8),
          if (isDark) const SizedBox.shrink(),
        ],
      ),
    );
  }
}
