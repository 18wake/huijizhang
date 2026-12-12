import 'package:flutter/material.dart';
import 'settings_kit.dart';

import '../../data/services/ai_match_service.dart';

/// 设置 → AI 增强 → 「AI 智能匹配」开关。
///
/// **AI 增强是主开关**：主开关关闭时本项强制显示为关闭、置灰且不可开启；
/// 服务层 `AiMatchService.run` 也会再校验一次，逻辑上不可能绕过。
class AiSmartMatchPreference extends StatefulWidget {
  const AiSmartMatchPreference({super.key, this.masterEnabled = true});

  /// 「AI 增强」主开关状态，由设置页传入。
  final bool masterEnabled;

  @override
  State<AiSmartMatchPreference> createState() => _AiSmartMatchPreferenceState();
}

class _AiSmartMatchPreferenceState extends State<AiSmartMatchPreference> {
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final value = await AiMatchService.isEnabled();
    if (mounted) setState(() => _enabled = value);
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.masterEnabled && _enabled;
    return SettingSwitch(
      icon: Icons.psychology_outlined,
      title: 'AI 智能匹配',
      subtitle: widget.masterEnabled ? '本地识别不确定时再调用模型' : '请先开启 AI 增强',
      value: active,
      onChanged: !widget.masterEnabled
          ? null
          : (value) async {
              setState(() => _enabled = value);
              await AiMatchService.setEnabled(value);
            },
    );
  }
}
