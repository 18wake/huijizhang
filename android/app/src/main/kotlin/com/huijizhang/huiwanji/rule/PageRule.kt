package com.huijizhang.huiwanji.rule

/**
 * 一个字段的提取规格。对齐钱迹 `i9.f`。
 *
 * @param trigger 触发匹配器：在扁平节点列表里逐个找，找到就按 [anchor] 定位取值节点
 * @param anchor 相对 trigger 的位置（当前/下一个/上一个/向下找…）
 * @param extractor 取值函数
 * @param key 写入结果 map 的键
 * @param extraKey 可选：把取值节点的原始文本另存一份（用于判断收入/支出）
 */
internal class FieldSpec(
    val trigger: Matcher,
    val anchor: Anchor = Anchor.Current,
    val extractor: Extractor = Extractor.RawText,
    val key: String,
    val extraKey: String? = null,
)

/**
 * 一条页面规则。对齐钱迹 `s9.a`（命中判定）+ 各 `i9.b` 子类（字段提取）。
 *
 * [matchers] 决定「这是哪个页面」，必须全部成立（AND 语义）；
 * [conditions] 是集合级附加条件（禁止共存、文本序列）；
 * [fields] 只在命中后执行，允许部分字段取不到，但 [requireAmount] 必须有金额。
 */
internal class PageRule(
    val pageType: String,
    val matchers: List<Matcher>,
    val conditions: List<PageCondition> = emptyList(),
    val fields: List<FieldSpec>,
    /** 命中该页后，是否必须取到金额才产出账单。 */
    val requireAmount: Boolean = true,
    /** 命中该页后是否产出账单；false 表示「只识别、不记账」（如未到账的待收款页）。 */
    val produceBill: Boolean = true,
    /** 命中后的二次加工（补 billType、拼备注、聚合优惠…），对齐钱迹 `i9.b.b()`。 */
    val postProcess: ((MutableMap<String, Any>) -> Unit)? = null,
)

/** 键名常量，与钱迹 `BillInfo` / Dart `NotificationParser` 对齐。 */
internal object Keys {
    const val AMOUNT = "amount"
    const val BILL_TYPE = "billType"
    const val BILL_TIME = "billTime"
    const val REMARK = "remark"
    const val MERCHANT = "merchantName"
    const val FIRST_ASSET = "firstAsset"
    const val SECOND_ASSET = "secondAsset"
    const val FEE = "feeAmount"
    const val PAGE_TITLE = "pageTitle"
    const val ORIGINAL_AMOUNT = "originalAmount"
    const val DISCOUNT = "discountAmount"

    // 以下为规则内部中间键，最终不进结果
    const val IS_RECEIVE_SUCCESS = "isReceiveSuccess"
    const val IS_CREDIT_PAYMENT = "isCreditPayment"
    const val WITHDRAW_TO = "withdrawTo"
    const val WITHDRAW_PROGRESS = "withdrawProgress"
    const val YUE_CHARGE = "yueCharge"
    const val PAYER_REMARK = "payerRemark"
    const val SOURCE_AMOUNT_TEXT = "sourceAmountText"
    const val TRANSACTION_STATUS = "transactionStatus"
    const val DETAIL_TITLE = "detailTitleText"
    const val TRANSFER_TITLE = "transferSuccessPageTitle"
    const val COMMON_TITLE = "commonSuccessPageTitle"
    const val INCOME_HIT = "incomeHit"
    const val RED_PACKET_SEND = "redPacketSend"

    /** 结果里不对外暴露的内部键。 */
    val INTERNAL_ONLY = setOf(
        IS_RECEIVE_SUCCESS, IS_CREDIT_PAYMENT, WITHDRAW_TO, WITHDRAW_PROGRESS,
        YUE_CHARGE, PAYER_REMARK, SOURCE_AMOUNT_TEXT, TRANSACTION_STATUS,
        DETAIL_TITLE, TRANSFER_TITLE, COMMON_TITLE, INCOME_HIT, RED_PACKET_SEND,
    )
}

/** 账单方向，与 Dart `TxType` 常量一致。 */
internal object BillType {
    const val EXPENSE = 0
    const val INCOME = 1
    const val TRANSFER = 2
}

/**
 * 规则命中的结构化结果（与 Dart `RawNotificationItem` 对接）。
 */
internal data class BillResult(
    val pageType: String,
    val source: String,
    val amount: Double,
    val type: Int,
    val remark: String,
    val timeMillis: Long,
    val merchant: String,
    val firstAsset: String,
    val secondAsset: String,
    val feeAmount: Double,
    val timeText: String,
    /** 页面明确是「交易完成页」为 true；仅像账单详情时为 false。 */
    val isSuccessPage: Boolean,
    val raw: Map<String, Any>,
)

/**
 * 页面命中判定结果。
 *
 * @param matched 命中的规则（可能为 null）
 * @param pageType 命中的页面类型
 */
internal data class PageMatch(val pageType: String, val rule: PageRule?)
