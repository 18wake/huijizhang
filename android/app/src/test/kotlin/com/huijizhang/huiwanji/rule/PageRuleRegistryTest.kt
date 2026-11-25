package com.huijizhang.huiwanji.rule

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 规则引擎的纯逻辑测试。
 *
 * 用「扁平节点列表」模拟真实页面结构，验证：
 * 1. 页面识别是 AND 语义，缺特征不命中；
 * 2. 字段能按「标签 → 相邻节点」正确抽取；
 * 3. 微信/支付宝的主干页面能产出正确的金额与方向。
 */
class PageRuleRegistryTest {

    private val tv = ElementType.TextView.className

    private fun node(text: String, className: String = tv) =
        UiNode(text = text, contentDescription = "", className = className, viewId = "")

    private fun nodes(vararg texts: String) = texts.map { node(it) }

    @Test
    fun `微信支付成功页能识别并取出金额`() {
        val page = nodes(
            "微信支付",
            "支付成功",
            "¥ 12.34",
            "支付方式",
            "零钱",
            "完成",
        )
        val result = PageRuleRegistry.extract("com.tencent.mm", page, 0L)
        assertNotNull("应命中微信支付成功页", result)
        assertEquals("WeChatPaySuccess", result!!.pageType)
        assertEquals(12.34, result.amount, 0.001)
        assertEquals(BillType.EXPENSE, result.type)
    }

    @Test
    fun `微信账单详情页按标签取金额与时间`() {
        val page = nodes(
            "当前状态",
            "支付成功",
            "支付金额",
            "¥56.00",
            "支付时间",
            "2026-11-20 12:34:56",
            "支付方式",
            "零钱",
        )
        val result = PageRuleRegistry.extract("com.tencent.mm", page, 0L)
        assertNotNull("应命中微信账单详情", result)
        assertEquals("WeChatBillDetail", result!!.pageType)
        assertEquals(56.0, result.amount, 0.001)
        assertEquals(BillType.EXPENSE, result.type)
        assertTrue("时间应被解析", result.timeMillis > 0L)
    }

    @Test
    fun `微信转账-来自 应判为收入`() {
        val page = nodes(
            "当前状态",
            "已存入零钱",
            "转账-来自张三",
            "支付金额",
            "¥88.00",
            "转账时间",
            "2026-11-20 09:00:00",
        )
        val result = PageRuleRegistry.extract("com.tencent.mm", page, 0L)
        assertNotNull(result)
        assertEquals(BillType.INCOME, result!!.type)
    }

    @Test
    fun `只有支付成功字样的普通页面不命中`() {
        // 只有成功短语、缺少页面专属特征 → 不应该识别成可记账页面
        val page = nodes("支付成功", "恭喜您完成支付", "查看详情")
        assertNull(PageRuleRegistry.match("com.tencent.mm", page))
    }

    @Test
    fun `微信主界面四 tab 同时存在时转账页规则不命中`() {
        val page = nodes(
            "微信",
            "通讯录",
            "发现",
            "我",
            "待张三收款",
            "支付方式",
            "零钱",
        )
        assertNull("还在微信首页，不应命中转账页", PageRuleRegistry.match("com.tencent.mm", page))
    }

    @Test
    fun `微信待收款页只识别不产账`() {
        val page = nodes(
            "待张三收款",
            "待你收款",
            "转账金额",
            "¥100.00",
            "转账时间",
            "2026-11-20 12:00:00",
        )
        assertEquals(
            "WeChatTransferDetailWaiting",
            PageRuleRegistry.match("com.tencent.mm", page)?.pageType,
        )
        assertNull(
            "未到账的转账不能记成收入",
            PageRuleRegistry.extract("com.tencent.mm", page, 0L),
        )
    }

    @Test
    fun `微信已收款页记收入`() {
        val page = nodes(
            "转账-来自李四已收款",
            "你已收款，已存入零钱",
            "转账金额",
            "¥88.00",
            "转账时间",
            "2026-11-20 12:00:00",
        )
        val result = PageRuleRegistry.extract("com.tencent.mm", page, 0L)
        assertNotNull(result)
        assertEquals("WeChatTransferDetailReceived", result!!.pageType)
        assertEquals(BillType.INCOME, result.type)
        assertEquals(88.0, result.amount, 0.001)
    }

    @Test
    fun `支付宝支付成功页能取出金额`() {
        val page = nodes("支付成功￥30.00", "完成")
        val result = PageRuleRegistry.extract("com.eg.android.AlipayGphone", page, 0L)
        assertNotNull("应命中支付宝支付成功页", result)
        assertEquals("AlipayPaySuccess", result!!.pageType)
        assertEquals(30.0, result.amount, 0.001)
        assertEquals(BillType.EXPENSE, result.type)
    }

    @Test
    fun `支付宝账单详情能区分收入与支出`() {
        val expense = nodes(
            "交易详情",
            "¥128.00",
            "支付时间",
            "2026-11-20 18:20:00",
            "付款方式",
            "余额宝",
            "商品说明",
            "午餐",
        )
        val e = PageRuleRegistry.extract("com.eg.android.AlipayGphone", expense, 0L)
        assertNotNull(e)
        assertEquals(128.0, e!!.amount, 0.001)
        assertEquals(BillType.EXPENSE, e.type)
        assertEquals("午餐", e.remark)

        val income = nodes(
            "交易详情",
            "收入 ¥50.00",
            "支付时间",
            "2026-11-20 18:20:00",
            "收款方式",
            "余额",
        )
        val i = PageRuleRegistry.extract("com.eg.android.AlipayGphone", income, 0L)
        assertNotNull(i)
        assertEquals(BillType.INCOME, i!!.type)
    }

    @Test
    fun `支付宝优惠券应累加成负数手续费`() {
        val page = nodes(
            "交易详情",
            "¥100.00",
            "支付时间",
            "2026-11-20 10:00:00",
            "付款方式",
            "花呗",
            "碰一下立减",
            "-¥2.00",
            "花呗立减",
            "-¥1.50",
        )
        val result = PageRuleRegistry.extract("com.eg.android.AlipayGphone", page, 0L)
        assertNotNull(result)
        assertEquals(-3.5, result!!.feeAmount, 0.001)
    }

    @Test
    fun `金额解析兼容千分位与元后缀`() {
        assertEquals(1234.56, Extractor.parseAmount("¥1,234.56", true, false)!!, 0.001)
        assertEquals(9.9, Extractor.parseAmount("9.90元", true, false)!!, 0.001)
        assertEquals(20.0, Extractor.parseAmount("已支付 ¥20", true, false)!!, 0.001)
        assertNull("订单号不应被当成金额", Extractor.parseAmount("2026112012345678", true, false))
    }

    @Test
    fun `备注清洗会丢弃长订单号`() {
        val longOrder = node("202611201234567890")
        assertNull(Extractor.CleanRemark().extract(longOrder, M.text("备注")))

        val normal = node("楼下便利店")
        assertEquals("楼下便利店", Extractor.CleanRemark().extract(normal, M.text("备注")))
    }

    @Test
    fun `时间解析支持中文与横杠格式`() {
        assertNotNull(TimeParser.parse("2026年11月20日 12:34:56"))
        assertNotNull(TimeParser.parse("2026-11-20 12:34"))
        assertNotNull(TimeParser.parse("11月20日 08:05"))
        assertNull(TimeParser.parse("刚刚"))
    }

    @Test
    fun `不支持的结构化规则包名返回空`() {
        assertNull(PageRuleRegistry.match("com.example.unknown", nodes("支付成功")))
    }
}
