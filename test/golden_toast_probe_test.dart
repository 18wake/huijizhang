import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/ui/common/app_toast.dart';

void main() {
  testWidgets('golden: toast / button / empty state', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 模拟保存按钮（蓝色块 + 白字）
            SizedBox(
              width: 342,
              height: 52,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF2F6BFF),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: Text('记一笔', style: TextStyle(fontSize: 16, height: 1.0, fontWeight: FontWeight.w600, color: Colors.white)),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('背景文字参考', style: TextStyle(fontSize: 14, color: Colors.black)),
          ],
        ),
      ),
    ));

    AppToast.show(
      tester.element(find.byType(Scaffold)),
      '已存入 ¥30.00，还差 ¥70.00',
    );
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 80));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/toast_probe.png'),
    );

    // 收尾：隐藏 toast，避免定时器悬挂
    AppToast.hide();
    await tester.pump(const Duration(milliseconds: 300));
  });
}
