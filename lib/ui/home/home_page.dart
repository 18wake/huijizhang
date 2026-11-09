import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../state/home_controller.dart';
import '../common/app_toast.dart';
import '../common/pending_classify_panel.dart';
import '../drawer/app_drawer.dart';
import '../assets/assets_page.dart';
import '../quick_entry/quick_entry_sheet.dart';
import 'widgets/bill_list.dart';
import 'widgets/summary_stack.dart';
import 'widgets/empty_bills_view.dart';
import 'widgets/home_top_bar.dart';

/// ★ 主页：顶部栏 + 月度汇总 + 当月账单流水（按日倒序分组）+ 底部 FAB。
///
/// 打开 App 直接展示「最近花费」，所有交互（月份切换、记一笔、删除）
/// 都不离开本页。
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<HomeController>();
    // 绑定全局 toast 容器：自动修复等无 BuildContext 场景用 AppToast.showRoot
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppToast.bindRoot(Overlay.of(context, rootOverlay: true));
      // 问题④兜底：后台入账时弹窗没展示过的记录，进 App 补选分类
      showPendingClassifyPanel(
        context,
        repo: context.read<TransactionRepository>(),
        onChanged: controller.refresh,
      );
    });
    return Scaffold(
      drawer: const AppDrawer(),
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            Column(
              children: <Widget>[
                HomeTopBar(controller: controller),
                SummaryStack(controller: controller),
                Expanded(child: _BillArea(controller: controller)),
              ],
            ),
            // 底部按钮行：侧边栏 | 记一笔 | 资产（三钮一行、与加号平齐）
            Positioned(
              left: 0,
              right: 0,
              bottom: 22,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  // Builder 必须包一层：外层 build context 在 Scaffold 之上，
                  // Scaffold.of 找不到祖先会抛异常（表现为点了没反应）。
                  Builder(
                    builder: (inner) => _RoundActionButton(
                      icon: ValueListenableBuilder<IconPack>(
                        valueListenable: AppIcons.packNotifier,
                        builder: (context, pack, _) => pack == IconPack.material
                            ? SvgPicture.asset(
                                'assets/icons/material/drawer-menu.svg',
                                width: 26,
                                height: 26,
                                colorFilter: const ColorFilter.mode(
                                  AppIcons.materialTint,
                                  BlendMode.srcIn,
                                ),
                              )
                            : const Icon(Icons.menu,
                                size: 26, color: Color(0xFF3C4043)),
                      ),
                      tooltip: '侧边栏',
                      onTap: () => Scaffold.of(inner).openDrawer(),
                    ),
                  ),
                  const SizedBox(width: 30),
                  const _QuickEntryFab(),
                  const SizedBox(width: 30),
                  const _RoundActionButton(
                    icon: CategoryIcon(name: 'money-bag', size: 28),
                    tooltip: '资产',
                    openAssets: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 账单流水区域：加载态 / 错误态 / 空态 / 有数据，都支持下拉刷新。
class _BillArea extends StatelessWidget {
  const _BillArea({required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: controller.refresh,
      color: Theme.of(context).colorScheme.primary,
      child: _content(context),
    );
  }

  Widget _content(BuildContext context) {
    final error = controller.errorMessage;
    if (error != null) {
      return _ErrorView(message: error, onRetry: controller.refresh);
    }
    if (controller.isLoading && controller.sections.isEmpty) {
      return const _LoadingView();
    }
    if (controller.isEmpty) {
      return const EmptyBillsView();
    }
    return BillList(sections: controller.sections);
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: const <Widget>[
        SizedBox(
          height: 220,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
        ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      children: <Widget>[
        const SizedBox(height: 96),
        Icon(Icons.error_outline, size: 48, color: scheme.error),
        const SizedBox(height: 16),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, height: 1.6, color: scheme.error),
        ),
        const SizedBox(height: 20),
        Center(
          child: FilledButton(onPressed: onRetry, child: const Text('重新加载')),
        ),
      ],
    );
  }
}

/// 底部正中央大号蓝色圆形「+」按钮，带柔和阴影，用于快速记账。
class _QuickEntryFab extends StatelessWidget {
  const _QuickEntryFab();

  @override
  Widget build(BuildContext context) {
    return MiuixFloatingActionButton(
      onPressed: () => showQuickEntrySheet(context),
      containerColor: AppTheme.primary,
      minWidth: 66,
      minHeight: 66,
      child: const Icon(Icons.add, size: 32, color: Colors.white),
    );
  }
}

/// 白色圆形侧按钮（侧边栏 / 资产）：抠图图标配纯白圆底，与中央加号平齐。
class _RoundActionButton extends StatelessWidget {
  const _RoundActionButton({
    required this.icon,
    this.tooltip,
    this.onTap,
    this.openAssets = false,
  });

  final Widget icon;
  final String? tooltip;

  /// 自定义点击（如打开侧边栏）。
  final VoidCallback? onTap;

  /// true = 点击进入资产页。
  final bool openAssets;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.18),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap ??
            (openAssets
                ? () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const AssetsPage()),
                    )
                : null),
        child: SizedBox(
          width: 54,
          height: 54,
          child: Center(child: icon),
        ),
      ),
    );
  }
}
