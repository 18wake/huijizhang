import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../state/books_controller.dart';
import '../books/account_books_page.dart';
import '../home/home_palette.dart';
import '../periodic/periodic_bills_page.dart';
import '../reimburse/reimburse_page.dart';
import '../search/search_page.dart';
import '../settings/settings_page.dart';

/// 首页左侧浮层。当前账本是此处唯一的账本切换入口。
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  static const _channel = MethodChannel('com.huijizhang.huiwanji/auto_record');

  @override
  Widget build(BuildContext context) {
    final name =
        context.select((BooksController books) => books.currentBookName);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: HomePalette.border(context)));
    return Drawer(
      semanticLabel: '侧边栏',
      width: math.min(306, MediaQuery.sizeOf(context).width * .80),
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: Stack(fit: StackFit.expand, children: [
          GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: Scaffold.of(context).closeDrawer),
          Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 4, 14),
              child: Material(
                color: HomePalette.surface(context),
                shape: shape,
                elevation: 11,
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(13, 9, 13, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [
                        const SizedBox(width: 5),
                        Expanded(
                            child: Text('汇记账',
                                style: theme.textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700))),
                        IconButton.outlined(
                          tooltip: '关闭侧边栏',
                          icon: const Icon(Icons.arrow_back, size: 19),
                          onPressed: Scaffold.of(context).closeDrawer,
                          style: IconButton.styleFrom(
                              side: BorderSide(
                                  color: HomePalette.border(context))),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      _BookShortcut(
                          name: name,
                          onTap: () =>
                              _push(context, const AccountBooksPage())),
                      const SizedBox(height: 14),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(7, 0, 7, 4),
                          child: Text('账务工具',
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(color: scheme.onSurfaceVariant))),
                      _MenuTile(
                          icon: Icons.search_rounded,
                          title: '搜索账单',
                          onTap: () => _push(context, const SearchPage())),
                      _MenuTile(
                          icon: Icons.receipt_long_outlined,
                          title: '报销管理',
                          onTap: () => _push(context, const ReimbursePage())),
                      _MenuTile(
                          icon: Icons.event_repeat_outlined,
                          title: '分期·周期',
                          onTap: () =>
                              _push(context, const PeriodicBillsPage())),
                      Divider(height: 17, color: HomePalette.border(context)),
                      _MenuTile(
                          icon: Icons.settings_outlined,
                          title: '设置·关于',
                          onTap: () => _push(context, const SettingsPage())),
                      _MenuTile(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: '意见反馈',
                          onTap: () => _channel.invokeMethod<void>('openUrl',
                              'https://github.com/18wake/huijizhang/issues/new')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  void _push(BuildContext context, Widget page) {
    final navigator = Navigator.of(context);
    Scaffold.of(context).closeDrawer();
    navigator.push(MaterialPageRoute<void>(builder: (_) => page));
  }
}

class _BookShortcut extends StatelessWidget {
  const _BookShortcut({required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = HomePalette.accent(context);
    return Material(
      color: HomePalette.tint(context),
      borderRadius: BorderRadius.circular(13),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Row(children: [
            Container(
                width: 3,
                height: 23,
                decoration: BoxDecoration(
                    color: accent, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 11),
            Expanded(
                child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('当前账本',
                      style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 3),
                  Text(name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ],
              ),
            )),
            Icon(Icons.chevron_right, color: accent, size: 19),
            const SizedBox(width: 10),
          ]),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile(
      {required this.icon, required this.title, required this.onTap});

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          child: Row(children: [
            Icon(icon, size: 19, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
                child: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            Icon(Icons.chevron_right, size: 17, color: scheme.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}
