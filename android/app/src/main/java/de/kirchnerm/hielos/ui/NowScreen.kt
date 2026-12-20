package de.kirchnerm.hielos.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import de.kirchnerm.hielos.AppClock
import de.kirchnerm.hielos.ScheduleStore
import de.kirchnerm.hielos.kit.HielosFormat
import de.kirchnerm.hielos.kit.Mood
import de.kirchnerm.hielos.kit.Schedule
import de.kirchnerm.hielos.kit.changes
import de.kirchnerm.hielos.kit.planDay
import de.kirchnerm.hielos.kit.status
import kotlinx.coroutines.delay
import java.time.Instant

// Gegenstück zu Hielos/NowView.swift.

/** Die Uhr der Ansichten, im Minutentakt. */
@Composable
fun minuteClock(): Instant {
    val now by produceState(AppClock.now()) {
        while (true) {
            val t = AppClock.now()
            value = t
            delay(60_000L - t.toEpochMilli() % 60_000L + 50)
        }
    }
    return now
}

/** „Was ist jetzt offen, wie lange noch, was passiert in der nächsten halben Stunde?“ */
@Composable
fun NowScreen() {
    val store = ScheduleStore.get(LocalContext.current)
    val state by store.state.collectAsState()
    val schedule = state.schedule ?: return NoScheduleView()
    NowContent(schedule, minuteClock()) { store.refresh() }
}

@Composable
private fun NowContent(schedule: Schedule, now: Instant, onRefresh: suspend () -> Unit) {
    val format = HielosFormat(schedule.zone)
    val status = schedule.status(now, openFirst = true)
    val mood = Mood.overall(status, now)
    val changes = schedule.changes(now, Mood.WINDOW)
    // Ist heute nichts mehr offen, hilft der Plan von morgen mehr.
    val day = schedule.planDay(now)

    Screen(onRefresh = { onRefresh() }) {
        HeroCard(
            dateLine = "${format.date(now)} · ${format.time(now)} Uhr",
            mood = mood,
            greeting = format.greeting(mood),
            summary = format.summary(status, now),
            modifier = Modifier.padding(top = 8.dp),
        )

        // Tag ohne Plan: Die Kopfkarte sagt alles – vier gleiche Karten darunter wären nur Lärm.
        if (mood != Mood.UNKNOWN) {
            Column(Modifier.padding(top = 14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                for (s in status) AreaCard(s, now, format)
            }

            SectionTitle("Nächste 30 Minuten")
            // Zeilen bringen ihren eigenen Abstand mit; die Karte polstert dann nur seitlich.
            Card(padding = if (changes.isEmpty()) PaddingValues(14.dp) else PaddingValues(horizontal = 14.dp, vertical = 3.dp)) {
                if (changes.isEmpty()) {
                    Text(
                        "Bleibt alles, wie es ist.",
                        style = brand(Type.callout, Type.bold),
                        color = Brand.p.inkSoft,
                        modifier = Modifier.padding(vertical = 1.dp),
                    )
                } else {
                    Rows(changes) { ChangeRow(it, now, format) }
                }
            }
        }

        if (schedule.covers(day)) {
            SectionTitle(format.dayTitle(schedule.startOfDay(day), now))
            Card(padding = PaddingValues(start = 16.dp, end = 16.dp, top = 18.dp, bottom = 14.dp)) {
                DayPlan(schedule, day, marker = now)
            }
        }

        SourceFooter()
    }
}
