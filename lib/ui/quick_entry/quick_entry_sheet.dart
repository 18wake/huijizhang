import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_icons.dart';
import '../../core/constants/categories.dart';
import '../../data/models/transaction.dart';
import '../../data/repositories/account_book_repository.dart';
import '../../data/repositories/wallet_repository.dart';
import '../../data/services/ai_service.dart';
import '../../state/custom_categories.dart';
import '../../state/home_controller.dart';
import '../common/app_menu.dart';
import '../common/app_toast.dart';

/// 快速记账弹窗：「分类网格 + 数字键盘」，弹窗内完成记一笔 / 编辑，
/// 不跳转新页面，提升记账效率。
Future<void> showQuickEntrySheet(BuildContext context, {Transaction? editing}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => QuickEntrySheet(editing: editing),
  );
}

class QuickEntrySheet extends StatefulWidget {
  const QuickEntrySheet({super.key, this.editing});

  /// 非空表示编辑模式
  final Transaction? editing;

  @override
  State<QuickEntrySheet> createState() => _QuickEntrySheetState();
}

class _QuickEntrySheetState extends State<QuickEntrySheet> {
  late int _type = widget.editing?.type ?? TxType.expense;
  late CategoryDef _category = _resolveInitialCategory();

  /// 编辑模式回填原分类（含用户自定义分类）；新增模式默认「餐饮」。
  CategoryDef _resolveInitialCategory() {
    final editing = widget.editing;
    if (editing == null) {
      return AppCategories.expense.first;
    }
    final found = AppCategories.find(
      editing.categoryIcon,
      editing.categoryName,
    );
    return found ??
        CategoryDef(
          editing.categoryIcon,
          editing.categoryName,
          AppCategories.iconOf(editing.categoryIcon),
          editing.type,
        );
  }

  final TextEditingController _noteController = TextEditingController();
  String _amount = '';
  bool _saving = false;

