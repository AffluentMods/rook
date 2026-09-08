package labs.affluent.rook.capture

import androidx.room.Dao
import androidx.room.Entity
import androidx.room.Index
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query

/**
 * One captured notification, stored verbatim.
 *
 * The capture layer never parses. It records the raw notification text and the
 * server parses it, so a template change is a re-parse on the server rather
 * than permanent data loss on the device. The [uuid] is the idempotency key the
 * server uses to collapse a retried upload into one row.
 */
@Entity(tableName = "captures", indices = [Index(value = ["uuid"], unique = true)])
data class CaptureEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val uuid: String,
    val packageName: String,
    val title: String?,
    val text: String?,
    val bigText: String?,
    val subText: String?,
    val postedAt: Long,
    val capturedAt: Long,
    val status: String = "PENDING",
)

@Dao
interface CaptureDao {
    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insert(entity: CaptureEntity): Long

    @Query("SELECT * FROM captures WHERE status = 'PENDING' ORDER BY capturedAt ASC LIMIT 100")
    suspend fun pending(): List<CaptureEntity>

    @Query("UPDATE captures SET status = 'UPLOADED' WHERE id = :id")
    suspend fun markUploaded(id: Long)

    @Query("SELECT COUNT(*) FROM captures WHERE status = 'PENDING'")
    suspend fun pendingCount(): Int
}
