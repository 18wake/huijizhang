package com.huijizhang.huiwanji

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.provider.Settings
import android.service.notification.NotificationListenerService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.huijizhang.huiwanji/auto_record"

    /** CSV 文件选择器挂起的结果（选择完成后回传 {name, bytes}）。 */
    private var pendingCsvResult: MethodChannel.Result? = null

    /** 图片选择器挂起的结果（选择完成后回传 [{name, bytes}, ...]）。 */
    private var pendingImagesResult: MethodChannel.Result? = null

    companion object {
        /** 供 NotificationListener 反向调用（实时入账通知）；引擎销毁后置空。 */
        var channel: MethodChannel? = null

    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val methodChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel = methodChannel
        CapturePipeline.recover(this)
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "receiptOcr" -> ReceiptOcr.read(applicationContext, call.argument<String>("path"), result)
                "pendingReceiptImage" -> CapturePipeline.pendingImage(call.argument<String>("attempt").orEmpty()) { result.success(it) }
                "openUrl" -> {
                    try {
                        val url = call.arguments as? String
                            ?: throw IllegalArgumentException("URL is missing")
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("open_url_failed", e.message, null)
                    }
                }
            "syncCategoryIcons" -> {
                // Dart 栅格化的分类图标 PNG（base64），悬浮窗从 filesDir/cat_icons/ 渲染
                try {
                    val json = call.argument<String>("json") ?: "{}"
                    val dir = java.io.File(filesDir, "cat_icons")
                    if (!dir.exists()) dir.mkdirs()
                    val obj = org.json.JSONObject(json)
                    for (name in obj.keys()) {
                        val safe = name.replace(Regex("[^A-Za-z0-9_-]"), "_")
                        val bytes = android.util.Base64.decode(
                            obj.getString(name),
                            android.util.Base64.DEFAULT,
                        )
                        java.io.File(dir, safe + ".png").writeBytes(bytes)
                    }
                    // 合并写入不整目录清理（单次可能只同步 1 个图标）；上限 200 防膨胀
                    val files = dir.listFiles() ?: emptyArray()
                    if (files.size > 200) {
                        files.sortedBy { it.lastModified() }
                            .take(files.size - 200)
                            .forEach { it.delete() }
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("io", e.message, null)
                }
            }
                // 取出并清空待处理通知（JSON 数组字符串）
                "getPending" -> result.success(NotificationListener.drainQueue(this))
                // 直接丢弃待处理通知
                "clearPending" -> {
                    NotificationListener.clearQueue(this)
                    CapturePipeline.clear(this)
                    result.success(true)
                }
                "ackCapture" -> {
                    val id = call.argument<String>("captureId") ?: ""
                    val itemId = call.argument<String>("id") ?: ""
                    val attempt = call.argument<String>("attempt") ?: ""
                    val outcome = call.argument<String>("outcome") ?: ""
                    if (id.isNotBlank()) CapturePipeline.acknowledge(this, id, attempt, outcome)
                    else if (outcome != "retry") NotificationListener.acknowledgeQueue(this, itemId)
                    result.success(null)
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
                // ───────────── 无障碍自动记账（与通知监听互补）─────────────
                // 无障碍服务是否已在系统设置中开启
                "isAccessibilityEnabled" ->
                    result.success(AutoRecordAccessibilityService.isAccessibilityEnabled(this))
                // 无障碍服务是否处于已连接健康状态
                "isAccessibilityConnected" ->
                    result.success(AutoRecordAccessibilityService.isAccessibilityConnected(this))
                // 无障碍健康诊断（掉线自检结果，只读）
                "getAccessibilityDiagnostics" ->
                    result.success(AutoRecordAccessibilityService.accessibilityDiagnostics(this))
                // 跳转系统「无障碍」设置页（用户手动开启「汇记账无障碍自动记账」）
                "openAccessibilitySettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                // 请求常驻通知的运行时权限（Android 13+ POST_NOTIFICATIONS）
                "requestNotifPermission" -> {
                    requestNotifPermission()
                    result.success(true)
                }
                "isNotificationDisplayEnabled" -> {
                    val manager = getSystemService(android.content.Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
                    result.success(if (Build.VERSION.SDK_INT >= 24) manager.areNotificationsEnabled() else true)
                }
                "openNotificationSettings" -> {
                    try {
                        val intent = if (Build.VERSION.SDK_INT >= 26) {
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        } else {
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                        }
                        startActivity(intent)
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("notification_settings_failed", error.message, null)
                    }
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
                // 自定义分类镜像：Dart 侧写入 filesDir/custom_categories.json，悬浮窗分类网格读取
                "getOverlayCustomCategories" ->
                    result.success(AutoRecordOverlay.pendingCustomCategories(this).sorted())
                "syncCustomCategories" -> {
                    val json = call.argument<String>("json") ?: "[]"
                    try {
                        java.io.File(filesDir, "custom_categories.json").writeText(json)
                        val imported = call.argument<List<String>>("importedKeys").orEmpty()
                        AutoRecordOverlay.acknowledgeCustomCategories(this, imported)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("io", e.message, null)
                    }
                }
                // 钱包清单镜像：Dart 侧写入 filesDir/wallets.json，悬浮窗弹出时读取选项
                "syncWallets" -> {
                    val json = call.argument<String>("json") ?: "[]"
                    try {
                        java.io.File(filesDir, "wallets.json").writeText(json)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("io", e.message, null)
                    }
                }
                // 后台驻留辅助：电池无限制 / 自启动（MIUI 保活，引导页检查用）
                "isIgnoringBatteryOptimizations" -> {
                    val pm = getSystemService(android.content.Context.POWER_SERVICE) as android.os.PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(packageName))
                }
                "requestIgnoreBatteryOptimizations" -> {
                    val ok = try {
                        startActivity(
                            Intent(
                                // ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATION（API 23+，常量未进公开 SDK，用字面量）
                                "android.settings.REQUEST_IGNORE_BATTERY_OPTIMIZATION",
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                        true
                    } catch (_: Throwable) {
                        try {
                            startActivity(
                                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                            )
                            true
                        } catch (_: Throwable) {
                            false
                        }
                    }
                    result.success(ok)
                }
                "openAutoStartSettings" -> {
                    val pkg = packageName
                    val ok = listOf(
                        Intent("miui.intent.action.OP_AUTO_START").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        Intent("miui.intent.action.APP_PERM_EDITOR")
                            .putExtra("extra_pkgname", pkg)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + pkg))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    ).any { intent ->
                        try {
                            startActivity(intent)
                            true
                        } catch (_: Throwable) {
                            false
                        }
                    }
                    result.success(ok)
                }
                // 备份目录 /huiji（内部存储根目录）：所有文件访问权限检查与授权入口
                "isExternalStorageManager" -> {
                    val granted = if (android.os.Build.VERSION.SDK_INT >= 30) {
                        android.os.Environment.isExternalStorageManager()
                    } else {
                        checkSelfPermission(android.Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                            android.content.pm.PackageManager.PERMISSION_GRANTED
                    }
                    result.success(granted)
                }
                "openAllFilesAccessSettings" -> {
                    val ok = try {
                        startActivity(
                            Intent(
                                "android.settings.MANAGE_APP_ALL_FILES_ACCESS_PERMISSION",
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                        )
                        true
                    } catch (_: Throwable) {
                        try {
                            startActivity(
                                Intent("android.settings.MANAGE_ALL_FILES_ACCESS_PERMISSION")
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                            )
                            true
                        } catch (_: Throwable) {
                            try {
                                startActivity(
                                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                                )
                                true
                            } catch (_: Throwable) {
                                false
                            }
                        }
                    }
                    result.success(ok)
                }
                // 弹出悬浮窗，等用户选择后回传 {action, category}
                "showOverlay" -> {
                    val amountText = call.argument<String>("amountText") ?: ""
                    val subtitle = call.argument<String>("subtitle") ?: ""
                    val isDuplicate = call.argument<Boolean>("isDuplicate") ?: false
                    AutoRecordOverlay.show(this, amountText, subtitle, isDuplicate) { action, category, shown, wallet ->
                        val map = HashMap<String, Any?>()
                        map["action"] = action
                        map["category"] = category
                        map["wallet"] = wallet
                        map["shown"] = shown
                        try {
                            result.success(map)
                        } catch (_: Throwable) {
                            // 结果已消费（如引擎销毁），忽略
                        }
                    }
                }
                // 打开系统文件选择器挑一个 CSV，回传 {name, bytes}（bytes 为原始字节，
                // 编码交给 Dart 判断，UTF-8 失败再走 decodeGbk）
                "pickCsvFile" -> {
                    if (pendingCsvResult != null) {
                        result.error("busy", "文件选择器已打开", null)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(
                                    Intent.EXTRA_MIME_TYPES,
                                    arrayOf(
                                        "text/csv",
                                        "text/comma-separated-values",
                                        "application/vnd.ms-excel",
                                        "text/plain",
                                    ),
                                )
                            }
                            pendingCsvResult = result
                            startActivityForResult(intent, 4201)
                        } catch (e: Throwable) {
                            pendingCsvResult = null
                            result.error("picker", e.message, null)
                        }
                    }
                }
                // 选择一张或多张图片（存钱计划附件），回传 [{name, bytes}, ...]
                "pickImageFiles" -> {
                    if (pendingImagesResult != null) {
                        result.error("busy", "图片选择器已打开", null)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "image/*"
                                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, call.argument<Boolean>("single") != true)
                                putExtra(
                                    Intent.EXTRA_MIME_TYPES,
                                    arrayOf(
                                        "image/png",
                                        "image/jpeg",
                                        "image/webp",
                                        "image/gif",
                                    ),
                                )
                            }
                            pendingImagesResult = result
                            startActivityForResult(
                                Intent.createChooser(intent, "选择图片"),
                                4202,
                            )
                        } catch (e: Throwable) {
                            pendingImagesResult = null
                            result.error("picker", e.message, null)
                        }
                    }
                }
                // GBK / GB18030 字节流 → 字符串（微信读书、随手记等导出常见编码）
                "decodeGbk" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null) {
                        result.error("args", "缺少 bytes", null)
                    } else {
                        try {
                            result.success(
                                String(bytes, java.nio.charset.Charset.forName("GB18030")),
                            )
                        } catch (_: Throwable) {
                            try {
                                result.success(
                                    String(bytes, java.nio.charset.Charset.forName("GBK")),
                                )
                            } catch (e: Throwable) {
                                result.error("decode", e.message, null)
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == 4201) {
            val pending = pendingCsvResult
            pendingCsvResult = null
            if (pending == null) {
                super.onActivityResult(requestCode, resultCode, data)
                return
            }
            if (resultCode != RESULT_OK || data?.data == null) {
                // 用户取消：回 null，Dart 静默返回
                pending.success(null)
                return
            }
            try {
                val uri = data.data!!
                val name = queryDisplayName(uri) ?: "import.csv"
                val bytes = contentResolver.openInputStream(uri)!!.use { it.readBytes() }
                val map = HashMap<String, Any?>()
                map["name"] = name
                map["bytes"] = bytes
                pending.success(map)
            } catch (e: Throwable) {
                pending.error("read", e.message, null)
            }
            return
        }
        if (requestCode == 4202) {
            val pending = pendingImagesResult
            pendingImagesResult = null
            if (pending == null) {
                super.onActivityResult(requestCode, resultCode, data)
                return
            }
            if (resultCode != RESULT_OK || data == null) {
                // 用户取消：回 null，Dart 静默返回
                pending.success(null)
                return
            }
            try {
                val items = ArrayList<HashMap<String, Any?>>()
                val clip = data.clipData
                if (clip != null) {
                    for (i in 0 until clip.itemCount) {
                        readImageInto(items, clip.getItemAt(i).uri)
                    }
                } else if (data.data != null) {
                    readImageInto(items, data.data!!)
                }
                pending.success(items)
            } catch (e: Throwable) {
                pending.error("read", e.message, null)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    /** 读取一张图片为 {name, bytes} 加入列表。 */
    private fun readImageInto(
        items: ArrayList<HashMap<String, Any?>>,
        uri: Uri,
    ) {
        val name = queryDisplayName(uri) ?: "image.bin"
        val bytes = contentResolver.openInputStream(uri)!!.use { it.readBytes() }
        val map = HashMap<String, Any?>()
        map["name"] = name
        map["bytes"] = bytes
        items.add(map)
    }

    private fun queryDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(uri, null, null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) c.getString(idx) else null
                } else {
                    null
                }
            }
        } catch (_: Throwable) {
            null
        }
    }

    override fun onStart() {
        super.onStart()
        // 0.5.1 自愈：覆盖安装后监听服务可能未重绑、常驻通知被系统清掉，
        // 每次打开 App 自检并修复（重绑 + 补发常驻通知）。
        NotificationListener.selfHeal(this)
        // 通知权限由引导页或具体功能解释用途后，再由用户主动开启。
    }

    override fun onDestroy() {
        if (channel != null) {
            channel = null
        }
        super.onDestroy()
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
