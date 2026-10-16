import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/home_controller.dart';
import '../drawer/app_drawer.dart';
import '../quick_entry/quick_entry_sheet.dart';
import 'widgets/bill_list.dart';
import 'widgets/empty_bills_view.dart';
import 'widgets/home_top_bar.dart';
import 'widgets/month_summary_header.dart';

/// ★ 主页：顶部栏 + 月度汇总 + 当月账单流水（按日倒序分组）+ 底部 FAB。
///
/// 打开 App 直接展示「最近花费」，所有交互（月份切换、记一笔、删除）
/// 都不离开本页。
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<HomeController>();
    return Scaffold(
      drawer: const AppDrawer(),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            HomeTopBar(controller: controller),
            MonthSummaryHeader(controller: controller),
            Expanded(child: _BillArea(controller: controller)),
          ],
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: const _QuickEntryFab(),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => showQuickEntrySheet(context),
          child: Container(
            width: 66,
            height: 66,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFF4C8DFF), Color(0xFF2F6BFF)],
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Color(0x612F6BFF),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(Icons.add, size: 36, color: Colors.white),
          ),
        ),
      ),
    );
  }
}
