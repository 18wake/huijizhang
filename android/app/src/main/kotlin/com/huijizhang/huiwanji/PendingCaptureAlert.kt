package com.huijizhang.huiwanji

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject

/** 悬浮窗无法显示时，立即提示用户处理仍留在队列中的交易。 */
internal object PendingCaptureAlert {
    private const val CHANNEL_ID = "capture_review"

    fun show(context: Context, item: JSONObject) {
        try {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && manager.getNotificationChannel(CHANNEL_ID) == null) {
                manager.createNotificationChannel(NotificationChannel(
                    CHANNEL_ID, "待确认支付", NotificationManager.IMPORTANCE_HIGH,
                ).apply { description = "支付后悬浮窗无法显示时提醒确认账单" })
            }
            val id = item.optString("captureId").hashCode()
            val open = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pending = PendingIntent.getActivity(context, id, open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_ID)
            } else {
                Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
            }
            manager.notify(id, builder
                .setSmallIcon(R.mipmap.ic_stat_huijizhang)
                .setContentTitle("有一笔支付待确认")
                .setContentText("${item.optString("title")} · 请确认是否记账")
                .setContentIntent(pending)
                .setAutoCancel(true)
                .setCategory(Notification.CATEGORY_REMINDER)
                .build())
        } catch (error: Throwable) {
            NotificationListener.log(context, "待确认支付提醒失败：${error.javaClass.simpleName}")
        }
    }

    fun dismiss(context: Context, id: String) {
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .cancel(id.hashCode())
    }
}
