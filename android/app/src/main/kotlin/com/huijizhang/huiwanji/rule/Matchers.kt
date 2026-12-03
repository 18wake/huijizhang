package com.huijizhang.huiwanji.rule

import android.view.accessibility.AccessibilityNodeInfo

/**
 * 规则引擎的节点快照。
 *
 * 钱迹的做法是把 `AccessibilityNodeInfo` 扁平化成列表后按下标取前后节点；
 * 快照化有两个好处：
 * 1. 规则匹配可以在后台线程跑，快照是纯数据，不会因为节点被回收而崩溃；
 * 2. 页面规则可以写成可读的「标签 → 下一节点」结构，而不是在整页文本里 grep。
 *
 * 快照必须在无障碍回调线程里构建，构建完由调用方负责 recycle 原节点。
 */
internal class UiNode(
    val text: String,
    val contentDescription: String,
    val className: String,
    val viewId: String,
) {
    /** 有效文本：text 优先，contentDescription 兜底（对齐钱迹 r9.k.a）。 */
    val label: String
        get() = if (text.isNotEmpty()) text else contentDescription

    val hasLabel: Boolean
        get() = label.isNotEmpty()

    companion object {
        /**
         * 深度优先扁平化节点树，语义对齐钱迹 `ba.d.a()`：
         * - 跳过「TextView/Button 但文本为空」的节点；
         * - 跳过「View 且文本/描述/viewId 全空且无子节点」的叶子；
         * - 其余节点按 DFS 前序入列，父子相邻关系直接决定「上一节点/下一节点」。
         *
         * @param windowId 只采集该窗口的节点；null 表示不限。
         */
        fun flatten(
            root: AccessibilityNodeInfo?,
            windowId: Int? = null,
            maxDepth: Int = 40,
            maxNodes: Int = 4000,
        ): ArrayList<UiNode> {
            val out = ArrayList<UiNode>(64)
            try {
                visit(root, out, windowId, 0, maxDepth, maxNodes)
            } catch (_: Throwable) {
                // 单个节点异常不影响整体采集
            }
            return out
        }

        private fun visit(
            node: AccessibilityNodeInfo?,
            out: ArrayList<UiNode>,
            windowId: Int?,
            depth: Int,
            maxDepth: Int,
            maxNodes: Int,
        ) {
            if (node == null || !node.isVisibleToUser || depth > maxDepth || out.size >= maxNodes) return
            if (windowId != null && node.windowId != windowId) return

            val text = node.text?.toString()?.trim().orEmpty()
            val desc = node.contentDescription?.toString()?.trim().orEmpty()
            val cls = node.className?.toString().orEmpty()
            val viewId = node.viewIdResourceName.orEmpty()

            val skip = when (cls) {
                CLASS_TEXT_VIEW, CLASS_BUTTON -> text.isEmpty()
                CLASS_VIEW -> text.isEmpty() && desc.isEmpty() &&
                    viewId.isEmpty() && node.childCount <= 0
                else -> false
            }
            if (!skip) out.add(UiNode(text, desc, cls, viewId))

            val count = node.childCount
            for (i in 0 until count) {
                visit(node.getChild(i), out, windowId, depth + 1, maxDepth, maxNodes)
            }
        }

        const val CLASS_TEXT_VIEW = "android.widget.TextView"
        const val CLASS_BUTTON = "android.widget.Button"
        const val CLASS_VIEW = "android.view.View"
    }
}

/** 控件类型，对齐钱迹 `r9.a`。 */
internal enum class ElementType(val className: String) {
    TextView("android.widget.TextView"),
    Image("android.widget.Image"),
    ImageView("android.widget.ImageView"),
    Button("android.widget.Button"),
    View("android.view.View"),
    ViewGroup("android.view.ViewGroup"),
    WebView("android.webkit.WebView"),
    FrameLayout("android.widget.FrameLayout"),
    LinearLayout("android.widget.LinearLayout"),
    EditText("android.widget.EditText"),
}

/** 文本匹配方式，对齐钱迹 `r9.f`。 */
internal enum class MatchType {
    /** 完全相等。 */
    EXACT,

    /** 包含。 */
    CONTAINS,

    /** 前缀。 */
    STARTS_WITH,

    /** 后缀。 */
    ENDS_WITH,

    /** 正则 find()。 */
    REGEX,

