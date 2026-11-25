import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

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
  State<SilentRecordPreference> createState() =>
      _SilentRecordPreferenceState();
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
    return AbsorbPointer(
      absorbing: !widget.masterEnabled,
      child: Opacity(
        opacity: widget.masterEnabled ? 1.0 : 0.45,
        child: MiuixSwitchPreference(
          startAction: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.flash_off_outlined,
              size: 18,
              color: Color(0xFF10B981),
            ),
          ),
          title: '静默记账（关闭确认弹窗）',
          summary: widget.masterEnabled
              ? '开启后直接入账不弹窗；疑似重复（短时间内同金额）仍会弹窗确认'
              : '需先开启「无障碍自动记账」',
          value: active,
          onChanged: (value) async {
            if (!widget.masterEnabled) return;
            setState(() => _value = value);
            await AutoRecordService.setSilentRecordEnabled(value);
          },
        ),
      ),
    );
  }
}
