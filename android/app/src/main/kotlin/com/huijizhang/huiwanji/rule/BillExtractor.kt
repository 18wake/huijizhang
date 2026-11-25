package com.huijizhang.huiwanji.rule

/**
 * 单条页面规则的执行器：匹配 → 收集字段 → 二次加工 → 组装结果。
 *
 * 与钱迹 `i9.b.a(rootNode, allNodes)` 的分工一致：
 * - 页面是否命中由 [PageRuleRegistry] 判定（返回 pageType）；
 * - 这里负责「按 pageType 把字段抠出来」。
 *
 * @param fallbackSource 结果里没有来源时的兜底名（如「自动记账」）
 * @param nowMillis 兜底时间（支付成功页往往不含时间字段）
 */
internal class BillExtractor(
    private val fallbackSource: String,
    private val nowMillis: Long = System.currentTimeMillis(),
) {

    /**
     * 执行一条规则。
     * @return 抽取成功返回 [BillResult]；页面结构不满足（缺关键字段）返回 null
     */
    fun extract(rule: PageRule, nodes: List<UiNode>): BillResult? {
        // 集合级条件先判：禁止共存 / 文本序列
        if (!rule.conditions.all { it.holds(nodes) }) return null
        // 只识别、不产账的页面（如微信「待收款」）：不产出账单，
        // 让上层明确区分「这不是交易完成页」。
        if (!rule.produceBill) return null

        val values = LinkedHashMap<String, Any>()

        for (spec in rule.fields) {
            if (values.containsKey(spec.key)) continue
            // 同一字段可能有多个候选写法（例如「支付金额」标签和「¥12.34」大字），
            // 逐个触发点尝试，取第一个能成功抠出值的（对齐钱迹 i9.b 的遍历顺序）。
            for (index in nodes.indices) {
                if (!spec.trigger.matches(nodes[index])) continue
                val targetIndex = spec.anchor.resolve(nodes, index, spec.trigger)
                if (targetIndex < 0) continue
                val node = nodes[targetIndex]

                val value = spec.extractor.extract(node, spec.trigger) ?: continue
                values[spec.key] = value
                val extraKey = spec.extraKey
                if (extraKey != null && node.label.isNotEmpty()) {
                    values[extraKey] = node.label
                }
                break
            }
        }

        // AND 语义只约束 matchers（页面识别）；字段允许部分缺失，
        // 只有金额是硬要求——取不到金额就不产出账单（宁可不记不误记）。
        rule.postProcess?.invoke(values)

        val amount = values[Keys.AMOUNT].asDouble() ?: return null
        if (rule.requireAmount && amount <= 0.0) return null

        val type = values[Keys.BILL_TYPE].asInt() ?: BillType.EXPENSE
        val remark = values[Keys.REMARK].asText()
        val merchant = values[Keys.MERCHANT].asText()
        val firstAsset = values[Keys.FIRST_ASSET].asText()
        val secondAsset = values[Keys.SECOND_ASSET].asText()
        val fee = values[Keys.FEE].asDouble() ?: 0.0
        val timeText = values[Keys.BILL_TIME].asText()

        val timeMillis = when (val raw = values[Keys.BILL_TIME]) {
            is Long -> raw
            is String -> TimeParser.parse(raw) ?: nowMillis
            else -> nowMillis
        }

        val publicValues = values.filterKeys { it !in Keys.INTERNAL_ONLY }

        return BillResult(
            pageType = rule.pageType,
            source = fallbackSource,
            amount = kotlin.math.abs(amount),
            type = type,
            remark = remark,
            timeMillis = timeMillis,
            merchant = merchant,
            firstAsset = firstAsset,
            secondAsset = secondAsset,
            feeAmount = fee,
            timeText = timeText,
            isSuccessPage = isSuccessPage(values),
            raw = publicValues,
        )
    }

    /**
     * 判断是否「交易完成」而非「账单详情回看」。
     * 有明确成功状态字段时按状态判断；否则以「页面存在成功短语」为准。
     */
    private fun isSuccessPage(values: Map<String, Any>): Boolean {
        val status = values[Keys.TRANSACTION_STATUS].asText()
        if (status.isNotEmpty()) {
            return SUCCESS_STATUS.any { status.contains(it) }
        }
        return true
    }

    private companion object {
        val SUCCESS_STATUS = listOf(
            "支付成功", "付款成功", "收款成功", "交易成功", "已收钱",
            "转账成功", "提现成功", "充值成功", "还款成功", "已存入",
            "转入成功", "转出成功", "已完成", "成功",
        )
    }
}

internal fun Any?.asText(): String = when (this) {
    null -> ""
    is String -> this
    else -> toString()
}

internal fun Any?.asDouble(): Double? = when (this) {
    is Double -> this
    is Float -> toDouble()
    is Number -> toDouble()
    is String -> replace(",", "").toDoubleOrNull()
    else -> null
}

