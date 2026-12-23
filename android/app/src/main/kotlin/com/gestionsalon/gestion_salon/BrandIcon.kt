package com.gestionsalon.gestion_salon

import android.app.Activity
import android.content.ComponentName
import android.content.pm.PackageManager
import android.os.Build

/** Launcher icon and native splash of each palette (lib/services/brand_icon.dart). */
class BrandIcon(private val activity: Activity) {
    private var pending: String? = null

    fun set(id: String) {
        pending = id
        // Before Android 12 the native splash is fixed in the manifest.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            activity.splashScreen.setSplashScreenTheme(
                if (id == PASTEL) R.style.LaunchThemePastel else R.style.LaunchTheme
            )
        }
    }

    /** Called when the app leaves the screen: some launchers close it otherwise. */
    fun applyPending() {
        val id = pending ?: return
        pending = null
        // Enables the new entry first: the app must never be left without one.
        val entries = listOf(PASTEL to "PastelLauncher", "petrol" to "MainActivity")
            .sortedByDescending { it.first == id }
        for ((palette, name) in entries) enable(name, palette == id)
    }

    private fun enable(name: String, enabled: Boolean) {
        val component = ComponentName(activity, "${AppActivity::class.java.`package`!!.name}.$name")
        val state = if (enabled) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        } else {
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        }
        val packages = activity.packageManager
        // Setting the same state again would still make the launcher reload.
        if (packages.getComponentEnabledSetting(component) != state) {
            packages.setComponentEnabledSetting(component, state, PackageManager.DONT_KILL_APP)
        }
    }

    private companion object {
        const val PASTEL = "pastel"
    }
}
