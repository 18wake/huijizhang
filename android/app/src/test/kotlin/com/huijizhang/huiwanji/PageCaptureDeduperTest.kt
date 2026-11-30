package com.huijizhang.huiwanji

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** 页面重复采样去重的纯逻辑测试。 */
class PageCaptureDeduperTest {

    @Test
    fun `同页面同金额短时间内重复采样被抑制`() {
        val d = PageCaptureDeduper()
        assertFalse(d.shouldSuppress("com.tencent.mm", 12.34, "WeChatPaySuccess", 1_000L))
        assertTrue(d.shouldSuppress("com.tencent.mm", 12.34, "WeChatPaySuccess", 3_000L))
    }

    @Test
    fun `页面类型不同时同额交易允许处理`() {
        val d = PageCaptureDeduper()
        assertFalse(d.shouldSuppress("com.tencent.mm", 12.34, "WeChatPaySuccess", 1_000L))
        assertFalse(
            "不同页面的同额交易不能被当成重复采样",
            d.shouldSuppress("com.tencent.mm", 12.34, "WeChatBillDetail", 3_000L),
        )
    }

    @Test
    fun `页面跳转后同额交易允许再次处理`() {
        val d = PageCaptureDeduper()
        assertFalse(d.shouldSuppress("com.tencent.mm", 12.34, "WeChatPaySuccess", 1_000L))
        d.markPageTransition("com.tencent.mm", 7, "next-page")
        assertFalse(
            "真实第二笔同额支付不能被吞掉",
            d.shouldSuppress("com.tencent.mm", 12.34, "WeChatPaySuccess", 3_000L),
        )
    }

    @Test
    fun `同一页面重复的状态回调不会推进页面实例`() {
        val d = PageCaptureDeduper()
        // 真实流程：先收到窗口状态切换，再采集页面内容
        d.markPageTransition("com.tencent.mm", 7, "same-page")
        assertFalse(d.shouldSuppress("com.tencent.mm", 12.34, "WeChatPaySuccess", 1_000L))
        d.markPageTransition("com.tencent.mm", 7, "same-page")
        assertTrue(
            "同一页面重复回调仍是重复采样",
            d.shouldSuppress("com.tencent.mm", 12.34, "WeChatPaySuccess", 3_000L),
        )
    }

    @Test
    fun `不同 App 的同额交易互不影响`() {
        val d = PageCaptureDeduper()
        assertFalse(d.shouldSuppress("com.tencent.mm", 20.0, "WeChatPaySuccess", 1_000L))
        assertFalse(d.shouldSuppress("com.eg.android.AlipayGphone", 20.0, "AlipayPaySuccess", 2_000L))
    }

    @Test
    fun `超过窗口后允许再次处理`() {
        val d = PageCaptureDeduper(windowMs = 10_000L)
        assertFalse(d.shouldSuppress("com.tencent.mm", 5.0, "WeChatPaySuccess", 1_000L))
        assertFalse(d.shouldSuppress("com.tencent.mm", 5.0, "WeChatPaySuccess", 20_000L))
    }

    @Test
    fun `页面返回后15秒内同金额忽略，超时后重新处理`() {
        val d = PageCaptureDeduper()
        assertFalse(d.shouldSuppressRecentAmount("com.tencent.mm", 15.0, 1_000L))
        assertTrue(d.shouldSuppressRecentAmount("com.tencent.mm", 15.0, 15_999L))
        assertFalse(d.shouldSuppressRecentAmount("com.tencent.mm", 15.0, 16_001L))
    }

    @Test
    fun `短时同金额去重按支付应用隔离`() {
        val d = PageCaptureDeduper()
        assertFalse(d.shouldSuppressRecentAmount("com.tencent.mm", 15.0, 1_000L))
        assertFalse(d.shouldSuppressRecentAmount("com.eg.android.AlipayGphone", 15.0, 2_000L))
    }
}
