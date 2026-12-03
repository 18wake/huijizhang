import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

import '../../../state/home_controller.dart';
import '../../transaction/transaction_detail_sheet.dart';
import 'bill_tile.dart';
import 'day_group_header.dart';

/// 账单流水列表：按日期倒序分组（最近的花费在最上面）。
///
/// 每天一张圆角卡片：分组标题（含当日收支小计）+ 当日账单条目，
/// 点击条目进入详情（编辑 / 删除 / 报销打标）。
class BillList extends StatelessWidget {
  const BillList(
      {super.key,
      required this.sections,
      this.onChanged,
      this.bottomPadding = 130});

  final List<DaySection> sections;
  final double bottomPadding;

  /// 详情弹窗关闭（编辑 / 删除 / 报销打标）后的刷新回调。
  /// 主页由 HomeController 驱动刷新，可不传；搜索 / 报销等独立页面传入自己的重载。
  final Future<void> Function()? onChanged;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPadding),
      itemCount: sections.length,
      itemBuilder: (context, index) {
        final section = sections[index];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DayGroupHeader(section: section),
            MiuixCard(
              cornerRadius: 16,
              colors: MiuixCardColors(
                  color: cardColorOf(context),
                  contentColor: Theme.of(context).colorScheme.onSurface),
              child: Column(
                children: <Widget>[
                  for (var i = 0; i < section.items.length; i++) ...<Widget>[
                    if (i > 0)
                      Divider(indent: 66, color: dividerColorOf(context)),
                    BillTile(
                      tx: section.items[i],
                      onTap: () async {
                        await showTransactionDetailSheet(
                          context,
                          section.items[i],
                        );
                        await onChanged?.call();
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
