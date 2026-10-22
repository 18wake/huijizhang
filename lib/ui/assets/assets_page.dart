import 'package:flutter/material.dart';

import '../../core/constants/app_icons.dart';
import '../../data/models/user_asset.dart';
import '../../data/models/wallet.dart';
import '../../data/repositories/asset_repository.dart';
import '../../data/repositories/wallet_repository.dart';
import '../../data/services/ai_service.dart';
import '../common/app_menu.dart';
import '../common/wheel_date_picker.dart';
import '../common/app_toast.dart';

/// 资产页：净资产总览（流动资产 / 总资产）+ 钱包（余额、图标、流水）+ 用户资产。
class AssetsPage extends StatefulWidget {
  const AssetsPage({super.key});

  @override
  State<AssetsPage> createState() => _AssetsPageState();
}

class _AssetsPageState extends State<AssetsPage> with WidgetsBindingObserver {
  List<Wallet> _wallets = const [];
  Map<String, WalletStats> _stats = const {};
  List<UserAsset> _assets = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reload();
    }
  }

  Future<void> _reload() async {
    try {
      final wallets = await WalletRepository.instance.list();
      final stats = await WalletRepository.instance.stats();
      final assets = await AssetRepository.instance.list();
      if (!context.mounted) return;
      setState(() {
        _wallets = wallets;
        _stats = stats;
        _assets = assets;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  double get _liquidTotal {
    var total = 0.0;
    for (final w in _wallets) {
      total += w.balance;
    }
    return total;
  }

  double get _assetTotal {
    var total = 0.0;
    for (final a in _assets) {
      total += a.value;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('资产')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: <Widget>[
                  _NetCard(
                      liquid: _liquidTotal, total: _liquidTotal + _assetTotal),
                  const SizedBox(height: 20),
                  _sectionHeader(context, '钱包',
                      onAdd: () => _editWallet(context, null)),
                  const SizedBox(height: 8),
                  for (final w in _wallets) ...<Widget>[
                    _WalletCard(
                      wallet: w,
                      stats: _stats[w.name] ?? const WalletStats(),
                      onMenu: () => _walletMenu(context, w),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 10),
                  _sectionHeader(context, '资产',
                      onAdd: () => _editAsset(context, null)),
                  const SizedBox(height: 8),
                  if (_assets.isEmpty)
                    Card(
                      color: scheme.surfaceContainerLow,
                      child: const Padding(
                        padding: EdgeInsets.all(18),
                        child: Text(
                            '把有价值的东西记在这里（如金条、电脑、相机），\n填写名称、价值、购买日期即可。',
                            style: TextStyle(fontSize: 13, height: 1.6)),
                      ),
                    ),
                  for (final a in _assets) ...<Widget>[
                    _AssetCard(asset: a, onMenu: () => _assetMenu(context, a)),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _sectionHeader(BuildContext context, String title,
      {VoidCallback? onAdd}) {
    return Row(
      children: <Widget>[
        Text(title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        const Spacer(),
        IconButton(
          onPressed: onAdd,
          icon: const Icon(Icons.add_circle_outline, size: 22),
          tooltip: '新增',
        ),
      ],
    );
  }

  // ------------------------------------------------------------- 钱包 ----

  Future<void> _walletMenu(BuildContext context, Wallet w) async {
    final action = await showAppActionSheet(
      context,
      title: w.name,
      actions: const <AppMenuAction>[
        AppMenuAction(value: 'edit', label: '编辑', icon: Icons.edit_outlined),
        AppMenuAction(
            value: 'del', label: '删除', icon: Icons.delete_outline, danger: true),
      ],
    );
    if (!context.mounted) return;
    if (action == 'edit') {
      await _editWallet(context, w);
    } else if (action == 'del') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('删除钱包？'),
          content: Text('「${w.name}」删除后，其账单的「钱包」标记会清空，账单本身不受影响。'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('删除'),
            ),
          ],
        ),
      );
      if (ok == true) {
        await WalletRepository.instance.remove(w.name);
        if (context.mounted) {
          AppToast.show(context, '已删除「${w.name}」');
          _reload();
        }
      }
    }
  }

  Future<void> _editWallet(BuildContext context, Wallet? wallet) async {
    final nameCtrl = TextEditingController(text: wallet?.name ?? '');
    final balanceCtrl = TextEditingController(
        text: wallet == null || wallet.balance == 0
            ? ''
            : _numText(wallet.balance));
    String icon = wallet?.iconName ?? 'money-bag';
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(wallet == null ? '新建钱包' : '编辑「${wallet.name}」'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: nameCtrl,
                  maxLength: 12,
                  decoration: const InputDecoration(
                      labelText: '名称', hintText: '如 现金 / 银行卡'),
                ),
                TextField(
                  controller: balanceCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: '余额（元）', hintText: '如 1200.00'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    const Text('图标', style: TextStyle(fontSize: 13)),
                    const SizedBox(width: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () async {
                        final picked = await _pickIcon(context, icon);
                        if (picked != null) {
                          setDialogState(() => icon = picked);
                        }
                      },
                      child: Container(
                        width: 46,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: Theme.of(dialogContext).brightness ==
                                  Brightness.dark
                              ? const Color(0x0DFFFFFF)
                              : const Color(0xFFF4F6F9),
                        ),
                        child: CategoryIcon(name: icon, size: 28),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text('点击更换', style: TextStyle(fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      AppToast.show(context, '名称不能为空');
      return;
    }
    final balance = double.tryParse(balanceCtrl.text.trim()) ?? 0;
    if (wallet == null) {
      await WalletRepository.instance
          .create(name, icon: icon, balance: balance);
      if (context.mounted) AppToast.show(context, '已创建「$name」');
    } else {
      await WalletRepository.instance.updateWallet(wallet.name,
          name: name, icon: icon, balance: balance);
      if (context.mounted) AppToast.show(context, '已保存');
    }
    if (context.mounted) _reload();
  }

  // ------------------------------------------------------------- 资产 ----

  Future<void> _assetMenu(BuildContext context, UserAsset a) async {
    final action = await showAppActionSheet(
      context,
      title: a.name,
      actions: const <AppMenuAction>[
        AppMenuAction(value: 'edit', label: '编辑', icon: Icons.edit_outlined),
        AppMenuAction(
            value: 'del', label: '删除', icon: Icons.delete_outline, danger: true),
      ],
    );
    if (!context.mounted) return;
    if (action == 'edit') {
      await _editAsset(context, a);
    } else if (action == 'del') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('删除资产？'),
          content: Text('确定删除「${a.name}」？'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('删除'),
            ),
          ],
        ),
      );
      if (ok == true && a.id != null) {
        await AssetRepository.instance.remove(a.id!);
        if (context.mounted) {
          AppToast.show(context, '已删除「${a.name}」');
          _reload();
        }
      }
    }
  }

  Future<void> _editAsset(BuildContext context, UserAsset? asset) async {
    final nameCtrl = TextEditingController(text: asset?.name ?? '');
    final valueCtrl = TextEditingController(
        text: asset == null || asset.value == 0 ? '' : _numText(asset.value));
    final timeCtrl = TextEditingController(text: asset?.purchaseTime ?? '');
    final noteCtrl = TextEditingController(text: asset?.note ?? '');
    String icon = asset?.icon ?? 'coin';
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(asset == null ? '新增资产' : '编辑「${asset.name}」'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: nameCtrl,
                  maxLength: 20,
                  decoration: const InputDecoration(
                      labelText: '名称', hintText: '如 金条 / MacBook'),
                ),
                TextField(
                  controller: valueCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: '价值（元）', hintText: '如 8999'),
                ),
                TextField(
                  controller: timeCtrl,
                  decoration: InputDecoration(
                    labelText: '购买日期',
                    hintText: '如 ${DateTime.now().year}-03-15',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.calendar_month_outlined, size: 20),
                      onPressed: () async {
                        final now = DateTime.now();
                        // 强制选到「日」：滚轮年/月/日选择器
                        DateTime picked = DateTime(now.year, now.month, now.day);
                        await showWheelDatePicker(
                          context: dialogContext,
                          initial: picked,
                          onPicked: (d) {
                            picked = d;
                            timeCtrl.text =
                                '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
                          },
                        );
                      },
                    ),
                  ),
                ),
                TextField(
                  controller: noteCtrl,
                  maxLines: 3,
                  maxLength: 200,
                  decoration: const InputDecoration(
                      labelText: '备注详情', hintText: '购买渠道、成色、附件等'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    const Text('图标', style: TextStyle(fontSize: 13)),
                    const SizedBox(width: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () async {
                        final picked = await _pickIcon(context, icon);
                        if (picked != null) {
                          setDialogState(() => icon = picked);
                        }
                      },
                      child: Container(
                        width: 46,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: Theme.of(dialogContext).brightness ==
                                  Brightness.dark
                              ? const Color(0x0DFFFFFF)
                              : const Color(0xFFF4F6F9),
                        ),
                        child: CategoryIcon(name: icon, size: 28),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text('点击更换', style: TextStyle(fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      AppToast.show(context, '名称不能为空');
      return;
    }
    final value = double.tryParse(valueCtrl.text.trim()) ?? 0;
    if (asset == null) {
      await AssetRepository.instance.create(UserAsset(
        name: name,
        value: value,
        purchaseTime: timeCtrl.text.trim(),
        note: noteCtrl.text.trim(),
        icon: icon,
      ));
      if (context.mounted) AppToast.show(context, '已添加「$name」');
    } else {
      await AssetRepository.instance.update(asset.copyWith(
        name: name,
        value: value,
        purchaseTime: timeCtrl.text.trim(),
        note: noteCtrl.text.trim(),
        icon: icon,
      ));
      if (context.mounted) AppToast.show(context, '已保存');
    }
    if (context.mounted) _reload();
  }

  /// 图标选择（图库 + 品牌图标，选中描边）。
  Future<String?> _pickIcon(BuildContext context, String current) {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        String temp = current;
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('选择图标'),
            content: SizedBox(
              width: 320,
              height: 232,
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    // AI 图标：开启 AI 增强后按描述生成（生成即选中）。
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () async {
                        final name = await _pickAiIcon(dialogContext);
                        if (name != null) {
                          setDialogState(() => temp = name);
                        }
                      },
                      child: Container(
                        width: 46,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: temp.startsWith(AiIconRegistry.prefix)
                                ? Theme.of(dialogContext).colorScheme.primary
                                : Colors.transparent,
                            width: 2,
                          ),
                          color: Theme.of(dialogContext).brightness ==
                                  Brightness.dark
                              ? const Color(0x0DFFFFFF)
                              : const Color(0xFFF4F6F9),
                        ),
                        child: const Icon(Icons.auto_awesome,
                            size: 22, color: Color(0xFF2F6BFF)),
                      ),
                    ),
                    for (final aiName in AiIconRegistry.names)
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setDialogState(() => temp = aiName),
                        child: Container(
                          width: 46,
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: temp == aiName
                                  ? Theme.of(dialogContext).colorScheme.primary
                                  : Colors.transparent,
                              width: 2,
                            ),
                            color: Theme.of(dialogContext).brightness ==
                                    Brightness.dark
                                ? const Color(0x0DFFFFFF)
                                : const Color(0xFFF4F6F9),
                          ),
                          child: CategoryIcon(name: aiName, size: 26),
                        ),
                      ),
                    for (final entry in AppIcons.gallery.entries)
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setDialogState(() => temp = entry.key),
                        child: Container(
                          width: 46,
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: temp == entry.key
                                  ? Theme.of(dialogContext).colorScheme.primary
                                  : Colors.transparent,
                              width: 2,
                            ),
                            color: Theme.of(dialogContext).brightness ==
                                    Brightness.dark
                                ? const Color(0x0DFFFFFF)
                                : const Color(0xFFF4F6F9),
                          ),
                          child: CategoryIcon(name: entry.key, size: 26),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(temp),
                child: const Text('确定'),
              ),
            ],
          ),
        );
      },
    );
  }

  /// AI 图标：按描述生成（需先在 设置 → AI 增强 开启并配置大模型）。
  Future<String?> _pickAiIcon(BuildContext context) async {
    if (!await AiService.enabled) {
      if (context.mounted) {
        AppToast.show(context, '请先在 设置 → AI 增强 里开启并配置大模型');
      }
      return null;
    }
    final controller = TextEditingController();
    if (!context.mounted) {
      return null;
    }
    final desc = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('AI 生成图标'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(
            hintText: '描述你想要的图标，如：金条、复古相机',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('生成'),
          ),
        ],
      ),
    );
    if (desc == null || desc.isEmpty || !context.mounted) {
      return null;
    }
    AppToast.show(context, 'AI 正在生成图标…');
    final svg = await AiService.generateIcon(desc);
    if (svg == null) {
      if (context.mounted) {
        AppToast.show(context, '生成失败，请检查 AI 配置或稍后再试');
      }
      return null;
    }
    return AiIconRegistry.add(svg);
  }

  String _numText(double v) => v.toStringAsFixed(2);
}

