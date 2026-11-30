package com.huijizhang.huiwanji.rule

import com.huijizhang.huiwanji.rule.Keys.AMOUNT
import com.huijizhang.huiwanji.rule.Keys.BILL_TIME
import com.huijizhang.huiwanji.rule.Keys.BILL_TYPE
import com.huijizhang.huiwanji.rule.Keys.FIRST_ASSET
import com.huijizhang.huiwanji.rule.Keys.MERCHANT
import com.huijizhang.huiwanji.rule.Keys.PAGE_TITLE
import com.huijizhang.huiwanji.rule.Keys.REMARK
import com.huijizhang.huiwanji.rule.Keys.SECOND_ASSET

/**
 * 微信（com.tencent.mm）页面规则，逆向自钱迹 4.5.4 `z9.*`（命中）与 `q9.*`（提取）。
 *
 * 每条规则分两部分：
 * - `matchers`：页面上必须出现的特征，用来确认「这是哪一页」；
 * - `fields`：确认之后，按「标签 → 相邻节点」把金额/时间/备注抠出来。
 */
internal object WeChatRules {

    // ── 复用片段 ────────────────────────────────────────────────────

    private val TIME_LABELS = listOf("支付时间", "转账时间", "收款时间", "到账时间", "时间")

    private val ANY_TIME_LABEL: Matcher = M.anyOf(TIME_LABELS.map { M.text(it) })

    /** 账单详情页的状态短语（钱迹 z9.b）。 */
    private val STATUS_MATCHER = M.anyOf(
        M.text("支付成功"),
        M.text("已存入", MatchType.STARTS_WITH),
        M.text("收款成功"),
        M.text("交易成功", MatchType.CONTAINS),
        M.text("已收钱"),
        M.regex("已退款\\(￥\\d+\\.?\\d*\\)"),
    )

    /** 金额：标签在左、金额在右（钱迹 i9.g.b = Next）。 */
    private fun amountAfter(vararg labels: String): FieldSpec =
        FieldSpec(M.anyOf(labels.map { M.text(it) }), Anchor.Next, Extractor.Amount(), AMOUNT)

    /** 时间：标签 → 下一个节点，且必须是日期格式。 */
    private fun timeAfter(vararg labels: String): FieldSpec =
        FieldSpec(M.anyOf(labels.map { M.text(it) }), Anchor.Next, Extractor.DateText, BILL_TIME)

    /** 备注：标签 → 下一个非空节点，过滤订单号样式的噪声。 */
    private fun remarkAfter(vararg labels: String): FieldSpec =
        FieldSpec(M.anyOf(labels.map { M.text(it) }), Anchor.Next, Extractor.CleanRemark(), REMARK)

    val rules: List<PageRule> get() = listOf(
        PageRule("WechatPayPassword",
            matchers = listOf(Matcher.Predicate("微信支付密码键盘") {
                it.viewId.startsWith("com.tencent.mm:id/tenpay_keyboard_") ||
                    it.label == "密码框,共六位数字"
            }), fields = emptyList(), produceBill = false),
        billDetail(),
        transferDetailReceived(),
        transferDetailWaiting(),
        paySuccess(),
        personalRedPacketSend(),
        personalRedPacketReceive(),
        personalRedPacketReceive2(),
        transferDetail(),
        transferInDetail(),
        groupRedPacketDetail(),
        withdrawSuccess(),
        withdrawDetail(),
        chargeDetail(),
    )

