package com.huijizhang.huiwanji

import com.huijizhang.huiwanji.rule.PageRuleRegistry
import com.huijizhang.huiwanji.rule.TimeParser
import com.huijizhang.huiwanji.rule.UiNode
import org.junit.Assert.*
import org.junit.Test

class PaymentPageGuardTest {
    @Test fun delayedEventCannotReadAnotherWindow() {
        assertFalse(PaymentPageGuard.sameWindow("wechat", 7, "wechat", 8))
        assertFalse(PaymentPageGuard.sameWindow("wechat", 7, "settings", 7))
        assertFalse(PaymentPageGuard.sameWindow("wechat", -1, "wechat", -1))
        assertTrue(PaymentPageGuard.sameWindow("wechat", 7, "wechat", 7))
    }

    @Test fun orderWithMissingDateCannotUseCaptureTime() {
        val labels = listOf("完成", "实付款", "¥12.00", "订单编号", "123456")
        val nodes = labels.map { UiNode(it, "", UiNode.CLASS_TEXT_VIEW, "") }
        val now = 2000000L
        val result = PageRuleRegistry.extract("com.jingdong.app.mall", nodes, now)!!
        assertEquals(now, result.timeMillis)
        assertTrue(PaymentPageGuard.isDetail(result.pageType, labels.joinToString("\n")))
        assertFalse(PaymentPageGuard.freshDetail(result.timeText, now))
    }

    @Test fun detailNeedsRecentExplicitTime() {
        val raw = "2026-12-01 12:30:00"
        val paid = TimeParser.parse(raw)!!
        assertTrue(PaymentPageGuard.freshDetail(raw, paid + 10000))
        assertFalse(PaymentPageGuard.freshDetail(raw, paid + 600000))
        assertFalse(PaymentPageGuard.freshDetail("2026-12-01", paid))
        assertFalse(PaymentPageGuard.freshDetail("未知", paid))
    }

    @Test fun historyAndQuotedSuccessAreNotCompletionPages() {
        assertTrue(PaymentPageGuard.historyList("我的订单\n支付成功\n¥12.00"))
        assertFalse(PaymentPageGuard.successLabel("昨天的支付成功记录", "支付成功"))
        assertFalse(PaymentPageGuard.successLabel("支付成功通知汇总", "支付成功"))
        assertTrue(PaymentPageGuard.successLabel("支付成功￥12.00", "支付成功"))
        assertTrue(PaymentPageGuard.successLabel("付款成功", "付款成功"))
    }

    @Test fun oldReceiptCannotMasqueradeAsSuccess() {
        val now = TimeParser.parse("2026-12-01 14:30:00")!!
        assertFalse(PaymentPageGuard.permitsCapture("WeChatPaySuccess",
            "支付成功\n¥10\n支付时间：2026-12-01 09:30:00", null, now))
        assertTrue(PaymentPageGuard.permitsCapture("WeChatBillDetail",
            "支付时间\n2026-12-01 14:29:42", null, now))
        assertTrue(PaymentPageGuard.permitsCapture("WeChatPaySuccess", "支付成功\n¥10\n完成", null, now))
    }
}
