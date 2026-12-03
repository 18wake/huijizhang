package com.huijizhang.huiwanji

/** 通知只提取有交易含义的金额与方向，不能将余额和优惠到账当作本次付款。 */
internal object CaptureMetadata {
    private val number = "([0-9][0-9,]*(?:\\.[0-9]{1,2})?)"
    private fun labelled(labels: String) = Regex("(?:$labels)[：:\\s]*(?:人民币|[¥￥])?\\s*$number(?:元)?")
    fun amount(text: String): Double? {
        for (labels in listOf("实付(?:金额|款)?|实际支付|实际扣款", "付款(?:金额|成功)?|已支付|支付(?:金额|成功)?|扣款(?:金额|成功)?|消费|支出|收入|收款(?:金额|成功)?|到账金额|退款金额|转账金额")) {
            val values = labelled(labels).findAll(text).mapNotNull { it.groupValues[1].replace(",", "").toDoubleOrNull() }
                .filter { it.isFinite() && it > 0 }.distinct().toList()
            if (values.isNotEmpty()) return values.singleOrNull()
        }
        val amounts = Regex("(?:[¥￥]\\s*$number|$number\\s*元)").findAll(text).filter { match ->
            val prefix = text.substring((match.range.first - 8).coerceAtLeast(0), match.range.first)
            !Regex("余额|结余|剩余|可用|优惠|原价").containsMatchIn(prefix)
        }.mapNotNull { match -> match.groupValues.drop(1).firstOrNull { it.isNotBlank() }?.replace(",", "")?.toDoubleOrNull() }
            .filter { it.isFinite() && it > 0 }.distinct().toList()
        return amounts.singleOrNull()
    }
    fun direction(text: String): Int? {
        if (Regex("提现(?:成功|到账)|充值成功|还款成功|本人账户|转入余额|转出余额").containsMatchIn(text)) return 2
        val expense = Regex("支付成功|付款成功|已付款|已支付|支出|消费|扣款成功|已扣款|转给").containsMatchIn(text)
        val income = Regex("收款成功|已收款|收入|收到.*(?:元|转账)|工资到账|退款成功").containsMatchIn(text)
        if (expense && income) return null
        if (expense) return 0
        if (income) return 1
        return if (text.contains("到账") && !Regex("优惠|红包|返券").containsMatchIn(text)) 1 else null
    }
}
