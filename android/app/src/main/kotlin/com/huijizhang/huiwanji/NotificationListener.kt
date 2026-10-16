package com.huijizhang.huiwanji

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

/**
 * 通知监听服务：捕获支付类通知，暂存到本机 SharedPreferences 队列，
 * 交由 Flutter 侧解析入账。解析规则只存在于 Dart 端，便于统一维护与测试；
 * 本服务只做粗筛（支付类 App / 含金额与支付关键词），不解析不落库。
 */
class NotificationListener : NotificationListenerService() {

    companion object {
        private const val PREFS_NAME = "auto_record_queue"
        private const val KEY_PENDING = "pending"
        private const val MAX_PENDING = 100

        // 常见支付类 App 包名
        private val PAY_PACKAGES = setOf(
            "com.tencent.mm",              // 微信
            "com.eg.android.AlipayGphone", // 支付宝
            "com.tencent.mobileqq",        // QQ 钱包
            "com.unionpay",                // 云闪付
        )

        // 金额特征：¥30.00 / ￥30 / 30.00元 / 人民币30元
        private val MONEY_REGEX =
            Regex("[¥￥]\\s*\\d+(?:\\.\\d{1,2})?|\\d+(?:\\.\\d{1,2})?\\s*元|人民币\\s*\\d+(?:\\.\\d{1,2})?")

        // 支付语义关键词
        private val PAY_KEYWORDS = listOf(
            "支付", "付款", "收款", "转账", "收入", "支出", "到账", "消费",
            "退款", "红包", "充值", "缴费", "提现", "扣款",
        )

        /** 取出并清空待处理通知，返回 JSON 数组字符串。 */
        fun drainQueue(context: Context): String {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_PENDING, "[]") ?: "[]"
            prefs.edit().remove(KEY_PENDING).apply()
            return raw
        }

        /** 直接丢弃待处理通知。 */
        fun clearQueue(context: Context) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit().remove(KEY_PENDING).apply()
        }

        /** 入队（同一通知去重，超上限丢最旧）。 */
        private fun enqueue(context: Context, item: JSONObject) {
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
            prefs.edit().putString(KEY_PENDING, arr.toString()).apply()
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val posted = sbn ?: return
        try {
            val pkg = posted.packageName ?: return
            // 忽略本应用自身的通知，避免自触发
            if (pkg == packageName) return

            val notification = posted.notification ?: return
            val flags = notification.flags
            // 忽略常驻/进行中与分组摘要通知
            if (flags and Notification.FLAG_ONGOING_EVENT != 0) return
            if (flags and Notification.FLAG_GROUP_SUMMARY != 0) return

            val extras = notification.extras ?: return
            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
            val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString() ?: ""
            val body = "$title\n$text"
            if (body.isBlank()) return

            // 粗筛：支付类 App 的通知直接收；其他来源要求「金额 + 支付关键词」同时命中
            val fromPayPackage = pkg in PAY_PACKAGES
            val looksLikePayment = MONEY_REGEX.containsMatchIn(body) &&
                PAY_KEYWORDS.any { body.contains(it) }
            if (!fromPayPackage && !looksLikePayment) return

            val item = JSONObject().apply {
                put("id", "${posted.key}@${posted.postTime}")
                put("package", pkg)
                put("title", title)
                put("text", text)
                put("time", posted.postTime)
            }
            enqueue(applicationContext, item)
        } catch (_: Exception) {
            // 监听服务任何异常都不影响系统通知本身
        }
    }
}
