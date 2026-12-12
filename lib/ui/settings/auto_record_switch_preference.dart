import 'package:flutter/material.dart';

import '../../state/auto_record_controller.dart';
import '../home/home_palette.dart';
import 'settings_kit.dart';

/// 总开关与权限状态分开展示，避免把授权成功误认为记账已开启。
class AutoRecordSwitchPreference extends StatelessWidget {
  const AutoRecordSwitchPreference(
      {super.key,
      required this.auto,
      required this.onChanged,
      required this.onAccessibility,
      required this.onOverlay});
  final AutoRecordController auto;
  final ValueChanged<bool> onChanged;
  final VoidCallback onAccessibility, onOverlay;

  @override
  Widget build(BuildContext context) {
    final ready = auto.a11yEnabled && auto.a11yConnected;
    final summary =
        switch ((auto.enabled, auto.a11yEnabled, auto.a11yConnected)) {
      (false, _, _) => '已关闭，使用手动记账',
      (true, false, _) => '请先开启无障碍服务',
      (true, true, false) => '服务未连接，请尝试重新开启',
      _ => '识别微信和支付宝的支付结果',
    };
    return SettingsGroup(children: [
      SettingSwitch(
        icon: Icons.receipt_long_outlined,
        title: '自动记账',
        subtitle: summary,
        value: auto.enabled,
        onChanged: onChanged,
      ),
      SettingRow(
        icon: Icons.accessibility_new_rounded,
        title: '无障碍服务',
        onTap: onAccessibility,
        trailing: _PermissionStatus(
          !auto.a11yEnabled
              ? '去授权'
              : ready
                  ? '运行中'
                  : '未连接',
          ready: ready,
        ),
      ),
      SettingRow(
        icon: Icons.picture_in_picture_alt_outlined,
        title: '悬浮窗权限',
        onTap: onOverlay,
        trailing: _PermissionStatus(
          auto.overlayEnabled ? '已授权' : '去授权',
          ready: auto.overlayEnabled,
        ),
      ),
    ]);
  }
}

class _PermissionStatus extends StatelessWidget {
  const _PermissionStatus(this.label, {required this.ready});

  final String label;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(label,
          style: TextStyle(
              color: ready ? muted : HomePalette.accent(context),
              fontSize: 13,
              fontWeight: ready ? FontWeight.normal : FontWeight.w600)),
      const SizedBox(width: 4),
      Icon(Icons.chevron_right_rounded,
          size: 20, color: muted.withValues(alpha: .7)),
    ]);
  }
}
