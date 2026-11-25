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
 * 其余 App 的页面规则（逆向自钱迹 `u9/v9/w9/x9/y9/n9/o9/p9/m9/k9`）。
 *
 * 这些 App 的页面结构没有微信/支付宝那么规整，规则以「关键标签 + 相邻节点」为主，
 * 取不到金额就整页放弃，避免误记。
 */
internal object OtherAppRules {

    /** 金额：标签右侧相邻节点。 */
    private fun amountAfter(vararg labels: String, anchor: Anchor = Anchor.Next): FieldSpec =
        FieldSpec(M.anyOf(labels.map { M.text(it) }), anchor, Extractor.Amount(), AMOUNT)

    /** 时间：标签右侧相邻节点，且必须是日期格式。 */
    private fun timeAfter(vararg labels: String): FieldSpec =
        FieldSpec(M.anyOf(labels.map { M.text(it) }), Anchor.Next, Extractor.DateText, BILL_TIME)

    private fun remarkAfter(vararg labels: String): FieldSpec =
        FieldSpec(M.anyOf(labels.map { M.text(it) }), Anchor.Next, Extractor.CleanRemark(), REMARK)

    // ── 拼多多 ──────────────────────────────────────────────────────

    val pinduoduo: List<PageRule> = listOf(
        PageRule(
            pageType = "PddOrderDetail",
            matchers = listOf(
                M.text("商品名称："),
                M.anyOf(
                    M.text("已发货"), M.text("拼团中"), M.text("待收货"),
                    M.text("打包中"), M.text("运输中"), M.text("已签收"), M.text("充值到账"),
                ),
                M.anyOf(
                    M.text("申请退款"), M.text("取消订单"), M.text("申请售后"),
                    M.text("售后详情"), M.text("联系商家"),
                ),
            ),
            fields = listOf(
                FieldSpec(
                    M.regex(".*实付.*\\d+(?:\\.\\d+)?元.*"),
                    Anchor.Current,
                    Extractor.AmountByRegex(Regex("实付\\D{0,4}(\\d+(?:\\.\\d{1,2})?)")),
                    AMOUNT,
                ),
                FieldSpec(M.text("商品名称："), Anchor.Next, Extractor.CleanRemark(), REMARK),
                timeAfter("支付时间", "创建时间"),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "PddPayFirstDialog",
            matchers = listOf(
                M.regex("确认收货后，自动付款¥(\\d+(?:\\.\\d{1,2})?)"),
                M.text("知道了"),
            ),
            fields = listOf(
                FieldSpec(
                    M.regex("确认收货后，自动付款¥(\\d+(?:\\.\\d{1,2})?)"),
                    Anchor.Current,
                    Extractor.AmountByRegex(Regex("自动付款[¥￥]\\s*(\\d+(?:\\.\\d{1,2})?)")),
                    AMOUNT,
                ),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "PddWalletBillDetail",
            matchers = listOf(
                M.text("账单详情"),
                M.text("当前状态"),
                M.text("商品详情"),
                M.anyOf(M.text("交易单号"), M.text("商户单号")),
            ),
            fields = listOf(
                remarkAfter("商品详情"),
                timeAfter("支付时间"),
                FieldSpec(M.text("支付方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
                fieldBefore("支付时间", MERCHANT),
                FieldSpec(M.text("优惠"), Anchor.Next, Extractor.Amount(), FEE),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
    )

    // ── 云闪付（银联）───────────────────────────────────────────────

    val unionPay: List<PageRule> = listOf(
        PageRule(
            pageType = "UnionpayBillDetail",
            matchers = listOf(
                M.anyOf(M.text("账单详情"), M.text("云闪付交易详情")),
                M.text("交易成功"),
                M.text("订单金额"),
            ),
            conditions = listOf(
                // 云闪付首页：出现「客服按钮」说明还在详情容器而非完成页
                PageCondition.ForbiddenAll(listOf(M.text("客服按钮", elementType = ElementType.ViewGroup))),
            ),
            fields = listOf(
                amountAfter("订单金额"),
                timeAfter("订单时间"),
                FieldSpec(M.text("付款方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "UnionpayPaySuccess",
            matchers = listOf(
                M.text("支付成功"),
                M.text("付款方式"),
                M.text("完成"),
            ),
            fields = listOf(
                amountAfter("订单金额", "支付金额"),
                FieldSpec(M.text("付款方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "UnionpayTransferSuccess",
            matchers = listOf(
                M.text("转账成功"),
                M.text("转账详情"),
                M.text("继续转账"),
            ),
            fields = listOf(
                amountAfter("转账金额"),
                FieldSpec(M.text("收款方"), Anchor.Next, Extractor.RawText, MERCHANT),
            ),
            postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
        ),
        PageRule(
            pageType = "UnionpayTransferDetail",
            matchers = listOf(
                M.anyOf(M.text("账单详情"), M.text("云闪付交易详情")),
                M.text("转账金额"),
                M.anyOf(M.text("转账到"), M.text("收款方式")),
            ),
            fields = listOf(
                amountAfter("转账金额"),
                timeAfter("订单时间"),
                FieldSpec(M.text("付款方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
                FieldSpec(M.text("收款方式"), Anchor.Next, Extractor.RawText, SECOND_ASSET),
            ),
            postProcess = { it[BILL_TYPE] = BillType.TRANSFER },
        ),
        PageRule(
            pageType = "UnionpayMessageOrderDetail",
            matchers = listOf(
                M.anyOf(M.text("交易详情"), M.text("银联交易详情")),
                M.text("卡号"),
                M.text("交易时间"),
                M.text("交易类别"),
            ),
            fields = listOf(
                amountAfter("交易金额"),
                timeAfter("交易时间"),
                FieldSpec(M.text("卡号"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
    )

    // ── 京东 ────────────────────────────────────────────────────────

    val jingDong: List<PageRule> = listOf(
        PageRule(
            pageType = "JingDongPaySuccess",
            matchers = listOf(
                M.text("支付成功"),
                M.regex("^[¥￥](?:\\d{1,3}(?:,\\d{3}){0,2}|\\d{1,9})(?:\\.\\d{1,2})?$"),
            ),
            fields = listOf(
                FieldSpec(
                    M.regex("^[¥￥](?:\\d{1,3}(?:,\\d{3}){0,2}|\\d{1,9})(?:\\.\\d{1,2})?$"),
                    Anchor.Current, Extractor.Amount(), AMOUNT,
                ),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "JingDongOrderDetail",
            matchers = listOf(
                M.anyOf(
                    M.text("正在出库"), M.text("商品出库"), M.text("完成"),
                    M.text("订单状态 完成"), M.text("付款成功"), M.text("等待收货"),
                ),
                M.text("实付款"),
                M.text("订单编号"),
            ),
            fields = listOf(
                amountAfter("实付款", "合计"),
                timeAfter("支付时间", "下单时间"),
                FieldSpec(M.text("实付款"), Anchor.Previous, Extractor.CleanRemark(), MERCHANT),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "JingDongOrderWeb",
            matchers = listOf(
                M.text("订单详情", elementType = ElementType.WebView),
                M.text("实付款："),
                M.text("订单编号："),
            ),
            fields = listOf(
                FieldSpec(M.text("实付款："), Anchor.Next, Extractor.Amount(), AMOUNT),
                FieldSpec(M.text("支付时间："), Anchor.Next, Extractor.DateText, BILL_TIME),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "JingDongWalletBillDetail",
            matchers = listOf(
                M.text("账单详情", elementType = ElementType.WebView),
                M.text("创建时间"),
                M.text("总订单编号"),
            ),
            fields = listOf(
                amountAfter("订单金额", "交易金额"),
                timeAfter("创建时间"),
                FieldSpec(
                    M.anyOf(M.text("支付方式"), M.text("付款方式")),
                    Anchor.Next, Extractor.RawText, FIRST_ASSET,
                ),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "JingDongWalletBillDetailV2",
            matchers = listOf(
                M.text("创建时间", MatchType.CONTAINS),
                M.text("总订单编号", MatchType.CONTAINS),
            ),
            fields = listOf(
                amountAfter("订单金额", "交易金额"),
                timeAfter("创建时间"),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "JingDongAihuishouOrderDetail",
            matchers = listOf(
                M.text("订单详情", elementType = ElementType.WebView),
                M.text("回收成功啦"),
                M.text("合计收款"),
                M.text("收款方式"),
            ),
            fields = listOf(
                amountAfter("合计收款"),
                FieldSpec(M.text("收款方式"), Anchor.Next, Extractor.RawText, SECOND_ASSET),
            ),
            postProcess = { it[BILL_TYPE] = BillType.INCOME },
        ),
    )

    // ── 美团 ────────────────────────────────────────────────────────

    val meiTuan: List<PageRule> = listOf(
        PageRule(
            pageType = "MeiTuanPaySuccess",
            matchers = listOf(
                M.text("支付成功", MatchType.CONTAINS),
                M.regex("实付[\\s¥￥]*\\d+(?:\\.\\d{1,2})?"),
            ),
            fields = listOf(
                FieldSpec(
                    M.regex("实付[\\s¥￥]*\\d+(?:\\.\\d{1,2})?"),
                    Anchor.Current,
                    Extractor.AmountByRegex(Regex("实付[\\s¥￥]*(\\d+(?:\\.\\d{1,2})?)")),
                    AMOUNT,
                ),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "MeiTuanOrderDetail",
            matchers = listOf(
                M.text("实付金额"),
                M.anyOf(M.text("订单编号"), M.text("订单号")),
                M.anyOf(M.text("已完成"), M.text("已消费"), M.text("买单成功")),
            ),
            fields = listOf(
                amountAfter("实付金额", "实付"),
                remarkAfter("商品", "商家名称"),
                timeAfter("支付时间", "下单时间", "消费时间"),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
    )

    // ── 抖音 ────────────────────────────────────────────────────────

    val douYin: List<PageRule> = listOf(
        PageRule(
            pageType = "DouyingPaySuccess",
            matchers = listOf(
                M.text("支付成功"),
                M.text("支付方式"),
                M.anyOf(M.text("完成"), M.text("支付时间")),
            ),
            fields = listOf(
                amountAfter("支付金额", "实付"),
                FieldSpec(M.text("支付方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "DouyingTransferWaiting",
            matchers = listOf(
                M.text("转账详情"),
                M.regex("^待\\s*(.+)收款$"),
                M.text("转账时间"),
            ),
            fields = listOf(
                FieldSpec(M.regex("^待\\s*(.+)收款$"), Anchor.Current, Extractor.RawText, PAGE_TITLE_KEY),
                amountAfter("转账金额"),
                timeAfter("转账时间"),
            ),
            postProcess = { values ->
                values[BILL_TYPE] = BillType.EXPENSE
                val name = Regex("^待\\s*(.+)收款$")
                    .find(values[PAGE_TITLE_KEY].asText())?.groupValues?.getOrNull(1)
                if (!name.isNullOrEmpty()) values[REMARK] = "转账给$name"
            },
        ),
        PageRule(
            pageType = "DouyingTransferReceived",
            matchers = listOf(
                M.text("转账详情"),
                M.regex("^(.+)已收款$"),
                M.text("收款时间"),
            ),
            fields = listOf(
                amountAfter("转账金额"),
                timeAfter("收款时间"),
            ),
            postProcess = { it[BILL_TYPE] = BillType.INCOME },
        ),
        PageRule(
            pageType = "DouyingWalletBillDetail",
            matchers = listOf(
                M.text("账单详情"),
                M.text("支付时间"),
                M.text("交易单号"),
            ),
            fields = listOf(
                amountAfter("支付金额", "交易金额"),
                timeAfter("支付时间"),
                FieldSpec(M.text("支付方式"), Anchor.Next, Extractor.RawText, FIRST_ASSET),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
    )

    // ── 淘宝（钱迹里有实现但未注册；这里按同样结构补齐）────────────

    val taoBao: List<PageRule> = listOf(
        PageRule(
            pageType = "TaoBaoOrderDetailHuafei",
            matchers = listOf(
                M.text("话费充值-"),
                M.text("实付款"),
            ),
            fields = listOf(
                FieldSpec(M.text("实付款"), Anchor.Next, Extractor.Amount(), AMOUNT),
                FieldSpec(M.text("话费充值-"), Anchor.Current, Extractor.RawText, REMARK),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
        PageRule(
            pageType = "TaoBaoOrderDetailSuccess",
            matchers = listOf(
                M.anyOf(M.text("交易成功"), M.text("已发货"), M.text("待发货")),
                M.text("实付款"),
                M.regex("^[¥￥](?:\\d{1,3}(?:,\\d{3}){0,2}|\\d{1,9})(?:\\.\\d{1,2})?$"),
            ),
            fields = listOf(
                FieldSpec(
                    M.text("实付款"),
                    Anchor.NextByType(ElementType.TextView),
                    Extractor.Amount(), AMOUNT,
                ),
                FieldSpec(
                    M.anyOf(M.text("交易成功"), M.text("已发货"), M.text("待发货")),
                    Anchor.Previous, Extractor.CleanRemark(), MERCHANT,
                ),
                timeAfter("支付时间", "下单时间"),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
    )

    private const val PAGE_TITLE_KEY = Keys.PAGE_TITLE

    /** 取某个标签**之前**的节点（商户名常在金额上方）。 */
    private fun fieldBefore(label: String, key: String): FieldSpec =
        FieldSpec(M.text(label), Anchor.Previous, Extractor.CleanRemark(), key)

    // ── 数字人民币（钱迹只监听、无规则；这里按成功短语兜底）────────
    val dcep: List<PageRule> = listOf(
        PageRule(
            pageType = "DcepPaySuccess",
            matchers = listOf(
                M.text("支付成功"),
                M.regex("[¥￥]\\s*\\d+(?:\\.\\d{1,2})?"),
            ),
            fields = listOf(
                FieldSpec(
                    M.regex("[¥￥]\\s*\\d+(?:\\.\\d{1,2})?"),
                    Anchor.Current,
                    Extractor.AmountByRegex(Regex("[¥￥]\\s*(\\d+(?:\\.\\d{1,2})?)")),
                    AMOUNT,
                ),
            ),
            postProcess = { it[BILL_TYPE] = BillType.EXPENSE },
        ),
    )
}
