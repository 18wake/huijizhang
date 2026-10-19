import 'dart:async';

import 'package:flutter/material.dart';

/// 轻量 toast（深色圆角胶囊、底部居中、自动淡出）。
///
/// 替代 ScaffoldMessenger 的 SnackBar 黑色横幅：不遮挡操作区、无须滑动关闭、
/// 同时只保留一条（新 toast 立即替换旧的）。
///
/// 用法一：AppToast.show(context, '已记一笔');
///
/// 用法二（await 之后）：提前抓 overlay 再 AppToast.showIn(overlay, '完成')，
/// 避免跨异步使用 BuildContext。
class AppToast {
  AppToast._();

  static _ToastHandle? _handle;

  /// 在最近的根 Overlay 上显示一条 toast。
  static void show(
    BuildContext context,
    String message, {
    Duration duration = const Duration(milliseconds: 1900),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      return;
    }
    showIn(overlay, message, duration: duration);
  }

  /// 在指定 Overlay 上显示 toast（适合 await 之后调用）。
  static void showIn(
    OverlayState overlay,
    String message, {
    Duration duration = const Duration(milliseconds: 1900),
  }) {
    _handle?.remove();
    late final _ToastHandle handle;
    handle = _ToastHandle(
      _ToastPill(
        message: message,
        duration: duration,
        onDismiss: () {
          handle.remove();
          if (identical(_handle, handle)) {
            _handle = null;
          }
        },
      ),
    );
    _handle = handle;
    overlay.insert(handle.entry);
  }
}

/// 负责保证 OverlayEntry 只被移除一次。
class _ToastHandle {
  _ToastHandle(Widget child)
      : entry = OverlayEntry(builder: (_) => IgnorePointer(child: child));

  final OverlayEntry entry;
  bool _removed = false;

  void remove() {
    if (_removed) {
      return;
    }
    _removed = true;
    entry.remove();
  }
}

class _ToastPill extends StatefulWidget {
  const _ToastPill({
    required this.message,
    required this.duration,
    required this.onDismiss,
  });

  final String message;
  final Duration duration;
  final VoidCallback onDismiss;

  @override
  State<_ToastPill> createState() => _ToastPillState();
}

class _ToastPillState extends State<_ToastPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 190),
    reverseDuration: const Duration(milliseconds: 240),
  );
  late final CurvedAnimation _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
  late final Animation<double> _scale =
      Tween<double>(begin: 0.92, end: 1.0).animate(_fade);

  @override
  void initState() {
    super.initState();
    _controller.forward();
    Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (!mounted) {
      return;
    }
    await _controller.reverse();
    if (mounted) {
      widget.onDismiss();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 不能用 Positioned：它被 IgnorePointer 包裹而非 Stack 直接子节点，
    // release 下 ParentData 类型断言失败 → 整屏灰底 ErrorWidget（toast 灰屏 bug）。
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(left: 24, right: 24, bottom: 108),
        child: FadeTransition(
          opacity: _fade,
          child: ScaleTransition(
            scale: _scale,
            alignment: Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                decoration: BoxDecoration(
                  color: const Color(0xF030343B),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 16,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Text(
                  widget.message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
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