internal fun Any?.asInt(): Int? = when (this) {
    is Int -> this
    is Number -> toInt()
    is Boolean -> if (this) 1 else 0
    else -> null
}

/**
 * 时间文本解析，对齐钱迹 `ba.d.e()`。
 * 支持：
 * - `2026年11月20日 12:34:56`
 * - `2026-11-20 12:34`
 * - `11月20日 12:34`
 * - `今天 12:34` / `昨天 12:34`
 */
internal object TimeParser {
    private val FULL_CN = Regex("(\\d{4})年(\\d{1,2})月(\\d{1,2})日\\s*(\\d{1,2}):(\\d{2})(?::(\\d{2}))?")
    private val FULL_DASH = Regex("(\\d{4})[-./](\\d{1,2})[-./](\\d{1,2})\\s*(\\d{1,2}):(\\d{2})(?::(\\d{2}))?")
    private val MONTH_CN = Regex("(\\d{1,2})月(\\d{1,2})日\\s*(\\d{1,2}):(\\d{2})(?::(\\d{2}))?")
    private val TODAY = Regex("(今天|昨天)\\s*(\\d{1,2}):(\\d{2})(?::(\\d{2}))?")
    private val DATE_ONLY_CN = Regex("(\\d{4})年(\\d{1,2})月(\\d{1,2})日")
    private val DATE_ONLY_DASH = Regex("(\\d{4})[-./](\\d{1,2})[-./](\\d{1,2})")

    fun parse(text: String): Long? {
        val input = text.trim()
        if (input.isEmpty()) return null
        return try {
            FULL_CN.find(input)?.let { toMillis(it) }
                ?: FULL_DASH.find(input)?.let { toMillis(it) }
                ?: TODAY.find(input)?.let { toToday(it) }
                ?: MONTH_CN.find(input)?.let { toThisYear(it) }
                ?: DATE_ONLY_CN.find(input)?.let { toDateOnly(it, cn = true) }
                ?: DATE_ONLY_DASH.find(input)?.let { toDateOnly(it, cn = false) }
        } catch (_: Throwable) {
            null
        }
    }

    private fun toMillis(m: MatchResult): Long? {
        val (y, mo, d, h, mi) = listOf(1, 2, 3, 4, 5).map {
            m.groupValues[it].toIntOrNull() ?: return null
        }
        val s = m.groupValues.getOrNull(6)?.toIntOrNull() ?: 0
        return calendar(y, mo - 1, d, h, mi, s)
    }

    private fun toToday(m: MatchResult): Long? {
        val label = m.groupValues[1]
        val h = m.groupValues[2].toIntOrNull() ?: return null
        val mi = m.groupValues[3].toIntOrNull() ?: return null
        val s = m.groupValues.getOrNull(4)?.toIntOrNull() ?: 0
        val cal = java.util.Calendar.getInstance()
        if (label == "昨天") cal.add(java.util.Calendar.DAY_OF_MONTH, -1)
        cal.set(java.util.Calendar.HOUR_OF_DAY, h)
        cal.set(java.util.Calendar.MINUTE, mi)
        cal.set(java.util.Calendar.SECOND, s)
        cal.set(java.util.Calendar.MILLISECOND, 0)
        return cal.timeInMillis
    }

    private fun toThisYear(m: MatchResult): Long? {
        val mo = m.groupValues[1].toIntOrNull() ?: return null
        val d = m.groupValues[2].toIntOrNull() ?: return null
        val h = m.groupValues[3].toIntOrNull() ?: return null
        val mi = m.groupValues[4].toIntOrNull() ?: return null
        val s = m.groupValues.getOrNull(5)?.toIntOrNull() ?: 0
        val year = java.util.Calendar.getInstance().get(java.util.Calendar.YEAR)
        return calendar(year, mo - 1, d, h, mi, s)
    }

    private fun toDateOnly(m: MatchResult, cn: Boolean): Long? {
        val y = m.groupValues[1].toIntOrNull() ?: return null
        val mo = m.groupValues[2].toIntOrNull() ?: return null
        val d = m.groupValues[3].toIntOrNull() ?: return null
        return calendar(y, mo - 1, d, 0, 0, 0)
    }

    private fun calendar(y: Int, mo: Int, d: Int, h: Int, mi: Int, s: Int): Long {
        val cal = java.util.Calendar.getInstance()
        cal.set(java.util.Calendar.YEAR, y)
        cal.set(java.util.Calendar.MONTH, mo)
        cal.set(java.util.Calendar.DAY_OF_MONTH, d)
        cal.set(java.util.Calendar.HOUR_OF_DAY, h)
        cal.set(java.util.Calendar.MINUTE, mi)
        cal.set(java.util.Calendar.SECOND, s)
        cal.set(java.util.Calendar.MILLISECOND, 0)
        return cal.timeInMillis
    }
}
