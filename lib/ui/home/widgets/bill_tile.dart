import 'package:flutter/material.dart';

import '../../../core/constants/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/transaction.dart';
import '../../../state/custom_categories.dart';

/// 单条账单：左=彩色分类图标，中=分类名称与时间 / 标签，右=带符号金额。
class BillTile extends StatelessWidget {
  const BillTile({super.key, required this.tx, required this.onTap});

  final Transaction tx;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryText = isDark ? Colors.white : const Color(0xFF1F2733);
    final secondaryText = isDark ? Colors.white54 : const Color(0xFF98A2B3);
    final amountColor = tx.isIncome
        ? AppTheme.income(isDark)
        : (tx.isExpense ? AppTheme.expense(isDark) : primaryText);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            // 左：分类图标（彩色直出，无底座）
            CategoryIcon(
              name: CustomCategories.iconNameOfKey(tx.categoryIcon),
              size: 35,
              lineBadge: true,
            ),
            const SizedBox(width: 12),
            // 中：分类名称 + 时间 / 标签；备注在详情中查看
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          tx.categoryName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: primaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        Fmt.hm(tx.billTime),
                        style: TextStyle(fontSize: 12, color: secondaryText),
                      ),
                      if (tx.displaySourcePlatform.isNotEmpty)
                        Text('· ${tx.displaySourcePlatform}',
                            style:
                                TextStyle(fontSize: 12, color: secondaryText)),
                      if (tx.wallet.isNotEmpty)
                        Text('· ${tx.wallet}',
                            style:
                                TextStyle(fontSize: 12, color: secondaryText)),
                      ..._tags(isDark),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 右：金额（支出 -¥ 红、收入 +¥ 绿）
            Text(
              Fmt.signed(tx.type, tx.amount),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: amountColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _tags(bool isDark) {
    final tags = <Widget>[];
    if (tx.aiAssisted) {
      tags.add(Semantics(
          label: 'AI 辅助记账',
          excludeSemantics: true,
          child: Container(
              decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xff233659)
                      : const Color(0xffeaf0ff),
                  borderRadius: BorderRadius.circular(5)),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              child: Text('AI',
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xffb7ccff)
                          : const Color(0xff2855c5))))));
    }
    if (tx.reimburseStatus == 1) {
      tags.add(_tag('可报销', isDark));
    } else if (tx.reimburseStatus == 2) {
      tags.add(_tag('已报销', isDark));
    }
    if (tx.isInstallment) {
      tags.add(_tag('分期', isDark));
    }
    return tags;
  }

  Widget _tag(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          color: isDark ? Colors.white60 : const Color(0xFF8A94A6),
        ),
      ),
    );
  }
}
