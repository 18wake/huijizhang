import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_icons.dart';
import '../../data/services/hitokoto_service.dart';
import '../../state/books_controller.dart';
import '../books/account_books_page.dart';
import '../common/feature_placeholder.dart';
import '../periodic/periodic_bills_page.dart';
import '../reimburse/reimburse_page.dart';
import '../savings/savings_plans_page.dart';
import '../search/search_page.dart';
import '../settings/settings_page.dart';

/// 侧边栏（参照钱迹原版布局）：
/// 本地版不做账号体系，头像 / 用户名 / VIP / 使用天数等账号信息全部移除。
/// 0.7.0：整体白色主题与主界面一致；标题「汇记账」下接入开源「一言」短语；
/// 菜单项整体下移，彩色图标（Fluent Emoji Flat）。
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bookName = context.watch<BooksController>().currentBookName;
    final quote = context.watch<HitokotoService>();
    return Drawer(
      backgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Text(
                '汇记账',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF1F2733),
                ),
              ),
            ),
            // 「一言」短语（开源 hitokoto.cn）：与首页月份位置同一句。
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text(
                '「${quote.text}」',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontStyle: FontStyle.italic,
                  height: 1.5,
                  color: isDark ? Colors.white54 : const Color(0xFF8A94A6),
                ),
              ),
            ),
            // 菜单项整体下移。
            const SizedBox(height: 56),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                children: <Widget>[
                  _MenuTile(
                    icon: AppIcons.menu['books']!,
                    title: '我的账本',
                    trailing: bookName,
                    onTap: () => _push(context, const AccountBooksPage()),
                  ),
                  _MenuTile(
                    icon: AppIcons.menu['reimburse']!,
                    title: '报销管理',
                    onTap: () => _push(context, const ReimbursePage()),
                  ),
                  _MenuTile(
                    icon: AppIcons.menu['search']!,
                    title: '搜索账单',
                    onTap: () => _push(context, const SearchPage()),
                  ),
                  _MenuTile(
                    icon: AppIcons.menu['periodic']!,
                    title: '分期·周期',
                    onTap: () => _push(context, const PeriodicBillsPage()),
                  ),
                  _MenuTile(
                    icon: AppIcons.menu['savings']!,
                    title: '存钱计划',
                    onTap: () => _push(context, const SavingsPlansPage()),
                  ),
                  _MenuTile(
                    icon: AppIcons.menu['feedback']!,
                    title: '意见反馈',
                    onTap: () => _open(
                      context,
                      '意见反馈',
                      '当前版本不收集任何反馈数据。'
                      '可将想法记录在本地便签，或通过应用商店评价反馈。',
                    ),
                  ),
                  _MenuTile(
                    icon: AppIcons.menu['settings']!,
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

/// 菜单项：彩色图标 + 标题（+ 右侧值 / 箭头）。
class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final String icon;
  final String title;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      hoverColor: isDark ? Colors.white10 : const Color(0xFFF0F4FA),
      splashColor: isDark ? Colors.white12 : const Color(0xFFE3ECFB),
      leading: CategoryIcon(name: icon, size: 24),
      title: MiuixText(
        title,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (trailing != null)
            Text(
              trailing!,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white38 : const Color(0xFFB6BEC9),
              ),
            ),
          Icon(
            Icons.chevron_right,
            size: 20,
            color: isDark ? Colors.white24 : const Color(0xFFD3D9E2),
          ),
        ],
      ),
    );
  }
}
