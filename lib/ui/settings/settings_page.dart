import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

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
import 'about_page.dart';

/// 设置·关于：暗黑模式、密码锁、本地数据备份（导出 CSV）、清除本地数据。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  /// AI 增强配置（凭据仅存本机，只把通知文本发给用户自己配置的大模型）。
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
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('设置·关于')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: <Widget>[
          const _SectionTitle('外观'),
          MiuixCard(
            child: MiuixSwitchPreference(
              startAction: _settingIcon(context, Icons.dark_mode_outlined),
              title: '暗黑模式',
              summary: '切换深色配色（也可跟随系统）',
              value: settings.isDarkModeOn,
              onChanged: settings.toggleDarkMode,
            ),
          ),
          const _SectionTitle('安全'),
          MiuixCard(
            child: MiuixSwitchPreference(
              startAction: _settingIcon(context, Icons.lock_outline),
              title: '密码锁',
              summary:
                  settings.lockEnabled ? '已启用 · 启动时需输入 4 位数字密码' : '未启用',
              value: settings.lockEnabled,
              onChanged: (value) => _toggleLock(context, settings, value),
            ),
          ),
          const _SectionTitle('自动记账'),
          Consumer<AutoRecordController>(
            builder: (context, auto, _) => MiuixCard(
              child: Column(
              children: <Widget>[
                MiuixSwitchPreference(
                  startAction:
                      _settingIcon(context, Icons.notifications_active_outlined),
                  title: '通知自动记账',
                  summary:
                      '监听微信 / 支付宝等支付通知，识别金额与收支方向自动入账',
                  value: auto.enabled,
                  onChanged: (value) => _toggleAutoRecord(context, auto, value),
                ),
                ListTile(
                  leading: _settingIcon(context, Icons.notifications_none),
                  title: const Text('通知读取权限'),
                  subtitle: Text(
                    switch ((auto.listenerEnabled, auto.serviceConnected)) {
                      (false, _) =>
                        '未授权 · 需在系统设置中开启「汇记账自动记账」',
                      (true, true) => '已授权 · 服务运行中，支付通知将自动解析入账',
                      (true, false) =>
                        '已授权 · 服务未连接（升级后可能失联），点「修复」重新连接',
                    },
                  ),
                  trailing: auto.listenerEnabled
                      ? (auto.serviceConnected
                          ? null
                          : TextButton(
                              onPressed: () => _repairService(context, auto),
                              child: const Text('修复'),
                            ))
                      : TextButton(
                          onPressed: () => _openListenerSettings(context, auto),
                          child: const Text('去授权'),
                        ),
                ),
                ListTile(
                  leading:
                      _settingIcon(context, Icons.picture_in_picture_alt_outlined),
                  title: const Text('悬浮窗权限'),
                  subtitle: Text(
                    auto.overlayEnabled
                        ? '已授权，支付时弹窗选择消费用途 / 重复确认'
                        : '未授权 · 弹窗选分类与重复提醒不可用',
                  ),
                  trailing: auto.overlayEnabled
                      ? null
                      : TextButton(
                          onPressed: () => _openOverlaySettings(context, auto),
                          child: const Text('去授权'),
                        ),
                ),
                ListTile(
                  leading: auto.busy
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : _settingIcon(context, Icons.sync_outlined),
                  title: const Text('立即同步'),
                  subtitle: Text(
                    auto.lastSyncAt == null
                        ? '手动拉取暂存的支付通知并入账'
                        : '上次同步：${_fmtTime(auto.lastSyncAt!)}'
                            ' · 新增 ${auto.lastSyncCount} 笔',
                  ),
                  onTap: auto.busy ? null : () => _syncNow(context, auto),
                ),
                ListTile(
                  leading: _settingIcon(context, Icons.rule_folder_outlined),
                  title: const Text('跳过记录'),
                  subtitle: const Text('查看未入账的通知（解析失败 / 重复），用于排查漏记'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showSkipLog(context),
                ),
                ListTile(
                  leading: _settingIcon(context, Icons.bug_report_outlined),
                  title: const Text('诊断日志'),
                  subtitle: const Text('捕获 / 弹窗 / 入账全链路日志，排查漏记与弹窗问题'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _showDiagLog(context),
                ),
                ],
              ),
            ),
          ),
          const _SectionTitle('数据'),
          MiuixCard(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: _settingIcon(context, Icons.save_alt_outlined),
                  title: const Text('导出本地备份（CSV）'),
                  subtitle: const Text('保存到内部存储 /huiji 文件夹（需存储权限），可另存为 Excel'),
                  onTap: () => _exportCsv(context),
                ),
                ListTile(
                  leading: _settingIcon(context, Icons.file_open_outlined),
                  title: const Text('导入数据'),
                  subtitle: const Text('把备份或随手记 / 钱迹 CSV 放进 /huiji 文件夹，自动识别类型'),
                  onTap: () => _importData(context),
                ),
                ListTile(
                  leading: _settingIcon(context, Icons.delete_outline,
                      color: scheme.error),
                  title: Text('清除本地数据',
                      style: TextStyle(color: scheme.error)),
                  subtitle: const Text('物理删除全部账单、账本、周期账单与存钱计划'),
                  onTap: () => _clearData(context),
                ),
              ],
            ),
          ),
          const _SectionTitle('AI 增强'),
          MiuixCard(
            child: Column(
              children: <Widget>[
                GestureDetector(
                  onLongPress: () => _showAiScenes(context),
                  child: MiuixSwitchPreference(
                    startAction: _settingIcon(context, Icons.auto_awesome_outlined),
                    title: 'AI 增强',
                    summary: '用你接入的大模型精析通知、生成图标（长按查看 AI 生效场景）',
                    value: _aiConfig.enabled,
                    onChanged: (value) => _toggleAi(context, value),
                  ),
                ),
                ListTile(
                  leading: _settingIcon(context, Icons.smart_toy_outlined),
                  title: const Text('AI 服务配置'),
                  subtitle: Text(_aiConfigSummary),
                  onTap: () => _showAiConfig(context),
                ),
              ],
            ),
          ),
          const _SectionTitle('关于'),
          MiuixCard(
            child: ListTile(
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'assets/icons/app_icon.png',
                  width: 30,
                  height: 30,
                ),
              ),
              title: const Text('汇记账'),
              subtitle: const Text('版本 ${SettingsController.appVersion} · 开源与致谢'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AboutPage(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 长按「AI 增强」查看 AI 生效场景说明。
  void _showAiScenes(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('AI 生效场景'),
        content: const Text(
          '①自动记账精析：支付通知到达时用你接入的大模型修正金额 / 分类 / 钱包，'
          '改了结果的账单备注会标「· AI 精析」\n\n'
          '②AI 生成图标：记一笔长按分类换图标、添加自定义分类、资产图标'
          '三处选择器里的「AI 生成图标」按钮，输入描述即时生成\n\n'
          '③通知文本只会发送给你配置的模型，凭据仅存本机',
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
    final provider =
        _aiConfig.provider.isEmpty ? '自定义' : _aiConfig.provider;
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
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('AI 服务配置'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: provider,
                decoration: const InputDecoration(
                  labelText: '提供商名称',
                  hintText: '如 DeepSeek / OpenAI / 智谱 / 千问 / 豆包',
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
              TextField(
                controller: token,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'API Token',
                  hintText: 'sk-…',
                ),
              ),
              TextField(
                controller: baseUrl,
                decoration: const InputDecoration(
                  labelText: '接口地址（OpenAI 兼容）',
                  hintText: 'https://api.deepseek.com/v1',
                ),
              ),
              TextField(
                controller: model,
                decoration: const InputDecoration(
                  labelText: '模型名',
                  hintText: 'deepseek-chat',
                ),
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
      ),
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

  /// 设置项统一 Material 图标：线性（outlined）风格、同尺寸、同色，保证每个项目图标一致。

  Widget _settingIcon(BuildContext context, IconData icon, {Color? color}) =>
      Icon(
        icon,
        size: 22,
        color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
      );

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
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('设置 4 位数字密码'),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          maxLength: 4,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            counterText: '',
            hintText: '例如 1234',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              final pin = controller.text.trim();
              if (pin.length == 4) {
                Navigator.of(dialogContext).pop(pin);
              }
            },
            child: const Text('确定'),
          ),
        ],
      ),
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
          child: SingleChildScrollView(
            child: SelectableText(
              text.isEmpty ? '暂无日志' : text,
              style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
            ),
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

  /// 修复监听服务（问题②）：立即修复 + 轮询验证，过程与结果 toast 由
  /// repairService 统一给出（正在修复 / 修复成功 / 转系统设置）。
  Future<void> _repairService(
    BuildContext context,
    AutoRecordController auto,
  ) async {
    await auto.repairService();
  }

  Future<void> _toggleAutoRecord(
    BuildContext context,
    AutoRecordController auto,
    bool value,
  ) async {
    await auto.setEnabled(value);
    if (value) {
      // 开启时顺带申请常驻通知权限（后台保活 + 服务状态展示）
      await AutoRecordService.requestNotifPermission();
    }
    if (context.mounted) {
      AppToast.show(
        context,
        value ? '已开启通知自动记账' : '已关闭通知自动记账',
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
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1),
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

  Future<void> _openListenerSettings(
    BuildContext context,
    AutoRecordController auto,
  ) async {
    await auto.openListenerSettings();
    // 从系统设置返回后刷新授权状态
    await auto.refreshListenerStatus();
    if (context.mounted && auto.listenerEnabled) {
      AppToast.show(context, '通知读取权限已开启');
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
      count > 0 ? '已自动记账 $count 笔' : '暂无新的支付通知',
    );
  }

  String _fmtTime(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }

  /// 导出备份到 /huiji：未授予存储权限时禁止导出并引导去授权。
  Future<void> _exportCsv(BuildContext context) async {
    final repo = context.read<TransactionRepository>();
    final toastOverlay = Overlay.of(context, rootOverlay: true);
    if (!await StoragePermission.isGranted()) {
      AppToast.showIn(toastOverlay, '导出需要存储权限，请先在「所有文件访问」中授权');
      await StoragePermission.request();
      return;
    }
    try {
      final rows = await repo.all();
      final file = await BackupService.exportToHuiji(rows);
      AppToast.showIn(
        toastOverlay,
        '已导出 ${rows.length} 条账单到：\n${file.path}',
      );
    } catch (e) {
      AppToast.showIn(toastOverlay, '导出失败：$e');
    }
  }

  /// 导入数据：只认 /huiji 文件夹里的文件，按表头自动识别类型——
  /// 含「账本」列 = 本应用备份（直接恢复），否则按第三方 CSV（预览确认后导入）。
  Future<void> _importData(BuildContext context) async {
    final repo = context.read<TransactionRepository>();
    final books = context.read<BooksController>();
    final home = context.read<HomeController>();
    final toastOverlay = Overlay.of(context, rootOverlay: true);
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
    final picked = await showDialog<int>(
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
    if (picked == null) return;
    final file = files[picked];
    final fileName = file.path.split(Platform.pathSeparator).last;

    // 恢复本应用备份。
    Future<void> restoreBackup(String text) async {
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
    Future<void> importCsvText(String text) async {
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

    try {
      final bytes = await file.readAsBytes();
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
        await restoreBackup(text);
      } else {
        await importCsvText(text);
      }
    } catch (e) {
      AppToast.showIn(toastOverlay, '导入失败：$e');
    }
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
          final cells =
              (row as List<dynamic>).map(_cellText).toList();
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
      text = '${v.year}-${v.month}-${v.day} ${v.hour}:${v.minute.toString().padLeft(2, '0')}:${v.second.toString().padLeft(2, '0')}';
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white54 : const Color(0xFF98A2B3),
        ),
      ),
    );
  }
}