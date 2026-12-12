import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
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
import 'settings_kit.dart';
import 'record_log_page.dart';
import 'about_page.dart';
import '../onboarding/onboarding_page.dart';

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
    final auto = context.watch<AutoRecordController>();
    return SettingsScreen(
        title: '设置',
        body: ListView(padding: settingsInsets, children: [
          AutoRecordSwitchPreference(
            auto: auto,
            onChanged: (value) => _toggleAutoRecord(context, auto, value),
            onAccessibility: () => _openAccessibilitySettings(context, auto),
            onOverlay: () => _openOverlaySettings(context, auto),
          ),
          SettingsGroup(title: '外观与安全', indent: 16, children: [
            const AppearancePicker(),
            const IconPackPicker(),
            SettingSwitch(
                icon: Icons.lock_outline_rounded,
                title: '密码锁',
                subtitle: '启动时验证 4 位数字密码',
                value: settings.lockEnabled,
                onChanged: (value) => _toggleLock(context, settings, value)),
          ]),
          SettingsGroup(title: '记账偏好', children: [
            SilentRecordPreference(masterEnabled: auto.enabled),
            SettingRow(
                icon: Icons.sync_rounded,
                title: '立即同步',
                subtitle: auto.lastSyncAt == null
                    ? '将暂存的支付记录同步到账本'
                    : '上次同步 ${_fmtTime(auto.lastSyncAt!)} · 新增 ${auto.lastSyncCount} 笔',
                trailing: auto.busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : null,
                onTap: auto.busy ? null : () => _syncNow(context, auto)),
            SettingRow(
                icon: Icons.filter_alt_outlined,
                title: '应用识别例外',
                subtitle: '按应用设置营销词过滤例外',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const NotificationAdExceptionsPage()))),
          ]),
          SettingsGroup(title: '智能辅助', children: [
            SettingSwitch(
                icon: Icons.auto_awesome_outlined,
                title: 'AI 增强',
                subtitle: '解析支付、生成图标，长按了解',
                onLongPress: () => _showAiScenes(context),
                value: _aiConfig.enabled,
                onChanged: (value) => _toggleAi(context, value)),
            SettingRow(
                icon: Icons.tune_rounded,
                title: 'AI 服务配置',
                subtitle: _aiConfigSummary,
                onTap: () => _showAiConfig(context)),
            AiSmartMatchPreference(masterEnabled: _aiConfig.enabled),
            ScreenshotAiEntry(masterEnabled: _aiConfig.enabled),
          ]),
          SettingsGroup(title: '数据管理', children: [
            SettingRow(
                icon: Icons.file_download_outlined,
                title: '导出本地备份（CSV）',
                subtitle: '保存账单到本机，支持用 Excel 打开',
                onTap: () => _exportCsv(context)),
            SettingRow(
                icon: Icons.upload_file_outlined,
                title: '导入数据',
                subtitle: '恢复备份或导入随手记、钱迹账单',
                onTap: () => _importData(context)),
            SettingRow(
                icon: Icons.delete_outline_rounded,
                title: '清除本地数据',
                danger: true,
                subtitle: '删除全部账单、账本、周期账单和存钱计划',
                onTap: () => _clearData(context)),
          ]),
          SettingsGroup(title: '使用帮助', children: [
            SettingRow(
                icon: Icons.explore_outlined,
                title: '权限与图标设置',
                subtitle: '重新查看使用引导',
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (guideContext) => OnboardingPage(
                        onComplete: () => Navigator.of(guideContext).pop())))),
            SettingRow(
                icon: Icons.history_rounded,
                title: '跳过记录',
                subtitle: '查看重复或未能识别的账单',
                onTap: () => _showSkipLog(context)),
            SettingRow(
                icon: Icons.bug_report_outlined,
                title: '诊断日志',
                subtitle: '排查支付捕获、弹窗和入账问题',
                onTap: () => _showDiagLog(context)),
            SettingRow(
                icon: Icons.info_outline_rounded,
                title: '关于汇记账',
                subtitle: SettingsController.appVersion,
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const AboutPage()))),
          ]),
        ]));
  }

  /// 长按「AI 增强」查看 AI 生效场景说明。
  void _showAiScenes(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => SettingsDialog(
        icon: Icons.auto_awesome_outlined,
        title: const Text('AI 生效场景'),
        content: const Text(
          '自动记账时，模型可以核对金额、分类和钱包。修正过的账单会在备注中标注“AI 精析”。\n\n'
          '在分类或资产的图标选择器里，可以输入描述生成图标。\n\n'
          '支付页面文本会发送到你配置的模型，凭据仅保存在本机。',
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
    if (!_aiConfig.configured) return '设置接口地址、Token 和模型';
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
    final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => SettingsDialog(
              icon: Icons.tune_rounded,
              title: const Text('AI 服务配置'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const SettingsNotice(Icons.shield_outlined,
                      '支持 OpenAI 兼容接口。凭据仅存本机，开启后支付内容会发送给所选模型。'),
                  const SizedBox(height: 16),
                  TextField(
                    controller: provider,
                    decoration: const InputDecoration(
                      labelText: '提供商',
                      hintText: 'DeepSeek / OpenAI / 智谱',
                    ),
                    onChanged: (value) {
                      // 常见提供商自动补接口地址与推荐模型
                      final preset = AiConfig.presetOf(value);
                      if (preset != null) {
                        if (baseUrl.text.isEmpty) {
                          baseUrl.text = preset['base']!;
                        }
                        if (model.text.isEmpty) model.text = preset['model']!;
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: token,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'API Token', hintText: 'sk-…'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: baseUrl,
                    decoration: const InputDecoration(
                      labelText: '接口地址',
                      hintText: 'https://api.deepseek.com/v1',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: model,
                    decoration: const InputDecoration(
                        labelText: '模型名称', hintText: 'deepseek-chat'),
                  ),
                ],
              ),
              actions: [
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
            ));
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
    return showDialog<String>(
        context: context,
        builder: (dialogContext) => SettingsDialog(
              icon: Icons.lock_outline_rounded,
              title: const Text('设置 4 位数字密码'),
              content: TextField(
                controller: controller,
                autofocus: true,
                obscureText: true,
                maxLength: 4,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: '输入 4 位数字',
                  helperText: '仅存本机，用于启动时解锁',
                  helperMaxLines: 2,
                  prefixIcon: Icon(Icons.lock_outline, size: 20),
                ),
              ),
              actions: [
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
            ));
  }

  Future<void> _showDiagLog(BuildContext context) async {
    final auto = context.read<AutoRecordController>();
    final entries = RecordLogEntry.diagnostics(await auto.loadDiagLog());
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RecordLogPage(
        title: '诊断日志',
        entries: entries,
        clear: auto.clearDiagLog,
        hint: '跨天后首次写入会清空前一天的日志。“过滤”说明跳过原因，“入账”表示已保存。',
      ),
    ));
  }

  Future<void> _toggleAutoRecord(
    BuildContext context,
    AutoRecordController auto,
    bool value,
  ) async {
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
    final entries = RecordLogEntry.skipped(await AutoRecordService.loadSkipLog());
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RecordLogPage(
        title: '跳过记录',
        entries: entries,
        clear: AutoRecordService.clearSkipLog,
        hint: '最多保留最近的 ${AutoRecordService.maxSkipLog} 条跳过记录。',
      ),
    ));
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
        builder: (dialogContext) => SettingsDialog(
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
        builder: (dialogContext) => SettingsDialog(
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
      builder: (dialogContext) => SettingsDialog(
        icon: Icons.folder_open_rounded,
        title: const Text('选择导入文件'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'))
        ],
        content:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SettingsNotice(Icons.folder_outlined, '内部存储 /huiji'),
          for (var i = 0; i < files.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(i),
              child: Text(
                files[i].path.split(Platform.pathSeparator).last,
                style: const TextStyle(fontSize: 14),
              ),
            ),
        ]),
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
      builder: (dialogContext) => SettingsDialog(
        title: Text('导入 ${result.entries.length} 条账单？'),
        content: Column(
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
      builder: (dialogContext) => SettingsDialog(
        danger: true,
        icon: Icons.delete_forever_rounded,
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
            style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error),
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
