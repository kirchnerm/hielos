package de.kirchnerm.hielos.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import de.kirchnerm.hielos.AppClock
import de.kirchnerm.hielos.ScheduleStore
import de.kirchnerm.hielos.kit.HielosFormat
import de.kirchnerm.hielos.kit.Mood
import de.kirchnerm.hielos.kit.Schedule
import de.kirchnerm.hielos.kit.status
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime

// Gegenstück zu Hielos/QueryView.swift.

private enum class DayChoice(val label: String) { TODAY("Heute"), TOMORROW("Morgen"), OTHER("Datum") }

/** „Was ist heute/morgen/am … um … Uhr offen?“ */
@Composable
fun QueryScreen() {
    val store = ScheduleStore.get(LocalContext.current)
    val state by store.state.collectAsState()
    val schedule = state.schedule ?: return NoScheduleView()
    QueryContent(schedule) { store.refresh() }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun QueryContent(schedule: Schedule, onRefresh: suspend () -> Unit) {
    val format = HielosFormat(schedule.zone)
    val now = AppClock.now()
    val today = schedule.dayOf(now)

    var dayChoice by rememberSaveable { mutableStateOf(DayChoice.TODAY) }
    var otherDay by rememberSaveable { mutableStateOf(today) }
    var time by rememberSaveable { mutableStateOf(now.atZone(schedule.zone).toLocalTime().withSecond(0).withNano(0)) }
    var pickingDate by rememberSaveable { mutableStateOf(false) }
    var pickingTime by rememberSaveable { mutableStateOf(false) }

    val day = when (dayChoice) {
        DayChoice.TODAY -> today
        DayChoice.TOMORROW -> today.plusDays(1)
        DayChoice.OTHER -> otherDay
    }
    // Datum + Uhrzeit, in der Zeitzone der Halle.
    val moment = LocalDateTime.of(day, time).atZone(schedule.zone).toInstant()
    val status = schedule.status(moment, openFirst = true)
    val mood = Mood.overall(status, moment)

    Screen(onRefresh = { onRefresh() }) {
        // Eine Zeile, solange sie passt – dafür darf die Schrift etwas kleiner werden.
        // Bei sehr großer Schrift zwei Zeilen.
        Box(Modifier.padding(start = 6.dp, end = 6.dp, top = 12.dp).semantics { heading() }) {
            FitTitle(
                "Wann willst du aufs Eis?",
                style = brand(Type.largeTitle).copy(color = Brand.p.ink, lineHeight = 40.sp),
                minSize = 26.sp,
            )
        }

        Card(Modifier.padding(top = 16.dp), padding = PaddingValues(start = 10.dp, end = 10.dp, top = 10.dp, bottom = 8.dp)) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                SegmentPicker(DayChoice.entries, dayChoice, { dayChoice = it }, { it.label })
                if (dayChoice == DayChoice.OTHER) {
                    PickerRow("Datum", format.date(LocalDateTime.of(otherDay, LocalTime.NOON).atZone(schedule.zone).toInstant())) {
                        pickingDate = true
                    }
                }
                PickerRow("Uhrzeit", "%02d:%02d".format(time.hour, time.minute)) { pickingTime = true }
            }
        }

        HeroCard(
            dateLine = "${format.date(moment)} · ${format.time(moment)} Uhr",
            mood = mood,
            greeting = format.greeting(mood),
            summary = format.summary(status, moment),
            cubitoSize = 136.dp,
            modifier = Modifier.padding(top = 4.dp),
        )

        // Für einen Tag ohne Plan sagt die Kopfkarte alles.
        if (schedule.covers(moment)) {
            Column(Modifier.padding(top = 14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                for (s in status) AreaCard(s, moment, format)
            }
            SectionTitle("Tagesplan")
            Card(padding = PaddingValues(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 14.dp)) {
                DayPlan(schedule, day, marker = moment, showsTimes = true)
            }
        }

        SourceFooter()
    }

    if (pickingDate) {
        val first = minOf(schedule.firstDay ?: today, today)
        val last = maxOf(schedule.lastDay ?: today, today)
        val pickerState = rememberDatePickerState(
            initialSelectedDateMillis = otherDay.utcMillis(),
            yearRange = first.year..last.year,
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean {
                    val d = LocalDate.ofEpochDay(Math.floorDiv(utcTimeMillis, 86_400_000L))
                    return d in first..last
                }

                override fun isSelectableYear(year: Int) = year in first.year..last.year
            },
        )
        DatePickerDialog(
            onDismissRequest = { pickingDate = false },
            confirmButton = {
                TextButton(onClick = {
                    pickerState.selectedDateMillis?.let { otherDay = LocalDate.ofEpochDay(Math.floorDiv(it, 86_400_000L)) }
                    pickingDate = false
                }) { Text("Fertig") }
            },
            dismissButton = { TextButton(onClick = { pickingDate = false }) { Text("Abbrechen") } },
        ) {
            DatePicker(pickerState, showModeToggle = false)
        }
    }

    if (pickingTime) {
        val pickerState = rememberTimePickerState(initialHour = time.hour, initialMinute = time.minute, is24Hour = true)
        AlertDialog(
            onDismissRequest = { pickingTime = false },
            confirmButton = {
                TextButton(onClick = {
                    time = LocalTime.of(pickerState.hour, pickerState.minute)
                    pickingTime = false
                }) { Text("Fertig") }
            },
            dismissButton = { TextButton(onClick = { pickingTime = false }) { Text("Abbrechen") } },
            text = { TimePicker(pickerState) },
        )
    }
}

/** Beschriftung links, gewählter Wert als Knopf rechts – wie die kompakten Auswahlfelder auf dem iPhone. */
@Composable
private fun PickerRow(label: String, value: String, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 44.dp).padding(start = 10.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = brand(Type.callout, Type.bold), color = Brand.p.ink, modifier = Modifier.weight(1f))
        Text(
            value,
            style = brand(Type.callout, Type.heavy),
            color = Brand.p.ink,
            modifier = Modifier
                .clip(RoundedCornerShape(10.dp))
                .background(Brand.p.well)
                .clickable(role = Role.Button, onClickLabel = "$label ändern", onClick = onClick)
                .padding(horizontal = 12.dp, vertical = 7.dp),
        )
    }
}

private fun LocalDate.utcMillis(): Long = toEpochDay() * 86_400_000L
