import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/services/auto_record_service.dart';
import '../../state/auto_record_controller.dart';
import '../../data/services/storage_permission.dart';
import '../common/app_toast.dart';
import '../settings/icon_pack_picker.dart';

/// 首次使用设置：权限用途、后台运行和图标风格。
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.onComplete});
  final VoidCallback onComplete;
  static const String prefsKey = 'onboarding_done';
  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with WidgetsBindingObserver {
  int _step = 0;
  bool _automatic = true;
  bool _checking = true;
  bool _refreshing = false;
  bool _saving = false;
  bool _a11y = false, _overlay = false, _listener = false;
  bool _notifications = false,
      _battery = false,
      _storage = false,
      _autoStartAck = false;
  static const _autoStartAckKey = 'autostart_acked';
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final states = await Future.wait<bool>([
        AutoRecordService.isAccessibilityEnabled(),
        AutoRecordService.isOverlayEnabled(),
        AutoRecordService.isListenerEnabled(),
        AutoRecordService.isNotificationDisplayEnabled(),
        AutoRecordService.isIgnoringBatteryOptimizations(),
        StoragePermission.isGranted(),
      ]);
      final prefs = await SharedPreferences.getInstance();
      final automatic = _checking ? await AutoRecordService.isEnabled() : null;
      if (!mounted) return;
      setState(() {
        if (automatic != null) _automatic = automatic;
        _a11y = states[0];
        _overlay = states[1];
        _listener = states[2];
        _notifications = states[3];
        _battery = states[4];
        _storage = states[5];
        _autoStartAck = prefs.getBool(_autoStartAckKey) ?? false;
        _checking = false;
      });
    } catch (_) {
      if (mounted) setState(() => _checking = false);
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _open(Future<dynamic> Function() action) async {
    try {
      final result = await action();
      if (result == false && mounted) {
        AppToast.show(context, '未能打开设置，请在系统应用设置中手动开启');
      }
    } catch (_) {
      if (mounted) AppToast.show(context, '未能打开设置，请在系统应用设置中手动开启');
    }
    await _refresh();
  }

  Future<void> _ackAutoStart() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoStartAckKey, !_autoStartAck);
    await _refresh();
  }

  void _move(int step) {
    setState(() => _step = step);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _enter() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (_automatic) {
        final allowed = await Future.wait([
          AutoRecordService.isAccessibilityEnabled(),
          AutoRecordService.isOverlayEnabled()
        ]);
        if (!allowed.every((value) => value)) {
          if (mounted) {
            _move(0);
            AppToast.show(context, '自动记账还需要无障碍和悬浮窗权限');
          }
          return;
        }
      }
      if (!mounted) return;
      await context.read<AutoRecordController>().setEnabled(_automatic);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(OnboardingPage.prefsKey, true);
      if (mounted) widget.onComplete();
    } catch (_) {
      if (mounted) AppToast.show(context, '设置未保存，请重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canContinue =
        !_checking && (_step != 0 || !_automatic || (_a11y && _overlay));
    final titles = ['开启自动记账', '让提醒与后台更可靠', '选一套喜欢的图标'];
    return Scaffold(
      appBar: AppBar(
        title: const Text('欢迎使用汇记账'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
              tooltip: '重新检查权限',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh))
        ],
      ),
      body: SafeArea(
          top: false,
          child: Column(children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('第 ${_step + 1} / 3 步',
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, fontSize: 13)),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                          value: (_step + 1) / 3,
                          minHeight: 4,
                          borderRadius: BorderRadius.circular(2)),
                    ])),
            Expanded(
                child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                    children: [
                  Text(titles[_step],
                      style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          height: 1.3)),
                  const SizedBox(height: 10),
                  Text(
                      _step == 0
                          ? '支付后辅助识别金额与商户，再由你确认分类。权限只在你点击下方按钮后申请。'
                          : _step == 1
                              ? '这些设置有助于接收扣款提醒、保持后台采集，也可以稍后到设置中补充。'
                              : '分类和功能图标可以换风格，点选即可预览。以后也能在「设置 → 外观 → 图标包」随时调整。',
                      style: TextStyle(
                          fontSize: 14,
                          height: 1.65,
                          color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 22),
                  if (_step == 0) ...[
                    SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('使用自动记账'),
                        subtitle: const Text('关闭后先手动记账，以后可在设置中开启'),
                        value: _automatic,
                        onChanged: _checking
                            ? null
                            : (v) => setState(() => _automatic = v)),
                    if (_automatic) ...[
                      _permission(
                          Icons.accessibility_new,
                          '无障碍服务',
                          '读取支持的支付页面内容，识别金额和商户。进入系统设置后，找到「汇记账无障碍自动记账」并开启。未开启时无法识别支付页面。',
                          _a11y,
                          AutoRecordService.openAccessibilitySettings),
                      _permission(
                          Icons.picture_in_picture_alt_outlined,
                          '悬浮窗',
                          '在支付完成后展示记账确认框，让你选择分类或跳过。部分手机还需在应用设置中允许「后台弹出界面」。',
                          _overlay,
                          AutoRecordService.openOverlaySettings),
                      _permission(
                          Icons.mark_email_read_outlined,
                          '通知读取 · 建议开启',
                          '读取支付类通知作为补充；页面无法读取时可由通知提供交易线索。这与允许应用发送通知是两项不同设置。',
                          _listener,
                          AutoRecordService.openListenerSettings),
                      Text('页面与通知由本地规则解析。AI 增强默认关闭，启用并配置后，相关文本才会发往你选择的接口。',
                          style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 12,
                              height: 1.6)),
                    ],
                  ],
                  if (_step == 1) ...[
                    _permission(
                        Icons.notifications_outlined,
                        '允许发送通知',
                        '显示订阅扣款提醒和自动记账服务状态。关闭后可能看不到提醒；开启此权限不会授权读取其他应用的通知。',
                        _notifications,
                        AutoRecordService.openNotificationSettings),
                    if (_automatic) ...[
                      _permission(
                          Icons.battery_full_outlined,
                          '电池优化',
                          '允许后台运行可减少服务被省电策略暂停的情况。在系统中选择允许或不限制；具体选项因手机而异。',
                          _battery,
                          AutoRecordService.requestIgnoreBatteryOptimizations),
                      _permission(
                          Icons.restart_alt,
                          '自启动 · 按机型设置',
                          '部分手机需要允许自启动，服务在重启后才更容易恢复。应用无法自动检测此项，请在系统设置中确认。',
                          _autoStartAck,
                          AutoRecordService.openAutoStartSettings,
                          status: _autoStartAck ? '你已确认' : '需手动确认',
                          extra: TextButton(
                              onPressed: _ackAutoStart,
                              child:
                                  Text(_autoStartAck ? '撤销确认' : '我已在系统中开启'))),
                    ],
                    _permission(
                        Icons.folder_open_outlined,
                        '文件访问 · 目录备份时使用',
                        '允许读写内部存储的 /huiji 备份目录。日常记账无需此权限；使用系统文件选择器导入导出时也可按提示操作。',
                        _storage,
                        StoragePermission.request),
                  ],
                  if (_step == 2) ...[
                    const IconPackPicker(),
                    const SizedBox(height: 18),
                    const Text('这里切换的是 App 内分类与功能图标，桌面应用图标保持不变。',
                        style: TextStyle(fontSize: 12, height: 1.6)),
                    const SizedBox(height: 22),
                    Text(_automatic ? '准备好记第一笔了' : '先从手动记账开始',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    const Text('权限和外观都能在设置中再次调整。你的账本数据保存在本机。',
                        style: TextStyle(height: 1.6)),
                  ],
                ])),
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!canContinue && !_checking)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text('开启无障碍和悬浮窗后继续，或关闭「使用自动记账」先手动记录。',
                                style: TextStyle(
                                    fontSize: 12,
                                    height: 1.5,
                                    color: scheme.onSurfaceVariant))),
                      FilledButton(
                          style: FilledButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 16)),
                          onPressed: _saving || !canContinue
                              ? null
                              : () => _step == 2 ? _enter() : _move(_step + 1),
                          child: Text(_saving
                              ? '正在保存…'
                              : _checking
                                  ? '正在检查权限…'
                                  : _step == 2
                                      ? '开始记账'
                                      : '下一步')),
                      if (_step > 0)
                        TextButton(
                            onPressed: _saving ? null : () => _move(_step - 1),
                            child: const Text('上一步')),
                    ])),
          ])),
    );
  }

  Widget _permission(IconData icon, String title, String description,
      bool granted, Future<dynamic> Function() action,
      {String? status, Widget? extra}) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
        key: ValueKey('permission:$title'),
        padding: const EdgeInsets.only(bottom: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16)),
          child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(icon, size: 22, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(title,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 15)))
                    ]),
                    const SizedBox(height: 10),
                    Text(description,
                        style: TextStyle(
                            fontSize: 13,
                            height: 1.6,
                            color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 8),
                    Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                              _checking
                                  ? '检查中…'
                                  : status ?? (granted ? '已开启' : '未开启'),
                              style: TextStyle(
                                  fontSize: 12,
                                  color: granted
                                      ? scheme.primary
                                      : scheme.onSurfaceVariant)),
                          TextButton(
                              onPressed: () => _open(action),
                              child: Text(granted ? '查看设置' : '去设置')),
                          if (extra != null) extra,
                        ]),
                  ])),
        ));
  }
}
