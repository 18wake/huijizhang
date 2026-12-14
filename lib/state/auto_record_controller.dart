import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/repositories/account_book_repository.dart';
import '../ui/common/app_toast.dart';
import '../data/repositories/transaction_repository.dart';
import '../data/services/auto_record_service.dart';

/// 自动记账状态控制器：总开关、通知授权状态、手动/自动同步。
///
/// 自动同步两条路径（问题4，无须手动「立即同步」）：
/// 1. Kotlin 捕获通知入队后经 MethodChannel 实时回调 → syncNow；
/// 2. App 回前台（WidgetsBindingObserver resumed）→ syncNow。
class AutoRecordController extends ChangeNotifier with WidgetsBindingObserver {
  AutoRecordController(this._transactions, this._books,
      {Future<void> Function()? syncOverlayCategories})
      : _syncOverlayCategories = syncOverlayCategories {
    _enabled = true;
    AutoRecordService.onNotificationCaptured = _handleCaptured;
    AutoRecordService.onClassified = () async => afterSync?.call();
    WidgetsBinding.instance.addObserver(this);
    _load();
    unawaited(_handleCaptured());
    // 打开 App 自动修复（问题②）：失联自动重绑，成功 toast 报喜
    autoHeal();
  }

  final TransactionRepository _transactions;
  final AccountBookRepository _books;
  final Future<void> Function()? _syncOverlayCategories;

  /// 同步后回调（如刷新首页账单列表），由 App 装配层注入。
  Future<void> Function()? afterSync;

  bool _enabled = true;
  bool _listenerEnabled = false;
  bool _serviceConnected = false;
  bool _overlayEnabled = false;
  bool _a11yEnabled = false;
  bool _a11yConnected = false;
  bool _busy = false;
  bool _syncAgain = false;
  int _lastSyncCount = 0;
  DateTime? _lastSyncAt;

  /// 自动记账总开关。
  bool get enabled => _enabled;

  /// 通知读取权限是否已授予。
  bool get listenerEnabled => _listenerEnabled;

  /// 监听服务是否处于「最近连接过」的健康状态。
  /// 已授权但未连接 = 覆盖安装 / 系统回收后服务失联，可用 [repairService] 修复。
  bool get serviceConnected => _serviceConnected;

  /// 悬浮窗权限是否已授予（选分类 / 重复确认弹窗需要）。
  bool get overlayEnabled => _overlayEnabled;

  /// 无障碍服务是否已在系统设置中开启。
  bool get a11yEnabled => _a11yEnabled;

  /// 无障碍服务是否已连接运行（捕获微信/支付宝支付完成页）。
  bool get a11yConnected => _a11yConnected;

  /// 是否正在同步。
  bool get busy => _busy;

  /// 上次同步入账笔数。
  int get lastSyncCount => _lastSyncCount;

  /// 上次同步时间。
  DateTime? get lastSyncAt => _lastSyncAt;

  Future<void> _load() async {
    _enabled = await AutoRecordService.isEnabled();
    _listenerEnabled = await AutoRecordService.isListenerEnabled();
    _serviceConnected = await AutoRecordService.isServiceConnected();
    _overlayEnabled = await AutoRecordService.isOverlayEnabled();
    _a11yEnabled = await AutoRecordService.isAccessibilityEnabled();
    _a11yConnected = await AutoRecordService.isAccessibilityConnected();
    notifyListeners();
  }

