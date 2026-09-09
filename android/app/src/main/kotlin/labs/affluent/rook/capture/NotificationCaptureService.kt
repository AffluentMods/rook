package labs.affluent.rook.capture

import android.app.Notification
import android.content.ComponentName
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * Captures issuer notifications independently of the Flutter engine.
 *
 * This service does the one thing it must: durable capture. It filters by
 * package, extracts the raw notification text, and writes it to the local Room
 * queue. Nothing is ever uploaded or sent off the device; the Flutter app
 * drains the queue into the on-device store on its next run. It never parses,
 * and it never routes captures through Dart, because that would lose every
 * notification that arrives while the app is not running, which is nearly all
 * of them.
 */
class NotificationCaptureService : NotificationListenerService() {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val ctx = applicationContext
        val pkg = sbn.packageName ?: return

        if (PackageConfig.isDiscoveryMode(ctx)) {
            val title = sbn.notification?.extras?.getCharSequence(Notification.EXTRA_TITLE)
            Log.i(DISCOVERY_TAG, "package=$pkg title=$title")
        }

        val tracked = PackageConfig.trackedPackages(ctx)
        if (!tracked.contains(pkg)) return

        val extras = sbn.notification?.extras ?: return
        val entity = CaptureEntity(
            uuid = UUID.randomUUID().toString(),
            packageName = pkg,
            title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
            text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
            bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
            subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString(),
            postedAt = sbn.postTime,
            capturedAt = System.currentTimeMillis(),
        )

        // Buffer only. Dart drains this into the on-device store on its next
        // run; nothing is uploaded from here.
        scope.launch {
            CaptureDatabase.get(ctx).captureDao().insert(entity)
        }
    }

    override fun onListenerConnected() {
        val ctx = applicationContext
        val now = System.currentTimeMillis()
        scope.launch {
            val db = CaptureDatabase.get(ctx)
            db.gapDao().openGap()?.let { db.gapDao().closeGap(it.id, now) }
            if (!PackageConfig.installBackfillDone(ctx)) {
                // On first install, all prior time is a known blind window, so
                // historical absence is never mistaken for historical silence.
                db.gapDao().insert(
                    GapMarker(
                        deviceId = PackageConfig.deviceId(ctx),
                        startedAt = 0L,
                        endedAt = now,
                        reason = "install_backfill",
                    ),
                )
                PackageConfig.markInstallBackfillDone(ctx)
            }
        }
    }

    override fun onListenerDisconnected() {
        val ctx = applicationContext
        val now = System.currentTimeMillis()
        scope.launch {
            val db = CaptureDatabase.get(ctx)
            if (db.gapDao().openGap() == null) {
                db.gapDao().insert(
                    GapMarker(
                        deviceId = PackageConfig.deviceId(ctx),
                        startedAt = now,
                        endedAt = null,
                        reason = "listener_disconnected",
                    ),
                )
            }
        }
        // Ask the system to rebind so a transient unbind self heals.
        requestRebind(ComponentName(this, NotificationCaptureService::class.java))
    }

    companion object {
        private const val DISCOVERY_TAG = "RookDiscovery"
    }
}
