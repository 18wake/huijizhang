import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/services/backup_service.dart';

void main() {
  Transaction bill({String source = '', String? note, String wallet = ''}) =>
      Transaction(
          amount: 10,
          type: 0,
          categoryIcon: 'shopping',
          categoryName: '购物',
          billTime: DateTime(2026, 11, 30),
          accountBookId: 1,
          sourcePlatform: source,
          note: note,
          wallet: wallet);

  test('来源单独保存且与钱包独立', () {
    final restored =
        Transaction.fromMap(bill(source: '美团', wallet: '微信钱包').toMap());
    expect(restored.displaySourcePlatform, '美团');
    expect(restored.wallet, '微信钱包');
  });
  test('历史已知前缀可显示平台，备注全文不会成为来源', () {
    expect(bill(note: '微信支付·超市').displaySourcePlatform, '微信支付');
    expect(bill(note: '今天用微信买东西').displaySourcePlatform, isEmpty);
    expect(bill(wallet: '支付宝钱包').displaySourcePlatform, isEmpty);
  });
  test('编辑历史备注后仍保留来源', () {
    final edited = bill(note: '支付宝·超市').copyWith(note: '日用品');
    expect(edited.displaySourcePlatform, '支付宝');
  });
  test('新备份导入保留来源平台', () {
    final csv = BackupService.buildBackupCsv([bill(source: '京东')]);
    final rows = BackupService.parseBackupCsv(csv);
    expect(rows.single.sourcePlatform, '京东');
  });
}
