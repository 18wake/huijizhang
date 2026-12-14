package com.huijizhang.huiwanji

import android.content.Context
import android.os.Handler
import android.os.Looper
import org.json.JSONArray
import org.json.JSONObject

/** 两个采集通道的唯一出口。所有状态、UI和回执在主线程串行处理。 */
internal object CapturePipeline {
    private val handler = Handler(Looper.getMainLooper())
    private val center = CaptureCoordinator()
    private val payloads = linkedMapOf<String, JSONObject>()
    private val deliveries = linkedMapOf<String, JSONObject>()
    private val receiptChecks = mutableMapOf<String, () -> Boolean>()
    private val screenshots = mutableMapOf<String, () -> String?>()
    private val duplicates = mutableMapOf<String, Boolean>()
    private var loaded = false
    private var timer: Runnable? = null
    private val retryTimers = mutableMapOf<String, Runnable>()
    private val retryDelays = longArrayOf(2000L, 5000L, 15000L)
    private const val PREFS = "capture_center_v1"

    internal fun direction(text: String): Int? = CaptureMetadata.direction(text)
    fun submit(context: Context, item: JSONObject, amount: Double, type: Int?, receiptCheck: (() -> Boolean)? = null, screenshot: (() -> String?)? = null) {
        val app = context.applicationContext
        val copy = JSONObject(item.toString())
        handler.post {
            ensureLoaded(app)
            if (!NotificationListener.isAutoRecordEnabled(app) || !amount.isFinite() || amount <= 0) return@post
            val token = copy.optString("id")
            if (token.isBlank()) return@post
            val candidate = CaptureCandidate(token, copy.optString("channel"), copy.optString("package"), amount, type,
                copy.optLong("time", System.currentTimeMillis()), copy.optString("ruleMerchant"),
                Regex("(?:交易单号|交易号|订单号)[：:\\s]*([A-Za-z0-9]{6,64})").find(copy.optString("text"))?.groupValues?.getOrNull(1).orEmpty())
            if (receiptCheck != null) receiptChecks[token] = receiptCheck
            if (screenshot != null) screenshots[token] = screenshot
            payloads[token] = copy
            val available = AutoRecordAccessibilityService.isAccessibilityEnabled(app) && AutoRecordAccessibilityService.isAccessibilityConnected(app)
            val entry = center.submit(candidate, System.currentTimeMillis(), available)
            NotificationListener.log(app, "交易中心：候选 ${candidate.channel} → ${entry.id} ${entry.state}")
            persist(app); dispatch(app)
        }
    }
    // 极快确认或静默入账时，PNG 可能还在写入。只查同一候选，不延迟弹窗或入账。
    fun pendingImage(token: String, callback: (String?) -> Unit) {
        val image = screenshots[token] ?: return callback(null)
        fun poll(left: Int) {
            val path = image()
            if (path != null || left == 0) callback(path)
            else handler.postDelayed({ poll(left - 1) }, 100L)
        }
        poll(20)
    }