  // ==== 钱包（问题钱包（问题①②）：选择支付钱包，可新建 ====
  List<String> _walletNames = const ['微信钱包', '支付宝钱包'];
  String _walletName = '';

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    if (editing != null) {
      _noteController.text = editing.note ?? '';
      _amount = editing.amount.toStringAsFixed(2);
    }
    _loadWallets(editing?.wallet ?? '');
  }

  Future<void> _loadWallets(String preferred) async {
    try {
      final list = await WalletRepository.instance.list();
      final names = [for (final w in list) w.name];
      if (names.isEmpty) return;
      if (!mounted) return;
      setState(() {
        _walletNames = names;
        _walletName = preferred.isNotEmpty && names.contains(preferred)
            ? preferred
            : names.first;
      });
    } catch (_) {
      // 读不到钱包表就用内置两项，绝不影响记账
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF171C24) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : const Color(0xFFE6EAF0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _header(context),
              const SizedBox(height: 12),
              _amountDisplay(context),
              const SizedBox(height: 12),
              _noteField(context),
              const SizedBox(height: 12),
              _walletSection(context),
              const SizedBox(height: 12),
              _categoryGrid(context),
              const SizedBox(height: 12),
              _keypad(context),
              const SizedBox(height: 12),
              _saveButton(context),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------- 头部：类型切换
  Widget _header(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        for (var index = 0; index < TxType.labels.length; index++) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => setState(() {
                _type = index;
                _category = AppCategories.of(index).first;
              }),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: _type == index
                      ? scheme.primaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _type == index
                        ? scheme.primary
                        : (isDark ? Colors.white24 : const Color(0xFFE6EAF0)),
                  ),
                ),
                child: Text(
                  TxType.labels[index],
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        _type == index ? FontWeight.w600 : FontWeight.w400,
                    color: _type == index
                        ? scheme.primary
                        : (isDark ? Colors.white54 : const Color(0xFF98A2B3)),
                  ),
                ),
              ),
            ),
          ),
        ],
        const Spacer(),
        IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close, size: 20),
          tooltip: '关闭',
        ),
      ],
    );
  }

  // ------------------------------------------------------- 金额显示
  Widget _amountDisplay(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0x0DFFFFFF) : const Color(0xFFF4F6F9),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: <Widget>[
          Text(
            '¥',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _amount.isEmpty ? '0.00' : _amount,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: _amount.isEmpty
                    ? (isDark ? Colors.white24 : const Color(0xFFC3CAD5))
                    : (isDark ? Colors.white : const Color(0xFF1F2733)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------- 备注
  Widget _noteField(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TextField(
      controller: _noteController,
      maxLength: 40,
      decoration: InputDecoration(
        counterText: '',
        hintText: '写点备注（可选）',
        hintStyle: TextStyle(
          color: isDark ? Colors.white38 : const Color(0xFFB6BEC9),
        ),
        prefixIcon: Icon(
          Icons.edit_outlined,
          size: 20,
          color: isDark ? Colors.white38 : const Color(0xFFB6BEC9),
        ),
        filled: true,
        fillColor:
            isDark ? const Color(0x0DFFFFFF) : const Color(0xFFF4F6F9),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }

  // ------------------------------------------------------- 分类网格
  // ------------------------------------------------------- 钱包选择（问题①②）
  Widget _walletSection(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '钱包',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white54 : const Color(0xFF8A94A3),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final name in _walletNames)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _walletChip(name, scheme, isDark),
                ),
              _newWalletChip(scheme, isDark),
            ],
          ),
        ),
      ],
    );
  }

  Widget _walletChip(String name, ColorScheme scheme, bool isDark) {
    final selected = _walletName == name;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _walletName = name),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected
              ? const Color(0xFF2E7D6B)
              : (isDark
                  ? const Color(0x14FFFFFF)
                  : const Color(0xFFEAF6F1)),
          border: Border.all(
            color: selected
                ? const Color(0xFF2E7D6B)
                : (isDark
                    ? Colors.white12
                    : const Color(0x00000000)),
            width: 1.6,
          ),
        ),
        child: Text(
          name,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? Colors.white
                : (isDark ? const Color(0xFF7FD4BF) : const Color(0xFF2E7D6B)),
          ),
        ),
      ),
    );
  }

  Widget _newWalletChip(ColorScheme scheme, bool isDark) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _createWallet,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.white24 : const Color(0xFFC9D2DC),
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, size: 16,
                color: isDark ? Colors.white70 : const Color(0xFF6B7684)),
            const SizedBox(width: 4),
            Text(
              '新建',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white70 : const Color(0xFF6B7684),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createWallet() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新建钱包'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 12,
          decoration: const InputDecoration(
            hintText: '钱包名称，如「现金」「银行卡」',
            counterText: '',
          ),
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
    if (name == null || name.isEmpty) return;
    await WalletRepository.instance.create(name);
    if (!mounted) return;
    setState(() {
      if (!_walletNames.contains(name)) {
        _walletNames = [..._walletNames, name];
      }
      _walletName = name;
    });
  }

  Widget _categoryGrid(BuildContext context) {
    final custom = context.watch<CustomCategories>().of(_type);
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 5,
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: 0.86,
      children: <Widget>[
        for (final def in <CategoryDef>[
          ...AppCategories.of(_type),
          ...custom,
        ])
          _categoryTile(context, def),
        _addCustomTile(context),
      ],
    );
  }

  /// 单个分类格子（内置分类 + 用户自定义分类通用）。
  Widget _categoryTile(BuildContext context, CategoryDef def) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final selected = _category.key == def.key;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _category = def),
      onLongPress: () => _categoryActions(context, def),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: selected
                  ? scheme.primary.withValues(alpha: 0.12)
                  : Colors.transparent,
              border: Border.all(
                color: selected ? scheme.primary : Colors.transparent,
                width: 1.6,
              ),
            ),
            child: CategoryIcon(
              name: CustomCategories.iconNameOfKey(def.key),
              size: 27,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            def.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: selected
                  ? scheme.primary
                  : (isDark ? Colors.white70 : const Color(0xFF5B6472)),
            ),
          ),
        ],
      ),
    );
  }

  /// 「自定义」格子：点击弹窗输入分类名，本地保存后立即可选。
  Widget _addCustomTile(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _addCustomCategory(context),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? Colors.white24 : const Color(0xFFD3D9E2),
              ),
            ),
            child: Icon(
              Icons.add,
              size: 21,
              color: isDark ? Colors.white54 : const Color(0xFF8A94A6),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '自定义',
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              color: scheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  /// 长按分类格子：动作单「更换图标 / 恢复默认图标 / 删除分类」。
  Future<void> _categoryActions(BuildContext context, CategoryDef def) async {
    final store = context.read<CustomCategories>();
    final isCustom = CustomCategories.isCustomKey(def.key);
    final hasOverride = !isCustom &&
        CustomCategories.iconNameOfKey(def.key) != AppIcons.nameOfCategory(def.key);
    final actions = <AppMenuAction>[
      const AppMenuAction(
        value: 'icon',
        label: '更换图标',
        icon: Icons.image_outlined,
        subtitle: '从图标库挑一个新图标',
      ),
      if (hasOverride)
        const AppMenuAction(
          value: 'reset',
          label: '恢复默认图标',
          icon: Icons.restart_alt_outlined,
        ),
      if (isCustom)
        const AppMenuAction(
          value: 'delete',
          label: '删除分类',
          icon: Icons.delete_outline,
          subtitle: '删除后新建账单时不再出现',
          danger: true,
        ),
    ];
    final action = await showAppActionSheet(
      context,
      title: def.name,
      actions: actions,
    );
    if (action == null || !context.mounted) {
      return;
    }
    if (action == 'icon') {
      await _changeCategoryIcon(context, def);
    } else if (action == 'reset') {
      await store.clearIconOverride(def.key);
      if (mounted) {
        setState(() {});
      }
    } else if (action == 'delete') {
      await _confirmDeleteCategory(context, def, store);
    }
  }

  /// 删除自定义分类（二次确认；已记的账单不受影响）。
  Future<void> _confirmDeleteCategory(
    BuildContext context,
    CategoryDef def,
    CustomCategories store,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('删除「${def.name}」分类？'),
        content: const Text('已记的账单不受影响，只是新建账单时不能再选这个分类。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              '删除',
              style: TextStyle(
                color: Theme.of(dialogContext).brightness == Brightness.dark
                    ? const Color(0xFFFF8178)
                    : const Color(0xFFE5484D),
              ),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    await store.remove(_type, def.name);
    if (mounted) {
      setState(() {
        if (_category.key == def.key) {
          _category = AppCategories.of(_type).first;
        }
      });
    }
  }

  /// 长按分类格子：更换该分类的彩色图标（内置 / 自定义通用）。
  Future<void> _changeCategoryIcon(BuildContext context, CategoryDef def) async {
    final store = context.read<CustomCategories>();
    final icon = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        String temp = CustomCategories.iconNameOfKey(def.key);
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text('更换「${def.name}」图标'),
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
    if (icon == null || !mounted) {
      return;
    }
    if (CustomCategories.isCustomKey(def.key)) {
      await store.add(_type, def.name, icon);
    } else {
      await store.setIconOverride(def.key, icon);
    }
    if (mounted) {
      setState(() {});
    }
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
            hintText: '描述你想要的图标，如：一只戴帽子的猫',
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

  Future<void> _addCustomCategory(BuildContext context) async {
    final nameController = TextEditingController();
    final store = context.read<CustomCategories>();
    String pickedIcon = AppIcons.fallback;
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('添加自定义分类'),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  controller: nameController,
                  autofocus: true,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText: '例如：打车、健身、宠物',
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  '选个图标',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 8),
                // 备用图库：全部彩色图标可选
                SizedBox(
                  height: 176,
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (final entry in AppIcons.gallery.entries)
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () =>
                                setDialogState(() => pickedIcon = entry.key),
                            child: Container(
                              width: 46,
                              height: 46,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: pickedIcon == entry.key
                                      ? Theme.of(dialogContext).colorScheme.primary
                                      : Colors.transparent,
                                  width: 2,
                                ),
                                color: Theme.of(dialogContext)
                                        .brightness ==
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
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                final text = nameController.text.trim();
                if (text.isNotEmpty) {
                  Navigator.of(dialogContext).pop((text, pickedIcon));
                }
              },
              child: const Text('添加'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) {
      return;
    }
    final (name, icon) = result;
    // 保存到本机并立即选中
    await store.add(_type, name, icon);
    if (!mounted) {
      return;
    }
    setState(() => _category = CustomCategories.customDef(_type, '$name|$icon'));
    nameController.dispose();
  }

  // ------------------------------------------------------- 数字键盘
  Widget _keypad(BuildContext context) {
    const rows = <List<String>>[
      <String>['1', '2', '3'],
      <String>['4', '5', '6'],
      <String>['7', '8', '9'],
      <String>['.', '0', '⌫'],
    ];
    return Column(
      children: <Widget>[
        for (final row in rows)
          Row(
            children: <Widget>[
              for (final key in row) Expanded(child: _key(context, key)),
            ],
          ),
      ],
    );
  }

  Widget _key(BuildContext context, String label) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _onKey(label),
      child: Container(
        height: 52,
        margin: const EdgeInsets.all(4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0x0DFFFFFF)
              : const Color(0xFFF4F6F9),
          borderRadius: BorderRadius.circular(12),
        ),
        child: label == '⌫'
            ? Icon(
                Icons.backspace_outlined,
                size: 22,
                color: isDark ? Colors.white70 : const Color(0xFF5B6472),
              )
            : Text(
                label,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : const Color(0xFF1F2733),
                ),
              ),
      ),
    );
  }

  void _onKey(String key) {
    setState(() {
      if (key == '⌫') {
        if (_amount.isNotEmpty) {
          _amount = _amount.substring(0, _amount.length - 1);
        }
        return;
      }
      if (key == '.') {
        if (_amount.contains('.')) {
          return;
        }
        _amount = _amount.isEmpty ? '0.' : '$_amount.';
        return;
      }
      final dot = _amount.indexOf('.');
      if (dot >= 0 && _amount.length - dot > 2) {
        return; // 最多两位小数
      }
      if (_amount.length >= 9) {
        return; // 金额长度上限
      }
      if (_amount == '0') {
        _amount = key;
        return;
      }
      _amount += key;
    });
  }

  // ------------------------------------------------------- 保存
  Widget _saveButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: MiuixButton(
        onPressed: _saving ? null : _save,
        colors: MiuixButtonDefaults.buttonColorsPrimary(context),
        cornerRadius: 16,
        insideMargin: EdgeInsets.zero,
        child: _saving
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : SizedBox(
                width: double.infinity,
                child: Center(
                  child: Text(
                    widget.editing == null ? '记一笔' : '保存修改',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.0,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final amount = double.tryParse(_amount.isEmpty ? '0' : _amount) ?? 0;
    if (amount <= 0) {
      AppToast.show(context, '请输入金额后再保存');
      return;
    }
    setState(() => _saving = true);

    final editing = widget.editing;
    final note = _noteController.text.trim();

    // 本地写入前先解析当前账本（多账本就绪；编辑时沿用原账本）
    final books = context.read<AccountBookRepository>();
    final controller = context.read<HomeController>();
    final toastOverlay = Overlay.of(context, rootOverlay: true);
    final navigator = Navigator.of(context);
    final int bookId;
    if (editing != null) {
      bookId = editing.accountBookId;
    } else {
      bookId = (await books.current())?.id ?? 1;
    }

    final tx = Transaction(
      id: editing?.id,
      amount: amount,
      type: _type,
      categoryIcon: _category.key,
      categoryName: _category.name,
      note: note.isEmpty ? null : note,
      billTime: editing?.billTime ?? DateTime.now(),
      accountBookId: bookId,
      reimburseStatus: editing?.reimburseStatus ?? 0,
      isInstallment: editing?.isInstallment ?? false,
      periodicBillId: editing?.periodicBillId,
      installmentNo: editing?.installmentNo,
      wallet: _walletName,
    );

    // 钱包落库（新建钱包持久化 + 同步给悬浮窗镜像）
    if (_walletName.isNotEmpty) {
      await WalletRepository.instance.create(_walletName);
    }
    // 本地事务写入 → 列表与月度汇总一起刷新
    await controller.saveTransaction(tx, editing: editing);
    AppToast.showIn(
      toastOverlay,
      widget.editing == null ? '已记一笔' : '已保存修改',
    );
    navigator.pop();
  }
}
