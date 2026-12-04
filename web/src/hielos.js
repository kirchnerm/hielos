// Hielos – Logik der Web-App: Gegenstück zu HielosKit (Swift). Kein DOM, damit sie sich auch
// ohne Browser testen lässt (tests/run.sh). Zeiten sind Millisekunden seit 1970; alle Tages- und
// Uhrzeitrechnungen laufen in der Zeitzone der Halle (Europe/Berlin), egal wo der Browser steht.
// Bei Änderungen an HielosKit hier nachziehen – die Tests sind dieselben.
var Hielos = (function () {
  'use strict';

  var SUPPORTED_VERSION = 1;
  /** So nah an Schluss bzw. Öffnung gilt „letzte Runde“ bzw. „gleich“. */
  var WINDOW = 30 * 60 * 1000;
  var MINUTE = 60 * 1000;
  var NBSP = ' ';
  var WEEKDAYS = ['So.', 'Mo.', 'Di.', 'Mi.', 'Do.', 'Fr.', 'Sa.'];

  function ScheduleError(message) {
    this.name = 'ScheduleError';
    this.message = message;
  }
  ScheduleError.prototype = Object.create(Error.prototype);

  // --- Kalender in einer Zeitzone ---------------------------------------------------------

  var formatters = {};
  function formatter(tz) {
    if (!formatters[tz]) {
      formatters[tz] = new Intl.DateTimeFormat('en-US', {
        timeZone: tz, hourCycle: 'h23', year: 'numeric', month: 'numeric', day: 'numeric',
        hour: 'numeric', minute: 'numeric', second: 'numeric', weekday: 'short'
      });
    }
    return formatters[tz];
  }
  var WD = { Sun: 0, Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6 };

  function Calendar(tz) {
    formatter(tz); // wirft bei unbekannter Zeitzone
    this.tz = tz;
  }

  /** Ortszeit-Bestandteile: {y, m, d, h, min, s, wd} (wd: 0 = Sonntag). */
  Calendar.prototype.parts = function (ms) {
    var p = {};
    formatter(this.tz).formatToParts(new Date(ms)).forEach(function (x) { p[x.type] = x.value; });
    return { y: +p.year, m: +p.month, d: +p.day, h: +p.hour % 24, min: +p.minute, s: +p.second, wd: WD[p.weekday] };
  };

  Calendar.prototype.offset = function (ms) {
    var p = this.parts(ms);
    return Date.UTC(p.y, p.m - 1, p.d, p.h, p.min, p.s) - Math.floor(ms / 1000) * 1000;
  };

  /** Zeitpunkt aus Ortszeit; Stunde 24 und Tagesüberläufe sind erlaubt. */
  Calendar.prototype.date = function (y, m, d, h, min) {
    var guess = Date.UTC(y, m - 1, d, h || 0, min || 0);
    var t = guess - this.offset(guess);
    var t2 = guess - this.offset(t);
    return t2;
  };

  /** „2026-12-04“ */
  Calendar.prototype.dayKey = function (ms) {
    var p = this.parts(ms);
    return p.y + '-' + pad(p.m) + '-' + pad(p.d);
  };

  Calendar.prototype.startOfDay = function (ms) {
    var p = this.parts(ms);
    return this.date(p.y, p.m, p.d, 0, 0);
  };

  Calendar.prototype.addDays = function (ms, n) {
    var p = this.parts(ms);
    return this.date(p.y, p.m, p.d + n, p.h, p.min);
  };

  Calendar.prototype.sameDay = function (a, b) { return this.dayKey(a) === this.dayKey(b); };

  /** Ganze Kalendertage von `a` bis `b`. */
  Calendar.prototype.daysBetween = function (a, b) {
    var pa = this.parts(a), pb = this.parts(b);
    return Math.round((Date.UTC(pb.y, pb.m - 1, pb.d) - Date.UTC(pa.y, pa.m - 1, pa.d)) / 86400000);
  };

  Calendar.prototype.fromKey = function (key) {
    var p = key.split('-').map(Number);
    return this.date(p[0], p[1], p[2], 0, 0);
  };

  function pad(n) { return (n < 10 ? '0' : '') + n; }

  // --- Plan einlesen (schedule.json, Version 1) ------------------------------------------

  function parse(input) {
    var raw = input;
    if (typeof input === 'string') {
      try { raw = JSON.parse(input); } catch (e) { throw new ScheduleError('Die Plan-Daten sind fehlerhaft (JSON nicht lesbar).'); }
    }
    if (!raw || typeof raw !== 'object') throw new ScheduleError('Die Plan-Daten sind fehlerhaft (JSON nicht lesbar).');
    if (raw.version !== SUPPORTED_VERSION) {
      if (typeof raw.version === 'number') {
        throw new ScheduleError('Das Datenformat (Version ' + raw.version + ') ist neuer als diese Seite – bitte neu laden.');
      }
      throw new ScheduleError('Die Plan-Daten sind fehlerhaft (JSON nicht lesbar).');
    }
    if (typeof raw.generated !== 'string' || !Array.isArray(raw.areas) || !raw.days || typeof raw.timezone !== 'string') {
      throw new ScheduleError('Die Plan-Daten sind fehlerhaft (JSON nicht lesbar).');
    }
    var cal;
    try { cal = new Calendar(raw.timezone); } catch (e) { throw new ScheduleError('Die Plan-Daten sind fehlerhaft (Zeitzone ' + raw.timezone + ').'); }
    var generated = Date.parse(raw.generated);
    if (isNaN(generated)) throw new ScheduleError('Die Plan-Daten sind fehlerhaft (Zeitstempel ' + raw.generated + ').');

    var areas = raw.areas.map(function (a) { return { id: String(a.id), name: String(a.name) }; });
    var byId = {};
    areas.forEach(function (a) { byId[a.id] = a; });

    var dayKeys = [], byArea = {};
    Object.keys(raw.days).forEach(function (key) {
      var ymd = key.split('-').map(Number);
      if (ymd.length !== 3 || ymd.some(isNaN)) throw new ScheduleError('Die Plan-Daten sind fehlerhaft (Datum ' + key + ').');
      dayKeys.push(key);
      var perArea = raw.days[key];
      Object.keys(perArea).forEach(function (areaId) {
        var area = byId[areaId];
        if (!area) return; // unbekannte Fläche: ignorieren
        perArea[areaId].forEach(function (pair) {
          var start = pair && pair.length === 2 ? time(pair[0], ymd, cal) : null;
          var end = pair && pair.length === 2 ? time(pair[1], ymd, cal) : null;
          if (start === null || end === null || !(start < end)) {
            throw new ScheduleError('Die Plan-Daten sind fehlerhaft (Zeitraum ' + JSON.stringify(pair) + ' am ' + key + ').');
          }
          (byArea[areaId] = byArea[areaId] || []).push({ area: area, start: start, end: end });
        });
      });
    });
    dayKeys.sort();
    Object.keys(byArea).forEach(function (id) { byArea[id].sort(function (a, b) { return a.start - b.start; }); });

    var weeks = Array.isArray(raw.weeks) ? raw.weeks.filter(function (w) { return w && w.start && w.end; }) : [];
    return {
      generated: generated,
      calendar: cal,
      areas: areas,
      dayKeys: dayKeys,
      days: dayKeys.map(function (k) { return cal.fromKey(k); }),
      daySet: dayKeys.reduce(function (s, k) { s[k] = true; return s; }, {}),
      byArea: byArea,
      weeks: weeks,
      source: raw.source || 'https://www.eissporthalle-ffm.de/de/eislaufen'
    };
  }

  function time(hhmm, ymd, cal) {
    if (typeof hhmm !== 'string') return null;
    var p = hhmm.split(':').map(Number);
    if (p.length !== 2 || isNaN(p[0]) || isNaN(p[1]) || p[0] < 0 || p[0] > 24 || p[1] < 0 || p[1] > 59) return null;
    return cal.date(ymd[0], ymd[1], ymd[2], p[0], p[1]);
  }

  // --- Abfragen ---------------------------------------------------------------------------

  function firstDay(s) { return s.days[0]; }
  function lastDay(s) { return s.days[s.days.length - 1]; }

  /** Liegt für den Tag von `ms` ein Plan vor? */
  function covers(s, ms) { return !!s.daySet[s.calendar.dayKey(ms)]; }

  function intervals(s, area) { return s.byArea[area.id] || []; }

  function intervalsOnDay(s, area, ms) {
    var key = s.calendar.dayKey(ms);
    return intervals(s, area).filter(function (iv) { return s.calendar.dayKey(iv.start) === key; });
  }

  /** {kind: 'open', until} | {kind: 'closed', opensAt (oder null)} | {kind: 'unknown'} */
  function state(s, area, ms) {
    if (!covers(s, ms)) return { kind: 'unknown' };
    var all = intervals(s, area);
    for (var i = 0; i < all.length; i++) {
      if (all[i].start <= ms && ms < all[i].end) return { kind: 'open', until: all[i].end };
    }
    for (var j = 0; j < all.length; j++) {
      if (all[j].start > ms) return { kind: 'closed', opensAt: all[j].start };
    }
    return { kind: 'closed', opensAt: null };
  }

  /**
   * Zustand aller Flächen. Mit `openFirst` stehen offene oben, die als nächste schließende zuerst;
   * danach die geschlossenen, die als nächste öffnende zuerst. Bei Gleichstand gilt die Reihenfolge des Plans.
   */
  function status(s, ms, openFirst) {
    var all = s.areas.map(function (a) { return { area: a, state: state(s, a, ms) }; });
    if (!openFirst) return all;
    function key(st) {
      if (st.kind === 'open') return [0, st.until];
      if (st.kind === 'closed' && st.opensAt != null) return [1, st.opensAt];
      return [st.kind === 'closed' ? 2 : 3, Infinity];
    }
    return all.map(function (x, i) { return { x: x, k: key(x.state).concat(i) }; })
      .sort(function (a, b) { return a.k[0] - b.k[0] || (a.k[1] < b.k[1] ? -1 : a.k[1] > b.k[1] ? 1 : 0) || a.k[2] - b.k[2]; })
      .map(function (e) { return e.x; });
  }

  /** Öffnungen und Schließungen im Zeitraum (ms, ms + duration], zeitlich sortiert. */
  function changes(s, ms, duration) {
    var end = ms + duration, result = [];
    s.areas.forEach(function (area, order) {
      intervals(s, area).forEach(function (iv) {
        if (iv.start > ms && iv.start <= end) result.push({ area: area, kind: 'opens', date: iv.start, order: order });
        if (iv.end > ms && iv.end <= end) result.push({ area: area, kind: 'closes', date: iv.end, order: order });
      });
    });
    return result.sort(function (a, b) { return a.date - b.date || a.order - b.order; });
  }

  /** Alle Änderungen vom Zeitpunkt `ms` bis Mitternacht. */
  function restOfDay(s, ms) {
    var midnight = s.calendar.addDays(s.calendar.startOfDay(ms), 1);
    return changes(s, ms, midnight - ms);
  }

  /** Zeiträume eines Tages, in denen alle Flächen gleichzeitig offen sind: [[start, end], …]. */
  function allOpen(s, dayMs) {
    var windows = null;
    s.areas.forEach(function (area) {
      var ivs = intervalsOnDay(s, area, dayMs).map(function (iv) { return [iv.start, iv.end]; });
      if (windows === null) { windows = ivs; return; }
      var next = [];
      windows.forEach(function (w) {
        ivs.forEach(function (iv) {
          var a = Math.max(w[0], iv[0]), b = Math.min(w[1], iv[1]);
          if (a < b) next.push([a, b]);
        });
      });
      windows = next;
    });
    return windows || [];
  }

  /** Wochen des Plans (aus `weeks`, sonst aus den Tagen): [{start, end, url, days: [ms…]}]. */
  function weekList(s) {
    var cal = s.calendar;
    var list = s.weeks.map(function (w) { return { start: w.start, end: w.end, url: w.url || null }; });
    if (!list.length) {
      s.dayKeys.forEach(function (key) {
        var ms = cal.fromKey(key), wd = (cal.parts(ms).wd + 6) % 7;
        var monday = cal.dayKey(cal.addDays(ms, -wd));
        if (!list.length || list[list.length - 1].start !== monday) {
          list.push({ start: monday, end: cal.dayKey(cal.addDays(ms, 6 - wd)), url: null });
        }
      });
    }
    return list.map(function (w) {
      var days = [], d = cal.fromKey(w.start), end = cal.fromKey(w.end);
      while (d <= end) { days.push(d); d = cal.addDays(d, 1); }
      return { start: w.start, end: w.end, url: w.url, days: days };
    });
  }

  // --- Stimmung ---------------------------------------------------------------------------

  function moodOf(st, ms) {
    switch (st.kind) {
      case 'open': return st.until - ms <= WINDOW ? 'lastRound' : 'open';
      case 'closed': return st.opensAt !== null && st.opensAt - ms <= WINDOW ? 'soon' : 'closed';
      default: return 'unknown';
    }
  }

  /** Stimmung der ganzen Halle: Sobald irgendwo länger offen ist, zählt das; sonst, was dem Eislaufen am nächsten ist. */
  function overallMood(statusList, ms) {
    var moods = statusList.map(function (x) { return moodOf(x.state, ms); });
    var order = ['open', 'lastRound', 'soon', 'closed'];
    for (var i = 0; i < order.length; i++) if (moods.indexOf(order[i]) >= 0) return order[i];
    return 'unknown';
  }

  function mood(s, ms) { return overallMood(status(s, ms), ms); }

  /** Tag, dessen Plan „Jetzt“ zeigt: heute, solange heute noch etwas offen ist oder öffnet, sonst morgen (falls im Plan). */
  function planDay(s, ms) {
    var cal = s.calendar, today = cal.startOfDay(ms);
    var stillToday = s.areas.some(function (a) {
      return intervalsOnDay(s, a, ms).some(function (iv) { return iv.end > ms; });
    });
    var next = cal.addDays(today, 1);
    if (stillToday || !covers(s, next)) return today;
    return next;
  }

  // --- Texte ------------------------------------------------------------------------------

  function Format(cal) { this.cal = cal; }

  /** „17:15“ */
  Format.prototype.time = function (ms) { var p = this.cal.parts(ms); return pad(p.h) + ':' + pad(p.min); };

  /** „Fr. 04.12.“ */
  Format.prototype.date = function (ms) {
    var p = this.cal.parts(ms);
    return WEEKDAYS[p.wd] + ' ' + pad(p.d) + '.' + pad(p.m) + '.';
  };

  /** „04.12.“ */
  Format.prototype.shortDate = function (ms) { var p = this.cal.parts(ms); return pad(p.d) + '.' + pad(p.m) + '.'; };

  /** „heute“, „morgen“ oder „Fr. 04.12.“ */
  Format.prototype.day = function (ms, now) {
    switch (this.cal.daysBetween(now, ms)) {
      case 0: return 'heute';
      case 1: return 'morgen';
      default: return this.date(ms);
    }
  };

  /** „um 17:15“ bzw. „morgen um 09:00“ */
  Format.prototype.moment = function (ms, now) {
    if (this.cal.sameDay(ms, now)) return 'um ' + this.time(ms);
    return this.day(ms, now) + ' um ' + this.time(ms);
  };

  /** „2 Std. 15 Min.“ – angefangene Minuten zählen voll; mit geschützten Leerzeichen. */
  Format.prototype.duration = function (from, to) {
    var minutes = Math.max(0, Math.ceil((to - from) / MINUTE - 1e-9));
    var h = Math.floor(minutes / 60), m = minutes % 60;
    if (h === 0) return m + NBSP + 'Min.';
    if (m === 0) return h + NBSP + 'Std.';
    return h + NBSP + 'Std.' + NBSP + m + NBSP + 'Min.';
  };

  /** „Heute“, „Morgen · Fr. 04.12.“ oder „Mo. 07.12.“ */
  Format.prototype.dayTitle = function (ms, now) {
    var d = this.day(ms, now);
    if (d === 'heute') return 'Heute';
    if (d === 'morgen') return 'Morgen · ' + this.date(ms);
    return d;
  };

  var PILL = { open: 'Offen', lastRound: 'Letzte Runde', soon: 'Gleich', closed: 'Zu', unknown: 'Kein Plan' };
  var GREETING = { open: 'Eis gude!', lastRound: 'Letzte Runde!', soon: 'Gleich geht’s los.', closed: 'Alles zu.', unknown: 'Kein Plan.' };
  Format.prototype.pill = function (m) { return PILL[m]; };
  Format.prototype.greeting = function (m) { return GREETING[m]; };

  /** Ein Satz zur Lage: „2 von 4 Flächen sind offen.“ bzw. wann es weitergeht. */
  Format.prototype.summary = function (statusList, now) {
    var open = statusList.filter(function (x) { return x.state.kind === 'open'; }).length;
    var n = statusList.length;
    if (open === n && open > 1) return 'Alle ' + open + ' Flächen sind offen.';
    if (open === 1 && n === 1) return 'Die Fläche ist offen.';
    if (open === 1) return '1 von ' + n + ' Flächen ist offen.';
    if (open >= 2) return open + ' von ' + n + ' Flächen sind offen.';
    if (!statusList.some(function (x) { return x.state.kind !== 'unknown'; })) {
      return 'Die Halle hat für diesen Tag noch nichts veröffentlicht.';
    }
    var next = null;
    statusList.forEach(function (x) {
      if (x.state.kind === 'closed' && x.state.opensAt !== null && (next === null || x.state.opensAt < next)) next = x.state.opensAt;
    });
    if (next === null) return 'Keine weitere Öffnung im Plan.';
    if (this.cal.sameDay(next, now)) return 'Ab ' + this.time(next) + ' geht’s weiter.';
    var day = this.day(next, now);
    return day.charAt(0).toUpperCase() + day.slice(1) + ' ab ' + this.time(next) + ' geht’s weiter.';
  };

  /** Teile der Erklärung, z. B. ["noch 2 Std. 15 Min.", "bis 17:00"] – getrennt durch „ · “. */
  Format.prototype.detailParts = function (st, now) {
    switch (st.kind) {
      case 'open':
        return ['noch ' + this.duration(now, st.until), 'bis ' + this.time(st.until)];
      case 'closed':
        if (st.opensAt === null) return ['keine weitere Öffnung im Plan'];
        if (this.cal.sameDay(st.opensAt, now)) return ['öffnet um ' + this.time(st.opensAt), 'in ' + this.duration(now, st.opensAt)];
        return ['öffnet ' + this.moment(st.opensAt, now)];
      default:
        return ['für diesen Tag ist noch kein Plan online'];
    }
  };

  Format.prototype.detail = function (st, now) { return this.detailParts(st, now).join(' · '); };

  /** „Außenfläche öffnet um 17:15“ */
  Format.prototype.changeTitle = function (c) {
    return c.area.name + ' ' + (c.kind === 'opens' ? 'öffnet' : 'schließt') + ' um ' + this.time(c.date);
  };

  /** „in 20 Min.“ */
  Format.prototype.changeCountdown = function (c, now) { return 'in ' + this.duration(now, c.date); };

  Format.prototype.change = function (c, now) { return this.changeTitle(c) + ' (' + this.changeCountdown(c, now) + ')'; };

  /** „09:00–15:45, 18:15–22:30“ oder „geschlossen“ */
  Format.prototype.ranges = function (pairs) {
    var self = this;
    if (!pairs.length) return 'geschlossen';
    return pairs.map(function (p) { return self.time(p[0]) + '–' + self.time(p[1]); }).join(', ');
  };

  return {
    SUPPORTED_VERSION: SUPPORTED_VERSION, WINDOW: WINDOW, ScheduleError: ScheduleError, Calendar: Calendar,
    parse: parse, firstDay: firstDay, lastDay: lastDay, covers: covers, intervals: intervals,
    intervalsOnDay: intervalsOnDay, state: state, status: status, changes: changes, restOfDay: restOfDay,
    allOpen: allOpen, weekList: weekList, moodOf: moodOf, overallMood: overallMood, mood: mood,
    planDay: planDay, Format: Format
  };
})();
