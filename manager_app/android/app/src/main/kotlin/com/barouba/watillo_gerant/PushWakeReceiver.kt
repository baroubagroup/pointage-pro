package com.barouba.watillo_gerant

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager

/**
 * Réveille brièvement l'écran lorsqu'une notification push FCM arrive alors que
 * le smartphone du gérant est verrouillé ou écran éteint.
 */
class PushWakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            if (!pm.isInteractive) {
                @Suppress("DEPRECATION")
                val wl = pm.newWakeLock(
                    PowerManager.SCREEN_BRIGHT_WAKE_LOCK or
                        PowerManager.ACQUIRE_CAUSES_WAKEUP or
                        PowerManager.ON_AFTER_RELEASE,
                    "watillo_gerant:fcm_screen_wake"
                )
                wl.acquire(4500L)
            }
        } catch (_: Throwable) {
            // Ne jamais interrompre la chaîne FCM native en cas de restriction constructeur
        }
    }
}
