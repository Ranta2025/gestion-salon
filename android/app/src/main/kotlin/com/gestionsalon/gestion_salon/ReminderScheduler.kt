package com.gestionsalon.gestion_salon

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.workDataOf
import java.util.concurrent.TimeUnit

/**
 * Decides when [ReminderWorker] runs: an alarm at the time of the next
 * reminder, and from then on as soon as there is a connection.
 */
object ReminderScheduler {
    private const val SEND = "whatsapp-send"
    private const val KEEP_ALIVE = "whatsapp-keep-alive"

    private val online = Constraints.Builder()
        .setRequiredNetworkType(NetworkType.CONNECTED)
        .build()

    /** One alarm is enough: each run sets the next one. */
    fun scheduleNext(context: Context, at: Long?) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val alarm = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, ReminderReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (at == null) {
            alarms.cancel(alarm)
        } else if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm)
        } else {
            // Without that permission Android may delay it some minutes.
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm)
        }
        keepAlive(context)
    }

    fun sendNow(context: Context) {
        // Replacing the work would cut short the one already sending.
        if (!isLinked(context) || ReminderWorker.running) return
        val request = OneTimeWorkRequestBuilder<ReminderWorker>()
            .setConstraints(online)
            .setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
            // Connections come and go: keep trying every few minutes.
            .setBackoffCriteria(BackoffPolicy.LINEAR, 2, TimeUnit.MINUTES)
            .build()
        // One waiting to retry is replaced, so it tries right away.
        WorkManager.getInstance(context)
            .enqueueUniqueWork(SEND, ExistingWorkPolicy.REPLACE, request)
    }

    /** Twice a day, also a second chance for alarms the phone swallowed. */
    private fun keepAlive(context: Context) {
        val work = WorkManager.getInstance(context)
        if (!isLinked(context)) {
            work.cancelUniqueWork(KEEP_ALIVE)
            return
        }
        val request = PeriodicWorkRequestBuilder<ReminderWorker>(12, TimeUnit.HOURS)
            .setConstraints(online)
            .setInitialDelay(12, TimeUnit.HOURS)
            .setInputData(workDataOf(ReminderWorker.KEEP_ALIVE to true))
            .build()
        work.enqueueUniquePeriodicWork(KEEP_ALIVE, ExistingPeriodicWorkPolicy.KEEP, request)
    }

    /** Written by lib/services/whatsapp_preferences.dart. */
    private fun isLinked(context: Context) = context
        .getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        .contains("flutter.whatsapp_phone")
}

/** The alarm, and the moments when Android forgets the alarms. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = ReminderScheduler.sendNow(context)
}
