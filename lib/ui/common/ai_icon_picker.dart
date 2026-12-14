import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/services/ai_service.dart';
import '../../data/services/category_icon_mirror.dart';
import 'app_toast.dart';

/// AI 图标生成入口（共享）：三个图标选择器（更换分类图标 / 添加自定义分类 / 资产图标）
/// 共用同一套「输入描述 → 大模型生成 SVG → 注册并返回图标名」流程。
Future<String?> pickAiIcon(BuildContext context,
    {String hint = '描述你想要的图标，如：一只戴帽子的猫'}) async {
  if (!(await AiService.config()).usable) {
    if (context.mounted) {
      AppToast.show(context, '请先在 设置 → AI 增强 里开启并配置大模型');
    }
    return null;
  }
  final controller = TextEditingController();
  if (!context.mounted) {
    return null;
  }
  final desc = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('AI 生成图标'),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 40,
        decoration: InputDecoration(
          hintText: hint,
          counterText: '',
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(dialogContext).pop(controller.text.trim()),
          child: const Text('生成'),
        ),
      ],
    ),
  );
  if (desc == null || desc.isEmpty || !context.mounted) {
    return null;
  }
  // 不等生成完成：先返回星形占位图标名让流程继续，后台生成完成后自动替换。
  // 占位名按描述确定性生成：同描述重试 → 同名 → 成功后所有引用该占位名的
  // 分类（含此前失败留下的孤儿占位）一并自动回填成成品。
  final pending = AiIconRegistry.pendingNameFor(desc);
  AppToast.show(context, 'AI 正在后台生成图标，生成后自动替换…');
  unawaited(_generateInBackground(pending, desc));
  return pending;
}

/// 后台生成 SVG 并替换占位图标；失败时保留星形占位并明确告知，不影响流程。
Future<void> _generateInBackground(String pending, String desc) async {
  final svg = await AiService.generateIcon(desc);
  if (svg != null) {
    await AiIconRegistry.resolvePending(pending, svg);
    // 同步给原生悬浮窗：支付弹窗里的分类按钮立即换成成品 AI 图标
    await CategoryIconMirror.sync(<String>[pending]);
    AppToast.showRoot('AI 图标已生成，已自动替换 ✓', duration: const Duration(milliseconds: 2400));
  } else {
    AppToast.showRoot('AI 图标生成失败，占位图标保留；再点「AI 生成图标」用同样描述重试，成功后会自动替换',
        duration: const Duration(milliseconds: 3600));
  }
}

/// 图标选择器顶部的显眼入口按钮：「AI 生成图标（输入描述）」。
class AiIconGenerateButton extends StatelessWidget {
  const AiIconGenerateButton({super.key, required this.onPicked, this.hint});

  /// 生成成功后回传图标名（如 `ai:1730000000000000`）。
  final ValueChanged<String> onPicked;

  /// 描述输入框的提示文案。
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          visualDensity: VisualDensity.compact,
        ),
        icon: const Icon(Icons.auto_awesome,
            size: 18, color: Color(0xFF2F6BFF)),
        label: const Text(
          'AI 生成图标（输入描述）',
          style: TextStyle(fontSize: 13, color: Color(0xFF2F6BFF)),
        ),
        onPressed: () async {
          final name = await pickAiIcon(context, hint: hint ?? '描述你想要的图标，如：一只戴帽子的猫');
          if (name != null) {
            onPicked(name);
          }
        },
      ),
    );
  }
}