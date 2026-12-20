package com.luma.luma

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import libXray.LibXray
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val playerControlsChannel = "com.luma.luma/player_controls"
    private val xrayChannel = "com.luma.luma/xray"
    private val appUpdateChannel = "com.luma.luma/app_update"
    private val xrayExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            playerControlsChannel,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getState" -> result.success(readPlayerControlState())
                "setVolume" -> {
                    val value = call.argument<Double>("value")
                    result.success(value != null && setMediaVolume(value))
                }
                "setBrightness" -> {
                    val value = call.argument<Double>("value")
                    result.success(value != null && setWindowBrightness(value))
                }
                "restoreBrightness" -> {
                    restoreWindowBrightness()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            xrayChannel,
        ).setMethodCallHandler { call, result ->
            if (call.method != "invoke") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val request = call.arguments as? String
            if (request == null) {
                result.error("XRAY_INVALID_REQUEST", "代理请求格式无效", null)
                return@setMethodCallHandler
            }
            xrayExecutor.execute {
                try {
                    val response = LibXray.invoke(request)
                    runOnUiThread { result.success(response) }
                } catch (_: Throwable) {
                    runOnUiThread {
                        result.error("XRAY_INVOKE_FAILED", "原生代理调用失败", null)
                    }
                }
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            appUpdateChannel,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCacheDir" -> result.success(ensureUpdateCacheDir().absolutePath)
                "canRequestPackageInstalls" -> result.success(canRequestPackageInstalls())
                "openUnknownSourcesSettings" -> {
                    openUnknownSourcesSettings()
                    result.success(null)
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    result.success(path != null && launchApkInstall(path))
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onResume() {
        super.onResume()
        volumeControlStream = AudioManager.STREAM_MUSIC
    }

    override fun onDestroy() {
        try {
            xrayExecutor.execute {
                try {
                    LibXray.invoke(
                        """{"apiVersion":1,"method":"stopXray","payload":{}}""",
                    )
                } catch (_: Throwable) {
                    // Activity 销毁阶段只能尽力释放进程内 core。
                }
            }
        } finally {
            xrayExecutor.shutdown()
        }
        super.onDestroy()
    }

    private fun readPlayerControlState(): Map<String, Any> {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val maxVolume = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
        val currentVolume = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
        val windowBrightness = window.attributes.screenBrightness
        val systemBrightness = Settings.System.getInt(
            contentResolver,
            Settings.System.SCREEN_BRIGHTNESS,
            128,
        ) / 255.0
        return mapOf(
            "volume" to currentVolume.toDouble() / maxVolume,
            "brightness" to if (windowBrightness >= 0f) {
                windowBrightness.toDouble()
            } else {
                systemBrightness.coerceIn(0.05, 1.0)
            },
            "volumeAvailable" to !audio.isVolumeFixed,
            "brightnessAvailable" to true,
        )
    }

    private fun setMediaVolume(value: Double): Boolean {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (audio.isVolumeFixed) return false
        val maxVolume = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
        val target = (value.coerceIn(0.0, 1.0) * maxVolume).roundToInt()
        audio.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
        return true
    }

    private fun setWindowBrightness(value: Double): Boolean {
        val params = window.attributes
        params.screenBrightness = value.coerceIn(0.05, 1.0).toFloat()
        window.attributes = params
        return true
    }

    private fun restoreWindowBrightness() {
        val params = window.attributes
        params.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        window.attributes = params
    }

    private fun ensureUpdateCacheDir(): File =
        File(cacheDir, "lan_updates").apply { if (!exists()) mkdirs() }

    private fun canRequestPackageInstalls(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            runCatching { packageManager.canRequestPackageInstalls() }.getOrDefault(false)
        } else {
            true
        }

    /** 打开当前应用的「安装未知应用」系统授权页；TV 或部分 ROM 缺失时回退至应用详情页。 */
    private fun openUnknownSourcesSettings() {
        val targetIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName"),
            )
        } else {
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$packageName"),
            )
        }
        try {
            startActivity(targetIntent)
        } catch (_: Throwable) {
            runCatching {
                startActivity(
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:$packageName"),
                    ),
                )
            }
        }
    }

    /** 仅允许安装私有 lan_updates 缓存目录内的 APK，通过 FileProvider 拉起系统安装器。 */
    private fun launchApkInstall(rawPath: String): Boolean {
        return try {
            val allowedRoot = ensureUpdateCacheDir().canonicalFile
            val apkFile = File(rawPath).canonicalFile
            if (!apkFile.isFile || apkFile.parentFile != allowedRoot) {
                return false
            }
            val apkUri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                apkFile,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(apkUri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: Throwable) {
            false
        }
    }
}
