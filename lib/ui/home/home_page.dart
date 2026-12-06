import 'package:flutter/material.dart';
import 'package:fluid_glass/fluid_glass.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/transaction_repository.dart';
import '../../state/home_controller.dart';
import '../common/app_toast.dart';
import '../common/pending_classify_panel.dart';
import '../common/pending_capture_review.dart';
import '../../data/repositories/account_book_repository.dart';
import '../drawer/app_drawer.dart';
import '../assets/assets_page.dart';
import '../quick_entry/quick_entry_sheet.dart';
import 'home_palette.dart';
import 'widgets/bill_list.dart';
import 'widgets/summary_stack.dart';
import 'widgets/empty_bills_view.dart';
import 'widgets/home_top_bar.dart';

/// ★ 主页：顶部栏 + 月度汇总 + 当月账单流水（按日倒序分组）+ 底部 FAB。
///
/// 打开 App 直接展示「最近花费」，所有交互（月份切换、记一笔、删除）
/// 都不离开本页。
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final LayerBackdrop _backdrop = LayerBackdrop();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _selectedAction = 1;

  Future<void> _runAction(int index) async {
    if (!mounted || index == _selectedAction && index == 0) {
      if (index == 0 && mounted) _scaffoldKey.currentState?.openDrawer();
      return;
    }
    switch (index) {
      case 0:
        _scaffoldKey.currentState?.openDrawer();
      case 1:
        await showQuickEntrySheet(context);
      case 2:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const AssetsPage()),
        );
    }
  }

  void _selectAction(int index) {
    setState(() => _selectedAction = index);
    _runAction(index);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<HomeController>();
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
      showPendingClassifyPanel(
        context,
        repo: context.read<TransactionRepository>(),
        onChanged: controller.refresh,
      );
    });
    return Scaffold(
      key: _scaffoldKey,
      extendBody: true,
      drawer: const AppDrawer(),
      backgroundColor: HomePalette.background(context),
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: BackdropLayer(
              backdrop: _backdrop,
              child: ColoredBox(
                color: HomePalette.background(context),
                child: SafeArea(
                  bottom: false,
                  child: NestedScrollView(
                    headerSliverBuilder: (context, _) => <Widget>[
                      SliverToBoxAdapter(
                        child: HomeTopBar(controller: controller),
                      ),
                      SliverToBoxAdapter(
                        child: SummaryStack(controller: controller),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                          child: Row(
                            children: <Widget>[
                              const Expanded(
                                child: Text(
                                  '账单流水',
                                  style: TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.6,
                                  ),
                                ),
                              ),
                              if (!controller.isLoading &&
                                  controller.errorMessage == null)
                                Text(
                                  '${controller.monthCount} 笔',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    body: _BillArea(controller: controller),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 0,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: 8),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 286),
                  child: _HomeGlassBar(
                    backdrop: _backdrop,
                    selectedIndex: _selectedAction,
                    onSelect: _selectAction,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeGlassBar extends StatelessWidget {
  const _HomeGlassBar({
    required this.backdrop,
    required this.selectedIndex,
    required this.onSelect,
  });

  final LayerBackdrop backdrop;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors =
        LiquidGlassColors.forBrightness(Theme.of(context).brightness).copyWith(
      accent: HomePalette.accent(context),
      container: (dark ? const Color(0xFF121A27) : const Color(0xFFFAFCFF))
          .withValues(alpha: dark ? .42 : .44),
      content: scheme.onSurface,
    );
    return LiquidGlassTheme(
      colors: colors,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          LiquidBottomTabs(
            backdrop: backdrop,
            selectedTabIndex: selectedIndex,
            tabsCount: 3,
            height: 54,
            isInteractive: !MediaQuery.disableAnimationsOf(context),
            onTabSelected: onSelect,
            onTabReselected: onSelect,
            children: <Widget>[
              LiquidBottomTab(
                onPressed: () => onSelect(0),
                children: <Widget>[
                  Tooltip(
                    message: '侧边栏',
                    child: Icon(
                      key: const ValueKey('home_action_sidebar'),
                      Icons.view_sidebar_outlined,
                      size: 22,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              LiquidBottomTab(
                onPressed: () => onSelect(1),
                children: <Widget>[
                  Semantics(
                      label: '记一笔',
                      button: true,
                      child: const SizedBox(width: 48, height: 32)),
                ],
              ),
              LiquidBottomTab(
                onPressed: () => onSelect(2),
                children: <Widget>[
                  Tooltip(
                    message: '资产',
                    child: Icon(
                      key: const ValueKey('home_action_assets'),
                      Icons.account_balance_wallet_outlined,
                      size: 22,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          IgnorePointer(
            child: Semantics(
              label: '记一笔',
              button: true,
              child: Container(
                width: 48,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: HomePalette.accent(context),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: HomePalette.accent(context).withValues(alpha: .2),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(
                  key: const ValueKey('home_action_add'),
                  Icons.add,
                  size: 24,
                  color: HomePalette.onAccent(context),
                ),
              ),
            ),
          ),
        ],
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
    return BillList(sections: controller.sections, bottomPadding: 115);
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
