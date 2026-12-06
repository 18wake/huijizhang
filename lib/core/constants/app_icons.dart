import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../data/services/ai_service.dart';
import 'line_category_icons.dart';

/// 图标包：同一套图标 key，两套视觉。
enum IconPack {
  /// 彩色经典：Fluent Emoji Flat（MIT），全彩扁平。
  fluent,

  /// 简约浅蓝：Material Symbols（Apache 2.0），单色填充 + 浅蓝着色。
  material,

  /// 清晰线条：蓝色描边。
  line,
}

/// 彩色图标库（0.6.x）：[Fluent Emoji Flat](https://github.com/microsoft/fluentui-emoji)
/// （MIT 许可，经 Iconify 整理为 `fluent-emoji-flat` 集）。
///
/// 全部 SVG 已打包进 `assets/icons/fluent/`，离线可用；
/// 分类图标、抽屉菜单、顶栏动作统一走这里，备用图库给自定义分类挑图标。
///
/// 0.7.0 起支持图标包切换（设置·外观）：Material 包覆盖内置分类 / 菜单 /
/// 顶栏全部 key，其余图标（备用图库、品牌）自动回退 fluent 包。
class AppIcons {
  AppIcons._();

  /// 资产目录。
  static const String _dir = 'assets/icons/fluent';

  /// Material 图标包目录（文件名与 fluent 同 key）。
  static const String _materialDir = 'assets/icons/material';

  /// 兜底图标（未知 key）。
  static const String fallback = 'star';

  /// 当前图标包（全局；切换时通知所有监听处原地重绘）。
  static final ValueNotifier<IconPack> packNotifier =
      ValueNotifier<IconPack>(IconPack.fluent);

  static IconPack get pack => packNotifier.value;

  /// Material 包默认着色：浅蓝（与 App 主色同族）。
  static const Color materialTint = Color(0xFF64B5F6);
  static const Color lineTint = Color(0xFF2150DD);

  /// Material 包覆盖的图标 key（其余 key 走 fluent 包回退）。
  static const Set<String> materialCovered = <String>{
    // 分类 · 支出
    'hamburger', 'bus', 'shopping-bags', 'video-game', 'house',
    'shopping-cart', 'mobile-phone', 'hospital', 'graduation-cap',
    'wrapped-gift', 'cat', 'red-question-mark',
    // 分类 · 收入 / 转账
    'money-bag', 'trophy', 'chart-increasing', 'red-envelope', 'briefcase',
    'plus', 'left-right-arrow', 'credit-card', 'atm-sign',
    // 功能
    'bar-chart', 'receipt', 'calendar', 'pig-face', 'books',
    'magnifying-glass-tilted-left', 'memo', 'gear', 'coin', 'gem-stone',
  };

  /// [name] 在当前包下是否有专属资产（决定是否回退 fluent）。
  static bool coveredByPack(String name) =>
      pack == IconPack.material && materialCovered.contains(name);

  static String? lineSvg(String name, {IconPack? iconPack}) {
    if ((iconPack ?? pack) != IconPack.line) return null;
    final path = lineCategoryPaths[name];
    if (path == null) return null;
    return '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">'
        '<path d="$path" fill="none" stroke="#000" stroke-width="1.7" stroke-linecap="round" '
        'stroke-linejoin="round"/></svg>';
  }

  static Color? tintOf(String name, {IconPack? iconPack}) =>
      brandColors[name] ??
      switch (iconPack ?? pack) {
        IconPack.line when lineCategoryPaths.containsKey(name) => lineTint,
        IconPack.material when materialCovered.contains(name) => materialTint,
        _ => null,
      };

  /// 品牌图标目录（微信支付 / 支付宝，simple-icons CC0-1.0）。
  static const String _brandDir = 'assets/icons/brands';

  /// 品牌默认色：微信绿 / 支付宝蓝。
  static const Map<String, Color> brandColors = <String, Color>{
    'brand-wechat': Color(0xFF07C160),
    'brand-alipay': Color(0xFF1677FF),
  };

