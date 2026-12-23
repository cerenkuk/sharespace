package com.sharespace.sharespace_mobile

import io.flutter.embedding.android.FlutterActivity
import android.content.Intent
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var deviceChannel: MethodChannel? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        deviceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sharespace/device")
        deviceChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "documentsDirectory" -> result.success(filesDir.absolutePath)
                "initialLink" -> result.success(intent?.dataString)
                "shareListing" -> {
                    val title = call.argument<String>("title") ?: "ShareSpace"
                    val url = call.argument<String>("url")
                    if (url == null) result.error("missing_url", "İlan bağlantısı bulunamadı", null)
                    else {
                        val shareIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, "$title\n$url")
                            putExtra(Intent.EXTRA_TITLE, title)
                        }
                        startActivity(Intent.createChooser(shareIntent, "İlanı paylaş"))
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.dataString?.let { deviceChannel?.invokeMethod("openListing", it) }
    }
}
