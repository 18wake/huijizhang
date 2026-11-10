import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

import '../../data/services/auto_record_service.dart';

/// 设置 → 自动记账 → 「无障碍自动记账」总开关行。
///
/// 开关视觉状态采用与静默记账 / AI 智能匹配行相同的「本地 state 即时翻转」模式：
/// miuix 开关 thumb 动画由 value 属性变化（didUpdateWidget）驱动，此前主开关
/// 直接绑定控制器值、依赖 Provider 重建传播——链路上任一环节延迟就表现为
/// 「点击后开关不动、退出页面才生效」。本地 setState 保证点击那一刻立刻翻转；
/// 落盘 / 申请通知权限 / 控制器状态刷新由回调异步完成。
class AutoRecordSwitchPreference extends StatefulWidget {
  const AutoRecordSwitchPreference({
    super.key,
    required this.startAction,
    required this.onChanged,
  });

  /// 行首图标（沿用设置页现有配色）。
  final Widget startAction;

  /// 切换回调（异步：落盘 / 申请通知权限 / toast）。开关视觉已先行翻转。
  final Future<void> Function(bool value) onChanged;

  @override
  State<AutoRecordSwitchPreference> createState() =>
      _AutoRecordSwitchPreferenceState();
}

class _AutoRecordSwitchPreferenceState
    extends State<AutoRecordSwitchPreference> {
  bool _value = true;

  @override
  void initState() {
    super.initState();
    // 全链路核查插桩：组件挂载 / 初始值 / 点击 / 本地翻转，逐环落诊断日志
    AutoRecordService.logEvent('设置开关：组件挂载');
    _load();
  }

  Future<void> _load() async {
    final value = await AutoRecordService.isEnabled();
    if (mounted) {
      setState(() => _value = value);
      AutoRecordService.logEvent('设置开关：初始值=$_value（prefs 回读）');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MiuixSwitchPreference(
      startAction: widget.startAction,
      title: '无障碍自动记账',
      summary:
          '读取微信 / 支付宝支付完成页面，自动抓取金额与商户入账（已启用 AI 精析时会用大模型修正识别结果）',
      value: _value,
      onChanged: (value) async {
        AutoRecordService.logEvent('设置开关：点击 value=$value（翻转前）');
        // 点击那一刻立刻翻转（本地 state，与静默记账行同模式），再异步落盘
        setState(() => _value = value);
        AutoRecordService.logEvent('设置开关：本地 state 已翻转 → $_value');
        await widget.onChanged(value);
      },
    );
  }
}
