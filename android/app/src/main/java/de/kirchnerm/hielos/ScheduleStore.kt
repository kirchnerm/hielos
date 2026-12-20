package de.kirchnerm.hielos

import android.content.Context
import de.kirchnerm.hielos.kit.Schedule
import de.kirchnerm.hielos.kit.ScheduleCache
import de.kirchnerm.hielos.kit.ScheduleError
import de.kirchnerm.hielos.kit.ScheduleSource
import de.kirchnerm.hielos.widget.WidgetUpdater
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.withContext
import java.io.File
import java.time.Duration
import java.time.Instant

/** Hält den aktuellen Plan: sofort aus dem Zwischenspeicher, dann frisch aus dem Netz. */
class ScheduleStore private constructor(private val app: Context) {
    data class State(
        val schedule: Schedule? = null,
        val lastFetch: Instant? = null,
        val lastError: String? = null,
        val isLoading: Boolean = false,
    )

    private val cache = ScheduleCache(File(app.filesDir, "schedule.json"))
    private val _state: MutableStateFlow<State>
    val state: StateFlow<State>
    private val loading = Mutex()

    init {
        val cached = cache.load()
        _state = MutableStateFlow(State(schedule = cached, lastFetch = if (cached == null) null else cache.savedAt))
        state = _state.asStateFlow()
    }

    val schedule: Schedule? get() = _state.value.schedule

    /** Lädt neu, wenn der Plan älter ist als [maxAge] (oder fehlt). */
    suspend fun refreshIfNeeded(maxAge: Duration = MAX_AGE) {
        val last = _state.value.lastFetch
        if (last != null && Duration.between(last, Instant.now()) < maxAge) return
        refresh()
    }

    /** Lädt den Plan aus dem Netz. Gibt `true` zurück, wenn das geklappt hat. */
    suspend fun refresh(): Boolean {
        if (!loading.tryLock()) return false
        _state.update { it.copy(isLoading = true) }
        try {
            val (schedule, text) = withContext(Dispatchers.IO) {
                ScheduleSource.fetch().also { cache.save(it.second) }
            }
            _state.update { State(schedule = schedule, lastFetch = Instant.now(), lastError = null) }
            Hints.reschedule(app)
            WidgetUpdater.updateAll(app)
            return true
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: ScheduleError) {
            _state.update { it.copy(lastError = e.message, isLoading = false) }
        } catch (e: Exception) {
            _state.update { it.copy(lastError = "Der Plan konnte nicht geladen werden. Bist du online?", isLoading = false) }
        } finally {
            _state.update { it.copy(isLoading = false) }
            loading.unlock()
        }
        return false
    }

    companion object {
        /** Nach dieser Zeit wird beim Öffnen der App neu geladen. */
        val MAX_AGE: Duration = Duration.ofMinutes(30)

        @Volatile private var instance: ScheduleStore? = null

        fun get(context: Context): ScheduleStore =
            instance ?: synchronized(this) {
                instance ?: ScheduleStore(context.applicationContext).also { instance = it }
            }
    }
}
