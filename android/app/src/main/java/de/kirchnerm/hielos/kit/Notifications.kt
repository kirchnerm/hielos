package de.kirchnerm.hielos.kit

import kotlinx.serialization.Serializable
import java.time.Duration
import java.time.Instant

// Gegenstück zu HielosKit/Notifications.swift.

/** Worüber der Nutzer informiert werden möchte. */
@Serializable
data class NotificationSettings(
    /** Flächen, deren Öffnung gemeldet wird. Leer = Hinweise aus. */
    val areaIds: Set<String> = emptySet(),
    /** Wie viele Minuten vor der Öffnung (0 = bei Öffnung). */
    val leadMinutes: Int = 30,
) {
    val isEnabled: Boolean get() = areaIds.isNotEmpty()

    companion object {
        val LEAD_OPTIONS = listOf(0, 15, 30, 60)
    }
}

/** Ein einzuplanender lokaler Hinweis. */
data class PlannedNotification(
    /** Stabil pro Fläche und Öffnung, damit Neuplanen dieselben IDs erzeugt. */
    val id: String,
    val opening: OpenInterval,
    val fireDate: Instant,
    val title: String,
    val body: String,
) {
    val area: Area get() = opening.area
}

object NotificationPlanner {
    /** Wie auf dem iPhone (dort höchstens 64 pro App); der Plan reicht ohnehin nur wenige Wochen. */
    const val MAX_PENDING = 60

    /**
     * Hinweise für alle künftigen Öffnungen der gewählten Flächen, frühester zuerst.
     * Öffnungen, deren Hinweiszeitpunkt schon vorbei ist, werden übersprungen (kein verspäteter Hinweis).
     */
    fun plan(
        schedule: Schedule,
        settings: NotificationSettings,
        now: Instant,
        limit: Int = MAX_PENDING,
    ): List<PlannedNotification> {
        if (!settings.isEnabled) return emptyList()
        val lead = Duration.ofMinutes(maxOf(0, settings.leadMinutes).toLong())
        val result = mutableListOf<PlannedNotification>()
        for (area in schedule.areas.filter { it.id in settings.areaIds }) {
            for (opening in schedule.intervals(area)) {
                val fireDate = opening.start - lead
                if (fireDate <= now) continue
                val (title, body) = texts(schedule, opening, lead, fireDate)
                result += PlannedNotification(
                    id = "open-${area.id}-${opening.start.epochSecond}",
                    opening = opening, fireDate = fireDate, title = title, body = body,
                )
            }
        }
        return result.sortedWith(compareBy({ it.fireDate }, { it.id })).take(limit)
    }

    /**
     * Titel und Text eines Hinweises. Uhrzeit zuerst; Cubito bekommt höchstens einen Nachsatz.
     * [at] ist der Moment, in dem der Hinweis erscheint – Android stellt ihn evtl. etwas später zu
     * als geplant, dann stimmt „in … Min.“ trotzdem.
     */
    fun texts(schedule: Schedule, opening: OpenInterval, lead: Duration, at: Instant): Pair<String, String> {
        val format = HielosFormat(schedule.zone)
        val name = opening.area.name
        return if (lead.isZero || at >= opening.start) {
            "Eis gude! $name ist offen." to "Eislauf bis ${format.time(opening.end)} Uhr."
        } else {
            "$name öffnet in ${format.duration(at, opening.start)}" to
                "Eislauf von ${format.time(opening.start)} bis ${format.time(opening.end)} Uhr. Kufen schnüren!"
        }
    }
}
