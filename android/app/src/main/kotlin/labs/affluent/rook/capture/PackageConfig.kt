package labs.affluent.rook.capture

import android.content.Context
import java.util.UUID

/**
 * App-private capture configuration. Phone-only: there is no server URL, token,
 * or certificate here. Holds discovery mode, the tracked package set, a stable
 * device id for gap markers, and the install-backfill flag.
 */
object PackageConfig {
    private const val PREFS = "rook_capture"
    private const val KEY_DISCOVERY = "discovery_mode"
    private const val KEY_TRACKED = "tracked_packages"
    private const val KEY_DEVICE_ID = "device_id"
    private const val KEY_INSTALL_BACKFILL = "install_backfill_done"

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isDiscoveryMode(context: Context): Boolean =
        prefs(context).getBoolean(KEY_DISCOVERY, false)

    fun setDiscoveryMode(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_DISCOVERY, enabled).apply()
    }

    /**
     * The issuer apps whose notifications are captured out of the box. Every
     * other app's notifications are ignored unread. Keep in step with the
     * package table in lib/ingest/push.dart, which says which issuer each is.
     */
    private val DEFAULT_TRACKED = setOf(
        "com.americanexpress.android.acctsvcs.us", // American Express (US)
        "com.konylabs.capitalone", // Capital One
        "com.citi.citimobile", // Citi
        "com.syf.mysynchrony", // Synchrony
        "com.digitalinsight.cma.fiid01655", // Sound Credit Union
    )

    /** The default issuer apps, plus any added for this install. */
    fun trackedPackages(context: Context): Set<String> =
        DEFAULT_TRACKED + (prefs(context).getStringSet(KEY_TRACKED, emptySet()) ?: emptySet())

    fun setTrackedPackages(context: Context, packages: Set<String>) {
        prefs(context).edit().putStringSet(KEY_TRACKED, packages).apply()
    }

    fun deviceId(context: Context): String {
        val existing = prefs(context).getString(KEY_DEVICE_ID, null)
        if (existing != null) return existing
        val generated = UUID.randomUUID().toString()
        prefs(context).edit().putString(KEY_DEVICE_ID, generated).apply()
        return generated
    }

    fun installBackfillDone(context: Context): Boolean =
        prefs(context).getBoolean(KEY_INSTALL_BACKFILL, false)

    fun markInstallBackfillDone(context: Context) {
        prefs(context).edit().putBoolean(KEY_INSTALL_BACKFILL, true).apply()
    }
}
