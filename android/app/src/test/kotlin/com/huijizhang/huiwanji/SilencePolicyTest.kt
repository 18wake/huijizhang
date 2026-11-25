package com.huijizhang.huiwanji

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 静默记账判定（[SilencePolicy.decide]）。
 *
 * 防回归重点：
 * 1. 静默开启后不能要求「先猜出分类」——转账/提现/还款在分类网格里没有对应项，
 *    历史版本因此对这三类永远弹窗；
 * 2. 疑似重复必须弹窗——可能真是两笔同额支付，静默跳过就是丢账。
 */
class SilencePolicyTest {

    @Test
    fun `静默开启时普通金额直接静默`() {
        assertTrue(SilencePolicy.decide(true, "¥12.34", isDuplicate = false))
    }

    @Test
    fun `静默开启时千分位金额同样静默`() {
        assertTrue(SilencePolicy.decide(true, "¥1,234.56", isDuplicate = false))
    }

    @Test
    fun `静默开启但疑似重复时仍弹窗`() {
        assertFalse(SilencePolicy.decide(true, "¥12.34", isDuplicate = true))
    }

    @Test
    fun `静默开启但金额无有效数字时仍走弹窗`() {
        assertFalse(SilencePolicy.decide(true, "支付成功", isDuplicate = false))
    }

    @Test
    fun `静默关闭时始终弹窗`() {
        assertFalse(SilencePolicy.decide(false, "¥12.34", isDuplicate = false))
    }
}
