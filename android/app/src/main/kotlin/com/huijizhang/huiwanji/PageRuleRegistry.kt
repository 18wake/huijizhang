package com.huijizhang.huiwanji

/**
 * 页面规则注册表（支付类 App 页面识别规则表）。
 *
 * 匹配策略（修复「任何页面都误触」）：
 * - AND 语义：一条规则的**所有**关键词都出现在页面文本中才算命中（不再是任一命中）。
 * - 强关键词：只用「支付成功/转账成功/提现成功」等完整成功短语 + 页面专属签名词，
 *   删除「首页/完成/余额」等通用词（微信底部导航恒有「首页」→ 旧 OR 语义条条误触）。
 * - 仅作 pageType 诊断标注；是否真正弹窗由 AutoRecordAccessibilityService 的
 *   「强成功短语 + 金额紧邻关键词 + 非列表页」三重闸门决定。
 */
object PageRuleRegistry {

    data class Rule(val pageType: String, val keywords: List<String>)

    private val rules: Map<String, List<Rule>> = mapOf(
        // ───── 微信 ─────
        "com.tencent.mm" to listOf(
            Rule("WeChatPaySuccess", listOf("支付成功")),
            Rule("WeChatBillDetail", listOf("当前状态", "到账时间", "交易成功")),
            Rule("WeChatBillDetail", listOf("已收钱", "收款时间")),
            Rule("WechatPayPassword", listOf("密码框", "付款方式")),
            Rule("WeChatTransferDetail", listOf("转账-转给", "转账时间")),
            Rule("WeChatTransferDetailWaiting", listOf("待", "收款", "转账时间")),
            Rule("WeChatTransferInDetail", listOf("商家转账-来自", "收款方式")),
            Rule("WechatPersonalRedPacketSend", listOf("红包金额", "等待对方领取")),
            Rule("WechatChargeDetail", listOf("零钱充值", "充值完成")),
            Rule("WechatWithdrawSuccess", listOf("发起提现申请", "到账银行卡")),
            Rule("WechatWithdrawDetail", listOf("零钱提现", "提现金额", "申请时间")),
        ),
        // ───── 支付宝 ─────
        "com.eg.android.AlipayGphone" to listOf(
            Rule("AlipayPaySuccess", listOf("支付成功￥")),
            Rule("AlipayBillDetail", listOf("交易成功", "支付时间")),
            Rule("AlipayBillDetail", listOf("收款成功", "收款时间")),
            Rule("AlipayBillDetail", listOf("已全额退款")),
            Rule("AlipayBillDetail", listOf("代付成功")),
            Rule("AlipayBillDetail", listOf("免密支付成功")),
            Rule("AlipayBillDetail", listOf("自动扣款成功")),
            Rule("AlipayBillDetail", listOf("还款成功")),
            Rule("AlipayTransfer", listOf("转账成功", "收款方")),
            Rule("AlipayTransferOut", listOf("转出成功", "到账账户")),
            Rule("AlipayWithdraw", listOf("提现成功", "提现金额", "到账银行卡")),
            Rule("AlipayCharge", listOf("充值成功", "付款方式")),
            Rule("AlipayQRCodeReceiveDetail", listOf("账单详情", "已收款")),
            Rule("AlipaySendRedPacket", listOf("发的红包", "查看红包记录")),
            Rule("AlipayYuLiBaoIncomeDetail", listOf("收益到账", "余额")),
            Rule("AlipayYuLiBaoTransferInSuccess", listOf("转入成功", "开始计算收益")),
        ),
        // ───── 云闪付 ─────
        "com.unionpay" to listOf(
            Rule("UnionpayPaySuccess", listOf("支付成功", "付款方式")),
            Rule("UnionpayBillDetail", listOf("云闪付交易详情", "交易成功", "订单金额")),
            Rule("UnionpayTransferDetail", listOf("云闪付交易详情", "转账金额", "转账到")),
            Rule("UnionpayTransferSuccess", listOf("转账成功", "继续转账")),
            Rule("UnionpayMessageOrderDetail", listOf("银联交易详情", "交易时间", "交易类别")),
        ),
        // ───── 京东 ─────
        "com.jingdong.app.mall" to listOf(
            Rule("JingDongPaySuccess", listOf("支付成功", "¥")),
            Rule("JingDongOrderDetail", listOf("订单状态", "实付款")),
            Rule("JingDongWalletBillDetail", listOf("账单详情", "交易成功", "总订单编号")),
            Rule("JingDongAihuishouOrderDetail", listOf("回收成功", "合计收款")),
        ),
        // ───── 美团 ─────
        "com.sankuai.meituan" to listOf(
            Rule("MeituanPaySuccess", listOf("支付成功 ¥")),
            Rule("MeituanOrderComplete", listOf("买单成功", "实付金额")),
            Rule("MeituanGroupBuy", listOf("团购详情", "使用须知")),
            Rule("MeituanMovie", listOf("取电影票", "实付金额")),
            Rule("MeituanPowerBank", listOf("充电宝已归还", "订单金额")),
            Rule("MeituanTakeout", listOf("订单已完成", "实付款", "预计送达")),
            Rule("MeituanConsume", listOf("已消费", "实付", "订单编号")),
        ),
        "com.sankuai.meituan.takeoutnew" to listOf(
            Rule("MeituanTakeout", listOf("订单已完成", "实付款", "预计送达")),
        ),
        // ───── 拼多多 ─────
        "com.xunmeng.pinduoduo" to listOf(
            Rule("PddOrderDetail", listOf("交易成功", "商品名称")),
            Rule("PddWalletBillDetail", listOf("账单详情", "支付成功", "商户单号")),
        ),
        // ───── 抖音 ─────
        "com.ss.android.ugc.aweme" to listOf(
            Rule("DouyinPaySuccess", listOf("支付成功", "支付方式")),
            Rule("DouyinTransferDetail", listOf("转账详情", "已收款", "收款时间")),
            Rule("DouyinOrderDetail", listOf("支付成功", "交易单号")),
        ),
        // ───── 数字人民币（按页面特征兜底）─────
        "cn.gov.pbc.dcep" to listOf(
            Rule("DcepPaySuccess", listOf("支付成功")),
            Rule("DcepTransferSuccess", listOf("转账成功")),
        ),
        // ───── 电商 / 本地生活 / 出行（参照开源自动记账项目的覆盖面扩充）─────
        "com.taobao.taobao" to listOf(
            Rule("TaobaoPaySuccess", listOf("付款成功")),
            Rule("TaobaoOrderDetail", listOf("交易成功", "实付款")),
        ),
        "com.tmall.wireless" to listOf(
            Rule("TmallPaySuccess", listOf("付款成功")),
            Rule("TmallOrderDetail", listOf("交易成功", "实付款")),
        ),
        "com.jd.jrapp" to listOf(
            Rule("JdFinancePaySuccess", listOf("支付成功")),
        ),
        "me.ele" to listOf(
            Rule("ElemePaySuccess", listOf("支付成功")),
            Rule("ElemeOrderDetail", listOf("订单已支付")),
        ),
        "com.dianping.v1" to listOf(
            Rule("DianpingPaySuccess", listOf("支付成功")),
        ),
        "com.sdu.didi.psnger" to listOf(
            Rule("DidiPaySuccess", listOf("支付成功")),
            Rule("DidiOrderPaid", listOf("行程结束", "实付")),
        ),
        "ctrip.android.view" to listOf(
            Rule("CtripPaySuccess", listOf("支付成功")),
        ),
        "com.tongcheng.android" to listOf(
            Rule("TongchengPaySuccess", listOf("支付成功")),
        ),
        "com.MobileTicket" to listOf(
            Rule("RailwayPaySuccess", listOf("支付成功")),
        ),
        "com.suning.mobile.ebuy" to listOf(
            Rule("SuningPaySuccess", listOf("支付成功")),
        ),
        "com.ubmain" to listOf(
            Rule("VipPaySuccess", listOf("支付成功")),
        ),
        "com.netease.yanxuan" to listOf(
            Rule("YanxuanPaySuccess", listOf("支付成功")),
        ),
        "com.taobao.idlefish" to listOf(
            Rule("XianyuPaySuccess", listOf("付款成功")),
            Rule("XianyuBillDetail", listOf("交易成功", "实付款")),
        ),
        "com.wuba.zhuanzhuan" to listOf(
            Rule("ZhuanzhuanPaySuccess", listOf("支付成功")),
        ),
        "com.ss.android.ugc.aweme.lite" to listOf(
            Rule("DouyinLitePaySuccess", listOf("支付成功", "支付方式")),
            Rule("DouyinLiteOrderDetail", listOf("支付成功", "交易单号")),
        ),
    )

    /**
     * 匹配页面类型（AND 语义：所有关键词都出现才命中）。返回 pageType 或 null。
     * 仅作诊断标注；弹窗闸门在 [AutoRecordAccessibilityService]。
     */
    fun match(pkg: String, body: String): String? {
        val list = rules[pkg] ?: return null
        for (rule in list) {
            if (rule.keywords.all { body.contains(it) }) {
                return rule.pageType
            }
        }
        return null
    }

    /** 该包名是否在规则注册表中。 */
    fun supports(pkg: String): Boolean = rules.containsKey(pkg)
}
