import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/constants/categories.dart';
import '../../core/utils/formatters.dart';
import '../models/transaction.dart';

/// 本地备份服务：把账单导出为 CSV 文件到应用文档目录。
///
/// 不联网、不上传、不接入任何分享 SDK —— 文件留在本机，由用户自行保管。
class BackupService {
  BackupService._();

  /// 导出账单为 `qianji_YYYYMMDD.csv`，返回生成的文件。
  static Future<File> exportTransactions(List<Transaction> rows) async {
    final dir = await getApplicationDocumentsDirectory();
    final file =
        File(p.join(dir.path, 'qianji_${Fmt.ymd(DateTime.now())}.csv'));
    final buffer = StringBuffer()
      ..writeln('ID,金额,类型,分类图标,分类,备注,时间,账本ID,报销状态,是否分期,期次,来源平台');
    for (final tx in rows) {
      buffer.writeln(<String>[
        _csv(tx.id),
        _csv(tx.amount.toStringAsFixed(2)),
        _csv(TxType.labels[tx.type]),
        _csv(tx.categoryIcon),
        _csv(tx.categoryName),
        _csv(tx.note),
        _csv(Fmt.ymdhm(tx.billTime)),
        _csv(tx.accountBookId),
        _csv(_reimburse(tx.reimburseStatus)),
        _csv(tx.isInstallment ? '是' : '否'),
        _csv(tx.installmentNo),
        _csv(tx.displaySourcePlatform),
      ].join(','));
    }
    await file.writeAsString(buffer.toString(), flush: true);
    return file;
  }

  /// 备份目录：内部存储 /huiji（需要「所有文件访问」权限）。
  static Directory get backupDir => Directory('/storage/emulated/0/huiji');

  /// 确保备份目录存在（导入/导出前调用，用户可直接把文件放进来）。
  static Future<Directory> ensureHuijiDir() async {
    final dir = backupDir;
    if (!await dir.exists()) {
      try {
        await dir.create(recursive: true);
      } catch (_) {}
    }
    return dir;
  }

  /// 备份文件名：汇记账备份_YYYY-MM-dd_HH_mm.csv。
  static String backupFileName() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '汇记账备份_${now.year}-${two(now.month)}-${two(now.day)}'
        '_${two(now.hour)}${two(now.minute)}.csv';
  }

  /// 构建备份 CSV 内容（含钱包列）。
  /// 导出目标无关：写 /huiji、系统保存选择器（exportBackupFile 通道）共用。
  static String buildBackupCsv(List<Transaction> rows) {
    final buffer = StringBuffer()
      ..writeln('ID,金额,类型,分类图标,分类,备注,时间,账本ID,报销状态,是否分期,期次,钱包,来源平台');
    for (final tx in rows) {
      buffer.writeln(<String>[
        _csv(tx.id),
        _csv(tx.amount.toStringAsFixed(2)),
        _csv(TxType.labels[tx.type]),
        _csv(tx.categoryIcon),
        _csv(tx.categoryName),
        _csv(tx.note),
        _csv(Fmt.ymdhm(tx.billTime)),
        _csv(tx.accountBookId),
        _csv(_reimburse(tx.reimburseStatus)),
        _csv(tx.isInstallment ? '是' : '否'),
        _csv(tx.installmentNo),
        _csv(tx.wallet),
        _csv(tx.displaySourcePlatform),
      ].join(','));
    }
    return buffer.toString();
  }

  /// 导出备份到 /huiji/汇记账备份_YYYY-MM-dd_HH_mm.csv（含钱包列）。
  static Future<File> exportToHuiji(List<Transaction> rows) async {
    final dir = backupDir;
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File(p.join(dir.path, backupFileName()));
    await file.writeAsString(buildBackupCsv(rows), flush: true);
    return file;
  }

  /// 列出 /huiji 下的备份 CSV（新 → 旧）。
  static Future<List<File>> listHuijiBackups() async {
    final dir = backupDir;
    if (!await dir.exists()) return const <File>[];
    // 识别 CSV / 文本 / Excel 三类备份文件，用户放进来就能被发现
    const exts = <String>['.csv', '.txt', '.xlsx'];
    final files = await dir
        .list()
        .where((e) =>
            e is File && exts.any((x) => e.path.toLowerCase().endsWith(x)))
        .cast<File>()
        .toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }

  /// 解析备份 CSV（兼容旧版无「钱包」列），返回可入库账单（新 id 由数据库分配）。
  static List<Transaction> parseBackupCsv(String text) {
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return const <Transaction>[];
    final header = _splitRow(lines.first);
    int col(String name) => header.indexOf(name);
    final iAmount = col('金额');
    if (iAmount < 0) return const <Transaction>[];
    final iType = col('类型');
    final iIcon = col('分类图标');
    final iName = col('分类');
    final iNote = col('备注');
    final iTime = col('时间');
    final iBook = col('账本ID');
    final iReim = col('报销状态');
    final iInst = col('是否分期');
    final iNo = col('期次');
    final iWallet = col('钱包');
    final iSource = col('来源平台');
    final rows = <Transaction>[];
    for (var i = 1; i < lines.length; i++) {
      final cells = _splitRow(lines[i]);
      String at(int idx) => idx >= 0 && idx < cells.length ? cells[idx] : '';
      final amount = double.tryParse(at(iAmount).replaceAll(',', ''));
      final time = DateTime.tryParse(at(iTime));
      if (amount == null || time == null) continue;
      final typeText = at(iType);
      // TxType.labels 按下标对应 type 值：['支出','收入','转账']。
      final labelIdx = TxType.labels.indexOf(typeText);
      final type = labelIdx >= 0 ? labelIdx : TxType.expense;
      rows.add(Transaction(
        amount: amount,
        type: type,
        categoryIcon: at(iIcon),
        categoryName: at(iName).isEmpty ? '其他' : at(iName),
        note: at(iNote).isEmpty ? null : at(iNote),
        billTime: time,
        accountBookId: int.tryParse(at(iBook)) ?? 1,
        wallet: iWallet >= 0 ? at(iWallet) : '',
        sourcePlatform: at(iSource),
        reimburseStatus: at(iReim) == '可报销' ? 1 : (at(iReim) == '已报销' ? 2 : 0),
        isInstallment: at(iInst) == '是',
        installmentNo: at(iNo).isEmpty ? null : at(iNo),
      ));
    }
    return rows;
  }

  /// 引号感知 CSV 行切分（"" 表示引号转义）。
  static List<String> _splitRow(String line) {
    final out = <String>[];
    final buf = StringBuffer();
    var inQuote = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (inQuote) {
        if (ch == '"') {
          if (i + 1 < line.length && line[i + 1] == '"') {
            buf.write('"');
            i++;
          } else {
            inQuote = false;
          }
        } else {
          buf.write(ch);
        }
      } else if (ch == '"') {
        inQuote = true;
      } else if (ch == ',') {
        out.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    out.add(buf.toString());
    return out;
  }

  static String _reimburse(int status) {
    switch (status) {
      case 1:
        return '可报销';
      case 2:
        return '已报销';
      default:
        return '不可报销';
    }
  }

  /// CSV 单元格转义：整体加引号，内部引号翻倍。
  static String _csv(Object? value) {
    final text = value?.toString() ?? '';
    return '"${text.replaceAll('"', '""')}"';
  }
}
