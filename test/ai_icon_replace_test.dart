import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/app_icons.dart';
import 'package:huijizhang/data/services/ai_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 复现并验证用户报告：AI 图标生成完成后占位星形不自动替换成成品 SVG。
///
/// 覆盖三条链路：
/// ① pending 名 → CategoryIcon 显示星形 → resolvePending → revision 通知 → 原地换成 SVG；
/// ② 占位名按描述确定性生成——同描述重试得到同一个名字（修复「失败后孤儿占位
///    永远不被回填」：旧版每次重试都新建名字，旧分类永远指着填不上的名字）；
/// ③ isValidSvg：合法 SVG 通过、截断/垃圾 SVG 被拒（坏 SVG 不入库，诚实失败）。
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AiIconRegistry.load();
  });

  testWidgets('resolvePending 后 CategoryIcon 原地自动替换', (tester) async {
    final pending = AiIconRegistry.pendingNameFor('一只戴帽子的猫');
    expect(pending.startsWith('ai-pending:'), isTrue);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: CategoryIcon(name: pending, size: 40))),
    ));

    // 占位阶段：显示星形（Icon），不是 SVG
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);

    // 生成完成：注册表写入 SVG + revision++ → ValueListenableBuilder 重建
    await AiIconRegistry.resolvePending(
      pending,
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
      '<circle cx="12" cy="12" r="10" fill="red"/></svg>',
    );
    await tester.pump();

    // 修复目标：星形消失，SVG 渲染出来（此时为 SvgPicture 而非 Icon）
    expect(find.byIcon(Icons.auto_awesome), findsNothing);
  });

  test('占位名按描述确定性生成：同描述同名、异描述异名', () {
    final a1 = AiIconRegistry.pendingNameFor('一只戴帽子的猫');
    final a2 = AiIconRegistry.pendingNameFor(' 一只戴帽子的猫 '); // 首尾空白归一
    final b = AiIconRegistry.pendingNameFor('金色小飞机');

    expect(a1, a2, reason: '同描述（trim 后）重试必须得到同一个占位名，'
        '否则失败留下的孤儿占位永远不被回填');
    expect(a1, isNot(b));
    // 跨次启动也必须稳定（FNV-1a，不依赖 Dart hashCode 的随机性）
    expect(a1, AiIconRegistry.pendingNameFor('一只戴帽子的猫'));
  });

  test('isValidSvg：合法 SVG 通过，截断/垃圾 SVG 拒绝', () async {
    expect(
      await AiService.isValidSvg(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">'
        '<circle cx="32" cy="32" r="20" fill="#2E7D6B"/></svg>',
      ),
      isTrue,
    );
    // 截断后补 </svg> 仍无效（元素残缺）
    expect(
      await AiService.isValidSvg(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">'
        '<path d="M10 10 L50 50 L32',
      ),
      isFalse,
    );
    // 纯垃圾文本
    expect(await AiService.isValidSvg('抱歉，我无法生成该图标'), isFalse);
    expect(await AiService.isValidSvg(''), isFalse);
  });

  test('孤儿占位自愈：失败留下的旧占位名，重试成功后同库回填', () async {
    // 第一次生成失败：占位名从未进入注册表
    final orphan = AiIconRegistry.pendingNameFor('宠物');
    expect(AiIconRegistry.svgOf(orphan), isNull);

    // 用户此时已把 orphan 存进了分类图标（星形）。重试同一描述 → 同名 → 成功回填
    final retry = AiIconRegistry.pendingNameFor('宠物');
    expect(retry, orphan);
    await AiIconRegistry.resolvePending(
      retry,
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">'
      '<rect x="8" y="8" width="48" height="48" rx="8" fill="#F5A524"/></svg>',
    );
    // 此前指向 orphan 的分类现在能取到成品 SVG 了
    expect(AiIconRegistry.svgOf(orphan), isNotNull);
    expect(AiIconRegistry.svgOf(orphan), contains('<svg'));
  });
}
