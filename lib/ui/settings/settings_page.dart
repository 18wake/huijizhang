import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/db/database_helper.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../data/services/backup_service.dart';
import '../../state/auto_record_controller.dart';
import '../../state/home_controller.dart';
import '../../state/settings_controller.dart';

/// 设置·关于：暗黑模式、密码锁、本地数据备份（导出 CSV）、清除本地数据。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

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
          SwitchListTile(
            title: const Text('暗黑模式'),
            subtitle: const Text('切换深色配色（也可跟随系统）'),
            value: settings.isDarkModeOn,
            onChanged: settings.toggleDarkMode,
          ),
          const _SectionTitle('安全'),
          SwitchListTile(
            title: const Text('密码锁'),
            subtitle: Text(
              settings.lockEnabled ? '已启用 · 启动时需输入 4 位数字密码' : '未启用',
            ),
            value: settings.lockEnabled,
            onChanged: (value) => _toggleLock(context, settings, value),
          ),
          const _SectionTitle('自动记账'),
          Consumer<AutoRecordController>(
            builder: (context, auto, _) => Column(
              children: <Widget>[
                SwitchListTile(
                  title: const Text('通知自动记账'),
                  subtitle: const Text(
                    '监听微信 / 支付宝等支付通知，识别金额与收支方向自动入账',
                  ),
                  value: auto.enabled,
                  onChanged: (value) => _toggleAutoRecord(context, auto, value),
                ),
                ListTile(
                  leading: Icon(
                    auto.listenerEnabled
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    color: auto.listenerEnabled
                        ? Theme.of(context).colorScheme.primary
                        : scheme.error,
                  ),
                  title: const Text('通知读取权限'),
                  subtitle: Text(
                    auto.listenerEnabled
                        ? '已授权，支付通知将自动解析入账'
                        : '未授权 · 需在系统设置中开启「汇记账自动记账」',
                  ),
                  trailing: auto.listenerEnabled
                      ? null
                      : TextButton(
                          onPressed: () => _openListenerSettings(context, auto),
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
                      : const Icon(Icons.sync_outlined),
                  title: const Text('立即同步'),
                  subtitle: Text(
                    auto.lastSyncAt == null
                        ? '手动拉取暂存的支付通知并入账'
                        : '上次同步：${_fmtTime(auto.lastSyncAt!)}'
                            ' · 新增 ${auto.lastSyncCount} 笔',
                  ),
                  onTap: auto.busy ? null : () => _syncNow(context, auto),
                ),
              ],
            ),
          ),
          const _SectionTitle('数据'),
          ListTile(
            leading: const Icon(Icons.save_alt_outlined),
            title: const Text('导出本地备份（CSV）'),
            subtitle: const Text('生成 qianji_日期.csv 到本机应用文档目录，可另存为 Excel'),
            onTap: () => _exportCsv(context),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: scheme.error),
            title: Text('清除本地数据', style: TextStyle(color: scheme.error)),
            subtitle: const Text('物理删除全部账单、账本、周期账单与存钱计划'),
            onTap: () => _clearData(context),
          ),
          const _SectionTitle('关于'),
          const ListTile(
            title: Text('汇记账'),
            subtitle: Text('本地存储 · 暂不提供账号云同步\n数据仅保存在本机，卸载 App 即彻底删除'),
          ),
        ],
      ),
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

  Future<void> _toggleAutoRecord(
    BuildContext context,
    AutoRecordController auto,
    bool value,
  ) async {
    await auto.setEnabled(value);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(value ? '已开启通知自动记账' : '已关闭通知自动记账'),
        ),
      );
    }
  }

  Future<void> _openListenerSettings(
    BuildContext context,
    AutoRecordController auto,
  ) async {
    await auto.openListenerSettings();
    // 从系统设置返回后刷新授权状态
    await auto.refreshListenerStatus();
    if (context.mounted && auto.listenerEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('通知读取权限已开启')),
      );
    }
  }

  Future<void> _syncNow(BuildContext context, AutoRecordController auto) async {
    final messenger = ScaffoldMessenger.of(context);
    final count = await auto.syncNow();
    if (context.mounted && count > 0) {
      await context.read<HomeController>().refresh();
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(count > 0 ? '已自动记账 $count 笔' : '暂无新的支付通知'),
      ),
    );
  }

  String _fmtTime(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }

  Future<void> _exportCsv(BuildContext context) async {
    final repo = context.read<TransactionRepository>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final rows = await repo.all();
      final file = await BackupService.exportTransactions(rows);
      messenger.showSnackBar(
        SnackBar(content: Text('已导出 ${rows.length} 条账单：\n${file.path}')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('导出失败：$e')));
    }
  }

  Future<void> _clearData(BuildContext context) async {
    final home = context.read<HomeController>();
    final messenger = ScaffoldMessenger.of(context);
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
    messenger.showSnackBar(const SnackBar(content: Text('本地数据已全部清除')));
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
