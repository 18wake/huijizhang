package com.huijizhang.huiwanji

import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * 悬浮窗弹窗（SYSTEM_ALERT_WINDOW）：支付通知捕获后让用户选择「使用需求」（分类）。
 *
 * 0.5.2 体验改版：
 * - 居中卡片式弹窗（不再是顶部横条），四周留白，圆角卡片 + 柔和配色；
 * - 分类分「支出 / 收入」两档，可在悬浮窗新建分类，通过底部按钮确认记账；
 * - 超时延长到 30 秒，且**触摸弹窗即重置倒计时**——用户正在选择时绝不自动消失；
 * - 弹窗排队：连续多条支付通知逐条展示，不再互相顶掉（此前会「突然消失」）。
 *
 * 选择结果通过 [Callback] 回传，由 NotificationListener 写入队列条目后推送 Flutter 落库。
 */
object AutoRecordOverlay {

    /** action: "record"（入账）/ "skip"（跳过）/ null（默认：首次入账、重复跳过） */
    fun interface Callback {
        /** shown = 弹窗是否真实展示过（addView 成功）。MIUI 禁止后台弹窗时为 false，Dart 侧据此补分类。 */
        /** wallet = 用户选择的钱包名（微信钱包 / 支付宝钱包 / 自建），null = 未指定。 */
        fun onDecide(action: String?, category: String?, shown: Boolean, wallet: String?)
    }

    /** 无操作自动决策时间；用户触摸弹窗会重新计时。 */
    private const val TIMEOUT_MS = 30_000L

    /** 同时最多排队的弹窗数（超出丢最旧，避免长时间遮挡）。 */
    private const val MAX_PENDING = 3

    /** 金额文本 → 数值提取（千分位兼容），双通道按金额比对用。 */
    private val AMOUNT_NUM_REGEX = Regex("""\d+(?:,\d{3})*(?:\.\d{1,2})?""")

    private val mainHandler = Handler(Looper.getMainLooper())

    /** 单条弹窗请求的独立状态（并发互不污染）。 */
    private class RequestState {
        lateinit var appContext: Context
        var captureId: String? = null
        var walletTouched = false
        var amountText: String = ""
        var subtitle: String = ""
        var decided = false
        var shown = false
        var view: View? = null
        var windowManager: WindowManager? = null
        var callback: Callback? = null
        var isDuplicate = false
        var requiresReview = false

        /** 当前高亮的分类（预选识别分类或用户点选；null = 未选）。 */
        var selectedCategory: String? = null

        /** 当前选择的钱包（预选按支付方式猜：微信/支付宝；用户可切换、可新建）。 */
        var selectedWallet: String? = null

        /** 用户是否真的点过分类（预选不算）——决定超时是「用户已选」还是「识别分类」。 */
        var userTouched = false
        var timeout: Runnable? = null
    }

    private var currentRequest: RequestState? = null
    private val waiting = ArrayDeque<RequestState>()

    private val expenseCategories = listOf(
        "restaurant" to "餐饮", "bus" to "交通", "shopping" to "购物",
        "game" to "娱乐", "home" to "居住", "daily" to "日用",
        "phone" to "通讯", "medical" to "医疗", "education" to "教育",
        "gift" to "人情", "pet" to "宠物", "other_expense" to "其他支出",
    )
    private val incomeCategories = listOf(
        "salary" to "工资", "bonus" to "奖金", "invest" to "理财",
        "redpacket" to "红包", "parttime" to "兼职", "other_income" to "其他收入",
    )

    // ==== 识别分类预选（问题①）==============================
    // 与 Dart 端 NotificationParser._guessCategory 严格同口径镜像，
    // 改这张表必须同步改 lib/data/services/notification_parser.dart。

    private val incomeKeywords = listOf(
        "成功收款", "收款成功", "已收款", "收款", "收入", "到账", "存入", "转入",
        "退款", "红包", "收益", "利息", "结息", "入账", "退回", "返现", "打款", "汇入",
    )
    private val expenseKeywords = listOf(
        "成功付款", "付款成功", "已付款", "成功支付", "支付成功", "支出", "消费",
        "转出", "扣款", "缴费", "充值", "付款", "免密支付", "代扣", "扣费", "代付", "代缴",
    )
    private val transferKeywords = listOf("转账", "提现", "还款")

    private val expenseCategoryKeywords = listOf(
        "restaurant" to listOf(
            "餐", "饭", "食", "咖啡", "奶茶", "外卖", "美团", "饿了么", "肯德基",
            "麦当劳", "星巴克", "小吃", "餐厅", "食堂", "火锅", "烧烤", "蛋糕",
            "烘焙", "早餐", "午餐", "晚餐", "夜宵",
        ),
        "bus" to listOf(
            "地铁", "公交", "交通", "打车", "滴滴", "出行", "加油", "停车",
            "火车", "高铁", "机票", "航空", "12306", "高速", "客运",
        ),
        "shopping" to listOf(
            "商场", "超市", "淘宝", "天猫", "京东", "拼多多", "购物", "商城",
            "服装", "鞋", "数码", "电器", "唯品会", "亚马逊", "专卖",
        ),
        "game" to listOf(
            "电影", "游戏", "娱乐", "KTV", "健身", "运动", "旅游", "门票",
            "演出", "音乐", "会员", "视频", "网吧",
        ),
        "home" to listOf(
            "房租", "水费", "电费", "燃气", "物业", "宽带", "家政", "家具", "装修", "采暖",
        ),
        "medical" to listOf("医院", "药", "诊所", "体检", "口腔", "眼科", "医疗", "挂号"),
        "education" to listOf("书店", "学费", "培训", "课程", "教育", "图书", "文具", "考试"),
        "phone" to listOf("话费", "流量", "移动", "联通", "电信", "通讯"),
        "daily" to listOf("日用", "百货", "洗衣", "理发", "快递", "便利", "零食", "母婴", "宠物"),
        "gift" to listOf("红包", "份子", "礼金", "礼物", "人情"),
    )

