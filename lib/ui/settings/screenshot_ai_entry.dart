import 'package:flutter/material.dart';

import 'screenshot_ai_record_page.dart';
import 'settings_kit.dart';

/// 设置 → AI 增强 → 「截图 AI 识别记账」入口。
///
/// **AI 增强是主开关**：主开关关闭时本入口置灰、不可进入；
/// 页面内 `ScreenshotAiService` 也会再次校验，逻辑上不可能绕过。
class ScreenshotAiEntry extends StatelessWidget {
  const ScreenshotAiEntry({super.key, this.masterEnabled = true});

  final bool masterEnabled;

  @override
  Widget build(BuildContext context) {
    return SettingRow(
        icon: Icons.add_photo_alternate_outlined,
        title: '截图 AI 识别记账',
        disabled: !masterEnabled,
        subtitle: masterEnabled ? '从支付截图生成账单，需多模态模型' : '请先开启 AI 增强',
        onTap: () => Navigator.of(context).push(MaterialPageRoute<bool>(
            builder: (_) => const ScreenshotAiRecordPage())));
  }
}
