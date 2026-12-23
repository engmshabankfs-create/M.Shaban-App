package com.mshaban.staff

import android.content.Intent
import android.net.Uri
import android.os.Build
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
