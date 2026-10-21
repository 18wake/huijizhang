import 'dart:async';

import 'package:flutter/material.dart';

/// 轻量 toast（白色圆角卡片、底部居中、自动淡出）。
///
/// 替代 ScaffoldMessenger 的 SnackBar 黑色横幅：不遮挡操作区、无须滑动关闭、
/// 同时只保留一条（新 toast 立即替换旧的）。
///
/// 样式：浅色模式白色卡片 + 深灰文字，深色模式深灰卡片 + 浅色文字；
/// 文字显式关闭装饰线（`decoration: TextDecoration.none`），
/// 杜绝任何系统字体 / 主题带来的下划线渲染。
///
/// 用法一：AppToast.show(context, '已记一笔');
///
/// 用法二（await 之后）：提前抓 overlay 再 AppToast.showIn(overlay, '完成')，
/// 避免跨异步使用 BuildContext。
class AppToast {
  AppToast._();

  static _ToastHandle? _handle;

  /// 全局根 Overlay（App 启动时由首页绑定）——供无 BuildContext 的场景发 toast
  /// （如自动修复、后台自愈提示）。
  static OverlayState? _root;

  /// 绑定全局 toast 容器（HomePage 首帧调用一次即可）。
  static void bindRoot(OverlayState overlay) {
    _root = overlay;
  }

  /// 在全局 toast 容器上显示（未绑定时静默丢弃，绝不报错）。
  static void showRoot(
    String message, {
    Duration duration = const Duration(milliseconds: 1900),
  }) {
    final root = _root;
    if (root == null) return;
    showIn(root, message, duration: duration);
  }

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

  /// 在指定 Overlay 上显示 toast（await 之后调用更安全）。
  static void showIn(
    OverlayState overlay,
    String message, {
    Duration duration = const Duration(milliseconds: 1900),
  }) {
    // 新 toast 立即替换旧的（不残留旧文案）
    _handle?.dismiss(immediate: true);
    final handle = _ToastHandle._();
    _handle = handle;
    handle._show(overlay, message, duration);
  }

  /// 立即收起当前 toast（可选）。
  static void hide() {
    _handle?.dismiss(immediate: true);
    _handle = null;
  }
}

class _ToastHandle {
  _ToastHandle._();

  OverlayEntry? _entry;
  Timer? _timer;
  Timer? _fadeTimer;
  final ValueNotifier<double> _opacity = ValueNotifier<double>(0);

  void _show(OverlayState overlay, String message, Duration duration) {
    _entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: _ToastCard(message: message, opacity: _opacity),
      ),
    );
    overlay.insert(_entry!);
    // 下一帧淡入
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_entry != null) {
        _opacity.value = 1;
      }
    });
    _timer = Timer(duration, dismiss);
  }

  void dismiss({bool immediate = false}) {
    _timer?.cancel();
    _timer = null;
    _fadeTimer?.cancel();
    _fadeTimer = null;
    final entry = _entry;
    _entry = null;
    if (immediate) {
      // 替换 / 手动隐藏：立即移除，不残留旧文案
      entry?.remove();
    } else {
      // 自动消失：淡出动画结束后再移除，避免视觉跳变
      _opacity.value = 0;
      if (entry != null) {
        _fadeTimer = Timer(const Duration(milliseconds: 180), entry.remove);
      }
    }
    if (identical(AppToast._handle, this)) {
      AppToast._handle = null;
    }
  }
}

/// toast 卡片：白色圆角矩形 + 柔和投影（浅色）/ 深灰卡片（深色）。
class _ToastCard extends StatelessWidget {
  const _ToastCard({required this.message, required this.opacity});

  final String message;
  final ValueNotifier<double> opacity;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF32363D) : Colors.white;
    final textColor = isDark ? const Color(0xFFEDEFF2) : const Color(0xFF1F2329);

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(left: 24, right: 24, bottom: 108),
        child: ValueListenableBuilder<double>(
          valueListenable: opacity,
          builder: (context, value, _) => AnimatedOpacity(
            opacity: value,
            duration: const Duration(milliseconds: 160),
            child: AnimatedScale(
              scale: 0.94 + 0.06 * value,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: isDark
                            ? const Color(0x66000000)
                            : const Color(0x24000000),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 12),
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 13.5,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        // 显式关闭任何文字装饰（防系统字体 / 主题画出下划线）
                        decoration: TextDecoration.none,
                        decorationColor: Colors.transparent,
                        decorationThickness: 0,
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