  /// 图标资产路径（brand-* 走品牌目录；material 包下已覆盖的 key 走
  /// material 目录；其余走 fluent 图库）。
  static String asset(String name, {IconPack? iconPack}) {
    if (name.startsWith('brand-')) {
      return '$_brandDir/${name.substring(6)}.svg';
    }
    if ((iconPack ?? pack) == IconPack.material &&
        materialCovered.contains(name)) {
      return '$_materialDir/$name.svg';
    }
    return '$_dir/$name.svg';
  }

  /// 内置分类 key → 图标名。
  static const Map<String, String> category = <String, String>{
    'restaurant': 'hamburger',
    'bus': 'bus',
    'shopping': 'shopping-bags',
    'game': 'video-game',
    'home': 'house',
    'daily': 'shopping-cart',
    'phone': 'mobile-phone',
    'medical': 'hospital',
    'education': 'graduation-cap',
    'gift': 'wrapped-gift',
    'pet': 'cat',
    'other_expense': 'red-question-mark',
    'salary': 'money-bag',
    'bonus': 'trophy',
    'invest': 'chart-increasing',
    'redpacket': 'red-envelope',
    'parttime': 'briefcase',
    'other_income': 'plus',
    'transfer': 'left-right-arrow',
    'repay': 'credit-card',
    'withdraw': 'atm-sign',
  };

  /// 抽屉菜单图标名。
  static const Map<String, String> menu = <String, String>{
    'books': 'books',
    'reimburse': 'receipt',
    'search': 'magnifying-glass-tilted-left',
    'periodic': 'calendar',
    'savings': 'pig-face',
    'feedback': 'memo',
    'settings': 'gear',
  };

  /// 顶栏动作图标名。
  /// stats = bar-chart 柱状图（用户从 79 图标一览中选定 #5）。
  /// budget = receipt 票据（用户从图标总览中自选）。
  static const Map<String, String> action = <String, String>{
    'budget': 'receipt',
    'calendar': 'calendar',
    'stats': 'bar-chart',
  };

  /// 备用图库（自定义分类挑图标）：图标名 → 展示名。
  static const Map<String, String> gallery = <String, String>{
    'hamburger': '汉堡',
    'bento-box': '便当',
    'pizza': '披萨',
    'sushi': '寿司',
    'doughnut': '甜甜圈',
    'cookie': '饼干',
    'popcorn': '爆米花',
    'red-apple': '苹果',
    'leafy-green': '蔬菜',
    'hot-beverage': '咖啡茶饮',
    'beer-mug': '啤酒',
    'birthday-cake': '蛋糕',
    'fish': '鱼',
    'bus': '公交',
    'taxi': '出租车',
    'automobile': '汽车',
    'airplane': '飞机',
    'bed': '住宿',
    'house': '房子',
    'shopping-bags': '购物袋',
    'shopping-cart': '购物车',
    'delivery-truck': '快递',
    'dollar-banknote': '钞票',
    'money-bag': '钱袋',
    'pig-face': '存钱罐',
    'credit-card': '银行卡',
    'atm-sign': '取款机',
    'red-envelope': '红包',
    'trophy': '奖杯',
    'chart-increasing': '上涨',
    'chart-decreasing': '下跌',
    'left-right-arrow': '转账',
    'briefcase': '工作',
    'mobile-phone': '手机',
    'telephone': '座机',
    'television': '电视',
    'camera': '相机',
    'video-game': '游戏',
    'joystick': '手柄',
    'movie-camera': '电影',
    'musical-note': '音乐',
    'soccer-ball': '运动',
    'person-lifting-weights': '健身',
    'running-shoe': '鞋子',
    't-shirt': '上衣',
    'dress': '裙子',
    'lipstick': '美妆',
    'barber-pole': '理发',
    'hospital': '医院',
    'wrapped-gift': '礼物',
    'party-popper': '聚会',
    'red-heart': '爱心',
    'star': '星星',
    'sunflower': '鲜花',
    'sun-behind-cloud': '天气',
    'droplet': '水费',
    'high-voltage': '电费',
    'light-bulb': '灯泡',
    'hammer-and-wrench': '工具',
    'graduation-cap': '学习',
    'open-book': '书籍',
    'notebook': '笔记',
    'books': '书架',
    'memo': '便签',
    'receipt': '票据',
    'calendar': '日历',
    'baby': '母婴',
    'cat': '猫咪',
    'dog': '狗狗',
    'world-map': '旅行',
    'magnifying-glass-tilted-left': '搜索',
    'magnifying-glass-tilted-right': '查找',
    'white-question-mark': '问号',
    'red-question-mark': '其他',
    'plus': '加号',
    'gear': '设置',
    'money-with-wings': '花钱',
    'bar-chart': '统计',
    'coin': '硬币',
    'brand-wechat': '微信支付',
    'brand-alipay': '支付宝',
  };

