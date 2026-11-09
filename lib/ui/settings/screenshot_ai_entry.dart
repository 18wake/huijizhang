import 'package:flutter/material.dart';

import 'screenshot_ai_record_page.dart';

/// 设置 → AI 增强 → 「截图 AI 识别记账」入口。
///
/// **AI 增强是主开关**：主开关关闭时本入口置灰、不可进入；
/// 页面内 `ScreenshotAiService` 也会再次校验，逻辑上不可能绕过。
class ScreenshotAiEntry extends StatelessWidget {
  const ScreenshotAiEntry({super.key, this.masterEnabled = true});

  final bool masterEnabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AbsorbPointer(
      absorbing: !masterEnabled,
      child: Opacity(
        opacity: masterEnabled ? 1.0 : 0.45,
        child: InkWell(
          onTap: masterEnabled
              ? () => Navigator.of(context).push(
                    MaterialPageRoute<bool>(
                      builder: (_) => const ScreenshotAiRecordPage(),
                    ),
                  )
              : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            child: Row(
              children: <Widget>[
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: const Color(0xFF14B8A6).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    Icons.screenshot_outlined,
                    size: 18,
                    color: Color(0xFF14B8A6),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '截图 AI 识别记账',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        masterEnabled
                            ? '选一张支付截图，识别文字并生成账单（需多模态模型）'
                            : '需先开启「AI 增强」主开关',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  masterEnabled
                      ? Icons.chevron_right
                      : Icons.lock_outline,
                  size: 18,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
