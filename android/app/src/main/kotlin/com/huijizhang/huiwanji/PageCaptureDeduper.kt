package com.huijizhang.huiwanji

/**
 * 无障碍页面重复采样去重（纯逻辑，不依赖 Android API）。
 *
 * 只抑制「同一页面实例 + 同一金额」在 5 秒内的重复采样。
 * 页面实例由窗口状态切换推进：[markPageTransition] 变化后，同额交易会重新处理，
 * 不会像旧实现那样用 90 秒同额一刀切吞掉真实的第二笔支付。
 */
internal class PageCaptureDeduper(
    private val windowMs: Long = DEFAULT_WINDOW_MS,
) {
    private val lastSeen = HashMap<String, Long>()
    private val lastPageMarker = HashMap<String, String>()
    private val lastWindowId = HashMap<String, Int>()
    private val pageEpoch = HashMap<String, Int>()
    private val recentAmounts = HashMap<String, Long>()

    /** 忽略支付页返回/重绘后短时间内再次暴露的同额账单。 */
    fun shouldSuppressRecentAmount(pkg: String, amount: Double, now: Long): Boolean {
        val key = "$pkg|" + String.format(java.util.Locale.US, "%.2f", amount)
        val last = recentAmounts[key]
        if (last != null && now - last in 0..RECENT_AMOUNT_WINDOW_MS) return true
        recentAmounts[key] = now
        if (recentAmounts.size > MAX_ENTRIES) {
            val cutoff = now - CLEANUP_WINDOW_MS
            recentAmounts.entries.removeIf { it.value < cutoff }
        }
        return false
    }

    /**
     * 记录页面跳转（调用方应只在窗口状态切换时调用）。
     * marker 相同说明仍是同一页面，重复回调不会推进版本。
     */
    fun markPageTransition(pkg: String, windowId: Int, marker: String) {
        val newWindow = lastWindowId[pkg]?.let { it != windowId } ?: false
        if (!newWindow && marker.isNotEmpty() && lastPageMarker[pkg] == marker) return
        lastWindowId[pkg] = windowId
        lastPageMarker[pkg] = marker
        pageEpoch[pkg] = (pageEpoch[pkg] ?: 0) + 1
    }

    /**
     * 是否应跳过这次捕获。
     *
     * @param pageSignature 页面稳定标识（如结构化 pageType + 页面时间）；
     *   同一页面的动画/倒计时变化不应改变它，否则重复采样会再次弹窗。
     * @return true 表示 [windowMs] 内已经处理过同一页面的相同金额
     */
    fun shouldSuppress(
        pkg: String,
        amount: Double,
        pageSignature: String,
        now: Long,
    ): Boolean {
        val key = buildKey(pkg, amount, pageSignature)
        val last = lastSeen[key]
        if (last != null && now - last in 0..windowMs) return true

        lastSeen[key] = now
        if (lastSeen.size > MAX_ENTRIES) {
            val cutoff = now - CLEANUP_WINDOW_MS
            lastSeen.entries.removeIf { it.value < cutoff }
        }
        return false
    }

    private fun buildKey(
        pkg: String,
        amount: Double,
        pageSignature: String,
    ): String =
        "$pkg|" + String.format(java.util.Locale.US, "%.2f", amount) +
            "|" + (pageEpoch[pkg] ?: 0) + "|" + pageSignature

    companion object {
        /** 只覆盖支付完成页停留期间的重复采样，不拦截稍后的真实新交易。 */
        const val DEFAULT_WINDOW_MS = 5_000L
        const val RECENT_AMOUNT_WINDOW_MS = 15_000L

        private const val MAX_ENTRIES = 200
        private const val CLEANUP_WINDOW_MS = 10 * 60_000L
    }
}
