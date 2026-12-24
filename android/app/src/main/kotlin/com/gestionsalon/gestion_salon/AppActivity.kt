package com.gestionsalon.gestion_salon

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * The only activity. The launcher opens it through one of the aliases of the
 * manifest. Bridges the in-app updater (lib/services/updater.dart) and the icon.
 */
class AppActivity : FlutterActivity() {
    private val brandIcon by lazy { BrandIcon(this) }
    private val contacts by lazy { ContactPicker(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // The Flutter splash starts with the same picture: without the exit
        // animation of Android the change from one to the other is not seen.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
    }

    /** The app itself opened another screen: contacts, a file, sharing… */
    private var awaitingReturn = false

    override fun startActivityForResult(intent: Intent, requestCode: Int, options: Bundle?) {
        super.startActivityForResult(intent, requestCode, options)
        awaitingReturn = true
    }

    override fun onResume() {
        super.onResume()
        awaitingReturn = false
    }

    override fun onStop() {
        super.onStop()
        // Changing the icon closes the app: what is being typed would be lost.
        if (!awaitingReturn) brandIcon.applyPending()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        whatsApp = WhatsAppChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gestion_salon/brand")
            .setMethodCallHandler { call, result ->
                val id = call.argument<String>("id")
                if (call.method == "setBrand" && id != null) {
                    brandIcon.set(id)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gestion_salon/contacts")
            .setMethodCallHandler { call, result ->
                if (call.method == "pick") contacts.pick(result) else result.notImplemented()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gestion_salon/updater")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "appVersion" -> result.success(appVersion())
                    "cacheDir" -> result.success(cacheDir?.absolutePath)
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("bad_args", "path is required", null)
                        } else {
                            result.success(installApk(File(path)))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (contacts.onActivityResult(requestCode, resultCode, data)) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        whatsApp?.dispose()
        whatsApp = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    companion object {
        /** Lets [ReminderWorker] tell an open app to reload. */
        var whatsApp: WhatsAppChannel? = null
            private set
    }

    private fun appVersion(): Map<String, Any> {
        val info = packageManager.getPackageInfo(packageName, 0)
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode.toInt()
        } else {
            @Suppress("DEPRECATION")
            info.versionCode
        }
        return mapOf("name" to (info.versionName ?: ""), "code" to code)
    }

    /** Opens the system installer, or the permission screen the first time. */
    private fun installApk(apk: File): String =
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                !packageManager.canRequestPackageInstalls()
            ) {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName"),
                    )
                )
                "permission"
            } else {
                val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
                startActivity(
                    Intent(Intent.ACTION_VIEW)
                        .setDataAndType(uri, "application/vnd.android.package-archive")
                        .addFlags(
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK
                        )
                )
                "started"
            }
        } catch (e: Exception) {
            Log.w("Updater", "The installer did not open", e)
            "error"
        }
}
