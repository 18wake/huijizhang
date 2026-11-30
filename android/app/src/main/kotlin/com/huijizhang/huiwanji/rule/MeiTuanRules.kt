package com.huijizhang.huiwanji.rule

/** 按页面特征适配的美团规则。只从带标签的金额位置提取，避免订单号干扰。 */
internal object MeiTuanRules {
    private val money = M.regex("^(?:已支付|支出|收入)?\\s*[-+¥￥]?(?:\\d{1,3}(?:,\\d{3})*|\\d+)(?:\\.\\d{1,2})?(?:元)?$")
    private fun text(vararg labels: String) = M.anyOf(labels.map { M.text(it) })
    private fun amount(vararg labels: String) = FieldSpec(text(*labels),
        Anchor.NextMatch(money, maxSteps = 4), Extractor.Amount(), Keys.AMOUNT)
    private fun value(key: String, vararg labels: String) = FieldSpec(text(*labels),
        Anchor.NextTextNotEmpty(), Extractor.RawText, key)
    private fun plan(name: String, matchers: List<Matcher>, fields: List<FieldSpec>,
        conditions: List<PageCondition> = emptyList()) = PageRule(name, matchers, conditions,
        fields + listOf(value(Keys.FIRST_ASSET, "支付方式", "付款方式"),
            value(Keys.BILL_TIME, "下单时间", "下单时间：", "订单时间：", "消费时间：")),
        postProcess = { it[Keys.BILL_TYPE] = BillType.EXPENSE })

    val rules = listOf(
        plan("MeiTuanPaySuccess", listOf(M.regex("支付成功 [¥￥]\\d+(?:\\.\\d{1,2})?")), listOf(
            FieldSpec(M.regex("支付成功 [¥￥]\\d+(?:\\.\\d{1,2})?"), Anchor.Current,
                Extractor.AmountByRegex(Regex("支付成功 [¥￥](\\d+(?:\\.\\d{1,2})?)")), Keys.AMOUNT))),
        plan("MeiTuanBikeOrderDetail", listOf(M.regex("已支付\\d+(?:\\.\\d{1,2})?元"),
            M.text("费用申诉"), M.text("车辆报修"), M.regex("骑行\\d+分\\d+秒")), listOf(
            FieldSpec(M.regex("已支付\\d+(?:\\.\\d{1,2})?元"), Anchor.Current,
                Extractor.AmountByRegex(Regex("已支付(\\d+(?:\\.\\d{1,2})?)元")), Keys.AMOUNT),
            FieldSpec(M.regex("\\d{4}-\\d{2}-\\d{2} \\d{2}:\\d{2}:\\d{2}"),
                Anchor.Current, Extractor.DateText, Keys.BILL_TIME),
            FieldSpec(M.regex("骑行\\d+分\\d+秒"), Anchor.Current, Extractor.RawText, Keys.REMARK))),
        plan("MeiTuanChargeOrderDetail", listOf(M.text("订单完成"), M.text("充电宝已归还，感谢使用"),
            M.text("使用时长"), M.text("订单金额"), M.text("再次租借")), listOf(amount("订单金额"), FieldSpec(M.text("元"), Anchor.Previous, Extractor.Amount(), Keys.AMOUNT))),
        plan("MeiTuanMovieDetail", listOf(text("订单详情"), text("实付金额："), text("订单号码："),
            M.anyOf(M.text("放映结束"), M.regex(".*\\d{2}:\\d{2}开场.*")), text("展开取票码", "取电影票")),
            listOf(amount("实付金额："), value(Keys.REMARK, "放映结束"))),
        plan("MeiTuanGrouponDetail", listOf(M.text("已使用"), M.text("团购详情"), M.text("使用须知"),
            M.text("有效日期"), M.text("使用时间"), M.text("订单信息"), M.text("实付")),
            listOf(amount("实付"), value(Keys.REMARK, "已使用"))),
        plan("MeiTuanVoucherSuccessDetail", listOf(M.text("买单成功！"), M.text("实付金额："),
            M.text("订单编号："), M.text("复制"), M.text("消费时间：")),
            listOf(amount("实付金额："), value(Keys.MERCHANT, "买单成功！"))),
        plan("MeiTuanVoucherDetail", listOf(text("已使用", "待到店使用"), M.text("实付"),
            M.text("使用须知"), M.text("有效日期"), M.text("使用时间")),
            listOf(amount("实付"), value(Keys.REMARK, "已使用", "立即用券 到店取"))),
        plan("MeiTuanDeliveryDetail", listOf(M.anyOf(M.text("订单已完成", MatchType.CONTAINS),
            M.regex(".*已提前\\d+分钟送达"), M.regex(".*预计送达")), text("合计", "实付款")),
            listOf(amount("实付款", "合计"), value(Keys.REMARK, "商品费用", "配送服务"))),
        plan("MeiTuanWalletBillDetail", listOf(M.text("账单详情"),
            text("支付成功", "先用后付自动扣款成功", "极速支付成功"), M.text("支付方式"), M.text("下单时间")),
            listOf(FieldSpec(text("支付成功", "先用后付自动扣款成功", "极速支付成功"),
                Anchor.Previous, Extractor.Amount(), Keys.AMOUNT))),
    )

    // 某些 H5 页把标签拆成单字节点；只合并已知标签，保留其后金额和时间节点。
    fun normalize(nodes: List<UiNode>): List<UiNode> {
        val sequences = listOf("实付金额：", "买单共省：", "订单编号：", "消费时间：")
        val out = ArrayList<UiNode>()
        var i = 0
        while (i < nodes.size) {
            val sequence = sequences.firstOrNull { label ->
                i + label.length <= nodes.size && label.indices.all { nodes[i + it].label == label[it].toString() }
            }
            if (sequence != null) {
                val node = nodes[i]
                out.add(UiNode(sequence, "", node.className, node.viewId))
                i += sequence.length
            } else out.add(nodes[i++])
        }
        return out
    }
}
