package de.kirchnerm.hielos

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import de.kirchnerm.hielos.kit.Area
import de.kirchnerm.hielos.kit.NotificationPlanner
import de.kirchnerm.hielos.kit.NotificationSettings
import de.kirchnerm.hielos.kit.OpenInterval
import de.kirchnerm.hielos.kit.PlannedNotification
import de.kirchnerm.hielos.widget.WidgetTicker
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.Duration
import java.time.Instant

/**
 * Lokale Hinweise („Außenfläche öffnet in 30 Min.“): Einstellungen, Erlaubnis und Wecker.
 *
 * Android kennt keine im Voraus eingeplanten Mitteilungen wie iOS. Die App merkt sich deshalb die
 * geplanten Hinweise und stellt einen einzigen Wecker auf den nächsten; der [HintReceiver] zeigt ihn
 * an und stellt den Wecker auf den übernächsten.
 *
 * Minutengenau klingelt der Wecker nur mit der Erlaubnis „Wecker & Erinnerungen“ (ab Android 14 von
 * Haus aus aus). Ohne sie gibt die App Android ein Fenster von ±5 Minuten um den Zeitpunkt – ein
 * gewöhnlicher ungenauer Wecker dürfte sich bis zu einer Stunde verspäten. „in … Min.“ rechnet
 * immer ab dem echten Zeitpunkt.
 */
object Hints {
    const val CHANNEL = "oeffnungen"
    private const val PREFS = "hints"
    private const val KEY_SETTINGS = "settings"
    private const val KEY_PLANNED = "planned"
    private const val KEY_SHOWN = "shown"

    /**
     * Halbe Breite des Weckerfensters ohne genaue Wecker. So viel früher darf ein Hinweis auch kommen,
     * wenn der Wecker ohnehin gerade klingelt – sonst klingelte er im Fenster gleich noch einmal.
     */
    private val SLACK: Duration = Duration.ofMinutes(5)

    @Serializable
    private data class Stored(
        val id: String,
        val fireAt: Long,
        val start: Long,
        val end: Long,
        val areaId: String,
        val areaName: String,
        val leadMinutes: Int,
        val title: String,
        val body: String,
    )

    private val json = Json { ignoreUnknownKeys = true }

    private val _settings = MutableStateFlow(NotificationSettings())
    val settings: StateFlow<NotificationSettings> = _settings.asStateFlow()

    /** Was zuletzt eingeplant wurde (für die Vorschau). */
    private val _planned = MutableStateFlow<List<PlannedNotification>>(emptyList())
    val planned: StateFlow<List<PlannedNotification>> = _planned.asStateFlow()

    @Volatile private var loaded = false

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun load(context: Context) {
        if (loaded) return
        synchronized(this) {
            if (loaded) return
            prefs(context).getString(KEY_SETTINGS, null)?.let { text ->
                runCatching { json.decodeFromString<NotificationSettings>(text) }.getOrNull()?.let { _settings.value = it }
            }
            loaded = true
        }
    }

    fun createChannel(context: Context) {
        val channel = NotificationChannel(CHANNEL, "Öffnungen", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "Hinweis, bevor eine Eisfläche öffnet"
        }
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }

    fun update(context: Context, settings: NotificationSettings) {
        load(context)
        if (settings == _settings.value) return
        _settings.value = settings
        prefs(context).edit().putString(KEY_SETTINGS, json.encodeToString(settings)).apply()
        reschedule(context)
    }

    /** Dürfen Mitteilungen erscheinen? (Ab Android 13 fragt die App beim ersten Einschalten.) */
    fun isAllowed(context: Context): Boolean = NotificationManagerCompat.from(context).areNotificationsEnabled()

    /** Darf die App minutengenaue Wecker stellen? */
    fun canBePunctual(context: Context): Boolean =
        Build.VERSION.SDK_INT < 31 || context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()

    fun needsPermissionRequest(context: Context): Boolean =
        Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED

