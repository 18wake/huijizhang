package com.huijizhang.huiwanji

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** App 界面不在运行时，用独立 Flutter 引擎把已确认交易写入同一数据库。 */
internal object BackgroundCaptureRuntime {
    private val handler = Handler(Looper.getMainLooper())
    private const val CHANNEL = "com.huijizhang.huiwanji/auto_record"
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var ready = false
    private var processing = false
    private var pending = false
    private var appContext: Context? = null

    fun request(context: Context) {
        handler.post {
            appContext = context.applicationContext
            pending = true
            if (engine == null) start(context.applicationContext)
            else dispatch()
        }
    }

    private fun start(app: Context) {
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(app)
            loader.ensureInitializationComplete(app, null)
            val created = FlutterEngine(app)
            engine = created
            ready = false
            channel = MethodChannel(created.dartExecutor.binaryMessenger, CHANNEL).also { bridge ->
                bridge.setMethodCallHandler { call, result -> handle(app, call, result) }
            }
            created.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "autoRecordBackgroundMain")
            )
            NotificationListener.log(app, "后台入账：Dart 引擎启动")
        } catch (error: Throwable) {
            NotificationListener.log(app, "后台入账：启动失败 ${error.javaClass.simpleName}")
            stop()
        }
    }

    private fun handle(app: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "backgroundReady" -> {
                ready = true
                result.success(null)
                dispatch()
            }
            "getPending" -> result.success(NotificationListener.drainQueue(app))
            "ackCapture" -> {
                val id = call.argument<String>("captureId").orEmpty()
                val itemId = call.argument<String>("id").orEmpty()
                val attempt = call.argument<String>("attempt").orEmpty()
                val outcome = call.argument<String>("outcome").orEmpty()
                if (id.isNotBlank()) CapturePipeline.acknowledge(app, id, attempt, outcome)
                else if (outcome != "retry") NotificationListener.acknowledgeQueue(app, itemId)
                result.success(null)
            }
            "logEvent" -> {
                NotificationListener.log(app, "[Dart 后台] ${call.argument<String>("msg").orEmpty()}")
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun dispatch() {
        if (!ready || processing || !pending) return
        val app = appContext ?: return
        val bridge = channel ?: return
        pending = false
        processing = true
        bridge.invokeMethod("processPending", null, object : MethodChannel.Result {
            override fun success(value: Any?) {
                NotificationListener.log(app, "后台入账：处理完成 $value 笔")
                finish()
            }
            override fun error(code: String, message: String?, details: Any?) {
                NotificationListener.log(app, "后台入账：处理失败 $code ${message.orEmpty()}")
                finish()
            }
            override fun notImplemented() {
                NotificationListener.log(app, "后台入账：入口未注册")
                finish()
            }
        })
    }

    private fun finish() {
        processing = false
        if (pending) dispatch()
        else handler.postDelayed({ if (!processing && !pending) stop() }, 500L)
    }

    private fun stop() {
        channel?.setMethodCallHandler(null)
        channel = null
        engine?.destroy()
        engine = null
        ready = false
        processing = false
    }
}
