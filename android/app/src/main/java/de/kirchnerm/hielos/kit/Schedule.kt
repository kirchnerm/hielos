package de.kirchnerm.hielos.kit

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.int
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.time.DateTimeException
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.OffsetDateTime
import java.time.ZoneId

// Gegenstück zu HielosKit/Schedule.swift. Bei Änderungen an HielosKit nachziehen.

/** Eine Eisfläche, z. B. „Große Halle“. */
data class Area(val id: String, val name: String)

/** Ein Zeitraum, in dem eine Fläche für den öffentlichen Eislauf offen ist: `[start, end)`. */
data class OpenInterval(val area: Area, val start: Instant, val end: Instant) {
    operator fun contains(date: Instant): Boolean = start <= date && date < end
}

sealed class ScheduleError(message: String) : Exception(message) {
    data class UnsupportedVersion(val version: Int) :
        ScheduleError("Das Datenformat (Version $version) ist neuer als diese App – bitte App aktualisieren.")

    data class Invalid(val what: String) : ScheduleError("Die Plan-Daten sind fehlerhaft ($what).")

    data class Http(val code: Int) : ScheduleError("Der Plan konnte nicht geladen werden (HTTP $code).")
}

/** Der veröffentlichte Plan (`schedule.json`, Schema-Version 1), mit Zeiten als [Instant]. */
class Schedule(
    /** Zeitpunkt, zu dem der Plan zuletzt ausgelesen wurde. */
    val generated: Instant,
    /** Zeitzone der Halle (Europe/Berlin), für alle Tages- und Uhrzeitberechnungen. */
    val zone: ZoneId,
    val areas: List<Area>,
    /** Alle Tage, für die ein Plan vorliegt (sortiert). */
    val days: List<LocalDate>,
    internal val intervalsByArea: Map<String, List<OpenInterval>>,
) {
    private val daySet = days.toHashSet()

    companion object {
        const val SUPPORTED_VERSION = 1

        fun parse(text: String): Schedule {
            val root = try {
                Json.parseToJsonElement(text).jsonObject
            } catch (e: Exception) {
                throw ScheduleError.Invalid("JSON nicht lesbar")
            }
            // Version zuerst prüfen: ein neueres Format soll als solches gemeldet werden.
            val version = root["version"]?.jsonPrimitive?.intOrNull
                ?: throw ScheduleError.Invalid("JSON nicht lesbar")
            if (version != SUPPORTED_VERSION) throw ScheduleError.UnsupportedVersion(version)

            try {
                val tzName = root.getValue("timezone").jsonPrimitive.content
                val zone = try {
                    ZoneId.of(tzName)
                } catch (e: DateTimeException) {
                    throw ScheduleError.Invalid("Zeitzone $tzName")
                }
                val generatedText = root.getValue("generated").jsonPrimitive.content
                val generated = try {
                    OffsetDateTime.parse(generatedText).toInstant()
                } catch (e: DateTimeException) {
                    throw ScheduleError.Invalid("Zeitstempel $generatedText")
                }
                val areas = root.getValue("areas").jsonArray.map {
                    val o = it.jsonObject
                    Area(o.getValue("id").jsonPrimitive.content, o.getValue("name").jsonPrimitive.content)
                }
                val areasById = areas.associateBy { it.id }

                val days = mutableListOf<LocalDate>()
                val byArea = mutableMapOf<String, MutableList<OpenInterval>>()
                for ((dayString, perArea) in root.getValue("days").jsonObject) {
                    val day = try {
                        LocalDate.parse(dayString)
                    } catch (e: DateTimeException) {
                        throw ScheduleError.Invalid("Datum $dayString")
                    }
                    days += day
                    for ((areaId, pairs) in (perArea as JsonObject)) {
                        val area = areasById[areaId] ?: continue // unbekannte Fläche: ignorieren
                        for (pair in pairs.jsonArray) {
                            val p = (pair as JsonArray).map { it.jsonPrimitive.content }
                            val start = if (p.size == 2) time(p[0], day, zone) else null
                            val end = if (p.size == 2) time(p[1], day, zone) else null
                            if (start == null || end == null || start >= end) {
                                throw ScheduleError.Invalid("Zeitraum $p am $dayString")
                            }
                            byArea.getOrPut(areaId) { mutableListOf() } += OpenInterval(area, start, end)
                        }
                    }
                }
                return Schedule(
                    generated = generated,
                    zone = zone,
                    areas = areas,
                    days = days.sorted(),
                    intervalsByArea = byArea.mapValues { (_, list) -> list.sortedBy { it.start } },
                )
            } catch (e: ScheduleError) {
                throw e
            } catch (e: Exception) {
                throw ScheduleError.Invalid("JSON nicht lesbar")
            }
        }

        /** „17:15“ an einem Tag, in der Zeitzone der Halle. „24:00“ ist Mitternacht am Folgetag. */
        private fun time(hhmm: String, day: LocalDate, zone: ZoneId): Instant? {
            val parts = hhmm.split(":").map { it.toIntOrNull() ?: return null }
            if (parts.size != 2 || parts[0] !in 0..24 || parts[1] !in 0 until 60) return null
            return LocalDateTime.of(day, LocalTime.MIDNIGHT)
                .plusHours(parts[0].toLong()).plusMinutes(parts[1].toLong())
                .atZone(zone).toInstant()
        }
    }

    // Kalenderhilfen in der Zeitzone der Halle.

    fun dayOf(date: Instant): LocalDate = date.atZone(zone).toLocalDate()

    fun startOfDay(day: LocalDate): Instant = day.atStartOfDay(zone).toInstant()

    fun sameDay(a: Instant, b: Instant): Boolean = dayOf(a) == dayOf(b)

    val firstDay: LocalDate? get() = days.firstOrNull()
    val lastDay: LocalDate? get() = days.lastOrNull()

    /** Liegt für den Tag von [date] ein Plan vor? */
    fun covers(date: Instant): Boolean = dayOf(date) in daySet

    fun covers(day: LocalDate): Boolean = day in daySet
}
