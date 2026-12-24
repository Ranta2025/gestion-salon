package com.gestionsalon.gestion_salon

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.ContactsContract.CommonDataKinds.Phone
import io.flutter.plugin.common.MethodChannel

/**
 * Lets the user choose one number in their contacts app
 * (lib/services/contact_picker.dart). Android grants access to that number
 * only, so the app needs no permission to read the contacts.
 */
class ContactPicker(private val activity: Activity) {
    private var pending: MethodChannel.Result? = null

    fun pick(result: MethodChannel.Result) {
        // A request left without an answer must not block the next one.
        pending?.success(null)
        pending = result
        try {
            activity.startActivityForResult(
                Intent(Intent.ACTION_PICK).setType(Phone.CONTENT_TYPE),
                REQUEST_CODE,
            )
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("unavailable", e.message, null)
        }
    }

    /** Whether the result was for this class. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        try {
            val contact = read(uri)
            if (contact == null) {
                result.error("unreadable", "The contact has no number", null)
            } else {
                result.success(contact)
            }
        } catch (e: RuntimeException) {
            // Whatever the contacts provider of the phone throws.
            result.error("unreadable", e.message, null)
        }
        return true
    }

    private fun read(uri: Uri): Map<String, String>? {
        val columns = arrayOf(Phone.NUMBER, Phone.DISPLAY_NAME)
        return activity.contentResolver.query(uri, columns, null, null, null)?.use { row ->
            if (!row.moveToFirst()) return null
            val phone = row.getString(0) ?: return null
            mapOf("phone" to phone, "name" to (row.getString(1) ?: ""))
        }
    }

    private companion object {
        /** Away from the codes of the plugins (file_picker, share_plus). */
        const val REQUEST_CODE = 5301
    }
}
