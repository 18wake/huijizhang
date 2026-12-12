import 'package:flutter/material.dart';
import 'settings_kit.dart';

import '../../data/services/auto_record_service.dart';

/// 设置 → 自动记账 → 「静默记账（关闭确认弹窗）」。
///
/// 开启后常规支付直接入账、不弹确认弹窗；**疑似重复（短时间同金额）仍会弹窗**，
/// 因为那可能是真实的两笔支付，猜错就是丢账。
/// 分类与钱包按已识别的结果预选；想改可进 App 手动编辑该笔账单。
/// 依赖「无障碍自动记账」总开关，总开关关闭时本项置灰不可开启。
class SilentRecordPreference extends StatefulWidget {
  const SilentRecordPreference({super.key, this.masterEnabled = true});

  final bool masterEnabled;

  @override
  State<SilentRecordPreference> createState() => _SilentRecordPreferenceState();
}

class _SilentRecordPreferenceState extends State<SilentRecordPreference> {
  bool _value = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final value = await AutoRecordService.isSilentRecordEnabled();
    if (mounted) setState(() => _value = value);
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.masterEnabled && _value;
    return SettingSwitch(
      icon: Icons.notifications_off_outlined,
      title: '静默记账',
      subtitle: widget.masterEnabled ? '直接入账，疑似重复时仍弹窗' : '请先开启自动记账',
      value: active,
      onChanged: !widget.masterEnabled
          ? null
          : (value) async {
              setState(() => _value = value);
              await AutoRecordService.setSilentRecordEnabled(value);
            },
    );
  }
}
