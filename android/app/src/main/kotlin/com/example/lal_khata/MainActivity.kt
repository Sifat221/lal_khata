package com.example.lal_khata

import android.app.Activity
import android.content.Intent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.charset.StandardCharsets

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val SECURITY_CHANNEL = "com.lal_khata/screen_security"
        private const val BACKUP_CHANNEL = "com.lal_khata/backup_export"
        private const val TEXT_SHARE_CHANNEL = "com.lal_khata/text_share"
        private const val REQ_PICK_BACKUP = 4101
        private const val REQ_SAVE_BACKUP = 4102
    }

    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingPickMaxBytes: Int = 10 * 1024 * 1024

    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveBytes: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SECURITY_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setSecureFlag" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        runOnUiThread {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            }
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BACKUP_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "shareBackupJson" -> {
                        val fileName = call.argument<String>("fileName") ?: "lal_khata_backup.json"
                        val jsonContent = call.argument<String>("jsonContent") ?: "{}"
                        runOnUiThread {
                            try {
                                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                    type = "application/json"
                                    putExtra(Intent.EXTRA_SUBJECT, fileName)
                                    putExtra(Intent.EXTRA_TEXT, jsonContent)
                                }
                                startActivity(Intent.createChooser(sendIntent, fileName))
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("SHARE_FAILED", e.message, null)
                            }
                        }
                    }
                    "saveBackupJson" -> {
                        val fileName = call.argument<String>("fileName") ?: "lal_khata_backup.json"
                        val jsonContent = call.argument<String>("jsonContent") ?: "{}"
                        runOnUiThread {
                            try {
                                if (pendingSaveResult != null) {
                                    result.error("BUSY", "Another save is in progress", null)
                                    return@runOnUiThread
                                }
                                val createIntent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = "application/json"
                                    putExtra(Intent.EXTRA_TITLE, fileName)
                                }
                                if (createIntent.resolveActivity(packageManager) != null) {
                                    pendingSaveResult = result
                                    pendingSaveBytes = jsonContent.toByteArray(StandardCharsets.UTF_8)
                                    @Suppress("DEPRECATION")
                                    startActivityForResult(createIntent, REQ_SAVE_BACKUP)
                                } else {
                                    val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                        type = "application/json"
                                        putExtra(Intent.EXTRA_SUBJECT, fileName)
                                        putExtra(Intent.EXTRA_TEXT, jsonContent)
                                    }
                                    startActivity(Intent.createChooser(sendIntent, fileName))
                                    result.success(true)
                                }
                            } catch (e: Exception) {
                                pendingSaveResult = null
                                pendingSaveBytes = null
                                result.error("SAVE_FAILED", e.message, null)
                            }
                        }
                    }
                    "pickBackupJson" -> {
                        val maxBytes = call.argument<Int>("maxBytes") ?: (10 * 1024 * 1024)
                        runOnUiThread {
                            if (pendingPickResult != null) {
                                result.error("BUSY", "File picker already open", null)
                                return@runOnUiThread
                            }
                            try {
                                pendingPickResult = result
                                pendingPickMaxBytes = maxBytes
                                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = "*/*"
                                    putExtra(
                                        Intent.EXTRA_MIME_TYPES,
                                        arrayOf("application/json", "text/plain", "application/octet-stream")
                                    )
                                }
                                @Suppress("DEPRECATION")
                                startActivityForResult(intent, REQ_PICK_BACKUP)
                            } catch (e: Exception) {
                                pendingPickResult = null
                                result.error("PICK_FAILED", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TEXT_SHARE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "shareText" -> {
                        val text = call.argument<String>("text") ?: ""
                        runOnUiThread {
                            try {
                                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                                    type = "text/plain"
                                    putExtra(Intent.EXTRA_TEXT, text)
                                }
                                startActivity(Intent.createChooser(sendIntent, null))
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("SHARE_FAILED", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Uses FlutterFragmentActivity onActivityResult for SAF document intents")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode == REQ_PICK_BACKUP) {
            val cb = pendingPickResult ?: return
            pendingPickResult = null
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                cb.success(null)
                return
            }
            val uri = data.data!!
            try {
                contentResolver.openInputStream(uri)?.use { input ->
                    val out = ByteArrayOutputStream()
                    val buf = ByteArray(8192)
                    var total = 0
                    while (true) {
                        val n = input.read(buf)
                        if (n <= 0) break
                        total += n
                        if (total > pendingPickMaxBytes) {
                            cb.error("TOO_LARGE", "Backup file exceeds maximum allowed size", null)
                            return
                        }
                        out.write(buf, 0, n)
                    }
                    cb.success(out.toString(StandardCharsets.UTF_8.name()))
                } ?: cb.error("READ_FAILED", "Could not open selected file", null)
            } catch (e: Exception) {
                cb.error("READ_FAILED", e.message, null)
            }
            return
        }

        if (requestCode == REQ_SAVE_BACKUP) {
            val cb = pendingSaveResult ?: return
            val bytes = pendingSaveBytes
            pendingSaveResult = null
            pendingSaveBytes = null
            if (resultCode != Activity.RESULT_OK || data?.data == null || bytes == null) {
                cb.success(false)
                return
            }
            val uri = data.data!!
            try {
                contentResolver.openOutputStream(uri)?.use { output ->
                    output.write(bytes)
                    output.flush()
                } ?: run {
                    cb.error("SAVE_FAILED", "Could not open destination file", null)
                    return
                }
                cb.success(true)
            } catch (e: Exception) {
                cb.error("SAVE_FAILED", e.message, null)
            }
        }
    }
}
