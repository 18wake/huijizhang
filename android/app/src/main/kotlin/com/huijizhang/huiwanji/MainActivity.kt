package com.huijizhang.huiwanji

import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.huijizhang.huiwanji/auto_record"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // 取出并清空待处理通知（JSON 数组字符串）
                    "getPending" -> result.success(NotificationListener.drainQueue(this))
                    // 直接丢弃待处理通知
                    "clearPending" -> {
                        NotificationListener.clearQueue(this)
                        result.success(true)
                    }
                    // 通知读取权限是否已授予
                    "isListenerEnabled" -> result.success(isNotificationListenerEnabled())
                    // 跳转系统「通知读取权限」设置页
                    "openListenerSettings" -> {
                        startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun isNotificationListenerEnabled(): Boolean {
        val component = ComponentName(this, NotificationListener::class.java)
        val flat = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        return flat.contains(component.flattenToString())
    }
}
