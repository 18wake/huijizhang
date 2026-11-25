package com.huijizhang.huiwanji.rule

import com.huijizhang.huiwanji.rule.Keys.AMOUNT
import com.huijizhang.huiwanji.rule.Keys.BILL_TIME
import com.huijizhang.huiwanji.rule.Keys.BILL_TYPE
import com.huijizhang.huiwanji.rule.Keys.FEE
import com.huijizhang.huiwanji.rule.Keys.FIRST_ASSET
import com.huijizhang.huiwanji.rule.Keys.MERCHANT
import com.huijizhang.huiwanji.rule.Keys.REMARK
import com.huijizhang.huiwanji.rule.Keys.SECOND_ASSET

/**
 * 支付宝（com.eg.android.AlipayGphone）页面规则，
 * 逆向自钱迹 4.5.4 `t9.*`（命中）与 `j9.*`（提取）。
 */
internal object AlipayRules {

    /** 金额正则（钱迹 i9.c.a.f18035b）：兼容千分位与 ¥/元 前后缀。 */
    private val AMOUNT_TEXT = Regex(
        "^(?:已支付|支出|收入)?\\s*(?:[-+][¥￥]|[¥￥][-+]|[-+]|[¥￥])?" +
            "(?:\\d{1,3}(?:,\\d{3}){0,2}|\\d{1,9})(?:\\.\\d{1,2})?(?:元)?$",
    )

    private val TIME_LABELS = listOf("支付时间", "创建时间", "收款时间", "到账时间", "时间")

    /** 支付宝金额匹配器：带 ¥/./元/已支付 等明确货币线索。 */
    private val AMOUNT_MATCHER = Matcher.Predicate("AlipayAmount") { node ->
        if (!Matcher.isTextLike(node.className)) {
            false
        } else {
            val label = node.label
            label.isNotEmpty() && AMOUNT_TEXT.matches(label) &&
                (label.any { it == '¥' || it == '￥' || it == '.' } ||
                    label.contains("已支付") || label.contains("支出") || label.contains("收入"))
        }
    }

    val rules: List<PageRule> get() = listOf(
        paySuccess(),
        billDetail(),
        charge(),
        chargeDetail(),
        qrCodeReceive(),
        sendRedPacket(),
        transferIn(),
        transferOut(),
        transfer(),
        withdrawDetail(),
        withdraw(),
        yuLiBaoIncome(),
        yuLiBaoTransferInDetail(),
        yuLiBaoTransferInSuccess(),
        yuLiBaoTransferOutDetail(),
        yuLiBaoTransferOutSuccess(),
    )

    /** AlipayPaySuccess：支付成功页（fast pass 只接受这一页）。 */
    private fun paySuccess(): PageRule = PageRule(
        pageType = "AlipayPaySuccess",
        matchers = listOf(
            // 「支付成功￥30.00」是连写，所以这里用 CONTAINS 而不是 EXACT
            M.text("支付成功", MatchType.CONTAINS),
            M.anyOf(M.regex("^支付成功￥\\d+\\.\\d+$"), AMOUNT_MATCHER),
        ),
        fields = listOf(
            // 先试连写格式「支付成功￥30.00」，再退回通用金额
            FieldSpec(
                M.regex("^支付成功￥\\d+(?:\\.\\d{1,2})?$"),
                Anchor.Current,
                Extractor.AmountByRegex(Regex("￥(\\d+(?:\\.\\d{1,2})?)")),
                AMOUNT,
            ),
        ),
        postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
    )

