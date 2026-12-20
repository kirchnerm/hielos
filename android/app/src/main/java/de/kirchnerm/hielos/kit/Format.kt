package de.kirchnerm.hielos.kit

import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit

// Gegenstück zu HielosKit/Formatting.swift.

/** Deutsche Texte für Zeiten, Dauern und Zustände – immer in der Zeitzone der Halle. */
class HielosFormat(val zone: ZoneId) {
    private val weekdays = listOf("Mo.", "Di.", "Mi.", "Do.", "Fr.", "Sa.", "So.")

    private fun sameDay(a: Instant, b: Instant) = a.atZone(zone).toLocalDate() == b.atZone(zone).toLocalDate()

    /** „17:15“ */
    fun time(date: Instant): String {
        val z = date.atZone(zone)
        return "%02d:%02d".format(z.hour, z.minute)
    }

    /** „Fr. 04.12.“ */
    fun date(date: Instant): String {
        val z = date.atZone(zone)
        return "%s %02d.%02d.".format(weekdays[z.dayOfWeek.value - 1], z.dayOfMonth, z.monthValue)
    }

    /** „heute“, „morgen“ oder „Fr. 04.12.“ */
    fun day(date: Instant, relativeTo: Instant): String {
        val d0 = relativeTo.atZone(zone).toLocalDate()
        val d1 = date.atZone(zone).toLocalDate()
        return when (ChronoUnit.DAYS.between(d0, d1)) {
            0L -> "heute"
            1L -> "morgen"
            else -> date(date)
        }
    }

    /** „um 17:15“ (gleicher Tag) bzw. „morgen um 09:00“ / „Fr. 04.12. um 09:00“ */
    fun moment(date: Instant, relativeTo: Instant): String =
        if (sameDay(date, relativeTo)) "um ${time(date)}" else "${day(date, relativeTo)} um ${time(date)}"

    /**
     * „2 Std. 15 Min.“, „45 Min.“, „1 Std.“ – angefangene Minuten zählen voll.
     * Mit geschützten Leerzeichen, damit die Angabe nicht umbricht.
     */
    fun duration(from: Instant, to: Instant): String {
        val millis = Duration.between(from, to).toMillis()
        val minutes = maxOf(0L, Math.floorDiv(millis + 59_999L, 60_000L))
        val h = minutes / 60
        val m = minutes % 60
        return when {
            h == 0L -> "$m${NBSP}Min."
            m == 0L -> "$h${NBSP}Std."
            else -> "$h${NBSP}Std.$NBSP$m${NBSP}Min."
        }
    }

    /** „Heute“, „Morgen · Fr. 04.12.“ oder „Mo. 07.12.“ – Überschrift über einem Tagesplan. */
    fun dayTitle(date: Instant, relativeTo: Instant): String = when (val d = day(date, relativeTo)) {
        "heute" -> "Heute"
        "morgen" -> "Morgen · ${date(date)}"
        else -> d
    }

    /** Kurzwort für die Statuspille. */
    fun pill(mood: Mood): String = when (mood) {
        Mood.OPEN -> "Offen"
        Mood.LAST_ROUND -> "Letzte Runde"
        Mood.SOON -> "Gleich"
        Mood.CLOSED -> "Zu"
        Mood.UNKNOWN -> "Kein Plan"
    }

    /** Cubitos Gruß in der Kopfzeile. */
    fun greeting(mood: Mood): String = when (mood) {
        Mood.OPEN -> "Eis gude!"
        Mood.LAST_ROUND -> "Letzte Runde!"
        Mood.SOON -> "Gleich geht’s los."
        Mood.CLOSED -> "Alles zu."
        Mood.UNKNOWN -> "Kein Plan."
    }

    /** Ein Satz zur Lage: „2 von 4 Flächen sind offen.“ bzw. wann es weitergeht. */
    fun summary(status: List<AreaStatus>, now: Instant): String {
        val open = status.count { it.state.isOpen }
        when {
            open == status.size && open > 1 -> return "Alle $open Flächen sind offen."
            open == 1 && status.size == 1 -> return "Die Fläche ist offen."
            open == 1 -> return "1 von ${status.size} Flächen ist offen."
            open >= 2 -> return "$open von ${status.size} Flächen sind offen."
        }
        if (status.none { it.state != AreaState.Unknown }) {
            return "Die Halle hat für diesen Tag noch nichts veröffentlicht."
        }
        val next = status.mapNotNull { (it.state as? AreaState.Closed)?.opensAt }.minOrNull()
            ?: return "Keine weitere Öffnung im Plan."
        if (sameDay(next, now)) return "Ab ${time(next)} geht’s weiter."
        return "${day(next, now).capitalizedFirst()} ab ${time(next)} geht’s weiter."
    }

    /** Erklärung zum Zustand, z. B. „noch 2 Std. 15 Min. · bis 17:00“. */
    fun detail(state: AreaState, now: Instant): String = when (state) {
        is AreaState.Open -> "noch ${duration(now, state.until)} · bis ${time(state.until)}"
        is AreaState.Closed -> when {
            state.opensAt == null -> "keine weitere Öffnung im Plan"
            sameDay(state.opensAt, now) ->
                "öffnet um ${time(state.opensAt)} · in ${duration(now, state.opensAt)}"
            else -> "öffnet ${moment(state.opensAt, now)}"
        }
        AreaState.Unknown -> "für diesen Tag ist noch kein Plan online"
    }

    /** Kurzform für Widgets: „bis 22:00“, „ab 17:45“, „morgen“, „Fr.“, „zu“, „–“. */
    fun short(state: AreaState, now: Instant): String = when (state) {
        is AreaState.Open -> "bis ${time(state.until)}"
        is AreaState.Closed -> when {
            state.opensAt == null -> "zu"
            sameDay(state.opensAt, now) -> "ab ${time(state.opensAt)}"
            else -> day(state.opensAt, now).let { if (it == "morgen") it else it.take(3) }
        }
        AreaState.Unknown -> "–"
    }

    /** „Außenfläche öffnet um 17:15“ */
    fun changeTitle(change: Change): String {
        val verb = if (change.kind == Change.Kind.OPENS) "öffnet" else "schließt"
        return "${change.area.name} $verb um ${time(change.date)}"
    }

    /** „in 20 Min.“ */
    fun changeCountdown(change: Change, now: Instant): String = "in ${duration(now, change.date)}"

    /** „Außenfläche öffnet um 17:15 (in 20 Min.)“ */
    fun change(change: Change, now: Instant): String = "${changeTitle(change)} (${changeCountdown(change, now)})"

    companion object {
        const val NBSP = " "
    }
}

fun String.capitalizedFirst(): String = take(1).uppercase() + drop(1)
