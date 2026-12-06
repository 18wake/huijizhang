package com.huijizhang.huiwanji

internal data class WeChatTransferReceipt(val amount: Double, val recipient: String)

/** 只接受微信发送方的转账完成页，避免把聊天卡片或历史账单当作新交易。 */
internal object WeChatTransferReceiptParser {
    private val recipientLine = Regex("^待(.{1,24})确认收款$")
    private val amount = Regex("[¥￥]\\s*((?:\\d{1,3}(?:,\\d{3})+|\\d+)(?:\\.\\d{1,2})?)")
    private val standaloneAmount = Regex("(?<!\\d)\\d{1,7}\\.\\d{2}(?!\\d)")
    private val historyLabels = setOf("账单详情", "转账详情", "交易详情", "交易记录", "当前状态")

    fun parse(text: String): WeChatTransferReceipt? {
        val lines = text.lineSequence().map { it.trim() }.filter { it.isNotEmpty() }.toList()
        if ("支付成功" !in lines || "完成" !in lines || lines.any { it in historyLabels }) return null
        val recipients = lines.mapNotNull { recipientLine.matchEntire(it)?.groupValues?.getOrNull(1) }
        val recipient = recipients.singleOrNull()?.takeUnless { it == "你" } ?: return null
        val currencyAmounts = amount.findAll(text).mapNotNull {
            it.groupValues[1].replace(",", "").toDoubleOrNull()
        }.filter { it.isFinite() && it > 0.0 }.distinct().toList()
        // 部分微信页面的 ¥ 是自绘图形；OCR 只能读到唯一的小数金额时兜底。
        val amounts = if (currencyAmounts.isNotEmpty()) currencyAmounts else
            standaloneAmount.findAll(text).mapNotNull { it.value.toDoubleOrNull() }
                .filter { it.isFinite() && it > 0.0 }.distinct().toList()
        return amounts.singleOrNull()?.let { WeChatTransferReceipt(it, recipient) }
    }
}
