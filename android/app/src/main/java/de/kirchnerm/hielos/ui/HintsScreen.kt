package de.kirchnerm.hielos.ui

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.LifecycleResumeEffect
import de.kirchnerm.hielos.Hints
import de.kirchnerm.hielos.R
import de.kirchnerm.hielos.ScheduleStore
import de.kirchnerm.hielos.kit.Area
import de.kirchnerm.hielos.kit.HielosFormat
import de.kirchnerm.hielos.kit.Mood
import de.kirchnerm.hielos.kit.NotificationSettings
import de.kirchnerm.hielos.kit.Schedule
import de.kirchnerm.hielos.kit.capitalizedFirst
import java.time.Instant

// Gegenstück zu Hielos/HintsView.swift.

/** Einstellungen für lokale Hinweise („Außenfläche öffnet in 30 Min.“) und Vorschau. */
@Composable
fun HintsScreen() {
    val context = LocalContext.current
    val store = ScheduleStore.get(context)
    val state by store.state.collectAsState()
    val schedule = state.schedule ?: return NoScheduleView()
    HintsContent(schedule)
}

@Composable
private fun HintsContent(schedule: Schedule) {
    val context = LocalContext.current
    val settings by Hints.settings.collectAsState()
    val planned by Hints.planned.collectAsState()
    val format = HielosFormat(schedule.zone)
    val now = Instant.now()
    val isEnabled = settings.isEnabled

    // Ob Mitteilungen erlaubt sind, kann sich in den Einstellungen ändern: beim Zurückkommen neu prüfen.
    var resumes by remember { mutableIntStateOf(0) }
    LifecycleResumeEffect(Unit) {
        resumes++
        onPauseOrDispose { }
    }
    val isDenied = remember(resumes, settings) { !Hints.isAllowed(context) }
    val isPunctual = remember(resumes) { Hints.canBePunctual(context) }
    val askPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        resumes++
        Hints.reschedule(context)
    }

    fun toggle(area: Area, on: Boolean) {
        val ids = if (on) settings.areaIds + area.id else settings.areaIds - area.id
        Hints.update(context, settings.copy(areaIds = ids))
        // Fragt beim ersten Einschalten nach der Erlaubnis.
        if (on && Hints.needsPermissionRequest(context)) askPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    Screen {
        Row(Modifier.padding(start = 6.dp, top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    "Cubito sagt\nBescheid.",
                    style = brand(Type.largeTitle),
                    color = Brand.p.ink,
                    modifier = Modifier.semantics { heading() },
                )
                Text("Eine Mitteilung, bevor eine Fläche aufmacht.", style = brand(Type.callout), color = Brand.p.inkSoft)
            }
            Cubito(Mood.SOON, Modifier.size(156.dp).offset(x = 10.dp))
        }

        if (isDenied && isEnabled) {
            Card(Modifier.padding(top = 14.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(painterResource(R.drawable.ic_bell_off), null, tint = Brand.p.ink, modifier = Modifier.size(20.dp))
                    Text(
                        "Mitteilungen sind für „Eis gude!“ in den Android-Einstellungen ausgeschaltet.",
                        style = brand(Type.callout, Type.bold),
                        color = Brand.p.ink,
                    )
                }
                Gap(10.dp)
                PillButton("Einstellungen öffnen") {
                    context.startActivity(
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName),
                    )
                }
            }
        }

        if (isEnabled && !isDenied && !isPunctual) {
            Card(Modifier.padding(top = 14.dp)) {
                Text(
                    "Auf die Minute genau?",
                    style = brand(Type.callout, Type.heavy),
                    color = Brand.p.ink,
                )
                Text(
                    "Ohne die Erlaubnis „Wecker & Erinnerungen“ kommt ein Hinweis bis zu 5 Minuten früher oder später.",
                    style = brand(Type.footnote),
                    color = Brand.p.inkSoft,
                )
                Gap(10.dp)
                PillButton("Erlauben") {
                    context.startActivity(
                        Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:${context.packageName}")),
                    )
                }
            }
        }

        SectionTitle("Melden, wenn öffnet")
        Card(padding = PaddingValues(horizontal = 14.dp)) {
            Rows(schedule.areas) { area ->
                val on = area.id in settings.areaIds
                Row(
                    Modifier
                        .fillMaxWidth()
                        .heightIn(min = 56.dp)
                        .toggleable(value = on, role = Role.Switch) { toggle(area, it) },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    AreaGlyph(area.id, null, Modifier.size(40.dp, 30.dp))
                    Text(area.name, style = brand(Type.headline, Type.heavy), color = Brand.p.ink, modifier = Modifier.weight(1f))
                    Switch(
                        checked = on,
                        onCheckedChange = null,
                        colors = SwitchDefaults.colors(
                            checkedTrackColor = Brand.flutlicht,
                            checkedThumbColor = Brand.nacht,
                            checkedBorderColor = Brand.flutlicht,
                        ),
                    )
                }
            }
        }

        SectionTitle("Wie lange vorher?")
        SegmentPicker(
            options = NotificationSettings.LEAD_OPTIONS,
            selection = settings.leadMinutes,
            onSelect = { Hints.update(context, settings.copy(leadMinutes = it)) },
            label = ::leadText,
            well = Brand.p.card,
            enabled = isEnabled,
            modifier = Modifier.alpha(if (isEnabled) 1f else 0.5f),
        )

        if (isEnabled) {
            SectionTitle("Als Nächstes")
            Card(padding = if (planned.isEmpty()) PaddingValues(14.dp) else PaddingValues(horizontal = 14.dp, vertical = 3.dp)) {
                if (planned.isEmpty()) {
                    Text(
                        "Im aktuellen Plan keine weiteren Öffnungen.",
                        style = brand(Type.callout, Type.bold),
                        color = Brand.p.inkSoft,
                    )
                } else {
                    Rows(planned.take(5)) { item ->
                        Row(
                            Modifier.fillMaxWidth().padding(vertical = 11.dp).semantics(mergeDescendants = true) {},
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            IconBadge(R.drawable.ic_bell)
                            Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                                Text(item.title, style = brand(Type.callout, Type.heavy), color = Brand.p.ink)
                                Text(
                                    "${format.day(item.fireDate, now).capitalizedFirst()} ${format.moment(item.fireDate, item.fireDate)} Uhr",
                                    style = brand(Type.footnote),
                                    color = Brand.p.inkSoft,
                                )
                            }
                        }
                    }
                }
            }
        }

        Text(
            "Hinweise beruhen auf dem zuletzt geladenen Plan. Die App lädt ihn beim Öffnen und im Hintergrund neu – " +
                "wann genau, entscheidet Android. Kurzfristige Änderungen der Halle können deshalb fehlen, " +
                "und im Stromsparmodus kommt ein Hinweis manchmal ein paar Minuten später.",
            style = brand(Type.caption),
            color = Brand.p.inkSoft,
            modifier = Modifier.padding(start = 6.dp, end = 6.dp, top = 16.dp),
        )
    }
}

/** Die Überschrift fragt „Wie lange vorher?“ – die Knöpfe antworten kurz. */
private fun leadText(minutes: Int): String = when (minutes) {
    0 -> "bei Öffnung"
    60 -> "1 Std."
    else -> "$minutes Min."
}
