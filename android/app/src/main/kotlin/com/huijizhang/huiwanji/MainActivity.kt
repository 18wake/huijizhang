package com.huijizhang.huiwanji

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.service.notification.NotificationListenerService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.huijizhang.huiwanji/auto_record"

    companion object {
        /** 供 NotificationListener 反向调用（实时入账通知）；引擎销毁后置空。 */
        var channel: MethodChannel? = null

        /** 常驻通知的运行时权限只自动询问一次，避免每次打开都打扰用户。 */
        private const val PREFS_NAME = "auto_record_queue"
        private const val KEY_NOTIF_ASKED = "notif_permission_asked"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val methodChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel = methodChannel
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                // 取出并清空待处理通知（JSON 数组字符串）
                "getPending" -> result.success(NotificationListener.drainQueue(this))
                // 直接丢弃待处理通知
                "clearPending" -> {
                    NotificationListener.clearQueue(this)
                    result.success(true)
                }
                // 通知读取权限是否已授予
                "isListenerEnabled" -> result.success(NotificationListener.isListenerEnabled(this))
                // 监听服务是否处于「最近连接过」的健康状态（0.5.1 自检用）
                "isServiceConnected" -> result.success(NotificationListener.isServiceConnected(this))
                // 诊断日志（0.5.2）：Dart 侧事件也写进同一份日志，方便全链路排查
                "logEvent" -> {
                    val msg = call.argument<String>("msg") ?: ""
                    NotificationListener.log(this, "[Dart] $msg")
                    result.success(true)
                }
                "getDiagLog" -> result.success(NotificationListener.getDiagLog(this))
                "clearDiagLog" -> {
                    NotificationListener.clearDiagLog(this)
                    result.success(true)
                }
                // 请求系统重新绑定监听服务（覆盖安装 / 系统回收后失联时自愈）
                "rebindListener" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            NotificationListenerService.requestRebind(
                                ComponentName(this, NotificationListener::class.java),
                            )
                        }
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                // 跳转系统「通知读取权限」设置页
                "openListenerSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(true)
                }
                // 请求常驻通知的运行时权限（Android 13+ POST_NOTIFICATIONS）
                "requestNotifPermission" -> {
                    requestNotifPermission()
                    result.success(true)
                }
                // 悬浮窗权限（弹窗选分类 / 重复确认需要）
                "isOverlayEnabled" -> result.success(Settings.canDrawOverlays(this))
                "openOverlaySettings" -> {
                    val intent = Intent(
                        Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        Uri.parse("package:$packageName"),
                    )
                    startActivity(intent)
                    result.success(true)
                }
                // 弹出悬浮窗，等用户选择后回传 {action, category}
                "showOverlay" -> {
                    val amountText = call.argument<String>("amountText") ?: ""
                    val subtitle = call.argument<String>("subtitle") ?: ""
                    val isDuplicate = call.argument<Boolean>("isDuplicate") ?: false
                    AutoRecordOverlay.show(this, amountText, subtitle, isDuplicate) { action, category ->
                        val map = HashMap<String, Any?>()
                        map["action"] = action
                        map["category"] = category
                        try {
                            result.success(map)
                        } catch (_: Throwable) {
                            // 结果已消费（如引擎销毁），忽略
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onStart() {
        super.onStart()
        // 0.5.1 自愈：覆盖安装后监听服务可能未重绑、常驻通知被系统清掉，
        // 每次打开 App 自检并修复（重绑 + 补发常驻通知）。
        NotificationListener.selfHeal(this)
        maybeAskNotifPermission()
    }

    override fun onDestroy() {
        if (channel != null) {
            channel = null
        }
        super.onDestroy()
    }

    /** Android 13+ 需要 POST_NOTIFICATIONS 才能展示常驻通知；只自动询问一次。 */
    private fun maybeAskNotifPermission() {
        try {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
            if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
            ) {
                return
            }
            val asked = getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
                .getBoolean(KEY_NOTIF_ASKED, false)
            if (asked) return
            getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
                .edit().putBoolean(KEY_NOTIF_ASKED, true).apply()
            requestNotifPermission()
        } catch (_: Throwable) {
        }
    }

    private fun requestNotifPermission() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                requestPermissions(
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4101
                )
            }
        } catch (_: Throwable) {
        }
    }
}
