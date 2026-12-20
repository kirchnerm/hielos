package de.kirchnerm.hielos.kit

import java.time.Duration
import java.time.Instant
import java.time.LocalDate

// Gegenstück zu HielosKit/Queries.swift und Mood.swift.

/** Zustand einer Fläche zu einem Zeitpunkt. */
sealed interface AreaState {
    /** Offen bis [until]. */
    data class Open(val until: Instant) : AreaState

    /** Geschlossen; nächste Öffnung laut Plan (null = keine mehr im Plan). */
    data class Closed(val opensAt: Instant?) : AreaState

    /** Für diesen Tag liegt kein Plan vor. */
    data object Unknown : AreaState

    val isOpen: Boolean get() = this is Open

    fun mood(now: Instant, window: Duration = Mood.WINDOW): Mood = when (this) {
        is Open -> if (Duration.between(now, until) <= window) Mood.LAST_ROUND else Mood.OPEN
        is Closed -> if (opensAt != null && Duration.between(now, opensAt) <= window) Mood.SOON else Mood.CLOSED
        Unknown -> Mood.UNKNOWN
    }
}

data class AreaStatus(val area: Area, val state: AreaState) {
    val id: String get() = area.id
}

/** Eine Fläche öffnet oder schließt. */
data class Change(val area: Area, val kind: Kind, val date: Instant) {
    enum class Kind { OPENS, CLOSES }

    val id: String get() = "${area.id}-$kind-${date.toEpochMilli()}"
}

/** Stimmung einer Fläche oder der ganzen Halle – steuert Cubito, Kopfzeile und Statuspille. */
enum class Mood {
    /** Offen, und das noch eine Weile. */
    OPEN,

    /** Offen, schließt aber innerhalb von [WINDOW]. */
    LAST_ROUND,

    /** Geschlossen, öffnet aber innerhalb von [WINDOW]. */
    SOON,
    CLOSED,

    /** Für diesen Tag liegt kein Plan vor. */
    UNKNOWN;

    companion object {
        /** So nah an Schluss bzw. Öffnung gilt „letzte Runde“ bzw. „gleich“. */
        val WINDOW: Duration = Duration.ofMinutes(30)

        /**
         * Stimmung der ganzen Halle: Sobald irgendwo länger offen ist, zählt das;
         * sonst gewinnt, was dem Eislaufen am nächsten ist.
         */
        fun overall(moods: Collection<Mood>): Mood =
            listOf(OPEN, LAST_ROUND, SOON, CLOSED).firstOrNull { it in moods } ?: UNKNOWN

        fun overall(status: List<AreaStatus>, now: Instant): Mood = overall(status.map { it.state.mood(now) })
    }
}

fun Schedule.intervals(area: Area): List<OpenInterval> = intervalsByArea[area.id] ?: emptyList()

fun Schedule.intervals(area: Area, onDayOf: Instant): List<OpenInterval> = intervals(area, dayOf(onDayOf))

fun Schedule.intervals(area: Area, day: LocalDate): List<OpenInterval> =
    intervals(area).filter { dayOf(it.start) == day }

fun Schedule.state(area: Area, at: Instant): AreaState {
    if (!covers(at)) return AreaState.Unknown
    val all = intervals(area)
    all.firstOrNull { at in it }?.let { return AreaState.Open(it.end) }
    return AreaState.Closed(all.firstOrNull { it.start > at }?.start)
}

/**
 * Zustand aller Flächen zu einem Zeitpunkt („Was ist jetzt / um 19 Uhr offen?“).
 * Mit [openFirst] stehen offene Flächen oben, die als nächste schließende zuerst;
 * danach die geschlossenen, die als nächste öffnende zuerst. Bei Gleichstand gilt die Reihenfolge des Plans.
 */
fun Schedule.status(at: Instant, openFirst: Boolean = false): List<AreaStatus> {
    val all = areas.map { AreaStatus(it, state(it, at)) }
    if (!openFirst) return all
    fun rank(s: AreaState): Int = when (s) {
        is AreaState.Open -> 0
        is AreaState.Closed -> if (s.opensAt != null) 1 else 2
        AreaState.Unknown -> 3
    }
    fun moment(s: AreaState): Instant = when (s) {
        is AreaState.Open -> s.until
        is AreaState.Closed -> s.opensAt ?: Instant.MAX
        AreaState.Unknown -> Instant.MAX
    }
    // sortedWith ist stabil: bei Gleichstand bleibt die Reihenfolge des Plans.
    return all.sortedWith(compareBy({ rank(it.state) }, { moment(it.state) }))
}

/** Öffnungen und Schließungen im Zeitraum `(date, date + duration]`, zeitlich sortiert. */
fun Schedule.changes(after: Instant, within: Duration): List<Change> {
    val end = after + within
    val order = areas.withIndex().associate { (i, a) -> a.id to i }
    val result = mutableListOf<Change>()
    for (area in areas) {
        for (iv in intervals(area)) {
            if (iv.start > after && iv.start <= end) result += Change(area, Change.Kind.OPENS, iv.start)
            if (iv.end > after && iv.end <= end) result += Change(area, Change.Kind.CLOSES, iv.end)
        }
    }
    return result.sortedWith(compareBy({ it.date }, { order[it.area.id] ?: 0 }))
}

fun Schedule.mood(at: Instant): Mood = Mood.overall(status(at), at)

/**
 * Tag, dessen Plan „Jetzt“ zeigt: heute, solange heute noch etwas offen ist oder öffnet –
 * danach der nächste Tag, sofern für ihn ein Plan vorliegt.
 */
fun Schedule.planDay(at: Instant): LocalDate {
    val today = dayOf(at)
    val stillToday = areas.any { area -> intervals(area, today).any { it.end > at } }
    val next = today.plusDays(1)
    return if (!stillToday && covers(next)) next else today
}

/**
 * Nächster Zeitpunkt, zu dem ein Widget neu gezeichnet werden soll: die nächste volle [step]-Marke
 * oder, wenn früher, die nächste Öffnung/Schließung. Gegenstück zu `WidgetTimeline` auf dem iPhone,
 * das alle Zeitpunkte im Voraus kennt; Android zeichnet stattdessen jeweils beim nächsten neu.
 */
fun nextWidgetUpdate(schedule: Schedule?, now: Instant, step: Duration = Duration.ofMinutes(5)): Instant {
    val s = step.toMillis()
    val nextStep = Instant.ofEpochMilli((now.toEpochMilli() / s) * s + s)
    val change = schedule?.changes(now, step)?.firstOrNull()?.date
    return if (change != null && change < nextStep) change else nextStep
}