// ------------------------------------------------------------ 卡片 ----

/// 净资产总览：总资产（含用户资产）+ 流动资产（钱包余额合计）。
class _NetCard extends StatelessWidget {
  const _NetCard({required this.liquid, required this.total});

  final double liquid;
  final double total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF2E7D6B), Color(0xFF3E9B85)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('总资产（含资产）',
              style: TextStyle(
                  fontSize: 13, color: Colors.white.withValues(alpha: 0.78))),
          const SizedBox(height: 6),
          Text(_money(total),
              style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: Colors.white)),
          const SizedBox(height: 14),
          Text('流动资产（钱包余额）',
              style: TextStyle(
                  fontSize: 12, color: Colors.white.withValues(alpha: 0.78))),
          const SizedBox(height: 3),
          Text(_money(liquid),
              style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Colors.white)),
        ],
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard(
      {required this.wallet, required this.stats, required this.onMenu});

  final Wallet wallet;
  final WalletStats stats;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.surfaceContainerLow,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: scheme.surface,
              ),
              child: CategoryIcon(name: wallet.iconName, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(wallet.name,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(
                    '余额 ${_money(wallet.balance)} · 流水净额 ${_moneySigned(stats.net)}',
                    style: TextStyle(fontSize: 11.5, color: scheme.outline),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onMenu,
              icon: const Icon(Icons.more_horiz, size: 20),
              tooltip: '更多',
            ),
          ],
        ),
      ),
    );
  }
}

class _AssetCard extends StatelessWidget {
  const _AssetCard({required this.asset, required this.onMenu});

  final UserAsset asset;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.surfaceContainerLow,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        child: Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: scheme.surface,
              ),
              child: CategoryIcon(name: asset.icon, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(asset.name,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w600)),
                      ),
                      Text(_money(asset.value),
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [if (asset.purchaseTime.isNotEmpty)
                      '购于 ${asset.purchaseTime}',
                      if (asset.note.isNotEmpty) asset.note,
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: scheme.outline),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onMenu,
              icon: const Icon(Icons.more_horiz, size: 20),
              tooltip: '更多',
            ),
          ],
        ),
      ),
    );
  }
}

String _money(double v) => '¥${v.toStringAsFixed(2)}';

String _moneySigned(double v) =>
    '${v >= 0 ? '+' : '-'}¥${v.abs().toStringAsFixed(2)}';
