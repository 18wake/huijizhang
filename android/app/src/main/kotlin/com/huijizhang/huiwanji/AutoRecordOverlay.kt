package com.huijizhang.huiwanji

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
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
import android.widget.Button
import android.widget.EditText
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView

/**
 * 悬浮窗弹窗（SYSTEM_ALERT_WINDOW）：支付通知捕获后让用户选择「使用需求」（分类）。
 *
 * 0.5.2 体验改版：
 * - 居中卡片式弹窗（不再是顶部横条），四周留白，圆角卡片 + 柔和配色；
 * - 分类分「支出 / 收入」两档切换：支出 4 列 × 3 排、收入 3 列 × 2 排，一点即记；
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
                    callback.onDecide(null, null, false, null)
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
            onDecide = { action, category -> settle(request, action, category, "用户决策") },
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
            // 显式定宽到屏宽 82%：horizontalMargin 在系统级悬浮窗上不生效（实测仍全宽）
            width = (request.appContext.resources.displayMetrics.widthPixels * 0.82f).toInt()
        }
        wm.addView(root, params)
        request.view = root
        request.shown = true
        // 入场动画：向上位移 + 弹性放大 + 淡入（OvershootInterpolator 轻微回弹，有「弹出」感）
        val density = request.appContext.resources.displayMetrics.density
        val slideUp = 90f * density // 起始位置下移 90dp，向终点滑入
        root.alpha = 0f
        root.scaleX = 0.86f
        root.scaleY = 0.86f
        root.translationY = slideUp
        root.animate()
            .alpha(1f).scaleX(1f).scaleY(1f).translationY(0f)
            .setDuration(340)
            .setInterpolator(android.view.animation.OvershootInterpolator(1.2f))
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
                p.softInputMode = WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE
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
                    .alpha(0f).scaleX(0.96f).scaleY(0.96f).translationY(60f * density)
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
    ): View {
        val density = context.resources.displayMetrics.density
        fun dp(v: Float): Int = (v * density + 0.5f).toInt()

        val root = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20f), dp(18f), dp(20f), dp(14f))
            background = GradientDrawable().apply {
                cornerRadius = dp(20f).toFloat()
                setColor(Color.WHITE)
            }
            elevation = dp(8f).toFloat()
        }
        // 任意触摸重置倒计时（用户正在选择）
        root.setOnTouchListener { v, event ->
            if (event.action == MotionEvent.ACTION_DOWN ||
                event.action == MotionEvent.ACTION_MOVE
            ) {
                currentRequest?.let { armTimeout(it) }
            }
            v.performClick()
            false
        }

        root.addView(TextView(context).apply {
            text = "自动记账"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            setTextColor(Color.parseColor("#8A93A6"))
        })
        root.addView(TextView(context).apply {
            text = amountText
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 24f)
            setTypeface(typeface, Typeface.BOLD)
            setTextColor(Color.parseColor("#1A2233"))
            setPadding(0, dp(2f), 0, 0)
        })
        if (subtitle.isNotBlank()) {
            root.addView(TextView(context).apply {
                text = subtitle
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                setTextColor(Color.parseColor("#8A93A6"))
                maxLines = 1
            })
        }
        if (isDuplicate) {
            root.addView(TextView(context).apply {
                text = if (requiresReview) "支付页面已切换，请确认是否记账"
                    else "5 分钟内已记录相同金额，可能是重复支付"
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                setTextColor(Color.parseColor("#D64541"))
                setPadding(0, dp(8f), 0, 0)
            })
        }
        // ==== 钱包选择（默认按支付方式猜：微信 / 支付宝）====
        val walletNames = loadWalletNames(context)
        var selectedWallet: String? =
            if (initialWallet != null && walletNames.contains(initialWallet)) initialWallet
            else walletNames.firstOrNull()
        val walletChips = mutableMapOf<String, TextView>()
        fun styleWallet(tv: TextView, selected: Boolean) {
            tv.setTextColor(if (selected) Color.WHITE else Color.parseColor("#2E7D6B"))
            tv.background = GradientDrawable().apply {
                cornerRadius = dp(9f).toFloat()
                setColor(if (selected) Color.parseColor("#2E7D6B") else Color.parseColor("#EAF6F1"))
            }
        }
        fun pickWallet(name: String?) {
            selectedWallet = name
            walletChips.forEach { (k, v) -> styleWallet(v, k == name) }
            onWalletSelect(name)
            currentRequest?.let { armTimeout(it) }
        }
        val walletRow = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, dp(10f), 0, 0)
        }
        walletRow.addView(TextView(context).apply {
            text = "钱包"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            setTextColor(Color.parseColor("#8A93A6"))
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, dp(8f), 0)
        })
        val walletScroll = HorizontalScrollView(context).apply {
            isHorizontalScrollBarEnabled = false
        }
        val walletInner = LinearLayout(context).apply { orientation = LinearLayout.HORIZONTAL }
        walletScroll.addView(walletInner)
        // 命名输入行回调（实现在下方，通过变量前向引用）
        var openWalletInput: ((String?, String?) -> Unit)? = null
        fun addWalletChip(name: String) {
            val tv = TextView(context).apply {
                text = name
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                gravity = Gravity.CENTER
                setPadding(dp(12f), dp(6f), dp(12f), dp(6f))
                setOnClickListener { pickWallet(name) }
                setOnLongClickListener {
                    openWalletInput?.invoke(name, name)
                    true
                }
            }
            walletChips[name] = tv
            val lp = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            )
            lp.marginEnd = dp(6f)
            walletInner.addView(tv, lp)
            styleWallet(tv, name == selectedWallet)
        }
        walletNames.forEach { addWalletChip(it) }
        val newWalletChip = TextView(context).apply {
            text = "＋新建"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            gravity = Gravity.CENTER
            setPadding(dp(12f), dp(6f), dp(12f), dp(6f))
            setTextColor(Color.parseColor("#8A93A6"))
            background = GradientDrawable().apply {
                cornerRadius = dp(9f).toFloat()
                setColor(Color.parseColor("#F2F4F8"))
            }
            setOnClickListener {
                // 展开命名输入行：自己起名（如「现金」「银行卡」）再确认
                openWalletInput?.invoke(null, null)
            }
        }
        walletInner.addView(newWalletChip)
        walletRow.addView(
            walletScroll,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f),
        )
        root.addView(walletRow)

        // ==== 钱包命名输入行：点「＋新建」展开自己起名；长按已有钱包可改名 ====
        val walletInput = EditText(context).apply {
            hint = "输入钱包名称，如：现金"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            setTextColor(Color.parseColor("#1A2233"))
            setHintTextColor(Color.parseColor("#B7BECB"))
            maxLines = 1
            filters = arrayOf(android.text.InputFilter.LengthFilter(12))
            background = GradientDrawable().apply {
                cornerRadius = dp(9f).toFloat()
                setColor(Color.parseColor("#F7F9FC"))
                setStroke(dp(1f), Color.parseColor("#2E7D6B"))
            }
            setPadding(dp(10f), dp(8f), dp(10f), dp(8f))
        }
        val walletInputRow = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, dp(8f), 0, 0)
            visibility = View.GONE
        }
        walletInputRow.addView(
            walletInput,
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f),
        )
        fun walletBtn(label: String, bg: String, fg: String, onClick: () -> Unit): TextView =
            TextView(context).apply {
                text = label
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                gravity = Gravity.CENTER
                setPadding(dp(14f), dp(8f), dp(14f), dp(8f))
                setTextColor(Color.parseColor(fg))
                background = GradientDrawable().apply {
                    cornerRadius = dp(9f).toFloat()
                    setColor(Color.parseColor(bg))
                }
                setOnClickListener { onClick() }
            }
        var walletRenameTarget: String? = null
        fun closeWalletInput() {
            walletInputRow.visibility = View.GONE
            walletRenameTarget = null
            setImeFocusable(root, false)
            val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            imm?.hideSoftInputFromWindow(walletInput.windowToken, 0)
            currentRequest?.let { armTimeout(it) }
        }
        fun uniqueWalletName(): String {
            var n = walletChips.size + 1
            var name = "自定义钱包 " + n
            while (walletChips.containsKey(name)) {
                n++
                name = "自定义钱包 " + n
            }
            return name
        }
        fun confirmWalletInput() {
            val raw = walletInput.text.toString().trim()
            val target = walletRenameTarget
            if (target != null) {
                // 改名：移除旧 chip 按新名重建（历史账单的钱包标记可在「资产」页统一改名）
                walletChips.remove(target)?.let { walletInner.removeView(it) }
            }
            val name = if (raw.isNotEmpty()) raw else uniqueWalletName()
            if (!walletChips.containsKey(name)) addWalletChip(name)
            pickWallet(name)
            closeWalletInput()
        }
        val okLp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        )
        okLp.marginStart = dp(8f)
        walletInputRow.addView(
            walletBtn("确定", "#2E7D6B", "#FFFFFF") { confirmWalletInput() },
            okLp,
        )
        val cancelLp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        )
        cancelLp.marginStart = dp(6f)
        walletInputRow.addView(
            walletBtn("取消", "#F2F4F8", "#8A93A6") { closeWalletInput() },
            cancelLp,
        )
        openWalletInput = { prefill, target ->
            walletRenameTarget = target
            walletInput.setText(prefill ?: "")
            walletInputRow.visibility = View.VISIBLE
            // 输入期间延长倒计时而非无限解除：用户弃走后弹窗仍会自动收起，
            // 可聚焦窗口绝不永久滞留（修复「点新建输入后弹窗卡死不消失」）
            currentRequest?.let { armTimeout(it, TIMEOUT_MS * 2) }
            setImeFocusable(root, true)
            walletInput.requestFocus()
            val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            imm?.showSoftInput(walletInput, InputMethodManager.SHOW_IMPLICIT)
        }
        root.addView(walletInputRow)

        // 分类镜像（Dart 同步 filesDir/custom_categories.json + cat_icons/*.png）：
        // 内置 + 自定义 + AI 分类都带图标，悬浮窗直接渲染；镜像缺失时回退硬编码（无图标）
        val mirror = loadCategoryMirror(context)
        val mirrorExpense = mirror.filter { it.type == 0 }
        val mirrorIncome = mirror.filter { it.type == 1 }
        val iconOf = mirror.associate { it.key to it.icon }
        val expenseChips: List<Pair<String, String>> =
            (if (mirrorExpense.any { !it.key.startsWith("custom:") }) {
                mirrorExpense.map { it.key to it.name }
            } else {
                expenseCategories
            }) + mirrorExpense.filter { it.key.startsWith("custom:") }
                .map { it.key to it.name }
        val incomeChips: List<Pair<String, String>> =
            (if (mirrorIncome.any { !it.key.startsWith("custom:") }) {
                mirrorIncome.map { it.key to it.name }
            } else {
                incomeCategories
            }) + mirrorIncome.filter { it.key.startsWith("custom:") }
                .map { it.key to it.name }
        val iconDir = java.io.File(context.filesDir, "cat_icons")
        NotificationListener.log(
            context,
            "悬浮窗分类网格：支出 " + expenseChips.size + " 项 / 收入 " + incomeChips.size +
                " 项（镜像 " + mirror.size + " 条，图标 " + (iconDir.listFiles()?.size ?: 0) + " 个）",
        )

        // 问题①：把「目前选的是什么」明示出来，杜绝盲选
        val initialName = (incomeChips + expenseChips)
            .firstOrNull { it.first == initialCategory }?.second
        if (initialName != null) {
            root.addView(TextView(context).apply {
                text = "已自动识别分类：" + initialName + "（点其他分类可修改）"
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                setTextColor(Color.parseColor("#2F6BFF"))
                setPadding(0, dp(8f), 0, 0)
            })
        }

        // 分类点选仅高亮，需点「记账」确认（问题③：修复「点了分类弹窗直接消失」）
        val chipViews = mutableMapOf<String, View>()
        val chipTexts = mutableMapOf<String, TextView>()
        var selectedKey: String? = null
        fun styleChip(v: View, tv: TextView?, selected: Boolean) {
            v.background = GradientDrawable().apply {
                cornerRadius = dp(10f).toFloat()
                setColor(if (selected) Color.parseColor("#2F6BFF") else Color.parseColor("#EEF3FF"))
            }
            tv?.setTextColor(if (selected) Color.WHITE else Color.parseColor("#2F6BFF"))
        }
        fun applySelection(key: String?, touched: Boolean) {
            selectedKey = key
            chipViews.forEach { (k, v) -> styleChip(v, chipTexts[k], k == key) }
            onSelect(key, touched)
        }
        fun onTapChip(key: String) {
            applySelection(if (selectedKey == key) null else key, true)
            currentRequest?.let { armTimeout(it) }
        }

        // 支出 / 收入 两档切换
        val tabRow = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, dp(14f), 0, dp(4f))
        }
        val expenseGrid = buildChipGrid(context, expenseChips, 4, iconOf, chipViews, chipTexts, ::onTapChip)
        val incomeGrid = buildChipGrid(context, incomeChips, 3, iconOf, chipViews, chipTexts, ::onTapChip)
        var currentTab = "expense"
        val tabs = mutableMapOf<String, TextView>()
        fun styleTab(tv: TextView, selected: Boolean) {
            tv.setTextColor(
                if (selected) Color.parseColor("#2F6BFF") else Color.parseColor("#8A93A6"),
            )
            tv.setTypeface(tv.typeface, if (selected) Typeface.BOLD else Typeface.NORMAL)
            tv.background = GradientDrawable().apply {
                cornerRadius = 999f
                setColor(if (selected) Color.parseColor("#E8EFFD") else Color.TRANSPARENT)
            }
        }
        fun switchTab(key: String) {
            currentTab = key
            expenseGrid.visibility =
                if (key == "expense") View.VISIBLE else View.GONE
            incomeGrid.visibility =
                if (key == "income") View.VISIBLE else View.GONE
            tabs.forEach { (k, v) -> styleTab(v, k == key) }
        }
        fun addTab(label: String, key: String) {
            val tv = TextView(context).apply {
                text = label
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                gravity = Gravity.CENTER
                setPadding(dp(18f), dp(6f), dp(18f), dp(6f))
                setOnClickListener {
                    switchTab(key)
                    currentRequest?.let { armTimeout(it) }
                }
            }
            tabs[key] = tv
            tabRow.addView(tv)
        }
        addTab("支出", "expense")
        addTab("收入", "income")
        root.addView(tabRow)
        root.addView(expenseGrid)
        root.addView(incomeGrid)

        // 问题①：预选识别分类——高亮 + 自动切到对应档（预选不算用户点选，
        // 超时时仍按「识别分类」记录、去重照常生效）
        if (initialCategory != null && chipViews.containsKey(initialCategory)) {
            switchTab(if (incomeChips.any { it.first == initialCategory }) "income" else "expense")
            applySelection(initialCategory, false)
        } else {
            switchTab("expense")
        }

        // 按钮行
        val buttons = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.END
            setPadding(0, dp(12f), 0, 0)
        }
        buttons.addView(Button(context).apply {
            text = "跳过"
            textSize = 13f
            isAllCaps = false
            setTextColor(Color.parseColor("#8A93A6"))
            setBackgroundColor(Color.TRANSPARENT)
            setOnClickListener { onDecide("skip", null) }
        })
        buttons.addView(Button(context).apply {
            text = if (requiresReview) "确认记账" else if (isDuplicate) "再记一笔" else "记账"
            textSize = 13f
            isAllCaps = false
            setTextColor(Color.WHITE)
            background = GradientDrawable().apply {
                cornerRadius = dp(12f).toFloat()
                setColor(Color.parseColor("#2F6BFF"))
            }
            setOnClickListener { onDecide(if (isDuplicate) "record" else "confirm", selectedKey) }
        })
        root.addView(buttons)
        return root
    }

    /** 分类网格：[perRow] 列 × N 排，图标 + 文字竖排（图标来自 cat_icons PNG 镜像，
     *  缺图标时回退纯文字），点选仅高亮，需「记账」确认（问题③）。 */
    private fun buildChipGrid(
        context: Context,
        chips: List<Pair<String, String>>,
        perRow: Int,
        iconOf: Map<String, String>,
        chipViews: MutableMap<String, View>,
        chipTexts: MutableMap<String, TextView>,
        onTap: (String) -> Unit,
    ): View {
        val density = context.resources.displayMetrics.density
        fun dp(v: Float): Int = (v * density + 0.5f).toInt()

        val grid = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, dp(8f), 0, 0)
        }
        var row: LinearLayout? = null
        for ((i, chip) in chips.withIndex()) {
            if (i % perRow == 0) {
                row = LinearLayout(context).apply {
                    orientation = LinearLayout.HORIZONTAL
                    setPadding(0, dp(3f), 0, dp(3f))
                }
                grid.addView(row)
            }
            val (key, name) = chip
            val bitmap = loadIconBitmap(context, iconOf[key])
            val label = TextView(context).apply {
                text = name
                setTextSize(TypedValue.COMPLEX_UNIT_SP, if (bitmap != null) 11f else 13f)
                setTextColor(Color.parseColor("#2F6BFF"))
                gravity = Gravity.CENTER
                maxLines = 1
                if (bitmap != null) {
                    setPadding(0, dp(3f), 0, 0)
                } else {
                    setPadding(dp(6f), dp(9f), dp(6f), dp(9f))
                }
            }
            val cell = LinearLayout(context).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                setPadding(dp(2f), dp(7f), dp(2f), dp(7f))
                background = GradientDrawable().apply {
                    cornerRadius = dp(10f).toFloat()
                    setColor(Color.parseColor("#EEF3FF"))
                }
                setOnClickListener { onTap(key) }
            }
            if (bitmap != null) {
                cell.addView(
                    ImageView(context).apply {
                        setImageBitmap(bitmap)
                        scaleType = ImageView.ScaleType.FIT_CENTER
                    },
                    LinearLayout.LayoutParams(dp(24f), dp(24f)),
                )
            }
            cell.addView(label)
            chipViews[key] = cell
            chipTexts[key] = label
            val lp = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
            lp.marginEnd = dp(6f)
            val target = row ?: continue
            target.addView(cell, lp)
        }
        return grid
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

    /** 读取 Dart 侧同步的分类镜像（内置 + 自定义 + AI，{key,name,type,icon}）；
     *  type 0=支出 1=收入；缺失/异常返回空（回退硬编码分类）。 */
    private fun loadCategoryMirror(context: Context): List<MirrorCat> {
        return try {
            val file = java.io.File(context.filesDir, "custom_categories.json")
            if (!file.exists()) return emptyList()
            val arr = org.json.JSONArray(file.readText())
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
    }
}
