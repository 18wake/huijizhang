package com.huijizhang.huiwanji

import android.content.Context
import org.json.JSONObject

/** Android 粗筛使用的通知规则，与 Flutter 读取同一份随包资源。 */
internal data class NotificationFilterRules(
    val adKeywords: List<String>,
    val pendingKeywords: List<String>,
    val paymentDoneKeywords: List<String>,
)

internal object NotificationFilterRulesStore {
    private const val ASSET_PATH = "flutter_assets/assets/rules/notification_filters.json"

    @Volatile
    private var cached: NotificationFilterRules? = null

    fun load(context: Context): NotificationFilterRules {
        cached?.let { return it }
        return synchronized(this) {
            cached ?: run {
                val rules = try {
                    val raw = context.assets.open(ASSET_PATH).bufferedReader().use { it.readText() }
                    decode(raw)
                } catch (error: Throwable) {
                    NotificationListener.log(
                        context,
                        "通知过滤规则加载失败：${error.javaClass.simpleName}",
                    )
                    throw error
                }
                cached = rules
                rules
            }
        }
    }

    internal fun decode(raw: String): NotificationFilterRules {
        val root = JSONObject(raw)
        return NotificationFilterRules(
            adKeywords = readKeywords(root, "adKeywords"),
            pendingKeywords = readKeywords(root, "pendingKeywords"),
            paymentDoneKeywords = readKeywords(root, "paymentDoneKeywords"),
        )
    }

    private fun readKeywords(root: JSONObject, key: String): List<String> {
        val values = root.getJSONArray(key)
        val result = linkedSetOf<String>()
        for (index in 0 until values.length()) {
            val value = values.optString(index).trim()
            if (value.isNotEmpty()) result.add(value)
        }
        require(result.isNotEmpty()) { "通知过滤规则 $key 不能为空" }
        return result.toList()
    }
}
