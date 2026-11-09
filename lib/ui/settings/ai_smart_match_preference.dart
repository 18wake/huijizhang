import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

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
  State<AiSmartMatchPreference> createState() =>
      _AiSmartMatchPreferenceState();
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
    return AbsorbPointer(
      absorbing: !widget.masterEnabled,
      child: Opacity(
        opacity: widget.masterEnabled ? 1.0 : 0.45,
        child: MiuixSwitchPreference(
          startAction: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFF0EA5E9).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.psychology_outlined,
              size: 18,
              color: Color(0xFF0EA5E9),
            ),
          ),
          title: 'AI 智能匹配',
          summary: widget.masterEnabled
              ? '本地识别没把握时才调用大模型；结果需过置信度校验，失败自动回退'
              : '需先开启「AI 增强」主开关',
          value: active,
          onChanged: (value) async {
            if (!widget.masterEnabled) return;
            setState(() => _enabled = value);
            await AiMatchService.setEnabled(value);
          },
        ),
      ),
    );
  }
}
