import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sq;

import 'core/theme/app_theme.dart';
import 'data/repositories/account_book_repository.dart';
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

/// 首启门禁（问题④）：首次安装先过「开始页」（两项权限就绪才进软件），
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
        ChangeNotifierProvider<BooksController>(
          create: (context) =>
              BooksController(context.read<AccountBookRepository>())..load(),
        ),
        ChangeNotifierProvider<AutoRecordController>(
          create: (context) => AutoRecordController(
            context.read<TransactionRepository>(),
            context.read<AccountBookRepository>(),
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
          home: const AppGate(),
        ),
      ),
    );
  }
}
