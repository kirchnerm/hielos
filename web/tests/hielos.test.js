// Gegenstück zu HielosKit/Tests/HielosKitTests/ScheduleTests.swift – gleiche Fälle, gleiche Erwartungen.
// Aufruf: web/tests/run.sh
/* global Hielos, load, readFile, print, quit, ROOT */

load(ROOT + '/web/src/hielos.js');

var H = Hielos;
var schedule = H.parse(readFile(ROOT + '/HielosKit/Tests/HielosKitTests/Resources/schedule.json'));
var fmt = new H.Format(schedule.calendar);
var cal = schedule.calendar;
var failures = 0, count = 0;

function plain(s) { return s.replace(/ /g, ' '); }
/** "2026-12-04 16:50" in Berliner Zeit. */
function t(s) {
  var p = s.split(/[- :]/).map(Number);
  return cal.date(p[0], p[1], p[2], p[3], p[4]);
}
function area(id) { return schedule.areas.filter(function (a) { return a.id === id; })[0]; }
function eq(actual, expected, label) {
  count++;
  var a = JSON.stringify(actual), e = JSON.stringify(expected);
  if (a !== e) { failures++; print('FEHLER ' + label + '\n  erwartet: ' + e + '\n  erhalten: ' + a); }
}
function throws(fn, label) {
  count++;
  try { fn(); failures++; print('FEHLER ' + label + ': keine Ausnahme'); } catch (e) { return e; }
}
function open(until) { return { kind: 'open', until: t(until) }; }
function closed(at) { return { kind: 'closed', opensAt: at ? t(at) : null }; }

// --- Parsing
eq(schedule.areas.map(function (a) { return a.id; }), ['grosse-halle', 'kleine-halle', 'aussenring', 'aussenflaeche'], 'Flächen');
eq(schedule.days.length, 28, 'Tage');
eq(fmt.date(H.firstDay(schedule)), 'Mo. 30.11.', 'erster Tag');
eq(fmt.date(H.lastDay(schedule)), 'So. 27.12.', 'letzter Tag');
var v2 = throws(function () { H.parse('{"version": 2, "something": "else"}'); }, 'Version 2');
eq(v2 && v2.message.indexOf('Version 2') >= 0, true, 'Version 2 wird gemeldet');
throws(function () {
  H.parse('{"version": 1, "generated": "2026-12-03T17:00:00+01:00", "timezone": "Europe/Berlin",' +
    '"areas": [{"id": "a", "name": "A"}], "days": {"2026-12-04": {"a": [["17:00", "09:00"]]}}}');
}, 'kaputter Zeitraum');

// --- Abfragen
eq(H.status(schedule, t('2026-12-04 16:50')).map(function (x) { return x.state; }),
  [open('2026-12-04 17:00'), closed('2026-12-04 18:15'), open('2026-12-04 22:30'), closed('2026-12-04 17:00')], 'jetzt am Spieltag');
eq(H.status(schedule, t('2026-12-04 16:50'), true).map(function (x) { return x.area.id; }),
  ['grosse-halle', 'aussenring', 'aussenflaeche', 'kleine-halle'], 'offene zuerst 16:50');
eq(H.status(schedule, t('2026-12-04 19:00'), true).map(function (x) { return x.area.id; }),
  ['kleine-halle', 'aussenring', 'aussenflaeche', 'grosse-halle'], 'offene zuerst 19:00');
eq(H.changes(schedule, t('2026-12-04 16:50'), 30 * 60000).map(function (c) { return c.area.id + ' ' + c.kind + ' ' + fmt.time(c.date); }),
  ['grosse-halle closes 17:00', 'aussenflaeche opens 17:00'], 'nächste 30 Minuten');
eq(H.state(schedule, area('aussenring'), t('2026-12-04 22:30')), closed('2026-12-05 10:00'), 'Ende exklusiv');
eq(H.state(schedule, area('grosse-halle'), t('2026-12-09 12:00')), closed('2026-12-10 09:00'), 'geschlossener Tag');
eq(H.state(schedule, area('grosse-halle'), t('2027-01-05 12:00')), { kind: 'unknown' }, 'nach dem Plan');
eq(H.state(schedule, area('grosse-halle'), t('2026-11-29 12:00')), { kind: 'unknown' }, 'vor dem Plan');
eq(H.intervalsOnDay(schedule, area('kleine-halle'), t('2026-12-04 00:00')).map(function (iv) { return fmt.time(iv.start) + '-' + fmt.time(iv.end); }),
  ['09:00-15:45', '18:15-22:30'], 'Tagesplan');

// --- Texte
var now = t('2026-12-04 16:50');
eq(plain(fmt.detail(open('2026-12-04 17:00'), now)), 'noch 10 Min. · bis 17:00', 'Detail offen');
eq(plain(fmt.detail(closed('2026-12-04 18:15'), now)), 'öffnet um 18:15 · in 1 Std. 25 Min.', 'Detail heute');
eq(plain(fmt.detail(closed('2026-12-05 09:00'), now)), 'öffnet morgen um 09:00', 'Detail morgen');
eq(plain(fmt.detail(closed('2026-12-07 09:00'), now)), 'öffnet Mo. 07.12. um 09:00', 'Detail Montag');
eq(plain(fmt.detail(closed(null), now)), 'keine weitere Öffnung im Plan', 'Detail nichts mehr');
eq(plain(fmt.duration(now, now + 59000)), '1 Min.', 'Dauer 59 s');
eq(plain(fmt.duration(now, now + 3600000)), '1 Std.', 'Dauer 1 h');
eq(plain(fmt.duration(now, now + (2 * 60 + 15) * 60000)), '2 Std. 15 Min.', 'Dauer 2:15');
var c = H.changes(schedule, now, 1800000)[1];
eq(plain(fmt.change(c, now)), 'Außenfläche öffnet um 17:00 (in 10 Min.)', 'Änderung');
eq(fmt.changeTitle(c), 'Außenfläche öffnet um 17:00', 'Änderung Titel');

