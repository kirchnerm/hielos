package de.kirchnerm.hielos.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.background
import androidx.glance.color.ColorProvider
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import de.kirchnerm.hielos.MainActivity
import de.kirchnerm.hielos.R
import de.kirchnerm.hielos.ScheduleStore
import de.kirchnerm.hielos.kit.HielosFormat
import de.kirchnerm.hielos.kit.Mood
import de.kirchnerm.hielos.kit.Schedule
import de.kirchnerm.hielos.kit.changes
import de.kirchnerm.hielos.kit.nextWidgetUpdate
import de.kirchnerm.hielos.kit.status
import de.kirchnerm.hielos.ui.DarkPalette
import de.kirchnerm.hielos.ui.LightPalette
import de.kirchnerm.hielos.ui.cubitoRes
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.time.Duration
import java.time.Instant
import de.kirchnerm.hielos.ui.Brand as B

// Gegenstück zu HielosWidget/ und Shared/WidgetViews.swift.

/** Älter als das: das Widget lädt den Plan selbst nach. */
private val MAX_CACHE_AGE: Duration = Duration.ofHours(6)

/** Wird bei jedem Takt neu gesetzt, damit Glance neu zeichnet (die Uhr steht nicht im Zustand). */
private val TICK = longPreferencesKey("tick")

/** Ab dieser Breite zeigt das Widget Cubito (wie das mittlere Widget auf dem iPhone). */
private val MEDIUM_WIDTH = 250.dp

/** Jetzt offen: klein alle Flächen mit „bis 22:00“ / „ab 17:45“, mittel dazu Cubito und die nächste Änderung. */
class HielosWidget : GlanceAppWidget() {
    // Exakt statt in Stufen: Cubito und die Texte richten sich nach der echten Größe.
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val store = ScheduleStore.get(context)
        // Plan aus dem Speicher der App; ist er alt oder fehlt, selbst aus dem Netz laden.
        store.refreshIfNeeded(MAX_CACHE_AGE)
        WidgetTicker.schedule(context)
        provideContent {
            currentState<Preferences>()[TICK] // liest den Takt, damit jeder Takt neu zeichnet
            val state by store.state.collectAsState()
            WidgetContent(state.schedule, Instant.now())
        }
    }
}

class HielosWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = HielosWidget()

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        WidgetTicker.schedule(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        WidgetTicker.cancel(context)
    }
}

object WidgetUpdater {
    /** Alle Widgets neu zeichnen. */
    suspend fun updateAll(context: Context) {
        val manager = GlanceAppWidgetManager(context)
        val ids = manager.getGlanceIds(HielosWidget::class.java)
        val tick = System.currentTimeMillis()
        for (id in ids) {
            updateAppWidgetState(context, id) { it[TICK] = tick }
            HielosWidget().update(context, id)
        }
    }
}

/**
 * Takt für die Widgets: Statt einer Zeitleiste wie auf dem iPhone ein Wecker auf die nächste volle
 * Minute (Öffnungen und Schließungen liegen immer auf vollen Minuten). Ein ungenauer Wecker darf sich
 * um bis zu drei Viertel seines Vorlaufs verspäten – bei einer Minute also um Sekunden, bei fünf
 * schon um Minuten. Der Wecker weckt das Telefon nicht: Bei dunklem Bildschirm kostet er nichts,
 * beim Einschalten kommt er sofort.
 */
object WidgetTicker {
    private fun pending(context: Context) = PendingIntent.getBroadcast(
        context, 1, Intent(context, WidgetTickReceiver::class.java),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun schedule(context: Context) {
        val app = context.applicationContext
        scope.launch {
            val hasWidgets = GlanceAppWidgetManager(app).getGlanceIds(HielosWidget::class.java).isNotEmpty()
            if (!hasWidgets) {
                cancel(app)
                return@launch
            }
            val at = nextWidgetUpdate(ScheduleStore.get(app).schedule, Instant.now(), Duration.ofMinutes(1))
            app.getSystemService(AlarmManager::class.java).set(AlarmManager.RTC, at.toEpochMilli(), pending(app))
        }
    }

    fun cancel(context: Context) {
        context.getSystemService(AlarmManager::class.java).cancel(pending(context))
    }

    internal val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
}

class WidgetTickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val result = goAsync()
        WidgetTicker.scope.launch {
            try {
                WidgetUpdater.updateAll(context.applicationContext)
                WidgetTicker.schedule(context.applicationContext)
            } finally {
                result.finish()
            }
        }
    }
}

