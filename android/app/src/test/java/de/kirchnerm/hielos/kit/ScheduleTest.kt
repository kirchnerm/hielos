package de.kirchnerm.hielos.kit

import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

// Dieselben Fälle wie HielosKit/Tests – beide Apps sollen gleich rechnen.

/** Fixture: veröffentlichter Plan vom 03.12.2026 (Wochen 30.11.–27.12.2026). */
internal val schedule: Schedule = Schedule.parse(
    ParsingTest::class.java.classLoader!!.getResource("schedule.json")!!.readText(),
)

internal val fmt = HielosFormat(schedule.zone)

/** Texte mit geschützten Leerzeichen lesbar vergleichen. */
internal fun plain(s: String) = s.replace(' ', ' ')

/** "2026-12-04 16:50" in Berliner Zeit. */
internal fun t(s: String): Instant = LocalDateTime.parse(s.replace(' ', 'T')).atZone(schedule.zone).toInstant()

internal fun area(id: String) = schedule.areas.first { it.id == id }

class ParsingTest {
    @Test fun basics() {
        assertEquals(listOf("grosse-halle", "kleine-halle", "aussenring", "aussenflaeche"), schedule.areas.map { it.id })
        assertEquals(28, schedule.days.size)
        assertEquals(LocalDate.of(2026, 11, 30), schedule.firstDay)
        assertEquals(LocalDate.of(2026, 12, 27), schedule.lastDay)
        assertEquals("Mo. 30.11.", fmt.date(schedule.startOfDay(schedule.firstDay!!)))
        assertEquals("Europe/Berlin", schedule.zone.id)
    }

    @Test fun newerVersionIsReported() {
        val e = assertFailsWith<ScheduleError.UnsupportedVersion> {
            Schedule.parse("""{"version": 2, "something": "else"}""")
        }
        assertEquals(2, e.version)
    }

    @Test fun brokenIntervalIsRejected() {
        assertFailsWith<ScheduleError.Invalid> {
            Schedule.parse(
                """{"version": 1, "generated": "2026-12-03T17:00:00+01:00", "timezone": "Europe/Berlin",
                 "areas": [{"id": "a", "name": "A"}], "days": {"2026-12-04": {"a": [["17:00", "09:00"]]}}}""",
            )
        }
    }

    @Test fun garbageIsInvalid() {
        assertFailsWith<ScheduleError.Invalid> { Schedule.parse("<html>") }
    }

    @Test fun midnightIsNextDay() {
        val s = Schedule.parse(
            """{"version": 1, "generated": "2026-12-03T17:00:00+01:00", "timezone": "Europe/Berlin",
             "areas": [{"id": "a", "name": "A"}], "days": {"2026-12-04": {"a": [["20:00", "24:00"]]}}}""",
        )
        assertEquals(t("2026-12-05 00:00"), s.intervals(s.areas[0]).single().end)
    }
}

class QueriesTest {
    @Test fun nowOnGameDay() {
        // Fr 04.12., 16:50
        assertEquals(
            listOf(
                AreaState.Open(t("2026-12-04 17:00")),
                AreaState.Closed(t("2026-12-04 18:15")),
                AreaState.Open(t("2026-12-04 22:30")),
                AreaState.Closed(t("2026-12-04 17:00")),
            ),
            schedule.status(t("2026-12-04 16:50")).map { it.state },
        )
    }

    @Test fun openFirst() {
        val s = schedule.status(t("2026-12-04 16:50"), openFirst = true)
        assertEquals(listOf("grosse-halle", "aussenring", "aussenflaeche", "kleine-halle"), s.map { it.id })
        val e = schedule.status(t("2026-12-04 19:00"), openFirst = true)
        assertEquals(listOf("kleine-halle", "aussenring", "aussenflaeche", "grosse-halle"), e.map { it.id })
    }

    @Test fun nextThirtyMinutes() {
        val c = schedule.changes(t("2026-12-04 16:50"), Duration.ofMinutes(30))
        assertEquals(
            listOf("grosse-halle CLOSES 17:00", "aussenflaeche OPENS 17:00"),
            c.map { "${it.area.id} ${it.kind} ${fmt.time(it.date)}" },
        )
    }

    @Test fun endIsExclusive() {
        assertEquals(AreaState.Closed(t("2026-12-05 10:00")), schedule.state(area("aussenring"), t("2026-12-04 22:30")))
    }

    @Test fun closedDayPointsToNextDay() {
        assertEquals(AreaState.Closed(t("2026-12-10 09:00")), schedule.state(area("grosse-halle"), t("2026-12-09 12:00")))
    }

    @Test fun outsideCoverageIsUnknown() {
        assertEquals(AreaState.Unknown, schedule.state(area("grosse-halle"), t("2027-01-05 12:00")))
        assertEquals(AreaState.Unknown, schedule.state(area("grosse-halle"), t("2026-11-29 12:00")))
    }

