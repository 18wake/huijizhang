import 'package:flutter/widgets.dart';

import '../data/repositories/account_book_repository.dart';
import '../data/repositories/transaction_repository.dart';
import '../data/services/auto_record_service.dart';

/// 自动记账状态控制器：总开关、通知授权状态、手动/自动同步。
///
/// 自动同步两条路径（问题4，无须手动「立即同步」）：
/// 1. Kotlin 捕获通知入队后经 MethodChannel 实时回调 → syncNow；
/// 2. App 回前台（WidgetsBindingObserver resumed）→ syncNow。
class AutoRecordController extends ChangeNotifier with WidgetsBindingObserver {
  AutoRecordController(this._transactions, this._books) {
    _enabled = true;
    AutoRecordService.onNotificationCaptured = _handleCaptured;
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  final TransactionRepository _transactions;
  final AccountBookRepository _books;

  /// 同步后回调（如刷新首页账单列表），由 App 装配层注入。
  Future<void> Function()? afterSync;

  bool _enabled = true;
  bool _listenerEnabled = false;
  bool _serviceConnected = false;
  bool _overlayEnabled = false;
  bool _busy = false;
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
    notifyListeners();
  }

  /// Kotlin 捕获回调：实时落库 + 刷新首页。
  Future<void> _handleCaptured() async {
    final count = await syncNow();
    if (count > 0) {
      await afterSync?.call();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App 回前台自动同步（含上次退出后暂存的通知）。
    if (state == AppLifecycleState.resumed) {
      _handleCaptured();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AutoRecordService.onNotificationCaptured = null;
    super.dispose();
  }

  /// 刷新通知授权状态（从系统设置返回后调用）。
  Future<void> refreshListenerStatus() async {
    _listenerEnabled = await AutoRecordService.isListenerEnabled();
    _serviceConnected = await AutoRecordService.isServiceConnected();
    _overlayEnabled = await AutoRecordService.isOverlayEnabled();
    notifyListeners();
  }

  /// 诊断日志（0.5.2）：捕获/过滤/弹窗/入账全链路日志，便于排查漏记与弹窗问题。
  Future<String> loadDiagLog() => AutoRecordService.getDiagLog();

  /// 清空诊断日志。
  Future<void> clearDiagLog() => AutoRecordService.clearDiagLog();

  /// 修复服务（0.5.1）：请求系统重新绑定监听服务并刷新状态，
  /// 用于覆盖安装后「已授权但收不到支付通知、常驻通知消失」的场景。
  Future<bool> repairService() async {
    final ok = await AutoRecordService.rebindListener();
    await refreshListenerStatus();
    return ok;
  }

  /// 跳转系统「悬浮窗权限」设置页。
  Future<void> openOverlaySettings() => AutoRecordService.openOverlaySettings();

  /// 切换总开关；关闭时丢弃暂存通知。
  Future<void> setEnabled(bool value) async {
    _enabled = value;
    notifyListeners();
    await AutoRecordService.setEnabled(value);
    if (!value) {
      await AutoRecordService.clearPending();
    }
  }

  /// 跳转系统「通知读取权限」设置页。
  Future<void> openListenerSettings() => AutoRecordService.openListenerSettings();

  /// 手动同步暂存通知，返回本次入账笔数。
  Future<int> syncNow() async {
    if (_busy) return 0;
    _busy = true;
    notifyListeners();
    try {
      final count = await AutoRecordService.processPending(
        transactions: _transactions,
        books: _books,
      );
      _lastSyncCount = count;
      _lastSyncAt = DateTime.now();
      return count;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