// ---- Ansichten ----

private fun dayNight(light: Color, dark: Color) = ColorProvider(day = light, night = dark)

private val card = dayNight(LightPalette.card, DarkPalette.card)
private val ink = dayNight(LightPalette.ink, DarkPalette.ink)
private val inkSoft = dayNight(LightPalette.inkSoft, DarkPalette.inkSoft)
private val dotOpen = dayNight(LightPalette.dotOpen, DarkPalette.dotOpen)
private val dotOff = dayNight(LightPalette.dotOff, DarkPalette.dotOff)

/** Uhrzeit neben dem Punkt: auf Weiß bleibt sie dunkel (Gelb wäre unlesbar), dunkel trägt sie die Farbe. */
private val openText = dayNight(LightPalette.ink, B.eisgruen)
private val closingText = dayNight(LightPalette.ink, B.flutlicht)

private fun fixed(c: Color) = ColorProvider(c)

private fun style(size: TextUnit, color: ColorProvider, bold: Boolean = true) =
    TextStyle(fontSize = size, fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal, color = color)

@Composable
private fun WidgetContent(schedule: Schedule?, now: Instant) {
    val medium = LocalSize.current.width >= MEDIUM_WIDTH
    val open = GlanceModifier.clickable(actionStartActivity<MainActivity>())
    if (schedule == null || !schedule.covers(now)) {
        NoPlan(medium, hasSchedule = schedule != null, modifier = open)
    } else if (medium) {
        MediumView(schedule, now, open)
    } else {
        SmallView(schedule, now, open)
    }
}

/** Statuspunkt: grün heißt offen, gelb „macht gleich zu“. */
@Composable
private fun Dot(mood: Mood, size: Int) {
    val color = when (mood) {
        Mood.OPEN -> dotOpen
        Mood.LAST_ROUND -> fixed(B.flutlicht)
        else -> dotOff
    }
    Image(
        ImageProvider(R.drawable.widget_dot),
        contentDescription = null,
        colorFilter = ColorFilter.tint(color),
        modifier = GlanceModifier.size(size.dp),
    )
}

@Composable
private fun Wordmark() {
    Image(
        ImageProvider(R.drawable.wordmark),
        contentDescription = "Eis gude!",
        contentScale = ContentScale.Fit,
        modifier = GlanceModifier.height(18.dp).width(66.dp),
    )
}

/** Kurznamen für enge Stellen, wie im Sperrbildschirm-Widget des iPhones. */
private fun shortName(id: String, name: String): String = when (id) {
    "grosse-halle" -> "Gr. Halle"
    "kleine-halle" -> "Kl. Halle"
    "aussenring" -> "Ring"
    "aussenflaeche" -> "Außenfl."
    else -> name
}

/** Klein: Karte wie in der App, alle Flächen mit „bis 22:00“ / „ab 17:45“, über die Höhe verteilt. */
@Composable
private fun SmallView(schedule: Schedule, now: Instant, modifier: GlanceModifier) {
    val format = HielosFormat(schedule.zone)
    // Volle Namen nur, wenn das Widget breit genug ist.
    val roomy = LocalSize.current.width >= 180.dp
    Column(
        modifier.fillMaxSize().background(card).cornerRadius(22.dp).padding(horizontal = 12.dp, vertical = 12.dp),
    ) {
        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Wordmark()
            Spacer(GlanceModifier.defaultWeight())
            Text(format.time(now), style = style(11.sp, inkSoft))
        }
        Spacer(GlanceModifier.height(6.dp))
        for (status in schedule.status(now, openFirst = true)) {
            val mood = status.state.mood(now)
            Row(GlanceModifier.fillMaxWidth().defaultWeight(), verticalAlignment = Alignment.CenterVertically) {
                Dot(mood, 7)
                Spacer(GlanceModifier.width(4.dp))
                Text(
                    if (roomy) status.area.name else shortName(status.area.id, status.area.name),
                    style = style(11.sp, ink),
                    maxLines = 1,
                    modifier = GlanceModifier.defaultWeight(),
                )
                Text(
                    format.short(status.state, now),
                    style = style(
                        11.sp,
                        when (mood) {
                            Mood.OPEN -> openText
                            Mood.LAST_ROUND -> closingText
                            else -> inkSoft
                        },
                    ),
                    maxLines = 1,
                )
            }
        }
    }
}