    @Test fun dayPlan() {
        val iv = schedule.intervals(area("kleine-halle"), t("2026-12-04 00:00"))
        assertEquals(listOf("09:00-15:45", "18:15-22:30"), iv.map { "${fmt.time(it.start)}-${fmt.time(it.end)}" })
    }
}

class TextsTest {
    private val now = t("2026-12-04 16:50")

    @Test fun details() {
        assertEquals("noch 10 Min. · bis 17:00", plain(fmt.detail(AreaState.Open(t("2026-12-04 17:00")), now)))
        assertEquals("öffnet um 18:15 · in 1 Std. 25 Min.", plain(fmt.detail(AreaState.Closed(t("2026-12-04 18:15")), now)))
        assertEquals("öffnet morgen um 09:00", plain(fmt.detail(AreaState.Closed(t("2026-12-05 09:00")), now)))
        assertEquals("öffnet Mo. 07.12. um 09:00", plain(fmt.detail(AreaState.Closed(t("2026-12-07 09:00")), now)))
        assertEquals("keine weitere Öffnung im Plan", plain(fmt.detail(AreaState.Closed(null), now)))
    }

    @Test fun durations() {
        assertEquals("1 Min.", plain(fmt.duration(now, now.plusSeconds(59))))
        assertEquals("1 Std.", plain(fmt.duration(now, now.plusSeconds(3600))))
        assertEquals("2 Std. 15 Min.", plain(fmt.duration(now, now.plusSeconds(2 * 3600 + 15 * 60))))
        assertEquals("0 Min.", plain(fmt.duration(now, now.minusSeconds(90))))
    }

    @Test fun changeText() {
        val c = schedule.changes(now, Duration.ofMinutes(30))[1]
        assertEquals("Außenfläche öffnet um 17:00 (in 10 Min.)", plain(fmt.change(c, now)))
        assertEquals("Außenfläche öffnet um 17:00", fmt.changeTitle(c))
        assertEquals("in 10 Min.", plain(fmt.changeCountdown(c, now)))
    }
}

class WidgetTest {
    private val now = t("2026-12-04 16:52")

    @Test fun shortTexts() {
        assertEquals(listOf("bis 17:00", "ab 18:15", "bis 22:30", "ab 17:00"), schedule.status(now).map { fmt.short(it.state, now) })
        assertEquals("morgen", fmt.short(AreaState.Closed(t("2026-12-05 09:00")), now))
        assertEquals("Mo.", fmt.short(AreaState.Closed(t("2026-12-07 09:00")), now))
        assertEquals("zu", fmt.short(AreaState.Closed(null), now))
        assertEquals("–", fmt.short(AreaState.Unknown, now))
    }

    @Test fun nextUpdate() {
        assertEquals(t("2026-12-04 16:55"), nextWidgetUpdate(schedule, now))
        // 17:00 ist sowohl volle Marke als auch Öffnung/Schließung
        assertEquals(t("2026-12-04 17:00"), nextWidgetUpdate(schedule, t("2026-12-04 16:55")))
        // mit großem Schritt gewinnt die nächste Änderung (18:15 Kleine Halle)
        assertEquals(t("2026-12-04 18:15"), nextWidgetUpdate(schedule, t("2026-12-04 18:12"), Duration.ofHours(1)))
        assertEquals(t("2026-12-04 16:55"), nextWidgetUpdate(null, now))
    }
}

class MoodsTest {
    @Test fun perArea() {
        val now = t("2026-12-04 16:30")
        assertEquals(Mood.LAST_ROUND, AreaState.Open(t("2026-12-04 17:00")).mood(now))
        assertEquals(Mood.OPEN, AreaState.Open(t("2026-12-04 17:01")).mood(now))
        assertEquals(Mood.SOON, AreaState.Closed(t("2026-12-04 17:00")).mood(now))
        assertEquals(Mood.CLOSED, AreaState.Closed(t("2026-12-04 17:01")).mood(now))
        assertEquals(Mood.CLOSED, AreaState.Closed(null).mood(now))
        assertEquals(Mood.UNKNOWN, AreaState.Unknown.mood(now))
    }

    @Test fun wholeRink() {
        assertEquals(Mood.OPEN, schedule.mood(t("2026-12-03 17:15")))
        assertEquals(Mood.LAST_ROUND, schedule.mood(t("2026-12-03 21:40")))
        assertEquals(Mood.CLOSED, schedule.mood(t("2026-12-03 22:40")))
        assertEquals(Mood.SOON, schedule.mood(t("2026-12-04 08:40")))
        assertEquals(Mood.UNKNOWN, schedule.mood(t("2027-01-05 12:00")))
    }

    @Test fun greetingsAndPills() {
        assertEquals("Eis gude!", fmt.greeting(Mood.OPEN))
        assertEquals("Gleich geht’s los.", fmt.greeting(Mood.SOON))
        assertEquals("Alles zu.", fmt.greeting(Mood.CLOSED))
        assertEquals("Letzte Runde", fmt.pill(Mood.LAST_ROUND))
        assertEquals("Zu", fmt.pill(Mood.CLOSED))
    }

