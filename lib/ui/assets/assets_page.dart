import 'package:flutter/material.dart';

import '../../core/constants/app_icons.dart';
import '../../data/models/wallet.dart';
import '../../data/repositories/wallet_repository.dart';
import '../common/app_menu.dart';
import '../common/app_toast.dart';

/// 资产页（问题③）：各钱包的收入 / 支出 / 净额统计 + 净资产合计。
class AssetsPage extends StatefulWidget {
  const AssetsPage({super.key});

  @override
  State<AssetsPage> createState() => _AssetsPageState();
}

class _AssetsPageState extends State<AssetsPage> with WidgetsBindingObserver {
  List<Wallet> _wallets = const [];
  Map<String, WalletStats> _stats = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final wallets = await WalletRepository.instance.list();
    final stats = await WalletRepository.instance.stats();
    if (!mounted) return;
    setState(() {
      _wallets = wallets;
      _stats = stats;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // 未指定钱包的历史账单也计入总账
    final rows = <(String, WalletStats)>[
      for (final w in _wallets) (w.name, _stats[w.name] ?? const WalletStats()),
      if ((_stats[''] ?? const WalletStats()).hasData)
        ('未指定钱包', _stats[''] ?? const WalletStats()),
    ];
    final total = rows.fold<WalletStats>(
      const WalletStats(),
      (acc, r) => WalletStats(
        income: acc.income + r.$2.income,
        expense: acc.expense + r.$2.expense,
      ),
    );
    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF121417) : const Color(0xFFF4F6F9),
      appBar: AppBar(
        title: const Text('资产'),
        backgroundColor:
            isDark ? const Color(0xFF121417) : const Color(0xFFF4F6F9),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                _NetCard(total: total),
                const SizedBox(height: 16),
                Text(
                  '钱包明细',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color:
                        isDark ? Colors.white54 : const Color(0xFF8A94A3),
                  ),
                ),
                const SizedBox(height: 8),
                for (final row in rows) ...[
                  _WalletCard(
                    name: row.$1,
                    stats: row.$2,
                    deletable: row.$1 != '未指定钱包',
                    onRename: () => _rename(row.$1),
                    onDelete: () => _delete(row.$1),
                  ),
                  const SizedBox(height: 10),
                ],
                if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('暂无钱包数据')),
                  ),
              ],
            ),
    );
  }

  Future<void> _rename(String oldName) async {
    final controller = TextEditingController(text: oldName);
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名钱包'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 12,
          decoration: const InputDecoration(counterText: ''),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (next == null || next.isEmpty || next == oldName) return;
    await WalletRepository.instance.rename(oldName, next);
    if (!mounted) return;
    AppToast.show(context, '已重命名为「$next」');
    _load();
  }

  Future<void> _delete(String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删除「$name」？'),
        content: const Text('钱包删除后，其账单的「钱包」标记会清空，账单本身不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await WalletRepository.instance.remove(name);
    if (!mounted) return;
    AppToast.show(context, '已删除「$name」');
    _load();
  }
}

class _NetCard extends StatelessWidget {
  const _NetCard({required this.total});

  final WalletStats total;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2E7D6B), Color(0xFF3E9B85)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '净资产',
            style: TextStyle(fontSize: 13, color: Colors.white70),
          ),
          const SizedBox(height: 6),
          Text(
            '¥${total.net.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _mini('总收入', total.income, Colors.white),
              const SizedBox(width: 32),
              _mini('总支出', total.expense, Colors.white),
            ],
          ),
          if (isDark) const SizedBox.shrink(),
        ],
      ),
    );
  }

  Widget _mini(String label, double value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(fontSize: 12, color: color.withValues(alpha: 0.7))),
        const SizedBox(height: 2),
        Text(
          '¥${value.toStringAsFixed(2)}',
          style: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, color: color),
        ),
      ],
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({
    required this.name,
    required this.stats,
    required this.deletable,
    required this.onRename,
    required this.onDelete,
  });

  final String name;
  final WalletStats stats;
  final bool deletable;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: isDark ? const Color(0xFF1C1F24) : Colors.white,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: isDark
                  ? const Color(0x14FFFFFF)
                  : const Color(0xFFEAF6F1),
            ),
            child: const CategoryIcon(name: 'money-bag', size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '收入 ¥${stats.income.toStringAsFixed(2)}'
                      ' · 支出 ¥${stats.expense.toStringAsFixed(2)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : const Color(0xFF8A94A3),
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${stats.net >= 0 ? '+' : ''}¥${stats.net.toStringAsFixed(2)}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: stats.net >= 0
                      ? const Color(0xFFD3455B)
                      : const Color(0xFF2E7D6B),
                ),
              ),
              const SizedBox(height: 2),
              Text('净额',
                  style: TextStyle(
                    fontSize: 11,
                    color:
                        isDark ? Colors.white38 : const Color(0xFFB6BEC9),
                  )),
            ],
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: '更多',
            icon: Icon(Icons.more_horiz,
                size: 20,
                color: isDark ? Colors.white54 : const Color(0xFF8A94A3)),
            onPressed: () async {
              final action = await showAppActionSheet(
                context,
                title: name,
                actions: [
                  const AppMenuAction(
                      value: 'rename', label: '重命名', icon: Icons.edit_outlined),
                  if (deletable)
                    const AppMenuAction(
                        value: 'delete',
                        label: '删除钱包',
                        icon: Icons.delete_outline,
                        danger: true),
                ],
              );
              if (action == 'rename') onRename();
              if (action == 'delete') onDelete();
            },
          ),
        ],
      ),
    );
  }
}
