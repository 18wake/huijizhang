package com.huijizhang.huiwanji

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class NotificationFilterRulesTest {
    @Test
    fun `JSON 规则可解码并去重`() {
        val rules = NotificationFilterRulesStore.decode(
            """
            {
              "adKeywords": ["立即领取", "限时", "限时"],
              "pendingKeywords": ["待支付"],
              "paymentDoneKeywords": ["交易提醒", "成功"]
            }
            """.trimIndent(),
        )

        assertEquals(listOf("立即领取", "限时"), rules.adKeywords)
        assertEquals(listOf("待支付"), rules.pendingKeywords)
        assertEquals(listOf("交易提醒", "成功"), rules.paymentDoneKeywords)
    }

    @Test
    fun `空规则会被拒绝`() {
        val error = runCatching {
            NotificationFilterRulesStore.decode(
                """{"adKeywords":[],"pendingKeywords":[],"paymentDoneKeywords":[]}""",
            )
        }.exceptionOrNull()

        assertTrue(error is IllegalArgumentException)
    }
}
