import 'package:flutter/foundation.dart';

import '../data/models/account_book.dart';
import '../data/repositories/account_book_repository.dart';

/// ★ 账本业务逻辑（我的账本）：账本列表、当前账本、切换与增删改。
///
/// 「当前账本」= 默认账本（`is_default = 1`）：记一笔写入它、主页按它过滤、
/// 抽屉显示它的名字。切换账本即切换默认账本，三处永远一致。
class BooksController extends ChangeNotifier {
  BooksController(this._repository);

  final AccountBookRepository _repository;

  List<AccountBook> _books = const <AccountBook>[];
  int? _currentBookId;
  bool _loading = true;

  List<AccountBook> get books => _books;
  bool get isLoading => _loading;
  int? get currentBookId => _currentBookId;

  /// 当前账本名（无账本时兜底显示）。
  String get currentBookName {
    for (final book in _books) {
      if (book.id == _currentBookId) {
        return book.name;
      }
    }
    return '未选择账本';
  }

  /// 启动时 / 变更后重载账本列表与当前账本。
  Future<void> load() async {
    _loading = true;
    notifyListeners();
    _books = await _repository.all();
    final current = await _repository.current();
    _currentBookId = current?.id;
    _loading = false;
    notifyListeners();
  }

  /// 切换当前账本（设为默认账本）。
  Future<void> select(AccountBook book) async {
    final id = book.id;
    if (id == null) {
      return;
    }
    await _repository.setDefault(id);
    _currentBookId = id;
    await load();
  }

  /// 新建账本，返回新账本。
  Future<AccountBook> create(String name) async {
    final book = AccountBook(name: name.trim());
    final id = await _repository.insert(book);
    await load();
    return _books.firstWhere((b) => b.id == id, orElse: () => book);
  }

  Future<void> rename(AccountBook book, String name) async {
    final id = book.id;
    if (id == null) {
      return;
    }
    await _repository.rename(id, name.trim());
    await load();
  }

  Future<void> setArchived(AccountBook book, bool archived) async {
    final id = book.id;
    if (id == null) {
      return;
    }
    await _repository.archive(id, archived);
    await load();
  }

  /// 删除账本（软删除）。若删的是当前账本，自动切到剩余的第一个账本。
  Future<void> remove(AccountBook book) async {
    final id = book.id;
    if (id == null) {
      return;
    }
    await _repository.softDelete(id);
    if (_currentBookId == id) {
      final remaining = await _repository.all();
      if (remaining.isNotEmpty) {
        await _repository.setDefault(remaining.first.id!);
      }
    }
    await load();
  }
}
