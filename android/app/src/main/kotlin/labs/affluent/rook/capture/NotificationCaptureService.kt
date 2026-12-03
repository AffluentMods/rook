package labs.affluent.rook.capture

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import androidx.work.Data
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager
import dev.fluttercommunity.workmanager.BackgroundWorker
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
 *
 * Besides each notification as it is posted, it reads whatever is still in the
 * shade when it connects and whenever the app asks, so a notification that
 * arrived before its app was tracked, or while the listener was unbound, is
 * not lost. A capture's id comes from the notification itself, so reading the
 * same one twice stores it once.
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

        val entity = captureOf(ctx, sbn) ?: return
        // Buffer durably first, then wake the background worker so the ledger
        // and home-screen widget update without waiting for the 30-minute tick.
        scope.launch {
            val inserted = CaptureDatabase.get(ctx).captureDao().insert(entity)
            if (inserted != -1L) {
                schedulePushSync(ctx)
            }
        }
    }

    /** Stores the tracked notifications still in the shade. Returns how many. */
    suspend fun captureActive(): Int {
        val ctx = applicationContext
        val active = try {
            activeNotifications ?: return 0
        } catch (_: SecurityException) {
            return 0 // not connected after all
        } catch (_: RuntimeException) {
            return 0
        }
        val dao = CaptureDatabase.get(ctx).captureDao()
        var stored = 0
        for (sbn in active) {
            val entity = captureOf(ctx, sbn) ?: continue
            if (dao.insert(entity) != -1L) stored++
        }
        return stored
    }

    override fun onListenerConnected() {
        connected = this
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
            if (captureActive() > 0) {
                schedulePushSync(ctx)
            }
        }
    }

    override fun onListenerDisconnected() {
        if (connected === this) connected = null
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
        private const val PUSH_SYNC_TASK = "rook-sync-push"
        private const val UNIQUE_NAME_KEY = "dev.fluttercommunity.workmanager.UNIQUE_NAME"

        private fun schedulePushSync(ctx: Context) {
            try {
                val data = Data.Builder()
                    .putString(BackgroundWorker.DART_TASK_KEY, PUSH_SYNC_TASK)
                    .putString(UNIQUE_NAME_KEY, PUSH_SYNC_TASK)
                    .build()
                val request = OneTimeWorkRequestBuilder<BackgroundWorker>()
                    .setInputData(data)
                    .setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
                    .build()
                WorkManager.getInstance(ctx).enqueueUniqueWork(
                    PUSH_SYNC_TASK,
                    ExistingWorkPolicy.APPEND_OR_REPLACE,
                    request,
                )
            } catch (_: Throwable) {
                // Capture is already durable in Room; the periodic sync will
                // still pick it up if WorkManager is unavailable.
            }
        }

        @Volatile
        private var connected: NotificationCaptureService? = null

        /**
         * Reads the shade now, for the app to call before it drains. Returns
         * how many notifications were stored, or null when the listener is
         * not connected (access not granted, or not bound yet).
         */
        suspend fun captureActiveNow(): Int? = connected?.captureActive()

        /**
         * The capture row for [sbn], or null when its app is not tracked. The
         * id is derived from the notification's key and post time, so the same
         * notification read twice (posted, then found again in the shade) is
         * one row; an update that reposts it is a new one.
         */
        private fun captureOf(ctx: Context, sbn: StatusBarNotification): CaptureEntity? {
            val pkg = sbn.packageName ?: return null
            if (!PackageConfig.trackedPackages(ctx).contains(pkg)) return null
            val extras = sbn.notification?.extras ?: return null
            return CaptureEntity(
                uuid = UUID.nameUUIDFromBytes("${sbn.key}|${sbn.postTime}".toByteArray())
                    .toString(),
                packageName = pkg,
                title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString(),
                text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString(),
                bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString(),
                subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)?.toString(),
                postedAt = sbn.postTime,
                capturedAt = System.currentTimeMillis(),
            )
        }
    }
}
