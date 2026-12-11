package com.meinarus.taskspace

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.webkit.CookieManager
import android.webkit.WebStorage
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    private var pendingExportResult: MethodChannel.Result? = null
    private var pendingExportContent: String? = null
    private var pendingImportResult: MethodChannel.Result? = null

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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "taskspace/backup")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "exportJson" -> {
                        if (pendingExportResult != null || pendingImportResult != null) {
                            result.error("busy", "A file picker operation is already in progress.", null)
                            return@setMethodCallHandler
                        }
                        val fileName = call.argument<String>("fileName") ?: "taskspace-backup.json"
                        val content = call.argument<String>("content")
                        if (content == null) {
                            result.error("invalid_args", "Backup content is missing.", null)
                            return@setMethodCallHandler
                        }
                        pendingExportResult = result
                        pendingExportContent = content
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/json"
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        try {
                            startActivityForResult(intent, REQUEST_EXPORT_BACKUP)
                        } catch (error: Exception) {
                            pendingExportResult = null
                            pendingExportContent = null
                            result.error(
                                "picker_unavailable",
                                error.message ?: "Could not open the file saver.",
                                null,
                            )
                        }
                    }
                    "importJson" -> {
                        if (pendingExportResult != null || pendingImportResult != null) {
                            result.error("busy", "A file picker operation is already in progress.", null)
                            return@setMethodCallHandler
                        }
                        pendingImportResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        try {
                            startActivityForResult(intent, REQUEST_IMPORT_BACKUP)
                        } catch (error: Exception) {
                            pendingImportResult = null
                            result.error(
                                "picker_unavailable",
                                error.message ?: "Could not open the file picker.",
                                null,
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "taskspace/timezone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getLocalTimezone" -> result.success(TimeZone.getDefault().id)
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        when (requestCode) {
            REQUEST_EXPORT_BACKUP -> {
                val result = pendingExportResult
                val content = pendingExportContent
                pendingExportResult = null
                pendingExportContent = null
                if (result == null) return
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null || content == null) {
                    result.success(false)
                    return
                }
                try {
                    val outputStream = try {
                        contentResolver.openOutputStream(uri, "wt")
                    } catch (_: IllegalArgumentException) {
                        contentResolver.openOutputStream(uri)
                    } catch (_: UnsupportedOperationException) {
                        contentResolver.openOutputStream(uri)
                    }
                    outputStream?.use { stream ->
                        stream.write(content.toByteArray(Charsets.UTF_8))
                        stream.flush()
                    } ?: run {
                        result.error("write_failed", "Could not open the selected destination.", null)
                        return
                    }
                    result.success(true)
                } catch (error: Exception) {
                    result.error("write_failed", error.message ?: "Could not save the backup file.", null)
                }
            }
            REQUEST_IMPORT_BACKUP -> {
                val result = pendingImportResult
                pendingImportResult = null
                if (result == null) return
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    result.success(null)
                    return
                }
                try {
                    val bytes = contentResolver.openInputStream(uri)?.use { stream ->
                        val buffer = ByteArrayOutputStream()
                        val chunk = ByteArray(8192)
                        var total = 0
                        while (true) {
                            val read = stream.read(chunk)
                            if (read <= 0) break
                            total += read
                            if (total > MAX_BACKUP_BYTES) {
                                result.error(
                                    "file_too_large",
                                    "Selected file is too large to be a Taskspace backup.",
                                    null,
                                )
                                return
                            }
                            buffer.write(chunk, 0, read)
                        }
                        buffer.toByteArray()
                    } ?: run {
                        result.error("read_failed", "Could not open the selected backup file.", null)
                        return
                    }
                    result.success(bytes.toString(Charsets.UTF_8))
                } catch (error: Exception) {
                    result.error("read_failed", error.message ?: "Could not read the selected backup file.", null)
                }
            }
            else -> super.onActivityResult(requestCode, resultCode, data)
        }
    }

    companion object {
        private const val REQUEST_EXPORT_BACKUP = 4101
        private const val REQUEST_IMPORT_BACKUP = 4102
        private const val MAX_BACKUP_BYTES = 10 * 1024 * 1024
    }
}