// --- Stimmungen
var m = t('2026-12-04 16:30');
eq(H.moodOf(open('2026-12-04 17:00'), m), 'lastRound', 'letzte Runde');
eq(H.moodOf(open('2026-12-04 17:01'), m), 'open', 'offen');
eq(H.moodOf(closed('2026-12-04 17:00'), m), 'soon', 'gleich');
eq(H.moodOf(closed('2026-12-04 17:01'), m), 'closed', 'zu');
eq(H.moodOf(closed(null), m), 'closed', 'zu ohne Öffnung');
eq(H.moodOf({ kind: 'unknown' }, m), 'unknown', 'kein Plan');
eq(H.mood(schedule, t('2026-12-03 17:15')), 'open', 'Halle offen');
eq(H.mood(schedule, t('2026-12-03 21:40')), 'lastRound', 'Halle letzte Runde');
eq(H.mood(schedule, t('2026-12-03 22:40')), 'closed', 'Halle zu');
eq(H.mood(schedule, t('2026-12-04 08:40')), 'soon', 'Halle gleich');
eq(H.mood(schedule, t('2027-01-05 12:00')), 'unknown', 'Halle kein Plan');
eq(fmt.greeting('open'), 'Eis gude!', 'Gruß');
eq(fmt.greeting('soon'), 'Gleich geht’s los.', 'Gruß gleich');
eq(fmt.pill('lastRound'), 'Letzte Runde', 'Pille');

function summary(s) { return fmt.summary(H.status(schedule, t(s)), t(s)); }
eq(summary('2026-12-03 17:15'), '2 von 4 Flächen sind offen.', 'Lage 1');
eq(summary('2026-12-03 22:10'), '1 von 4 Flächen ist offen.', 'Lage 2');
eq(summary('2026-12-04 11:30'), 'Alle 4 Flächen sind offen.', 'Lage 3');
eq(summary('2026-12-04 08:40'), 'Ab 09:00 geht’s weiter.', 'Lage 4');
eq(summary('2026-12-03 22:40'), 'Morgen ab 09:00 geht’s weiter.', 'Lage 5');
eq(summary('2026-12-08 23:00'), 'Do. 10.12. ab 09:00 geht’s weiter.', 'Lage 6');
eq(summary('2026-12-27 23:30'), 'Keine weitere Öffnung im Plan.', 'Lage 7');
eq(summary('2027-01-05 12:00'), 'Die Halle hat für diesen Tag noch nichts veröffentlicht.', 'Lage 8');

eq(H.planDay(schedule, t('2026-12-03 17:15')), t('2026-12-03 00:00'), 'Plantag heute');
eq(H.planDay(schedule, t('2026-12-03 22:40')), t('2026-12-04 00:00'), 'Plantag morgen');
eq(H.planDay(schedule, t('2026-12-04 06:00')), t('2026-12-04 00:00'), 'Plantag früh');
eq(H.planDay(schedule, t('2026-12-09 12:00')), t('2026-12-10 00:00'), 'Plantag nach geschlossenem Tag');
eq(H.planDay(schedule, t('2026-12-27 23:30')), t('2026-12-27 00:00'), 'Plantag letzter Tag');

var late = t('2026-12-03 22:40');
eq(fmt.dayTitle(late, late), 'Heute', 'Titel heute');
eq(fmt.dayTitle(t('2026-12-04 00:00'), late), 'Morgen · Fr. 04.12.', 'Titel morgen');
eq(fmt.dayTitle(t('2026-12-07 00:00'), late), 'Mo. 07.12.', 'Titel Montag');

// --- Nur Web: Rest des Tages, alle offen, Wochen, Zeitzonen
eq(H.restOfDay(schedule, t('2026-12-04 17:30')).map(function (c) { return c.area.id + ' ' + c.kind + ' ' + fmt.time(c.date); }),
  ['kleine-halle opens 18:15', 'kleine-halle closes 22:30', 'aussenring closes 22:30', 'aussenflaeche closes 22:30'], 'Rest des Tages');
eq(fmt.ranges(H.allOpen(schedule, t('2026-12-04 00:00'))), '09:00–09:45, 11:00–12:45', 'alle offen Fr. 04.12.');
eq(fmt.ranges(H.allOpen(schedule, t('2026-12-09 00:00'))), 'geschlossen', 'alle offen Mi. 09.12.');
eq(H.weekList(schedule).map(function (w) { return w.start + '/' + w.days.length; }),
  ['2026-11-30/7', '2026-12-07/7', '2026-12-14/7', '2026-12-21/7'], 'Wochen');
eq(fmt.time(cal.date(2027, 3, 28, 12, 0)), '12:00', 'Sommerzeit');
eq(cal.daysBetween(cal.date(2027, 3, 27, 12, 0), cal.date(2027, 3, 29, 12, 0)), 2, 'Tage über die Zeitumstellung');
eq(cal.addDays(cal.date(2027, 3, 27, 0, 0), 1), cal.date(2027, 3, 28, 0, 0), 'Tag + 1 über die Zeitumstellung');

print((failures ? 'FEHLGESCHLAGEN: ' + failures : 'OK') + ' – ' + count + ' Prüfungen');
if (failures) quit(1);