    /** AlipayBillDetail：账单详情页，支付宝里覆盖面最广的一页。 */
    private fun billDetail(): PageRule = PageRule(
        pageType = "AlipayBillDetail",
        matchers = listOf(
            AMOUNT_MATCHER,
            M.anyOf(TIME_LABELS.map { M.text(it) }),
            M.anyOf(
                M.text("付款方式"), M.text("收款方式"), M.text("商品说明"),
                M.text("转账说明"), M.text("交易详情"), M.text("收款方全称"),
            ),
        ),
        fields = listOf(
            FieldSpec(AMOUNT_MATCHER, Anchor.Current, Extractor.Amount(), AMOUNT, Keys.SOURCE_AMOUNT_TEXT),
            FieldSpec(
                M.anyOf(TIME_LABELS.map { M.text(it) }),
                Anchor.Next, Extractor.DateText, BILL_TIME,
            ),
            FieldSpec(
                M.anyOf(M.text("付款方式"), M.text("收款方式")),
                Anchor.Next, Extractor.RawText, FIRST_ASSET,
            ),
            FieldSpec(
                M.anyOf(M.text("提现到"), M.text("还款到")),
                Anchor.Next, Extractor.RawText, SECOND_ASSET,
            ),
            FieldSpec(
                M.anyOf(
                    M.text("商品说明"), M.text("转账说明"), M.text("转账备注"),
                    M.text("服务详情"), M.text("提现说明"), M.text("红包说明"), M.text("充值说明"),
                ),
                Anchor.Next, Extractor.CleanRemark(), REMARK,
            ),
            FieldSpec(M.text("付款备注"), Anchor.Next, Extractor.CleanRemark(), Keys.PAYER_REMARK),
            FieldSpec(M.text("收款方全称"), Anchor.Next, Extractor.RawText, MERCHANT),
            FieldSpec(M.text("提现到"), Anchor.Next, Extractor.RawText, Keys.WITHDRAW_TO),
            FieldSpec(M.text("处理进度"), Anchor.Next, Extractor.RawText, Keys.WITHDRAW_PROGRESS),
            FieldSpec(M.text("还款成功"), Anchor.Current, Extractor.Constant(true), Keys.IS_CREDIT_PAYMENT),
            FieldSpec(M.text("收款成功"), Anchor.Current, Extractor.Constant(true), Keys.IS_RECEIVE_SUCCESS),
            FieldSpec(M.text("余额充值"), Anchor.Next, Extractor.RawText, Keys.YUE_CHARGE),
        ) + discountFields(),
        postProcess = { values ->
            // 付款备注拼到备注后面（对齐 j9.a.r）
            val base = values[REMARK].asText()
            val payer = values[Keys.PAYER_REMARK].asText()
            values[REMARK] = when {
                base.isNotEmpty() && payer.isNotEmpty() -> "$base $payer"
                base.isNotEmpty() -> base
                payer.isNotEmpty() -> payer
                else -> ""
            }

            val remark = values[REMARK].asText()
            values[BILL_TYPE] = when {
                remark.endsWith("-收益发放") -> BillType.INCOME
                values.containsKey(Keys.IS_RECEIVE_SUCCESS) -> BillType.INCOME
                values.containsKey(Keys.WITHDRAW_TO) && values.containsKey(Keys.WITHDRAW_PROGRESS) -> BillType.TRANSFER
                values.containsKey(Keys.YUE_CHARGE) -> BillType.TRANSFER
                values.containsKey(Keys.IS_CREDIT_PAYMENT) -> BillType.TRANSFER
                else -> {
                    val source = values[Keys.SOURCE_AMOUNT_TEXT].asText()
                    if (source.contains("收入") || source.contains("+")) BillType.INCOME else BillType.EXPENSE
                }
            }
            AlipayDiscount.aggregate(values)
        },
    )

