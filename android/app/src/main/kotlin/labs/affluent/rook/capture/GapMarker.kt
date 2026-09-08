package labs.affluent.rook.capture

import androidx.room.Dao
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.PrimaryKey
import androidx.room.Query

/**
 * A window during which the listener was not bound, so push data in that range
 * is known incomplete rather than assumed absent. A gap opens on disconnect and
 * closes on the next connect; only closed gaps are uploaded, so the server
 * always receives a complete window.
 */
@Entity(tableName = "gap_markers")
data class GapMarker(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val deviceId: String,
    val startedAt: Long,
    val endedAt: Long?,
    val reason: String?,
    val uploaded: Boolean = false,
)

@Dao
interface GapDao {
    @Insert
    suspend fun insert(marker: GapMarker): Long

    @Query("SELECT * FROM gap_markers WHERE endedAt IS NULL ORDER BY startedAt DESC LIMIT 1")
    suspend fun openGap(): GapMarker?

    @Query("UPDATE gap_markers SET endedAt = :endedAt WHERE id = :id")
    suspend fun closeGap(id: Long, endedAt: Long)

    @Query("SELECT * FROM gap_markers WHERE uploaded = 0 AND endedAt IS NOT NULL")
    suspend fun uploadableClosedGaps(): List<GapMarker>

    @Query("UPDATE gap_markers SET uploaded = 1 WHERE id = :id")
    suspend fun markUploaded(id: Long)
}
