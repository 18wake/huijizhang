package com.huijizhang.huiwanji

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.pm.ServiceInfo
import android.os.Build
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

/** 双通道仲裁结论（捕获侧按结论决定走自己的流程还是让位）。 */
enum class DualVerdict {
    PROCEED,           // 无冲突：按本通道流程走
    PROCEED_SUPPRESS,  // 本通道流程走，且对侧未决条目/弹窗已让位
    YIELD,             // 本条让位：走对侧结果
    SKIP_RECORDED,     // 对侧已裁决同额：本条不重复处理
}

/** 双通道仲裁结果：verdict + 本通道条目 uid（PROCEED/PROCEED_SUPPRESS 时非空）。 */
class DualDecision(val verdict: DualVerdict, val uid: String?, val otherAmount: Double?)

/**
 * 通知监听服务：捕获支付类通知，暂存到本机 SharedPreferences 队列，
 * 交由 Flutter 侧解析入账。解析规则只存在于 Dart 端，便于统一维护与测试；
 * 本服务只做粗筛（支付类 App / 含金额与支付关键词），不解析不落库。
 *
 * 0.5.1 可靠性修复（升级后自动记账失效 / 无常驻通知）：
 * 1. 所有回调用 catch(Throwable) 兜底，任何 Error 都不再让进程崩溃
 *    （进程崩溃后系统会解绑监听服务 → 既收不到通知也没有常驻通知）；
 * 2. 常驻通知不再依赖 startForeground（Android 12+ 后台启动前台服务会抛异常），
 *    改为普通通知兜底 + startForeground 尽力保活；
 * 3. 通知渠道在任何发通知的地方都会先创建（渠道缺失时通知会被系统静默丢弃）；
 * 4. 记录服务连接时间戳，App 启动时自检并请求系统重新绑定（覆盖安装后失联的场景）。
 */
class NotificationListener : NotificationListenerService() {

