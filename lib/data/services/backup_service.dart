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
    final file = File(p.join(dir.path, 'qianji_${Fmt.ymd(DateTime.now())}.csv'));
    final buffer = StringBuffer()
      ..writeln('ID,金额,类型,分类图标,分类,备注,时间,账本ID,报销状态,是否分期,期次');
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
      ].join(','));
    }
    await file.writeAsString(buffer.toString(), flush: true);
    return file;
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
