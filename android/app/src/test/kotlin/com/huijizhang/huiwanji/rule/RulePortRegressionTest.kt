package com.huijizhang.huiwanji.rule

import org.junit.Assert.*
import org.junit.Test

class RulePortRegressionTest {
    private fun nodes(vararg text: String) = text.map { UiNode(it, "", "android.widget.TextView", "") }
    private fun meituan(vararg text: String) = PageRuleRegistry.extract("com.sankuai.meituan", nodes(*text), 0)

    @Test fun `先用后付下单未扣款不记支出`() {
        val page = nodes("确认收货后，自动付款¥18.00", "知道了")
        assertEquals("PddPayFirstDialog", PageRuleRegistry.matchPage("com.xunmeng.pinduoduo", page))
        assertNull(PageRuleRegistry.extract("com.xunmeng.pinduoduo", page, 0))
    }
    @Test fun `APK已确认的页面类型全部有对应适配`() {
        val expected = setOf(
            "AlipayBillDetail",
            "AlipayCharge",
            "AlipayChargeDetail",
            "AlipayPaySuccess",
            "AlipayQRCodeReceiveDetail",
            "AlipaySendRedPacket",
            "AlipayTransfer",
            "AlipayTransferIn",
            "AlipayTransferOut",
            "AlipayWithdraw",
            "AlipayWithdrawDetail",
            "AlipayYuLiBaoIncomeDetail",
            "AlipayYuLiBaoTransferInDetail",
            "AlipayYuLiBaoTransferInSuccess",
            "AlipayYuLiBaoTransferOutDetail",
            "AlipayYuLiBaoTransferOutSuccess",
            "DouyingPaySuccess",
            "DouyingTransferReceived",
            "DouyingTransferWaiting",
            "DouyingWalletBillDetail",
            "JingDongAihuishouOrderDetail",
            "JingDongOrderDetail",
            "JingDongOrderWeb",
            "JingDongPaySuccess",
            "JingDongWalletBillDetail",
            "JingDongWalletBillDetailV2",
            "MeiTuanBikeOrderDetail",
            "MeiTuanChargeOrderDetail",
            "MeiTuanDeliveryDetail",
            "MeiTuanGrouponDetail",
            "MeiTuanMovieDetail",
            "MeiTuanOrderDetail",
            "MeiTuanPaySuccess",
            "MeiTuanVoucherDetail",
            "MeiTuanVoucherSuccessDetail",
            "MeiTuanWalletBillDetail",
            "PddOrderDetail",
            "PddPayFirstDialog",
            "PddWalletBillDetail",
            "TaoBaoOrderDetailHuafei",
            "TaoBaoOrderDetailSuccess",
            "UnionpayBillDetail",
            "UnionpayMessageOrderDetail",
            "UnionpayPaySuccess",
            "UnionpayTransferDetail",
            "UnionpayTransferSuccess",
            "WeChatBillDetail",
            "WeChatPaySuccess",
            "WeChatTransferDetail",
            "WeChatTransferDetailWaiting",
            "WeChatTransferInDetail",
            "WechatChargeDetail",
            "WechatGroupRedPacketDetail",
            "WechatPayPassword",
            "WechatPersonalRedPacketReceive",
            "WechatPersonalRedPacketReceive2",
            "WechatPersonalRedPacketSend",
            "WechatWithdrawDetail",
            "WechatWithdrawSuccess"
        )
        assertEquals(emptySet<String>(), expected - PageRuleRegistry.pageTypes)
    }
    @Test fun `骑行金额不取日期和骑行秒数`() {
        val bill = meituan("已支付3.50元", "费用申诉", "车辆报修", "2026-11-30 10:20:00", "骑行12分30秒")
        assertEquals("MeiTuanBikeOrderDetail", bill?.pageType)
        assertEquals(3.5, bill!!.amount, .001)
    }
    @Test fun `充电宝支持金额与元分节点`() {
        val bill = meituan("订单完成", "充电宝已归还，感谢使用", "使用时长", "订单金额", "6.00", "元", "再次租借")
        assertEquals("MeiTuanChargeOrderDetail", bill?.pageType)
        assertEquals(6.0, bill!!.amount, .001)
    }
    @Test fun `电影按实付取值而非订单号码`() {
        val bill = meituan("订单详情", "放映结束", "取电影票", "实付金额：", "35.00", "订单号码：", "20261130123456", "订单时间：", "2026-11-30 10:20:00")
        assertEquals("MeiTuanMovieDetail", bill?.pageType)
        assertEquals(35.0, bill!!.amount, .001)
    }
    @Test fun `团购与券分别匹配`() {
        val bill = meituan("已使用", "实付", "20.00", "团购详情", "使用须知", "有效日期", "使用时间", "订单信息")
        assertEquals("MeiTuanGrouponDetail", bill?.pageType)
        val voucher = meituan("待到店使用", "实付", "8.00", "使用须知", "有效日期", "使用时间")
        assertEquals("MeiTuanVoucherDetail", voucher?.pageType)
    }
    @Test fun `买单成功单字标签合并且保持金额位置`() {
        val bill = meituan("买单成功！", "商家A", "实", "付", "金", "额", "：", "18.80", "订", "单", "编", "号", "：", "12345678901234", "复制", "消", "费", "时", "间", "：", "2026-11-30 10:00:00")
        assertEquals("MeiTuanVoucherSuccessDetail", bill?.pageType)
        assertEquals(18.8, bill!!.amount, .001)
    }
    @Test fun `外卖使用合计不重复计算优惠`() {
        val bill = meituan("订单已完成", "实付款", "¥", "15.00", "优惠", "5.00")
        assertEquals("MeiTuanDeliveryDetail", bill?.pageType)
        assertEquals(15.0, bill!!.amount, .001)
    }
    @Test fun `钱包成功页读取状态前金额`() {
        val bill = meituan("账单详情", "24.00", "极速支付成功", "支付方式", "微信", "下单时间", "2026-11-30 10:00:00")
        assertEquals("MeiTuanWalletBillDetail", bill?.pageType)
        assertEquals(24.0, bill!!.amount, .001)
    }
    @Test fun `支付成功行内金额能提取`() {
        assertEquals(9.9, meituan("支付成功 ¥9.90")!!.amount, .001)
    }
    @Test fun `只有金额和未付款不生成账单`() {
        assertNull(meituan("待支付", "实付款", "¥", "15.00"))
        assertNull(meituan("订单已完成", "实付款", "优惠5元"))
    }
    @Test fun `密码键盘即使出现成功文案也不产账`() {
        val page = nodes("支付成功", "¥10.00") + UiNode("", "", "android.widget.Button", "com.tencent.mm:id/tenpay_keyboard_1")
        assertEquals("WechatPayPassword", PageRuleRegistry.matchPage("com.tencent.mm", page))
        assertNull(PageRuleRegistry.extract("com.tencent.mm", page, 0))
    }
    @Test fun `拼多多钱包不再缺少金额字段`() {
        val bill = PageRuleRegistry.extract("com.xunmeng.pinduoduo", nodes("账单详情", "当前状态", "支付成功", "商品详情", "茶叶", "交易单号", "¥12.50"), 0)
        assertEquals(12.5, bill!!.amount, .001)
    }
    @Test fun `发红包按金额捕获组提取`() {
        val bill = PageRuleRegistry.extract("com.tencent.mm", nodes("小张的红包", "红包金额8.88元，等待对方领取"), 0)
        assertEquals(8.88, bill!!.amount, .001)
    }
}
