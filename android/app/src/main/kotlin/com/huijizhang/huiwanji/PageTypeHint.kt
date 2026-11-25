package com.huijizhang.huiwanji

/**
 * 文本级页面标注（启发式兜底路径专用）。
 *
 * 结构化规则引擎（[com.huijizhang.huiwanji.rule.PageRuleRegistry]）按节点结构识别；
 * 这里只在结构化未命中、退回整页文本启发式时，给日志标一个粗略 pageType。
 * 语义保持 AND：所有关键词都出现才算命中。
 */
internal object PageTypeHint {

    data class Rule(val pageType: String, val keywords: List<String>)

    private val rules: Map<String, List<Rule>> = mapOf(
        "com.tencent.mm" to listOf(
            Rule("WeChatPaySuccess", listOf("支付成功")),
            Rule("WeChatBillDetail", listOf("当前状态", "交易成功")),
            Rule("WeChatBillDetail", listOf("已收钱", "收款时间")),
            Rule("WechatPayPassword", listOf("密码框", "付款方式")),
            Rule("WeChatTransferDetail", listOf("转账-转给", "转账时间")),
            Rule("WeChatTransferInDetail", listOf("商家转账-来自", "收款方式")),
            Rule("WechatPersonalRedPacketSend", listOf("红包金额", "等待对方领取")),
            Rule("WechatChargeDetail", listOf("零钱充值", "充值完成")),
            Rule("WechatWithdrawSuccess", listOf("发起提现申请", "到账银行卡")),
            Rule("WechatWithdrawDetail", listOf("零钱提现", "提现金额", "申请时间")),
        ),
        "com.eg.android.AlipayGphone" to listOf(
            Rule("AlipayPaySuccess", listOf("支付成功￥")),
            Rule("AlipayBillDetail", listOf("交易成功", "支付时间")),
            Rule("AlipayBillDetail", listOf("收款成功", "收款时间")),
            Rule("AlipayTransfer", listOf("转账成功", "收款方")),
            Rule("AlipayTransferOut", listOf("转出成功", "到账账户")),
            Rule("AlipayWithdraw", listOf("提现成功", "提现金额", "到账银行卡")),
            Rule("AlipayCharge", listOf("充值成功", "付款方式")),
            Rule("AlipayQRCodeReceiveDetail", listOf("账单详情", "已收款")),
            Rule("AlipaySendRedPacket", listOf("发的红包", "查看红包记录")),
            Rule("AlipayYuLiBaoIncomeDetail", listOf("收益到账", "余额")),
        ),
        "com.unionpay" to listOf(
            Rule("UnionpayPaySuccess", listOf("支付成功", "付款方式")),
            Rule("UnionpayBillDetail", listOf("云闪付交易详情", "交易成功", "订单金额")),
            Rule("UnionpayTransferDetail", listOf("云闪付交易详情", "转账金额", "转账到")),
        ),
        "com.jingdong.app.mall" to listOf(
            Rule("JingDongPaySuccess", listOf("支付成功", "¥")),
            Rule("JingDongOrderDetail", listOf("订单状态", "实付款")),
        ),
        "com.sankuai.meituan" to listOf(
            Rule("MeituanPaySuccess", listOf("支付成功", "实付")),
        ),
        "com.xunmeng.pinduoduo" to listOf(
            Rule("PddOrderDetail", listOf("交易成功", "商品名称")),
            Rule("PddWalletBillDetail", listOf("账单详情", "支付成功", "商户单号")),
        ),
        "com.ss.android.ugc.aweme" to listOf(
            Rule("DouyinPaySuccess", listOf("支付成功", "支付方式")),
            Rule("DouyinOrderDetail", listOf("支付成功", "交易单号")),
        ),
        "com.taobao.taobao" to listOf(
            Rule("TaobaoPaySuccess", listOf("付款成功")),
            Rule("TaobaoOrderDetail", listOf("交易成功", "实付款")),
        ),
    )

    /** 返回粗略 pageType；未命中返回 null。 */
    fun match(pkg: String, body: String): String? {
        val list = rules[pkg] ?: return null
        for (rule in list) {
            if (rule.keywords.all { body.contains(it) }) return rule.pageType
        }
        return null
    }

    fun supports(pkg: String): Boolean = rules.containsKey(pkg)
}
