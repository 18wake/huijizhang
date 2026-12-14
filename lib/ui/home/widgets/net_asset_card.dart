import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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

/// 详情页和首页堆叠使用同一组资产数据，紧凑版额外展示占比和前三项资产。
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
    if (!compact) {
      return HeroCard(padding: const EdgeInsets.all(20), child: _fullBody());
    }

    const secondary = Color(0xFFD6E7FF);
    const label = TextStyle(color: secondary, fontSize: 12);
    const figures = [FontFeature.tabularFigures()];
    final showRatio = total > 0 && liquid >= 0 && liquid <= total;
    final percent =
        showRatio ? '${(liquid / total * 100).toStringAsFixed(0)}%' : '';
    return Ink(
      color: HomePalette.asset(context),
      child: CustomPaint(
        painter: const _AssetContours(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Row(children: [
              Expanded(
                  child: Text('总资产',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600))),
              Text('资产明细', style: label),
              Icon(Icons.chevron_right, color: secondary, size: 17),
            ]),
            Expanded(
                child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(Fmt.money(total),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.8,
                          height: 1.12,
                          fontFeatures: figures))),
            )),
            const Divider(height: 16, color: Colors.white24),
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(
                  flex: 5,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    Semantics(
                        label: showRatio ? '流动资产占总资产 $percent' : '资产概览',
                        excludeSemantics: true,
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(showRatio ? '流动资产 · $percent' : '流动资产',
                                style: label))),
                    const SizedBox(height: 4),
                    FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(Fmt.money(liquid),
                            style: const TextStyle(
                                fontSize: 18,
                                height: 1.1,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                                fontFeatures: figures))),
                  ])),
              if (entries.isNotEmpty) ...[
                const SizedBox(width: 12),
                Expanded(
                    flex: 6,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final entry in entries.take(3))
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        child: Row(children: [
                          Expanded(
                              flex: 2,
                              child: Text(entry.name,
                                  style: label.copyWith(
                                      fontSize: 11, height: 1.25),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis)),
                          const SizedBox(width: 4),
                          Expanded(
                              flex: 3,
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: Text(Fmt.money(entry.value),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                          fontFeatures: figures,
                                          fontSize: 12,
                                          height: 1.25)))),
                        ])),
                ])),
              ],
            ]),
          ]),
        ),
      ),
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

/// 等高线仅作底纹，不编码资产的变化趋势。
class _AssetContours extends CustomPainter {
  const _AssetContours();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = const RadialGradient(
        center: Alignment(.83, -.3),
        radius: .49,
        colors: [Color(0x8276B9FF), Color(0x0076B9FF)],
      ).createShader(const Rect.fromLTWH(-350, 0, 350, 190));
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(w, 0);
    canvas.scale(w / 350, h / 190);
    for (var i = 0; i < 21; i++) {
      final d = i * 6.0;
      final contour = Path()
        ..moveTo(-34 - d, -6)
        ..cubicTo(
            -80 - d, 32, -15 - d * .85, 55 + d * .35, -62 - d, 78 + d * .32)
        ..cubicTo(-110 - d, 100 + d * .32, -59 - d * .55, 157 + d * .45, 12,
            107 + d * .8);
      canvas.drawPath(contour, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AssetContours oldDelegate) => false;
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
      final walletRepo =
          context.read<WalletRepository?>() ?? WalletRepository.instance;
      final assetRepo =
          context.read<AssetRepository?>() ?? AssetRepository.instance;
      final wallets = await walletRepo.list();
      final assets = await assetRepo.list();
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
          style: widget.compact
              ? TextButton.styleFrom(foregroundColor: Colors.white)
              : null,
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
          label: const Text('资产加载失败，重试'),
        ),
      );
    }
    if (_loading) {
      if (widget.compact) {
        return const Center(
            child:
                CircularProgressIndicator(color: Colors.white, strokeWidth: 2));
      }
      // 堆叠卡需要稳定高度：首次加载给白色圈占位，不缩成 0。
      return const HeroCard(
        padding: EdgeInsets.all(20),
        child: SizedBox(
          height: 130,
          child: Center(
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
