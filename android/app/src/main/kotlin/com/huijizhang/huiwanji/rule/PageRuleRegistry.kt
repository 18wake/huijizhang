package com.huijizhang.huiwanji.rule

/**
 * 包名 → 页面规则集。
 *
 * 职责对应钱迹的 `s9.b`（匹配）+ `i9.d`（pageType → 提取器映射）：
 * [matchPage] 找出当前页面是哪个 pageType，[extract] 再用同一条规则把字段抠出来。
 */
internal object PageRuleRegistry {

    /** 单个 App 的规则集。 */
    private class AppRules(
        val packageName: String,
        val source: String,
        val rules: List<PageRule>,
    )

    private val apps: List<AppRules> = listOf(
        AppRules("com.tencent.mm", "WeChat", WeChatRules.rules),
        AppRules("com.eg.android.AlipayGphone", "AliPay", AlipayRules.rules),
        AppRules("com.xunmeng.pinduoduo", "PDD", OtherAppRules.pinduoduo),
        AppRules("com.unionpay", "UnionPay", OtherAppRules.unionPay),
        AppRules("com.jingdong.app.mall", "JingDong", OtherAppRules.jingDong),
        AppRules("com.sankuai.meituan", "MeiTuan", MeiTuanRules.rules + OtherAppRules.meiTuan),
        AppRules("com.ss.android.ugc.aweme", "DouYin", OtherAppRules.douYin),
        AppRules("com.taobao.taobao", "TaoBao", OtherAppRules.taoBao),
        AppRules("cn.gov.pbc.dcep", "DCEP", OtherAppRules.dcep),
    )

    private val byPackage: Map<String, AppRules> = apps.associateBy { it.packageName }

    /** 该包名是否有结构化规则（没有的走整页文本启发式兜底）。 */
    fun supports(pkg: String): Boolean = byPackage.containsKey(pkg)

    /** 支持的包名列表（诊断用）。 */
    val supportedPackages: Set<String> get() = byPackage.keys

    /** 规则覆盖清单，供诊断和回归检查使用。 */
    val pageTypes: Set<String> get() = apps.flatMap { it.rules }.map { it.pageType }.toSet()

    /**
     * 识别页面类型。按注册顺序逐条匹配，第一条全部 matcher 成立的即为命中。
     * @return 命中的页面类型；未命中返回 null
     */
    fun matchPage(pkg: String, nodes: List<UiNode>): String? =
        match(pkg, nodes)?.pageType

    /** 识别页面并返回规则本身。 */
    fun match(pkg: String, nodes: List<UiNode>): PageMatch? {
        val app = byPackage[pkg] ?: return null
        val pageNodes = if (pkg == "com.sankuai.meituan") MeiTuanRules.normalize(nodes) else nodes
        if (nodes.isEmpty()) return null
        for (rule in app.rules) {
            if (!rule.conditions.all { it.holds(pageNodes) }) continue
            val allMatched = rule.matchers.all { matcher -> pageNodes.any { matcher.matches(it) } }
            if (allMatched) return PageMatch(rule.pageType, rule)
        }
        return null
    }

    /**
     * 识别并抽取。命中页面但取不到金额时返回 null（不产出账单）。
     *
     * @param nowMillis 兜底时间戳（支付成功页常常不带时间字段）
     */
    fun extract(pkg: String, nodes: List<UiNode>, nowMillis: Long): BillResult? {
        val app = byPackage[pkg] ?: return null
        val match = match(pkg, nodes) ?: return null
        val rule = match.rule ?: return null
        if (!rule.produceBill) return null
        return BillExtractor(app.source, nowMillis).extract(rule,
            if (pkg == "com.sankuai.meituan") MeiTuanRules.normalize(nodes) else nodes)
    }
}
