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
  bool? _consent;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final value = await AutoRecordService.isSilentRecordEnabled();
    final consent = await AutoRecordService.silentAiConsent();
    if (!mounted) return;
    setState(() {
      _value = value;
      _consent = consent;
      _busy = false;
    });
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (value && _consent == null) {
        final allowed = await showDialog<bool>(
          context: context,
          builder: (ctx) => SettingsDialog(
            icon: Icons.auto_awesome_outlined,
            title: const Text('允许 AI 为静默账单补分类？'),
            content: const Text(
                '本地无法分类时，先按“其他”入账，再将交易金额、商户及支付页面或通知文本发送给你配置的模型。仅在另行开启“截图辅助分类”后才发送支付截图。\n\n需要开启 AI 增强和智能匹配。选择会保存，以后记账不再询问，可随时在这里更改。'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('仅本地分类')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('允许 AI 补分类')),
            ],
          ),
        );
        if (!mounted || allowed == null || !widget.masterEnabled) return;
        await AutoRecordService.setSilentAiConsent(allowed);
        _consent = allowed;
      }
      await AutoRecordService.setSilentRecordEnabled(value);
      _value = value;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.masterEnabled && _value;
    return Column(children: [
      SettingSwitch(
        icon: Icons.notifications_off_outlined,
        title: '静默记账',
        subtitle: widget.masterEnabled ? '优先按商户和备注分类，疑似重复时仍弹窗' : '请先开启自动记账',
        value: active,
        onChanged: !widget.masterEnabled || _busy ? null : _toggle,
      ),
      if (active)
        SettingSwitch(
          icon: Icons.auto_awesome_outlined,
          title: '静默记账 AI 补分类',
          subtitle: '仅“其他”账单会发送交易文本给已配置的模型，需开启 AI 智能匹配。截图需另行授权。',
          value: _consent == true,
          onChanged: _busy
              ? null
              : (value) async {
                  setState(() => _busy = true);
                  try {
                    await AutoRecordService.setSilentAiConsent(value);
                    _consent = value;
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
        ),
    ]);
  }
}