    /** AlipayCharge：充值成功页。 */
    private fun charge(): PageRule = PageRule(
        pageType = "AlipayCharge",
        matchers = listOf(
            M.text("充值成功"),
            M.text("付款方式"),
            AMOUNT_MATCHER,
        ),
        fields = listOf(
            FieldSpec(AMOUNT_MATCHER, Anchor.Current, Extractor.Amount(), AMOUNT),
            FieldSpec(M.text("付款方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** AlipayChargeDetail：余额充值明细。 */
    private fun chargeDetail(): PageRule = PageRule(
        pageType = "AlipayChargeDetail",
        matchers = listOf(
            M.text("余额明细详情"),
            M.text("余额充值", MatchType.STARTS_WITH),
            M.text("支付时间", MatchType.STARTS_WITH),
            M.text("对方账户"),
        ),
        fields = listOf(
            FieldSpec(
                M.text("余额充值", MatchType.STARTS_WITH),
                Anchor.Next, Extractor.Amount(), AMOUNT,
            ),
            FieldSpec(
                M.text("支付时间", MatchType.STARTS_WITH),
                Anchor.Next, Extractor.DateText, BILL_TIME,
            ),
            FieldSpec(M.text("对方账户"), Anchor.Next, Extractor.RawText, SECOND_ASSET),
            FieldSpec(M.text("余额明细详情"), Anchor.Current, Extractor.RawText, REMARK),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** AlipayQRCodeReceiveDetail：二维码收款详情。 */
    private fun qrCodeReceive(): PageRule = PageRule(
        pageType = "AlipayQRCodeReceiveDetail",
        matchers = listOf(
            M.text("账单详情"),
            M.text("当前状态"),
            M.text("已收款"),
            M.text("收款时间"),
        ),
        fields = listOf(
            FieldSpec(M.text("已收款"), Anchor.Next, Extractor.Amount(), AMOUNT),
            FieldSpec(M.text("收款时间"), Anchor.Next, Extractor.DateText, BILL_TIME),
            FieldSpec(M.text("当前状态"), Anchor.Next, Extractor.RawText, Keys.TRANSACTION_STATUS),
        ),
        postProcess = { it[BILL_TYPE] = BillType.INCOME },
    )

    /** AlipaySendRedPacket：发红包页。 */
    private fun sendRedPacket(): PageRule = PageRule(
        pageType = "AlipaySendRedPacket",
        matchers = listOf(
            M.text("发的红包"),
            M.regex("已领取(\\d+)/(\\d+)个，共(\\d+\\.\\d{2})/(\\d+\\.\\d{2})元"),
            M.text("24小时内未领取，红包金额将被退回"),
        ),
        fields = listOf(
            FieldSpec(M.text("发的红包"), Anchor.Current, Extractor.RawText, REMARK),
            FieldSpec(
                M.regex("已领取(\\d+)/(\\d+)个，共(\\d+\\.\\d{2})/(\\d+\\.\\d{2})元"),
                Anchor.Current,
                Extractor.AmountByRegex(Regex("共(\\d+\\.\\d{2})/"), group = 1),
                AMOUNT,
            ),
        ),
        postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
    )

    /** AlipayTransferIn：余额转入成功（WebView）。 */
    private fun transferIn(): PageRule = PageRule(
        pageType = "AlipayTransferIn",
        matchers = listOf(
            M.classOf(ElementType.WebView),
            M.text("转入成功"),
            AMOUNT_MATCHER,
        ),
        fields = listOf(
            FieldSpec(AMOUNT_MATCHER, Anchor.Current, Extractor.Amount(), AMOUNT),
            FieldSpec(M.text("转入成功"), Anchor.Current, Extractor.RawText, REMARK),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** AlipayTransferOut：余额转出成功。 */
    private fun transferOut(): PageRule = PageRule(
        pageType = "AlipayTransferOut",
        matchers = listOf(
            M.text("转出成功"),
            M.text("到账账户"),
            M.text("完成"),
        ),
        fields = listOf(
            FieldSpec(
                M.text("转出成功"), Anchor.Next, Extractor.Amount(), AMOUNT,
            ),
            FieldSpec(M.text("到账账户"), Anchor.Next, Extractor.RawText, SECOND_ASSET),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** AlipayTransfer：转账成功页。 */
    private fun transfer(): PageRule = PageRule(
        pageType = "AlipayTransfer",
        matchers = listOf(
            M.text("转账成功"),
            M.anyOf(M.text("交易方式"), M.text("付款方式")),
            M.text("收款方"),
        ),
        fields = listOf(
            FieldSpec(
                M.anyOf(M.text("交易方式"), M.text("付款方式")),
                Anchor.Next, Extractor.RawText, FIRST_ASSET,
            ),
            FieldSpec(M.text("收款方"), Anchor.Next, Extractor.RawText, MERCHANT),
            FieldSpec(M.text("转账成功"), Anchor.Next, Extractor.Amount(), AMOUNT),
        ),
        postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
    )

    /** AlipayWithdrawDetail：余额提现明细。 */
    private fun withdrawDetail(): PageRule = PageRule(
        pageType = "AlipayWithdrawDetail",
        matchers = listOf(
            M.text("余额明细详情"),
            M.text("余额提现", MatchType.STARTS_WITH),
            M.text("支付时间", MatchType.STARTS_WITH),
            M.text("对方账户"),
        ),
        fields = listOf(
            FieldSpec(
                M.text("余额提现", MatchType.STARTS_WITH),
                Anchor.Next, Extractor.Amount(), AMOUNT,
            ),
            FieldSpec(
                M.text("支付时间", MatchType.STARTS_WITH),
                Anchor.Next, Extractor.DateText, BILL_TIME,
            ),
            FieldSpec(M.text("付款方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
            FieldSpec(M.text("对方账户"), Anchor.Next, Extractor.RawText, SECOND_ASSET),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** AlipayWithdraw：提现成功页。 */
    private fun withdraw(): PageRule = PageRule(
        pageType = "AlipayWithdraw",
        matchers = listOf(
            M.text("提现成功"),
            M.text("提现金额", MatchType.STARTS_WITH),
            M.text("到账银行卡"),
        ),
        fields = listOf(
            FieldSpec(M.text("提现金额", MatchType.STARTS_WITH), Anchor.Next, Extractor.Amount(), AMOUNT),
            FieldSpec(M.text("到账银行卡"), Anchor.Next, Extractor.RawText, SECOND_ASSET),
            FieldSpec(M.text("提现成功"), Anchor.Current, Extractor.RawText, REMARK),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** AlipayYuLiBaoIncomeDetail：余额宝收益明细。 */
    private fun yuLiBaoIncome(): PageRule = PageRule(
        pageType = "AlipayYuLiBaoIncomeDetail",
        matchers = listOf(
            M.text("收益"),
            M.text("收益到账"),
            M.text("收益发放：", MatchType.STARTS_WITH),
            M.text("余额", MatchType.STARTS_WITH),
        ),
        fields = listOf(
            FieldSpec(M.text("收益发放：", MatchType.STARTS_WITH), Anchor.Next, Extractor.Amount(), AMOUNT),
            FieldSpec(M.text("收益"), Anchor.Current, Extractor.RawText, REMARK),
        ),
        postProcess = { it[BILL_TYPE] = BillType.INCOME },
    )

    /** AlipayYuLiBaoTransferInDetail：余额宝转入详情。 */
    private fun yuLiBaoTransferInDetail(): PageRule = PageRule(
        pageType = "AlipayYuLiBaoTransferInDetail",
        matchers = listOf(
            M.text("转入详情", elementType = ElementType.WebView),
            M.text("转入"),
            M.text("成功转入", MatchType.CONTAINS),
            M.text("转入到：", MatchType.STARTS_WITH),
            M.text("付款账号：", MatchType.STARTS_WITH),
        ),
        fields = listOf(
            FieldSpec(M.text("转入到：", MatchType.STARTS_WITH), Anchor.Current, Extractor.Amount(), AMOUNT),
            FieldSpec(
                M.text("付款账号：", MatchType.STARTS_WITH),
                Anchor.Current,
                Extractor.AmountByRegex(Regex("付款账号[：:]\\s*(.+)")),
                FIRST_ASSET,
            ),
            FieldSpec(M.text("转入详情", elementType = ElementType.WebView), Anchor.Current, Extractor.RawText, REMARK),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** AlipayYuLiBaoTransferInSuccess：余额宝转入成功。 */
    private fun yuLiBaoTransferInSuccess(): PageRule = PageRule(
        pageType = "AlipayYuLiBaoTransferInSuccess",
        matchers = listOf(
            M.text("转入成功", MatchType.STARTS_WITH),
            M.text("付款方式"),
            M.text("开始计算收益"),
        ),
        fields = listOf(
            FieldSpec(M.text("转入成功", MatchType.STARTS_WITH), Anchor.Next, Extractor.Amount(), AMOUNT),
            FieldSpec(M.text("付款方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** AlipayYuLiBaoTransferOutDetail：余额宝转出详情。 */
    private fun yuLiBaoTransferOutDetail(): PageRule = PageRule(
        pageType = "AlipayYuLiBaoTransferOutDetail",
        matchers = listOf(
            M.text("转出详情", elementType = ElementType.WebView),
            M.text("成功转出"),
            M.text("从哪转出：", MatchType.STARTS_WITH),
            M.text("收款账号：", MatchType.STARTS_WITH),
        ),
        fields = listOf(
            FieldSpec(M.text("转出到", MatchType.STARTS_WITH), Anchor.Next, Extractor.Amount(), AMOUNT),
            FieldSpec(
                M.text("收款账号：", MatchType.STARTS_WITH),
                Anchor.Current,
                Extractor.AmountByRegex(Regex("收款账号[：:]\\s*(.+)")),
                SECOND_ASSET,
            ),
            FieldSpec(M.text("转出详情", elementType = ElementType.WebView), Anchor.Current, Extractor.RawText, REMARK),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** AlipayYuLiBaoTransferOutSuccess：余额宝快速赎回成功。 */
    private fun yuLiBaoTransferOutSuccess(): PageRule = PageRule(
        pageType = "AlipayYuLiBaoTransferOutSuccess",
        matchers = listOf(
            M.text("快赎结果页状态", elementType = ElementType.Image),
            M.text("转出成功"),
            M.text("收款账号"),
        ),
        fields = listOf(
            FieldSpec(M.text("转出成功"), Anchor.Next, Extractor.Amount(), AMOUNT),
            FieldSpec(M.text("收款账号"), Anchor.Next, Extractor.RawText, SECOND_ASSET),
        ),
        postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
    )

    /** 支付宝优惠券字段：钱迹 j9.d 的 16 类立减/红包。 */
    private fun discountFields(): List<FieldSpec> = AlipayDiscount.PATTERNS.map { (label, key) ->
        FieldSpec(
            if (label.startsWith(".*")) M.regex(label) else M.text(label),
            Anchor.Next, Extractor.NegativeAmount, key,
        )
    }
}

/**
 * 支付宝优惠聚合（钱迹 `j9.d`）。
 *
 * 账单页上「碰一下立减 / 花呗立减 / 红包」等多条优惠会同时出现，
 * 每条各自是负数金额，最终累加成一个 `feeAmount`。
 */
internal object AlipayDiscount {

    /** key → 页面文案（`.*` 开头表示正则）。 */
    val PATTERNS: List<Pair<String, String>> = listOf(
        "碰一下立减" to "couponPeng",
        "碰一下餐饮立减优惠" to "couponPengYouHui",
        ".*银行(立减金?|满减)" to "couponBankDiscount",
        "到店扫码支付红包" to "couponSaoMaHB",
        "百次立减" to "couponBaiCi",
        "支付宝立减" to "couponAlipayDiscount",
        "视频红包" to "couponShiPinHB",
        "花呗立减" to "couponHuaBeiDiscount",
        "红包" to "couponHongBao",
        "碰友日立减" to "pengyouri",
        "现金抵价券" to "xianJinDiJiaQuan",
        "到店支付红包" to "couponDaoDianZhiFuHB",
        "到店支付立减券" to "couponDaoDianLiJianQuan",
        ".*每日必减" to "couponMeiRiBiJian",
        ".*福利金抵扣" to "couponFulijinDikou",
        "品牌商家立减优惠" to "couponPinPaiYouHui",
    )

    /** 需要累加的优惠 key（顺序与钱迹 f19537b 一致）。 */
    private val COUPON_KEYS: List<String> = listOf(
        "couponPeng", "couponPengYouHui", "couponBankDiscount", "couponSaoMaHB",
        "couponBaiCi", "couponAlipayDiscount", "couponShiPinHB", "couponHuaBeiDiscount",
        "couponHongBao", "pengyouri", "xianJinDiJiaQuan", "couponDaoDianZhiFuHB",
        "couponDaoDianLiJianQuan", "couponMeiRiBiJian", "couponFulijinDikou",
        "couponPinPaiYouHui",
    )

    fun aggregate(values: MutableMap<String, Any>) {
        if (values.containsKey(Keys.FEE)) return
        var total = 0.0
        for (key in COUPON_KEYS) {
            val raw = values[key].asDouble() ?: continue
            if (raw < 0) total += raw
        }
        if (total < 0) values[Keys.FEE] = total
    }
}
