package com.huijizhang.huiwanji

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import com.huijizhang.huiwanji.rule.BillResult
import com.huijizhang.huiwanji.rule.PageRuleRegistry
import com.huijizhang.huiwanji.rule.UiNode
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
 * 双通道协同（无障碍优先，通知兜底）：两通道同时开启、同时捕获同一笔支付；
 * 捕获时与对侧 30s 内条目做金额瞬时比对——一致 → 走无障碍结果（完成页全文，
 * 商户/金额更完整且不依赖推送），通知条目让位；不一致或无障碍读不到
 * （微信支付页整树屏蔽）→ 走通知结果。比对机制见 NotificationListener.arbitrateDualChannel。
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
            "com.taobao.taobao",            // 淘宝
            "com.tmall.wireless",           // 天猫
            "com.jd.jrapp",                 // 京东金融
            "me.ele",                       // 饿了么
            "com.dianping.v1",              // 大众点评
            "com.sdu.didi.psnger",          // 滴滴出行
            "ctrip.android.view",           // 携程
            "com.tongcheng.android",        // 同程旅行
            "com.MobileTicket",             // 铁路12306
            "com.suning.mobile.ebuy",       // 苏宁易购
            "com.ubmain",                   // 唯品会
            "com.netease.yanxuan",          // 网易严选
            "com.taobao.idlefish",          // 闲鱼
            "com.wuba.zhuanzhuan",          // 转转
            "com.ss.android.ugc.aweme.lite", // 抖音极速版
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
            "com.taobao.taobao" to "淘宝",
            "com.tmall.wireless" to "天猫",
            "com.jd.jrapp" to "京东金融",
            "me.ele" to "饿了么",
            "com.dianping.v1" to "大众点评",
            "com.sdu.didi.psnger" to "滴滴出行",
            "ctrip.android.view" to "携程",
            "com.tongcheng.android" to "同程旅行",
            "com.MobileTicket" to "铁路12306",
            "com.suning.mobile.ebuy" to "苏宁易购",
            "com.ubmain" to "唯品会",
            "com.netease.yanxuan" to "网易严选",
            "com.taobao.idlefish" to "闲鱼",
            "com.wuba.zhuanzhuan" to "转转",
            "com.ss.android.ugc.aweme.lite" to "抖音极速版",
        )

        // 强成功短语（完整语义，作为「交易完成页」的权威闸门）。
        // 这是「交易完成页」的权威闸门——只在这些短语出现时才认为当前页是可记账的完成页，
        // 而不是聊天 / 钱包首页 / 订单列表等任意页面（修复「任何界面都弹窗」的误触）。
        private val SUCCESS_PHRASES = listOf(
            "支付成功", "付款成功", "成功付款", "成功支付", "收款成功", "成功收款",
            "转账成功", "提现成功", "充值成功", "还款成功", "已收钱",
            "转入成功", "转出成功", "代付成功", "免密支付成功", "自动扣款成功",
            "扣款成功", "支付完成", "付款完成",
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
            // 注意：不能用 \s——Java \s 不匹配不换行空格(U+00A0)/全角空格(U+3000)，
            // 微信金额排版「¥ 0.01」常用 nbsp 防换行，用 \s 会直接失配（实测踩坑）
            "[¥￥][\\s\\u00A0\\u3000]*\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?" +
                "|\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?[\\s\\u00A0\\u3000]*元" +
                "|人民币[\\s\\u00A0\\u3000]*\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?" +
                "|[金额款][:：][\\s\\u00A0\\u3000]*[¥￥]?[\\s\\u00A0\\u3000]*\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?",
        )

        // 兜底金额（仅成功短语已通过时使用）：微信大字金额页「¥」符号可能是自绘
        // 控件、不在文本树，只暴露「0.01」纯数字。要求必须带小数点（排除尾号/
        // 年份/序号等整数），且全页仅一个此类数字才采用。
        private val STANDALONE_AMOUNT_REGEX = Regex("\\d{1,7}(?:,\\d{3})*\\.\\d{1,2}")

        // 从金额文本中取数值（去符号，兼容千分位逗号），用于去重与展示
        private val NUM_REGEX = Regex("\\d+(?:,\\d{3})*(?:\\.\\d{1,2})?")

        // 页面里的完整日期（2026-10-15 / 2026.10.15 / 2026年10月15日）。
        // 用于区分「刚发生的支付」与「历史账单详情页」：回看某笔旧账单的详情页时，
        // 页面同样含「交易成功 + 金额」，会重复弹窗——若页面日期存在且都不是今天，跳过。
        private val FULL_DATE_REGEX = Regex("\\d{4}[-./年]\\s*\\d{1,2}[-./月]\\s*\\d{1,2}")

        /** 无障碍服务是否已在系统设置中开启。
         *  匹配做宽松兜底：部分 ROM 写入 ENABLED_ACCESSIBILITY_SERVICES 的组件串
         *  与 flattenToString 不完全一致（大小写/短名），改用「包含包名 + 类名」判定，
         *  修复「明明已授权却显示未授权/感叹号」的状态误报。 */
        fun isAccessibilityEnabled(context: Context): Boolean {
            return try {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false
                val pkg = context.packageName
                val flat = Settings.Secure.getString(
                    context.contentResolver,
                    Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
                ) ?: return false
                // 多个服务以 : 分隔；宽松匹配「包名 + 服务类名同时出现」，
                // 兼容各 ROM 对组件串的书写差异（完整名 / 短名 / 大小写）
                flat.split(":").any {
                    val svc = it.trim()
                    svc.contains(pkg, ignoreCase = true) &&
                        svc.contains("AutoRecordAccessibilityService", ignoreCase = true)
                }
            } catch (_: Throwable) {
                false
            }
        }

        /** 无障碍服务是否处于「已连接」健康状态（onServiceConnected 置 true）。
         *  状态位由系统回调权威维护：onServiceConnected→true，onUnbind/onDestroy→false。
         *  掉线自检：系统设置里已关闭、或服务被回收而回调未到达时，状态位可能残留
         *  true（假绿）——此时与系统真实状态做一致性校验并修正。
         *  不以心跳新鲜度判定连接：支付事件稀疏时心跳不更新，会误判未连接。 */
        fun isAccessibilityConnected(context: Context): Boolean {
            return try {
                val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                if (!prefs.getBoolean(KEY_A11Y_CONNECTED, false)) return false
                if (!isAccessibilityEnabled(context)) {
                    markConnected(context, false)
                    try {
                        NotificationListener.log(
                            context, "$TAG 自检：系统已关闭无障碍，修正连接状态位"
                        )
                    } catch (_: Throwable) {
                    }
                    return false
                }
                true
            } catch (_: Throwable) {
                false
            }
        }

        /** 无障碍健康诊断（只读）：供设置页与自愈流程展示/决策。
         *  不写系统 Secure Settings、不绕过用户授权、不尝试强开无障碍。 */
        fun accessibilityDiagnostics(context: Context): Map<String, Any> {
            val systemEnabled = try {
                isAccessibilityEnabled(context)
            } catch (_: Throwable) {
                false
            }
            val connected = isAccessibilityConnected(context)
            val heartbeat = try {
                context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .getLong(KEY_A11Y_HEARTBEAT, 0L)
            } catch (_: Throwable) {
                0L
            }
            val idleMinutes = if (heartbeat > 0) {
                (System.currentTimeMillis() - heartbeat) / 60000L
            } else {
                -1L
            }
            val stale = systemEnabled && !connected
            return mapOf(
                "systemEnabled" to systemEnabled,
                "connected" to connected,
                "heartbeatAt" to heartbeat,
                "idleMinutes" to idleMinutes,
                "stale" to stale,
                "suggestion" to when {
                    !systemEnabled -> "未开启无障碍权限，请在系统设置中开启"
                    stale -> "无障碍已开启但服务未连接，请关闭后重新开启"
                    else -> "无障碍服务运行正常"
                },
            )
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

    // 页面捕获去重：只挡住「同一页面实例 + 相同内容」的重复采样，
    // 不再用「包名+金额」在 90 秒内一刀切，避免吞掉真实的第二笔同额支付。
    private val captureDeduper = PageCaptureDeduper()

    // 诊断日志节流：同一原因 12 秒内只记一条，避免高频事件刷屏
    private val logThrottle = java.util.concurrent.ConcurrentHashMap<String, Long>()

    /** 带节流的诊断日志：静默退出点留痕用，绝不抛异常影响主流程。 */
    private fun logThrottled(reason: String, msg: String) {
        val now = System.currentTimeMillis()
        val last = logThrottle[reason] ?: 0L
        if (now - last < 12_000L) return
        logThrottle[reason] = now
        try {
            NotificationListener.log(this, msg)
        } catch (_: Throwable) {
        }
    }

    /** 采集页面文本：活动窗口优先，无文本时扫描「同一包名的」应用窗口挑文本最丰富者。 */
    private fun collectAllWindowTexts(primary: AccessibilityNodeInfo?, pkg: String): ArrayList<String> {
        val texts = ArrayList<String>()
        if (primary != null) collectTexts(primary, texts, depth = 0, maxDepth = 22)
        if (texts.isEmpty() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            try {
                for (w in windows) {
                    if (w.type != AccessibilityWindowInfo.TYPE_APPLICATION) continue
                    val wr = w.root
                    // 只采事件包名自己的窗口：否则后台里本 App/其他 App 的带字窗口
                    // 会被误采（实测采到自己设置页文本，与微信事件交叉误配）
                    if (wr?.packageName?.toString() != pkg) {
                        wr?.recycle()
                        continue
                    }
                    val t = ArrayList<String>()
                    collectTexts(wr, t, depth = 0, maxDepth = 22)
                    if (t.size > texts.size) {
                        texts.clear()
                        texts.addAll(t)
                    }
                    wr?.recycle()
                }
            } catch (_: Throwable) {
            }
        }
        return texts
    }

    // ── 无文本补采重试 ─────────────────────────────────────────────
    // 窗口切换事件常在页面内容挂载前触发（微信支付页采样瞬间 nodes=0/root=null，
    // 深诊断已证实），静态完成页渲染完不再发内容变化事件 → 必须主动延时补采。
    private val pendingRetries = HashMap<Int, MutableList<Runnable>>()

    /** 取消某窗口所有未执行的补采任务。 */
    private fun cancelPendingRetry(winId: Int) {
        val list = pendingRetries.remove(winId) ?: return
        for (r in list) mainHandler.removeCallbacks(r)
    }

    /**
     * 无文本时按包名分级延时补采（逆向钱迹 4.5.5 对齐其节奏）：
     *   钱迹实测：alipay 160ms+450ms 两级；wechat 150/300ms 按事件类型；default 兜底。
     *   我们在其基础上追加一档慢速兜底（1500ms），任一次采到文本即走解析管线。
     */
    private fun scheduleNoTextRetry(pkg: String, winId: Int) {
        cancelPendingRetry(winId)
        val delays = when (pkg) {
            // 实测（21:51 成功采样）：微信支付页无障碍树 1.5~2s 才挂载完成，
            // 终档必须 ≥2s（钱迹 wechat 150/300ms 只覆盖快路径，慢机渲染兜不了）
            "com.tencent.mm" -> longArrayOf(150L, 300L, 1500L, 2600L)
            "com.eg.android.AlipayGphone" -> longArrayOf(160L, 450L, 1500L)
            else -> longArrayOf(300L, 1200L)
        }
        val idx = intArrayOf(0)
        val runnable = object : Runnable {
            override fun run() {
                try {
                    if (idx[0] >= delays.size) return
                    val attempt = idx[0]++
                    if (pendingRetries[winId]?.contains(this) != true) return
                    val primary = rootInActiveWindow
                    val texts = collectAllWindowTexts(primary, pkg)
                    if (texts.isNotEmpty()) {
                        pendingRetries.remove(winId)
                        val body = texts.joinToString("\n").trim()
                        if (body.isNotBlank()) {
                            processPageBody(pkg, body, System.currentTimeMillis(), winId, primary)
                        }
                        return
                    }
                    if (attempt >= delays.size - 1) {
                        val root = rootInActiveWindow
                        // 终档仍无文本：微信支付页对无障碍整树屏蔽（uiautomator 以 shell
                        // 身份实测也读不到）。不做本地 OCR——同笔支付由通知监听通道
                        // 兜底捕获（双通道机制，见 NotificationListener.arbitrateDualChannel）。
                        logThrottled(
                            "no-text-retry",
                            "$TAG 补采×${delays.size} 仍无文本（$pkg，active root=" +
                                (root?.let { "nodes=${it.childCount}" } ?: "null") +
                                "）→ 交由通知通道兜底",
                        )
                        return
                    }
                    mainHandler.postDelayed(this, delays[attempt + 1] - delays[attempt])
                } catch (_: Throwable) {
                }
            }
        }
        val list = ArrayList<Runnable>()
        list.add(runnable)
        pendingRetries[winId] = list
        mainHandler.postDelayed(runnable, delays[0])
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        val e = event ?: return
        try {
            // 总开关关闭：不处理（与通知监听共用 Flutter SharedPreferences 开关）
            if (!NotificationListener.isAutoRecordEnabled(this)) return

            val pkg = e.packageName?.toString() ?: return
            if (pkg == packageName) return            // 忽略本应用
            if (pkg !in PAY_PACKAGES) return          // 非支付类 App 直接忽略

            // 修复（识别失效回归）：不再要求 e.source 非空。
            // 窗口切换事件（TYPE_WINDOW_STATE_CHANGED）在多数 ROM 上 source 为 null，
            // 旧代码在此静默丢弃事件 → 支付完成页永远到不了解析阶段且不留日志。
            // 实际文本采集只依赖窗口节点树，source 变量本就未被使用。
            // ① 先去抖（轻量）：直接用事件自带 windowId，不碰任何节点树。
            //    抖音/支付宝内容变化事件每秒多次，若先做全窗口 DFS 再去抖（9.0.2 的回归），
            //    主线程被节点遍历占满 → 悬浮窗点击/超时全部失灵（「点确认卡死」根因）。
            val winId = e.windowId
            val now = System.currentTimeMillis()
            val last = windowDebounce[winId] ?: 0L
            if (now - last < WINDOW_DEBOUNCE_MS) return
            windowDebounce[winId] = now

            // 页面跳转信号：只有窗口状态切换才推进页面实例；内容变化事件
            // （动画/倒计时）不能当作「又发生了一笔」。
            if (e.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
                val marker = e.className?.toString().orEmpty() + "|" +
                    e.contentDescription?.toString().orEmpty() + "|" +
                    e.text.joinToString("/")
                captureDeduper.markPageTransition(pkg, winId, marker)
            }

            // ②③ 采集页面文本：活动窗口优先，全部应用窗口兜底（实现见 collectAllWindowTexts，
            //     供下方「无文本补采重试」复用）
            val primary = rootInActiveWindow
            val texts = collectAllWindowTexts(primary, pkg)

            if (texts.isEmpty()) {
                // 深诊断：dump 每个窗口的类型/归属包/子节点数/样例文本。
                // 一次微信支付即可定位「读不到」的层级：
                //   winN=0 → 系统没给我们任何窗口（白名单/权限层问题）；
                //   有窗口但 nodes=0/txt 空 → 节点被系统清空（FLAG_SECURE 层）；
                //   有文本但不含支付内容 → 完成页窗口不在这个列表里。
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                    try {
                        val sb = StringBuilder("winN=")
                        val wins = windows
                        sb.append(wins.size)
                        for (w in wins) {
                            val wr = w.root
                            val t = ArrayList<String>()
                            if (wr != null) collectTexts(wr, t, depth = 0, maxDepth = 4)
                            sb.append(" | [type=").append(w.type)
                                .append(" pkg=").append(wr?.packageName ?: "?")
                                .append(" title=").append(
                                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                                        w.title?.toString()?.take(20) ?: "-"
                                    } else "-",
                                )
                                .append(" nodes=").append(wr?.childCount ?: -1)
                                .append(" act=").append(w.isActive)
                                .append(" txt=").append(t.take(2).joinToString("/").take(40))
                                .append("]")
                            wr?.recycle()
                        }
                        logThrottled("no-text", "$TAG 无文本诊断（$pkg）：$sb")
                    } catch (_: Throwable) {
                        logThrottled("no-text", "$TAG 活动窗口无可读文本节点（$pkg）")
                    }
                } else {
                    logThrottled("no-text", "$TAG 活动窗口无可读文本节点（$pkg）")
                }
                // 关键修复：窗口切换事件常在页面内容挂载前触发（深诊断证实微信
                // 支付页采样瞬间 nodes=0/root=null），静态完成页渲染后不再发内容
                // 变化事件 → 无第二次机会。主动延时补采三次。
                scheduleNoTextRetry(pkg, winId)
                return
            }
            val body = texts.joinToString("\n").trim()
            if (body.isBlank()) return

            // 采集成功 → 取消该窗口未执行的补采，直接进入解析
            cancelPendingRetry(winId)
            processPageBody(pkg, body, now, winId, primary)
        } catch (t: Throwable) {
            // 任何异常都不让无障碍服务崩溃（崩溃会被系统解绑）
            try {
                NotificationListener.log(this, "$TAG 处理异常：" + t.javaClass.simpleName + ": " + t.message)
            } catch (_: Throwable) {
            }
        }
    }

    /**
     * 解析页面文本并触发弹窗/入账（三重闸门 → 金额 → 弹窗 → 入账）。
     * 事件路径与「无文本补采重试」共用。
     */
    private fun processPageBody(
        pkg: String,
        body: String,
        now: Long,
        winId: Int,
        primary: AccessibilityNodeInfo?,
    ) {
        try {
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

            // 一次采集快照供页面拦截和字段提取共用，避免重复遍历节点树。
            val ruleNodes = if (primary != null && PageRuleRegistry.supports(pkg))
                UiNode.flatten(primary) else emptyList()
            val matchedPage = PageRuleRegistry.match(pkg, ruleNodes)
            // 只识别、不入账的页面不能再落入文本启发式兜底。
            if (matchedPage?.rule?.produceBill == false) return

            // ── 优先走结构化规则引擎 ──────────────────────────────────
            // 钱迹的做法：先用「页面特征」确认这是哪一页，再按「标签 → 相邻节点」抠字段。
            // 这条路比整页文本启发式准得多：金额不会被其他数字干扰、方向判得准、
            // 备注也不会把订单号当商户名。命中即接管，后面的三重闸门只作兜底。
            val structured = extractWithRules(pkg, primary, now, ruleNodes)
            if (structured != null) {
                handleStructuredBill(pkg, structured, body, now, winId)
                return
            }

            // ── 三重闸门（只认「交易完成页」，拒绝任意页面误触）──

            // ① 强成功短语：页面必须含「支付成功/转账成功/提现成功…」等完整成功语义。
            //    聊天页、钱包首页、订单列表（无完成语义）在此被挡下。
            val successPhrase = SUCCESS_PHRASES.firstOrNull { body.contains(it) }
            if (successPhrase == null) {
                // 非完成页默认静默忽略（不刷日志，避免噪音）；
                // 但页面含货币金额时留一条节流日志——支付完成页若漏配成功短语，
                // 这条日志能直接看到页面原文，不再「无声失败」
                if (MONEY_REGEX.containsMatchIn(body)) {
                    logThrottled(
                        "no-phrase",
                        "$TAG 页面含金额但无成功短语，忽略（$pkg）：" +
                            body.take(80).replace("\n", " "),
                    )
                }
                return
            }

            // 历史账单详情页排除：回看某笔旧账单时页面同样含「交易成功 + 金额」，
            // 会重复弹窗。页面里的完整日期若存在且都不是今天 → 是历史页，跳过。
            // （刚发生的支付页要么日期是今天，要么只显示「今天 HH:mm」相对时间）
            val dateMatches = FULL_DATE_REGEX.findAll(body).toList()
            if (dateMatches.isNotEmpty()) {
                val now = java.util.Calendar.getInstance()
                val isToday = dateMatches.any { m ->
                    val parts = NUM_REGEX.findAll(m.value).map { it.value.toIntOrNull() ?: 0 }.toList()
                    parts.size >= 3 &&
                        parts[0] == now.get(java.util.Calendar.YEAR) &&
                        parts[1] == now.get(java.util.Calendar.MONTH) + 1 &&
                        parts[2] == now.get(java.util.Calendar.DAY_OF_MONTH)
                }
                if (!isToday) {
                    NotificationListener.log(this, "$TAG 过滤：历史账单详情页（页面日期非今日，$pkg）")
                    return
                }
            }

            // ② 列表 / 历史 / 统计页排除：账单列表里每条历史都含「支付成功」，
            //    但那是历史记录不是「当前完成页」。出现列表特征词 → 跳过。
            if (LIST_PAGE_INDICATORS.any { body.contains(it) }) {
                NotificationListener.log(this, "$TAG 过滤：账单列表/历史页（含列表特征词，$pkg）")
                return
            }

            // 聊天页排除：支付宝/微信好友聊天里的转账消息气泡也含「转账成功 ¥100」，
            // 但聊天页底部恒有「消息输入框」（EditText），转账完成页没有 → 据此区分。
            if (hasEditableTextInput(primary, 0)) {
                NotificationListener.log(this, "$TAG 过滤：聊天页含转账/支付记录气泡（检测到输入框，$pkg）")
                return
            }

            // ③ 金额：必须带货币符号（¥/元/人民币），排除纯小数（余额、价格）。
            //    成功短语闸门已挡住钱包首页/聊天页，这里只需页面含「金额」即可。
            val amountMatches = MONEY_REGEX.findAll(body).toList()

            // 兜底：微信大字金额页的「¥」符号可能是自绘控件（不在文本树），
            // 页面只暴露「0.01」纯数字。成功短语已通过的前提下，若全页只有
            // 一个「带小数点的独立数字」则采用；多于一个无法定位，维持跳过。
            val standaloneAmounts = if (amountMatches.isEmpty()) {
                STANDALONE_AMOUNT_REGEX.findAll(body).map { it.value }.toSet()
            } else {
                emptySet()
            }
            if (amountMatches.isEmpty() && standaloneAmounts.size != 1) {
                // 附页面原文前 80 字：金额明明可见却取不到时，日志直接可见原因
                NotificationListener.log(
                    this,
                    "$TAG 含「$successPhrase」但无货币金额，跳过（$pkg）：" +
                        body.take(80).replace("\n", " "),
                )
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

            val pageType = PageTypeHint.match(pkg, body) ?: successPhrase
            val amountText = amountMatches.firstOrNull()?.value ?: standaloneAmounts.first()
            val sourceLabel = SOURCE_LABELS[pkg] ?: "自动记账"
            val amountNum = NUM_REGEX.find(amountText)?.value
                ?.replace(",", "")?.toDoubleOrNull() ?: 0.0

            // 金额必须为正：抖音等页面常含「0元购/0元领取」，MONEY_REGEX 会命中「0元」
            // 造成误弹窗（实测命中 pageType=支付完成 amount=0元）。零/负金额一律跳过。
            if (amountNum <= 0.0) {
                NotificationListener.log(this, "$TAG 过滤：金额非正数（$amountText，$pkg），跳过")
                return
            }

            // ── 双通道瞬时比对（无障碍优先，通知兜底）──────────────────────
            // 与通知通道 30s 内的捕获按金额比对：一致 → 本条走无障碍结果（通知弹窗让位）；
            // 通知已裁决同额 / 不一致 → 走通知结果，本条让位。
            val decision = NotificationListener.arbitrateDualChannel("a11y", amountNum)
            var channelUid: String? = null
            var suppressOther = false
            when (decision.verdict) {
                DualVerdict.PROCEED -> channelUid = decision.uid
                DualVerdict.PROCEED_SUPPRESS -> {
                    channelUid = decision.uid
                    suppressOther = true
                    NotificationListener.log(
                        this,
                        "$TAG【双通道】比对一致（¥$amountNum）→ 走无障碍结果（通知弹窗已让位）",
                    )
                }
                DualVerdict.YIELD -> {
                    NotificationListener.log(
                        this,
                        "$TAG【双通道】不一致（通知 ¥${decision.otherAmount} ≠ 无障碍 ¥$amountNum）→ 走通知结果，本条让位",
                    )
                    return
                }
                DualVerdict.SKIP_RECORDED -> {
                    NotificationListener.log(this, "$TAG【双通道】通知通道已裁决同额 → 无障碍不重复")
                    return
                }
            }

            // 同页重复采样去重：完成页停留期间动画/倒计时会反复触发事件，
            // 1.5s 窗口去抖挡不住隔几秒的再触发。这里按「包名+金额+页面类型」
            // 只挡住同一页面实例；页面跳转后同额交易会正常进入疑似重复流程。
            // （双通道接管路径绕过：该笔此前由通知弹窗持有并已让位）
            if (!suppressOther && captureDeduper.shouldSuppressRecentAmount(pkg, amountNum, now)) {
                logThrottled("dup-amount-15s", "$TAG 过滤：15 秒内重复金额（$pkg ¥$amountNum）")
                return
            }
            if (!suppressOther && captureDeduper.shouldSuppress(pkg, amountNum, pageType, now)) {
                logThrottled(
                    "dup-page",
                    "$TAG 过滤：同页重复采样（$pkg ¥$amountNum $pageType）",
                )
                return
            }

            NotificationListener.log(
                this,
                "$TAG【无障碍】命中支付完成页：pkg=$pkg pageType=$pageType amount=$amountText 文本长度=${body.length}",
            )

            // 账单图片：Android 11+ 用无障碍 takeScreenshot 截支付完成页
            // 异步触发，不阻塞主线程；截图在用户决策前完成即写入 holder，enqueue 时读取
            val screenshotHolder = arrayOfNulls<String>(1)
            captureScreenshotAsync(screenshotHolder)

            val initialCategory = AutoRecordOverlay.guessCategory(body)
            // 疑似重复按分类隔离：餐饮 12 元 / 购物 12 元是两笔，不是重复
            val isDuplicate = NotificationListener.markRecentAndGetDuplicate(
                this, amountNum, scope = "$pkg|${initialCategory ?: "unclassified"}",
            )

            val appContext = applicationContext
            val captureTime = now
            val id = "a11y:$pkg:${amountText.hashCode()}:${winId}"

            AutoRecordOverlay.show(
                appContext, amountText, "【无障碍】$sourceLabel", isDuplicate, initialCategory,
            ) { action, category, shown, wallet ->
                NotificationListener.closeChannelCapture(channelUid)
                val skip = action == "skip" || (action == null && isDuplicate)
                if (skip) {
                    NotificationListener.log(appContext, "$TAG【无障碍】不入账（skip/重复默认跳过）：$amountText")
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
                    // 通道标识：a11y=无障碍完成页捕获 / notif=通知捕获（双通道诊断与统计用）
                    put("channel", "a11y")
                    if (action != null) put("action", action)
                    if (category != null) put("category", category)
                    if (wallet != null) put("wallet", wallet)
                    put("shown", shown)
                    // 静默记账标记：Dart 侧据此跳过「待补分类」二次弹窗
                    put(
                        "silent",
                        AutoRecordOverlay.shouldSilence(appContext, amountText, isDuplicate),
                    )
                    // 无障碍侧附加字段：页面类型（诊断）+ 截图路径（账单图片）
                    put("pageType", pageType)
                    // 截图可能仍在异步落盘中；决策时若已完成则带上路径，否则不带
                    val path = screenshotHolder[0]
                    if (path != null) put("screenshotPath", path)
                }
                NotificationListener.log(appContext, "$TAG【无障碍】入账：$amountText（无障碍通道捕获，pageType=$pageType）")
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

    // ── 结构化规则引擎 ────────────────────────────────────────────────

    /**
     * 用规则引擎识别页面并抽取账单。
     *
     * 与整页文本启发式的根本区别：这里看的是**节点结构**——
     * 「支付金额」标签的下一节点才是金额，而不是全页第一个带 ¥ 的字符串。
     */
    private fun extractWithRules(
        pkg: String,
        root: AccessibilityNodeInfo?,
        now: Long,
        snapshot: List<UiNode>,
    ): BillResult? {
        if (root == null) return null
        if (!PageRuleRegistry.supports(pkg)) return null
        return try {
            if (snapshot.isEmpty()) return null
            PageRuleRegistry.extract(pkg, snapshot, now)
        } catch (t: Throwable) {
            logThrottled("rule-error", "$TAG 规则引擎异常（$pkg）：${t.javaClass.simpleName}")
            null
        }
    }

    /**
     * 结构化结果 → 双通道仲裁 → 悬浮窗 → 入账。
     * 流程与启发式路径一致，只是字段来自规则引擎而非正则。
     */
    private fun handleStructuredBill(
        pkg: String,
        bill: BillResult,
        body: String,
        now: Long,
        winId: Int,
    ) {
        val amountNum = bill.amount
        if (amountNum <= 0.0) {
            NotificationListener.log(this, "$TAG 规则命中但金额非正（${bill.pageType}），跳过")
            return
        }

        // 聊天页排除：转账气泡也会命中结构，但聊天页恒有输入框
        if (hasEditableTextInput(rootInActiveWindow, 0)) {
            NotificationListener.log(this, "$TAG 规则命中但检测到输入框（疑似聊天页，$pkg），跳过")
            return
        }

        // 历史账单回看：页面带显式时间时，必须是「刚刚发生的交易」。
        // 只按日期判断不够——今天早上的旧账单晚上回看仍会命中。
        if (bill.timeText.isNotBlank() && bill.timeMillis > 0L) {
            val staleMillis = 10 * 60 * 1000L
            if (kotlin.math.abs(bill.timeMillis - now) > staleMillis) {
                NotificationListener.log(
                    this,
                    "$TAG 规则命中但页面时间距当前超过10分钟" +
                        "（${bill.timeText}，${bill.pageType}），跳过",
                )
                return
            }
        }

        val decision = NotificationListener.arbitrateDualChannel("a11y", amountNum)
        var channelUid: String? = null
        var suppressOther = false
        when (decision.verdict) {
            DualVerdict.PROCEED -> channelUid = decision.uid
            DualVerdict.PROCEED_SUPPRESS -> {
                channelUid = decision.uid
                suppressOther = true
            }
            DualVerdict.YIELD -> {
                NotificationListener.log(
                    this,
                    "$TAG【双通道】规则结果 ¥$amountNum ≠ 通知 ¥${decision.otherAmount} → 让位通知",
                )
                return
            }
            DualVerdict.SKIP_RECORDED -> {
                NotificationListener.log(this, "$TAG【双通道】通知已裁决同额 → 规则结果不重复")
                return
            }
        }

        // 结构化路径同样只抑制同一页面实例的重复采样；
        // 页面跳转后的同额交易进入疑似重复判定，由用户确认而不是直接丢弃。
        val pageSignature = bill.pageType + "|" +
            if (bill.timeText.isNotBlank()) bill.timeText else amountNum.toString()
        if (!suppressOther && captureDeduper.shouldSuppressRecentAmount(pkg, amountNum, now)) {
            logThrottled("dup-amount-15s", "$TAG 过滤：15 秒内重复金额（$pkg ¥$amountNum）")
            return
        }
        if (!suppressOther &&
            captureDeduper.shouldSuppress(pkg, amountNum, pageSignature, now)
        ) {
            logThrottled(
                "dup-page",
                "$TAG 过滤：结构化页面重复采样（$pkg ¥$amountNum ${bill.pageType}）",
            )
            return
        }

        val sourceLabel = SOURCE_LABELS[pkg] ?: "自动记账"
        // 备注优先用规则抠到的商户名/备注，其次退回页面文本推断
        val remarkText = when {
            bill.remark.isNotBlank() -> bill.remark
            bill.merchant.isNotBlank() -> bill.merchant
            else -> ""
        }

        NotificationListener.log(
            this,
            "$TAG【规则】命中 pageType=${bill.pageType} amount=${bill.amount} " +
                "type=${bill.type} remark=$remarkText time=${bill.timeText}",
        )

        val screenshotHolder = arrayOfNulls<String>(1)
        captureScreenshotAsync(screenshotHolder)
        // 分类预选用整页文本：既有「支付成功/转账」等方向词，也有商户名；
        // 只看备注会丢掉方向词，转账类还会被判成「无分类」。
        val initialCategory = AutoRecordOverlay.guessCategory(body)
        // 疑似重复按分类隔离；转出/转入详情即使没有预选分类，也不和普通支出互相误判
        val isDuplicate = NotificationListener.markRecentAndGetDuplicate(
            this, amountNum,
            scope = "$pkg|${initialCategory ?: "type:${bill.type}"}",
        )
        val amountText = "¥" + String.format(java.util.Locale.US, "%.2f", amountNum)

        val appContext = applicationContext
        val captureTime = if (bill.timeMillis > 0L) bill.timeMillis else now
        val id = "a11y:$pkg:${bill.pageType}:${bill.amount}:$winId:$captureTime"

        AutoRecordOverlay.show(
            appContext, amountText, "【无障碍】$sourceLabel", isDuplicate, initialCategory,
        ) { action, category, shown, wallet ->
            NotificationListener.closeChannelCapture(channelUid)
            val skip = action == "skip" || (action == null && isDuplicate)
            if (skip) {
                NotificationListener.log(appContext, "$TAG【规则】不入账（skip/重复）：$amountText")
                return@show
            }
            val item = JSONObject().apply {
                put("id", id)
                put("package", pkg)
                put("title", sourceLabel)
                put("text", body.take(600))
                put("time", captureTime)
                put("channel", "a11y")
                if (action != null) put("action", action)
                if (category != null) put("category", category)
                if (wallet != null) put("wallet", wallet)
                put("shown", shown)
                put(
                    "silent",
                    AutoRecordOverlay.shouldSilence(appContext, amountText, isDuplicate),
                )
                put("pageType", bill.pageType)
                // 结构化字段：Dart 侧优先用它们，不必再从文本里猜
                put("ruleAmount", bill.amount)
                put("ruleType", bill.type)
                if (remarkText.isNotBlank()) put("ruleRemark", remarkText)
                if (bill.merchant.isNotBlank()) put("ruleMerchant", bill.merchant)
                if (bill.firstAsset.isNotBlank()) put("ruleOutAsset", bill.firstAsset)
                if (bill.secondAsset.isNotBlank()) put("ruleInAsset", bill.secondAsset)
                if (bill.feeAmount != 0.0) put("ruleFee", bill.feeAmount)
                bill.timeMillis.takeIf { it > 0L }?.let { put("ruleTime", it) }
                if (bill.isSuccessPage) put("ruleSuccessPage", true)
                val path = screenshotHolder[0]
                if (path != null) put("screenshotPath", path)
            }
            NotificationListener.log(
                appContext,
                "$TAG【规则】入账：$amountText（pageType=${bill.pageType}）",
            )
            NotificationListener.enqueue(appContext, item)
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
