package br.com.rotalucro.data

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import br.com.rotalucro.core.Evaluation
import br.com.rotalucro.core.Light
import br.com.rotalucro.core.Offer
import br.com.rotalucro.core.Record
import br.com.rotalucro.core.Status
import kotlinx.coroutines.flow.Flow
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId

@Entity(tableName = "offers")
data class OfferEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val atMillis: Long, val value: Double, val km: Double, val net: Double,
    val light: String, val status: String = Status.IGNORED.name,
    val pickup: String?, val dropoff: String?,
) {
    fun toRecord() = Record(
        LocalDateTime.ofInstant(Instant.ofEpochMilli(atMillis), ZoneId.systemDefault()),
        value, km, net, Light.valueOf(light), Status.valueOf(status), pickup, dropoff,
    )

    companion object {
        fun of(o: Offer, e: Evaluation) = OfferEntity(
            atMillis = System.currentTimeMillis(), value = o.value, km = o.distanceKm,
            net = e.netProfit, light = e.light.name, pickup = o.pickup, dropoff = o.dropoff,
        )
    }
}

@Dao
interface OfferDao {
    @Insert suspend fun insert(o: OfferEntity)
    @Query("SELECT * FROM offers ORDER BY atMillis DESC") fun all(): Flow<List<OfferEntity>>
    @Query("UPDATE offers SET status = :status WHERE id = :id") suspend fun setStatus(id: Long, status: String)
    @Query("DELETE FROM offers") suspend fun clear()
}

@Database(entities = [OfferEntity::class], version = 1, exportSchema = false)
abstract class Db : RoomDatabase() {
    abstract fun offers(): OfferDao

    companion object {
        @Volatile private var instance: Db? = null
        fun get(c: Context): Db = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(c.applicationContext, Db::class.java, "rotalucro.db")
                .build().also { instance = it }
        }
    }
}
