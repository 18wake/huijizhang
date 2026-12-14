package com.huijizhang.huiwanji

import android.content.Context
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

internal object ReceiptOcr {
    private val worker = Executors.newSingleThreadExecutor()

    fun read(context: Context, path: String?, result: MethodChannel.Result) {
        val app = context.applicationContext
        worker.execute {
            try {
                val file = File(requireNotNull(path)).canonicalFile
                require(file.isFile && file.startsWith(app.applicationInfo.dataDir))
                val image = InputImage.fromFilePath(app, Uri.fromFile(file))
                val reader = TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build())
                try {
                    reader.process(image).addOnCompleteListener { task ->
                        reader.close()
                        result.success(if (task.isSuccessful) task.result.text else null)
                    }
                } catch (e: Exception) {
                    reader.close()
                    throw e
                }
            } catch (_: Exception) {
                result.success(null)
            }
        }
    }
}