    fun recover(context: Context) { handler.post { ensureLoaded(context.applicationContext); dispatch(context.applicationContext) } }
    fun clear(context: Context) { handler.post {
        ensureLoaded(context.applicationContext)
        center.entries.values.filter { it.state !in setOf(CaptureState.COMMITTED, CaptureState.USER_SKIPPED) }.forEach {
            center.finish(it.id, "skipped", System.currentTimeMillis()); AutoRecordOverlay.cancelCapture(it.id)
        }
        deliveries.forEach { (id, item) -> NotificationListener.acknowledgeQueue(context.applicationContext, "capture:$id", item.optString("captureAttempt")) }
        deliveries.keys.forEach { PendingCaptureAlert.dismiss(context.applicationContext, it) }
        deliveries.clear(); retryTimers.values.forEach { handler.removeCallbacks(it) }; retryTimers.clear(); persist(context.applicationContext)
    } }
    fun acknowledge(context: Context, id: String, attempt: String, outcome: String) { handler.post {
        val app = context.applicationContext; ensureLoaded(app)
        val delivery = deliveries[id]
        if (delivery == null) {
            if (center.entries[id]?.state in setOf(CaptureState.COMMITTED, CaptureState.USER_SKIPPED) || attempt in (center.entries[id]?.attempted ?: emptySet<String>())) {
                NotificationListener.acknowledgeQueue(app, "capture:$id", attempt)
            }
            return@post
        }
        if (delivery.optString("captureAttempt") != attempt) return@post
        if (outcome == "retry") {
            if (delivery.optString("action") == "review") {
                // 自动同步不会处理 review；收到 retry 表示用户已经点击记账。
                delivery.put("action", "record")
                NotificationListener.replaceQueued(app, delivery)
            }
            if (retryTimers.containsKey(id)) return@post
            val count = delivery.optInt("retryCount") + 1
            delivery.put("retryCount", count)
            if (count <= retryDelays.size) {
                delivery.put("nextRetryAt", System.currentTimeMillis() + retryDelays[count - 1])
                persist(app)
                scheduleRetry(app, id)
            } else {
                delivery.remove("nextRetryAt")
                persist(app)
            }
            NotificationListener.log(app, "交易中心：写入失败，重试 $count/${retryDelays.size} $id")
            return@post
        }
        if (outcome !in setOf("committed", "skipped", "failed")) return@post
        // 先持久化结果再删除队列；进程中断后依靠capture_id安全重放。
        retryTimers.remove(id)?.let { handler.removeCallbacks(it) }
        PendingCaptureAlert.dismiss(app, id)
        center.finish(id, outcome, System.currentTimeMillis()); deliveries.remove(id); persist(app)
        NotificationListener.acknowledgeQueue(app, "capture:$id", attempt)
        NotificationListener.log(app, "交易中心：回执 $id $outcome")
        dispatch(app)
    } }
    private fun dispatch(app: Context) {
        timer?.let { handler.removeCallbacks(it) }; timer = null
        if (!NotificationListener.isAutoRecordEnabled(app)) return
        for (entry in center.ready(System.currentTimeMillis())) {
            val candidate = entry.selected ?: continue
            val item = payloads[candidate.token]
            if (item == null) { center.finish(entry.id, "failed", System.currentTimeMillis()); continue }
            val body = item.optString("text")
            val category = AutoRecordOverlay.guessCategory(body) ?: when (candidate.type) {
                0 -> "other_expense"
                1 -> "other_income"
                else -> null
            }
            val duplicate = duplicates.getOrPut(entry.id) {
                NotificationListener.markRecentAndGetDuplicate(app, candidate.amount, "${candidate.pkg}|type:${candidate.type ?: "unknown"}")
            }
            val amountText = "¥" + String.format(java.util.Locale.US, "%.2f", candidate.amount)
            persist(app)
            AutoRecordOverlay.show(app, amountText, "【${if(candidate.channel == "a11y") "无障碍" else "通知兜底"}】${item.optString("title")}",
                duplicate, category, entry.id, canPresent = if (candidate.channel == "a11y") {
                    { receiptChecks[candidate.token]?.invoke() == true }
                } else null) { action, selectedCategory, shown, wallet ->
                if (entry.state != CaptureState.PRESENTING) return@show
                if (action == "skip" || action == "failed") {
                    center.finish(entry.id, if (action == "skip") "skipped" else "failed", System.currentTimeMillis())
                    persist(app); dispatch(app); return@show
                }
                // 只在同一金额已关联的候选中补全；用户分类和钱包始终保留。
                val best = center.best(entry) ?: candidate
                entry.selected = best
                val decided = JSONObject((payloads[best.token] ?: item).toString())
                decided.put("id", "capture:${entry.id}"); decided.put("captureId", entry.id)
                decided.put("captureAttempt", best.token)
                if (action != null && action != "silent") decided.put("action", action)
                if (selectedCategory != null) decided.put("category", selectedCategory)
                if (wallet != null) decided.put("wallet", wallet)
                screenshots[best.token]?.invoke()?.let { decided.put("screenshotPath", it) }
                decided.put("shown", shown)
                decided.put("silent", action == "silent")
                center.pendingCommit(entry.id); deliveries[entry.id] = decided; persist(app)
                deliver(app, decided)
                dispatch(app)
            }
        }
        persist(app)
        val deadline = center.entries.values.filter { it.state == CaptureState.WAITING }.minOfOrNull { it.deadline }
        if (deadline != null && center.entries.values.none { it.state == CaptureState.PRESENTING }) {
            val task = Runnable { dispatch(app) }; timer = task
            handler.postDelayed(task, (deadline - System.currentTimeMillis()).coerceAtLeast(1))
        }
    }
    private fun scheduleRetry(app: Context, id: String) {
        retryTimers.remove(id)?.let { handler.removeCallbacks(it) }
        val delivery = deliveries[id] ?: return
        val nextAt = delivery.optLong("nextRetryAt")
        if (nextAt <= 0 || delivery.optInt("retryCount") > retryDelays.size) return
        val task = Runnable {
            retryTimers.remove(id)
            if (deliveries[id] !== delivery || !NotificationListener.isAutoRecordEnabled(app)) return@Runnable
            try {
                val foreground = MainActivity.channel
                if (foreground != null) foreground.invokeMethod("onNotificationCaptured", delivery.toString())
                else BackgroundCaptureRuntime.request(app)
            } catch (_: Throwable) { BackgroundCaptureRuntime.request(app) }
        }
        retryTimers[id] = task
        handler.postDelayed(task, (nextAt - System.currentTimeMillis()).coerceAtLeast(1))
    }
    private fun deliver(app: Context, item: JSONObject) {
        NotificationListener.enqueue(app, item)
        if (item.optString("action") == "review") PendingCaptureAlert.show(app, item)
        try {
            val foreground = MainActivity.channel
            if (foreground != null) foreground.invokeMethod("onNotificationCaptured", item.toString())
            else BackgroundCaptureRuntime.request(app)
        } catch (_: Throwable) { BackgroundCaptureRuntime.request(app) }
    }
    private fun persist(app: Context) {
        val entries = JSONArray()
        val usedTokens = mutableSetOf<String>()
        for (e in center.entries.values) {
            val candidates = JSONArray()
            for (c in e.candidates) { usedTokens.add(c.token); candidates.put(JSONObject().apply {
                put("token", c.token); put("channel", c.channel); put("pkg", c.pkg); put("amount", c.amount)
                if (c.type != null) put("type", c.type)
                put("eventAt", c.eventAt); put("merchant", c.merchant); put("ref", c.transactionRef)
            }) }
            entries.put(JSONObject().apply { put("id",e.id); put("state",e.state.name); put("deadline",e.deadline)
                put("updatedAt",e.updatedAt); put("candidates",candidates); put("attempted",JSONArray(e.attempted.toList()))
                put("selected",e.selected?.token); put("duplicate",duplicates[e.id] ?: false) })
        }
        receiptChecks.keys.retainAll(center.entries.values.filter { it.state == CaptureState.WAITING || it.state == CaptureState.PRESENTING }.flatMap { e -> e.candidates.map { it.token } }.toSet())
        screenshots.keys.retainAll(usedTokens); payloads.keys.retainAll(usedTokens); duplicates.keys.retainAll(center.entries.keys)
        val data = JSONObject().apply { put("entries", entries); put("payloads", JSONObject(payloads as Map<*, *>)); put("deliveries", JSONObject(deliveries as Map<*, *>)) }
        app.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("state", data.toString()).commit()
    }
    private fun ensureLoaded(app: Context) {
        if (loaded) return; loaded = true
        try {
            val data = JSONObject(app.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("state", "{}") ?: "{}")
            val array = data.optJSONArray("entries") ?: JSONArray()
            for (i in 0 until array.length()) {
                val o = array.getJSONObject(i); val list = mutableListOf<CaptureCandidate>(); val cs = o.getJSONArray("candidates")
                for (j in 0 until cs.length()) { val c=cs.getJSONObject(j); list.add(CaptureCandidate(c.getString("token"),c.getString("channel"),c.getString("pkg"),c.getDouble("amount"),if(c.has("type")) c.getInt("type") else null,c.getLong("eventAt"),c.optString("merchant"),c.optString("ref"))) }
                val tried = o.optJSONArray("attempted") ?: JSONArray()
                val entry = CaptureCoordinator.Entry(o.getString("id"),list,CaptureState.valueOf(o.getString("state")),o.getLong("deadline"),o.getLong("updatedAt"),
                    (0 until tried.length()).map { tried.getString(it) }.toMutableSet(),list.firstOrNull { it.token == o.optString("selected") })
                center.entries[entry.id]=entry; duplicates[entry.id]=o.optBoolean("duplicate")
            }
            val ps=data.optJSONObject("payloads") ?: JSONObject(); ps.keys().forEach { payloads[it]=ps.getJSONObject(it) }
            val ds=data.optJSONObject("deliveries") ?: JSONObject(); ds.keys().forEach { deliveries[it]=ds.getJSONObject(it) }
            center.recover(System.currentTimeMillis())
            // 恢复在状态持久化后、入队前被中断的写入。
            center.entries.values.filter { it.state in setOf(CaptureState.COMMITTED, CaptureState.USER_SKIPPED) }
                .forEach { NotificationListener.acknowledgeQueue(app, "capture:${it.id}") }
            center.entries.values.forEach { entry ->
                entry.attempted.forEach { token -> NotificationListener.acknowledgeQueue(app, "capture:${entry.id}", token) }
            }
            for ((id, item) in deliveries) {
                if (center.entries[id]?.state == CaptureState.PENDING_COMMIT) {
                    deliver(app,item)
                    scheduleRetry(app,id)
                }
            }
        } catch (error: Throwable) { NotificationListener.log(app, "交易中心恢复失败：${error.javaClass.simpleName}") }
    }
}
