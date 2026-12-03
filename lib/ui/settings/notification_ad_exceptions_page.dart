import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

import '../../data/services/notification_ad_exceptions.dart';
import '../common/hero_kit.dart';

/// 管理“来源应用 + 例外词”组合。
///
/// 命中例外词时只放行营销词过滤，金额、未支付提醒与交易状态仍按原规则判断。
class NotificationAdExceptionsPage extends StatefulWidget {
  const NotificationAdExceptionsPage({super.key});

  @override
  State<NotificationAdExceptionsPage> createState() =>
      _NotificationAdExceptionsPageState();
}

class _NotificationAdExceptionsPageState
    extends State<NotificationAdExceptionsPage> {
  static const _knownApps = <String, String>{
    'com.tencent.mm': '微信支付',
    'com.eg.android.AlipayGphone': '支付宝',
    'com.tencent.mobileqq': 'QQ 钱包',
    'com.unionpay': '云闪付',
    'com.paypal.android.p2pmobile': 'PayPal',
    'com.google.android.apps.walletnfcrel': 'Google Pay',
    'com.samsung.android.spay': 'Samsung Pay',
  };

  Map<String, List<String>> _rules = const {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rules = await NotificationAdExceptions.load();
    if (!mounted) return;
    setState(() {
      _rules = rules;
      _loading = false;
    });
  }

  Future<void> _save(Map<String, List<String>> rules) async {
    final saved = await NotificationAdExceptions.save(rules);
    if (!mounted) return;
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('保存失败，请稍后重试')),
      );
      return;
    }
    setState(() => _rules = NotificationAdExceptions.copy(rules));
  }

  Future<void> _edit([String? packageName]) async {
    final result = await showDialog<MapEntry<String, List<String>>>(
      context: context,
      builder: (_) => _RuleEditorDialog(
        knownApps: _knownApps,
        initialPackage: packageName,
        initialKeywords: packageName == null ? null : _rules[packageName],
        existingPackages: _rules.keys.toSet(),
      ),
    );
    if (result == null) return;
    if (result.key != packageName && _rules.containsKey(result.key)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_appLabel(result.key)}已经有例外配置')),
      );
      return;
    }
    final next = NotificationAdExceptions.copy(_rules);
    if (packageName != null && packageName != result.key) {
      next.remove(packageName);
    }
    next[result.key] = result.value;
    await _save(next);
  }

  Future<void> _remove(String packageName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除这条例外？'),
        content: Text(
          '${_appLabel(packageName)}将恢复普通营销词过滤。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final next = NotificationAdExceptions.copy(_rules)..remove(packageName);
    await _save(next);
  }

  String _appLabel(String packageName) =>
      _knownApps[packageName] ?? packageName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final packages = _rules.keys.toList()
      ..sort((a, b) => _appLabel(a).compareTo(_appLabel(b)));
    return Scaffold(
      appBar: AppBar(title: const Text('应用识别例外')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: <Widget>[
                const HeroCard(
                  padding: EdgeInsets.fromLTRB(18, 16, 18, 17),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _HeroIcon(),
                      SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '让真实账单绕过营销词',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 5),
                            Text(
                              '仅对指定应用生效。金额、待支付提醒和交易状态仍按原规则判断。',
                              style: TextStyle(
                                color: Color(0xD9FFFFFF),
                                fontSize: 12.5,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '已配置 ${packages.length} 个应用',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _edit(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('添加例外'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (packages.isEmpty)
                  _EmptyState(onAdd: () => _edit())
                else
                  MiuixCard(
                    cornerRadius: 16,
                    child: Column(
                      children: <Widget>[
                        for (var i = 0; i < packages.length; i++) ...<Widget>[
                          _ExceptionTile(
                            packageName: packages[i],
                            appName: _appLabel(packages[i]),
                            keywords: _rules[packages[i]] ?? const <String>[],
                            onEdit: () => _edit(packages[i]),
                            onDelete: () => _remove(packages[i]),
                          ),
                          if (i != packages.length - 1)
                            Divider(
                              height: 1,
                              indent: 58,
                              color:
                                  scheme.outlineVariant.withValues(alpha: 0.55),
                            ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                Text(
                  '示例：为支付宝添加“积分”后，含金额和“积分”的通知即使同时出现“限时”等营销词，也会继续进入解析。',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.55,
                  ),
                ),
              ],
            ),
    );
  }
}

class _HeroIcon extends StatelessWidget {
  const _HeroIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.17),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.filter_alt_off_outlined,
          color: Colors.white, size: 21),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MiuixCard(
      cornerRadius: 16,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
        child: Column(
          children: <Widget>[
            Icon(Icons.tune, size: 32, color: scheme.onSurfaceVariant),
            const SizedBox(height: 10),
            Text('还没有应用例外', style: TextStyle(color: scheme.onSurface)),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: onAdd, child: const Text('添加第一条')),
          ],
        ),
      ),
    );
  }
}

class _ExceptionTile extends StatelessWidget {
  const _ExceptionTile({
    required this.packageName,
    required this.appName,
    required this.keywords,
    required this.onEdit,
    required this.onDelete,
  });

  final String packageName;
  final String appName;
  final List<String> keywords;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onEdit,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 13, 6, 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.apps_rounded,
                  size: 19, color: Color(0xFFF59E0B)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    appName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    packageName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: keywords
                        .map((word) => _KeywordChip(word: word))
                        .toList(),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: '更多操作',
              onSelected: (value) {
                if (value == 'edit') onEdit();
                if (value == 'delete') onDelete();
              },
              itemBuilder: (_) => const <PopupMenuEntry<String>>[
                PopupMenuItem(value: 'edit', child: Text('编辑')),
                PopupMenuItem(value: 'delete', child: Text('删除')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _KeywordChip extends StatelessWidget {
  const _KeywordChip({required this.word});

  final String word;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B).withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        word,
        style: const TextStyle(
          color: Color(0xFFB86A00),
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _RuleEditorDialog extends StatefulWidget {
  const _RuleEditorDialog({
    required this.knownApps,
    required this.initialPackage,
    required this.initialKeywords,
    required this.existingPackages,
  });

  final Map<String, String> knownApps;
  final String? initialPackage;
  final List<String>? initialKeywords;
  final Set<String> existingPackages;

  @override
  State<_RuleEditorDialog> createState() => _RuleEditorDialogState();
}

class _RuleEditorDialogState extends State<_RuleEditorDialog> {
  static const _custom = '__custom__';

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _packageController;
  late final TextEditingController _keywordsController;
  late String _selectedApp;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPackage;
    _selectedApp = initial != null && widget.knownApps.containsKey(initial)
        ? initial
        : _custom;
    _packageController = TextEditingController(text: initial ?? '');
    _keywordsController = TextEditingController(
      text: widget.initialKeywords?.join('，') ?? '',
    );
  }

  @override
  void dispose() {
    _packageController.dispose();
    _keywordsController.dispose();
    super.dispose();
  }

  String get _packageName =>
      _selectedApp == _custom ? _packageController.text.trim() : _selectedApp;

  List<String> get _keywords => _keywordsController.text
      .split(RegExp(r'[,，;；\s]+'))
      .map((word) => word.trim())
      .where((word) => word.isNotEmpty)
      .toSet()
      .toList();

  String? _packageConflict(String? packageName) {
    if (packageName == null ||
        packageName == widget.initialPackage ||
        !widget.existingPackages.contains(packageName)) {
      return null;
    }
    return '该应用已经有例外配置';
  }

  void _submit() {
    if (_formKey.currentState?.validate() != true) return;
    final keywords = _keywords;
    if (keywords.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('至少填写一个例外词')),
      );
      return;
    }
    Navigator.of(context).pop(MapEntry(_packageName, keywords));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initialPackage == null ? '添加应用例外' : '编辑应用例外'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DropdownButtonFormField<String>(
                initialValue: _selectedApp,
                decoration: const InputDecoration(
                  labelText: '来源应用',
                  border: OutlineInputBorder(),
                ),
                items: <DropdownMenuItem<String>>[
                  for (final entry in widget.knownApps.entries)
                    DropdownMenuItem(
                        value: entry.key, child: Text(entry.value)),
                  const DropdownMenuItem(
                    value: _custom,
                    child: Text('自定义应用（填写包名）'),
                  ),
                ],
                validator: (value) =>
                    value == _custom ? null : _packageConflict(value),
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _selectedApp = value);
                },
              ),
              if (_selectedApp == _custom) ...<Widget>[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _packageController,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: '应用包名',
                    hintText: '例如 com.example.wallet',
                    helperText: '可在应用的“应用信息”中查看包名',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final package = value?.trim() ?? '';
                    if (!package.contains('.')) return '请输入有效的应用包名';
                    if (package.contains(RegExp(r'\s'))) return '包名不能包含空格';
                    return _packageConflict(package);
                  },
                ),
              ],
              const SizedBox(height: 14),
              TextFormField(
                controller: _keywordsController,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: '例外词',
                  hintText: '例如：积分，到账',
                  helperText: '用逗号或空格分隔，命中任意一个即可放行',
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                    (value?.trim().isEmpty ?? true) ? '请填写例外词' : null,
              ),
              const SizedBox(height: 12),
              Text(
                '例外词只绕过营销词过滤。待支付、失败、处理中等状态不会被强制入账。',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}
