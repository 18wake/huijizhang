import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/services/csv_import_service.dart';

void main() {
  group('CsvImportService.parse 通用格式', () {
    test('标准表头：时间/金额/收支/分类/备注', () {
      const text = '时间,分类,金额,类型,备注\n'
          '2026-10-19 12:30:00,餐饮,¥30.50,支出,午饭\n'
          '2026-10-18 09:00,工资,8000,收入,十月工资\n';
      final r = CsvImportService.parse(text);
      expect(r.totalRows, 2);
      expect(r.entries.length, 2);
      final a = r.entries[0];
      expect(a.amount, 30.5);
      expect(a.type, TxType.expense);
      expect(a.categoryKey, 'restaurant');
      expect(a.note, '午饭');
      expect(a.billTime, DateTime(2026, 10, 19, 12, 30));
      expect(r.entries[1].type, TxType.income);
      expect(r.entries[1].categoryKey, 'salary');
    });

    test('随手记风格：交易时间/交易分类/交易金额/收/支', () {
      const text = '交易时间,交易分类,交易金额,收/支,商品说明\n'
          '2026/10/19 20:15,交通,"1,234.56",支出,打车\n';
      final r = CsvImportService.parse(text);
      expect(r.entries.single.amount, 1234.56);
      expect(r.entries.single.type, TxType.expense);
      expect(r.entries.single.categoryKey, 'bus');
    });

    test('分号分隔 + 引号转义 + 括号负数', () {
      const text = '日期;类型;金额;备注\n'
          '2026年10月19日;支出;(12.00);"备注含;分号与""引号"\n';
      final r = CsvImportService.parse(text);
      expect(r.entries.single.amount, 12.0);
      expect(r.entries.single.type, TxType.expense);
      expect(r.entries.single.note, '备注含;分号与"引号');
    });

    test('无收支列时按金额符号推断方向', () {
      const text = '时间,金额,分类\n'
          '20261019,-20,餐饮\n'
          '20261019,50,红包\n';
      final r = CsvImportService.parse(text);
      expect(r.entries[0].type, TxType.expense);
      expect(r.entries[1].type, TxType.income);
      expect(r.entries[1].categoryKey, 'redpacket');
    });

    test('坏行跳过不中断，原因进 skipped', () {
      const text = '时间,金额\n'
          '2026-10-19,30\n'
          '不是时间,30\n'
          '2026-10-20,不是金额\n';
      final r = CsvImportService.parse(text);
      expect(r.totalRows, 3);
      expect(r.entries.length, 1);
      expect(r.skipped.length, 2);
      expect(r.skipped.first, contains('第 3 行'));
    });

    test('缺时间或金额列抛 FormatException', () {
      expect(
        () => CsvImportService.parse('备注,分类\nxx,yy\n'),
        throwsFormatException,
      );
    });

    test('未识别分类归入「其他」并打 guessed 标记', () {
      const text = '时间,金额,类型,分类\n'
          '2026-10-19 10:00,20,支出,外星人消费\n';
      final r = CsvImportService.parse(text);
      final e = r.entries.single;
      expect(e.categoryKey, 'other_expense');
      expect(e.categoryGuessed, isTrue);
      expect(r.guessedCount, 1);
    });

    test('BOM 与空行被忽略', () {
      const text = '\uFEFF时间,金额\n\n2026-10-19,30\n\n';
      final r = CsvImportService.parse(text);
      expect(r.entries.length, 1);
    });
  });

  group('CsvImportService.parseAmount', () {
    test('货币符号/千分位/全角/括号负数', () {
      expect(CsvImportService.parseAmount('¥1,234.56'), 1234.56);
      expect(CsvImportService.parseAmount('￥800'), 800);
      expect(CsvImportService.parseAmount('(30)'), -30);
      expect(CsvImportService.parseAmount('-12.5'), -12.5);
      expect(CsvImportService.parseAmount('+3 元'), 3);
      expect(CsvImportService.parseAmount('abc'), isNull);
    });
  });

  group('CsvImportService.parseTime', () {
    test('常见写法', () {
      expect(CsvImportService.parseTime('2026-10-19 12:30:45'),
          DateTime(2026, 10, 19, 12, 30, 45));
      expect(CsvImportService.parseTime('2026/10/19 12:30'),
          DateTime(2026, 10, 19, 12, 30));
      expect(CsvImportService.parseTime('2026年10月19日'),
          DateTime(2026, 10, 19));
      expect(CsvImportService.parseTime('20261019'), DateTime(2026, 10, 19));
      expect(CsvImportService.parseTime('乱写'), isNull);
      expect(CsvImportService.parseTime('2026-13-40'), isNull);
    });
  });

  group('CsvImportService.parseType', () {
    test('转账优先、常见中英文词', () {
      expect(CsvImportService.parseType('转账'), TxType.transfer);
      expect(CsvImportService.parseType('收入'), TxType.income);
      expect(CsvImportService.parseType('支出'), TxType.expense);
      expect(CsvImportService.parseType('支'), TxType.expense);
      expect(CsvImportService.parseType('收/支'), TxType.transfer);
      expect(CsvImportService.parseType('REFUND'), TxType.income);
      expect(CsvImportService.parseType(''), isNull);
    });
  });

  group('CsvImportService.resolveCategory', () {
    test('精确 / 包含（长名优先）/ 兜底', () {
      expect(CsvImportService.resolveCategory(TxType.expense, '餐饮').key,
          'restaurant');
      expect(
          CsvImportService.resolveCategory(TxType.expense, '餐饮美食').key,
          'restaurant');
      expect(CsvImportService.resolveCategory(TxType.income, '工资').key,
          'salary');
      expect(CsvImportService.resolveCategory(TxType.transfer, '还款').key,
          'repay');
      expect(CsvImportService.resolveCategory(TxType.expense, '').key,
          'other_expense');
    });
  });
}
