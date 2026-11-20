package com.taskspace.taskspace

import android.net.Uri
import android.webkit.CookieManager
import android.webkit.WebStorage
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "taskspace/brightspace_session")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "readCookies" -> {
                        val origin = call.argument<String>("origin")
                        val uri = origin?.let { Uri.parse(it) }
                        if (uri == null || uri.scheme != "https" || uri.host.isNullOrBlank() ||
                            uri.userInfo != null || (uri.port != -1 && uri.port != 443)) {
                            result.error("invalid_origin", "An HTTPS origin is required.", null)
                        } else {
                            val allowed = setOf("d2lSessionVal", "d2lSecureSessionVal")
                            val cookies = CookieManager.getInstance()
                                .getCookie("https://${uri.host}/d2l/")
                                .orEmpty().split(';').mapNotNull { part ->
                                    val pair = part.trim().split('=', limit = 2)
                                    if (pair.size == 2 && pair[0] in allowed && pair[1].isNotBlank())
                                        pair[0] to pair[1] else null
                                }.toMap()
                            result.success(cookies)
                        }
                    }
                    "clear" -> {
                        WebStorage.getInstance().deleteAllData()
                        CookieManager.getInstance().removeAllCookies {
                            CookieManager.getInstance().flush()
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
