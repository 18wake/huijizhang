import 'package:flutter/material.dart';

/// 动作单条目（白色圆角卡片式底部弹出）。
class AppMenuAction {
  const AppMenuAction({
    required this.value,
    required this.label,
    this.icon,
    this.subtitle,
    this.danger = false,
  });

  final String value;
  final String label;
  final IconData? icon;
  final String? subtitle;

  /// 危险操作（删除等）显示红色。
  final bool danger;
}

/// 新版动作单：底部弹出白色圆角卡片，图标 + 标题 + 副标题。
/// 替代旧 PopupMenuButton / 裸 ListTile 底单，全 App 统一风格。
Future<String?> showAppActionSheet(
  BuildContext context, {
  String? title,
  required List<AppMenuAction> actions,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final cardColor = isDark ? const Color(0xFF1C1C1E) : Colors.white;
  final titleColor = isDark ? Colors.white54 : const Color(0xFF98A2B3);
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => SafeArea(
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
                  if (title != null) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(
                        title,
                        style: TextStyle(fontSize: 13, color: titleColor),
                      ),
                    ),
                  ],
                  for (final action in actions)
                    _MenuRow(
                      action: action,
                      isDark: isDark,
                      onTap: () => Navigator.pop(sheetContext, action.value),
                    ),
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
                    color: isDark ? Colors.white : const Color(0xFF1F2733),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.action, required this.isDark, required this.onTap});

  final AppMenuAction action;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = action.danger
        ? (isDark ? const Color(0xFFFF8178) : const Color(0xFFE5484D))
        : (isDark ? Colors.white : const Color(0xFF1F2733));
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: <Widget>[
            if (action.icon != null) ...<Widget>[
              Icon(action.icon, size: 21, color: color),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    action.label,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                      color: color,
                    ),
                  ),
                  if (action.subtitle != null) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      action.subtitle!,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white38 : const Color(0xFF98A2B3),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
