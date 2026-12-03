package com.huijizhang.huiwanji

import java.util.UUID
import kotlin.math.abs

internal data class CaptureCandidate(val token: String, val channel: String, val pkg: String,
    val amount: Double, val type: Int?, val eventAt: Long, val merchant: String = "", val transactionRef: String = "")
internal enum class CaptureState { WAITING, PRESENTING, PENDING_COMMIT, COMMITTED, USER_SKIPPED, FAILED }

/** 单线程调用的交易状态机；不访问 Android、UI 或数据库。 */
internal class CaptureCoordinator {
    class Entry(val id: String, val candidates: MutableList<CaptureCandidate>, var state: CaptureState,
        var deadline: Long, var updatedAt: Long, val attempted: MutableSet<String> = mutableSetOf(),
        var selected: CaptureCandidate? = null)
    val entries = linkedMapOf<String, Entry>()
    companion object { const val NOTIFICATION_WAIT_MS = 1800L; const val MATCH_WINDOW_MS = 15000L }

    fun submit(candidate: CaptureCandidate, now: Long, a11yAvailable: Boolean): Entry {
        require(candidate.amount.isFinite() && candidate.amount > 0)
        entries.values.firstOrNull { e -> e.candidates.any { it.token == candidate.token } }?.let { return it }
        entries.entries.removeAll { (_, e) -> e.state in setOf(CaptureState.COMMITTED, CaptureState.USER_SKIPPED, CaptureState.FAILED) && now - e.updatedAt > 300000 }
        val possible = entries.values.filter { entry ->
            abs(entry.candidates.first().eventAt - candidate.eventAt) <= MATCH_WINDOW_MS &&
            entry.candidates.all {
                (it.type == null || candidate.type == null || it.type == candidate.type) &&
                (it.merchant.isBlank() || candidate.merchant.isBlank() || it.merchant == candidate.merchant) &&
                (it.transactionRef.isBlank() || candidate.transactionRef.isBlank() || it.transactionRef == candidate.transactionRef)
            } && entry.candidates.any {
                (it.channel != candidate.channel ||
                    (candidate.channel == "notif" && it.token.substringBeforeLast('@') == candidate.token.substringBeforeLast('@'))) &&
                it.pkg == candidate.pkg && abs(it.amount - candidate.amount) < .005 &&
                (it.type == null || candidate.type == null || it.type == candidate.type) &&
                (it.merchant.isBlank() || candidate.merchant.isBlank() || it.merchant == candidate.merchant) &&
                (it.transactionRef.isBlank() || candidate.transactionRef.isBlank() || it.transactionRef == candidate.transactionRef) &&
                abs(it.eventAt - candidate.eventAt) <= MATCH_WINDOW_MS
            }
        }
        val entry = possible.singleOrNull() ?: Entry(UUID.randomUUID().toString(), mutableListOf(), CaptureState.WAITING,
            if (candidate.channel == "notif" && a11yAvailable) now + NOTIFICATION_WAIT_MS else now, now).also { entries[it.id] = it }
        entry.candidates.add(candidate); entry.updatedAt = now
        if (entry.state == CaptureState.FAILED && candidate.token !in entry.attempted) entry.state = CaptureState.WAITING
        if (entry.state == CaptureState.WAITING && (candidate.channel == "a11y" || !a11yAvailable)) entry.deadline = now
        return entry
    }
    fun best(entry: Entry): CaptureCandidate? = entry.candidates.filter { it.token !in entry.attempted }
        .sortedBy { if (it.channel == "a11y") 0 else 1 }.firstOrNull()
    fun ready(now: Long): List<Entry> {
        if (entries.values.any { it.state == CaptureState.PRESENTING }) return emptyList()
        for (entry in entries.values.filter { it.state == CaptureState.WAITING && it.deadline <= now }) {
            entry.selected = best(entry)
            if (entry.selected == null) { entry.state = CaptureState.FAILED; continue }
            entry.state = CaptureState.PRESENTING
            return listOf(entry)
        }
        return emptyList()
    }
    fun pendingCommit(id: String): Entry? = entries[id]?.also { it.state = CaptureState.PENDING_COMMIT }
    fun finish(id: String, outcome: String, now: Long) {
        val e = entries[id] ?: return
        e.updatedAt = now
        when (outcome) {
            "committed" -> e.state = CaptureState.COMMITTED
            "skipped" -> e.state = CaptureState.USER_SKIPPED
            "failed" -> { e.selected?.let { e.attempted.add(it.token) }; e.state = if (best(e) != null) CaptureState.WAITING else CaptureState.FAILED; e.deadline = now }
        }
    }
    fun recover(now: Long) { entries.values.forEach { if (it.state == CaptureState.PRESENTING) { it.state = CaptureState.WAITING; it.deadline = now } } }
}
