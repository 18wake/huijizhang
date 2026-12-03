import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../search/search_page.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../state/home_controller.dart';
import '../common/app_toast.dart';
import '../common/pending_classify_panel.dart';
import '../common/pending_capture_review.dart';
import '../../data/repositories/account_book_repository.dart';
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
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!context.mounted) return;
      AppToast.bindRoot(Overlay.of(context, rootOverlay: true));
      await showPendingCaptureReview(
        context,
        transactions: context.read<TransactionRepository>(),
        books: context.read<AccountBookRepository>(),
        onChanged: controller.refresh,
      );
      if (!context.mounted) return;
      // 问题④兜底：后台入账时弹窗没展示过的记录，进 App 补选分类
      showPendingClassifyPanel(
        context,
        repo: context.read<TransactionRepository>(),
        onChanged: controller.refresh,
      );
    });
    return Scaffold(
      drawer: const AppDrawer(),
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF161A18)
          : const Color(0xFFF7F7F2),
      body: SafeArea(
        bottom: false,
        child: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverToBoxAdapter(child: HomeTopBar(controller: controller)),
            SliverToBoxAdapter(child: SummaryStack(controller: controller)),
            SliverToBoxAdapter(
                child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 10, 0),
              child: Row(children: [
                const Expanded(
                    child: Text('账单流水',
                        style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.6))),
                if (!controller.isLoading && controller.errorMessage == null)
                  Text('${controller.monthCount} 笔',
                      style: Theme.of(context).textTheme.bodySmall),
                IconButton(
                    tooltip: '搜索账单',
                    icon: const Icon(Icons.search_rounded),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const SearchPage()))),
              ]),
            )),
          ],
          body: _BillArea(controller: controller),
        ),
      ),
      bottomNavigationBar: const _HomeActions(),
    );
  }
}

class _HomeActions extends StatelessWidget {
  const _HomeActions();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
          color: dark ? const Color(0xFF1C211E) : const Color(0xFFFDFDF9),
          border: Border(
              top: BorderSide(
                  color:
                      Theme.of(context).dividerColor.withValues(alpha: .18)))),
      child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(children: [
              Expanded(
                  child: TextButton.icon(
                      onPressed: () => Scaffold.of(context).openDrawer(),
                      icon: const Icon(Icons.menu_book_rounded, size: 19),
                      label: const Text('账本'),
                      style: TextButton.styleFrom(
                          foregroundColor:
                              Theme.of(context).colorScheme.onSurface))),
              Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                      onPressed: () => showQuickEntrySheet(context),
                      style: FilledButton.styleFrom(
                          textStyle: Theme.of(context).textTheme.titleSmall,
                          backgroundColor: const Color(0xFF243A2E),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48)),
                      icon: const Icon(Icons.add, color: Color(0xFFDAF783)),
                      label: const Text('记一笔'))),
              Expanded(
                  child: TextButton.icon(
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const AssetsPage())),
                      icon: const Icon(Icons.account_balance_wallet_outlined,
                          size: 19),
                      label: const Text('资产'),
                      style: TextButton.styleFrom(
                          foregroundColor:
                              Theme.of(context).colorScheme.onSurface))),
            ]),
          )),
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
    return BillList(sections: controller.sections, bottomPadding: 20);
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
