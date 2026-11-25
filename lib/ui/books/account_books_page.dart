import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/account_book.dart';
import '../../state/books_controller.dart';
import '../../state/home_controller.dart';
import '../common/app_menu.dart';
import '../common/app_toast.dart';
import '../common/hero_kit.dart';
import '../home/widgets/day_group_header.dart' show cardColorOf;

/// ★ 我的账本（二期）：多账本管理——新建 / 重命名 / 归档 / 删除 / 切换。
///
/// 「当前账本」即默认账本：切换后主页与「记一笔」都只针对它。
class AccountBooksPage extends StatelessWidget {
  const AccountBooksPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的账本'),
        backgroundColor: Colors.transparent,
      ),
      body: Consumer<BooksController>(
        builder: (context, books, _) {
          if (books.isLoading && books.books.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            children: <Widget>[
              const SizedBox(height: 14),
              _currentBookHero(context, books),
              const SizedBox(height: 20),
              SectionHeader(
                title: '全部账本',
                count: books.books.length,
                actionLabel: '新建',
                onAction: () => _showNameDialog(context),
              ),
              const SizedBox(height: 10),
              for (final book in books.books) _bookTile(context, books, book),
            ],
          );
        },
      ),
    );
  }

  /// 当前账本 Hero 卡：切换账本后主页与记一笔都跟随它。
  Widget _currentBookHero(BuildContext context, BooksController books) {
    AccountBook? current;
    for (final b in books.books) {
      if (b.id == books.currentBookId) {
        current = b;
        break;
      }
    }
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  '当前账本',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '共 ${books.books.length} 个',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            current?.name ?? '未选择账本',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '主页与「记一笔」都只针对这个账本',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bookTile(BuildContext context, BooksController books, AccountBook book) {
    final isCurrent = book.id == books.currentBookId;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardColorOf(context),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: isCurrent ? null : () => _switchTo(context, books, book),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              children: <Widget>[
                IconTile(
                  child: Icon(
                    isCurrent
                        ? Icons.account_balance_wallet
                        : Icons.bookmark_border,
                    size: 20,
                    color: isCurrent
                        ? AppTheme.primary
                        : AppTheme.iconForeground(
                            Theme.of(context).brightness == Brightness.dark,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              book.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (isCurrent) ...<Widget>[
                            const SizedBox(width: 8),
                            _badge(context, '使用中', AppTheme.primary),
                          ] else if (book.isArchived) ...<Widget>[
                            const SizedBox(width: 8),
                            _badge(context, '已归档', Colors.grey),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isCurrent ? '当前账本 · 主页与记一笔都使用它' : '点击切换为当前账本',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.more_horiz, size: 20),
                  onPressed: () async {
                    final action = await showAppActionSheet(
                      context,
                      title: book.name,
                      actions: <AppMenuAction>[
                        const AppMenuAction(
                          value: 'rename',
                          label: '重命名',
                          icon: Icons.edit_outlined,
                        ),
                        AppMenuAction(
                          value: book.isArchived ? 'unarchive' : 'archive',
                          label: book.isArchived ? '取消归档' : '归档',
                          icon: book.isArchived
                              ? Icons.unarchive_outlined
                              : Icons.archive_outlined,
                        ),
                        const AppMenuAction(
                          value: 'delete',
                          label: '删除',
                          icon: Icons.delete_outline,
                          danger: true,
                        ),
                      ],
                    );
                    if (action != null && context.mounted) {
                      _onMenu(context, books, book, action);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(BuildContext context, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Future<void> _switchTo(
    BuildContext context,
    BooksController books,
    AccountBook book,
  ) async {
    await books.select(book);
    if (!context.mounted) {
      return;
    }
    await context.read<HomeController>().setBook(book.id);
    if (context.mounted) {
      AppToast.show(context, '已切换到「${book.name}」');
    }
  }

  Future<void> _onMenu(
    BuildContext context,
    BooksController books,
    AccountBook book,
    String action,
  ) async {
    switch (action) {
      case 'rename':
        await _showNameDialog(context, book: book);
      case 'archive':
        await books.setArchived(book, true);
        if (context.mounted) {
          AppToast.show(context, '已归档「${book.name}」');
        }
      case 'unarchive':
        await books.setArchived(book, false);
      case 'delete':
        await _confirmDelete(context, books, book);
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    BooksController books,
    AccountBook book,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('删除「${book.name}」？'),
        content: const Text('账本删除后不可恢复；其中的账单不会被删除。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await books.remove(book);
    if (!context.mounted) {
      return;
    }
    await context.read<HomeController>().setBook(books.currentBookId);
    if (context.mounted) {
      AppToast.show(context, '已删除「${book.name}」');
    }
  }

  Future<void> _showNameDialog(BuildContext context, {AccountBook? book}) async {
    final controller = TextEditingController(text: book?.name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(book == null ? '新建账本' : '重命名账本'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 20,
          decoration: const InputDecoration(
            hintText: '账本名称，如「家庭账本」',
            counterText: '',
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty || !context.mounted) {
      return;
    }
    final books = context.read<BooksController>();
    if (book == null) {
      await books.create(trimmed);
      if (context.mounted) {
        AppToast.show(context, '已创建「$trimmed」');
      }
    } else {
      await books.rename(book, trimmed);
    }
    controller.dispose();
  }
}
