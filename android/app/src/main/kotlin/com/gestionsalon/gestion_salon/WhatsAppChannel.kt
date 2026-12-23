package com.gestionsalon.gestion_salon

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.gestionsalon.whatsapp.Client
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Android side of lib/services/whatsapp_gateway.dart. */
class WhatsAppChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "gestion_salon/whatsapp")

    init {
        channel.setMethodCallHandler(::handle)
    }

    /** Tells the app that the worker changed the state of the reminders. */
    fun notifyChanged() = channel.invokeMethod("changed", null)

    fun dispose() = channel.setMethodCallHandler(null)

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "linkedPhone" -> run(result) { it.phone().ifEmpty { null } }
            "requestCode" -> run(result) {
                val code = it.requestCode(call.argument<String>("phone")!!)
                // The user leaves for WhatsApp now: without this Android
                // freezes the app and the code stops working.
                LinkService.start(context, code)
                code
            }
            "waitLinked" -> run(result) {
                try {
                    it.waitLinked(LINK_SECONDS)
                } finally {
                    LinkService.stop(context)
                }
                null
            }
            "cancelLinking" -> run(result) { it.cancel(); null }
            "unlink" -> run(result) { it.unlink(); null }
            "connect" -> run(result) { it.connect(); null }
            "newMessageId" -> run(result) { it.newMessageID() }
            "send" -> run(result) {
                it.send(
                    call.argument<String>("phone")!!,
                    call.argument<String>("text")!!,
                    call.argument<String>("id")!!,
                )
                null
            }
            "disconnect" -> run(result) { it.disconnect(); null }
            "scheduleNext" -> {
                ReminderScheduler.scheduleNext(context, call.argument<Number>("at")?.toLong())
                result.success(null)
            }
            "sendNow" -> {
                ReminderScheduler.sendNow(context)
                result.success(null)
            }
            "openChat" -> result.success(
                openChat(call.argument<String>("phone")!!, call.argument<String>("text")!!)
            )
            else -> result.notImplemented()
        }
    }

    /** Off the main thread: every call may wait for the network or the disk. */
    private fun run(result: MethodChannel.Result, action: (Client) -> Any?) {
        threads.execute {
            val answer = runCatching { action(WhatsAppSession.client(context)) }
            main.post {
                answer.fold(result::success) {
                    // The message is the code of the error. No numbers nor
                    // texts of the clients go to the log.
                    Log.w("WhatsApp", "Call failed: ${it.message}")
                    result.error(it.message ?: "rejected", null, null)
                }
            }
        }
    }

    private fun openChat(phone: String, text: String): Boolean =
        try {
            val uri = Uri.Builder().scheme("whatsapp").authority("send")
                .appendQueryParameter("phone", phone)
                .appendQueryParameter("text", text)
                .build()
            context.startActivity(
                Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            true
        } catch (_: ActivityNotFoundException) {
            false
        }

    private companion object {
        /** WhatsApp's codes last a bit less than three minutes. */
        const val LINK_SECONDS = 165L
        val threads = Executors.newCachedThreadPool()
        val main = Handler(Looper.getMainLooper())
    }
}
