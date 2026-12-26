package com.mshaban.staff

import android.app.ActivityManager
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The staff app's shell.
 *
 * It answers the two questions the page's update button cannot answer from
 * inside a page: whether Android lets this app install packages at all, and
 * where the screen that grants it lives. The download and the installer
 * itself are in Dart (lib/installer.dart).
 *
 * It is a FlutterFragmentActivity because the fingerprint prompt
 * (local_auth, lib/biometrics.dart) needs a FragmentActivity to show its
 * BiometricPrompt; a plain FlutterActivity cannot.
 */
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The recents card draws its header icon from the task description.
        // With none, Android puts its own default icon there whatever the
        // launcher entry shows, which is what he saw. The mark comes from the
        // icon the app already carries: the launcher icon itself is an adaptive
        // xml on Android 8 and later, and that decodes to nothing, so this
        // reads the PNG behind it.
        try {
            val mark = assets.open("flutter_assets/assets/icon.png").use {
                BitmapFactory.decodeStream(it)
            }
            if (mark != null) {
                setTaskDescription(ActivityManager.TaskDescription("M.Shaban Staff", mark))
            }
        } catch (e: Exception) {
            // A header icon is never worth failing the app over.
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "m.shaban.staff/install")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstall" -> {
                        // Below Android 8 there is no per-app switch: every
                        // app may install, and the installer asks on its own.
                        val ok = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(ok)
                    }
                    "installSettings" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                        Uri.parse("package:$packageName")
                                    )
                                )
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
