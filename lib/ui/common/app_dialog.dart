import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

/// 全应用统一现代弹窗：全屏毛玻璃 + 居中圆角 24 卡片。
///
/// 替代裸 `showDialog + AlertDialog`，输入类弹窗（密码 / 金额 / 配置）
/// 全部走这里；确认类弹窗也可以用。
///
/// ```dart
/// final result = await showAppDialog<String>(
///   context,
///   title: '设置密码',
///   content: TextField(...),
///   actions: (dialogContext) => [
///     TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text('取消')),
///     FilledButton(onPressed: () => Navigator.of(dialogContext).pop(pin), child: Text('确定')),
///   ],
/// );
/// ```
Future<T?> showAppDialog<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Widget content,
  List<Widget> Function(BuildContext dialogContext)? actions,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: title,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (dialogContext, animation, _) {
      final curve =
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
      final viewInsets = MediaQuery.of(dialogContext).viewInsets;
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: FadeTransition(
          opacity: curve,
          child: Container(
            color: Colors.black.withValues(alpha: 0.32),
            alignment: Alignment.center,
            child: GestureDetector(
              onTap: barrierDismissible
                  ? () => Navigator.of(dialogContext).pop()
                  : null,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  24,
                  24,
                  24 + viewInsets.bottom * 0.6,
                ),
                child: GestureDetector(
                  onTap: () {},
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.94, end: 1).animate(curve),
                    alignment: Alignment.center,
                    child: Material(
                      color: isDark ? const Color(0xFF141B28) : Colors.white,
                      elevation: 0,
                      borderRadius: BorderRadius.circular(24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 340),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (subtitle != null) ...<Widget>[
                                const SizedBox(height: 6),
                                Text(
                                  subtitle,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.5,
                                    color: isDark
                                        ? Colors.white54
                                        : const Color(0xFF98A2B3),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              Flexible(
                                child: SingleChildScrollView(
                                  child: content,
                                ),
                              ),
                              if (actions != null) ...<Widget>[
                                const SizedBox(height: 18),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: <Widget>[
                                    for (var i = 0;
                                        i < actions(dialogContext).length;
                                        i++)
                                      Padding(
                                        padding: EdgeInsets.only(
                                          left: i == 0 ? 0 : 8,
                                        ),
                                        child: actions(dialogContext)[i],
                                      ),
                                  ],
                                ),
                              ],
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
        ),
      );
    },
  );
}