    companion object {
        private const val PREFS_NAME = "auto_record_queue"
        private const val KEY_PENDING = "pending"
        private const val MAX_PENDING = 100

        // 常驻前台通知（服务状态展示 + 后台保护）
        private const val CHANNEL_ID = "auto_record_status"
        private const val NOTIF_ID = 7102
        private const val KEY_CAPTURED = "captured"
        private const val KEY_CAPTURED_DATE = "captured_date"

        // 服务最近一次连接时间（自检/自愈用）
        private const val KEY_LAST_CONNECTED = "last_connected_at"

        // 服务连接状态权威位（问题②重构）：onListenerConnected 置 true /
        // onListenerDisconnected 置 false，心跳只续时间戳——状态判定唯一数据源
        private const val KEY_CONNECTED_STATE = "listener_connected_state"
private const val KEY_DIAG_DATE = "diag_log_date"

        // 超过该时长未上报连接即视为「未连接」，触发自动重绑
        private const val CONNECTED_FRESH_MS = 5 * 60 * 1000L

        // 队列读写锁：入队 / 取队互斥，消除 drainQueue 读删竞态
        private val LOCK = Any()

        // 疑似重复判定（5 分钟窗口同金额）：仅影响弹窗提示与默认值，最终防重在 Dart 端
        private const val KEY_RECENT = "recent"
        private const val DUP_WINDOW_MS = 5 * 60 * 1000L

        // ── 双通道瞬时比对（无障碍优先，通知兜底） ─────────────────────────
        // 两通道同时捕获同一笔支付：先到者登记 open 条目，后到者立刻按金额比对——
        // 一致 → 走无障碍结果（通知条目/弹窗让位）；不一致 → 走通知结果。
        // 窗口与悬浮窗超时对齐（30s），过期条目自动清理。仅内存态，进程重启即清空。
        private const val CHANNEL_WINDOW_MS = 30_000L
        private val channelLock = Any()
        private val channelCaptures = ArrayList<ChannelCapture>()
        private val channelUidSeq = java.util.concurrent.atomic.AtomicLong(0)

        /** 通道捕获条目。state：open=流程未决 / closed=已裁决（入账或跳过）/ consumed=被对侧接管 */
        private class ChannelCapture(
            val uid: String,
            val channel: String,   // "a11y" / "notif"
            val amount: Double,
            val time: Long,
        ) {
            var state = "open"
        }

        /** 双通道仲裁结论见文件顶层 [DualVerdict] / [DualDecision]。 */

        // 常见支付类 App 包名（问题⑤：国内外常用支付软件白名单）
        private val PAY_PACKAGES = setOf(
            "com.tencent.mm",               // 微信
            "com.eg.android.AlipayGphone",  // 支付宝
            "com.tencent.mobileqq",         // QQ 钱包
            "com.unionpay",                 // 云闪付
            "com.paypal.android.p2pmobile", // PayPal
            "com.google.android.apps.walletnfcrel", // Google Pay
            "com.samsung.android.spay",     // Samsung Pay
        )

        // 短信应用（银行短信经短信 App 送达，靠标题识别银行）
        private val SMS_PACKAGES = setOf(
            "com.android.mms",
            "com.android.mms.service",
            "com.google.android.apps.messaging",
            "com.samsung.android.messaging",
            "com.xiaomi.mms",
        )

        // 银行类来源：标题命中（银行/信用卡/955xx…）或包名片段命中
        private val BANK_TITLE_REGEX = Regex(
            "银行|信用社|农商|信用卡|储蓄卡|955\\d{2}|Bank",
            RegexOption.IGNORE_CASE,
        )
        private val BANK_PACKAGE_KEYWORDS = listOf(
            "bank", "icbc", "cmb", "citic", "spdb", "cib", "ceb", "pab",
            "chinamworld", "abchina", "hsbc",
        )

        // 金额特征（0.5.1 放宽）：¥30.00 / ￥30 / 30.00元 / 人民币30元 /
        // 金额：30.00 / 款:30 / 纯两位小数（30.00）。必须与支付关键词同时命中才入队。
        private val MONEY_REGEX = Regex(
            "[¥￥]\\s*\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?" +
                "|\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?\\s*元" +
                "|人民币\\s*\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?" +
                "|[金额款][:：]\\s*[¥￥]?\\s*\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?" +
                "|\\d+\\.\\d{2}",
        )

        // 纯数字（从金额文本中取数值做疑似重复判定，兼容千分位逗号）
        private val NUM_REGEX = Regex("\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?")

        // 支付语义关键词（与 Dart 端方向词表保持同源，宁多勿漏）
        private val PAY_KEYWORDS = listOf(
            "支付", "付款", "收款", "转账", "收入", "支出", "到账", "消费",
            "退款", "红包", "充值", "缴费", "提现", "扣款", "扣费", "代扣",
            "代付", "代缴", "免密支付", "还款", "结息", "入账", "存入",
            "转入", "转出", "打款", "汇入", "退回", "返现",
        )

        // 营销/推销广告词（0.6.0）：命中且无「交易完成」语义时直接过滤，不入队不弹窗。
        // 「扫码」已收窄为「扫码领取」（问题⑥：「扫码支付0.01元」曾被误当广告过滤）。
        // 注意勿放「优惠/会员/保险/收益」等真账单常客词，靠 payDone 兜底也保精度。
        private val AD_KEYWORDS = listOf(
            "免费领取", "点击领取", "立即领取", "点击进入", "点击查看", "查看详情",
            "秒杀", "抢购", "限时", "特惠", "立减", "可省", "折扣", "优惠券", "代金券",
            "满减", "红包封面", "抽奖", "中奖", "恭喜", "砍价", "拼团", "邀请有礼",
            "新人", "福利", "专场", "直播间", "预售", "定金", "开抢", "上新", "补货",
            "积分兑换", "话费券", "体验课", "贷款", "借款", "额度", "提额", "0元购",
            "免费试用", "开通会员", "续费提醒", "下载", "安装", "打开App", "扫码领取",
            "关注", "报名", "广告", "推广",
        )

        // 未发生的交易提醒（待支付/还款提醒等）：不是真实账单，不入账。
        private val PENDING_KEYWORDS = listOf(
            "待支付", "待付款", "未支付", "未付款", "去支付", "立即支付", "支付提醒",
            "付款提醒", "待还款", "还款提醒", "账单提醒", "逾期提醒", "应还", "最后还款日",
        )

        // 交易完成语义：出现即认为是真实账单，广告/提醒词不再拦截。
        // 「交易提醒」：支付宝真实交易推送的固定标题（正文常只有「点击查看详情」
        // 而无成功/已付字样，曾被「查看详情」广告词误拦——红包支付识别失效根因）。
        private val PAY_DONE_KEYWORDS = listOf(
            "成功", "已支付", "已付款", "已扣", "已收", "已还", "已退", "已充",
            "已缴", "到账", "已存", "已转", "交易提醒",
        )

        // 收款方向词（用于疑似重复的作用域，避免付款/收款同额互相误判）
        private val PAY_DONE_INCOME_KEYWORDS = listOf(
            "收款成功", "成功收款", "已收款", "收入", "到账", "存入", "转入",
            "入账", "退款", "红包", "收益", "利息", "结息", "退回", "返现", "打款", "汇入",
        )

        /** 自动记账总开关（与 Flutter shared_preferences 同一存储文件）。 */
        internal fun isAutoRecordEnabled(context: Context): Boolean {
            return try {
                context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    .getBoolean("flutter.settings.auto_record_enabled", true)
            } catch (_: Throwable) {
                true
            }
        }

        /** 静默记账开关：开启后常规支付直接入账不弹窗，重复/没把握除外。 */
        internal fun isSilentRecordEnabled(context: Context): Boolean {
            return try {
                context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    .getBoolean("flutter.settings.silent_record_enabled", false)
            } catch (_: Throwable) {
                false
            }
        }

        /** 通知读取权限（系统「通知使用权」）是否已授予。 */
        fun isListenerEnabled(context: Context): Boolean {
            return try {
                val component = ComponentName(context, NotificationListener::class.java)
                val flat = Settings.Secure.getString(
                    context.contentResolver,
                    "enabled_notification_listeners",
                ) ?: return false
                flat.contains(component.flattenToString())
            } catch (_: Throwable) {
                false
            }
        }

        /** 记录服务连接（心跳续时间戳，状态位置 true）。 */
        fun markConnected(context: Context) {
            try {
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .edit()
                    .putBoolean(KEY_CONNECTED_STATE, true)
                    .putLong(KEY_LAST_CONNECTED, System.currentTimeMillis())
                    .apply()
            } catch (_: Throwable) {
            }
        }

        /** 服务被系统解绑（进程崩溃 / 系统回收 / 升级后失联）：状态位立即翻 false。 */
        fun markDisconnected(context: Context) {
            try {
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .edit().putBoolean(KEY_CONNECTED_STATE, false).apply()
            } catch (_: Throwable) {
            }
            log(context, "服务断开（onListenerDisconnected），状态位已置未连接")
        }

        /** 服务最近一次连接时间（毫秒时间戳，0 = 从未连接过）。 */
        fun lastConnectedAt(context: Context): Long {
            return try {
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .getLong(KEY_LAST_CONNECTED, 0L)
            } catch (_: Throwable) {
                0L
            }
        }

        /**
         * 服务是否健康运行（问题②重构，唯一数据源 = [KEY_CONNECTED_STATE] 状态位）：
         * onListenerConnected 置 true、onListenerDisconnected 置 false，心跳只续时间戳。
         * 状态位为 true 时再要求有存活证据（常驻通知在，或最近心跳），防「进程被杀但
         * 断开回调没来得及跑」的假健康。此前三种信号互相打架（心跳新鲜但通知写「未连接」
         * → 判健康不修复，通知却永远停在「打开可修复」），现全部收敛到状态位。
         */
        fun isServiceConnected(context: Context): Boolean {
            val connected = try {
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .getBoolean(KEY_CONNECTED_STATE, false)
            } catch (_: Throwable) {
                false
            }
            if (!connected) return false
            try {
                if (hasActiveStatusNotification(context)) return true
            } catch (_: Throwable) {
            }
            val at = lastConnectedAt(context)
            return at > 0L && System.currentTimeMillis() - at < CONNECTED_FRESH_MS
        }

        /** 常驻状态通知是否在（且不是「未连接」文案）。 */
        private fun hasActiveStatusNotification(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            for (sbn in manager.activeNotifications) {
                if (sbn.id != NOTIF_ID) continue
                val text = sbn.notification?.extras
                    ?.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
                if (!text.contains("未连接")) return true
            }
            return false
        }

        // ───────────────────────── 诊断日志（0.5.2） ─────────────────────────

        private const val DIAG_FILE = "auto_record_diag.log"
        private const val DIAG_MAX_BYTES = 256 * 1024

        /**
         * 追加一行诊断日志（本地文件，不联网）。记录通知捕获/过滤/弹窗/入账全链路，
         * 用于排查「为什么没记上 / 弹窗为什么消失」。
         */
        fun log(context: Context, msg: String) {
            try {
                val file = java.io.File(context.filesDir, DIAG_FILE)
                // 问题⑧：诊断日志每天清理一次——跨天首次写入自动清空重新记录
                val today = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
                    .format(java.util.Date())
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                if (prefs.getString(KEY_DIAG_DATE, "") != today) {
                    prefs.edit().putString(KEY_DIAG_DATE, today).apply()
                    if (file.exists()) file.delete()
                }
                if (file.length() > DIAG_MAX_BYTES) {
                    // 超限只保留后半段
                    val text = file.readText()
                    file.writeText(text.substring(text.length / 2))
                }
                val ts = java.text.SimpleDateFormat("MM-dd HH:mm:ss.SSS", java.util.Locale.US)
                    .format(java.util.Date())
                file.appendText("[$ts] $msg\n")
                // logcat 镜像：USB 调试排查用（adb logcat -s HuiJiA11Y 实时看全链路）
                android.util.Log.d("HuiJiA11Y", msg)
            } catch (_: Throwable) {
            }
        }

        /** 读取诊断日志（时间正序，最新在最后）。 */
        fun getDiagLog(context: Context): String {
            return try {
                val file = java.io.File(context.filesDir, DIAG_FILE)
                if (file.exists()) file.readText() else ""
            } catch (_: Throwable) {
                ""
            }
        }

        /** 清空诊断日志。 */
        fun clearDiagLog(context: Context) {
            try {
                java.io.File(context.filesDir, DIAG_FILE).delete()
            } catch (_: Throwable) {
            }
        }

        /**
         * 自愈：App 打开时调用。
         * 1. 已授权但服务长时间未连接（典型场景：覆盖安装 / 系统回收后未重绑）→ 请求系统重新绑定；
         * 2. 兜底补发常驻状态通知（覆盖安装后通知会被系统清掉）。
         */
        fun selfHeal(context: Context) {
            try {
                if (!isListenerEnabled(context)) {
                    log(context, "自检：通知读取权限未授权，跳过")
                    return
                }
                val healthy = isServiceConnected(context)
                if (!healthy) {
                    log(context, "自检：服务不健康，请求系统重新绑定（requestRebind）")
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            NotificationListenerService.requestRebind(
                                ComponentName(context, NotificationListener::class.java),
                            )
                        }
                    } catch (t: Throwable) {
                        log(context, "requestRebind 失败：" + t.javaClass.simpleName)
                    }
                } else {
                    log(context, "自检：服务健康")
                }
                val captured = todayCaptured(
                    context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE),
                )
                // 状态实时读取（旧版在这里用过期 healthy 覆写正确通知）
                updateStatusNotification(context, captured)
            } catch (_: Throwable) {
            }
        }

        /** 今日已捕获条数（跨天自动清零；0.6.0）。 */
        private fun todayCaptured(prefs: android.content.SharedPreferences): Int {
            val today = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
                .format(java.util.Date())
            if (prefs.getString(KEY_CAPTURED_DATE, "") != today) {
                prefs.edit().putString(KEY_CAPTURED_DATE, today).putInt(KEY_CAPTURED, 0).commit()
                return 0
            }
            return prefs.getInt(KEY_CAPTURED, 0)
        }

        /**
         * 记录本次金额，返回是否为「5 分钟内同金额」的疑似重复
         * （仅影响弹窗提示与默认值）。
         *
         * [scope] 用来隔离不同 App / 不同方向：否则微信付款 10 元后，
         * 支付宝收款 10 元会被误判成重复，超时后默认跳过造成漏账。
         */
        internal fun markRecentAndGetDuplicate(
            context: Context,
            amount: Double,
            scope: String = "",
        ): Boolean {
            if (amount <= 0.0) return false
            return synchronized(LOCK) {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val arr = JSONArray(prefs.getString(KEY_RECENT, "[]") ?: "[]")
                val now = System.currentTimeMillis()
                val kept = JSONArray()
                var dup = false
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    if (now - o.optLong("t", 0L) > DUP_WINDOW_MS) continue
                    if (o.optString("s", "") == scope &&
                        Math.abs(o.optDouble("a", -1.0) - amount) < 0.005
                    ) {
                        dup = true
                    }
                    kept.put(o)
                }
                kept.put(JSONObject().apply {
                    put("a", amount)
                    put("t", now)
                    put("s", scope)
                })
                prefs.edit().putString(KEY_RECENT, kept.toString()).apply()
                dup
            }
        }

        private fun purgeChannelCapturesLocked(now: Long) {
            channelCaptures.removeAll { now - it.time > CHANNEL_WINDOW_MS }
        }

        private fun registerChannelCaptureLocked(channel: String, amount: Double): String {
            val uid = "cc" + channelUidSeq.incrementAndGet()
            channelCaptures.add(ChannelCapture(uid, channel, amount, System.currentTimeMillis()))
            return uid
        }

        /**
         * 双通道瞬时比对仲裁（捕获侧在弹窗/入账前调用，任意线程）。
         * 与对侧 30s 窗口内的条目按金额比对，结论见 [DualVerdict]；
         * PROCEED / PROCEED_SUPPRESS 返回本条 uid，流程收口时须调 [closeChannelCapture]。
         */
        internal fun arbitrateDualChannel(myChannel: String, amount: Double): DualDecision {
            if (amount <= 0.0) return DualDecision(DualVerdict.PROCEED, null, null)
            synchronized(channelLock) {
                val now = System.currentTimeMillis()
                purgeChannelCapturesLocked(now)
                val otherChannel = if (myChannel == "a11y") "notif" else "a11y"
                val others = channelCaptures.filter {
                    it.channel == otherChannel && now - it.time <= CHANNEL_WINDOW_MS
                }
                // ① 一致且对侧未决：a11y 接管（撤通知弹窗）/ notif 让位（走无障碍结果）
                val matchedOpen = others.firstOrNull {
                    it.state == "open" && Math.abs(it.amount - amount) < 0.005
                }
                if (matchedOpen != null) {
                    return if (myChannel == "a11y") {
                        matchedOpen.state = "consumed"
                        try {
                            AutoRecordOverlay.cancelPendingByAmount(
                                matchedOpen.amount,
                                "双通道一致：无障碍结果接管，通知弹窗让位",
                            )
                        } catch (_: Throwable) {
                        }
                        DualDecision(
                            DualVerdict.PROCEED_SUPPRESS,
                            registerChannelCaptureLocked("a11y", amount),
                            matchedOpen.amount,
                        )
                    } else {
                        DualDecision(DualVerdict.YIELD, null, matchedOpen.amount)
                    }
                }
                // ② 一致但对侧已裁决（已入账或用户已跳过）：本条不重复处理
                if (others.any { it.state == "closed" && Math.abs(it.amount - amount) < 0.005 }) {
                    return DualDecision(DualVerdict.SKIP_RECORDED, null, null)
                }
                // ③ 不一致：走通知结果——a11y 让位；notif 照常走并撤下对侧未决弹窗
                val mismatch = others.firstOrNull { Math.abs(it.amount - amount) >= 0.005 }
                if (mismatch != null) {
                    return if (myChannel == "a11y") {
                        DualDecision(DualVerdict.YIELD, null, mismatch.amount)
                    } else {
                        if (mismatch.state == "open") {
                            mismatch.state = "consumed"
                            try {
                                AutoRecordOverlay.cancelPendingByAmount(
                                    mismatch.amount,
                                    "双通道不一致：走通知结果，无障碍弹窗让位",
                                )
                            } catch (_: Throwable) {
                            }
                        }
                        DualDecision(
                            DualVerdict.PROCEED_SUPPRESS,
                            registerChannelCaptureLocked("notif", amount),
                            mismatch.amount,
                        )
                    }
                }
                // ④ 无冲突：按本通道流程走
                return DualDecision(DualVerdict.PROCEED, registerChannelCaptureLocked(myChannel, amount), null)
            }
        }

        /** 流程收口：本通道条目已裁决（入账或跳过）后调用，对侧后续同额捕获将据此让位。 */
        internal fun closeChannelCapture(uid: String?) {
            if (uid == null) return
            synchronized(channelLock) {
                channelCaptures.firstOrNull { it.uid == uid }?.let { it.state = "closed" }
            }
        }

        /** 取出并清空待处理通知，返回 JSON 数组字符串（加锁 + 同步提交，避免读删竞态丢通知）。 */
        fun drainQueue(context: Context): String {
            return synchronized(LOCK) {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(KEY_PENDING, "[]") ?: "[]"
                prefs.edit().remove(KEY_PENDING).commit()
                raw
            }
        }

        /** 直接丢弃待处理通知。 */
        fun clearQueue(context: Context) {
            synchronized(LOCK) {
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .edit().remove(KEY_PENDING).commit()
            }
        }

        /** 入队（同一通知去重，超上限丢最旧），并刷新常驻状态通知。 */
        internal fun enqueue(context: Context, item: JSONObject) {
            val captured = synchronized(LOCK) {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val arr = JSONArray(prefs.getString(KEY_PENDING, "[]") ?: "[]")
                val id = item.optString("id")
                for (i in arr.length() - 1 downTo 0) {
                    if (arr.optJSONObject(i)?.optString("id") == id) {
                        arr.remove(i)
                    }
                }
                arr.put(item)
                while (arr.length() > MAX_PENDING) {
                    arr.remove(0)
                }
                val count = todayCaptured(prefs) + 1
                val today = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US)
                    .format(java.util.Date())
                prefs.edit().putString(KEY_PENDING, arr.toString())
                    .putString(KEY_CAPTURED_DATE, today)
                    .putInt(KEY_CAPTURED, count).commit()
                count
            }
            updateStatusNotification(context, captured)
        }

        /** 创建状态通知渠道（Android 8+）。任何发通知的路径都必须先调用，缺失渠道时通知会被静默丢弃。 */
        fun ensureChannel(context: Context) {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val manager =
                        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                        val channel = NotificationChannel(
                            CHANNEL_ID, "自动记账服务", NotificationManager.IMPORTANCE_LOW
                        )
                        channel.setShowBadge(false)
                        manager.createNotificationChannel(channel)
                    }
                }
            } catch (_: Throwable) {
            }
        }

        /** 构造常驻状态通知（展示自动记账服务运行状态）。
         *  状态以无障碍服务为主通道、通知监听为兜底：
         *  - 无障碍已授权且连接 → 运行中；
         *  - 无障碍已授权未连接 → 引导去系统无障碍设置重新开启（不再提示「自动修复」，
         *    设置页已无该入口）；
         *  - 无障碍未授权时回退展示通知监听状态；
         *  - 两者皆未就绪 → 引导去开启权限。 */
        fun buildStatusNotification(
            context: Context,
            captured: Int,
        ): Notification {
            val a11yEnabled = AutoRecordAccessibilityService.isAccessibilityEnabled(context)
            val a11yConnected = AutoRecordAccessibilityService.isAccessibilityConnected(context)
            val text = when {
                a11yEnabled && a11yConnected ->
                    if (captured > 0) "服务运行中 · 双通道监听 · 今日已捕获 $captured 笔"
                    else "服务运行中 · 双通道监听（无障碍+通知）· 等待支付"
                a11yEnabled ->
                    "无障碍服务未连接 · 请到系统设置的无障碍里重新开启「汇记账无障碍自动记账」"
                isListenerEnabled(context) && isServiceConnected(context) ->
                    if (captured > 0) "通知兜底模式 · 今日已捕获 $captured 条支付通知"
                    else "通知兜底模式 · 等待支付通知"
                else -> "自动记账未就绪 · 请在应用设置中开启无障碍权限"
            }
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION") Notification.Builder(context)
            }
            // 小图标 = 白色「账」字剪影（问题⑦：不再设大图标，通知右侧不再出现应用图标）
            return builder
                .setSmallIcon(R.mipmap.ic_stat_huijizhang)
                .setContentTitle("汇记账自动记账")
                .setContentText(text)
                .setOngoing(true)
                .setShowWhen(false)
                .build()
        }

        /**
         * 刷新常驻通知文案（先建渠道再发，任何异常都不影响主流程）。
         * 状态实时读无障碍/通知双通道状态位，杜绝「过期状态覆写正确通知」。
         */
        fun updateStatusNotification(context: Context, captured: Int) {
            try {
                ensureChannel(context)
                val manager =
                    context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                manager.notify(
                    NOTIF_ID,
                    buildStatusNotification(context, captured),
                )
            } catch (_: Throwable) {
            }
        }
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        // 常驻通知：普通通知兜底展示 + 前台服务尽力保活（Android 12+ 后台启动会抛异常，忽略即可）
        try {
            log(this, "服务已连接（onListenerConnected）")
            markConnected(this)
            ensureChannel(this)
            val captured = todayCaptured(getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE))
            val notification = buildStatusNotification(this, captured)
            try {
                val manager =
                    getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                manager.notify(NOTIF_ID, notification)
            } catch (_: Throwable) {
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    startForeground(
                        NOTIF_ID, notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                    )
                } else {
                    startForeground(NOTIF_ID, notification)
                }
            } catch (_: Throwable) {
            }
        } catch (_: Throwable) {
        }
    }

    override fun onListenerDisconnected() {
        try {
            markDisconnected(this)
            // 先摘前台态再刷新通知：stopForeground(REMOVE) 会连带移除同 id 通知，
            // 若先 notify 再 stop 前台，刚刷新的状态通知会被误删
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION") stopForeground(true)
            }
            updateStatusNotification(
                this,
                getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getInt(KEY_CAPTURED, 0),
            )
        } catch (_: Throwable) {
        }
        super.onListenerDisconnected()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val posted = sbn ?: return
        try {
            val pkg = posted.packageName ?: return
            // 忽略本应用自身的通知，避免自触发
            if (pkg == packageName) return

            // 双通道模式：无障碍与通知监听同时捕获（无障碍在线与否由下方
            // arbitrateDualChannel 按比对结果决定归属），不再整体退场——
            // 无障碍读不到支付页（如微信整树屏蔽）时由通知通道兜底。

            val notification = posted.notification ?: return
            val flags = notification.flags
            // 忽略常驻/进行中与分组摘要通知
            if (flags and Notification.FLAG_ONGOING_EVENT != 0) return
            if (flags and Notification.FLAG_GROUP_SUMMARY != 0) return

            // 心跳续期：证明服务活着（供 App 端判断服务健康状态）
            markConnected(this)

            val extras = notification.extras ?: return
            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
            val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
            val textMain = bigText
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""
            val extraBits = listOfNotNull(
                extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString(),
                extras.getCharSequence(Notification.EXTRA_SUMMARY_TEXT)?.toString(),
                extras.getCharSequence(Notification.EXTRA_INFO_TEXT)?.toString(),
            ).joinToString("\n")
            val text = if (extraBits.isEmpty()) textMain else "$textMain\n$extraBits"
            val body = "$title\n$text"
            if (body.isBlank()) return

            // 问题⑤：只识别国内外常用支付来源（支付 App / 银行类 / 短信应用），
            // 购物等第三方 App 的营销推送（淘宝等）不再入队弹窗。
            val bankish = BANK_TITLE_REGEX.containsMatchIn(title) ||
                BANK_PACKAGE_KEYWORDS.any { pkg.contains(it, ignoreCase = true) }
            if (!(PAY_PACKAGES.contains(pkg) || SMS_PACKAGES.contains(pkg) || bankish)) {
                if (MONEY_REGEX.containsMatchIn(body)) {
                    log(this, "过滤：非支付来源 $pkg「" + title.take(16) + "」")
                }
                return
            }

            // 粗筛（问题1修复）：非支付记录直接忽略——必须同时命中「金额特征 + 支付关键词」，
            // 微信聊天等含数字的通知不再入队、不再产生「无法解析金额」噪音。
            val hasMoney = MONEY_REGEX.containsMatchIn(body)
            val hasKeyword = PAY_KEYWORDS.any { body.contains(it) }
            if (!(hasMoney && hasKeyword)) {
                // 诊断：被粗筛过滤的通知只记支付类 App 的（聊天噪音不记，避免日志泛滥）
                if (PAY_PACKAGES.contains(pkg)) {
                    log(
                        this,
                        "过滤：$pkg「" + title.take(16) + "」" +
                            "金额=" + hasMoney + " 关键词=" + hasKeyword,
                    )
                }
                return
            }
            // 广告 / 待支付提醒过滤（0.6.0）：营销词命中且无交易完成语义 → 不入账。
            val payDone = PAY_DONE_KEYWORDS.any { body.contains(it) }
            if (!payDone) {
                val pendingHit = PENDING_KEYWORDS.firstOrNull { body.contains(it) }
                if (pendingHit != null) {
                    log(this, "过滤：待支付/还款提醒（$pendingHit）「" + title.take(16) + "」")
                    return
                }
                val adHit = AD_KEYWORDS.firstOrNull { body.contains(it) }
                if (adHit != null) {
                    log(this, "过滤：广告/推销（$adHit）「" + title.take(16) + "」")
                    return
                }
            }
            log(this, "【通知】捕获：$pkg「" + title.take(16) + "」金额特征=$hasMoney")

            val baseItem = JSONObject().apply {
                put("id", "${posted.key}@${posted.postTime}")
                put("package", pkg)
                put("title", title)
                put("text", text)
                put("time", posted.postTime)
            }

            // 总开关关闭：不弹窗、不入队（与 Flutter 端 settings.auto_record_enabled 同一存储）
            if (!isAutoRecordEnabled(this)) {
                log(this, "总开关关闭，丢弃：" + title.take(16))
                return
            }

            // 弹窗让用户选择「使用需求」（分类）：首次超时直接入账；5 分钟内重复则提示确认
            val amountText = MONEY_REGEX.find(body)?.value ?: title.take(20)
            val amountNum = NUM_REGEX.find(amountText)?.value
                ?.replace(",", "")?.toDoubleOrNull() ?: 0.0
            val appContext = applicationContext

            // ── 双通道瞬时比对（无障碍优先，通知兜底）──────────────────────
            val a11yActive = AutoRecordAccessibilityService.isAccessibilityEnabled(appContext) &&
                AutoRecordAccessibilityService.isAccessibilityConnected(appContext)
            var myUid: String? = null
            var isDuplicate = false
            // 预选分类先算：既用于弹窗，也用于疑似重复的分类作用域
            val initialCategory = AutoRecordOverlay.guessCategory(body)
            if (a11yActive) {
                val d = arbitrateDualChannel("notif", amountNum)
                when (d.verdict) {
                    DualVerdict.YIELD -> {
                        log(this, "【双通道】比对一致（¥$amountNum）→ 走无障碍结果，本条通知让位")
                        return
                    }
                    DualVerdict.SKIP_RECORDED -> {
                        log(this, "【双通道】无障碍通道已裁决同额 → 本条通知不重复处理")
                        return
                    }
                    DualVerdict.PROCEED_SUPPRESS -> log(
                        this,
                        "【双通道】不一致（无障碍 ¥${d.otherAmount} ≠ 通知 ¥$amountNum）→ 走通知结果，无障碍弹窗已让位",
                    )
                    DualVerdict.PROCEED -> log(
                        this,
                        "【双通道】无障碍侧 30s 内无同类捕获 → 通知兜底生效（¥$amountNum）",
                    )
                }
                myUid = d.uid
                // 双通道模式下疑似重复判定由无障碍侧主导：
                // 通知先标记会让同笔支付的无障碍弹窗被误标「重复」而默认跳过
            } else {
                // 通知独走模式（无障碍未启用/未连接）：沿用原疑似重复判定
                // 作用域含包名与分类：不同 App / 不同类别的同额不算重复
                isDuplicate = markRecentAndGetDuplicate(
                    appContext,
                    amountNum,
                    "$pkg|${initialCategory ?: "unclassified"}",
                )
            }

            AutoRecordOverlay.show(
                appContext, amountText, "【通知】$title", isDuplicate, initialCategory,
            ) { action, category, shown, wallet ->
                closeChannelCapture(myUid)
                // 用户「跳过」或疑似重复的默认跳过：不入队（问题2：首次直接记，重复须确认）
                val skip = action == "skip" || (action == null && isDuplicate)
                if (skip) {
                    log(appContext, "【通知】不入账（skip/重复默认跳过）：" + title.take(16))
                }
                if (!skip) {
                    // 用户决策后入队（把 action/category 带给 Dart 端），并实时通知 Flutter 立即落库
                    val decided = JSONObject(baseItem.toString())
                    decided.put("channel", "notif")
                    if (action != null) decided.put("action", action)
                    if (category != null) decided.put("category", category)
                    if (wallet != null) decided.put("wallet", wallet)
                    decided.put("shown", shown)
                    decided.put(
                        "silent",
                        AutoRecordOverlay.shouldSilence(appContext, amountText, isDuplicate),
                    )
                    log(appContext, "【通知】入账：¥$amountNum（通知通道捕获）")
                    enqueue(appContext, decided)
                    try {
                        val ch = MainActivity.channel
                        if (ch != null) {
                            android.os.Handler(android.os.Looper.getMainLooper()).post {
                                try {
                                    ch.invokeMethod("onNotificationCaptured", decided.toString())
                                } catch (_: Throwable) {
                                }
                            }
                        }
                    } catch (_: Throwable) {
                    }
                }
            }
        } catch (_: Throwable) {
            // 监听服务任何异常都不影响系统通知本身，也绝不让进程崩溃（崩溃会被系统解绑监听）
        }
    }
}