  /// Kotlin 捕获回调：实时落库 + 刷新首页。
  Future<void> _handleCaptured() async {
    await syncNow();
    // 待确认交易没有入账，也需要刷新首页以展示确认入口。
    await afterSync?.call();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App 回前台自动同步（含上次退出后暂存的通知）。
    if (state == AppLifecycleState.resumed) {
      _handleCaptured();
      // 回到前台也顺手自愈（覆盖安装 / 系统回收后回来的场景）
      autoHeal();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AutoRecordService.onNotificationCaptured = null;
    AutoRecordService.onClassified = null;
    super.dispose();
  }

  /// 刷新通知授权状态（从系统设置返回后调用）。
  Future<void> refreshListenerStatus() async {
    _listenerEnabled = await AutoRecordService.isListenerEnabled();
    _serviceConnected = await AutoRecordService.isServiceConnected();
    _overlayEnabled = await AutoRecordService.isOverlayEnabled();
    _a11yEnabled = await AutoRecordService.isAccessibilityEnabled();
    _a11yConnected = await AutoRecordService.isAccessibilityConnected();
    notifyListeners();
    // 已授权但服务尚未连上（刚开启 / 系统正在拉起）：后台轮询自愈，
    // 状态翻转立即刷新 UI——修复「无障碍状态确认不及时」。
    unawaited(_ensureA11yWatch());
  }

  bool _a11yWatching = false;

  /// 无障碍状态后台轮询：已授权但未连接时每 700ms 复查，最多约 10 秒。
  Future<void> _ensureA11yWatch() async {
    if (_a11yWatching || !_a11yEnabled || _a11yConnected) {
      return;
    }
    _a11yWatching = true;
    try {
      for (var i = 0; i < 15; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        try {
          final enabled = await AutoRecordService.isAccessibilityEnabled();
          final connected = await AutoRecordService.isAccessibilityConnected();
          if (enabled != _a11yEnabled || connected != _a11yConnected) {
            _a11yEnabled = enabled;
            _a11yConnected = connected;
            notifyListeners();
          }
          if (!enabled || connected) {
            return;
          }
        } catch (_) {
          // 通道异常按未连接继续等
        }
      }
    } finally {
      _a11yWatching = false;
    }
  }

  /// 跳转系统「无障碍」设置页（开启「汇记账无障碍自动记账」）。
  /// 返回后轮询等待服务连接：刚开启时 onServiceConnected 异步触发，
  /// 立即读状态会误判未连接（感叹号），给几秒缓冲翻转成绿色。
  Future<void> openAccessibilitySettings() async {
    await AutoRecordService.openAccessibilitySettings();
    await refreshListenerStatus();
    if (a11yEnabled && !a11yConnected) {
      await waitForA11yConnection();
    }
  }

  /// 轮询等待无障碍服务真正连上（状态位翻绿），约 [attempts] × 500ms。
  Future<bool> waitForA11yConnection({
    int attempts = 10,
    Duration interval = const Duration(milliseconds: 500),
  }) async {
    for (var i = 0; i < attempts; i++) {
      await Future<void>.delayed(interval);
      try {
        if (await AutoRecordService.isAccessibilityConnected()) {
          await refreshListenerStatus();
          return true;
        }
      } catch (_) {
        // 通道异常按未连接继续等
      }
    }
    await refreshListenerStatus();
    return false;
  }

  /// 诊断日志（0.5.2）：捕获/过滤/弹窗/入账全链路日志，便于排查漏记与弹窗问题。
  Future<String> loadDiagLog() => AutoRecordService.getDiagLog();

  /// 清空诊断日志。
  Future<void> clearDiagLog() => AutoRecordService.clearDiagLog();

  /// 修复服务（问题②重构）：**立即修复 + 真验证 + toast 反馈**。
  ///
  /// 流程：未授权 → toast 后转系统设置；已健康 → toast「无需修复」；
  /// 否则请求系统重新绑定并**轮询状态位**，翻绿才算修复成功——不再
  /// 「点了修复没反应」，每一步都有 toast 告知结果。
  Future<String> repairService() async {
    final enabled = await AutoRecordService.isListenerEnabled();
    if (!enabled) {
      AppToast.showRoot('未开启通知读取权限，即将打开系统设置');
      await AutoRecordService.openListenerSettings();
      await refreshListenerStatus();
      return 'unauthorized';
    }
    final before = await AutoRecordService.isServiceConnected();
    if (before) {
      await refreshListenerStatus();
      AppToast.showRoot('服务运行正常，无需修复');
      return 'healthy';
    }
    AppToast.showRoot('正在修复自动记账服务…');
    await AutoRecordService.logEvent('修复开始（手动触发）');
    await AutoRecordService.rebindListener();
    final ok = await waitForConnection();
    await refreshListenerStatus();
    if (ok) {
      AppToast.showRoot('修复成功 ✓ 自动记账服务已恢复');
      await AutoRecordService.logEvent('修复成功（手动触发）');
      return 'fixed';
    }
    AppToast.showRoot('自动修复未成功，请在系统设置中关闭再打开「汇记账自动记账」');
    await AutoRecordService.logEvent('修复失败（手动触发），转系统设置');
    await AutoRecordService.openListenerSettings();
    return 'failed';
  }

  /// 轮询等待服务真正连上（状态位翻绿），约 [attempts] × 500ms。
  Future<bool> waitForConnection({
    int attempts = 12,
    Duration interval = const Duration(milliseconds: 500),
  }) async {
    for (var i = 0; i < attempts; i++) {
      await Future<void>.delayed(interval);
      try {
        if (await AutoRecordService.isServiceConnected()) return true;
      } catch (_) {
        // 通道异常按未连接继续等
      }
    }
    return false;
  }

  bool _healing = false;

  /// 无障碍自检：已授权但服务未连接时给出明确引导，并留诊断日志。
  /// 安全边界：只诊断与提示，不修改系统设置、不绕过用户授权。
  Future<void> _healAccessibility() async {
    try {
      final diag = await AutoRecordService.getAccessibilityDiagnostics();
      if (diag['stale'] != true) return;
      final suggestion = diag['suggestion']?.toString() ?? '';
      final message = suggestion.isEmpty ? '无障碍服务未连接，请关闭后重新开启' : suggestion;
      AppToast.showRoot(message);
      await AutoRecordService.logEvent('无障碍掉线自检：$message');
    } catch (_) {
      // 自愈不能影响 App 启动
    }
  }

  /// 打开 App 自动修复（问题②）：服务失联时自动请求重绑，
  /// 修复成功 toast 报喜；失败每会话最多提示一次。
  Future<void> autoHeal() async {
    if (_healing) return;
    _healing = true;
    try {
      // 无障碍掉线自检（只读诊断 + 引导，不写系统 Secure Settings、
      // 不尝试强开无障碍）：已授权但服务失联时给出明确提示。
      await _healAccessibility();
      final enabled = await AutoRecordService.isListenerEnabled();
      if (!enabled) return;
      if (await AutoRecordService.isServiceConnected()) return;
      await AutoRecordService.logEvent('打开 App：服务失联，自动修复中');
      await AutoRecordService.rebindListener();
      final ok = await waitForConnection();
      await refreshListenerStatus();
      if (ok) {
        AppToast.showRoot('自动修复成功 ✓ 自动记账服务已恢复');
        await AutoRecordService.logEvent('自动修复成功（打开 App）');
      } else {
        AppToast.showRoot('自动记账服务未连接，可在设置里点「修复」');
        await AutoRecordService.logEvent('自动修复失败（打开 App）');
      }
    } catch (_) {
      // 自愈绝不能影响 App 启动
    } finally {
      _healing = false;
    }
  }

  /// 跳转系统「悬浮窗权限」设置页。
  Future<void> openOverlaySettings() => AutoRecordService.openOverlaySettings();

  /// 切换总开关；关闭时丢弃暂存通知。
  Future<void> setEnabled(bool value) async {
    await AutoRecordService.logEvent('控制器：setEnabled($value) 进入');
    _enabled = value;
    notifyListeners();
    await AutoRecordService.logEvent(
      '控制器：notifyListeners 已发（enabled=$_enabled）',
    );
    await AutoRecordService.setEnabled(value);
    await AutoRecordService.logEvent(
      '控制器：prefs 写入完成，回读=${await AutoRecordService.isEnabled()}',
    );
    if (!value) {
      await AutoRecordService.clearPending();
    }
  }

  /// 跳转系统「通知读取权限」设置页。
  Future<void> openListenerSettings() =>
      AutoRecordService.openListenerSettings();

  /// 手动同步暂存通知，返回本次入账笔数。
  Future<int> syncNow() async {
    if (_busy) {
      _syncAgain = true;
      return 0;
    }
    _busy = true;
    notifyListeners();
    try {
      var count = 0;
      do {
        _syncAgain = false;
        await _syncOverlayCategories?.call();
        count += await AutoRecordService.processPending(
            transactions: _transactions, books: _books);
      } while (_syncAgain);
      _lastSyncCount = count;
      _lastSyncAt = DateTime.now();
      return count;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
