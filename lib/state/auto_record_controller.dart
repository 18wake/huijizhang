import 'package:flutter/foundation.dart';

import '../data/repositories/account_book_repository.dart';
import '../data/repositories/transaction_repository.dart';
import '../data/services/auto_record_service.dart';

/// 自动记账状态控制器：总开关、通知授权状态、手动同步。
class AutoRecordController extends ChangeNotifier {
  AutoRecordController(this._transactions, this._books) {
    _enabled = true;
    _load();
  }

  final TransactionRepository _transactions;
  final AccountBookRepository _books;

  bool _enabled = true;
  bool _listenerEnabled = false;
  bool _busy = false;
  int _lastSyncCount = 0;
  DateTime? _lastSyncAt;

  /// 自动记账总开关。
  bool get enabled => _enabled;

  /// 通知读取权限是否已授予。
  bool get listenerEnabled => _listenerEnabled;

  /// 是否正在同步。
  bool get busy => _busy;

  /// 上次同步入账笔数。
  int get lastSyncCount => _lastSyncCount;

  /// 上次同步时间。
  DateTime? get lastSyncAt => _lastSyncAt;

  Future<void> _load() async {
    _enabled = await AutoRecordService.isEnabled();
    _listenerEnabled = await AutoRecordService.isListenerEnabled();
    notifyListeners();
  }

  /// 刷新通知授权状态（从系统设置返回后调用）。
  Future<void> refreshListenerStatus() async {
    _listenerEnabled = await AutoRecordService.isListenerEnabled();
    notifyListeners();
  }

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
