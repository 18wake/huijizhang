import 'package:flutter/material.dart';
import 'settings_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/services/ai_match_service.dart';

/// 设置 → AI 增强 → 「AI 智能匹配」开关。
///
/// **AI 增强是主开关**：主开关关闭时本项强制显示为关闭、置灰且不可开启；
/// 服务层 `AiMatchService.run` 也会再校验一次，逻辑上不可能绕过。
class AiSmartMatchPreference extends StatefulWidget {
  const AiSmartMatchPreference(
      {super.key, this.masterEnabled = true, this.model = ''});

  /// 「AI 增强」主开关状态，由设置页传入。
  final bool masterEnabled;
  final String model;

  @override
  State<AiSmartMatchPreference> createState() => _AiSmartMatchPreferenceState();
}

class _AiSmartMatchPreferenceState extends State<AiSmartMatchPreference> {
  bool _enabled = true;
  bool _images = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final value = await AiMatchService.isEnabled();
    final images = await AiMatchService.imagesEnabled();
    if (mounted) {
      setState(() {
        _enabled = value;
        _images = images;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.masterEnabled && _enabled;
    return Column(children: [
      SettingSwitch(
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
      ),
      SettingSwitch(
        icon: Icons.image_search_rounded,
        title: '截图辅助分类',
        subtitle: active
            ? '分类为“其他”时，入账后将支付成功页截图发送给 ${widget.model}。仅更新分类。'
            : '请先开启 AI 智能匹配',
        value: active && _images,
        onChanged: !active
            ? null
            : (value) async {
                await (await SharedPreferences.getInstance())
                    .setBool(AiMatchService.imageKey, value);
                if (mounted) setState(() => _images = value);
              },
      )
    ]);
  }
}
