import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'icon_pack_picker.dart';
import 'notification_ad_exceptions_page.dart';
import 'ai_smart_match_preference.dart';
import 'auto_record_switch_preference.dart';
import 'silent_record_preference.dart';
import 'screenshot_ai_entry.dart';
import '../../core/constants/categories.dart';
import '../../core/utils/formatters.dart';
import '../../data/db/database_helper.dart';
import '../../data/models/transaction.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/services/auto_record_service.dart';
import '../../data/services/ai_service.dart';
import '../../data/services/backup_service.dart';
import '../../data/services/csv_import_service.dart';
import '../../data/services/storage_permission.dart';
import '../../state/auto_record_controller.dart';
import '../../state/books_controller.dart';
import '../../state/home_controller.dart';
import '../../state/settings_controller.dart';
import '../common/app_toast.dart';
import '../common/app_dialog.dart';
import '../common/hero_kit.dart';
import '../home/home_palette.dart';
import 'about_page.dart';
import '../onboarding/onboarding_page.dart';

/// 设置：大标题 + 渐变品牌 Hero 卡 + 彩色图标分组列表。
///
/// 设计语言与全 app 同族（IconTile / MiuixCard / 16 圆角），
/// 顶部用与预算页一致的渐变 Hero，其余分组保持「彩色小方块图标 + 分组卡」，
/// 保持信息密度与可扫读性。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  /// AI 增强配置（凭据仅存本机，只把支付页面文本发给用户自己配置的大模型）。
  AiConfig _aiConfig = const AiConfig();

  @override
  void initState() {
    super.initState();
    // 进入设置页立即刷新自动记账状态（授权 / 服务连接 / 悬浮窗），
    // 避免显示过期状态导致「修复按钮不出现」（0.5.2）。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<AutoRecordController>().refreshListenerStatus();
        _loadAiConfig();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    // 订阅自动记账控制器变更：开关拨动 / 授权状态刷新时本页立即重建。
    context.watch<AutoRecordController>();
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: HomePalette.background(context),
      appBar: AppBar(
        title: const Text(''),
        backgroundColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: <Widget>[
          Text(
            '设置',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 18),
          HeroCard(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AboutPage()),
            ),
            child: Row(
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    'assets/icons/app_icon.png',
                    width: 46,
                    height: 46,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        '汇记账',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '版本 ${SettingsController.appVersion} · 开源与致谢',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ],
            ),
          ),
          _gap(),
          _group(context, '使用引导', <Widget>[
            _Row(
                icon: Icons.explore_outlined,
                tint: scheme.primary,
                title: '权限与图标设置',
                subtitle: '重新查看授权说明，选择图标风格',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (guideContext) => OnboardingPage(
                          onComplete: () => Navigator.of(guideContext).pop()),
                    ))),
          ]),
          _gap(),
          _group(context, '外观', <Widget>[
            MiuixSwitchPreference(
              startAction: _tintedIcon(
                  context, Icons.dark_mode_outlined, const Color(0xFF6366F1)),
              title: '暗黑模式',
              summary: '切换深色配色（也可跟随系统）',
              value: settings.isDarkModeOn,
              onChanged: settings.toggleDarkMode,
            ),
            _divider(),
            const IconPackPicker(),
          ]),
          _gap(),
          _group(context, '安全', <Widget>[
            MiuixSwitchPreference(
              startAction: _tintedIcon(
                  context, Icons.lock_outline, const Color(0xFFF59E0B)),
              title: '密码锁',
              summary: settings.lockEnabled ? '已启用 · 启动时需输入 4 位数字密码' : '未启用',
              value: settings.lockEnabled,
              onChanged: (value) => _toggleLock(context, settings, value),
            ),
          ]),
          _gap(),
          _group(context, '自动记账', <Widget>[
            AutoRecordSwitchPreference(
              startAction: _tintedIcon(
                  context, Icons.accessibility_new, const Color(0xFF10B981)),
              onChanged: (value) =>
                  _toggleAutoRecord(context, autoOf(context), value),
            ),
            _divider(),
            SilentRecordPreference(masterEnabled: autoOf(context).enabled),
            _divider(),
            _Row(
              icon: Icons.accessibility,
              tint: const Color(0xFF10B981),
              title: '无障碍服务',
              subtitle: switch ((
                autoOf(context).a11yEnabled,
                autoOf(context).a11yConnected
              )) {
                (false, _) => '未授权 · 需在系统无障碍设置中开启「汇记账无障碍自动记账」',
                (true, true) => '已授权 · 服务运行中，支付完成页将自动抓取入账',
                (true, false) => '已授权 · 服务未连接，可在系统设置中关闭再重新开启',
              },
              trailing: autoOf(context).a11yEnabled
                  ? (autoOf(context).a11yConnected
                      ? const Icon(Icons.check_circle,
                          color: Colors.green, size: 20)
                      : const Icon(Icons.error_outline,
                          color: Colors.orange, size: 20))
                  : TextButton(
                      onPressed: () =>
                          _openAccessibilitySettings(context, autoOf(context)),
                      child: const Text('去授权'),
                    ),
              onTap: autoOf(context).a11yEnabled
                  ? () => _openAccessibilitySettings(context, autoOf(context))
                  : null,
            ),
            _divider(),
            _Row(
              icon: Icons.picture_in_picture_alt_outlined,
              tint: const Color(0xFF3B82F6),
              title: '悬浮窗权限',
              subtitle: autoOf(context).overlayEnabled
                  ? '已授权，支付时弹窗选择消费用途 / 重复确认'
                  : '未授权 · 弹窗选分类与重复提醒不可用',
              trailing: autoOf(context).overlayEnabled
                  ? null
                  : TextButton(
                      onPressed: () =>
                          _openOverlaySettings(context, autoOf(context)),
                      child: const Text('去授权'),
                    ),
              onTap: autoOf(context).overlayEnabled
                  ? () => _openOverlaySettings(context, autoOf(context))
                  : null,
            ),
            _divider(),
            _Row(
              icon: Icons.sync_outlined,
              tint: const Color(0xFF06B6D4),
              title: '立即同步',
              subtitle: autoOf(context).lastSyncAt == null
                  ? '手动拉取暂存的支付页面并入账'
                  : '上次同步：${_fmtTime(autoOf(context).lastSyncAt!)}'
                      ' · 新增 ${autoOf(context).lastSyncCount} 笔',
              trailing: autoOf(context).busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.chevron_right, size: 18),
              onTap: autoOf(context).busy
                  ? null
                  : () => _syncNow(context, autoOf(context)),
            ),
            _divider(),
            _Row(
              icon: Icons.rule_folder_outlined,
              tint: const Color(0xFFF97316),
              title: '跳过记录',
              subtitle: '查看未入账的页面（解析失败 / 重复），用于排查漏记',
              onTap: () => _showSkipLog(context),
            ),
            _divider(),
            _Row(
              icon: Icons.filter_alt_off_outlined,
              tint: const Color(0xFFF59E0B),
              title: '应用识别例外',
              subtitle: '按应用设置营销词例外，例如“支付宝 + 积分”',
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const NotificationAdExceptionsPage(),
              )),
            ),
            _divider(),
            _Row(
              icon: Icons.bug_report_outlined,
              tint: const Color(0xFF64748B),
              title: '诊断日志',
              subtitle: '捕获 / 弹窗 / 入账全链路日志，排查漏记与弹窗问题',
              onTap: () => _showDiagLog(context),
            ),
          ]),
          _gap(),
          _group(context, '数据', <Widget>[
            _Row(
              icon: Icons.save_alt_outlined,
              tint: const Color(0xFF2F6BFF),
              title: '导出本地备份（CSV）',
              subtitle: '保存到内部存储 /huiji 文件夹（需存储权限），可另存为 Excel',
              onTap: () => _exportCsv(context),
            ),
            _divider(),
            _Row(
              icon: Icons.file_open_outlined,
              tint: const Color(0xFF8B5CF6),
              title: '导入数据',
              subtitle: '把备份或随手记 / 钱迹 CSV 放进 /huiji 文件夹，自动识别类型',
              onTap: () => _importData(context),
            ),
            _divider(),
            _Row(
              icon: Icons.delete_outline,
              tint: scheme.error,
              title: '清除本地数据',
              titleColor: scheme.error,
              subtitle: '物理删除全部账单、账本、周期账单与存钱计划',
              onTap: () => _clearData(context),
            ),
          ]),
          _gap(),
          _group(context, 'AI 增强', <Widget>[
            GestureDetector(
              onLongPress: () => _showAiScenes(context),
              child: MiuixSwitchPreference(
                startAction: _tintedIcon(context, Icons.auto_awesome_outlined,
                    const Color(0xFF8B5CF6)),
                title: 'AI 增强',
                summary: '用你接入的大模型精析支付页面、生成图标（长按查看 AI 生效场景）',
                value: _aiConfig.enabled,
                onChanged: (value) => _toggleAi(context, value),
              ),
            ),
            _divider(),
            _Row(
              icon: Icons.smart_toy_outlined,
              tint: const Color(0xFFEC4899),
              title: 'AI 服务配置',
              subtitle: _aiConfigSummary,
              onTap: () => _showAiConfig(context),
            ),
            _divider(),
            AiSmartMatchPreference(masterEnabled: _aiConfig.enabled),
            _divider(),
            ScreenshotAiEntry(masterEnabled: _aiConfig.enabled),
          ]),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  AutoRecordController autoOf(BuildContext context) =>
      context.read<AutoRecordController>();

  Widget _gap() => const SizedBox(height: 22);

  Widget _divider() => Divider(
        height: 1,
        indent: 60,
        endIndent: 16,
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0x0FFFFFFF)
            : const Color(0xFFEDF0F4),
      );

  Widget _group(BuildContext context, String title, List<Widget> children) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Card(
          color: Color.alphaBlend(
            HomePalette.tint(context).withValues(alpha: .35),
            HomePalette.surface(context),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
                color: HomePalette.border(context).withValues(alpha: .6)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    );
  }

  /// 彩色小方块图标（设置行统一视觉，与列表 IconTile 同族但带分类色）。
  Widget _tintedIcon(BuildContext context, IconData icon, Color tint) =>
      Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: HomePalette.tint(context),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, size: 18, color: HomePalette.accent(context)),
      );

  /// 长按「AI 增强」查看 AI 生效场景说明。
  void _showAiScenes(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('AI 生效场景'),
        content: const Text(
          '①自动记账精析：无障碍抓取支付完成页后，用你接入的大模型修正金额 / 分类 / 钱包，'
          '改了结果的账单备注会标「· AI 精析」\n\n'
          '②AI 生成图标：记一笔长按分类换图标、添加自定义分类、资产图标'
          '三处选择器里的「AI 生成图标」按钮，输入描述即时生成\n\n'
          '③页面文本只会发送给你配置的模型，凭据仅存本机',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  Future<void> _loadAiConfig() async {
    final config = await AiService.config();
    if (!mounted) return;
    setState(() {
      _aiConfig = config;
    });
  }

  String get _aiConfigSummary {
    if (!_aiConfig.configured) return '未配置 · 填写提供商名称与 Token 后可用';
    final provider = _aiConfig.provider.isEmpty ? '自定义' : _aiConfig.provider;
    final status = _aiConfig.enabled ? '已开启' : '已配置 · 未开启';
    return '$status · $provider（${_aiConfig.model}）';
  }

  /// 开关 AI 增强；未配置时先引导填写（配置齐全后保存会自动开启）。
  Future<void> _toggleAi(BuildContext context, bool value) async {
    if (value && !_aiConfig.configured) {
      AppToast.show(context, '请先完善 AI 服务配置');
      await _showAiConfig(context);
      if (!mounted || !_aiConfig.configured) return;
    }
    final config = _aiConfig.copyWith(enabled: value);
    await AiService.save(config);
    if (!mounted) return;
    setState(() {
      _aiConfig = config;
    });
  }

  /// AI 服务配置：提供商名称 + Token + 接口地址 + 模型名（OpenAI 兼容接口）。
  ///
  /// 保存语义：三要素齐全 → 保存并自动开启「AI 增强」；
  /// 缺项 → 照存已填内容并明确提示缺哪项（不再误报「配置未填完整」）。
  Future<void> _showAiConfig(BuildContext context) async {
    final provider = TextEditingController(text: _aiConfig.provider);
    final token = TextEditingController(text: _aiConfig.token);
    final baseUrl = TextEditingController(text: _aiConfig.baseUrl);
    final model = TextEditingController(text: _aiConfig.model);
    AiConfig buildConfig() => AiConfig(
          enabled: _aiConfig.enabled,
          provider: provider.text.trim(),
          token: token.text.trim(),
          baseUrl: baseUrl.text.trim(),
          model: model.text.trim(),
        );
    final saved = await showAppDialog<bool>(
      context,
      title: 'AI 服务配置',
      subtitle: 'OpenAI 兼容接口，凭据仅存本机',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            controller: provider,
            decoration: const InputDecoration(
              hintText: '提供商名称，如 DeepSeek / OpenAI / 智谱',
            ),
            onChanged: (value) {
              // 常见提供商自动补接口地址与推荐模型
              final preset = AiConfig.presetOf(value);
              if (preset != null) {
                if (baseUrl.text.isEmpty) baseUrl.text = preset['base']!;
                if (model.text.isEmpty) model.text = preset['model']!;
              }
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: token,
            obscureText: true,
            decoration: const InputDecoration(hintText: 'API Token（sk-…）'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: baseUrl,
            decoration: const InputDecoration(
              hintText: '接口地址，如 https://api.deepseek.com/v1',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: model,
            decoration: const InputDecoration(hintText: '模型名，如 deepseek-chat'),
          ),
        ],
      ),
      actions: (dialogContext) => [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () async {
            // 用输入框当前内容即测即验，不改动已保存配置。
            AppToast.show(context, '正在测试连接…');
            final msg = await AiService.testConnection(buildConfig());
            if (context.mounted) {
              AppToast.show(context, msg);
            }
          },
          child: const Text('测试连接'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('保存'),
        ),
      ],
    );
    if (saved != true) return;
    final config = buildConfig();
    final missing = <String>[
      if (config.baseUrl.isEmpty) '接口地址',
      if (config.token.isEmpty) 'Token',
      if (config.model.isEmpty) '模型名',
    ];
    // 缺项：照存已填内容，明确指出缺哪项，不开开关。
    // 齐全：保存并自动开启「AI 增强」——填配置就是要用，不必再开一次开关。
    final toSave = missing.isEmpty ? config.copyWith(enabled: true) : config;
    await AiService.save(toSave);
    if (!context.mounted) return;
    setState(() {
      _aiConfig = toSave;
    });
    AppToast.show(
      context,
      missing.isEmpty
          ? 'AI 配置已保存并开启 ✓（可点「测试连接」验证）'
          : '已保存，但还缺少：${missing.join('、')}',
    );
  }

  Future<void> _toggleLock(
    BuildContext context,
    SettingsController settings,
    bool value,
  ) async {
    if (value) {
      final pin = await _askPin(context);
      if (pin == null) {
        return;
      }
      await settings.setLockPin(pin);
    }
    settings.lockEnabled = value;
  }

  Future<String?> _askPin(BuildContext context) {
    final controller = TextEditingController();
    return showAppDialog<String>(
      context,
      title: '设置 4 位数字密码',
      subtitle: '仅存本机，用于启动时解锁',
      content: TextField(
        controller: controller,
        autofocus: true,
        obscureText: true,
        maxLength: 4,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          counterText: '',
          hintText: '例如 1234',
          prefixIcon: Icon(Icons.lock_outline, size: 20),
        ),
      ),
      actions: (dialogContext) => [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final pin = controller.text.trim();
            if (pin.length == 4) {
              Navigator.of(dialogContext).pop(pin);
            }
          },
          child: const Text('确定'),
        ),
      ],
    );
  }

  /// 诊断日志查看器（0.5.2）：全链路日志，可复制 / 清空。
  Future<void> _showDiagLog(BuildContext context) async {
    final auto = context.read<AutoRecordController>();
    final text = await auto.loadDiagLog();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('诊断日志'),
        content: SizedBox(
          width: double.maxFinite,
          height: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                '日志按时间记录自动记账过程。重点看「命中」确认识别到支付，'
                '「过滤」说明未弹窗的原因，「入账」表示已保存。'
                '遇到问题时复制日志并附上发生时间。',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    text.isEmpty ? '暂无日志' : text,
                    style:
                        const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () async {
              await auto.clearDiagLog();
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
            },
            child: const Text('清空'),
          ),
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
            },
            child: const Text('复制'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleAutoRecord(
    BuildContext context,
    AutoRecordController auto,
    bool value,
  ) async {
    await AutoRecordService.logEvent('设置开关：toggle 处理器进入 value=$value');
    await auto.setEnabled(value);
    await AutoRecordService.logEvent('设置开关：控制器落盘完成');
    if (value) {
      // 开启时顺带申请常驻通知权限（后台保活 + 服务状态展示）
      await AutoRecordService.requestNotifPermission();
    }
    if (context.mounted) {
      AppToast.show(
        context,
        value ? '已开启无障碍自动记账' : '已关闭无障碍自动记账',
      );
    }
  }

  Future<void> _showSkipLog(BuildContext context) async {
    final log = await AutoRecordService.loadSkipLog();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                child: Row(
                  children: <Widget>[
                    const Expanded(
                      child: Text(
                        '跳过记录',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await AutoRecordService.clearSkipLog();
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                      },
                      child: const Text('清空'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: log.isEmpty
                    ? const Center(child: Text('暂无跳过记录'))
                    : ListView.separated(
                        itemCount: log.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (itemContext, index) {
                          final entry = log[index];
                          final time = entry['time'] is int
                              ? DateTime.fromMillisecondsSinceEpoch(
                                  entry['time'] as int,
                                )
                              : null;
                          return ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.error_outline,
                              size: 20,
                            ),
                            title: Text(
                              '${entry['reason'] ?? ''}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            subtitle: Text(
                              [
                                if (time != null) _fmtTime(time),
                                '${entry['title'] ?? ''}',
                                '${entry['text'] ?? ''}',
                              ].where((s) => s.isNotEmpty).join('\n'),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAccessibilitySettings(
    BuildContext context,
    AutoRecordController auto,
  ) async {
    await auto.openAccessibilitySettings();
    if (context.mounted && auto.a11yEnabled) {
      AppToast.show(context, '无障碍自动记账已开启');
    }
  }

  Future<void> _openOverlaySettings(
    BuildContext context,
    AutoRecordController auto,
  ) async {
    await auto.openOverlaySettings();
    await auto.refreshListenerStatus();
    if (context.mounted && auto.overlayEnabled) {
      AppToast.show(context, '悬浮窗权限已开启');
    }
  }

  Future<void> _syncNow(BuildContext context, AutoRecordController auto) async {
    final toastOverlay = Overlay.of(context, rootOverlay: true);
    final count = await auto.syncNow();
    if (context.mounted && count > 0) {
      await context.read<HomeController>().refresh();
    }
    AppToast.showIn(
      toastOverlay,
      count > 0 ? '已自动记账 $count 笔' : '暂无可入账的新支付',
    );
  }

  String _fmtTime(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }

  /// 导出备份：优先系统保存选择器（ohos exportBackupFile 通道），
  /// 平台不支持时回退 /huiji 目录写文件（Android，需「所有文件访问」）。
  Future<void> _exportCsv(BuildContext context) async {
    final repo = context.read<TransactionRepository>();
    final toastOverlay = Overlay.of(context, rootOverlay: true);
    final rows = await repo.all();
    final csv = BackupService.buildBackupCsv(rows);
    // 1) 系统保存选择器（用户自选位置，无需存储权限）。
    final uri = await AutoRecordService.saveBackupFile(
      BackupService.backupFileName(),
      utf8.encode(csv),
    );
    if (AutoRecordService.saveBackupSupported) {
      if (uri == null) {
        AppToast.showIn(toastOverlay, '已取消导出');
      } else {
        AutoRecordService.logEvent('备份导出 ${rows.length} 条 → $uri');
        AppToast.showIn(toastOverlay, '已导出 ${rows.length} 条账单');
      }
      return;
    }
    // 2) /huiji 回退（Android）：未授予存储权限时禁止导出并引导授权。
    if (!await StoragePermission.isGranted()) {
      AppToast.showIn(toastOverlay, '导出需要存储权限，请先在「所有文件访问」中授权');
      await StoragePermission.request();
      return;
    }
    try {
      final file = await BackupService.exportToHuiji(rows);
      AppToast.showIn(
        toastOverlay,
        '已导出 ${rows.length} 条账单到：\n${file.path}',
      );
    } catch (e) {
      AppToast.showIn(toastOverlay, '导出失败：$e');
    }
  }

  /// 导入数据：优先系统文件选择器（ohos pickImportFile 通道），
  /// 平台不支持时回退 /huiji 目录（Android）。按表头自动识别类型——
  /// 含「账本」列 = 本应用备份（直接恢复），否则按第三方 CSV（预览确认后导入）。
  Future<void> _importData(BuildContext context) async {
    final repo = context.read<TransactionRepository>();
    final books = context.read<BooksController>();
    final home = context.read<HomeController>();
    final toastOverlay = Overlay.of(context, rootOverlay: true);

    // 恢复本应用备份。
    Future<void> restoreBackup(String fileName, String text) async {
      final rows = BackupService.parseBackupCsv(text);
      if (rows.isEmpty) {
        AppToast.showIn(toastOverlay, '备份文件里没有可恢复的账单');
        return;
      }
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('恢复 ${rows.length} 条账单？'),
          content: const Text('备份中的账单会全部追加进当前账本。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('恢复'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await repo.insertMany(rows);
      await home.refresh();
      AutoRecordService.logEvent('备份恢复 ${rows.length} 条（$fileName）');
      AppToast.showIn(toastOverlay, '已恢复 ${rows.length} 条账单');
    }

    // 导入第三方 CSV（预览确认）。
    Future<void> importCsvText(String fileName, String text) async {
      final CsvImportResult result;
      try {
        result = CsvImportService.parse(text);
      } on FormatException catch (e) {
        AppToast.showIn(toastOverlay, '无法导入：${e.message}');
        return;
      }
      if (result.isEmpty) {
        AppToast.showIn(
          toastOverlay,
          '没有可导入的记录（跳过 ${result.skipped.length} 行）',
        );
        return;
      }
      if (!context.mounted) {
        return;
      }
      final confirmed = await _confirmImport(context, fileName, result);
      if (confirmed != true) {
        return;
      }
      final bookId = books.currentBookId ?? home.bookId ?? 1;
      final txs = result.entries
          .map((CsvImportEntry e) => Transaction(
                amount: e.amount,
                type: e.type,
                categoryIcon: e.categoryKey,
                categoryName: e.categoryName,
                note: e.note.isEmpty ? null : e.note,
                billTime: e.billTime,
                accountBookId: bookId,
              ))
          .toList();
      await repo.insertMany(txs);
      await home.refresh();
      AutoRecordService.logEvent('CSV 导入 ${txs.length} 条（$fileName）');
      AppToast.showIn(toastOverlay, '已导入 ${txs.length} 条账单');
    }

    // 文件字节 → 文本 → 按表头分流恢复 / 第三方导入。
    Future<void> decodeAndImport(String fileName, Uint8List bytes) async {
      try {
        String text;
        if (fileName.toLowerCase().endsWith('.xlsx')) {
          final tsv = _xlsxToTsv(bytes);
          if (tsv == null) {
            AppToast.showIn(toastOverlay, '无法读取该 Excel 文件');
            return;
          }
          text = tsv;
        } else {
          try {
            text = utf8.decode(bytes);
          } catch (_) {
            final decoded = await AutoRecordService.decodeGbk(bytes);
            if (decoded == null) {
              AppToast.showIn(toastOverlay, '文件编码无法识别');
              return;
            }
            text = decoded;
          }
        }
        // 表头含「账本」列 = 本应用备份，否则按第三方 CSV。
        if (text.split('\n').first.contains('账本')) {
          await restoreBackup(fileName, text);
        } else {
          await importCsvText(fileName, text);
        }
      } catch (e) {
        AppToast.showIn(toastOverlay, '导入失败：$e');
      }
    }

    // 1) 系统文件选择器（用户自选文件，无需存储权限）。
    final picked = await AutoRecordService.pickImportFile();
    if (AutoRecordService.pickImportSupported) {
      if (picked == null) {
        AppToast.showIn(toastOverlay, '已取消导入');
        return;
      }
      final fileName = (picked['name'] as String?) ?? 'import.csv';
      final dynamic rawBytes = picked['bytes'];
      if (rawBytes is! Uint8List) {
        AppToast.showIn(toastOverlay, '无法读取所选文件');
        return;
      }
      await decodeAndImport(fileName, rawBytes);
      return;
    }

    // 2) /huiji 回退（Android）。
    if (!await StoragePermission.isGranted()) {
      AppToast.showIn(toastOverlay, '导入需要存储权限，请先在「所有文件访问」中授权');
      await StoragePermission.request();
      return;
    }
    final files = await BackupService.listHuijiBackups();
    if (!context.mounted) return;
    if (files.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('把数据文件放进 /huiji 文件夹'),
          content: const Text(
            '请先把备份或账单文件放进：\n\n'
            '内部存储 / huiji\n\n'
            '支持 .csv / .txt / .xlsx（记账 App 导出的表格、本应用备份都行）。'
            '放好后重新点「导入数据」即可自动识别。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      );
      return;
    }
    final pickedIdx = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('选择要导入的文件（内部存储 /huiji）'),
        children: [
          for (var i = 0; i < files.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(i),
              child: Text(
                files[i].path.split(Platform.pathSeparator).last,
                style: const TextStyle(fontSize: 14),
              ),
            ),
        ],
      ),
    );
    if (pickedIdx == null) return;
    final file = files[pickedIdx];
    final fileName = file.path.split(Platform.pathSeparator).last;
    await decodeAndImport(fileName, await file.readAsBytes());
  }

  /// xlsx → 制表符文本（复用 CSV 解析逻辑，支持记账 App 导出的 Excel）。
  String? _xlsxToTsv(List<int> bytes) {
    try {
      final excel = Excel.decodeBytes(bytes);
      for (final name in excel.tables.keys) {
        final rows = excel.tables[name]?.rows ?? const <dynamic>[];
        final buffer = StringBuffer();
        var any = false;
        for (final row in rows) {
          final cells = (row as List<dynamic>).map(_cellText).toList();
          if (cells.every((c) => c.isEmpty)) continue;
          buffer.writeln(cells.join('\t'));
          any = true;
        }
        if (any) return buffer.toString();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// excel 单元格 → 干净文本。
  String _cellText(dynamic cell) {
    final dynamic v = cell?.value;
    String text;
    if (v == null) {
      text = '';
    } else if (v is TextCellValue) {
      text = v.value.toString();
    } else if (v is IntCellValue) {
      text = v.value.toString();
    } else if (v is DoubleCellValue) {
      text = v.value.toString();
    } else if (v is BoolCellValue) {
      text = v.value ? '是' : '否';
    } else if (v is DateTimeCellValue) {
      text =
          '${v.year}-${v.month}-${v.day} ${v.hour}:${v.minute.toString().padLeft(2, '0')}:${v.second.toString().padLeft(2, '0')}';
    } else if (v is DateCellValue) {
      text = '${v.year}-${v.month}-${v.day}';
    } else if (v is TimeCellValue) {
      text = '${v.hour}:${v.minute.toString().padLeft(2, '0')}';
    } else if (v is FormulaCellValue) {
      text = v.formula;
    } else {
      text = v.toString();
    }
    return text.replaceAll('\t', ' ').replaceAll('\n', ' ').trim();
  }

  /// 导入预览确认：条数、收支分布、未识别分类与跳过行提示、前 5 条样本。
  Future<bool?> _confirmImport(
    BuildContext context,
    String fileName,
    CsvImportResult result,
  ) {
    final sample = result.entries.take(5).toList();
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('导入 ${result.entries.length} 条账单？'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '$fileName\n'
                '共 ${result.totalRows} 行 · 支出 '
                '${result.countOfType(TxType.expense)} · 收入 '
                '${result.countOfType(TxType.income)} · 转账 '
                '${result.countOfType(TxType.transfer)}',
              ),
              if (result.guessedCount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '其中 ${result.guessedCount} 条未识别分类，将归入「其他」',
                  ),
                ),
              if (result.skipped.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '${result.skipped.length} 行无法识别将跳过，'
                    '例如：${result.skipped.first}',
                  ),
                ),
              const SizedBox(height: 8),
              for (final CsvImportEntry e in sample)
                Text(
                  '· ${Fmt.ymdhm(e.billTime)}  '
                  '${Fmt.signed(e.type, e.amount)}  ${e.categoryName}',
                ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('导入'),
          ),
        ],
      ),
    );
  }

  Future<void> _clearData(BuildContext context) async {
    final home = context.read<HomeController>();
    final toastOverlay = Overlay.of(context, rootOverlay: true);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清除全部本地数据？'),
        content: const Text(
          '将物理删除所有账单、周期账单、存钱计划与账本（保留一个默认「日常账本」）。\n'
          '此操作不可恢复，建议先导出备份。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await DatabaseHelper.instance.clearAllData();
    await home.refresh();
    AppToast.showIn(toastOverlay, '本地数据已全部清除');
  }
}

/// 设置行：彩色小方块图标 + 标题 + 副标题 + 尾部（值 / 开关 / 箭头）。
class _Row extends StatelessWidget {
  const _Row({
    required this.tint,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.titleColor,
    this.icon,
  });

  final Color tint;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iconColor = titleColor ?? HomePalette.accent(context);
    final leading = Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: titleColor == null
            ? HomePalette.tint(context)
            : titleColor!.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 19, color: iconColor),
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: <Widget>[
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: titleColor ?? scheme.onSurface,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...<Widget>[
              const SizedBox(width: 8),
              trailing!,
            ] else
              Icon(
                Icons.chevron_right,
                size: 18,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
          ],
        ),
      ),
    );
  }
}
