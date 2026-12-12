import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sq;

import 'core/theme/app_theme.dart';
import 'data/repositories/account_book_repository.dart';
import 'data/repositories/budget_repository.dart';
import 'data/repositories/periodic_bill_repository.dart';
import 'data/repositories/savings_plan_repository.dart';
import 'data/repositories/transaction_repository.dart';
import 'data/services/hitokoto_service.dart';
import 'state/auto_record_controller.dart';
import 'state/books_controller.dart';
import 'state/custom_categories.dart';
import 'state/home_controller.dart';
import 'state/settings_controller.dart';
import 'ui/home/home_page.dart';
import 'ui/onboarding/onboarding_page.dart';

/// 密码锁门禁：开启后冷启动必须先验证 4 位密码；App 退到后台超过 60 秒
/// 再回来也重新上锁。未开启 / 未设置密码时直接放行。
class LockGate extends StatefulWidget {
  const LockGate({super.key});

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool _unlocked = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final paused = _pausedAt;
      _pausedAt = null;
      if (paused != null &&
          DateTime.now().difference(paused) > const Duration(seconds: 60) &&
          mounted) {
        setState(() => _unlocked = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final pin = settings.lockPin ?? '';
    final needLock = settings.lockEnabled && pin.length == 4;
    if (!needLock || _unlocked) return const AppGate();
    return LockScreen(
      pin: pin,
      onVerified: () => setState(() => _unlocked = true),
    );
  }
}

/// 锁屏页：4 位数字密码，输满自动校验；错误清空重输。
class LockScreen extends StatefulWidget {
  const LockScreen({
    super.key,
    required this.pin,
    required this.onVerified,
  });

  final String pin;
  final VoidCallback onVerified;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String value) {
    if (value.length != 4) return;
    if (value == widget.pin) {
      widget.onVerified();
      return;
    }
    setState(() {
      _error = '密码不正确，请重试';
      _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset(
                    'assets/icons/app_icon.png',
                    width: 72,
                    height: 72,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  '汇记账',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  '请输入 4 位数字密码',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    obscureText: true,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    style: const TextStyle(fontSize: 22, letterSpacing: 8),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: '••••',
                      errorText: _error,
                      prefixIcon: const Icon(Icons.lock_outline, size: 20),
                    ),
                    onChanged: (value) {
                      if (_error != null) setState(() => _error = null);
                      if (value.length == 4) _submit(value);
                    },
                    onSubmitted: _submit,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 首次启动先完成权限用途与外观引导，可选择先手动记账，
/// 之后每次启动直接进主页。
class AppGate extends StatefulWidget {
  const AppGate({super.key});

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> {
  bool? _done;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    bool done = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      done = prefs.getBool(OnboardingPage.prefsKey) ?? false;
    } catch (_) {
      // 读不出偏好时放行，绝不把用户卡在门外
      done = true;
    }
    if (mounted) {
      setState(() => _done = done);
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _done;
    if (done == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!done) {
      return OnboardingPage(onComplete: () => setState(() => _done = true));
    }
    return const HomePage();
  }
}

/// App 根组件：Provider 装配 + 明暗主题切换。
class QianjiApp extends StatelessWidget {
  const QianjiApp({
    super.key,
    required this.database,
    required this.settings,
    required this.customCategories,
    required this.hitokoto,
  });

  /// 本机 SQLite 数据库句柄（由 main 预热）
  final sq.Database database;
  final SettingsController settings;
  final CustomCategories customCategories;
  final HitokotoService hitokoto;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsController>.value(value: settings),
        ChangeNotifierProvider<CustomCategories>.value(
          value: customCategories,
        ),
        ChangeNotifierProvider<HitokotoService>.value(
          value: hitokoto,
        ),
        Provider<TransactionRepository>(
          create: (_) => TransactionRepository(database),
        ),
        Provider<AccountBookRepository>(
          create: (_) => AccountBookRepository(database),
        ),
        Provider<PeriodicBillRepository>(
          create: (_) => PeriodicBillRepository(database),
        ),
        Provider<SavingsPlanRepository>(
          create: (_) => SavingsPlanRepository(database),
        ),
        Provider<BudgetRepository>(
          create: (_) => BudgetRepository(database),
        ),
        ChangeNotifierProvider<BooksController>(
          create: (context) =>
              BooksController(context.read<AccountBookRepository>())..load(),
        ),
        ChangeNotifierProvider<AutoRecordController>(
          create: (context) => AutoRecordController(
            context.read<TransactionRepository>(),
            context.read<AccountBookRepository>(),
            syncOverlayCategories: customCategories.importOverlayCategories,
          ),
        ),
        ChangeNotifierProvider<HomeController>(
          create: (context) {
            final books = context.read<BooksController>();
            final home = HomeController(
              context.read<TransactionRepository>(),
              bookId: books.currentBookId,
            )..loadMonth(DateTime.now());
            // 主页始终对齐「当前账本」：账本加载完成 / 切换 / 增删后自动重载
            books.addListener(() {
              if (books.currentBookId != home.bookId) {
                home.setBook(books.currentBookId);
              }
            });
            // 自动记账实时入账后刷新首页账单（问题4）
            context.read<AutoRecordController>().afterSync = home.refresh;
            return home;
          },
        ),
      ],
      child: Consumer<SettingsController>(
        builder: (context, settings, _) => MaterialApp(
          title: '汇记账',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: settings.themeMode,
          // miuix 主题随明暗模式切换（HyperOS 风格组件库）
          builder: (context, child) {
            final brightness = Theme.of(context).brightness;
            return MiuixTheme(
              data: brightness == Brightness.dark
                  ? MiuixThemeData.dark()
                  : MiuixThemeData.light(),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: const LockGate(),
        ),
      ),
    );
  }
}
