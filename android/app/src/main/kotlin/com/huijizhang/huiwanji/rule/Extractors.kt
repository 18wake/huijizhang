package com.huijizhang.huiwanji.rule

import java.util.Locale

/**
 * 字段取值器：把锚点节点上的文本转成结构化值。
 * 对齐钱迹 `i9.k` 家族。
 */
internal fun interface Extractor {
    fun extract(node: UiNode, trigger: Matcher): Any?

    // ── 通用 ─────────────────────────────────────────────────────────

    /** 原样返回文本（备注、账户名、商户名）。 */
    data object RawText : Extractor {
        override fun extract(node: UiNode, trigger: Matcher): Any? =
            node.label.ifEmpty { null }
    }

    /**
     * 备注清洗：纯字母数字且超过 [maxLen] 字符的多半是订单号，丢弃。
     * 对齐钱迹 `i9.h`。
     */
    data class CleanRemark(
        private val maxLen: Int = 20,
    ) : Extractor {
        private val pureAlnum = Regex("^[a-zA-Z0-9]+$")

        override fun extract(node: UiNode, trigger: Matcher): Any? {
            val label = node.label
            if (label.isEmpty()) return null
            // 纯数字且较长 → 订单号/流水号，不是备注
            if (label.all { it.isDigit() } && label.length >= 8) return null
            if (pureAlnum.matches(label) && label.length > maxLen) return null
            return label
        }
    }

    /**
     * 金额：清洗后转 Double。
     * 对齐钱迹 `i9.a`：去掉「已支付/支出/收入」「元」「¥」「￥」、逗号与空白，
     * 再按严格金额正则校验（防止把订单号当金额）。
     */
    data class Amount(
        private val strict: Boolean = true,
        /** 是否保留正负号（优惠金额需要负数）。 */
        private val keepSign: Boolean = false,
    ) : Extractor {
        override fun extract(node: UiNode, trigger: Matcher): Any? {
            val label = node.label
            if (label.isEmpty()) return null
            return parseAmount(label, strict, keepSign)
        }
    }

    /** 从文本里用正则抠第一个分组并转 Double。 */
    data class AmountByRegex(
        private val pattern: Regex,
        private val group: Int = 1,
    ) : Extractor {
        override fun extract(node: UiNode, trigger: Matcher): Any? {
            val label = node.label
            if (label.isEmpty()) return null
            val match = pattern.find(label) ?: return null
            val value = match.groupValues.getOrNull(group)?.takeIf { it.isNotEmpty() } ?: return null
            return value.replace(",", "").toDoubleOrNull()
        }
    }

    /** 只取负数金额（支付宝优惠券）。 */
    data object NegativeAmount : Extractor {
        override fun extract(node: UiNode, trigger: Matcher): Any? {
            val label = node.label
            if (label.isEmpty()) return null
            val value = parseAmount(label, strict = false, keepSign = true) ?: return null
            return if (value < 0) value else null
        }
    }

    /** 日期文本：只有匹配日期格式才返回，否则视为不是时间字段。 */
    data object DateText : Extractor {
        private val dateRegex = Regex(
            "^\\d{4}[-./年]\\d{1,2}[-./月]\\d{1,2}(?:日)?(?:\\s*\\d{2}:\\d{2}(?::\\d{2})?)?$",
        )

        override fun extract(node: UiNode, trigger: Matcher): Any? =
            node.label.takeIf { dateRegex.matches(it) }
    }

    /** 固定值：条件出现即写入该值（用于 billType / 来源标记）。 */
    data class Constant(private val value: Any) : Extractor {
        override fun extract(node: UiNode, trigger: Matcher): Any = value
    }

    /** 当前时间戳（支付成功页常常没有时间字段）。 */
    data object Now : Extractor {
        override fun extract(node: UiNode, trigger: Matcher): Any = System.currentTimeMillis()
    }

    /** 自定义取值：同样是 lambda 逃生口（sealed 不允许匿名实现）。 */
    class Custom(
        private val name: String,
        private val body: (UiNode, Matcher) -> Any?,
    ) : Extractor {
        override fun extract(node: UiNode, trigger: Matcher): Any? = body(node, trigger)
        override fun toString(): String = "Custom($name)"
    }

    companion object {
        /** 严格金额正则（对齐钱迹 i9.c.a.f18035b）。 */
        private val AMOUNT_REGEX = Regex(
            "^(?:已支付|支出|收入)?\\s*(?:[-+][¥￥]|[¥￥][-+]|[-+]|[¥￥])?" +
                "(?:\\d{1,3}(?:,\\d{3}){0,2}|\\d{1,9})(?:\\.\\d{1,2})?(?:元)?$",
        )

        /** 需要被剔除的噪声字符。 */
        private val NOISE = Regex("已支付|支出|收入|元|[¥￥,\\s\\u00A0\\u3000]")

        fun parseAmount(raw: String, strict: Boolean, keepSign: Boolean): Double? {
            val trimmed = raw.trim()
            if (trimmed.isEmpty()) return null
            val noPlus = trimmed.replace("+", "")
            if (strict && !AMOUNT_REGEX.matches(noPlus)) return null
            var cleaned = NOISE.replace(noPlus, "")
            if (!keepSign) cleaned = cleaned.replace("-", "")
            if (cleaned.isEmpty() || cleaned == "." || cleaned == "-") return null
            return cleaned.toDoubleOrNull()
        }

        fun formatAmount(value: Double): String =
            String.format(Locale.US, "%.2f", value)
    }
}