    @Test fun summaries() {
        fun summary(s: String) = fmt.summary(schedule.status(t(s)), t(s))
        assertEquals("2 von 4 Flächen sind offen.", summary("2026-12-03 17:15"))
        assertEquals("1 von 4 Flächen ist offen.", summary("2026-12-03 22:10"))
        assertEquals("Alle 4 Flächen sind offen.", summary("2026-12-04 11:30"))
        assertEquals("Ab 09:00 geht’s weiter.", summary("2026-12-04 08:40"))
        assertEquals("Morgen ab 09:00 geht’s weiter.", summary("2026-12-03 22:40"))
        assertEquals("Do. 10.12. ab 09:00 geht’s weiter.", summary("2026-12-08 23:00"))
        assertEquals("Keine weitere Öffnung im Plan.", summary("2026-12-27 23:30"))
        assertEquals("Die Halle hat für diesen Tag noch nichts veröffentlicht.", summary("2027-01-05 12:00"))
    }

    @Test fun planDaySwitchesToTomorrowOnceTodayIsOver() {
        assertEquals(LocalDate.of(2026, 12, 3), schedule.planDay(t("2026-12-03 17:15")))
        assertEquals(LocalDate.of(2026, 12, 4), schedule.planDay(t("2026-12-03 22:40")))
        assertEquals(LocalDate.of(2026, 12, 4), schedule.planDay(t("2026-12-04 06:00")))
        assertEquals(LocalDate.of(2026, 12, 10), schedule.planDay(t("2026-12-09 12:00")))
        assertEquals(LocalDate.of(2026, 12, 27), schedule.planDay(t("2026-12-27 23:30")))
    }

    @Test fun dayTitles() {
        val now = t("2026-12-03 22:40")
        assertEquals("Heute", fmt.dayTitle(now, now))
        assertEquals("Morgen · Fr. 04.12.", fmt.dayTitle(t("2026-12-04 00:00"), now))
        assertEquals("Mo. 07.12.", fmt.dayTitle(t("2026-12-07 00:00"), now))
    }
}

class PlannerTest {
    @Test fun disabledPlansNothing() {
        assertTrue(NotificationPlanner.plan(schedule, NotificationSettings(), t("2026-12-04 08:00")).isEmpty())
    }

    @Test fun thirtyMinutesBefore() {
        val p = NotificationPlanner.plan(schedule, NotificationSettings(setOf("aussenflaeche"), 30), t("2026-12-04 08:00"))
        assertEquals(listOf("08:30", "16:30"), p.take(2).map { fmt.time(it.fireDate) })
        assertEquals("Außenfläche öffnet in 30 Min.", plain(p[1].title))
        assertEquals("Eislauf von 17:00 bis 22:30 Uhr. Kufen schnüren!", p[1].body)
        assertTrue(p.all { it.area.id == "aussenflaeche" })
    }

    @Test fun atOpening() {
        val p = NotificationPlanner.plan(schedule, NotificationSettings(setOf("kleine-halle"), 0), t("2026-12-04 12:00"))
        assertEquals("18:15", fmt.time(p[0].fireDate))
        assertEquals("Eis gude! Kleine Halle ist offen.", p[0].title)
        assertEquals("Eislauf bis 22:30 Uhr.", p[0].body)
    }

    @Test fun lateDeliveryCountsFromNow() {
        val opening = schedule.intervals(area("aussenflaeche"), t("2026-12-04 00:00"))[1] // 17:00–22:30
        val (title, _) = NotificationPlanner.texts(schedule, opening, Duration.ofMinutes(30), t("2026-12-04 16:41"))
        assertEquals("Außenfläche öffnet in 19 Min.", plain(title))
    }

    @Test fun passedReminderIsSkipped() {
        val p = NotificationPlanner.plan(schedule, NotificationSettings(setOf("aussenflaeche"), 30), t("2026-12-04 16:45"))
        assertEquals(t("2026-12-05 10:00"), p[0].opening.start)
    }

    @Test fun sortedAcrossAreasAndLimited() {
        val all = schedule.areas.map { it.id }.toSet()
        val p = NotificationPlanner.plan(schedule, NotificationSettings(all, 15), t("2026-11-30 00:00"))
        assertEquals(NotificationPlanner.MAX_PENDING, p.size)
        assertEquals(p.map { it.fireDate }.sorted(), p.map { it.fireDate })
        assertEquals(p.size, p.map { it.id }.toSet().size)
    }

    @Test fun idsAreStable() {
        val s = NotificationSettings(setOf("grosse-halle"), 30)
        val a = NotificationPlanner.plan(schedule, s, t("2026-12-04 08:00"))
        val b = NotificationPlanner.plan(schedule, s, t("2026-12-04 08:05"))
        assertEquals(a.map { it.id }, b.map { it.id })
    }
}