  /// 分类 key → 图标名（含兜底）。
  static String nameOfCategory(String? key) => category[key ?? ''] ?? fallback;

  /// 图标名是否存在于图库（含品牌图标、AI 生成图标）。
  static bool has(String name) =>
      name.startsWith('brand-') ||
      name.startsWith(AiIconRegistry.prefix) ||
      name.startsWith(AiIconRegistry.pendingPrefix) ||
      gallery.containsKey(name);
}

/// 彩色图标渲染：SVG 资产，找不到时兜底灰色圆点。
class CategoryIcon extends StatelessWidget {
  const CategoryIcon({
    super.key,
    required this.name,
    this.size = 22,
    this.color,
    this.iconPack,
    this.lineBadge = false,
  });

  /// 图标名（AppIcons.gallery 的 key）。
  final String name;

  final double size;

  /// 单色着色：品牌图标（brand-*）默认用品牌色，其余不着色。
  final Color? color;
  final IconPack? iconPack;
  final bool lineBadge;

  @override
  Widget build(BuildContext context) {
    // AI 生成图标：'ai:<id>' / 'ai-pending:<id>' 从注册表取 SVG 源码渲染。
    // 占位名在生成完成前显示星形，resolvePending 后经 revision 通知原地换成成品。
    if (name.startsWith(AiIconRegistry.prefix) ||
        name.startsWith(AiIconRegistry.pendingPrefix)) {
      return ValueListenableBuilder<int>(
        valueListenable: AiIconRegistry.revision,
        builder: (context, _, __) {
          final svg = AiIconRegistry.svgOf(name);
          if (svg != null) {
            return SvgPicture.string(
              svg,
              width: size,
              height: size,
              colorFilter: color == null
                  ? null
                  : ColorFilter.mode(color!, BlendMode.srcIn),
            );
          }
          return Icon(Icons.auto_awesome,
              size: size, color: color ?? const Color(0xFF2F6BFF));
        },
      );
    }
    // 内置图库：监听图标包切换，切包时全部原地换成新包资产。
    final resolved = AppIcons.has(name) ? name : AppIcons.fallback;
    final pack = iconPack;
    if (pack != null) return _buildBuiltIn(context, resolved, pack);
    return ValueListenableBuilder<IconPack>(
      valueListenable: AppIcons.packNotifier,
      builder: (context, pack, _) => _buildBuiltIn(context, resolved, pack),
    );
  }

  Widget _buildBuiltIn(BuildContext context, String resolved, IconPack pack) {
    final line = AppIcons.lineSvg(resolved, iconPack: pack);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = color ??
        (line != null && dark
            ? const Color(0xFF99B3FF)
            : AppIcons.tintOf(resolved, iconPack: pack));
    final filter =
        tint == null ? null : ColorFilter.mode(tint, BlendMode.srcIn);
    if (line != null) {
      if (!lineBadge) {
        return SvgPicture.string(line,
            width: size, height: size, colorFilter: filter);
      }
      return Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: dark ? const Color(0xFF1D2D50) : const Color(0xFFE8EEFF)),
          child: SvgPicture.string(line,
              width: size * .56, height: size * .56, colorFilter: filter));
    }
    return SvgPicture.asset(
      AppIcons.asset(resolved, iconPack: pack),
      width: size,
      height: size,
      colorFilter: filter,
      placeholderBuilder: (_) => SizedBox(
        width: size,
        height: size,
        child: const Center(
          child: SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
    );
  }
}
