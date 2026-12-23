package com.gestionsalon.gestion_salon

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/**
 * Keeps the app awake while the user types the code in WhatsApp, and shows the
 * code meanwhile. It does no work itself.
 */
class LinkService : Service() {
    override fun onBind(intent: Intent?) = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION, notification(intent?.getStringExtra(CODE).orEmpty()))
        return START_NOT_STICKY
    }

    /** Android 14 gives this kind of service three minutes. */
    override fun onTimeout(startId: Int) = stopSelf()

    private fun notification(code: String) =
        NotificationCompat.Builder(this, channel(this))
            .setSmallIcon(R.drawable.ic_launcher_monochrome)
            .setContentTitle("Código para WhatsApp: $code")
            .setContentText("Escribilo en Dispositivos vinculados")
            .setOngoing(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    this,
                    0,
                    packageManager.getLaunchIntentForPackage(packageName),
                    PendingIntent.FLAG_IMMUTABLE,
                )
            )
            .build()

    companion object {
        private const val CODE = "code"
        private const val NOTIFICATION = Int.MAX_VALUE - 1
        private const val CHANNEL = "whatsapp"

        /** Channel of the notifications Android demands for background work. */
        fun channel(context: Context): String {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                NotificationManagerCompat.from(context).createNotificationChannel(
                    NotificationChannel(
                        CHANNEL,
                        "Envío por WhatsApp",
                        NotificationManager.IMPORTANCE_LOW,
                    )
                )
            }
            return CHANNEL
        }

        fun start(context: Context, code: String) {
            val intent = Intent(context, LinkService::class.java).putExtra(CODE, code)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: IllegalStateException) {
                // The app is already in the background: linking may still work.
                Log.w("WhatsApp", "The link service did not start", e)
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, LinkService::class.java))
        }
    }
}
