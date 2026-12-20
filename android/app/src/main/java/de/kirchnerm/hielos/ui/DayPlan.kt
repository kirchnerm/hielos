package de.kirchnerm.hielos.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import de.kirchnerm.hielos.kit.HielosFormat
import de.kirchnerm.hielos.kit.OpenInterval
import de.kirchnerm.hielos.kit.Schedule
import de.kirchnerm.hielos.kit.intervals
import java.time.Instant
import java.time.LocalDate

// Gegenstück zu Hielos/DayPlan.swift.

private const val FIRST_HOUR = 7f
private const val LAST_HOUR = 23f

/** Tagesplan aller Flächen als Balken von 7 bis 23 Uhr, wie auf dem Wochenplan der Halle. */
@Composable
fun DayPlan(schedule: Schedule, day: LocalDate, marker: Instant?, showsTimes: Boolean = false) {
    val format = HielosFormat(schedule.zone)
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        for (area in schedule.areas) {
            val intervals = schedule.intervals(area, day)
            Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(5.dp)) {
                Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(area.name, style = brand(Type.footnote, Type.heavy), color = Brand.p.ink)
                    if (showsTimes) {
                        Spacer(Modifier.weight(1f))
                        BasicText(
                            if (intervals.isEmpty()) "geschlossen"
                            else intervals.joinToString(", ") { "${format.time(it.start)}–${format.time(it.end)}" },
                            style = brand(Type.caption, Type.bold).copy(color = Brand.p.inkSoft, textAlign = TextAlign.End),
                            maxLines = 1,
                            autoSize = TextAutoSize.StepBased(minFontSize = 8.sp, maxFontSize = Type.caption),
                        )
                    }
                }
                DayBar(intervals, schedule, day, marker)
            }
        }
        HourScale(Modifier.padding(top = 0.dp))
    }
}

/** Ein Tagesbalken; offene Zeiten in Planblau, optional mit roter Markierung. */
@Composable
fun DayBar(intervals: List<OpenInterval>, schedule: Schedule, day: LocalDate, marker: Instant?) {
    val track = Brand.p.track
    val segment = Brand.p.segment
    val start = schedule.startOfDay(day)
    fun fraction(t: Instant): Float {
        val hours = (t.epochSecond - start.epochSecond) / 3600f
        return ((hours - FIRST_HOUR) / (LAST_HOUR - FIRST_HOUR)).coerceIn(0f, 1f)
    }
    Canvas(Modifier.fillMaxWidth().height(14.dp).decorative()) {
        val w = size.width
        val h = size.height
        val r = CornerRadius(h / 2)
        drawRoundRect(track, cornerRadius = r)
        for (iv in intervals) {
            val x0 = fraction(iv.start) * w
            val x1 = fraction(iv.end) * w
            drawRoundRect(segment, topLeft = Offset(x0, 0f), size = Size(maxOf(4.dp.toPx(), x1 - x0), h), cornerRadius = r)
        }
        if (marker != null && schedule.dayOf(marker) == day) {
            val mw = 3.dp.toPx()
            val extra = 4.dp.toPx()
            drawRoundRect(
                Brand.schalrot,
                topLeft = Offset(fraction(marker) * w - mw / 2, -extra),
                size = Size(mw, h + 2 * extra),
                cornerRadius = CornerRadius(mw / 2),
            )
        }
    }
}

/** Beschriftung unter den Tagesbalken. */
@Composable
fun HourScale(modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth().decorative(), horizontalArrangement = Arrangement.SpaceBetween) {
        for (h in listOf(7, 11, 15, 19, 23)) {
            Text("$h", style = brand(Type.caption2, Type.bold), color = Brand.p.inkSoft)
        }
    }
}
