package com.huijizhang.huiwanji

import org.junit.Assert.*
import org.junit.Test

class WeChatTransferReceiptParserTest {
    @Test fun paidTransferWithHiddenAccessibilityTreeCanBeRecognizedFromScreenshotText() {
        val receipt = WeChatTransferReceiptParser.parse("支付成功\n待奶奶确认收款\n¥\n0.01\n完成")
        assertNotNull(receipt)
        assertEquals(0.01, receipt!!.amount, 0.001)
        assertEquals("奶奶", receipt.recipient)
        assertEquals(0.01, WeChatTransferReceiptParser.parse(
            "支付成功\n待奶奶确认收款\n0.01\n完成")!!.amount, 0.001)
    }

    @Test fun waitingRecipientOrHistoryPageCannotBeRecorded() {
        assertNull(WeChatTransferReceiptParser.parse("待你收款\n¥0.01\n完成"))
        assertNull(WeChatTransferReceiptParser.parse("支付成功\n待对方确认收款\n¥0.01\n转账详情\n完成"))
        assertNull(WeChatTransferReceiptParser.parse("支付成功\n待对方确认收款\n¥0.01\n¥9.99\n完成"))
    }
}
