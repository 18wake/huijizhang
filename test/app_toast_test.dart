import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/ui/common/app_toast.dart';

/// AppToast 回归测试：修复「toast 弹出整屏变灰、几秒后消失」的 parent-data 崩溃。
///
/// 此 bug 根因：Positioned 被 IgnorePointer 包裹而非 Stack 直接子节点，
/// release 下 ParentData 类型断言失败 → OverlayEntry 整条变灰屏 ErrorWidget。
void main() {
  testWidgets('AppToast 显示胶囊、自动消失、无异常', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => AppToast.show(context, '已记一笔'),
                child: const Text('点我'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('点我'));
    await tester.pump();

    // toast 可见且没有触发任何构建异常（灰屏即异常产物）
    expect(find.text('已记一笔'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 胶囊不应铺满全屏：宽度小于屏幕
    final Size screen = tester.getSize(find.byType(Scaffold));
    final Size pill = tester.getSize(find.text('已记一笔').first);
    expect(pill.width, lessThan(screen.width));

    // 1.9s 超时 + 淡出后消失
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('已记一笔'), findsNothing);

    // 连发两条：第二条替换第一条，不残留不报错
    final BuildContext context = tester.element(find.text('点我'));
    AppToast.show(context, '第一条');
    await tester.pump();
    AppToast.show(context, '第二条');
    await tester.pump();
    expect(find.text('第二条'), findsOneWidget);
    expect(find.text('第一条'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('第二条'), findsNothing);
  });
}
