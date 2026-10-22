import '../db/database_helper.dart';
import '../models/user_asset.dart';

/// 用户资产仓储：名称 / 价值 / 购买年月 / 备注 的增删改查 + 价值合计。
class AssetRepository {
  AssetRepository._();

  static final AssetRepository instance = AssetRepository._();

  Future<List<UserAsset>> list() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query('assets', orderBy: 'created_at DESC, id DESC');
    return rows.map(UserAsset.fromMap).toList();
  }

  Future<UserAsset> create(UserAsset asset) async {
    final db = await DatabaseHelper.instance.database;
    final id = await db.insert('assets', asset.toMap());
    return UserAsset(
      id: id,
      name: asset.name,
      value: asset.value,
      purchaseTime: asset.purchaseTime,
      note: asset.note,
      icon: asset.icon,
      createdAt: asset.createdAt,
    );
  }

  Future<void> update(UserAsset asset) async {
    if (asset.id == null) return;
    final db = await DatabaseHelper.instance.database;
    await db.update('assets', asset.toMap(),
        where: 'id = ?', whereArgs: [asset.id]);
  }

  Future<void> remove(int id) async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('assets', where: 'id = ?', whereArgs: [id]);
  }

  /// 资产价值合计（总资产中的「用户资产」部分）。
  Future<double> totalValue() async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery('SELECT SUM(value) AS total FROM assets');
    return (rows.first['total'] as num?)?.toDouble() ?? 0;
  }
}
