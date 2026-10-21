import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/services/auto_record_service.dart';
import '../common/app_toast.dart';

/// 开始页（问题④）：首次安装进入，指导用户跳系统设置开启两项权限，
/// **权限检查完毕才能进入软件**。
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.onComplete});

  /// 两项权限齐备后回调（由 AppGate 切换到主页）。
  final VoidCallback onComplete;

  static const String prefsKey = 'onboarding_done';

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with WidgetsBindingObserver {
  bool _listener = false;
  bool _overlay = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从系统设置返回后自动复查
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    bool listener = false;
    bool overlay = false;
    try {
      listener = await AutoRecordService.isListenerEnabled();
      overlay = await AutoRecordService.isOverlayEnabled();
    } catch (_) {
      // 通道异常按未授权处理
    }
    if (!mounted) return;
    setState(() {
      _listener = listener;
      _overlay = overlay;
      _checked = true;
    });
    if (listener && overlay) {
      AppToast.showRoot('两项权限已就绪 ✓');
    }
  }

  Future<void> _enter() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(OnboardingPage.prefsKey, true);
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ready = _listener && _overlay;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
          children: <Widget>[
            const SizedBox(height: 12),
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.asset(
                  'assets/icons/app_icon.png',
                  width: 88,
                  height: 88,
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Center(
              child: Text(
                '欢迎使用汇记账',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                '本地离线记账 · 无广告 · 数据只存本机\n开始前请开启下面两项权限，自动记账才能正常工作',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.6,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 22),
            _PermissionCard(
              icon: Icons.notifications_active_outlined,
              title: '通知读取权限',
              desc: '读取微信 / 支付宝 / 银行的支付通知，自动识别入账',
              granted: _listener,
              onOpen: AutoRecordService.openListenerSettings,
              onCheck: _refresh,
            ),
            const SizedBox(height: 12),
            _PermissionCard(
              icon: Icons.picture_in_picture_alt_outlined,
              title: '悬浮窗权限',
              desc: '支付到达时弹出确认弹窗，选好分类再入账',
              granted: _overlay,
              onOpen: AutoRecordService.openOverlaySettings,
              onCheck: _refresh,
            ),
            const SizedBox(height: 26),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: ready ? _enter : null,
              child: Text(
                ready ? '进入汇记账' : '请先开启上面两项权限',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                _checked
                    ? (ready
                        ? '权限检查完毕，可以开始使用了'
                        : '开启后回到本页会自动复查，无需手动操作')
                    : '正在检查权限…',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 权限卡片：图标 + 标题 + 说明 + 状态徽标 + 「去开启 / 重新检查」。
class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.desc,
    required this.granted,
    required this.onOpen,
    required this.onCheck,
  });

  final IconData icon;
  final String title;
  final String desc;
  final bool granted;
  final Future<void> Function() onOpen;
  final Future<void> Function() onCheck;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MiuixCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 22, color: scheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _StatusBadge(granted: granted),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              desc,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(38),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: onOpen,
                    child: const Text('去开启'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(38),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: onCheck,
                    child: const Text('重新检查'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.granted});

  final bool granted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = granted ? Colors.green : scheme.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        granted ? '已开启' : '未开启',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