/** Mittel: Nachtblau, die Bühne für Cubito – sein Gruß, alle Flächen und die nächste Änderung. */
@Composable
private fun MediumView(schedule: Schedule, now: Instant, modifier: GlanceModifier) {
    val format = HielosFormat(schedule.zone)
    val status = schedule.status(now, openFirst = true)
    val mood = Mood.overall(status, now)
    val next = schedule.changes(now, Duration.ofHours(12)).firstOrNull()
    val size = LocalSize.current
    // Cubito wächst mit der Höhe des Widgets; bei knapper Breite fällt der Countdown der letzten Zeile weg.
    val cubito = (size.height - 16.dp).coerceIn(84.dp, 140.dp)
    val roomy = size.width >= 400.dp
    Row(
        modifier.fillMaxSize().background(B.nacht).cornerRadius(22.dp).padding(start = 6.dp, end = 14.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Image(ImageProvider(cubitoRes(mood)), contentDescription = null, modifier = GlanceModifier.size(cubito))
        Spacer(GlanceModifier.width(6.dp))
        Column(GlanceModifier.defaultWeight()) {
            Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    format.greeting(mood),
                    style = style(19.sp, fixed(if (mood == Mood.OPEN || mood == Mood.LAST_ROUND) B.flutlicht else B.onNight)),
                    maxLines = 1,
                    modifier = GlanceModifier.defaultWeight(),
                )
                Text(format.time(now), style = style(11.sp, fixed(B.onNightSoft)))
            }
            Spacer(GlanceModifier.height(4.dp))
            for (s in status) {
                val m = s.state.mood(now)
                Row(GlanceModifier.fillMaxWidth().padding(bottom = 3.dp), verticalAlignment = Alignment.CenterVertically) {
                    Dot(m, 8)
                    Spacer(GlanceModifier.width(6.dp))
                    Text(s.area.name, style = style(12.sp, fixed(B.onNight)), maxLines = 1, modifier = GlanceModifier.defaultWeight())
                    Text(
                        format.short(s.state, now),
                        style = style(
                            12.sp,
                            fixed(
                                when (m) {
                                    Mood.OPEN -> B.eisgruen
                                    Mood.LAST_ROUND -> B.flutlicht
                                    else -> B.onNightSoft
                                },
                            ),
                        ),
                        maxLines = 1,
                    )
                }
            }
            if (next != null) {
                Text(
                    if (roomy) format.change(next, now) else format.changeTitle(next),
                    style = style(11.sp, fixed(B.onNightSoft)),
                    maxLines = 1,
                )
            }
        }
    }
}

/** Kein Plan geladen oder für heute keiner online. */
@Composable
private fun NoPlan(medium: Boolean, hasSchedule: Boolean, modifier: GlanceModifier) {
    val text = if (hasSchedule) "Für heute ist noch kein Plan online." else "Noch kein Plan geladen – App öffnen."
    if (medium) {
        Row(
            modifier.fillMaxSize().background(B.nacht).cornerRadius(22.dp).padding(start = 6.dp, end = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Image(ImageProvider(R.drawable.cubito_kein_plan), contentDescription = null, modifier = GlanceModifier.size(108.dp))
            Spacer(GlanceModifier.width(8.dp))
            Column(GlanceModifier.defaultWeight()) {
                Text("Kein Plan.", style = style(19.sp, fixed(B.onNight)))
                Text(text, style = style(12.sp, fixed(B.onNightSoft)))
            }
        }
    } else {
        Column(modifier.fillMaxSize().background(card).cornerRadius(22.dp).padding(14.dp)) {
            Wordmark()
            Spacer(GlanceModifier.height(6.dp))
            Text("Kein Plan.", style = style(15.sp, ink))
            Text(text, style = style(12.sp, inkSoft, bold = false))
        }
    }
}
