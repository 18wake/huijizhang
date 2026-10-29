package com.huijizhang.huiwanji

import android.accessibilityservice.AccessibilityService
import android.content.ComponentName
import android.content.Context
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import org.json.JSONObject

/**
 * 无障碍自动记账服务（读取微信 / 支付宝等支付完成页面，自动提取账单信息）。
 *
 * 触发管线：
 * 1. onAccessibilityEvent 收到窗口状态/内容变化事件；
 * 2. 包名白名单过滤（支付类 App）；
 * 3. 取 rootInActiveWindow，DFS 采集页面文本节点；
 * 4. 命中「支付完成」语义关键词 + 金额特征 → 判定为可记账页面；
 * 5. 提取金额文本，组装成与通知监听同款的条目 {package,title,text,time}；
 * 6. 复用 [NotificationListener.enqueue] / [AutoRecordOverlay.show] / MainActivity channel，
 *    下游解析（金额/方向/分类/商户）、悬浮窗、落库、去重、诊断日志全部复用通知版。
 *
 * 与通知监听互补：通知监听拿「支付通知文案」，无障碍拿「支付完成页全文」，
 * 后者商户/金额信息更完整，且不依赖 App 推送通知（部分场景无通知）。
 *
 * 保活：不做 1px 悬浮窗；仅 onServiceConnected 时续常驻通知状态，
 * 失联靠用户在设置页重新开启（系统会自动重启无障碍服务）。
 */
class AutoRecordAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "A11Y"

        // 与 NotificationListener 共用的 SharedPreferences（统一今日捕获计数 / 诊断）
        private const val PREFS = "auto_record_queue"
        private const val KEY_A11Y_CONNECTED = "a11y_connected_state"
        private const val KEY_A11Y_HEARTBEAT = "a11y_heartbeat_at"

        // 同一窗口去重窗口期：避免支付完成页内容频繁刷新导致重复触发
        private const val WINDOW_DEBOUNCE_MS = 1500L

        // 支付类包名白名单（与 accessibility_config.xml packageNames 保持一致）
        private val PAY_PACKAGES = setOf(
            "com.tencent.mm",               // 微信
            "com.eg.android.AlipayGphone",  // 支付宝
            "com.unionpay",                 // 云闪付
            "cn.gov.pbc.dcep",              // 数字人民币
            "com.sankuai.meituan",          // 美团
            "com.sankuai.meituan.takeoutnew", // 美团外卖
            "com.xunmeng.pinduoduo",        // 拼多多
            "com.jingdong.app.mall",        // 京东
            "com.ss.android.ugc.aweme",     // 抖音
        )

        // 包名 → 来源标签（与 Dart NotificationParser.sourceLabels 同源）
        private val SOURCE_LABELS = mapOf(
            "com.tencent.mm" to "微信支付",
            "com.eg.android.AlipayGphone" to "支付宝",
            "com.unionpay" to "云闪付",
            "cn.gov.pbc.dcep" to "数字人民币",
            "com.sankuai.meituan" to "美团",
            "com.sankuai.meituan.takeoutnew" to "美团外卖",
            "com.xunmeng.pinduoduo" to "拼多多",
            "com.jingdong.app.mall" to "京东",
            "com.ss.android.ugc.aweme" to "抖音",
        )

        // 强成功短语（完整语义，作为「交易完成页」的权威闸门）。
        // 这是「交易完成页」的权威闸门——只在这些短语出现时才认为当前页是可记账的完成页，
        // 而不是聊天 / 钱包首页 / 订单列表等任意页面（修复「任何界面都弹窗」的误触）。
        private val SUCCESS_PHRASES = listOf(
            "支付成功", "付款成功", "成功付款", "成功支付", "收款成功", "成功收款",
            "转账成功", "提现成功", "充值成功", "还款成功", "已收钱",
            "转入成功", "转出成功", "代付成功", "免密支付成功", "自动扣款成功",
            "已全额退款", "退款成功", "买单成功", "订单已完成",
            "支付成功￥", // 支付宝「支付成功￥30.00」连写
        )

        // 待支付/还款提醒（未发生的交易）：不记账
        private val PENDING_KEYWORDS = listOf(
            "待支付", "待付款", "未支付", "未付款", "去支付", "立即支付", "支付提醒",
            "付款提醒", "待还款", "还款提醒", "账单提醒", "逾期提醒", "应还",
        )

        // 列表 / 历史 / 统计页特征词：出现则认为是账单列表而非「当前完成页」，跳过
        // （列表页里每条历史都含「支付成功」，会被误触；此处用页面特征词兜底）
        private val LIST_PAGE_INDICATORS = listOf(
            "查看全部账单", "全部账单", "全部交易", "交易记录", "收支统计",
            "收支明细", "近三个月", "本月支出", "本月收入", "账单列表",
            "查看更多", "查看全部", "更多账单", "历史账单",
        )

        // 金额特征：必须带货币符号（¥/￥/元/人民币/金额:）才认，排除纯小数（余额、
        // 商品价格、利率等）。成功短语闸门已挡住钱包首页/聊天页，这里只需确保是「金额」
        // 而非任意数字。
        private val MONEY_REGEX = Regex(
            "[¥￥]\\s*\\d+(?:\\.\\d{1,2})?" +
                "|\\d+(?:\\.\\d{1,2})?\\s*元" +
                "|人民币\\s*\\d+(?:\\.\\d{1,2})?" +
                "|[金额款][:：]\\s*[¥￥]?\\s*\\d+(?:\\.\\d{1,2})?",
        )

        // 从金额文本中取数值（去符号），用于去重与展示
        private val NUM_REGEX = Regex("\\d+(?:\\.\\d{1,2})?")

        /** 无障碍服务是否已在系统设置中开启。 */
        fun isAccessibilityEnabled(context: Context): Boolean {
            return try {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false
                val expected = ComponentName(context, AutoRecordAccessibilityService::class.java)
                    .flattenToString()
                val flat = Settings.Secure.getString(
                    context.contentResolver,
                    Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
                ) ?: return false
                // 多个服务以 : 分隔
                flat.split(":").any { it.equals(expected, ignoreCase = true) }
            } catch (_: Throwable) {
                false
            }
        }

        /** 无障碍服务是否处于「已连接」健康状态（onServiceConnected 置 true）。
         *  状态位由系统回调权威维护：onServiceConnected→true，onUnbind/onDestroy→false。
         *  不再叠加心跳新鲜度判定——心跳只在支付事件触发时更新，服务连着但暂无支付
         *  事件时会误判未连接（「已授权却显示感叹号」的根因）。心跳仅留作诊断。 */
        fun isAccessibilityConnected(context: Context): Boolean {
            return try {
                context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .getBoolean(KEY_A11Y_CONNECTED, false)
            } catch (_: Throwable) {
                false
            }
        }

        private fun markConnected(context: Context, connected: Boolean) {
            try {
                context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .edit()
                    .putBoolean(KEY_A11Y_CONNECTED, connected)
                    .apply()
            } catch (_: Throwable) {
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    // windowId → 上次处理时间戳，用于同窗口去抖
    private val windowDebounce = java.util.concurrent.ConcurrentHashMap<Int, Long>()

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        val e = event ?: return
        try {
            // 总开关关闭：不处理（与通知监听共用 Flutter SharedPreferences 开关）
            if (!NotificationListener.isAutoRecordEnabled(this)) return

            val pkg = e.packageName?.toString() ?: return
            if (pkg == packageName) return            // 忽略本应用
            if (pkg !in PAY_PACKAGES) return          // 非支付类 App 直接忽略

            val source = e.source ?: return
            val root = rootInActiveWindow ?: return
            // 仅处理同一窗口的事件（root 的 windowId 与 source 一致才可靠）
            val winId = root.windowId

            // 同窗口去抖：支付完成页内容频繁刷新，短时间内只处理一次
            val now = System.currentTimeMillis()
            val last = windowDebounce[winId] ?: 0L
            if (now - last < WINDOW_DEBOUNCE_MS) return
            windowDebounce[winId] = now

            // DFS 采集页面文本
            val texts = ArrayList<String>()
            collectTexts(root, texts, depth = 0, maxDepth = 30)
            if (texts.isEmpty()) return
            val body = texts.joinToString("\n").trim()
            if (body.isBlank()) return

            // 心跳：证明服务在干活
            try {
                getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .edit().putLong(KEY_A11Y_HEARTBEAT, now).apply()
            } catch (_: Throwable) {
            }

            // 待支付/还款提醒过滤（未发生的交易）
            if (PENDING_KEYWORDS.any { body.contains(it) } &&
                !SUCCESS_PHRASES.any { body.contains(it) }
            ) {
                NotificationListener.log(this, "$TAG 过滤：待支付/还款提醒（$pkg）")
                return
            }

            // ── 三重闸门（只认「交易完成页」，拒绝任意页面误触）──

            // ① 强成功短语：页面必须含「支付成功/转账成功/提现成功…」等完整成功语义。
            //    聊天页、钱包首页、订单列表（无完成语义）在此被挡下。
            val successPhrase = SUCCESS_PHRASES.firstOrNull { body.contains(it) }
            if (successPhrase == null) {
                // 非完成页静默忽略（不刷日志，避免噪音）
                return
            }

            // ② 列表 / 历史 / 统计页排除：账单列表里每条历史都含「支付成功」，
            //    但那是历史记录不是「当前完成页」。出现列表特征词 → 跳过。
            if (LIST_PAGE_INDICATORS.any { body.contains(it) }) {
                NotificationListener.log(this, "$TAG 过滤：账单列表/历史页（含列表特征词，$pkg）")
                return
            }

            // 聊天页排除：支付宝/微信好友聊天里的转账消息气泡也含「转账成功 ¥100」，
            // 但聊天页底部恒有「消息输入框」（EditText），转账完成页没有 → 据此区分。
            if (hasEditableTextInput(root, 0)) {
                NotificationListener.log(this, "$TAG 过滤：聊天页含转账/支付记录气泡（检测到输入框，$pkg）")
                return
            }

            // ③ 金额：必须带货币符号（¥/元/人民币），排除纯小数（余额、价格）。
            //    成功短语闸门已挡住钱包首页/聊天页，这里只需页面含「金额」即可。
            val amountMatches = MONEY_REGEX.findAll(body).toList()
            if (amountMatches.isEmpty()) {
                NotificationListener.log(this, "$TAG 含「$successPhrase」但无货币金额，跳过（$pkg）")
                return
            }
            // 历史列表 vs 完成页：看「不同金额数量」。
            //   - 完成页：1 个主金额（转账/支付成功页可能含 2~3 次成功短语，但金额就 1 个）。
            //   - 历史列表：每条历史各带一个金额，通常 ≥4 个不同金额。
            val distinctAmounts = amountMatches.mapNotNull { NUM_REGEX.find(it.value)?.value }.toSet().size
            if (distinctAmounts >= 4) {
                NotificationListener.log(this, "$TAG 过滤：不同金额 $distinctAmounts 个，疑似历史列表（$pkg）")
                return
            }
            val amountMatch = amountMatches.first()

            // pageType 诊断标注（AND 语义精确匹配，不再作闸门）
            val pageType = PageRuleRegistry.match(pkg, body) ?: successPhrase
            val amountText = amountMatch.value
            val sourceLabel = SOURCE_LABELS[pkg] ?: "自动记账"

            NotificationListener.log(
                this,
                "$TAG 命中支付完成页：pkg=$pkg pageType=$pageType amount=$amountText 文本长度=${body.length}",
            )

            // 账单图片：Android 11+ 用无障碍 takeScreenshot 截支付完成页
            // 异步触发，不阻塞主线程；截图在用户决策前完成即写入 holder，enqueue 时读取
            val screenshotHolder = arrayOfNulls<String>(1)
            captureScreenshotAsync(screenshotHolder)

            // 疑似重复判定（5 分钟同金额，仅影响弹窗提示与默认值，最终防重在 Dart 端）
            val amountNum = Regex("\\d+(?:\\.\\d{1,2})?").find(amountText)?.value
                ?.toDoubleOrNull() ?: 0.0
            val isDuplicate = NotificationListener.markRecentAndGetDuplicate(this, amountNum)
            val initialCategory = AutoRecordOverlay.guessCategory(body)

            val appContext = applicationContext
            val captureTime = now
            val id = "a11y:$pkg:${amountText.hashCode()}:${winId}"

            AutoRecordOverlay.show(
                appContext, amountText, sourceLabel, isDuplicate, initialCategory,
            ) { action, category, shown, wallet ->
                val skip = action == "skip" || (action == null && isDuplicate)
                if (skip) {
                    NotificationListener.log(appContext, "$TAG 不入账（skip/重复默认跳过）：$amountText")
                    return@show
                }
                // 组装与通知监听同款的条目，下游 NotificationParser.parse(package,title,body,time) 解析
                val item = JSONObject().apply {
                    put("id", id)
                    put("package", pkg)
                    put("title", sourceLabel)
                    // 截断超长页面文本，避免 SharedPreferences 队列膨胀；保留含金额与商户的关键段
                    put("text", body.take(600))
                    put("time", captureTime)
                    if (action != null) put("action", action)
                    if (category != null) put("category", category)
                    if (wallet != null) put("wallet", wallet)
                    put("shown", shown)
                    // 无障碍侧附加字段：页面类型（诊断）+ 截图路径（账单图片）
                    put("pageType", pageType)
                    // 截图可能仍在异步落盘中；决策时若已完成则带上路径，否则不带
                    val path = screenshotHolder[0]
                    if (path != null) put("screenshotPath", path)
                }
                NotificationListener.enqueue(appContext, item)
                // 实时通知 Flutter 立即落库（复用通知监听的反向通道）
                try {
                    val ch = MainActivity.channel
                    if (ch != null) {
                        mainHandler.post {
                            try {
                                ch.invokeMethod("onNotificationCaptured", item.toString())
                            } catch (_: Throwable) {
                            }
                        }
                    }
                } catch (_: Throwable) {
                }
            }
        } catch (t: Throwable) {
            // 任何异常都不让无障碍服务崩溃（崩溃会被系统解绑）
            try {
                NotificationListener.log(this, "$TAG 处理异常：" + t.javaClass.simpleName + ": " + t.message)
            } catch (_: Throwable) {
            }
        }
    }

    override fun onInterrupt() {
        // 系统中断无障碍服务时回调：仅记日志，等系统恢复
        try {
            NotificationListener.log(this, "$TAG onInterrupt（忽略，等待系统恢复）")
        } catch (_: Throwable) {
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        try {
            markConnected(this, true)
            // 连接即刷新心跳：避免「已连接但无支付事件」时心跳为 0 的诊断误判
            getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putLong(KEY_A11Y_HEARTBEAT, System.currentTimeMillis())
                .apply()
            NotificationListener.log(this, "$TAG 无障碍服务已连接（onServiceConnected）")
            // 续常驻通知（与通知监听共用同一条状态通知 / 今日捕获计数）
            val captured = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getInt("captured", 0)
            NotificationListener.updateStatusNotification(this, captured)
        } catch (_: Throwable) {
        }
    }

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        try {
            markConnected(this, false)
            NotificationListener.log(this, "$TAG 无障碍服务解绑（onUnbind）")
        } catch (_: Throwable) {
        }
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        try {
            markConnected(this, false)
            NotificationListener.log(this, "$TAG 无障碍服务销毁（onDestroy）")
        } catch (_: Throwable) {
        }
        super.onDestroy()
    }

    /**
     * DFS 遍历节点树，收集所有非空文本（node.text + contentDescription）。
     * 跳过空节点、限制深度防爆栈。
     */
    private fun collectTexts(
        node: AccessibilityNodeInfo?,
        out: ArrayList<String>,
        depth: Int,
        maxDepth: Int,
    ) {
        if (node == null || depth > maxDepth || out.size > 800) return
        try {
            val text = node.text?.toString()?.trim()
            if (!text.isNullOrEmpty()) out.add(text)
            val desc = node.contentDescription?.toString()?.trim()
            if (!desc.isNullOrEmpty() && desc != text) out.add(desc)
            val childCount = node.childCount
            for (i in 0 until childCount) {
                collectTexts(node.getChild(i), out, depth + 1, maxDepth)
            }
        } catch (_: Throwable) {
            // 单个子节点异常不影响整体采集
        }
    }

    /**
     * 检测页面是否含「可编辑文本输入框」（聊天消息输入栏 / 搜索框）。
     * 用于排除聊天页里的转账/支付消息气泡——聊天页底部恒有消息输入框，
     * 而转账/支付完成页没有输入框。命中即认为当前页是聊天/社交页，非完成页。
     * 早停：找到第一个可编辑节点即返回，避免全树遍历。
     */
    private fun hasEditableTextInput(node: AccessibilityNodeInfo?, depth: Int): Boolean {
        if (node == null || depth > 25) return false
        return try {
            val cls = node.className?.toString() ?: ""
            // EditText 类 或 isEditable=true 的节点视为输入框（聊天输入栏、搜索框均命中）
            if (cls == "android.widget.EditText" || cls == "android.widget.AutoCompleteTextView" ||
                node.isEditable
            ) {
                return true
            }
            val childCount = node.childCount
            for (i in 0 until childCount) {
                if (hasEditableTextInput(node.getChild(i), depth + 1)) return true
            }
            false
        } catch (_: Throwable) {
            false
        }
    }

    /**
     * 异步截图支付完成页（Android 11+ AccessibilityService.takeScreenshot），存 PNG 到
     * filesDir/bill_screenshots/，完成后写入 [holder][0]。不阻塞主线程，
     * 截图在用户悬浮窗决策前完成即随账单落库。
     */
    private fun captureScreenshotAsync(holder: Array<String?>) {
        // takeScreenshot(int displayId, Executor, TakeScreenshotCallback) 需要 API 33+
        // （API 30-32 的无 displayId 重载已在更高 compileSdk 的 stub 中移除，统一用 3 参版）
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        try {
            val executor = java.util.concurrent.Executors.newSingleThreadExecutor()
            takeScreenshot(
                android.view.Display.DEFAULT_DISPLAY,
                executor,
                object : AccessibilityService.TakeScreenshotCallback {
                override fun onSuccess(result: AccessibilityService.ScreenshotResult) {
                    try {
                        // ScreenshotResult 无 getBitmap()：用 HardwareBuffer + ColorSpace 包装成
                        // 硬件位图，再 copy 成软件 ARGB_8888 才能压缩成 PNG（硬件位图无法直接 compress）
                        val src = Bitmap.wrapHardwareBuffer(result.hardwareBuffer, result.colorSpace)
                        result.hardwareBuffer.close()
                        if (src == null) {
                            NotificationListener.log(this@AutoRecordAccessibilityService, "$TAG 截图：wrapHardwareBuffer 返回 null")
                            return
                        }
                        val bmp = src.copy(Bitmap.Config.ARGB_8888, false)
                        src.recycle()
                        if (bmp == null) {
                            NotificationListener.log(this@AutoRecordAccessibilityService, "$TAG 截图：copy ARGB_8888 失败")
                            return
                        }
                        val dir = java.io.File(filesDir, "bill_screenshots")
                        if (!dir.exists()) dir.mkdirs()
                        val file = java.io.File(dir, "bill_${System.currentTimeMillis()}.png")
                        java.io.FileOutputStream(file).use { out ->
                            bmp.compress(Bitmap.CompressFormat.PNG, 90, out)
                        }
                        bmp.recycle()
                        holder[0] = file.absolutePath
                        NotificationListener.log(
                            this@AutoRecordAccessibilityService,
                            "$TAG 截图成功：${file.name}",
                        )
                    } catch (t: Throwable) {
                        NotificationListener.log(
                            this@AutoRecordAccessibilityService,
                            "$TAG 截图保存失败：${t.message}",
                        )
                    }
                }

                override fun onFailure(errorCode: Int) {
                    NotificationListener.log(
                        this@AutoRecordAccessibilityService,
                        "$TAG 截图失败：errorCode=$errorCode",
                    )
                }
            })
            executor.shutdown()
        } catch (t: Throwable) {
            NotificationListener.log(this, "$TAG 截图异常：${t.message}")
        }
    }
}
