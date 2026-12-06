import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';
import '../../../data/models/user_asset.dart';
import '../../../data/repositories/asset_repository.dart';
import '../../../data/repositories/wallet_repository.dart';
import '../../../state/home_controller.dart';
import '../../common/hero_kit.dart';
import '../home_palette.dart';

/// 资产条目（总资产卡右侧展示用）。
class AssetEntry {
  const AssetEntry(this.name, this.value);

  final String name;
  final double value;
}

/// 用户资产按金额降序取前 [limit] 条（最多 3 条，仅资产不含钱包）。
List<AssetEntry> topAssetEntries(
  List<UserAsset> assets, {
  int limit = 3,
}) {
  final List<AssetEntry> all = <AssetEntry>[
    for (final UserAsset a in assets) AssetEntry(a.name, a.value),
  ]..sort((AssetEntry a, AssetEntry b) => b.value.compareTo(a.value));
  return all.take(limit).toList();
}

/// 总资产卡（品牌蓝渐变 Hero，与收支/预算卡同设计语言）：
/// 大字总资产 + 流动资产（钱包余额），右侧可展示资产条目（最多三条）。
/// 纯展示组件，数据由调用方给定（资产页 / 首页堆叠复用同一视觉）。
class NetAssetCard extends StatelessWidget {
  const NetAssetCard({
    super.key,
    required this.liquid,
    required this.total,
    this.entries = const <AssetEntry>[],
    this.compact = false,
  });

  /// 流动资产（钱包余额合计）。
  final double liquid;

  /// 总资产（流动资产 + 用户资产）。
  final double total;

  /// 右侧资产条目（金额降序，最多三条）。
  final List<AssetEntry> entries;

  /// 紧凑态（首页堆叠用）。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      return Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xFF253B65), Color(0xFF172844)]
                : const [Color(0xFFDEE9FF), Color(0xFFF0F5FF)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: _compactBody(context),
        ),
      );
    }
    return HeroCard(padding: const EdgeInsets.all(20), child: _fullBody());
  }

  Widget _compactBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = HomePalette.accent(context);
    final showRatio = total > 0 && liquid >= 0 && liquid <= total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
              child: Text('总资产',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant))),
          Text('资产明细', style: TextStyle(fontSize: 12, color: accent)),
          Icon(Icons.chevron_right, size: 18, color: accent),
        ]),
        const SizedBox(height: 8),
        Expanded(
            child: Row(children: [
          Expanded(
              child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('资产合计',
                  style:
                      TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(Fmt.money(total),
                      style: TextStyle(
                          fontSize: 29,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.5,
                          color: scheme.onSurface))),
            ],
          )),
          const SizedBox(width: 10),
          Semantics(
            label: showRatio
                ? '流动资产占总资产 ${(liquid / total * 100).toStringAsFixed(0)}%'
                : '资产概览',
            child: SizedBox(
                width: 64,
                height: 64,
                child: Stack(alignment: Alignment.center, children: [
                  if (showRatio)
                    SizedBox.expand(
                        child: CircularProgressIndicator(
                            value: liquid / total,
                            strokeWidth: 6,
                            strokeCap: StrokeCap.round,
                            color: accent,
                            backgroundColor: accent.withValues(alpha: .15)))
                  else
                    Container(
                        decoration: BoxDecoration(
                            color: accent.withValues(alpha: .12),
                            shape: BoxShape.circle)),
                  Icon(Icons.account_balance_wallet_outlined,
                      size: 23, color: accent),
                ])),
          ),
        ])),
        Divider(height: 1, color: accent.withValues(alpha: .16)),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
              child: Text('流动资产 ${Fmt.money(liquid)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(fontSize: 12, color: scheme.onSurfaceVariant))),
          if (entries.isNotEmpty) ...[
            const SizedBox(width: 8),
            Flexible(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  for (final entry in entries.take(3))
                    Text('${entry.name} ${Fmt.money(entry.value)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: 10, color: scheme.onSurfaceVariant)),
                ])),
          ],
        ]),
      ],
    );
  }

  Widget _fullBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          '总资产（含资产）',
          style: TextStyle(fontSize: 13, color: Colors.white70),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            Fmt.money(total),
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          '流动资产（钱包余额）',
          style: TextStyle(fontSize: 12, color: Colors.white70),
        ),
        const SizedBox(height: 3),
        Text(
          Fmt.money(liquid),
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

/// 首页堆叠用「活数据」总资产卡：自动加载钱包 + 用户资产，
/// 监听 HomeController（记账刷新后同步重载），加载期给稳定高度占位。
class LiveNetAssetCard extends StatefulWidget {
  const LiveNetAssetCard({
    super.key,
    required this.controller,
    this.compact = false,
  });

  final HomeController controller;
  final bool compact;

  @override
  State<LiveNetAssetCard> createState() => _LiveNetAssetCardState();
}

class _LiveNetAssetCardState extends State<LiveNetAssetCard> {
  bool _loading = true;
  bool _failed = false;
  double _liquid = 0;
  double _total = 0;
  List<AssetEntry> _entries = const <AssetEntry>[];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onHomeChanged);
    _reload();
  }

  @override
  void didUpdateWidget(covariant LiveNetAssetCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onHomeChanged);
      widget.controller.addListener(_onHomeChanged);
      _reload();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onHomeChanged);
    super.dispose();
  }

  void _onHomeChanged() {
    if (!widget.controller.isLoading) {
      _reload();
    }
  }

  Future<void> _reload() async {
    try {
      final wallets = await WalletRepository.instance.list();
      final assets = await AssetRepository.instance.list();
      var liquid = 0.0;
      for (final w in wallets) {
        liquid += w.balance;
      }
      var assetsTotal = 0.0;
      for (final a in assets) {
        assetsTotal += a.value;
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _liquid = liquid;
        _total = liquid + assetsTotal;
        _entries = topAssetEntries(assets);
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Center(
        child: TextButton.icon(
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
          label: const Text('资产加载失败，重试'),
        ),
      );
    }
    if (_loading) {
      if (widget.compact) {
        return Center(
            child: CircularProgressIndicator(
                color: HomePalette.accent(context), strokeWidth: 2));
      }
      // 堆叠卡需要稳定高度：首次加载给白色圈占位，不缩成 0。
      return HeroCard(
        padding: widget.compact
            ? const EdgeInsets.fromLTRB(16, 12, 16, 12)
            : const EdgeInsets.all(20),
        child: SizedBox(
          height: widget.compact ? 86 : 130,
          child: const Center(
            child: CircularProgressIndicator(
              color: Colors.white,
              strokeWidth: 2,
            ),
          ),
        ),
      );
    }
    return NetAssetCard(
      liquid: _liquid,
      total: _total,
      entries: _entries,
      compact: widget.compact,
    );
  }
}