    private val incomeCategoryKeywords = listOf(
        "salary" to listOf("工资", "薪资", "月薪", "薪酬"),
        "bonus" to listOf("奖金", "年终奖", "绩效", "提成"),
        "invest" to listOf("收益", "利息", "理财", "分红", "基金", "股票"),
        "redpacket" to listOf("红包"),
        "parttime" to listOf("兼职", "稿费", "劳务", "外快", "稿酬"),
    )

    private fun earliestIndex(text: String, keywords: List<String>): Int? {
        var best: Int? = null
        for (k in keywords) {
            val i = text.indexOf(k)
            if (i >= 0 && (best == null || i < best)) best = i
        }
        return best
    }

    private fun firstHit(text: String, table: List<Pair<String, List<String>>>): String? {
        for ((key, kws) in table) {
            for (kw in kws) {
                if (text.contains(kw)) return key
            }
        }
        return null
    }

    /**
     * 识别分类预选（问题①）：与 Dart NotificationParser._guessCategory 同口径。
     * 转账类（转账/还款/提现）不在弹窗分类网格里，返回 null（不预选）。
     */
    fun guessCategory(text: String): String? {
        val incomeIdx = earliestIndex(text, incomeKeywords)
        val expenseIdx = earliestIndex(text, expenseKeywords)
        val transferIdx = earliestIndex(text, transferKeywords)
        if (incomeIdx == null && expenseIdx == null && transferIdx == null) return null
        val isExpense = expenseIdx != null &&
            (incomeIdx == null || expenseIdx <= incomeIdx) &&
            (transferIdx == null || expenseIdx <= transferIdx)
        val isIncome = !isExpense && incomeIdx != null &&
            (expenseIdx == null || incomeIdx < expenseIdx) &&
            (transferIdx == null || incomeIdx <= transferIdx)
        return when {
            isExpense -> firstHit(text, expenseCategoryKeywords) ?: "other_expense"
            isIncome -> firstHit(text, incomeCategoryKeywords) ?: "other_income"
            else -> null
        }
    }

    /**
     * 静默记账判定：调用方与 [show] 共用，保证「是否弹窗」与「入队标记」一致。
     *
     * 开启后常规支付不弹窗，两类例外仍弹窗：
     * 1. 疑似重复（5 分钟内同金额）——可能真是两笔，猜错就是丢账，交给用户确认；
     * 2. 金额文本里没有有效数字——异常兜底，保持弹窗可让用户发现问题。
     *
     * 历史教训（勿回退）：
     * 1. 曾要求「必须猜到分类」，但转账/提现/还款在分类网格里根本没有对应项，
     *    猜不到就弹窗 → 静默记账对这三类永远失效；
     * 2. 分类网格依赖同步的镜像文件，缺失时同样会误判为「没把握」，不能作为闸门。
     */
    fun shouldSilence(
        context: Context,
        amountText: String,
        isDuplicate: Boolean,
    ): Boolean = SilencePolicy.decide(
        silentEnabled = NotificationListener.isSilentRecordEnabled(context),
        amountText = amountText,
        isDuplicate = isDuplicate,
    )

