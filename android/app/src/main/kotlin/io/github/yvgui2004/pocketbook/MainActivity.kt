package io.github.yvgui2004.pocketbook

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val channelName = "pocket_book/export"
    private val createDocument = 501
    private val openDocument = 502

    private var pendingResult: MethodChannel.Result? = null
    private var pendingSource: File? = null
    private var pendingPick: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "exportDatabase" -> startExport(call, result)
                    "pickDatabase" -> startImport(result)
                    "getVersionName" -> getVersionName(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun getVersionName(result: MethodChannel.Result) {
        try {
            val info = packageManager.getPackageInfo(packageName, 0)
            result.success(info.versionName)
        } catch (e: Exception) {
            result.error("version", "无法读取应用版本", null)
        }
    }

    private fun startExport(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("busy", "另一个导出还没结束", null)
            return
        }
        val source = File(call.argument<String>("path") ?: "")
        if (!source.exists()) {
            result.error("missing", "数据库文件不存在", null)
            return
        }
        pendingResult = result
        pendingSource = source
        val name = call.argument<String>("name") ?: "pocket_book.db"
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/octet-stream"
            putExtra(Intent.EXTRA_TITLE, name)
        }
        try {
            startActivityForResult(intent, createDocument)
        } catch (e: Exception) {
            pendingResult = null
            pendingSource = null
            result.error("intent", e.message, null)
        }
    }

    private fun startImport(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("busy", "另一个导入还没结束", null)
            return
        }
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf(
                "application/octet-stream",
                "application/x-sqlite3",
                "application/vnd.sqlite3",
            ))
        }
        try {
            startActivityForResult(intent, openDocument)
        } catch (e: Exception) {
            pendingPick = null
            result.error("intent", e.message, null)
        }
    }

    @Deprecated("FlutterActivity 还没有 ComponentActivity 的 ActivityResult API")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == createDocument) {
            finishExport(resultCode, data)
        } else if (requestCode == openDocument) {
            finishImport(resultCode, data)
        }
    }

    private fun finishExport(resultCode: Int, data: Intent?) {
        val result = pendingResult ?: return
        val source = pendingSource
        pendingResult = null
        pendingSource = null

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || source == null) {
            result.success("cancelled")
            return
        }
        try {
            val out = contentResolver.openOutputStream(uri)
                ?: throw IllegalStateException("无法写入目标文件")
            out.use { stream ->
                source.inputStream().use { it.copyTo(stream) }
            }
            result.success("saved")
        } catch (e: Exception) {
            result.error("io", e.message, null)
        }
    }

    private fun finishImport(resultCode: Int, data: Intent?) {
        val result = pendingPick ?: return
        pendingPick = null

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            val target = File(cacheDir, "import_ledger.db")
            if (target.exists()) target.delete()
            val input = contentResolver.openInputStream(uri)
                ?: throw IllegalStateException("无法读取所选文件")
            input.use { source ->
                target.outputStream().use { out -> source.copyTo(out) }
            }
            result.success(target.absolutePath)
        } catch (e: Exception) {
            result.error("io", e.message, null)
        }
    }
}
