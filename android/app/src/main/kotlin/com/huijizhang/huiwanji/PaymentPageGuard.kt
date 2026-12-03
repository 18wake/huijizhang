package com.huijizhang.huiwanji

import com.huijizhang.huiwanji.rule.TimeParser

internal object PaymentPageGuard {
    private val historyTitles = setOf("交易记录", "历史账单", "账单列表", "全部账单", "全部订单", "我的订单", "收支明细", "收支统计", "消息中心", "支付消息")
    private val detailTitles = setOf("账单详情", "订单详情", "交易详情", "当前状态", "订单编号")
    private val clock = Regex("""\d{1,2}:\d{2}""")
    private val paymentTime = Regex("""(?:^|\n)(?:支付时间|付款时间|交易时间|扣款时间|收款时间)[：:\s]*([^\n]+)""")
    private val amountSuffix = Regex("""[：:\s]*[￥¥]\s*\d[\d,]*(?:\.\d{1,2})?元?[！!]?""")

    fun sameWindow(pkg: String, id: Int, rootPkg: String?, rootId: Int) =
        id >= 0 && pkg == rootPkg && id == rootId

    fun historyList(body: String) = body.lineSequence().any { it.trim() in historyTitles }

    fun isDetail(type: String?, body: String) =
        type?.contains("Detail") == true || type == "JingDongOrderWeb" ||
            body.lineSequence().any { it.trim().trimEnd('：', ':') in detailTitles }

    fun freshDetail(raw: String?, now: Long): Boolean {
        if (raw == null || !clock.containsMatchIn(raw)) return false
        val paidAt = TimeParser.parse(raw) ?: return false
        return now - paidAt in -5_000L..90_000L
    }

    fun permitsCapture(type: String?, body: String, ruleTime: String?, now: Long): Boolean {
        // 一些完成页规则只提取金额，时间仍在可见文本里。
        val printedTime = paymentTime.find(body)?.groupValues?.get(1)
        if (printedTime != null && !freshDetail(printedTime, now)) return false
        return !isDetail(type, body) || freshDetail(printedTime ?: ruleTime, now)
    }

    fun successLabel(line: String, phrase: String): Boolean {
        val text = line.trim()
        if (!text.startsWith(phrase)) return false
        val suffix = text.removePrefix(phrase).trim()
        return suffix.isEmpty() || suffix == "！" || suffix == "!" || amountSuffix.matches(suffix)
    }
}
