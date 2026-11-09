// 输入弹窗视觉探针：把应用真实主题下的各类输入弹窗渲染成 PNG，
// 用于核查「字和输入框重叠 / 输入框互相重叠」问题。
// 产物在 test/goldens/dialog_*.png，肉眼比对用，不作为断言门禁。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/theme/app_theme.dart';
import 'package:huijizhang/ui/common/app_dialog.dart';
import 'package:huijizhang/ui/common/floating_block.dart';

Future<void> _boot(
  WidgetTester tester,
  Future<void> Function(BuildContext) open,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    home: Builder(builder: (context) {
      WidgetsBinding.instance.addPostFrameCallback((_) => open(context));
      return const Scaffold(body: SizedBox.expand());
    }),
  ));
  await tester.pumpAndSettle(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('probe: showAppDialog 多输入框（AI 配置弹窗同款）', (tester) async {
    await _boot(tester, (context) async {
      await showAppDialog<void>(
        context,
        title: 'AI 增强',
        subtitle: 'OpenAI 兼容接口，凭据仅存本机',
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              decoration: InputDecoration(
                hintText: '提供商名称，如 DeepSeek / OpenAI / 智谱',
              ),
            ),
            SizedBox(height: 10),
            TextField(
              obscureText: true,
              decoration: InputDecoration(hintText: 'API Token（sk-…）'),
            ),
            SizedBox(height: 10),
            TextField(
              decoration: InputDecoration(
                hintText: '接口地址，如 https://api.deepseek.com/v1',
              ),
            ),
            SizedBox(height: 10),
            TextField(
              decoration: InputDecoration(hintText: '模型名，如 deepseek-chat'),
            ),
          ],
        ),
        actions: (dialogContext) => <Widget>[
          TextButton(onPressed: () {}, child: const Text('取消')),
          FilledButton(onPressed: () {}, child: const Text('保存')),
        ],
      );
    });
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/dialog_ai_config.png'),
    );
  });

  testWidgets('probe: AlertDialog 多输入框（资产/钱包编辑同款）', (tester) async {
    await _boot(tester, (context) async {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('新增资产'),
          content: const SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  maxLength: 20,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '名称，如 金条 / MacBook',
                  ),
                ),
                SizedBox(height: 10),
                TextField(
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    hintText: '价值（元），如 8999',
                  ),
                ),
                SizedBox(height: 10),
                TextField(
                  decoration: InputDecoration(
                    hintText: '购买日期，如 2026-03-15',
                    suffixIcon: Icon(Icons.calendar_month_outlined, size: 20),
                  ),
                ),
                SizedBox(height: 10),
                TextField(
                  maxLines: 3,
                  maxLength: 200,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '备注详情（购买渠道、成色、附件等）',
                  ),
                ),
                SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Text('图标', style: TextStyle(fontSize: 13)),
                    SizedBox(width: 12),
                    Text('点击更换', style: TextStyle(fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () {}, child: const Text('取消')),
            TextButton(onPressed: () {}, child: const Text('保存')),
          ],
        ),
      );
    });
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/dialog_asset_edit.png'),
    );
  });

  testWidgets('probe: showAppDialog 预算输入（prefixText+prefixIcon+label 同款）', (tester) async {
    await _boot(tester, (context) async {
      await showAppDialog<double>(
        context,
        title: '设置 2026年11月总预算',
        subtitle: '仅本账本本期生效，支出会实时占用额度',
        content: const TextField(
          autofocus: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            prefixText: '¥ ',
            labelText: '总预算金额',
            hintText: '输入预算金额',
            prefixIcon: Icon(Icons.savings_outlined, size: 20),
          ),
        ),
        actions: (dialogContext) => <Widget>[
          TextButton(onPressed: () {}, child: const Text('取消')),
          FilledButton(onPressed: () {}, child: const Text('保存')),
        ],
      );
    });
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/dialog_budget_amount.png'),
    );
  });

  testWidgets('probe: showFloatingBlock 存钱存入（prefixText 同款）', (tester) async {
    await _boot(tester, (context) async {
      await showFloatingBlock<String>(
        context,
        title: '存一笔到「换手机」',
        child: const TextField(
          autofocus: true,
          keyboardType: TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(prefixText: '¥ ', hintText: '金额'),
        ),
        actions: <Widget>[
          TextButton(onPressed: () {}, child: const Text('取消')),
          TextButton(onPressed: () {}, child: const Text('存入')),
        ],
      );
    });
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/dialog_savings_deposit.png'),
    );
  });

  testWidgets('probe: 周期账单表单（label + Dropdown 同排同款）', (tester) async {
    await _boot(tester, (context) async {
      await showFloatingBlock<void>(
        context,
        title: '新建周期账单',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const TextField(
              maxLength: 20,
              decoration: InputDecoration(
                labelText: '名称',
                hintText: '如「房租」「花呗分期」',
                counterText: '',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                const Expanded(
                  child: TextField(
                    keyboardType: TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: '每期金额'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: 0,
                    decoration: const InputDecoration(labelText: '类型'),
                    items: const <DropdownMenuItem<int>>[
                      DropdownMenuItem(value: 0, child: Text('支出')),
                      DropdownMenuItem(value: 1, child: Text('收入')),
                    ],
                    onChanged: (value) {},
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const TextField(
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: '间隔',
                hintText: '每 1 期执行一次',
              ),
            ),
          ],
        ),
      );
    });
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/dialog_periodic_form.png'),
    );
  });

  testWidgets('probe: 搜索页 AppBar 输入框（filled 主题下同款）', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Scaffold(
        appBar: AppBar(
          title: const TextField(
            autofocus: true,
            decoration: InputDecoration(
              hintText: '搜索备注 / 分类名',
              border: InputBorder.none,
            ),
          ),
        ),
        body: const SizedBox.expand(),
      ),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/dialog_search_appbar.png'),
    );
  });
}