    /** 显示弹窗。无悬浮窗权限或任何异常时直接按默认值回调，绝不阻塞入账主流程。 */
    fun show(
        context: Context,
        amountText: String,
        subtitle: String,
        isDuplicate: Boolean,
        initialCategory: String? = null,
        captureId: String? = null,
        canPresent: (() -> Boolean)? = null,
        callback: Callback,
    ) {
        mainHandler.post {
            val requiresReview = canPresent != null && !runCatching(canPresent).getOrDefault(false)
            // 静默记账：直接按默认决策入账，不展示弹窗。
            // 疑似重复不会走到这里（由 shouldSilence 放行到弹窗），
            // 因为「同金额」既可能是重复采样，也可能是真实的两笔。
            if (!requiresReview && shouldSilence(context, amountText, isDuplicate)) {
                try {
                    NotificationListener.log(
                        context,
                        "静默记账：跳过确认弹窗直接入账 $amountText（duplicate=$isDuplicate）",
                    )
                    callback.onDecide(if (captureId != null) "silent" else null, null, false, null)
                } catch (t: Throwable) {
                    NotificationListener.log(
                        context, "静默记账回调异常：" + t.javaClass.simpleName
                    )
                }
                return@post
            }
            if (captureId != null && (currentRequest?.captureId == captureId || waiting.any { it.captureId == captureId })) return@post
            var pendingRequest: RequestState? = null
            try {
                // 权限检查只作诊断：MIUI/HyperOS 的 canDrawOverlays 会误报 false
                // （用户已授权甚至已开「后台弹出界面」仍报无权限），addView 实测才准。
                // 因此不再硬放弃：无条件尝试展示，addView 失败由下方 catch 兜底默认决策。
                try {
                    val canDraw = Settings.canDrawOverlays(context)
                    val appOps = (context.getSystemService(Context.APP_OPS_SERVICE) as? android.app.AppOpsManager)
                        ?.checkOpNoThrow(
                            "android:system_alert_window",
                            android.os.Process.myUid(),
                            context.packageName,
                        ) ?: -999
                    NotificationListener.log(context, "悬浮窗诊断：canDrawOverlays=" + canDraw + " appOps=" + appOps)
                } catch (_: Throwable) {
                }
                val request = RequestState().also {
                    pendingRequest = it
                    it.captureId = captureId
                    it.appContext = context.applicationContext
                    it.amountText = amountText
                    it.subtitle = subtitle
                    it.callback = callback
                    it.isDuplicate = isDuplicate || requiresReview
                    it.requiresReview = requiresReview
                    it.selectedCategory = initialCategory
                    it.selectedWallet = guessWallet(subtitle)
                }
                if (currentRequest != null) {
                    // 已有弹窗正在展示：排队，不再顶掉当前弹窗（0.5.2 修复「弹窗突然消失」）
                    while (captureId == null && waiting.size >= MAX_PENDING) {
                        val dropped = waiting.removeFirst()
                        settle(dropped, if (dropped.captureId != null) "failed" else if (dropped.isDuplicate) "skip" else null, null, "队列溢出丢弃")
                    }
                    waiting.addLast(request)
                    NotificationListener.log(
                        context,
                        "悬浮窗排队（第 " + waiting.size + " 条）：" + amountText,
                    )
                    return@post
                }
                present(request)
            } catch (t: Throwable) {
                try {
                    NotificationListener.log(context, "悬浮窗异常：" + t.javaClass.simpleName)
                    // 只结算失败的这一条，绝不连坐排队中的弹窗
                    // （旧版 settleAll 会把所有弹窗瞬间默认决策 → 「不弹窗直接记成其他」）
                    val failed = pendingRequest
                    if (failed != null) {
                        if (!failed.decided) {
                            settle(failed, if (failed.requiresReview || (failed.isDuplicate && failed.captureId != null)) "review" else if (failed.isDuplicate) "skip" else null, null, "展示异常")
                        }
                    } else {
                        callback.onDecide(if (requiresReview || (isDuplicate && captureId != null)) "review" else if (isDuplicate) "skip" else null, null, false, guessWallet(subtitle))
                    }
                } catch (_: Throwable) {
                }
            }
        }
    }