    /** viewId 完全相等。 */
    VIEW_ID,
}

/** 匹配器，对齐钱迹 `r9.g` 家族。 */
internal sealed interface Matcher {
    fun matches(node: UiNode): Boolean

    /** 文本匹配器：页面规则里最常用的一种。 */
    class Text(
        private val type: MatchType,
        private val value: String,
        private val elementType: ElementType? = null,
        private val skipElementTypeCheck: Boolean = false,
    ) : Matcher {
        private val regex: Regex? = if (type == MatchType.REGEX) Regex(value) else null

        override fun matches(node: UiNode): Boolean {
            if (elementType != null) {
                if (node.className != elementType.className) return false
            } else if (!skipElementTypeCheck && !isTextLike(node.className)) {
                return false
            }
            val label = node.label
            if (label.isEmpty()) return false
            return when (type) {
                MatchType.EXACT -> label == value
                MatchType.CONTAINS -> label.contains(value)
                MatchType.STARTS_WITH -> label.startsWith(value)
                MatchType.ENDS_WITH -> label.endsWith(value)
                MatchType.REGEX -> regex!!.containsMatchIn(label)
                MatchType.VIEW_ID -> node.viewId == value
            }
        }

        override fun toString(): String = "Text($type, \"$value\")"
    }

    /** OR 组合：任一子匹配器成立即可。 */
    class AnyOf(private val children: List<Matcher>) : Matcher {
        override fun matches(node: UiNode): Boolean = children.any { it.matches(node) }
        override fun toString(): String = "AnyOf(${children.size})"
    }

    /** 仅按控件类型匹配。 */
    class ClassIs(private val elementType: ElementType) : Matcher {
        override fun matches(node: UiNode): Boolean = node.className == elementType.className
        override fun toString(): String = "ClassIs($elementType)"
    }

    /**
     * 自定义匹配器：把判定逻辑写成 lambda。
     * Kotlin 的 sealed interface 不允许匿名实现，用这个类做逃生口。
     */
    class Predicate(
        private val name: String,
        private val test: (UiNode) -> Boolean,
    ) : Matcher {
        override fun matches(node: UiNode): Boolean = test(node)
        override fun toString(): String = "Predicate($name)"
    }

    companion object {
        /** 允许承载文本的控件类型（钱迹 r9.k.b 的白名单）。 */
        private val TEXT_LIKE = setOf(
            ElementType.TextView, ElementType.ImageView, ElementType.Image,
            ElementType.Button, ElementType.View, ElementType.LinearLayout,
        )

        fun isTextLike(className: String): Boolean {
            // Flutter / Lynx 会把文本塞进自绘容器
            if (className == "com.lynx.tasm.behavior.ui.text.FlattenUIText") return true
            return TEXT_LIKE.any { it.className == className }
        }
    }
}

/**
 * 页面规则必须满足的集合级条件（跨节点判定）。
 * 对齐钱迹 `r9.c`：这类条件不针对单个节点，而是对「扁平化后的整个节点列表」成立。
 */
internal fun interface PageCondition {
    fun holds(nodes: List<UiNode>): Boolean

    /** 禁止共存：这些匹配器不能**同时**在页面里成立。 */
    class ForbiddenAll(private val children: List<Matcher>) : PageCondition {
        override fun holds(nodes: List<UiNode>): Boolean {
            val hit = children.filter { child -> nodes.any { child.matches(it) } }
            return hit.size != children.size
        }

        override fun toString(): String = "ForbiddenAll(${children.size})"
    }

    /** 文本序列：在扁平节点列表中**连续**出现。 */
    class TextSequence(
        private val sequence: List<String>,
        private val elementType: ElementType? = null,
    ) : PageCondition {
        override fun holds(nodes: List<UiNode>): Boolean {
            if (sequence.isEmpty()) return true
            if (nodes.size < sequence.size) return false
            for (start in 0..(nodes.size - sequence.size)) {
                var ok = true
                for (offset in sequence.indices) {
                    val matcher = Matcher.Text(
                        MatchType.EXACT, sequence[offset], elementType,
                    )
                    if (!matcher.matches(nodes[start + offset])) {
                        ok = false
                        break
                    }
                }
                if (ok) return true
            }
            return false
        }

        override fun toString(): String = "TextSequence($sequence)"
    }
}
