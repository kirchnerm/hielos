// Hielos – Oberfläche der Web-App. Baut die Ansichten der iOS-App nach (Jetzt, Abfrage) und ersetzt
// „Hinweise“ durch „Woche“. Breit stehen „Jetzt“ (links, bleibt stehen) und „Woche“ nebeneinander;
// die Abfrage steckt dort in der Woche: Ein Klick in einen Tag zeigt links, was dann offen ist.
/* global Hielos */
(function () {
  'use strict';

  var H = Hielos;
  var CFG = window.HIELOS_CONFIG || {};
  var STORE = 'hielos.schedule.v1';
  var MAX_AGE = 30 * 60 * 1000;
  var TABS = ['jetzt', 'abfrage', 'woche'];
  var BERLIN = new H.Calendar('Europe/Berlin');

  var app = document.getElementById('app');
  // Liste aller Zeiten (vom Build fertig im HTML): wandert in die Woche und überlebt jedes Neuzeichnen.
  var allTimes = document.getElementById('alle-zeiten');
  function placeAllTimes() {
    var slot = document.getElementById('all-times-slot');
    if (!slot || !allTimes || allTimes.parentNode === slot) return;
    if (!allTimes.hasAttribute('data-moved')) { allTimes.open = false; allTimes.setAttribute('data-moved', ''); }
    slot.appendChild(allTimes);
  }
  var st = {
    schedule: null, error: null, loading: false, lastFetch: 0,
    tab: 0, scroll: [0, 0, 0],
    query: { choice: 'today', day: null, time: null },
    pinned: false,  // breit: Links steht der gewählte Zeitpunkt statt „Jetzt“.
    week: null
  };

  // --- Uhr: ?jetzt=2026-12-04T16:50 stellt sie für Screenshots (Ortszeit der Halle) ---------
  var clockOffset = 0;
  (function () {
    var m = /[?&]jetzt=(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)/.exec(location.search);
    if (!m) return;
    var target = BERLIN.date(+m[1], +m[2], +m[3], +m[4], +m[5]);
    clockOffset = target - Math.floor(Date.now() / 60000) * 60000;
  })();
  function now() { return Date.now() + clockOffset; }

  // --- Kleinigkeiten ----------------------------------------------------------------------
  function esc(s) {
    return String(s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function cap(s) { return s.charAt(0).toUpperCase() + s.slice(1); }
  function wide() { return window.matchMedia('(min-width: 900px)').matches; }

  // --- Zeichen ----------------------------------------------------------------------------
  function cubito(mood) {
    var name = { open: 'offen', lastRound: 'letzte-runde', soon: 'gleich', closed: 'zu', unknown: 'kein-plan' }[mood];
    return '<div class="cubito" aria-hidden="true">' + (CFG.cubito && CFG.cubito[name] || '') + '</div>';
  }

  /** Fläche von oben: Hallen tragen ein Dach, der Ring ist ein Ring; grün gefüllt heißt offen, gelb macht gleich zu. */
  function glyph(areaId, mood) {
    var outline = mood === 'open' || mood === 'lastRound' ? 'var(--nacht)'
      : mood === 'soon' ? 'var(--segment)' : mood ? 'var(--glyph-off)' : 'var(--ink)';
    var fill = mood === 'open' ? 'var(--eisgruen)' : mood === 'lastRound' ? 'var(--flutlicht)' : 'var(--well)';
    var pen = ' fill="none" stroke="' + outline + '" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"';
    function pill(x, y, w, h) {
      return '<rect x="' + x + '" y="' + y + '" width="' + w + '" height="' + h + '" rx="' + h / 2 + '" fill="' + fill +
        '" stroke="' + outline + '" stroke-width="2.5"/>';
    }
    function roof(x0, x1, y, rise) {
      return '<path d="M' + x0 + ' ' + y + 'Q' + (x0 + x1) / 2 + ' ' + (y - rise) + ' ' + x1 + ' ' + y + '"' + pen + '/>';
    }
    var body;
    switch (areaId) {
      case 'grosse-halle': body = roof(6, 42, 7, 9) + pill(3, 12, 42, 21); break;
      case 'kleine-halle': body = roof(12, 36, 11, 7) + pill(10, 16, 28, 17); break;
      case 'aussenring':
        body = '<rect x="6.5" y="8.5" width="35" height="20" rx="10" fill="none" stroke="' + outline + '" stroke-width="10"/>' +
          '<rect x="6.5" y="8.5" width="35" height="20" rx="10" fill="none" stroke="' + fill + '" stroke-width="5"/>';
        break;
      default: body = pill(3, 9, 42, 21);
    }
    return '<svg class="glyph" viewBox="0 0 48 36" aria-hidden="true">' + body + '</svg>';
  }

  var ARROW_UP = '<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M7 12.5V2M2.5 6.5L7 2l4.5 4.5" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  var ARROW_DOWN = '<svg viewBox="0 0 14 14" aria-hidden="true"><path d="M7 1.5V12M2.5 7.5L7 12l4.5-4.5" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  var WARN = '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M8 1.5L15 14H1z" fill="currentColor" stroke="currentColor" stroke-width="1.5" stroke-linejoin="round"/><path d="M8 6v3.6M8 11.8v.1" stroke="#fff" stroke-width="1.8" stroke-linecap="round"/></svg>';
  function chevron(dir) {
    var d = dir < 0 ? 'M10 2L4 8l6 6' : 'M6 2l6 6-6 6';
    return '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="' + d + '" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  }

  /** Zwei Kufenspuren nebeneinander: dünn, rund, nie gerade. */
  function traces() {
    var w = 360, h = 34, swing = h * 0.4, d = '';
    [0, 9].forEach(function (shift) {
      var y = h * 0.42 + shift;
      d += 'M16 ' + y + 'C' + w * 0.32 + ' ' + (y - swing) + ' ' + w * 0.6 + ' ' + (y + swing) + ' ' + (w - 16) + ' ' + (y - swing * 0.5);
    });
    return '<svg class="traces" viewBox="0 0 360 34" preserveAspectRatio="none" aria-hidden="true"><path d="' + d +
      '" fill="none" stroke="var(--trace)" stroke-width="2.5" stroke-linecap="round" vector-effect="non-scaling-stroke"/></svg>';
  }

  // --- Bausteine (wie Components.swift) ---------------------------------------------------
  function sectionTitle(text, tag) {
    return '<' + (tag || 'h2') + ' class="section-title">' + esc(text) + '</' + (tag || 'h2') + '>';
  }

  function hero(dateLine, mood, fmt, summary, small) {
    var greeting = fmt.greeting(mood);
    var cls = 'greeting' + (greeting.length <= 10 ? ' short' : '') + (mood === 'open' || mood === 'lastRound' ? ' lit' : '');
    return '<div class="hero' + (small ? ' small' : '') + '">' + traces() +
      '<div class="hero-text"><div class="date-line num">' + esc(dateLine) + '</div>' +
      '<p class="' + cls + '">' + esc(greeting) + '</p>' +
      '<p class="summary">' + esc(summary) + '</p></div>' + cubito(mood) + '</div>';
  }

  function areaCard(status, at, fmt) {
    var mood = H.moodOf(status.state, at);
    var parts = fmt.detailParts(status.state, at).map(function (p) { return '<span class="part">' + esc(p) + '</span>'; });
    return '<div class="card area-card">' + glyph(status.area.id, mood) +
      '<div class="area-text"><h3 class="area-name">' + esc(status.area.name) + '</h3>' +
      '<div class="detail num">' + parts.join('<span class="sep"> · </span>') + '</div></div>' +
      '<span class="pill ' + mood + '">' + esc(fmt.pill(mood)) + '</span></div>';
  }

  function areaList(statusList, at, fmt) {
    return '<div class="area-list">' + statusList.map(function (s) { return areaCard(s, at, fmt); }).join('') + '</div>';
  }

  function changeRows(list, at, fmt) {
    if (!list.length) return '<div class="card"><p class="quiet">Bleibt alles, wie es ist.</p></div>';
    return '<div class="card rows">' + list.map(function (c) {
      var opens = c.kind === 'opens';
      return '<div class="row"><span class="badge' + (opens ? ' lit' : '') + '">' + (opens ? ARROW_UP : ARROW_DOWN) + '</span>' +
        '<div><div class="row-title num">' + esc(fmt.changeTitle(c)) + '</div>' +
        '<div class="row-sub num">' + esc(fmt.changeCountdown(c, at)) + '</div></div></div>';
    }).join('') + '</div>';
  }

  /** Tagesbalken aller Flächen von 7 bis 23 Uhr, wie auf dem Wochenplan der Halle. */
  function dayPlan(s, day, marker, showsTimes) {
    var cal = s.calendar, fmt = new H.Format(cal), start = cal.startOfDay(day);
    function frac(ms) {
      var hours = (ms - start) / 3600000;
      // Über die Zeitumstellung hinweg zählt die Uhrzeit, nicht die vergangene Zeit.
      var p = cal.parts(ms);
      if (cal.sameDay(ms, day)) hours = p.h + p.min / 60;
      return Math.min(Math.max((hours - 7) / 16, 0), 1) * 100;
    }
    var html = '<div class="dayplan">';
    s.areas.forEach(function (area) {
      var ivs = H.intervalsOnDay(s, area, day);
      html += '<div><div class="dp-head"><span class="dp-name">' + esc(area.name) + '</span>';
      if (showsTimes) {
        html += '<span class="dp-times num">' + esc(fmt.ranges(ivs.map(function (iv) { return [iv.start, iv.end]; }))) + '</span>';
      } else {
        html += '<span class="visually-hidden">: ' + esc(fmt.ranges(ivs.map(function (iv) { return [iv.start, iv.end]; }))) + '</span>';
      }
      html += '</div><div class="bar" aria-hidden="true">';
      ivs.forEach(function (iv) {
        var a = frac(iv.start), b = frac(iv.end);
        html += '<span class="seg" style="left:' + a.toFixed(3) + '%;width:' + (b - a).toFixed(3) + '%"></span>';
      });
      if (marker !== null && marker !== undefined && cal.sameDay(marker, day)) {
        html += '<span class="mark" style="left:' + frac(marker).toFixed(3) + '%"></span>';
      }
      html += '</div></div>';
    });
    html += '<div class="hours num" aria-hidden="true"><span>7</span><span>11</span><span>15</span><span>19</span><span>23</span></div></div>';
    return html;
  }

  function allOpenLine(s, day, fmt) {
    var w = H.allOpen(s, day);
    if (!w.length) return '';
    var n = s.areas.length;
    return '<div class="all-open num"><span class="dot" aria-hidden="true"></span>Alle ' + n + ' Flächen offen: ' + esc(fmt.ranges(w)) + '</div>';
  }

  /** Fußzeile eines Bildschirms. Breit steht der App-Hinweis links unter „Jetzt“, nicht hier (noApp). */
  function sourceFooter(s, at, noApp) {
    var html = '<footer class="source-footer">' + (noApp ? '' : appHint());
    if (st.error) html += '<p class="error">' + WARN + '<span>' + esc(st.error) + '</span></p>';
    html += '<p>Inoffiziell, ohne Gewähr. Quelle: <a href="https://www.eissporthalle-ffm.de/de/eislaufen" rel="noopener">eissporthalle-ffm.de</a></p>';
    html += legalLinks();
    return html + '</footer>';
  }

  var SHEETS = /^#(film|impressum|datenschutz|beta)$/;

  // --- Installieren auf Android ----------------------------------------------------------
  // Chrome & Co. melden mit „beforeinstallprompt“, dass sie die Seite als App installieren können;
  // das Ereignis heben wir für den Knopf auf. Ohne das Ereignis (Firefox, Ecosia, schon installiert)
  // bleibt der Weg über das Browsermenü.
  // Zum Ausprobieren: ?beta=test tut so, als wäre es Android, und zeigt den Beta-Aufruf bei jedem Laden.
  var BETA_TEST = /[?&]beta=test(&|$)/.test(location.search);
  var ANDROID = BETA_TEST || /Android/i.test(navigator.userAgent);
  // Aufruf zum Android-Test in Google Play (Blatt #beta); an, solange site.json „androidBeta“ hat.
  var BETA = ANDROID && !!CFG.androidBeta;
  var INSTALLED = 'hielos.installed.v1';
  var installPrompt = null;
  function inApp() {
    return window.matchMedia('(display-mode: standalone)').matches || window.matchMedia('(display-mode: minimal-ui)').matches;
  }
  function installed() {
    try { return inApp() || localStorage.getItem(INSTALLED) === '1'; } catch (e) { return inApp(); }
  }
  function markInstalled() {
    try { localStorage.setItem(INSTALLED, '1'); } catch (e) { /* gesperrt */ }
  }
  if (inApp()) markInstalled();
  window.addEventListener('beforeinstallprompt', function (e) {
    e.preventDefault();
    installPrompt = e;
    // Bietet der Browser die Installation an, ist die App (wieder) nicht installiert.
    try { localStorage.removeItem(INSTALLED); } catch (err) { /* gesperrt */ }
    render();
    updatePopup();
  });
  window.addEventListener('appinstalled', function () {
    installPrompt = null;
    markInstalled();
    render();
    if (!BETA) hidePopup();
  });
  function install() {
    if (!installPrompt) return;
    var p = installPrompt;
    installPrompt = null;
    p.prompt();
    p.userChoice.then(function (choice) {
      // Abgelehnt: Das Ereignis ist verbraucht; bis Chrome es neu schickt, bleibt der Menü-Hinweis.
      if (choice.outcome === 'accepted') markInstalled();
      render();
    }, function () { render(); });
  }

  /** Android: Eis gude! als App auf den Startbildschirm. */
  function androidHint() {
    if (CFG.mode === 'standalone') {
      // Die Datei-Version lässt sich nicht installieren, die Online-Version schon.
      return '<a class="app-hint" href="' + esc(CFG.baseUrl) + '" rel="noopener">' +
        '<span><strong>Eis gude! als App</strong>' +
        '<span>' + esc(CFG.baseUrl.replace(/^https?:\/\/|\/$/g, '')) + ' im Browser öffnen und auf den Startbildschirm legen.</span></span></a>';
    }
    // Solange Tester gesucht werden, steht hier immer der Beta-Aufruf (statt der Installationskarte).
    if (BETA) return betaCard();
    if (installed()) return '';
    return installCard();
  }

  /** Aufruf zum Android-Test: öffnet das Blatt #beta mit den drei Schritten. */
  function betaCard() {
    // Die Datei-Version hat keine Icons dabei.
    var icon = CFG.mode === 'standalone' ? '' : '<img src="icons/icon-192.png" alt="" width="44" height="44">';
    return '<a class="app-hint beta-hint" href="#beta">' + icon +
      '<span><strong>Android-Tester gesucht!</strong>' +
      '<span>' + (ANDROID ? '' : 'Du hast ein Android-Handy? ') +
      'Hilf mit, dass Eis gude! in den Play Store kommt. Bist de dabei?</span></span></a>';
  }

  /** Die Karte selbst: Knopf, wenn der Browser installieren kann, sonst der Weg übers Menü. */
  function installCard() {
    var icon = '<img src="icons/icon-192.png" alt="" width="44" height="44">';
    if (installPrompt) {
      return '<button class="app-hint" type="button" data-action="install">' + icon +
        '<span><strong>Eis gude! auf den Startbildschirm</strong>' +
        '<span>Als App installieren: startet ohne Browserleiste und zeigt den Plan auch offline.</span></span></button>';
    }
    return '<div class="app-hint">' + icon +
      '<span><strong>Eis gude! als App</strong>' +
      '<span>Im Browsermenü <span class="menu-dots" aria-label="Menü">⋮</span> „App installieren“ oder „Zum Startbildschirm hinzufügen“ wählen.</span></span></div>';
  }

  // --- Erklär-Popup (Android) --------------------------------------------------------------
  // Fährt nach ein paar Sekunden unten herein, verschwindet von selbst wieder (außer man fasst es an)
  // und kommt erst nach POP_PAUSE wieder. In der installierten App und nach der Installation nie.
  // Solange der Android-Test läuft, wirbt das Popup dafür (eigener Merker, auch in der installierten App,
  // Pause eine Woche); danach wieder fürs Installieren.
  var POP_SEEN = BETA ? 'hielos.betaPopup.v1' : 'hielos.installPopup.v1';
  var POP_DELAY = 4000, POP_SHOW = 15000, POP_PAUSE = (BETA ? 7 : 14) * 24 * 3600 * 1000;
  var pop = null, popTimer = null;
  function popupDue() {
    if (BETA_TEST && BETA) return !pop;
    if (!ANDROID || CFG.mode !== 'hosted' || (installed() && !BETA)) return false;
    try { return Date.now() - (+localStorage.getItem(POP_SEEN) || 0) > POP_PAUSE; } catch (e) { return false; }
  }
  function showPopup() {
    if (pop || !popupDue()) return;
    // Nicht über Film, Impressum oder Datenschutz legen; später nochmal versuchen.
    if (SHEETS.test(location.hash)) { setTimeout(showPopup, POP_DELAY); return; }
    try { localStorage.setItem(POP_SEEN, String(Date.now())); } catch (e) { /* gesperrt */ }
    pop = document.createElement('div');
    pop.className = 'install-pop';
    pop.setAttribute('role', 'dialog');
    pop.setAttribute('aria-label', BETA ? 'Android-Tester gesucht' : 'Eis gude! als App');
    updatePopup();
    document.body.appendChild(pop);
    // Erst im nächsten Bild die Klasse setzen, damit die Einfahr-Animation läuft.
    requestAnimationFrame(function () { requestAnimationFrame(function () { if (pop) pop.classList.add('in'); }); });
    popTimer = setTimeout(hidePopup, POP_SHOW);
    pop.addEventListener('pointerdown', holdPopup);
    pop.addEventListener('focusin', holdPopup);
  }
  function holdPopup() {
    if (!pop || !popTimer) return;
    clearTimeout(popTimer);
    popTimer = null;
    pop.classList.add('held');
  }
  function updatePopup() {
    if (!pop) return;
    pop.innerHTML = (BETA ? betaCard() : installCard()) +
      '<button class="install-pop-close" type="button" data-action="install-close" aria-label="Schließen">' +
      '<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"/></svg></button>' +
      '<span class="install-pop-timer" aria-hidden="true"></span>';
  }
  function hidePopup() {
    if (!pop) return;
    var el = pop;
    pop = null;
    clearTimeout(popTimer);
    popTimer = null;
    el.classList.remove('in');
    el.classList.add('out');
    setTimeout(function () { if (el.parentNode) el.parentNode.removeChild(el); }, 400);
  }

  /** Hinweis auf die App: auf Android zum Installieren, sonst die iPhone-App im App Store.
   *  Solange Android-Tester gesucht werden, steht der Aufruf auf allen Geräten darüber. */
  function appHint() {
    if (ANDROID) return androidHint();
    var beta = CFG.androidBeta ? betaCard() : '';
    if (!CFG.appStoreUrl) return beta;
    var icon = CFG.mode === 'standalone' ? '' : '<img src="icons/icon-180.png" alt="" width="44" height="44">';
    return beta + '<a class="app-hint" href="' + esc(CFG.appStoreUrl) + '" rel="noopener">' + icon +
      '<span><strong>Eis gude! fürs iPhone</strong>' +
      '<span>Mit Widget und Erinnerung, bevor die Fläche öffnet. Kostenlos im App Store.</span></span></a>';
  }

  function legalLinks() {
    var other = CFG.mode === 'standalone'
      ? '<a href="' + esc(CFG.baseUrl) + '" rel="noopener">Online-Version</a>'
      : '<a href="Eis-gude.html" download>Als Datei laden</a>';
    return '<p class="legal-links"><a href="#film">Der Film</a><a href="#impressum">Impressum</a><a href="#datenschutz">Datenschutz</a>' +
      (CFG.androidBeta ? '<a href="#beta">Android-Beta</a>' : '') + other + '</p>';
  }

  function noSchedule() {
    var body = st.loading
      ? '<p>Lade Plan …</p>'
      : '<h2>Kein Plan.</h2><p>' + esc(st.error || 'Kein Netz, kein Plan.') + '</p>' +
        '<button class="button" type="button" data-action="refresh">Nochmal schauen</button>';
    return '<div class="no-plan">' + cubito('unknown') + body + '</div>';
  }

  // --- Jetzt ------------------------------------------------------------------------------
  function renderNow(at) {
    var s = st.schedule;
    if (!s) return noSchedule();
    if (st.pinned && wide()) return renderPicked(at);
    var fmt = new H.Format(s.calendar);
    var status = H.status(s, at, true), mood = H.overallMood(status, at);
    var soon = H.changes(s, at, H.WINDOW), day = H.planDay(s, at);
    var html = '<h2 class="visually-hidden">Jetzt</h2>' +
      hero(fmt.date(at) + ' · ' + fmt.time(at) + ' Uhr', mood, fmt, fmt.summary(status, at));
    // Tag ohne Plan: Die Kopfkarte sagt alles.
    if (mood !== 'unknown') {
      html += areaList(status, at, fmt);
      html += sectionTitle('Nächste 30 Minuten') + changeRows(soon, at, fmt);
    }
    // Breit: App-Hinweis links unter „Nächste 30 Minuten“ (die Fußzeile ganz unten ist zu weit weg).
    if (wide()) html += appHint();
    // Breit steht der Tag schon in der Woche daneben.
    if (H.covers(s, day)) {
      html += '<div class="narrow-only">' + sectionTitle(fmt.dayTitle(day, at)) +
        '<div class="card" style="padding:0">' + dayPlan(s, day, at, false) + '</div></div>';
    }
    return html + sourceFooter(s, at);
  }

  /** Breit, links: der in der Woche gewählte Zeitpunkt – aufgebaut wie „Jetzt“. */
  function renderPicked(at) {
    var s = st.schedule, fmt = new H.Format(s.calendar), moment = queryMoment(s, at);
    var status = H.status(s, moment, true), mood = H.overallMood(status, moment);
    var html = '<h2 class="visually-hidden">Gewählter Zeitpunkt</h2>' +
      hero(fmt.date(moment) + ' · ' + fmt.time(moment) + ' Uhr', mood, fmt, fmt.summary(status, moment));
    if (mood !== 'unknown') {
      html += areaList(status, moment, fmt) +
        sectionTitle('In den 30 Minuten danach') + changeRows(H.changes(s, moment, H.WINDOW), moment, fmt);
    }
    return html + '<button class="button back-now" type="button" data-action="now">Zurück zu jetzt</button>' + appHint();
  }

  // --- Abfrage ----------------------------------------------------------------------------
  function queryMoment(s, at) {
    var cal = s.calendar, q = st.query;
    var dayKey = q.choice === 'today' ? cal.dayKey(at)
      : q.choice === 'tomorrow' ? cal.dayKey(cal.addDays(at, 1))
      : (q.day || cal.dayKey(at));
    var d = dayKey.split('-').map(Number), t = (q.time || new H.Format(cal).time(at)).split(':').map(Number);
    return cal.date(d[0], d[1], d[2], t[0], t[1]);
  }

  function renderQueryControls() {
    var s = st.schedule, at = now(), cal = s.calendar, fmt = new H.Format(cal);
    if (!st.query.time) st.query.time = fmt.time(at);
    var today = cal.dayKey(at);
    var min = s.dayKeys.length && s.dayKeys[0] < today ? s.dayKeys[0] : today;
    var max = s.dayKeys.length && s.dayKeys[s.dayKeys.length - 1] > today ? s.dayKeys[s.dayKeys.length - 1] : today;
    if (!st.query.day) st.query.day = today;
    function seg(choice, label) {
      return '<button type="button" data-choice="' + choice + '" aria-pressed="' + (st.query.choice === choice) + '">' + label + '</button>';
    }
    return '<h2 class="big-title">Wann willst du aufs Eis?</h2>' +
      '<div class="card picker" id="picker"><div class="segments" role="group" aria-label="Tag">' +
      seg('today', 'Heute') + seg('tomorrow', 'Morgen') + seg('other', 'Datum') + '</div>' +
      '<label class="field" id="field-day"' + (st.query.choice === 'other' ? '' : ' hidden') + '><span>Datum</span>' +
      '<input type="date" id="q-day" value="' + st.query.day + '" min="' + min + '" max="' + max + '"></label>' +
      '<label class="field"><span>Uhrzeit</span><input type="time" id="q-time" step="300" value="' + st.query.time + '"></label></div>' +
      '<div id="query-result" aria-live="polite"></div>';
  }

  function renderQueryResult(at) {
    var s = st.schedule, fmt = new H.Format(s.calendar), moment = queryMoment(s, at);
    var status = H.status(s, moment, true), mood = H.overallMood(status, moment);
    var html = hero(fmt.date(moment) + ' · ' + fmt.time(moment) + ' Uhr', mood, fmt, fmt.summary(status, moment), true);
    if (H.covers(s, moment)) {
      html += areaList(status, moment, fmt) + sectionTitle('Tagesplan') +
        '<div class="card" style="padding:0">' + dayPlan(s, moment, moment, true).replace('class="dayplan"', 'class="dayplan" style="padding-top:16px"') + '</div>';
    }
    return html + sourceFooter(s, at);
  }

  // --- Woche ------------------------------------------------------------------------------
  function renderWeek(at) {
    var s = st.schedule, cal = s.calendar, fmt = new H.Format(cal), weeks = H.weekList(s);
    if (!weeks.length) return '<h2 class="big-title">Wochenplan</h2>' + sourceFooter(s, at);
    var today = cal.dayKey(at);
    var picked = st.pinned && wide() ? queryMoment(s, at) : null, pickedKey = picked && cal.dayKey(picked);
    if (st.week === null || st.week >= weeks.length) {
      st.week = 0;
      weeks.forEach(function (w, i) { if (w.start <= today && today <= w.end) st.week = i; });
      if (today > weeks[weeks.length - 1].end) st.week = weeks.length - 1;
    }
    var w = weeks[st.week];
    var hint = w.start <= today && today <= w.end ? 'Diese Woche'
      : st.week > 0 && weeks[st.week - 1].start <= today && today <= weeks[st.week - 1].end ? 'Nächste Woche'
      : 'Woche ' + (st.week + 1) + ' von ' + weeks.length;
    var html = '<h2 class="big-title">Wochenplan</h2>' +
      '<div class="card week-nav"><button class="round-btn" type="button" data-week="-1" aria-label="Vorige Woche"' + (st.week === 0 ? ' disabled' : '') + '>' + chevron(-1) + '</button>' +
      '<div class="label"><div class="range num">' + esc(fmt.shortDate(w.days[0])) + ' – ' + esc(fmt.shortDate(w.days[w.days.length - 1])) + '</div>' +
      '<div class="hint">' + esc(hint) + '</div></div>' +
      '<button class="round-btn" type="button" data-week="1" aria-label="Nächste Woche"' + (st.week === weeks.length - 1 ? ' disabled' : '') + '>' + chevron(1) + '</button></div>';
    html += '<div class="week-days">';
    w.days.forEach(function (day) {
      var key = cal.dayKey(day), isToday = key === today, isPicked = key === pickedKey;
      var title = isToday ? 'Heute · ' + fmt.date(day) : cal.daysBetween(at, day) === 1 ? 'Morgen · ' + fmt.date(day) : fmt.date(day);
      // Breit beginnt die laufende Woche bei heute (CSS blendet vergangene Tage aus).
      var past = key < today && w.start <= today && today <= w.end && !isPicked;
      html += '<div class="day' + (isToday ? ' today' : '') + (past ? ' past' : '') + '">' + sectionTitle(title, 'h3');
      if (!H.covers(s, day)) {
        html += '<div class="card"><p class="quiet">Für diesen Tag ist noch kein Plan online.</p></div></div>';
        return;
      }
      var any = s.areas.some(function (a) { return H.intervalsOnDay(s, a, day).length; });
      var marker = isPicked ? picked : isToday && !picked ? at : null;
      html += '<button type="button" class="card day-card' + (isPicked ? ' picked' : '') + '" data-day="' + key + '" aria-label="' + esc(fmt.date(day)) +
        (wide() ? ' auswählen' : ' in der Abfrage öffnen') + '"' + (isPicked ? ' aria-current="date"' : '') + '>' +
        dayPlan(s, day, marker, true) +
        (any ? allOpenLine(s, day, fmt) : '<div class="all-open">Kein öffentlicher Eislauf.</div>') + '</button></div>';
    });
    html += '</div>';
    if (w.url) html += '<p class="week-link"><a href="' + esc(w.url) + '" rel="noopener">Wochenplan der Halle (Original) ↗</a></p>';
    html += '<div id="all-times-slot"></div>';
    return html + sourceFooter(s, at);
  }

  // --- Zeichnen ---------------------------------------------------------------------------
  var queryBuiltFor = null;

  function render() {
    var at = now();
    document.getElementById('jetzt').innerHTML = renderNow(at);
    var q = document.getElementById('abfrage'), w = document.getElementById('woche');
    if (!st.schedule) {
      q.innerHTML = noSchedule();
      w.innerHTML = noSchedule();
      queryBuiltFor = null;
    } else {
      if (queryBuiltFor !== st.schedule) {
        q.innerHTML = renderQueryControls();
        queryBuiltFor = st.schedule;
      }
      document.getElementById('query-result').innerHTML = renderQueryResult(at);
      w.innerHTML = renderWeek(at);
      placeAllTimes();
      syncWeekTools(at);
      var foot = document.getElementById('wide-footer');
      if (foot) foot.innerHTML = sourceFooter(st.schedule, at, true).replace('class="source-footer"', 'class="source-footer-inner"') + aboutText();
    }
    app.setAttribute('data-ready', '');
    fitDetails();
    stickNow();
  }

  /** Breit: Links bleibt stehen; ist die Spalte höher als das Fenster, erst wenn ihr Ende sichtbar ist. */
  function stickNow() {
    var el = document.getElementById('jetzt');
    el.style.top = wide() ? Math.min(16, window.innerHeight - el.offsetHeight - 16) + 'px' : '';
  }

  // --- Breit: Zeitpunkt über der Woche ----------------------------------------------------
  var toolsBuiltFor = null;
  function syncWeekTools(at) {
    var box = document.getElementById('week-tools'), s = st.schedule;
    if (!box || !s) return;
    var cal = s.calendar, fmt = new H.Format(cal);
    if (toolsBuiltFor !== s) {
      var today = cal.dayKey(at);
      var min = s.dayKeys.length && s.dayKeys[0] < today ? s.dayKeys[0] : today;
      var max = s.dayKeys.length && s.dayKeys[s.dayKeys.length - 1] > today ? s.dayKeys[s.dayKeys.length - 1] : today;
      box.innerHTML = '<h2 class="big-title">Wochenplan</h2>' +
        '<div class="when" role="group" aria-label="Zeitpunkt wählen">' +
        '<input type="date" id="w-day" aria-label="Datum" min="' + min + '" max="' + max + '">' +
        '<input type="time" id="w-time" aria-label="Uhrzeit" step="300">' +
        '<button type="button" class="now-btn" data-action="now">Jetzt</button></div>' +
        '<p class="when-hint">Klick in einen Tag: Links steht, was dann offen ist.</p>';
      toolsBuiltFor = s;
    }
    var moment = st.pinned ? queryMoment(s, at) : at;
    var d = document.getElementById('w-day'), t = document.getElementById('w-time');
    if (document.activeElement !== d) d.value = cal.dayKey(moment);
    if (document.activeElement !== t) t.value = fmt.time(moment);
    box.querySelector('.now-btn').hidden = !st.pinned;
  }

  /** Breit: Tag (und Uhrzeit) wählen – links erscheint der Zeitpunkt, die Woche springt mit. */
  function pick(key, time) {
    var s = st.schedule, cal = s.calendar, at = now(), diff = cal.daysBetween(at, cal.fromKey(key));
    st.query.choice = diff === 0 ? 'today' : diff === 1 ? 'tomorrow' : 'other';
    st.query.day = key;
    if (time) st.query.time = time;
    st.pinned = true;
    H.weekList(s).forEach(function (w, i) { if (w.start <= key && key <= w.end) st.week = i; });
    syncQueryControls();
    render();
  }

  function unpin() {
    if (!st.pinned) return;
    st.pinned = false;
    st.query = { choice: 'today', day: null, time: null };
    queryBuiltFor = null;
    render();
  }

  /** Uhrzeit aus der Klickposition im Tagesbalken (7–23 Uhr), auf Viertelstunden gerundet. */
  function timeAt(card, x) {
    var bar = card.querySelector('.bar');
    if (!bar) return null;
    var r = bar.getBoundingClientRect();
    if (x < r.left - 8 || x > r.right + 8) return null;
    var mins = Math.round((7 * 60 + Math.min(Math.max((x - r.left) / r.width, 0), 1) * 16 * 60) / 15) * 15;
    mins = Math.min(mins, 23 * 60 - 15);
    return (mins < 600 ? '0' : '') + Math.floor(mins / 60) + ':' + (mins % 60 < 10 ? '0' : '') + mins % 60;
  }

  function aboutText() {
    return '<p class="about">„Eis gude!“ zeigt die Zeiten für den öffentlichen Eislauf in der Eissporthalle Frankfurt – ' +
      'Große Halle, Kleine Halle, Außenring und Außenfläche – nach den Wochenplänen der Halle. ' +
      'Ein privates Projekt, keine Seite der Eissporthalle.</p>';
  }

  /** Passt die Erklärung nicht in eine Zeile, bricht sie am Trennpunkt um (wie ViewThatFits). */
  function fitDetails() {
    var list = document.querySelectorAll('.detail');
    for (var i = 0; i < list.length; i++) {
      var el = list[i];
      if (!el.offsetParent) continue;
      el.classList.remove('wrapped');
      if (el.scrollHeight > 26) el.classList.add('wrapped');
    }
  }

  // --- Tabs -------------------------------------------------------------------------------
  function selectTab(i, opts) {
    if (i === st.tab && !(opts && opts.force)) return;
    if (!wide()) st.scroll[st.tab] = window.scrollY;
    st.tab = i;
    app.setAttribute('data-tab', String(i));
    var buttons = document.querySelectorAll('.tabbar button');
    for (var b = 0; b < buttons.length; b++) buttons[b].setAttribute('aria-selected', String(b === i));
    if (!(opts && opts.keepHash) && location.hash !== '#' + TABS[i]) history.replaceState(null, '', '#' + TABS[i]);
    if (!wide()) window.scrollTo(0, opts && opts.top ? 0 : st.scroll[i]);
    fitDetails();
  }

  function tabFromHash() {
    var i = TABS.indexOf(location.hash.slice(1));
    return i;
  }

  // --- Laden ------------------------------------------------------------------------------
  function adopt(schedule) {
    if (!st.schedule || schedule.generated >= st.schedule.generated) st.schedule = schedule;
  }

  function loadLocal() {
    var embedded = document.getElementById('plan');
    if (embedded) { try { adopt(H.parse(embedded.textContent)); } catch (e) { /* eingebauter Plan kaputt: egal */ } }
    try {
      var saved = JSON.parse(localStorage.getItem(STORE) || 'null');
      if (saved && saved.text) {
        adopt(H.parse(saved.text));
        st.lastFetch = saved.at || 0;
      }
    } catch (e) { /* kein oder alter Zwischenspeicher */ }
  }

  function refresh() {
    if (st.loading) return;
    st.loading = true;
    if (!st.schedule) render();
    var url = CFG.scheduleUrl + (CFG.scheduleUrl.indexOf('?') < 0 ? '?' : '&') + 't=' + Math.floor(Date.now() / 60000);
    fetch(url, { cache: 'no-cache' }).then(function (r) {
      if (!r.ok) throw new H.ScheduleError('Der Plan konnte nicht geladen werden (HTTP ' + r.status + ').');
      return r.text();
    }).then(function (text) {
      adopt(H.parse(text));
      st.error = null;
      st.lastFetch = Date.now();
      try { localStorage.setItem(STORE, JSON.stringify({ at: st.lastFetch, text: text })); } catch (e) { /* voll oder gesperrt */ }
    }).catch(function (e) {
      st.error = e instanceof H.ScheduleError ? e.message : 'Der Plan konnte nicht geladen werden. Bist du online?';
    }).then(function () {
      st.loading = false;
      render();
    });
  }

  function refreshIfNeeded() {
    if (Date.now() - st.lastFetch >= MAX_AGE) refresh();
  }

  // --- Ereignisse -------------------------------------------------------------------------
  // Film, Impressum, Datenschutz und der Beta-Aufruf sind Blätter über der Seite (#film, #impressum, …).
  var sheetFromApp = false;
  function closeSheet() {
    if (sheetFromApp) { sheetFromApp = false; history.back(); } else { location.replace('#' + TABS[Math.max(st.tab, 0)]); }
  }
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape' && pop) hidePopup();
    else if (e.key === 'Escape' && SHEETS.test(location.hash)) closeSheet();
    else if (e.key === 'Escape' && st.pinned && wide()) unpin();
  });

  document.addEventListener('click', function (e) {
    var a = e.target.closest('a');
    if (a) {
      var href = a.getAttribute('href');
      if (SHEETS.test(href)) { sheetFromApp = true; if (href === '#beta') hidePopup(); }
      else if (a.hasAttribute('data-close')) { e.preventDefault(); closeSheet(); }
      return;
    }
    var t = e.target.closest('button');
    if (!t) return;
    if (t.hasAttribute('data-tab-index')) {
      var i = +t.getAttribute('data-tab-index');
      if (i === st.tab) window.scrollTo({ top: 0, behavior: 'smooth' });
      selectTab(i);
    } else if (t.hasAttribute('data-choice')) {
      st.query.choice = t.getAttribute('data-choice');
      var seg = document.querySelectorAll('[data-choice]');
      for (var k = 0; k < seg.length; k++) seg[k].setAttribute('aria-pressed', String(seg[k] === t));
      document.getElementById('field-day').hidden = st.query.choice !== 'other';
      updateQuery();
    } else if (t.hasAttribute('data-week')) {
      st.week += +t.getAttribute('data-week');
      document.getElementById('woche').innerHTML = renderWeek(now());
      placeAllTimes();
      var again = document.querySelector('[data-week="' + t.getAttribute('data-week') + '"]');
      if (again && !again.disabled) again.focus();
    } else if (t.hasAttribute('data-day')) {
      if (wide()) pick(t.getAttribute('data-day'), e.detail ? timeAt(t, e.clientX) : null);
      else openDay(t.getAttribute('data-day'));
    } else if (t.getAttribute('data-action') === 'refresh') {
      refresh();
    } else if (t.getAttribute('data-action') === 'now') {
      unpin();
    } else if (t.getAttribute('data-action') === 'install') {
      install();
      hidePopup();
    } else if (t.getAttribute('data-action') === 'install-close') {
      hidePopup();
    }
  });

  document.addEventListener('input', function (e) {
    if (e.target.id === 'q-time' && e.target.value) { st.query.time = e.target.value; updateQuery(); }
    if (e.target.id === 'q-day' && e.target.value) { st.query.day = e.target.value; updateQuery(); }
    if (e.target.id === 'w-day' && e.target.value) pick(e.target.value, document.getElementById('w-time').value);
    if (e.target.id === 'w-time' && e.target.value) pick(document.getElementById('w-day').value, e.target.value);
  });

  function updateQuery() {
    var r = document.getElementById('query-result');
    if (r && st.schedule) { r.innerHTML = renderQueryResult(now()); fitDetails(); }
  }

  /** Die Knöpfe der Abfrage (Telefon) folgen st.query. */
  function syncQueryControls() {
    var seg = document.querySelectorAll('[data-choice]');
    for (var k = 0; k < seg.length; k++) seg[k].setAttribute('aria-pressed', String(seg[k].getAttribute('data-choice') === st.query.choice));
    var field = document.getElementById('field-day'), day = document.getElementById('q-day'), time = document.getElementById('q-time');
    if (field) field.hidden = st.query.choice !== 'other';
    if (day && st.query.day) day.value = st.query.day;
    if (time && st.query.time) time.value = st.query.time;
  }

  /** Tag aus der Woche in der Abfrage öffnen. */
  function openDay(key) {
    var cal = st.schedule.calendar, at = now(), diff = cal.daysBetween(at, cal.fromKey(key));
    st.query.choice = diff === 0 ? 'today' : diff === 1 ? 'tomorrow' : 'other';
    st.query.day = key;
    syncQueryControls();
    updateQuery();
    var picker = document.getElementById('picker');
    if (wide()) {
      var r = picker.getBoundingClientRect();
      if (r.top < 0 || r.top > window.innerHeight - 120) picker.scrollIntoView({ behavior: 'smooth', block: 'start' });
    } else {
      selectTab(1, { top: true });
    }
    picker.classList.remove('flash');
    void picker.offsetWidth;
    picker.classList.add('flash');
  }

  /** Film: Vorschaubild erst beim Öffnen laden, beim Schließen anhalten. */
  function syncFilm() {
    var v = document.querySelector('video.film');
    if (!v) return;
    if (location.hash === '#film') {
      if (!v.getAttribute('poster')) v.setAttribute('poster', v.getAttribute('data-poster'));
    } else if (!v.paused) {
      v.pause();
    }
  }

  window.addEventListener('hashchange', function () {
    var i = tabFromHash();
    if (i >= 0) selectTab(i, { keepHash: true });
    syncFilm();
  });
  var wasWide = wide();
  window.addEventListener('resize', function () {
    if (wide() !== wasWide) { wasWide = wide(); render(); } else { fitDetails(); stickNow(); }
  });
  document.addEventListener('visibilitychange', function () {
    if (document.visibilityState === 'visible') { render(); refreshIfNeeded(); }
  });

  // Minutentakt, auf die volle Minute ausgerichtet.
  function tick() {
    render();
    setTimeout(tick, 60000 - (now() % 60000) + 50);
  }

  // --- Start ------------------------------------------------------------------------------
  var start = tabFromHash();
  var m = /[?&]tab=(\d)/.exec(location.search);
  if (m) start = +m[1];
  loadLocal();
  st.tab = -1;
  selectTab(start >= 0 ? start : 0, { keepHash: start < 0, top: true, force: true });
  setTimeout(tick, 60000 - (now() % 60000) + 50);
  render();
  syncFilm();
  refreshIfNeeded();

  if (CFG.mode === 'hosted' && 'serviceWorker' in navigator && (location.protocol === 'https:' || location.hostname === 'localhost')) {
    navigator.serviceWorker.register('sw.js').catch(function () { /* ohne Offline-Hülle weiter */ });
  }
  if (popupDue()) setTimeout(showPopup, POP_DELAY);
})();