    /** 展示一条弹窗（必须在主线程）。 */
    private fun present(request: RequestState) {
        if (request.decided) return
        currentRequest = request
        val wm =
            request.appContext.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        request.windowManager = wm
        val root = buildView(
            request.appContext,
            request.amountText,
            request.subtitle,
            request.isDuplicate,
            request.requiresReview,
            request.selectedCategory,
            request.selectedWallet,
            onSelect = { key, touched ->
                request.selectedCategory = key
                if (touched) request.userTouched = true
            },
            onWalletSelect = { request.selectedWallet = it; request.walletTouched = true },
            onDecide = { action, category -> settle(request, action, category.takeIf { request.userTouched }, "用户决策") },
            onInteraction = { editing ->
                if (!request.decided) armTimeout(request, if (editing) TIMEOUT_MS * 2 else TIMEOUT_MS)
            },
        )
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            android.graphics.PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.CENTER
            val metrics = request.appContext.resources.displayMetrics
            width = minOf(metrics.widthPixels - (40 * metrics.density).toInt(), (336 * metrics.density).toInt())
        }
        wm.addView(root, params)
        request.view = root
        request.shown = true
        // 小卡片轻微上移，避免大幅回弹遮住支付页面。
        val density = request.appContext.resources.displayMetrics.density
        root.alpha = 0f
        root.translationY = 12f * density
        root.animate()
            .alpha(1f).translationY(0f)
            .setDuration(180)
            .setInterpolator(android.view.animation.DecelerateInterpolator())
            .start()
        NotificationListener.log(
            request.appContext,
            "悬浮窗展示（addView 成功）：" + request.amountText +
                "（duplicate=" + request.isDuplicate + "，" +
                TIMEOUT_MS / 1000 + "s 无操作按默认决策）",
        )
        armTimeout(request)
    }

    /** 启动/重置超时倒计时：用户触摸弹窗即重新计时，选择中绝不自动消失。 */
    private fun armTimeout(request: RequestState, timeoutMs: Long = TIMEOUT_MS) {
        request.timeout?.let { mainHandler.removeCallbacks(it) }
        val task = Runnable {
            val picked = request.selectedCategory
            val action: String? = when {
                request.requiresReview && !request.userTouched && !request.walletTouched -> "review"
                // 用户真的点过分类：明确记录（绕过 5 分钟去重）
                request.userTouched || request.walletTouched -> if (request.isDuplicate) "record" else "confirm"
                // 疑似重复且用户没表态：默认跳过（预选只是展示，不当作表态）。
                // 宁可漏记让用户在账本里补一笔，也不要静默重复记账。
                request.isDuplicate -> "skip"
                // 未点选但有预选识别分类：按识别分类记录（去重照常生效）
                else -> null
            }
            settle(
                request,
                action,
                if (request.userTouched) picked else null,
                if (request.userTouched) "超时采用已选分类"
                else if (picked != null) "超时采用识别分类" else "超时无操作",
            )
        }
        request.timeout = task
        mainHandler.postDelayed(task, timeoutMs)
    }

    /** 输入行需要软键盘时临时拿走焦点（悬浮窗默认 FLAG_NOT_FOCUSABLE，不改无法打字）。 */
    private fun setImeFocusable(root: View, want: Boolean) {
        try {
            val wm = root.context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
            val p = root.layoutParams as? WindowManager.LayoutParams ?: return
            if (want) {
                p.flags = p.flags and WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE.inv()
                p.softInputMode = WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE or
                    WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE
            } else {
                p.flags = p.flags or WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                p.softInputMode = WindowManager.LayoutParams.SOFT_INPUT_STATE_HIDDEN
            }
            wm.updateViewLayout(root, p)
        } catch (_: Throwable) {
        }
    }

    /** 决策落定：关弹窗 → 回调 → 展示队列中的下一条。 */
    private fun settle(
        request: RequestState,
        action: String?,
        category: String?,
        reason: String,
    ) {
        if (request.decided) return
        request.decided = true
        request.timeout?.let { mainHandler.removeCallbacks(it) }
        request.timeout = null
        if (currentRequest === request) currentRequest = null
        val view = request.view
        request.view = null
        val wm = request.windowManager
        request.windowManager = null
        if (view != null && wm != null) {
            // 退场动画：向下滑出 + 加速淡出 + 轻微缩小；回调不等动画，账目即时生效
            val density = request.appContext.resources.displayMetrics.density
            try {
                view.animate()
                    .alpha(0f).scaleX(0.96f).scaleY(0.96f).translationY(12f * density)
                    .setDuration(200)
                    .setInterpolator(android.view.animation.AccelerateInterpolator())
                    .withEndAction {
                        try {
                            wm.removeView(view)
                        } catch (_: Throwable) {
                        }
                    }
                    .start()
                // 兜底：动画未回调也要摘除窗口
                mainHandler.postDelayed({
                    try {
                        wm.removeView(view)
                    } catch (_: Throwable) {
                    }
                }, 500)
            } catch (_: Throwable) {
                try {
                    wm.removeView(view)
                } catch (_: Throwable) {
                }
            }
        }
        val callback = request.callback
        request.callback = null
        try {
            callback?.onDecide(action, category, request.shown, if (request.walletTouched || action == "confirm" || action == "record") request.selectedWallet else null)
        } catch (_: Throwable) {
        }
        try {
            NotificationListener.log(
                request.appContext,
                "悬浮窗决策：" + request.amountText +
                    " → action=" + (action ?: "默认") +
                    " category=" + (category ?: "识别分类") +
                    " wallet=" + (request.selectedWallet ?: "未指定") +
                    " shown=" + request.shown + "（" + reason + "）",
            )
        } catch (_: Throwable) {
        }
        // 队列中的下一条
        val next = if (currentRequest == null) waiting.removeFirstOrNull() else null
        if (next != null) {
            // 预留所有者，防止下一个show在present任务执行前抢占窗口。
            currentRequest = next
            mainHandler.post {
                try {
                    present(next)
                } catch (_: Throwable) {
                    settle(next, if (!next.isDuplicate) null else if (next.captureId != null) "review" else "skip", null, "展示失败")
                }
            }
        }
    }

    /** 金额文本转数值（双通道按金额比对用）。 */
    private fun amountNumOf(amountText: String): Double? {
        return AMOUNT_NUM_REGEX.find(amountText)?.value?.replace(",", "")?.toDoubleOrNull()
    }

    /** 只取消指定交易的展示，不按金额批量影响其他交易。 */
    fun cancelCapture(captureId: String) {
        mainHandler.post {
            val cancelled = waiting.filter { it.captureId == captureId }.toList()
            waiting.removeAll { it.captureId == captureId }
            cancelled.forEach { settle(it, "skip", null, "交易取消") }
            currentRequest?.takeIf { it.captureId == captureId }?.let { settle(it, "skip", null, "交易取消") }
        }
    }

    /** 收敛全部弹窗（异常兜底用）。 */
    private fun settleAll(action: String?, category: String?) {
        currentRequest?.let { settle(it, action, category, "异常兜底") }
        while (waiting.isNotEmpty()) {
            settle(waiting.removeFirst(), action, category, "异常兜底")
        }
    }

    private fun buildView(
        context: Context,
        amountText: String,
        subtitle: String,
        isDuplicate: Boolean,
        requiresReview: Boolean,
        initialCategory: String?,
        initialWallet: String?,
        onSelect: (String?, Boolean) -> Unit,
        onWalletSelect: (String?) -> Unit,
        onDecide: (String?, String?) -> Unit,
        onInteraction: (Boolean) -> Unit,
    ): View {
        val metrics = context.resources.displayMetrics
        fun dp(value: Int) = (value * metrics.density + .5f).toInt()
        val themeMode = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.settings.theme_mode", null)
        val dark = when (themeMode) {
            "dark" -> true
            "light" -> false
            else -> context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
                Configuration.UI_MODE_NIGHT_YES
        }
        val surface = Color.parseColor(if (dark) "#141B28" else "#F8FAFF")
        val card = Color.parseColor(if (dark) "#202F4F" else "#E5EEFF")
        val textColor = Color.parseColor(if (dark) "#F0F4FF" else "#17233A")
        val secondary = Color.parseColor(if (dark) "#B5C2D8" else "#53627C")
        val accent = Color.parseColor(if (dark) "#ADC2FF" else "#2150DD")
        val line = Color.parseColor(if (dark) "#354463" else "#CFDBF2")
        val warning = Color.parseColor(if (dark) "#FFB5A3" else "#9C3823")
        val heroStart = Color.parseColor(if (dark) "#172B59" else "#1740C4")
        val heroEnd = Color.parseColor(if (dark) "#254579" else "#255BDA")
        fun rounded(color: Int, radius: Int, stroke: Int? = null) = GradientDrawable().apply {
            setColor(color)
            cornerRadius = dp(radius).toFloat()
            if (stroke != null) setStroke(dp(1), stroke)
        }
        fun label(value: String, size: Float, color: Int, bold: Boolean = false) =
            TextView(context).apply {
                text = value
                includeFontPadding = false
                setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
                setTextColor(color)
                if (bold) setTypeface(typeface, Typeface.BOLD)
            }
        fun vertical() = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
        fun horizontal() = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        fun LinearLayout.gap(height: Int) {
            addView(View(context), LinearLayout.LayoutParams(1, dp(height)))
        }
        fun action(value: String, fill: Int, foreground: Int, run: () -> Unit) =
            object : TextView(context) {
                override fun getAccessibilityClassName(): CharSequence = android.widget.Button::class.java.name
            }.apply {
                text = value
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                setTextColor(foreground)
                setTypeface(typeface, Typeface.BOLD)
                gravity = Gravity.CENTER
                minimumHeight = dp(48)
                setPadding(dp(12), dp(8), dp(12), dp(8))
                background = rounded(fill, 13)
                isFocusable = true
                setOnClickListener { run() }
            }
        var editing = false
        val root = object : LinearLayout(context) {
            // 限制整张卡片的高度，给底部操作留出空间，展开后只滚动内容区。
            override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
                val cap = minOf(dp(460), (metrics.heightPixels * .60f).toInt().coerceAtLeast(dp(260)))
                val limit = if (MeasureSpec.getMode(heightMeasureSpec) == MeasureSpec.UNSPECIFIED) {
                    cap
                } else minOf(cap, MeasureSpec.getSize(heightMeasureSpec))
                super.onMeasure(widthMeasureSpec, MeasureSpec.makeMeasureSpec(limit, MeasureSpec.AT_MOST))
            }

            override fun dispatchTouchEvent(event: MotionEvent): Boolean {
                if (event.actionMasked == MotionEvent.ACTION_DOWN ||
                    event.actionMasked == MotionEvent.ACTION_MOVE
                ) onInteraction(editing)
                return super.dispatchTouchEvent(event)
            }
        }.apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(10), dp(10), dp(10), dp(10))
            background = rounded(surface, 22, line)
            elevation = dp(12).toFloat()
        }

        val body = vertical()
        val scroll = ScrollView(context).apply {
            addView(body)
        }
        root.addView(scroll, LinearLayout.LayoutParams(-1, -2, 1f))

        val source = when {
            subtitle.startsWith("【无障碍】") -> "无障碍识别"
            subtitle.startsWith("【通知兜底】") -> "通知识别"
            else -> "支付识别"
        }
        val title = subtitle.removePrefix("【无障碍】").removePrefix("【通知兜底】").trim()
        val summary = vertical().apply {
            setPadding(dp(13), dp(10), dp(13), dp(10))
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR, intArrayOf(heroStart, heroEnd)
            ).apply { cornerRadius = dp(14).toFloat() }
            addView(horizontal().apply {
                addView(label(amountText, 26f, Color.WHITE, true), LinearLayout.LayoutParams(0, -2, 1f))
                addView(label(source, 12f, Color.parseColor("#DFE9FF"), true))
            })
            if (title.isNotBlank()) {
                addView(label(title, 12f, Color.parseColor("#DFE9FF")).apply {
                    setPadding(0, dp(3), 0, 0)
                    maxLines = 2
                    ellipsize = android.text.TextUtils.TruncateAt.END
                })
            }
        }
        body.addView(summary)
        if (isDuplicate) {
            body.gap(8)
            body.addView(label(
                if (requiresReview) "支付页面已切换，请确认是否记账"
                else "刚有一笔同金额账单，是否再记一笔？",
                12f, warning
            ).apply {
                setPadding(dp(10), dp(7), dp(10), dp(7))
                background = rounded(if (dark) Color.parseColor("#3E2527") else Color.parseColor("#FFF0E8"), 10)
            })
        }

        // 钱包与分类编辑器共用焦点，同一时间只显示一个输入行。
        val keyboard = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
        var closeEditor: (() -> Unit)? = null
        fun editor(
            hint: String,
            maxLength: Int,
            onSubmit: (EditText) -> Boolean,
        ): Pair<LinearLayout, (String) -> Unit> {
            val input = EditText(context).apply {
                this.hint = hint
                setSingleLine(true)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                setTextColor(textColor)
                setHintTextColor(secondary)
                filters = arrayOf(android.text.InputFilter.LengthFilter(maxLength))
                imeOptions = android.view.inputmethod.EditorInfo.IME_ACTION_DONE
                background = rounded(surface, 10, accent)
                minimumHeight = dp(48)
                setPadding(dp(9), dp(6), dp(9), dp(6))
            }
            val row = horizontal().apply {
                setPadding(0, dp(6), 0, 0)
                visibility = View.GONE
                addView(input, LinearLayout.LayoutParams(0, -2, 1f))
            }
            val close = {
                keyboard?.hideSoftInputFromWindow(input.windowToken, 0)
                row.visibility = View.GONE
                closeEditor = null
                editing = false
                setImeFocusable(root, false)
                onInteraction(false)
            }
            val submit = { if (onSubmit(input) && row.visibility == View.VISIBLE) close() }
            row.addView(action("确定", heroStart, Color.WHITE, submit), LinearLayout.LayoutParams(-2, -2).apply {
                marginStart = dp(6)
            })
            row.addView(action("取消", card, accent, close), LinearLayout.LayoutParams(-2, -2).apply {
                marginStart = dp(4)
            })
            input.setOnEditorActionListener { _, id, _ ->
                if (id == android.view.inputmethod.EditorInfo.IME_ACTION_DONE) {
                    submit()
                    true
                } else false
            }
            return row to { initial ->
                closeEditor?.invoke()
                closeEditor = close
                input.error = null
                input.setText(initial)
                input.setSelection(input.length())
                row.visibility = View.VISIBLE
                editing = true
                onInteraction(true)
                setImeFocusable(root, true)
                input.requestFocus()
                input.post { if (input.hasFocus()) keyboard?.showSoftInput(input, InputMethodManager.SHOW_IMPLICIT) }
            }
        }

        // 收起时仅展示当前值。打开选择器不代表已确认，仍沿用原来的超时和去重策略。
        val walletPanel = vertical()
        val categoryPanel = vertical()
        class Picker(title: String, val panel: LinearLayout) : LinearLayout(context) {
            val caption = label(title, 11f, secondary)
            val value = label("", 14f, textColor, true).apply {
                maxLines = 1
                ellipsize = android.text.TextUtils.TruncateAt.END
                setPadding(0, dp(2), 0, 0)
            }
            private val arrow = object : View(context) {
                private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = secondary
                    strokeWidth = 1.7f * metrics.density
                    strokeCap = Paint.Cap.ROUND
                }
                override fun onDraw(canvas: Canvas) {
                    canvas.drawLine(width * .22f, height * .36f, width * .5f, height * .64f, paint)
                    canvas.drawLine(width * .5f, height * .64f, width * .78f, height * .36f, paint)
                }
            }.apply {
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            }

            init {
                gravity = Gravity.CENTER_VERTICAL
                minimumHeight = dp(52)
                setPadding(dp(11), dp(6), dp(9), dp(6))
                isFocusable = true
                addView(vertical().apply {
                    addView(caption)
                    addView(value)
                }, LayoutParams(0, -2, 1f))
                addView(arrow, LayoutParams(dp(16), dp(16)))
                panel.setPadding(0, dp(8), 0, 0)
                expand(false)
            }

            override fun getAccessibilityClassName(): CharSequence = android.widget.Button::class.java.name

            fun expand(open: Boolean) {
                panel.visibility = if (open) View.VISIBLE else View.GONE
                isSelected = open
                arrow.rotation = if (open) 180f else 0f
                background = rounded(card, 12, if (open) accent else null)
            }
        }
        val walletPicker = Picker("钱包", walletPanel)
        val categoryPicker = Picker("支付分类", categoryPanel)
        fun showPicker(picker: Picker?) {
            closeEditor?.invoke()
            walletPicker.expand(picker === walletPicker)
            categoryPicker.expand(picker === categoryPicker)
            scroll.scrollTo(0, 0)
        }
        body.gap(8)
        body.addView(horizontal().apply {
            for (picker in listOf(walletPicker, categoryPicker)) {
                addView(picker, LinearLayout.LayoutParams(0, -2, 1f).apply {
                    if (picker === categoryPicker) marginStart = dp(8)
                })
            }
        })
        body.addView(walletPanel)
        body.addView(categoryPanel)

        val wallets = loadWalletNames(context)
        var selectedWallet = initialWallet
        val walletChips = linkedMapOf<String, TextView>()
        val walletInner = horizontal()
        fun refreshWallets() {
            walletPicker.value.text = selectedWallet ?: "自动匹配"
            walletChips.forEach { (name, view) ->
                val selected = selectedWallet == name
                view.isSelected = selected
                view.setTextColor(if (selected) accent else secondary)
                view.background = rounded(if (selected) card else surface, 12, if (selected) accent else line)
            }
        }
        fun pickWallet(name: String) {
            selectedWallet = name
            refreshWallets()
            onWalletSelect(name)
            showPicker(null)
        }
        var walletRenameTarget: String? = null
        lateinit var openWalletEditor: (String) -> Unit
        fun addWalletChip(name: String) {
            val chip = action(name, surface, secondary) { pickWallet(name) }.apply {
                setOnLongClickListener {
                    walletRenameTarget = name
                    openWalletEditor(name)
                    true
                }
            }
            walletChips[name] = chip
            walletInner.addView(chip, LinearLayout.LayoutParams(-2, -2).apply { marginEnd = dp(6) })
        }
        wallets.forEach(::addWalletChip)
        val (walletEditor, openWallet) = editor("钱包名称", 12) { input ->
            val name = input.text.toString().trim().ifEmpty {
                var number = walletChips.size + 1
                while ("自定义钱包 $number" in walletChips) number++
                "自定义钱包 $number"
            }
            walletRenameTarget?.let { old -> walletChips.remove(old)?.let(walletInner::removeView) }
            if (name !in walletChips) addWalletChip(name)
            pickWallet(name)
            true
        }
        openWalletEditor = openWallet
        walletPanel.addView(horizontal().apply {
            addView(HorizontalScrollView(context).apply {
                addView(walletInner)
            }, LinearLayout.LayoutParams(0, -2, 1f))
            addView(action("＋新建", card, accent) {
                walletRenameTarget = null
                openWallet("")
            })
        })
        walletPanel.addView(walletEditor)
        refreshWallets()

        val categories = loadCategoryMirror(context).toMutableList()
        val builtInCategories = listOf(expenseCategories, incomeCategories)
        var currentType = categories.firstOrNull { it.key == initialCategory }?.type
            ?: if (incomeCategories.any { it.first == initialCategory }) 1 else 0
        fun choices(type: Int): List<MirrorCat> {
            val mirrored = categories.filter { it.type == type }
            val builtIn = mirrored.filterNot { it.key.startsWith("custom:") }
                .ifEmpty { builtInCategories[type].map { (key, name) -> MirrorCat(key, name, type, "") } }
            return (builtIn + mirrored.filter { it.key.startsWith("custom:") }).distinctBy { it.key }
        }
        var selectedKey = initialCategory
        val grid = vertical()
        val tabRow = horizontal().apply {
            background = rounded(card, 13)
            setPadding(dp(3), dp(3), dp(3), dp(3))
        }
        val tabs = mutableListOf<TextView>()
        var refreshSelection: () -> Unit = {}
        fun updateSelection(category: MirrorCat?, touched: Boolean) {
            selectedKey = category?.key
            categoryPicker.caption.text = when (category?.type) {
                0 -> "支出分类"
                1 -> "收入分类"
                else -> "支付分类"
            }
            categoryPicker.value.text = category?.name ?: "自动分类"
            onSelect(selectedKey, touched)
            refreshSelection()
            if (touched) showPicker(null)
        }
        fun renderCategories() {
            tabs.forEachIndexed { index, tab ->
                val selected = index == currentType
                tab.isSelected = selected
                tab.setTextColor(if (selected) accent else secondary)
                tab.background = rounded(if (selected) surface else Color.TRANSPARENT, 10)
            }
            grid.removeAllViews()
            val cells = mutableListOf<Pair<MirrorCat, LinearLayout>>()
            val items = choices(currentType)
            fun addCells(group: List<MirrorCat>) {
                for (chunk in group.chunked(4)) {
                    val row = horizontal().apply { gravity = Gravity.TOP }
                    for (category in chunk) {
                        val bitmap = loadIconBitmap(context, category.icon)
                        val cell = vertical().apply {
                            gravity = Gravity.CENTER
                            minimumHeight = dp(54)
                            setPadding(dp(3), dp(4), dp(3), dp(4))
                            isFocusable = true
                            setOnClickListener {
                                updateSelection(category.takeUnless { it.key == selectedKey }, true)
                            }
                            if (bitmap != null) {
                                addView(ImageView(context).apply {
                                    setImageBitmap(bitmap)
                                    scaleType = ImageView.ScaleType.FIT_CENTER
                                    importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
                                }, LinearLayout.LayoutParams(dp(22), dp(22)))
                            }
                            addView(label(category.name, if (bitmap == null) 13f else 11f, textColor).apply {
                                gravity = Gravity.CENTER
                                maxLines = 2
                                ellipsize = android.text.TextUtils.TruncateAt.END
                            }, LinearLayout.LayoutParams(-1, -2))
                        }
                        cells.add(category to cell)
                        row.addView(cell, LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(4) })
                    }
                    repeat(4 - chunk.size) {
                        row.addView(View(context), LinearLayout.LayoutParams(0, 1, 1f).apply { marginEnd = dp(4) })
                    }
                    grid.addView(row, LinearLayout.LayoutParams(-1, -2).apply { bottomMargin = dp(4) })
                }
            }
            addCells(items.filterNot { it.key.startsWith("custom:") })
            val custom = items.filter { it.key.startsWith("custom:") }
            if (custom.isNotEmpty()) {
                grid.addView(label("我的分类", 12f, secondary, true).apply {
                    setPadding(0, dp(5), 0, dp(5))
                })
                addCells(custom)
            }
            refreshSelection = {
                cells.forEach { (category, cell) ->
                    val selected = category.key == selectedKey
                    cell.isSelected = selected
                    cell.background = rounded(if (selected) card else surface, 11, if (selected) accent else line)
                }
            }
            refreshSelection()
        }
        val (categoryEditor, openCategory) = editor("输入分类名称", 16) { input ->
            val name = input.text.toString().trim()
            val existing = choices(currentType).firstOrNull { it.name == name }
            when {
                name.isEmpty() || '|' in name -> {
                    input.error = if (name.isEmpty()) "请输入分类名称" else "分类名称不能包含竖线"
                    false
                }
                existing != null -> {
                    updateSelection(existing, true)
                    true
                }
                else -> {
                    val key = "custom:$currentType:$name"
                    if (!saveCustomCategory(context, key)) {
                        input.error = "未能保存，请重试"
                        false
                    } else {
                        val category = MirrorCat(key, name, currentType, "star")
                        categories.add(category)
                        renderCategories()
                        updateSelection(category, true)
                        true
                    }
                }
            }
        }
        listOf("支出", "收入").forEachIndexed { index, title ->
            val tab = action(title, Color.TRANSPARENT, secondary) {
                closeEditor?.invoke()
                currentType = index
                renderCategories()
            }
            tabs.add(tab)
            tabRow.addView(tab, LinearLayout.LayoutParams(0, -2, 1f))
        }
        categoryPanel.addView(horizontal().apply {
            addView(tabRow, LinearLayout.LayoutParams(0, -2, 1f).apply { marginEnd = dp(6) })
            addView(action("＋新建分类", card, accent) { openCategory("") })
        })
        categoryPanel.addView(categoryEditor)
        categoryPanel.gap(6)
        categoryPanel.addView(grid)
        val suggested = choices(currentType).firstOrNull { it.key == initialCategory }
        updateSelection(suggested, false)
        walletPicker.setOnClickListener { showPicker(if (walletPicker.isSelected) null else walletPicker) }
        categoryPicker.setOnClickListener {
            if (!categoryPicker.isSelected && grid.childCount == 0) renderCategories()
            showPicker(if (categoryPicker.isSelected) null else categoryPicker)
        }

        root.gap(8)
        root.addView(horizontal().apply {
            addView(action("跳过", card, secondary) { onDecide("skip", null) }, LinearLayout.LayoutParams(0, -2, 1f))
            val confirm = if (requiresReview) "确认记账" else if (isDuplicate) "再记一笔" else "记账"
            addView(action(confirm, heroStart, Color.WHITE) {
                onDecide(if (isDuplicate) "record" else "confirm", selectedKey)
            }, LinearLayout.LayoutParams(0, -2, 2f).apply { marginStart = dp(8) })
        })
        return root
    }

    /** PNG 图标缓存（cat_icons/<safe>.png，Dart 栅格化写入），避免弹窗重建时反复解码。 */
    private val iconCache = java.util.concurrent.ConcurrentHashMap<String, Bitmap>()

    /** 读取单个分类图标位图；缺失 / 解码失败返回 null（chip 回退纯文字）。 */
    private fun loadIconBitmap(context: Context, name: String?): Bitmap? {
        if (name.isNullOrBlank()) return null
        iconCache[name]?.let { return it }
        return try {
            val safe = name.replace(Regex("[^A-Za-z0-9_-]"), "_")
            val file = java.io.File(java.io.File(context.filesDir, "cat_icons"), safe + ".png")
            if (!file.exists()) return null
            val bmp = BitmapFactory.decodeFile(file.absolutePath) ?: return null
            iconCache[name] = bmp
            bmp
        } catch (_: Throwable) {
            null
        }
    }

    // ==== 钱包（问题①）====================================================
    /** 按支付来源猜默认钱包：支付宝 → 支付宝钱包，微信/QQ → 微信钱包，其余 null。 */
    fun guessWallet(text: String): String? {
        val s = text.lowercase()
        if (s.contains("支付宝") || s.contains("alipay")) return "支付宝钱包"
        if (s.contains("微信") || s.contains("wechat") || s.contains("weixin") ||
            s.contains("qq")
        ) {
            return "微信钱包"
        }
        return null
    }

    /** 读取 Dart 侧同步的钱包镜像（filesDir/wallets.json），缺失时用内置两项兜底。 */
    private fun loadWalletNames(context: Context): List<String> {
        val fallback = listOf("微信钱包", "支付宝钱包")
        return try {
            val file = java.io.File(context.filesDir, "wallets.json")
            if (!file.exists()) return fallback
            val arr = org.json.JSONArray(file.readText())
            val names = mutableListOf<String>()
            for (i in 0 until arr.length()) {
                val name = arr.optJSONObject(i)?.optString("name").orEmpty()
                if (name.isNotBlank()) names.add(name)
            }
            if (names.isEmpty()) fallback else names
        } catch (_: Throwable) {
            fallback
        }
    }

    /** 镜像分类条目（filesDir/custom_categories.json），icon 为图标名（cat_icons/<safe>.png）。 */
    private data class MirrorCat(
        val key: String,
        val name: String,
        val type: Int,
        val icon: String,
    )

    private fun categoryPreferences(context: Context) =
        context.getSharedPreferences("overlay_categories", Context.MODE_PRIVATE)

    internal fun pendingCustomCategories(context: Context): Set<String> =
        categoryPreferences(context).getStringSet("pending", emptySet()).orEmpty().toSet()

    private fun saveCustomCategory(context: Context, key: String): Boolean =
        categoryPreferences(context).edit()
            .putStringSet("pending", pendingCustomCategories(context) + key)
            .commit()

    internal fun acknowledgeCustomCategories(context: Context, keys: List<String>) {
        if (keys.isEmpty()) return
        categoryPreferences(context).edit()
            .putStringSet("pending", pendingCustomCategories(context) - keys.toSet())
            .apply()
    }

    /** 读取 Dart 侧同步的分类镜像（内置 + 自定义 + AI，{key,name,type,icon}）；
     *  type 0=支出 1=收入；缺失/异常返回空（回退硬编码分类）。 */
    private fun loadCategoryMirror(context: Context): List<MirrorCat> {
        val mirrored = try {
            val file = java.io.File(context.filesDir, "custom_categories.json")
            val arr = org.json.JSONArray(if (file.exists()) file.readText() else "[]")
            val out = mutableListOf<MirrorCat>()
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                val key = o.optString("key")
                val name = o.optString("name")
                val type = o.optInt("type", -1)
                val icon = o.optString("icon")
                if (key.isNotBlank() && name.isNotBlank() && type in 0..1) {
                    out.add(MirrorCat(key, name, type, icon))
                }
            }
            out
        } catch (_: Throwable) {
            emptyList()
        }
        val pending = pendingCustomCategories(context).sorted().mapNotNull { key ->
            val parts = key.split(':', limit = 3)
            val type = parts.getOrNull(1)?.toIntOrNull()
            val name = parts.getOrNull(2)
            if (parts.firstOrNull() == "custom" && (type == 0 || type == 1) && !name.isNullOrBlank()) {
                MirrorCat(key, name, type, "star")
            } else null
        }
        return (mirrored + pending).distinctBy { it.key }
    }
}
