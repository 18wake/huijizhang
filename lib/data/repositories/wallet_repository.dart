import 'package:flutter/services.dart' show MethodChannel;
import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;

import '../db/database_helper.dart';
import '../models/wallet.dart';

/// 钱包仓储：钱包增删改查 + 账单归属 + 统计 + 原生弹窗镜像同步。
///
/// 钱包以「名字」为账单外键（transactions.wallet），改名同步更新账单，
/// 删除钱包后账单落回「未指定」（wallet = ''）。
class WalletRepository {
  WalletRepository._();

  static final WalletRepository instance = WalletRepository._();

  /// 与 Kotlin 侧 AutoRecordOverlay 共用的通道（读取 filesDir/wallets.json 镜像）。
  static const MethodChannel _channel =
      MethodChannel('com.huijizhang.huiwanji/auto_record');

  static const String wechatWallet = '微信钱包';
  static const String alipayWallet = '支付宝钱包';

  Future<List<Wallet>> list() async {
    final db = await DatabaseHelper.instance.database;
    final rows =
        await db.query('wallets', orderBy: 'sort_order ASC, id ASC');
    return rows.map(Wallet.fromMap).toList();
  }

  /// 新建钱包（重名返回已有）。[kind]：wechat / alipay / custom。
  Future<Wallet> create(String name,
      {String kind = Wallet.kindCustom,
      String icon = '',
      double balance = 0}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('钱包名不能为空');
    }
    final db = await DatabaseHelper.instance.database;
    final existing =
        await db.query('wallets', where: 'name = ?', whereArgs: [trimmed]);
    if (existing.isNotEmpty) {
      return Wallet.fromMap(existing.first);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = await db.insert('wallets', <String, Object?>{
      'name': trimmed,
      'kind': kind,
      'icon': icon,
      'balance': balance,
      'sort_order': now % 100000,
      'created_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await syncMirror();
    return Wallet(
        id: id, name: trimmed, kind: kind, icon: icon, balance: balance);
  }

  /// 编辑钱包：改名 / 图标 / 余额（改名同步更新账单）。
  Future<void> updateWallet(String oldName,
      {String? name, String? icon, double? balance}) async {
    final db = await DatabaseHelper.instance.database;
    final trimmed = name?.trim();
    await db.transaction((txn) async {
      final updates = <String, Object?>{};
      if (trimmed != null && trimmed.isNotEmpty && trimmed != oldName) {
        updates['name'] = trimmed;
        await txn.rawUpdate(
            'UPDATE transactions SET wallet = ? WHERE wallet = ?',
            [trimmed, oldName]);
      }
      if (icon != null) updates['icon'] = icon;
      if (balance != null) updates['balance'] = balance;
      if (updates.isNotEmpty) {
        await txn.update('wallets', updates,
            where: 'name = ?', whereArgs: [oldName]);
      }
    });
    await syncMirror();
  }

  /// 所有钱包余额合计（流动资产）。
  Future<double> totalBalance() async {
    final wallets = await list();
    var total = 0.0;
    for (final w in wallets) {
      total += w.balance;
    }
    return total;
  }

  /// 改名：钱包与已归属账单一起改。
  Future<void> rename(String oldName, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty || trimmed == oldName) return;
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      await txn.update('wallets', <String, Object?>{'name': trimmed},
          where: 'name = ?', whereArgs: [oldName]);
      await txn.rawUpdate(
          'UPDATE transactions SET wallet = ? WHERE wallet = ?',
          [trimmed, oldName]);
    });
    await syncMirror();
  }

  /// 删除钱包：归属账单落回「未指定」。
  Future<void> remove(String name) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      await txn.delete('wallets', where: 'name = ?', whereArgs: [name]);
      await txn.rawUpdate(
          "UPDATE transactions SET wallet = '' WHERE wallet = ?", [name]);
    });
    await syncMirror();
  }

  /// 各钱包收入 / 支出 / 净资产（收入 - 支出累计）。
  Future<Map<String, WalletStats>> stats() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery('''
      SELECT wallet, type, SUM(amount) AS total
      FROM transactions
      WHERE deleted_at IS NULL
      GROUP BY wallet, type
    ''');
    final result = <String, WalletStats>{};
    for (final row in rows) {
      final key = row['wallet'] as String? ?? '';
      final type = row['type'] as int? ?? 0;
      final total = (row['total'] as num?)?.toDouble() ?? 0;
      final cur = result[key] ?? const WalletStats();
      result[key] = type == 1
          ? WalletStats(income: cur.income + total, expense: cur.expense)
          : WalletStats(income: cur.income, expense: cur.expense + total);
    }
    return result;
  }

  /// 把钱包清单写成原生镜像（filesDir/wallets.json），Kotlin 悬浮窗据此显示选项。
  Future<void> syncMirror() async {
    try {
      final wallets = await list();
      final json = wallets
          .map((w) => '{"name":"${w.name}","kind":"${w.kind}"}')
          .join(',');
      await _channel.invokeMethod('syncWallets', <String, Object?>{
        'json': '[$json]',
      });
    } catch (_) {
      // 镜像失败不影响记账（弹窗端有内置兜底选项）
    }
  }

  /// 按卡尾号匹配用户自建钱包（钱包名中含该 4 位尾号）。
  /// 无数据库或找不到时返回空串，绝不影响记账主流程。
  static Future<String> matchByTailDigits(String tail) async {
    if (tail.isEmpty) return '';
    try {
      final wallets = await instance.list();
      for (final w in wallets) {
        if (w.name.contains(tail)) return w.name;
      }
    } catch (_) {
      // 测试环境 / 数据库未就绪
    }
    return '';
  }

  /// 根据支付来源猜默认钱包（微信 / 支付宝）。
  static String guessWallet(String source) {
    final s = source.toLowerCase();
    if (s.contains('支付宝') || s.contains('alipay')) return alipayWallet;
    if (s.contains('微信') ||
        s.contains('wechat') ||
        s.contains('weixin') ||
        s.contains('qq')) {
      return wechatWallet;
    }
    return '';
  }
}

/// 钱包统计：累计收入 / 支出，净资产 = 收入 - 支出。
class WalletStats {
  const WalletStats({this.income = 0, this.expense = 0});

  final double income;
  final double expense;

  double get net => income - expense;

  /// 是否有实际流水（用于资产页判断「未指定钱包」行要不要显示）。
  bool get hasData => income != 0 || expense != 0;
}
