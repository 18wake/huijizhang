import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/books_controller.dart';
import '../../state/settings_controller.dart';
import '../books/account_books_page.dart';
import '../common/feature_placeholder.dart';
import '../periodic/periodic_bills_page.dart';
import '../reimburse/reimburse_page.dart';
import '../savings/savings_plans_page.dart';
import '../search/search_page.dart';
import '../settings/settings_page.dart';

/// 侧边栏（参照钱迹原版布局）：
/// 本地版不做账号体系，头像 / 用户名 / VIP / 使用天数等账号信息全部移除，
/// 仅保留应用标题 + 七项菜单 + 离线声明。
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bookName = context.watch<BooksController>().currentBookName;
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Text(
                '汇记账',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF1F2733),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                children: <Widget>[
                  _MenuTile(
                    icon: Icons.account_balance_wallet_outlined,
                    title: '我的账本',
                    trailing: bookName,
                    onTap: () => _push(context, const AccountBooksPage()),
                  ),
                  _MenuTile(
                    icon: Icons.receipt_long_outlined,
                    title: '报销管理',
                    onTap: () => _push(context, const ReimbursePage()),
                  ),
                  _MenuTile(
                    icon: Icons.search_outlined,
                    title: '搜索账单',
                    onTap: () => _push(context, const SearchPage()),
                  ),
                  _MenuTile(
                    icon: Icons.event_repeat_outlined,
                    title: '分期·周期',
                    onTap: () => _push(context, const PeriodicBillsPage()),
                  ),
                  _MenuTile(
                    icon: Icons.savings_outlined,
                    title: '存钱计划',
                    onTap: () => _push(context, const SavingsPlansPage()),
                  ),
                  _MenuTile(
                    icon: Icons.feedback_outlined,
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
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '数据仅保存在本机 · 暂不提供账号云同步\n${SettingsController.appVersion}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.6,
                  color: isDark ? Colors.white38 : const Color(0xFFB6BEC9),
                ),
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

/// 菜单项：灰色线框图标 + 标题（+ 右侧值 / 箭头）。
class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Icon(
        icon,
        size: 22,
        color: isDark ? Colors.white54 : const Color(0xFF8A94A6),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          color: isDark ? Colors.white : const Color(0xFF3A4353),
        ),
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
