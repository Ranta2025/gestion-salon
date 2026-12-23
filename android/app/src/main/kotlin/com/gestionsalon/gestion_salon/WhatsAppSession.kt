package com.gestionsalon.gestion_salon

import android.content.Context
import com.gestionsalon.whatsapp.Client
import com.gestionsalon.whatsapp.Whatsapp
import java.io.File

/** The one WhatsApp session of the process, shared by the app and the worker. */
object WhatsAppSession {
    private var client: Client? = null

    /**
     * Whoever has the session database can write as the linked account, so it
     * lives where Android's cloud backup doesn't reach.
     */
    @Synchronized
    fun client(context: Context): Client = client
        ?: Whatsapp.open(File(context.noBackupFilesDir, "whatsapp.db").path)
            .also { client = it }
}
