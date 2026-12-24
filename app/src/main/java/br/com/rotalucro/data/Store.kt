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
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import br.com.rotalucro.core.Areas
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
    val startedAt: Long? = null, val endedAt: Long? = null,
) {
    fun toRecord() = Record(
        LocalDateTime.ofInstant(Instant.ofEpochMilli(atMillis), ZoneId.systemDefault()),
        value, km, net, Light.valueOf(light), Status.valueOf(status), pickup, dropoff,
    )

    companion object {
        fun of(o: Offer, e: Evaluation) = OfferEntity(
            atMillis = System.currentTimeMillis(), value = o.value, km = o.distanceKm,
            net = e.netProfit, light = e.light.name,
            // Endereço completo nunca é gravado.
            pickup = Areas.place(o.pickup).compact(), dropoff = Areas.place(o.dropoff).compact(),
        )
    }
}

@Dao
interface OfferDao {
    @Insert suspend fun insert(o: OfferEntity): Long
    @Query("SELECT * FROM offers WHERE id = :id") suspend fun byId(id: Long): OfferEntity?
    @Query("SELECT * FROM offers ORDER BY atMillis DESC") fun all(): Flow<List<OfferEntity>>
    @Query("UPDATE offers SET status = :status WHERE id = :id") suspend fun setStatus(id: Long, status: String)
    @Query("UPDATE offers SET startedAt = :at, status = 'ACCEPTED' WHERE id = :id") suspend fun start(id: Long, at: Long)
    @Query("UPDATE offers SET endedAt = :at WHERE id = :id") suspend fun finish(id: Long, at: Long)
    @Query("DELETE FROM offers") suspend fun clear()
}

@Database(entities = [OfferEntity::class], version = 3, exportSchema = false)
abstract class Db : RoomDatabase() {
    abstract fun offers(): OfferDao

    companion object {
        @Volatile private var instance: Db? = null

        /** Mantém o histórico de quem já tinha a versão anterior. */
        private val v2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE offers ADD COLUMN startedAt INTEGER")
                db.execSQL("ALTER TABLE offers ADD COLUMN endedAt INTEGER")
            }
        }
        /** Apaga números e complementos já gravados pelas versões anteriores. */
        private val v3 = object : Migration(2, 3) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.query("SELECT id, pickup, dropoff FROM offers").use { c ->
                    while (c.moveToNext()) {
                        db.execSQL(
                            "UPDATE offers SET pickup = ?, dropoff = ? WHERE id = ?",
                            arrayOf<Any?>(
                                Areas.place(c.getString(1)).compact(),
                                Areas.place(c.getString(2)).compact(),
                                c.getLong(0),
                            ),
                        )
                    }
                }
            }
        }

        fun get(c: Context): Db = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(c.applicationContext, Db::class.java, "rotalucro.db")
                .addMigrations(v2, v3).build().also { instance = it }
        }
    }
}
