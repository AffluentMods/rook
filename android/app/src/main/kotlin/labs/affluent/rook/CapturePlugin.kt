package labs.affluent.rook

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.service.notification.NotificationListenerService
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import labs.affluent.rook.capture.CaptureDatabase
import labs.affluent.rook.capture.NotificationCaptureService
import labs.affluent.rook.capture.PackageConfig

/**
 * MethodChannel bridge for the capture layer. The native service buffers
 * captures in Room while the app is closed; Dart drains that buffer into the
 * on-device store on the next run and acknowledges the rows. Nothing is
 * uploaded anywhere.
 */
class CapturePlugin(private val context: Context) : MethodChannel.MethodCallHandler {

    private val scope = CoroutineScope(Dispatchers.Main)

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isCaptureEnabled" -> result.success(isEnabled())
            "openCaptureSettings" -> {
                openSettings()
                result.success(null)
            }
            "setDiscoveryMode" -> {
                PackageConfig.setDiscoveryMode(context, call.arguments as? Boolean ?: false)
                result.success(null)
            }
            "isDiscoveryEnabled" -> result.success(PackageConfig.isDiscoveryMode(context))
            "captureActive" -> scope.launch {
                // Null when the listener is not connected; the drain that
                // follows still runs.
                val stored = withContext(Dispatchers.IO) {
                    NotificationCaptureService.captureActiveNow()
                }
                result.success(stored)
            }
            "pendingCount" -> scope.launch {
                val count = withContext(Dispatchers.IO) {
                    CaptureDatabase.get(context).captureDao().pendingCount()
                }
                result.success(count)
            }
            "drainCaptures" -> scope.launch {
                val rows = withContext(Dispatchers.IO) {
                    CaptureDatabase.get(context).captureDao().pending()
                }
                result.success(rows.map {
                    mapOf(
                        "id" to it.id,
                        "uuid" to it.uuid,
                        "package" to it.packageName,
                        "title" to it.title,
                        "text" to it.text,
                        "bigText" to it.bigText,
                        "subText" to it.subText,
                        "postedAt" to it.postedAt,
                        "capturedAt" to it.capturedAt,
                    )
                })
            }
            "ackCaptures" -> {
                val ids = (call.arguments as? List<*>).orEmptyLongs()
                scope.launch {
                    withContext(Dispatchers.IO) {
                        val dao = CaptureDatabase.get(context).captureDao()
                        ids.forEach { dao.markUploaded(it) }
                    }
                    result.success(null)
                }
            }
            "drainGaps" -> scope.launch {
                val rows = withContext(Dispatchers.IO) {
                    CaptureDatabase.get(context).gapDao().uploadableClosedGaps()
                }
                result.success(rows.map {
                    mapOf(
                        "id" to it.id,
                        "deviceId" to it.deviceId,
                        "startedAt" to it.startedAt,
                        "endedAt" to it.endedAt,
                        "reason" to it.reason,
                    )
                })
            }
            "ackGaps" -> {
                val ids = (call.arguments as? List<*>).orEmptyLongs()
                scope.launch {
                    withContext(Dispatchers.IO) {
                        val dao = CaptureDatabase.get(context).gapDao()
                        ids.forEach { dao.markUploaded(it) }
                    }
                    result.success(null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun List<*>?.orEmptyLongs(): List<Long> =
        this?.mapNotNull { (it as? Number)?.toLong() } ?: emptyList()

    private fun isEnabled(): Boolean =
        NotificationManagerCompat.getEnabledListenerPackages(context)
            .contains(context.packageName)

    private fun openSettings() {
        context.startActivity(
            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    fun requestRebind() {
        NotificationListenerService.requestRebind(
            ComponentName(context, NotificationCaptureService::class.java),
        )
    }

    companion object {
        private const val CHANNEL = "labs.affluent.rook/capture"
    }
}
