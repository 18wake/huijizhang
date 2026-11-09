import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/services/hitokoto_service.dart';
import '../../state/books_controller.dart';
import '../books/account_books_page.dart';
import '../common/feature_placeholder.dart';
import '../common/hero_kit.dart';
import '../periodic/periodic_bills_page.dart';
import '../reimburse/reimburse_page.dart';
import '../search/search_page.dart';
import '../settings/settings_page.dart';

/// 侧边栏：品牌头部卡（应用身份 + 一言）+ 彩色图标菜单。
///
/// 与设置页同一套「彩色小方块图标」语言；头部用渐变 Hero 卡
/// 呼应首页收支/预算，菜单区保持高信息密度。
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bookName = context.watch<BooksController>().currentBookName;
    final quote = context.watch<HitokotoService>();
    return Drawer(
      backgroundColor: isDark ? const Color(0xFF15191F) : const Color(0xFFF7F8FA),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: HeroCard(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.asset(
                              'assets/icons/app_icon.png',
                              width: 44,
                              height: 44,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            '汇记账',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '「${quote.text}」',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        height: 1.5,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                    if (bookName.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.menu_book_outlined,
                            size: 13,
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              bookName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                children: <Widget>[
                  _MenuTile(
                    icon: Icons.auto_stories_outlined,
                    tint: const Color(0xFF2F6BFF),
                    title: '我的账本',
                    trailing: bookName,
                    onTap: () => _push(context, const AccountBooksPage()),
                  ),
                  _MenuTile(
                    icon: Icons.receipt_long_outlined,
                    tint: const Color(0xFF10B981),
                    title: '报销管理',
                    onTap: () => _push(context, const ReimbursePage()),
                  ),
                  _MenuTile(
                    icon: Icons.search_outlined,
                    tint: const Color(0xFF6366F1),
                    title: '搜索账单',
                    onTap: () => _push(context, const SearchPage()),
                  ),
                  _MenuTile(
                    icon: Icons.event_repeat_outlined,
                    tint: const Color(0xFFF97316),
                    title: '分期·周期',
                    onTap: () => _push(context, const PeriodicBillsPage()),
                  ),
                  _MenuTile(
                    icon: Icons.chat_bubble_outline_rounded,
                    tint: const Color(0xFFEC4899),
                    title: '意见反馈',
                    onTap: () => _open(
                      context,
                      '意见反馈',
                      '当前版本不收集任何反馈数据。'
                          '可将想法记录在本地便签，或通过应用商店评价反馈。',
                    ),
                  ),
                  _MenuTile(
                    icon: Icons.settings_outlined,
                    tint: const Color(0xFF64748B),
                    title: '设置·关于',
                    onTap: () {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      navigator.push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsPage(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _push(BuildContext context, Widget page) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => page,
      ),
    );
  }

  void _open(BuildContext context, String title, String description) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => FeaturePlaceholderPage(
          title: title,
          description: description,
        ),
      ),
    );
  }
}

/// 菜单项：彩色小方块图标 + 标题（+ 右侧值 / 箭头）。
class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.tint,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: <Widget>[
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 20, color: tint),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                if (trailing != null)
                  Flexible(
                    child: Text(
                      trailing!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
