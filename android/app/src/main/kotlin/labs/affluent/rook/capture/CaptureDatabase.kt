package labs.affluent.rook.capture

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase

/**
 * The on device capture queue. This is the last line of defense: rows stay here
 * until the server acknowledges them, so nothing is lost to an app kill, a
 * reboot, or an app update.
 */
@Database(
    entities = [CaptureEntity::class, GapMarker::class],
    version = 1,
    exportSchema = false,
)
abstract class CaptureDatabase : RoomDatabase() {
    abstract fun captureDao(): CaptureDao
    abstract fun gapDao(): GapDao

    companion object {
        @Volatile
        private var instance: CaptureDatabase? = null

        fun get(context: Context): CaptureDatabase =
            instance ?: synchronized(this) {
                instance ?: Room.databaseBuilder(
                    context.applicationContext,
                    CaptureDatabase::class.java,
                    "rook_capture.db",
                ).build().also { instance = it }
            }
    }
}