    /** WeChatBillDetail：最常见的账单详情页（支付/转账/收款/提现共用）。 */
    private fun billDetail(): PageRule = PageRule(
        pageType = "WeChatBillDetail",
        matchers = listOf(
            M.text("当前状态"),
            ANY_TIME_LABEL,
            STATUS_MATCHER,
        ),
        fields = listOf(
            amountAfter("支付金额", "转账金额", "收款金额", "提现金额"),
            timeAfter("支付时间", "转账时间", "收款时间", "到账时间", "时间"),
            remarkAfter("付款方留言", "转账说明", "备注", "商品", "收款方备注"),
            FieldSpec(M.text("商户全称"), Anchor.Next, Extractor.CleanRemark(), MERCHANT),
            FieldSpec(M.text("支付方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
            FieldSpec(M.text("服务费"), Anchor.Next, Extractor.Amount(), Keys.FEE),
            FieldSpec(M.text("当前状态"), Anchor.Next, Extractor.RawText, Keys.TRANSACTION_STATUS),
            // 收入类标题：命中则判为收入
            FieldSpec(
                M.anyOf(
                    M.text("转账-来自", MatchType.STARTS_WITH),
                    M.text("经营收款-来自", MatchType.STARTS_WITH),
                    M.text("微信红包-来自", MatchType.STARTS_WITH),
                    M.text("二维码收款-", MatchType.STARTS_WITH),
                    M.regex(
                        "^(?:收入\\s*[¥￥]?|(?:[+][¥￥]|[¥￥][+]|[+]))\\s*" +
                            "(?:\\d{1,3}(?:,\\d{3})*|\\d+)(?:\\.\\d{1,2})?(?:元)?$",
                    ),
                ),
                Anchor.Current, Extractor.RawText, Keys.INCOME_HIT,
            ),
            FieldSpec(
                M.text("微信红包-发给", MatchType.STARTS_WITH),
                Anchor.Current, Extractor.RawText, Keys.RED_PACKET_SEND,
            ),
            FieldSpec(
                M.text("提现金额"), Anchor.Current, Extractor.RawText, Keys.YUE_CHARGE,
            ),
        ),
        postProcess = { values ->
            values[BILL_TYPE] = when {
                values.containsKey(Keys.RED_PACKET_SEND) -> BillType.EXPENSE
                values.containsKey(Keys.YUE_CHARGE) -> BillType.TRANSFER
                values.containsKey(Keys.INCOME_HIT) -> BillType.INCOME
                else -> BillType.EXPENSE
            }
            // 没有备注时用页面标题兜底（对齐 q9.b.v），但排除纯数字标题
            val remark = values[REMARK].asText()
            if (remark.isEmpty()) {
                val title = values[Keys.PAGE_TITLE].asText()
                if (title.isNotEmpty() && !title.matches(Regex("^\\d{1,8}$"))) {
                    values[REMARK] = title
                }
            }
        },
    )

    /**
     * WeChatTransferDetailWaiting：等待对方收款的转账页。
     *
     * 这类页面**不能产账**：钱还没到账，记成收入就是凭空多一笔。
     * 命中它只为把页面从「同额旧交易」里区分出来（页面版本推进），
     * 真正入账交给后面的 [transferDetailReceived]。
     */
    private fun transferDetailWaiting(): PageRule = PageRule(
        pageType = "WeChatTransferDetailWaiting",
        matchers = listOf(
            M.regex("^待(.*)收款$"),
            M.anyOf(
                M.text("待你收款", MatchType.STARTS_WITH),
                M.text("等待对方确认收款", MatchType.CONTAINS),
            ),
            amountAfter("支付金额", "转账金额", "收款金额", "提现金额").trigger,
        ),
        conditions = listOf(
            // 微信主界面四个 tab 同时存在 → 还在首页
            PageCondition.ForbiddenAll(listOf("微信", "通讯录", "发现", "我").map { M.text(it) }),
        ),
        fields = listOf(
            FieldSpec(
                M.regex("^待(.*)收款$"),
                Anchor.Current, Extractor.RawText, PAGE_TITLE,
            ),
            amountAfter("支付金额", "转账金额", "收款金额", "提现金额"),
            timeAfter("支付时间", "转账时间", "收款时间", "到账时间", "时间"),
            FieldSpec(M.text("支付方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
            remarkAfter("转账说明"),
        ),
        postProcess = { values ->
            val title = values[PAGE_TITLE].asText()
            val name = Regex("^待(.*)收款$").find(title)?.groupValues?.getOrNull(1)
            if (!name.isNullOrEmpty()) values[REMARK] = "转账给$name"
        },
        // 未到账：只识别页面，不产出账单
        produceBill = false,
    )

    /** WeChatTransferDetailReceived：「已收款」的转账详情，才是真实入账。 */
    private fun transferDetailReceived(): PageRule = PageRule(
        pageType = "WeChatTransferDetailReceived",
        matchers = listOf(
            // 必须真的「转账已收款」：账单详情里的「已收款」状态不能走这条，
            // 否则会把提现/付款详情误记成收入。
            M.regex("^转账-来自(.*)已收款$"),
            M.text("你已收款，", MatchType.STARTS_WITH),
            amountAfter("支付金额", "转账金额", "收款金额", "提现金额").trigger,
        ),
        conditions = listOf(
            PageCondition.ForbiddenAll(listOf("微信", "通讯录", "发现", "我").map { M.text(it) }),
        ),
        fields = listOf(
            FieldSpec(
                M.regex("^转账-来自(.*)已收款$"),
                Anchor.Current, Extractor.RawText, PAGE_TITLE,
            ),
            amountAfter("支付金额", "转账金额", "收款金额", "提现金额"),
            timeAfter("支付时间", "转账时间", "收款时间", "到账时间", "时间"),
            FieldSpec(M.text("支付方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
            remarkAfter("转账说明"),
        ),
        postProcess = { values ->
            values[BILL_TYPE] = BillType.INCOME
            val title = values[PAGE_TITLE].asText()
            val name = Regex("^转账-来自(.*)已收款$")
                .find(title)?.groupValues?.getOrNull(1)
            if (!name.isNullOrEmpty()) values[REMARK] = "来自$name"
        },
    )

    /** WeChatPaySuccess：微信「支付成功」完成页。 */
    private fun paySuccess(): PageRule = PageRule(
        pageType = "WeChatPaySuccess",
        matchers = listOf(
            M.anyOf(M.text("支付成功"), M.text("充值成功")),
            M.anyOf(
                M.regex(
                    "^(?:实付金额|实际支付|支出|收入)[：:，,]?\\s*[¥￥]?" +
                        "(?:\\d{1,3}(?:,\\d{3})*|\\d+)(?:\\.\\d{1,2})?(?:元)?$",
                ),
                M.regex("^[¥￥]\\s*\\d+(?:\\.\\d{1,2})?$"),
                M.regex("^\\d+(?:\\.\\d{1,2})?元$"),
            ),
        ),
        conditions = listOf(
            PageCondition.ForbiddenAll(listOf("首页", "点单").map { M.text(it) }),
            PageCondition.ForbiddenAll(listOf("支付成功", "去下单").map { M.text(it) }),
        ),
        fields = listOf(
            FieldSpec(
                M.anyOf(M.text("完成"), M.text("返回商家")),
                Anchor.Current, Extractor.Now, BILL_TIME,
            ),
            FieldSpec(
                M.regex(
                    "^(?:实付金额|实际支付|支出|收入)[：:，,]?\\s*[¥￥]?" +
                        "(?:\\d{1,3}(?:,\\d{3})*|\\d+)(?:\\.\\d{1,2})?(?:元)?$",
                ),
                Anchor.Current, Extractor.Amount(), AMOUNT,
            ),
            // 微信大字金额页：金额常单独一行，只带货币符号（或整行仅数字）
            FieldSpec(
                M.regex("^[¥￥]\\s*\\d+(?:\\.\\d{1,2})?$"),
                Anchor.Current,
                Extractor.AmountByRegex(Regex("[¥￥]\\s*(\\d+(?:\\.\\d{1,2})?)")),
                AMOUNT,
            ),
            FieldSpec(
                M.anyOf(M.text("支付成功"), M.text("充值成功")),
                Anchor.NextTextNotEmpty(
                    excludeElementTypes = listOf(
                        ElementType.TextView, ElementType.ImageView, ElementType.Image,
                    ),
                ),
                Extractor.CleanRemark(), Keys.COMMON_TITLE,
            ),
        ),
        postProcess = { values ->
            values[BILL_TYPE] = BillType.EXPENSE
        },
    )

    /** WechatPersonalRedPacketSend：发出红包。 */
    private fun personalRedPacketSend(): PageRule = PageRule(
        pageType = "WechatPersonalRedPacketSend",
        matchers = listOf(
            M.text("的红包", MatchType.ENDS_WITH),
            M.anyOf(
                M.regex("红包金额(\\d+\\.\\d{2})元，等待对方领取"),
                M.regex("^(\\d+)个红包共([0-9]+(\\.[0-9]{2}))元$"),
            ),
        ),
        fields = listOf(
            FieldSpec(M.text("的红包", MatchType.ENDS_WITH), Anchor.Current, Extractor.RawText, REMARK),
            FieldSpec(M.regex("红包金额(\\d+\\.\\d{2})元，等待对方领取"), Anchor.Current,
                Extractor.AmountByRegex(Regex("红包金额(\\d+\\.\\d{2})元")), AMOUNT),
            FieldSpec(M.regex("^\\d+个红包共[0-9]+\\.[0-9]{2}元$"), Anchor.Current,
                Extractor.AmountByRegex(Regex("红包共([0-9]+\\.[0-9]{2})元")), AMOUNT),
        ),
        postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
    )

    /** WechatPersonalRedPacketReceive：点开单个红包。 */
    private fun personalRedPacketReceive(): PageRule = PageRule(
        pageType = "WechatPersonalRedPacketReceive",
        matchers = listOf(
            M.text("的红包", MatchType.ENDS_WITH),
            M.regex("^(\\d+\\.\\d{2})$"),
            M.regex("^(\\d+\\.\\d{2})元$"),
        ),
        fields = listOf(
            FieldSpec(M.text("的红包", MatchType.ENDS_WITH), Anchor.Current, Extractor.RawText, REMARK),
            FieldSpec(M.regex("^(\\d+\\.\\d{2})$"), Anchor.Current, Extractor.Amount(), AMOUNT),
        ),
        postProcess = { it[BILL_TYPE] = BillType.INCOME },
    )

    /** WechatPersonalRedPacketReceive2：另一种红包领取页布局。 */
    private fun personalRedPacketReceive2(): PageRule = PageRule(
        pageType = "WechatPersonalRedPacketReceive2",
        matchers = listOf(
            M.text("的红包", MatchType.ENDS_WITH),
            M.regex("^\\d+\\.\\d{2}$"),
            M.text("元"),
            M.text("返回", elementType = ElementType.ImageView),
        ),
        fields = listOf(
            FieldSpec(M.text("的红包", MatchType.ENDS_WITH), Anchor.Current, Extractor.RawText, REMARK),
            FieldSpec(M.regex("^\\d+\\.\\d{2}$"), Anchor.Current, Extractor.Amount(), AMOUNT),
        ),
        postProcess = { it[BILL_TYPE] = BillType.INCOME },
    )

    /** WeChatTransferDetail：转账详情（转给他人）。 */
    private fun transferDetail(): PageRule = PageRule(
        pageType = "WeChatTransferDetail",
        matchers = listOf(
            M.text("转账-转给", MatchType.STARTS_WITH),
            M.text("当前状态"),
            M.anyOf(M.text("转账时间"), M.text("支付时间")),
        ),
        fields = listOf(
            FieldSpec(M.text("转账-转给", MatchType.STARTS_WITH), Anchor.Current, Extractor.RawText, REMARK),
            amountAfter("转账金额", "支付金额", "支付金额"),
            timeAfter("转账时间", "支付时间", "时间"),
            FieldSpec(M.text("收款方"), Anchor.Next, Extractor.RawText, MERCHANT),
            FieldSpec(M.text("支付方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
        ),
        postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
    )

    /** WeChatTransferInDetail：商家转账到账。 */
    private fun transferInDetail(): PageRule = PageRule(
        pageType = "WeChatTransferInDetail",
        matchers = listOf(
            M.text("商家转账-来自", MatchType.STARTS_WITH),
            M.text("付款商家"),
            M.text("收款方式"),
        ),
        fields = listOf(
            FieldSpec(M.text("商家转账-来自", MatchType.STARTS_WITH), Anchor.Current, Extractor.RawText, REMARK),
            FieldSpec(M.text("付款商家"), Anchor.Next, Extractor.RawText, MERCHANT),
            FieldSpec(M.text("收款方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
            amountAfter("收款金额", "转账金额", "支付金额"),
            timeAfter("转账时间", "到账时间", "时间"),
        ),
        postProcess = { it[BILL_TYPE] = BillType.INCOME },
    )

    /** WechatGroupRedPacketDetail：群红包领取详情。 */
    private fun groupRedPacketDetail(): PageRule = PageRule(
        pageType = "WechatGroupRedPacketDetail",
        matchers = listOf(
            M.text("的红包", MatchType.ENDS_WITH),
            M.text("元"),
            M.anyOf(
                M.regex("^已?领取(\\d+)/(\\d+)个(，共(\\d+\\.\\d{2})/(\\d+\\.\\d{2})元)?$"),
                M.regex("^.*\\d+.*被抢光$"),
            ),
        ),
        fields = listOf(
            FieldSpec(M.text("的红包", MatchType.ENDS_WITH), Anchor.Current, Extractor.RawText, REMARK),
            // 金额是「元」的上一节点，且必须是 x.xx 形式
            FieldSpec(
                M.text("元"), Anchor.Previous,
                Extractor.Custom("GroupRedPacketAmount") { node, _ ->
                    Regex("^\\d+\\.\\d{2}$").let { r ->
                        node.label.takeIf { r.matches(it) }?.toDoubleOrNull()
                    }
                },
                AMOUNT,
            ),
        ),
        postProcess = { it[BILL_TYPE] = BillType.INCOME },
    )

    /** WechatWithdrawSuccess：零钱提现成功页。 */
    private fun withdrawSuccess(): PageRule = PageRule(
        pageType = "WechatWithdrawSuccess",
        matchers = listOf(
            M.text("零钱提现"),
            M.text("发起提现申请"),
            M.text("提现金额"),
            M.text("到账银行卡"),
        ),
        fields = listOf(
            amountAfter("提现金额"),
            FieldSpec(M.text("到账银行卡"), Anchor.Next, Extractor.RawText, SECOND_ASSET),
            FieldSpec(M.text("零钱提现"), Anchor.Current, Extractor.RawText, REMARK),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** WechatWithdrawDetail：零钱提现详情。 */
    private fun withdrawDetail(): PageRule = PageRule(
        pageType = "WechatWithdrawDetail",
        matchers = listOf(
            M.text("零钱提现-", MatchType.STARTS_WITH),
            M.text("当前状态"),
            M.text("提现金额"),
        ),
        fields = listOf(
            FieldSpec(M.text("零钱提现-", MatchType.STARTS_WITH), Anchor.Current, Extractor.RawText, REMARK),
            amountAfter("提现金额"),
            timeAfter("申请时间", "到账时间", "时间"),
            FieldSpec(M.text("到账银行卡"), Anchor.Next, Extractor.RawText, SECOND_ASSET),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** WechatChargeDetail：零钱充值详情。 */
    private fun chargeDetail(): PageRule = PageRule(
        pageType = "WechatChargeDetail",
        matchers = listOf(
            M.text("零钱充值-", MatchType.STARTS_WITH),
            M.text("当前状态"),
            M.text("充值完成"),
            M.text("充值时间"),
        ),
        fields = listOf(
            FieldSpec(
                M.text("零钱充值-", MatchType.STARTS_WITH),
                Anchor.Current, Extractor.RawText, FIRST_ASSET,
            ),
            FieldSpec(
                M.text("零钱充值-", MatchType.STARTS_WITH),
                Anchor.Next, Extractor.Amount(), AMOUNT,
            ),
            timeAfter("充值时间"),
        ),
        postProcess = { values ->
            values[BILL_TYPE] = BillType.TRANSFER
            values[REMARK] = "零钱充值"
        },
    )
}

/** 匹配器简写构造器，让规则表读起来接近自然语言。 */
internal object M {
    fun text(
        value: String,
        type: MatchType = MatchType.EXACT,
        elementType: ElementType? = null,
    ): Matcher = Matcher.Text(type, value, elementType)

    fun regex(pattern: String, elementType: ElementType? = null): Matcher =
        Matcher.Text(MatchType.REGEX, pattern, elementType)

    fun anyOf(vararg children: Matcher): Matcher = Matcher.AnyOf(children.toList())

    fun anyOf(children: List<Matcher>): Matcher = Matcher.AnyOf(children)

    fun classOf(type: ElementType): Matcher = Matcher.ClassIs(type)

    fun viewId(id: String, elementType: ElementType? = null): Matcher =
        Matcher.Text(MatchType.VIEW_ID, id, elementType)
}
