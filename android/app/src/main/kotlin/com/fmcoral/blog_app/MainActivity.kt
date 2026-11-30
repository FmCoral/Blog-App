package com.fmcoral.blog_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.fmcoral.blog_app/install")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sdk" -> result.success(Build.VERSION.SDK_INT)
                    "install" -> {
                        try {
                            val path = call.argument<String>("path") ?: error("Missing APK")
                            val apk = File(path).canonicalFile
                            require(apk.parentFile == cacheDir.canonicalFile && apk.name.matches(Regex("blog-update-[0-9]+\\.apk")))
                            require(apk.isFile)
                            val info = packageManager.getPackageArchiveInfo(apk.path, 0)
                            require(info?.packageName == packageName) { "安装包与当前应用不匹配" }
                            if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                                startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                                result.success(false)
                            } else {
                                val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
                                startActivity(Intent(Intent.ACTION_VIEW).apply {
                                    setDataAndType(uri, "application/vnd.android.package-archive")
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                })
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            result.error("INSTALL", e.message ?: "无法打开安装界面", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
