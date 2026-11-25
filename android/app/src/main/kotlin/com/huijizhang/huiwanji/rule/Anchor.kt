package com.huijizhang.huiwanji.rule

/**
 * 字段取值的「锚点」：trigger 命中后，从哪个节点上取文本。
 * 对齐钱迹 `i9.g` 家族。
 */
internal sealed interface Anchor {
    /** 直接用 trigger 命中的节点。 */
    data object Current : Anchor

    /** 下一个节点。 */
    data object Next : Anchor

    /** 上一个节点。 */
    data object Previous : Anchor

    /** 向下找第一个指定控件类型且有文本的节点。 */
    data class NextByType(val elementType: ElementType) : Anchor

    /** 向下最多 [maxSteps] 步内，找满足 [matcher] 且有文本的节点。 */
    data class NextMatch(
        val matcher: Matcher,
        val elementType: ElementType? = null,
        val maxSteps: Int = 10,
    ) : Anchor

    /** 向下找第一个文本不等于 [excludeText] 且有文本的节点。 */
    data class NextTextExcludeText(
        val excludeText: String,
        val elementType: ElementType? = null,
    ) : Anchor

    /** 向下找第一个文本非空、且控件类型不在 [excludeElementTypes] 的节点。 */
    data class NextTextNotEmpty(
        val excludeElementTypes: List<ElementType> = emptyList(),
        val elementType: ElementType? = null,
    ) : Anchor

    /** 向上找第一个文本非空、且控件类型不在 [excludeElementTypes] 的节点。 */
    data class PreviousTextNotEmpty(
        val excludeElementTypes: List<ElementType> = emptyList(),
    ) : Anchor

    /**
     * 按锚点解析出节点下标；找不到返回 -1。
     * @param index trigger 命中节点的下标
     */
    fun resolve(nodes: List<UiNode>, index: Int, trigger: Matcher): Int {
        if (index < 0 || index >= nodes.size) return -1
        return when (this) {
            Current -> if (nodes[index].hasLabel) index else -1
            Next -> if (nodes.getOrNull(index + 1)?.hasLabel == true) index + 1 else -1
            Previous -> if (nodes.getOrNull(index - 1)?.hasLabel == true) index - 1 else -1

            is NextByType -> {
                var i = index + 1
                var found = -1
                while (i < nodes.size) {
                    val node = nodes[i]
                    if (node.className == elementType.className && node.hasLabel) {
                        found = i
                        break
                    }
                    i++
                }
                found
            }

            is NextMatch -> {
                var i = index + 1
                var steps = 0
                var found = -1
                while (i < nodes.size && steps < maxSteps) {
                    val node = nodes[i]
                    val typeOk = elementType == null || node.className == elementType.className
                    if (typeOk && node.hasLabel && matcher.matches(node)) {
                        found = i
                        break
                    }
                    i++
                    steps++
                }
                found
            }

            is NextTextExcludeText -> {
                var i = index + 1
                var found = -1
                while (i < nodes.size) {
                    val node = nodes[i]
                    val typeOk = elementType == null || node.className == elementType.className
                    if (typeOk && node.hasLabel && node.label != excludeText) {
                        found = i
                        break
                    }
                    i++
                }
                found
            }

            is NextTextNotEmpty -> {
                var i = index + 1
                var found = -1
                while (i < nodes.size) {
                    val node = nodes[i]
                    val typeOk = elementType == null || node.className == elementType.className
                    val excluded = excludeElementTypes.any { it.className == node.className }
                    if (typeOk && !excluded && node.hasLabel) {
                        found = i
                        break
                    }
                    i++
                }
                found
            }

            is PreviousTextNotEmpty -> {
                var i = index - 1
                var found = -1
                while (i >= 0) {
                    val node = nodes[i]
                    val excluded = excludeElementTypes.any { it.className == node.className }
                    if (!excluded && node.hasLabel) {
                        found = i
                        break
                    }
                    i--
                }
                found
            }
        }
    }
}
