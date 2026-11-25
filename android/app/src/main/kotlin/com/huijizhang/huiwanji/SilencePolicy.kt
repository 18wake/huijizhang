package com.huijizhang.huiwanji

/**
 * 静默记账的纯判定逻辑（不依赖 Android API，便于单测）。
 *
 * 约定：静默开启后，常规支付直接入账、不弹窗；两类例外仍弹窗确认——
 * 1. 疑似重复（短时间同金额）：可能是真实的两笔，猜错就丢账，必须让用户确认；
 * 2. 金额文本里没有有效数字：异常情况，宁可让用户看到。
 */
internal object SilencePolicy {

    private val AMOUNT_NUM_REGEX = Regex("""\d+(?:,\d{3})*(?:\.\d{1,2})?""")

    fun decide(
        silentEnabled: Boolean,
        amountText: String,
        isDuplicate: Boolean,
    ): Boolean {
        if (!silentEnabled) return false
        if (isDuplicate) return false
        return AMOUNT_NUM_REGEX.containsMatchIn(amountText)
    }
}
