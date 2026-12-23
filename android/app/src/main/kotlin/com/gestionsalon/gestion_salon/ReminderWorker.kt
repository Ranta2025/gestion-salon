package com.gestionsalon.gestion_salon

import android.app.Notification
import android.content.Context
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.concurrent.futures.CallbackToFutureAdapter
import androidx.core.app.NotificationCompat
import androidx.work.ForegroundInfo
import androidx.work.ListenableWorker
import androidx.work.WorkerParameters
import com.google.common.util.concurrent.ListenableFuture
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/**
 * Runs lib/services/whatsapp_worker.dart without any screen. The rules (what to
 * send and when) are in Dart; this only gives it a process and a connection.
 */
class ReminderWorker(context: Context, params: WorkerParameters) :
    ListenableWorker(context, params) {
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var channel: WhatsAppChannel? = null

    override fun startWork(): ListenableFuture<Result> =
        CallbackToFutureAdapter.getFuture { completer ->
            main.post {
                // The periodic one can coincide with the alarm.
                if (running) {
                    completer.set(Result.retry())
                    return@post
                }
                running = true
                try {
                    start(completer)
                } catch (e: Exception) {
                    Log.e("WhatsApp", "The reminders could not start", e)
                    release()
                    completer.set(Result.retry())
                }
            }
            "whatsapp reminders"
        }

    private fun start(completer: CallbackToFutureAdapter.Completer<Result>) {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        val engine = FlutterEngine(applicationContext).also { this.engine = it }
        val messenger = engine.dartExecutor.binaryMessenger
        channel = WhatsAppChannel(applicationContext, messenger)
        MethodChannel(messenger, "gestion_salon/whatsapp_worker")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "keepAlive" -> result.success(inputData.getBoolean(KEEP_ALIVE, false))
                    "finished" -> {
                        result.success(null)
                        val retry = call.argument<Boolean>("retry") == true
                        // After this answer: destroying the engine drops it.
                        main.post {
                            release()
                            AppActivity.whatsApp?.notifyChanged()
                            completer.set(if (retry) Result.retry() else Result.success())
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        engine.dartExecutor.executeDartEntrypoint(
            DartEntrypoint(
                loader.findAppBundlePath(),
                "package:gestion_salon/services/whatsapp_worker.dart",
                "whatsappWorker",
            )
        )
    }

    /** The connection was lost or the time ran out: WorkManager runs it again. */
    override fun onStopped() {
        main.post {
            if (engine == null) return@post
            release()
            thread { WhatsAppSession.client(applicationContext).disconnect() }
        }
    }

    private fun release() {
        channel?.dispose()
        channel = null
        engine?.destroy()
        engine = null
        running = false
    }

    /** Before Android 12 urgent work needs a notification. */
    override fun getForegroundInfoAsync(): ListenableFuture<ForegroundInfo> =
        CallbackToFutureAdapter.getFuture { completer ->
            completer.set(foregroundInfo())
            "whatsapp notification"
        }

    private fun foregroundInfo(): ForegroundInfo {
        val notification: Notification =
            NotificationCompat.Builder(applicationContext, LinkService.channel(applicationContext))
                .setSmallIcon(R.drawable.ic_launcher_monochrome)
                .setContentTitle("Enviando recordatorios por WhatsApp")
                .setOngoing(true)
                .build()
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ForegroundInfo(NOTIFICATION, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_NONE)
        } else {
            ForegroundInfo(NOTIFICATION, notification)
        }
    }

    companion object {
        const val KEEP_ALIVE = "keep_alive"
        private const val NOTIFICATION = Int.MAX_VALUE - 2

        /** Only touched on the main thread. */
        var running = false
            private set
    }
}