    /** Plant alle Hinweise anhand des aktuellen Plans und der Einstellungen neu. */
    fun reschedule(context: Context) {
        load(context)
        val app = context.applicationContext
        // Was schon fällig ist (der Wecker kann sich verspäten), nicht beim Neuplanen verlieren.
        postDue(app)
        val schedule = ScheduleStore.get(app).schedule ?: return
        val next = NotificationPlanner.plan(schedule, _settings.value, Instant.now())
        _planned.value = next
        val stored = next.map {
            Stored(
                id = it.id, fireAt = it.fireDate.toEpochMilli(),
                start = it.opening.start.toEpochMilli(), end = it.opening.end.toEpochMilli(),
                areaId = it.area.id, areaName = it.area.name, leadMinutes = _settings.value.leadMinutes,
                title = it.title, body = it.body,
            )
        }
        prefs(app).edit().putString(KEY_PLANNED, json.encodeToString(stored)).apply()
        setAlarm(app, stored.firstOrNull()?.fireAt)
    }

    /** Vom Wecker aufgerufen: Fälliges anzeigen, Wecker auf den nächsten Hinweis stellen. */
    internal fun onAlarm(context: Context) {
        load(context)
        reschedule(context)
    }

    private fun storedList(context: Context): List<Stored> =
        prefs(context).getString(KEY_PLANNED, null)
            ?.let { runCatching { json.decodeFromString<List<Stored>>(it) }.getOrNull() }
            ?: emptyList()

    private fun postDue(context: Context) {
        val now = Instant.now()
        val prefs = prefs(context)
        val shown = prefs.getStringSet(KEY_SHOWN, emptySet())!!.toMutableSet()
        val due = storedList(context).filter {
            it.id !in shown && Instant.ofEpochMilli(it.fireAt) <= now + SLACK
        }
        if (due.isEmpty()) return
        val schedule = ScheduleStore.get(context).schedule
        for (item in due) {
            shown += item.id
            // Ist die Öffnung schon wieder vorbei, hilft der Hinweis nicht mehr.
            if (Instant.ofEpochMilli(item.end) <= now) continue
            val (title, body) = if (schedule != null) {
                val area = schedule.areas.firstOrNull { it.id == item.areaId } ?: Area(item.areaId, item.areaName)
                val opening = OpenInterval(area, Instant.ofEpochMilli(item.start), Instant.ofEpochMilli(item.end))
                NotificationPlanner.texts(schedule, opening, Duration.ofMinutes(item.leadMinutes.toLong()), maxOf(now, Instant.ofEpochMilli(item.fireAt)))
            } else {
                item.title to item.body
            }
            post(context, item.id, item.fireAt, title, body, item.areaId)
        }
        // Nur die IDs behalten, die noch im Plan stehen könnten.
        val keep = storedList(context).map { it.id }.toSet()
        prefs.edit().putStringSet(KEY_SHOWN, shown.filter { it in keep || it in due.map { d -> d.id } }.toSet()).apply()
    }

    private fun post(context: Context, id: String, at: Long, title: String, body: String, group: String) {
        if (!isAllowed(context)) return
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_cubito)
            .setColor(0xFF0B1D3F.toInt())
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setWhen(at)
            .setShowWhen(true)
            .setAutoCancel(true)
            .setContentIntent(open)
            .setGroup(group)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(id.hashCode(), notification)
        } catch (e: SecurityException) {
            // Erlaubnis zwischendurch entzogen.
        }
    }

    private fun setAlarm(context: Context, at: Long?) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        val pending = PendingIntent.getBroadcast(
            context, 0, Intent(context, HintReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        when {
            at == null -> alarms.cancel(pending)
            canBePunctual(context) -> alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            else -> {
                val start = maxOf(System.currentTimeMillis(), at - SLACK.toMillis())
                alarms.setWindow(AlarmManager.RTC_WAKEUP, start, 2 * SLACK.toMillis(), pending)
            }
        }
    }
}

/** Wecker für den nächsten Hinweis. */
class HintReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Hints.onAlarm(context)
    }
}

/** Nach Neustart, Update oder Zeitumstellung sind Wecker weg bzw. falsch: neu stellen. */
class RescheduleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Hints.reschedule(context)
        WidgetTicker.schedule(context)
        BackgroundRefresh.enqueue(context)
    }
}
