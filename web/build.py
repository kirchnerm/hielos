#!/usr/bin/env python3
"""Baut die Web-App von „Eis gude!“ (intern Hielos).

    python3 web/build.py                                  # nach build/web, Plan aus ../data/schedule.json
    python3 web/build.py --schedule site/schedule.json --out site --strict   # so in der GitHub Action

Erzeugt:
  index.html            Seite für GitHub Pages (Schrift als eigene Datei, Offline-Hülle per Service Worker)
  Eis-gude.html         eine einzige Datei zum Herunterladen: Schrift, Grafiken und Plan stecken drin
  datenschutz/, hilfe/   Datenschutz und Hilfe der App (aus PRIVACY.md, SUPPORT.md), Adressen im App Store und in Google Play
  android/              kurze Adresse eisgude.de/android, leitet auf den Beta-Aufruf #beta weiter
  fonts/, icons/, film/, og.png, manifest.webmanifest, sw.js, robots.txt, sitemap.xml

schedule.json selbst schreibt die Action; dieses Skript liest es nur. Nur Python-Standardbibliothek.
--strict bricht ab, wenn im Impressum Angaben fehlen – damit nichts Unvollständiges online geht.
"""
import argparse
import base64
import datetime
import html
import json
import os
import re
import shutil
import sys
import urllib.request

WEB = os.path.dirname(os.path.abspath(__file__))
APP = os.path.dirname(WEB)
SRC = os.path.join(WEB, 'src')
STATIC = os.path.join(WEB, 'static')
BRAND = os.path.join(APP, 'Shared', 'Brand.xcassets')

TITLE = 'Eislaufen in Frankfurt: Was ist gerade offen? – Eis gude!'
DESCRIPTION = ('Öffentlicher Eislauf in der Eissporthalle Frankfurt: welche Eisfläche jetzt offen ist, wie lange noch, '
               'und die Zeiten für heute, morgen und die nächsten Wochen. Inoffiziell, aus den Wochenplänen der Halle.')
OG_TITLE = 'Eis gude! – Eislaufen in Frankfurt'
OG_DESCRIPTION = 'Welche Eisfläche der Eissporthalle Frankfurt ist gerade offen – und wie lange noch?'
WEEKDAYS = ['Mo.', 'Di.', 'Mi.', 'Do.', 'Fr.', 'Sa.', 'So.']
MOODS = ['offen', 'letzte-runde', 'gleich', 'zu', 'kein-plan']
IMAGESETS = {'offen': 'CubitoOffen', 'letzte-runde': 'CubitoLetzteRunde', 'gleich': 'CubitoGleich',
             'zu': 'CubitoZu', 'kein-plan': 'CubitoKeinPlan'}


def read(*parts):
    with open(os.path.join(*parts), encoding='utf-8') as fh:
        return fh.read()


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as fh:
        fh.write(text)


def svg(name, filename):
    text = read(BRAND, name + '.imageset', filename).strip()
    return text


def fill(template, values):
    for key, value in values.items():
        template = template.replace('{{%s}}' % key, value)
    if '{{' in template:
        start = template.index('{{')
        raise SystemExit('Platzhalter nicht ersetzt: ' + template[start:start + 40])
    return template


def script_json(value):
    """JSON, das sicher in einem <script>-Element steht."""
    return json.dumps(value, ensure_ascii=False, separators=(',', ':')).replace('</', '<\\/')


# --- Rechtliches ----------------------------------------------------------------------------

def legal(site, strict):
    op = site['operator']
    missing = [k for k in ('name', 'street', 'postalCodeCity', 'email') if not op.get(k, '').strip()]
    if missing:
        msg = 'Impressum unvollständig, es fehlt: %s (web/site.json)' % ', '.join(missing)
        if strict:
            raise SystemExit(msg)
        print('WARNUNG: ' + msg, file=sys.stderr)

    def value(key, label):
        v = op.get(key, '').strip()
        return html.escape(v) if v else '<mark>[%s fehlt]</mark>' % label

    email = op.get('email', '').strip()
    # Adresse als Zeichenreferenzen: lesbar für Menschen, lästiger für Adresssammler.
    email_html = ''.join('&#%d;' % ord(c) for c in email) if email else '<mark>[E-Mail fehlt]</mark>'
    stats = site.get('stats')
    if stats and not stats.get('hoster', '').strip():
        msg = 'Datenschutz unvollständig: stats.hoster fehlt (web/site.json)'
        if strict:
            raise SystemExit(msg)
        print('WARNUNG: ' + msg, file=sys.stderr)
    values = {'NAME': value('name', 'Name'), 'STREET': value('street', 'Straße'),
              'CITY': value('postalCodeCity', 'PLZ Ort'), 'EMAIL': email_html,
              'AS_OF': html.escape(site.get('legalAsOf', '')),
              'APP_PRIVACY': html.escape(site['baseUrl'] + 'datenschutz/')}
    values.update(privacy_counting(stats))
    return fill(read(SRC, 'impressum.html'), values), fill(read(SRC, 'datenschutz.html'), values)


def privacy_counting(stats):
    """Die Stellen der Datenschutzerklärung, die davon abhängen, ob die Seite Besucher zählt (site.json „stats“)."""
    if not stats:
        return {'PRIVACY_SHORT': 'Die Seite setzt keine Cookies, zählt keine Besucher und bindet keine fremden Dienste ein. '
                                 'Beim Aufruf fallen nur die technisch nötigen Daten beim Hoster an.',
                'COUNTING': '',
                'NO_TRACKING_TITLE': 'Keine Cookies, kein Tracking',
                'NO_TRACKING': 'Es gibt keine Cookies, keine Reichweitenmessung, keine Werbung und keine eingebundenen '
                               'Inhalte Dritter.'}
    host = html.escape(stats['url'].split('//', 1)[-1].rstrip('/'))
    hoster = html.escape(stats.get('hoster', '').strip()) or '<mark>[Hoster fehlt]</mark>'
    return {
        'PRIVACY_SHORT': 'Die Seite setzt keine Cookies und bindet keine fremden Dienste ein. Wie viele Leute sie '
                         'aufrufen, zählt sie auf einem eigenen Server, ohne IP-Adressen zu speichern.',
        'COUNTING': (
            '<h3>Besucherzählung</h3>\n'
            '<p>Damit der Betreiber sieht, wie viele Leute die Seite nutzen, meldet die Online-Version jeden Aufruf an '
            '<em>%s</em>. Dort läuft GoatCounter, eine quelloffene Zählsoftware, die der Betreiber selbst auf einem '
            'eigenen Server betreibt (gemietet bei %s). Die Daten gehen an keinen Dritten.</p>\n'
            '<p>Übermittelt werden die aufgerufene Seite, die Seite, von der du kommst (Referrer), Browser und '
            'Betriebssystem, die Bildschirmgröße und technisch bedingt deine IP-Adresse. Gespeichert werden nur '
            'zusammengefasste Zahlen, etwa „40 Aufrufe mit Firefox heute“, dazu das Land, das aus der IP-Adresse '
            'abgeleitet wird. IP-Adresse und vollständige Browser-Kennung werden nicht gespeichert. Um wiederholte '
            'Aufrufe nicht doppelt zu zählen, merkt sich der Server bis zu 8 Stunden lang im Arbeitsspeicher eine '
            'zufällige Kennung zu IP-Adresse und Browser; sie lässt sich nicht auf dich zurückführen. Es werden keine '
            'Cookies gesetzt und nichts auf deinem Gerät gespeichert, und es entsteht kein Profil über dich.</p>\n'
            '<p>Rechtsgrundlage ist Art. 6 Abs. 1 lit. f DSGVO; das berechtigte Interesse liegt darin, zu erfahren, '
            'ob und wie die Seite genutzt wird. Du kannst widersprechen, indem du die Zählung im Browser blockierst '
            '(etwa mit einem Werbeblocker) oder die heruntergeladene Datei <em>Eis-gude.html</em> nutzt, die nicht '
            'zählt.</p>' % (host, hoster)),
        'NO_TRACKING_TITLE': 'Keine Cookies, keine Werbung',
        'NO_TRACKING': 'Es gibt keine Cookies, keine Werbung und keine eingebundenen Inhalte Dritter; die '
                       'Besucherzählung läuft auf dem eigenen Server (siehe oben).',
    }


# --- Datenschutz und Hilfe der App als eigene Seiten (aus PRIVACY.md und SUPPORT.md) ----------
# Die Adressen stehen im App-Store-Eintrag; die Markdown-Dateien bleiben die einzige Quelle.
MD_PAGES = {'PRIVACY.md': 'datenschutz', 'SUPPORT.md': 'hilfe'}


def inline_md(text):
    text = html.escape(text, quote=False)
    text = re.sub(r'\*\*(.+?)\*\*', r'<strong>\1</strong>', text)
    text = re.sub(r'(?<![\w*])\*(?!\s)(.+?)\*', r'<em>\1</em>', text)
    text = re.sub(r'`(.+?)`', r'<code>\1</code>', text)
    for name, slug in MD_PAGES.items():
        text = text.replace('](%s)' % name, '](../%s/)' % slug)
    text = re.sub(r'\[(.+?)\]\((\.\./[\w-]+/)\)', r'<a href="\2">\1</a>', text)
    return re.sub(r'\[(.+?)\]\((https?://[^)\s]+)\)', r'<a href="\2" rel="noopener">\1</a>', text)


def markdown(md):
    """Genug Markdown für PRIVACY.md und SUPPORT.md: Überschriften, Absätze, Listen, fett, kursiv, Code,
    Links, Umbruch per Backslash am Zeilenende (wie bei GitHub)."""
    out = []
    for block in re.split(r'\n\s*\n', md.strip()):
        lines = block.strip().split('\n')
        m = re.match(r'(#{1,3}) (.*)', lines[0])
        if m and len(lines) == 1:
            out.append('<h%d>%s</h%d>' % (len(m.group(1)), inline_md(m.group(2)), len(m.group(1))))
        elif all(line.startswith('- ') for line in lines):
            out.append('<ul>%s</ul>' % ''.join('<li>%s</li>' % inline_md(line[2:].strip()) for line in lines))
        else:
            text = ' '.join(inline_md(line.strip()) for line in lines)
            out.append('<p>%s</p>' % text.replace('\\ ', '<br>'))
    return '\n'.join(out)


def md_page(site, source, slug):
    body = markdown(read(APP, source))
    title = re.sub(r'<.*?>', '', re.search(r'<h1>(.*?)</h1>', body).group(1))
    return ('''<!DOCTYPE html>
<html lang="de">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%s</title>
<link rel="canonical" href="%s%s/">
<link rel="icon" href="../icons/icon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="../icons/icon-180.png">
<meta name="apple-itunes-app" content="app-id=%s">
<style>
@font-face { font-family: Nunito; src: url(../fonts/nunito-latin.woff2) format("woff2"); font-weight: 200 1000; }
:root { color-scheme: light dark; --ink: #0B1D3F; --bg: #EAF6FD; --card: #FFFFFF; --link: #10509A; }
@media (prefers-color-scheme: dark) { :root { --ink: #EAF6FD; --bg: #0B1D3F; --card: #132B57; --link: #FFC93C; } }
body { margin: 0; background: var(--bg); color: var(--ink); font: 17px/1.55 Nunito, system-ui, sans-serif; }
main { max-width: 42rem; margin: 0 auto; padding: 2rem 1.25rem 3rem; }
article { background: var(--card); border-radius: 22px; padding: 1.5rem 1.5rem 1rem; }
h1 { font-size: 1.6rem; line-height: 1.25; margin: 0 0 1rem; }
h2 { font-size: 1.15rem; margin: 1.6rem 0 .4rem; }
a { color: var(--link); }
code { font-size: .9em; }
.back { display: inline-block; margin-bottom: 1rem; font-weight: 700; }
</style>
</head>
<body>
<main>
<a class="back" href="../">← Eis gude!</a>
<article>
%s
</article>
</main>
</body>
</html>
''' % (title, html.escape(site['baseUrl']), slug, html.escape(site['appStoreId']), body))


# --- Alle Zeiten als Text: für Suchmaschinen, Vorleser und Browser ohne JavaScript ----------

def all_times(raw):
    days = raw.get('days', {})
    areas = raw.get('areas', [])
    weeks = raw.get('weeks') or []
    if not weeks and days:
        keys = sorted(days)
        weeks = [{'start': keys[0], 'end': keys[-1]}]
    out = ['<details class="card all-times" id="alle-zeiten" open><summary>Alle Zeiten als Liste</summary><div class="inner">',
           '<h2>Öffentlicher Eislauf in der Eissporthalle Frankfurt</h2>']
    for week in weeks:
        start = datetime.date.fromisoformat(week['start'])
        end = datetime.date.fromisoformat(week['end'])
        out.append('<h3>Woche vom %s bis %s</h3><ul>' % (start.strftime('%d.%m.'), end.strftime('%d.%m.%Y')))
        d = start
        while d <= end:
            key = d.isoformat()
            label = '%s %s' % (WEEKDAYS[d.weekday()], d.strftime('%d.%m.'))
            per_area = days.get(key)
            if per_area is None:
                text = 'noch kein Plan'
            else:
                parts = []
                for area in areas:
                    ivs = per_area.get(area['id'], [])
                    if ivs:
                        parts.append('%s %s' % (html.escape(area['name']), ', '.join('%s–%s' % (a, b) for a, b in ivs)))
                text = '; '.join(parts) if parts else 'kein öffentlicher Eislauf'
            out.append('<li><time datetime="%s"><strong>%s:</strong></time> %s</li>' % (key, label, text))
            d += datetime.timedelta(days=1)
        out.append('</ul>')
    out.append('<p>Inoffiziell, ohne Gewähr. Quelle: <a href="%s" rel="noopener">Wochenpläne der Eissporthalle Frankfurt</a>.</p>'
               % html.escape(raw.get('source', 'https://www.eissporthalle-ffm.de/de/eislaufen')))
    out.append('</div></details>')
    return '\n'.join(out)


# --- Seite --------------------------------------------------------------------------------

def page(mode, raw, site, impressum, datenschutz, font_url):
    base = site['baseUrl']
    generated = raw.get('generated', '')
    jsonld = {
        '@context': 'https://schema.org',
        '@type': 'WebApplication',
        'name': 'Eis gude!',
        'alternateName': 'Eis gude! – Eislaufen in Frankfurt',
        'url': base,
        'description': DESCRIPTION,
        'inLanguage': 'de',
        'applicationCategory': 'SportsApplication',
        'operatingSystem': 'Web',
        'isAccessibleForFree': True,
        'offers': {'@type': 'Offer', 'price': '0', 'priceCurrency': 'EUR'},
        'about': {'@type': 'SportsActivityLocation', 'name': 'Eissporthalle Frankfurt',
                  'url': 'https://www.eissporthalle-ffm.de/'},
        'author': {'@type': 'Person', 'name': site['operator']['name']},
        'dateModified': generated,
        'image': base + 'og.png',
        'sameAs': [site['appStoreUrl']],
    }
    if mode == 'hosted':
        head_links = ('<link rel="icon" href="icons/icon.svg" type="image/svg+xml">\n'
                      '<link rel="icon" href="icons/icon-192.png" type="image/png" sizes="192x192">\n'
                      '<link rel="apple-touch-icon" href="icons/icon-180.png">\n'
                      '<link rel="manifest" href="manifest.webmanifest">\n'
                      # Safari auf dem iPhone bietet damit die App oben als Banner an.
                      '<meta name="apple-itunes-app" content="app-id=%s">' % html.escape(site['appStoreId']))
    else:
        icon = base64.b64encode(read_bytes(STATIC, 'icons', 'icon-180.png')).decode()
        head_links = '<link rel="icon" href="data:image/png;base64,%s">' % icon

    cubito = {mood: svg(IMAGESETS[mood], 'cubito-%s.svg' % mood) for mood in MOODS}
    wordmark = (svg('Wordmark', 'wordmark-hell.svg').replace('<svg ', '<svg class="light" aria-hidden="true" ', 1) +
                svg('Wordmark', 'wordmark-dunkel.svg').replace('<svg ', '<svg class="dark" aria-hidden="true" ', 1))
    config = {'mode': mode, 'baseUrl': base, 'scheduleUrl': site['scheduleUrl'], 'appStoreUrl': site['appStoreUrl'],
              'cubito': cubito}
    if site.get('androidBeta'):
        config['androidBeta'] = True
    style = read(SRC, 'style.css').replace('/*FONT*/', font_url)
    scripts = read(SRC, 'hielos.js') + '\n' + read(SRC, 'ui.js')

    return fill(read(SRC, 'index.html'), {
        'TITLE': html.escape(TITLE),
        'DESCRIPTION': html.escape(DESCRIPTION),
        'ROBOTS': 'index, follow, max-image-preview:large' if mode == 'hosted' else 'noindex',
        'BASE_URL': html.escape(base),
        'OG_TITLE': html.escape(OG_TITLE),
        'OG_DESCRIPTION': html.escape(OG_DESCRIPTION),
        'HEAD_LINKS': head_links,
        'JSONLD': script_json(jsonld),
        'STYLE': style,
        'WORDMARK': wordmark,
        'ALL_TIMES': all_times(raw),
        'IMPRESSUM': impressum,
        'DATENSCHUTZ': datenschutz,
        'FILM': film(mode, base),
        'BETA_SHEET': beta_sheet(site, cubito['offen']),
        'PLAN_JSON': script_json(raw),
        'CONFIG': script_json(config),
        'SCRIPTS': scripts.replace('</script', '<\\/script'),
        'STATS': stats_script(mode, site),
    })


def stats_script(mode, site):
    """Besucherzählung mit GoatCounter auf dem eigenen Server (web/stats/), nur in der Online-Version:
    Eis-gude.html soll beim Öffnen keinen weiteren Server aufrufen. Ohne „stats“ in site.json zählt nichts."""
    stats = site.get('stats')
    if mode != 'hosted' or not stats:
        return ''
    url = stats['url'].rstrip('/')
    return ('<script data-goatcounter="%s/count" async src="%s/count.js"></script>\n'
            % (html.escape(url), html.escape(url)))


def android_page(site):
    """eisgude.de/android: kurze Adresse für Filme und Plakate (steht so im Reel ZWÖLF). Leitet sofort auf das
    Blatt #beta weiter, ohne „androidBeta“ in site.json auf die Startseite. Online zählt GoatCounter den Aufruf als
    /android, damit man sieht, wie viele über diese Adresse kommen; die Weiterleitung wartet höchstens kurz darauf."""
    beta = bool(site.get('androidBeta'))
    target = '../#beta' if beta else '../'
    stats = site.get('stats')
    count = ''
    if stats:
        url = html.escape(stats['url'].rstrip('/'))
        count = ('<script data-goatcounter="%s/count" data-goatcounter-settings=\'{"no_onload": true}\' async '
                 'src="%s/count.js" onload="count()" onerror="go()"></script>\n' % (url, url))
    title = 'Android-Tester gesucht – Eis gude!' if beta else OG_TITLE
    description = ('Eis gude! kommt in den Google Play Store. Vorher braucht Google 12 Tester, 14 Tage lang. '
                   'Bist de dabei?' if beta else OG_DESCRIPTION)
    return '''<!DOCTYPE html>
<html lang="de">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%(title)s</title>
<meta name="robots" content="noindex">
<meta name="description" content="%(description)s">
<meta property="og:type" content="website">
<meta property="og:title" content="%(title)s">
<meta property="og:description" content="%(description)s">
<meta property="og:url" content="%(base)sandroid">
<meta property="og:image" content="%(base)sog.png">
<meta http-equiv="refresh" content="3; url=%(target)s">
<link rel="icon" href="../icons/icon.svg" type="image/svg+xml">
<style>body { margin: 0; background: #EAF6FD; color: #0B1D3F; font: 17px/1.5 system-ui, sans-serif; text-align: center; padding: 3rem 1rem; }
a { color: #10509A; font-weight: 700; }</style>
<script>
var done = false;
function go() { if (!done) { done = true; location.replace('%(target)s'); } }
function count() { try { window.goatcounter.count({ path: '/android', title: 'Android (Weiterleitung)' }); } catch (e) {} go(); }
setTimeout(go, %(wait)d);
</script>
%(count)s</head>
<body>
<p>Einen Moment … weiter zu <a href="%(target)s">Eis gude!</a></p>
</body>
</html>
''' % {'title': html.escape(title), 'description': html.escape(description), 'base': html.escape(site['baseUrl']),
       'target': target, 'count': count, 'wait': 1200 if stats else 0}


def beta_sheet(site, cubito_svg):
    """Blatt #beta: Aufruf zum geschlossenen Test der Android-App in Google Play. Steht nur in der Seite,
    solange site.json einen Abschnitt „androidBeta“ hat; ohne ihn verschwinden Blatt, Karte und Popup.
    Auch direkt verlinkbar (eisgude.de/#beta) und ohne JavaScript bedienbar."""
    beta = site.get('androidBeta')
    if not beta:
        return ''
    group, test = html.escape(beta['groupUrl']), html.escape(beta['testUrl'])
    return """<div class="sheet beta-sheet" id="beta" role="dialog" aria-labelledby="beta-title">
  <div class="sheet-panel">
    <div class="sheet-head"><h2 id="beta-title">Android-Tester gesucht</h2><a href="#" data-close>Fertig</a></div>
    <div class="sheet-body">
      <div class="beta-intro"><p>Eis gude! kommt als App in den Google Play Store – mit Widget und Hinweis, bevor deine
      Fläche aufmacht. Vorher will Google aber einen Test sehen: mindestens 12 Leute, die die App
      <strong>14 Tage</strong> lang drauf haben. Bist de dabei?</p><div class="cubito" aria-hidden="true">%s</div></div>
      <ol class="beta-steps">
        <li><strong>Der Gruppe beitreten</strong><span>Mit dem Google-Konto, das auf deinem Handy im Play Store
          angemeldet ist.</span><a class="button" href="%s" rel="noopener" target="_blank">Zur Gruppe</a></li>
        <li><strong>Tester werden</strong><span>Danach diesen Link öffnen und auf „Tester werden“ tippen. Schau vorher oben rechts, ob dasselbe
          Google-Konto angemeldet ist wie in der Gruppe.</span>
          <a class="button" href="%s" rel="noopener" target="_blank">Zum Test</a></li>
        <li><strong>Installieren</strong><span>Auf derselben Seite geht’s zum Play Store. App installieren, fertig. Über die Suche im Play Store
          findest du die App nicht, nur über diesen Link.</span></li>
      </ol>
      <p class="card beta-ask"><strong>Eine große Bitte:</strong> Lass die App mindestens 14 Tage drauf und tritt nicht
      aus dem Test aus – sonst fängt Google mit dem Zählen von vorne an. Merci!</p>
      <p class="small">Klappt der Link nicht? Dann bist du wahrscheinlich mit einem anderen Google-Konto angemeldet
      als im Play Store, oder die Seite steckt im Browser von TikTok oder Instagram: dort über ⋮ „Im Browser öffnen“
      wählen. Beide Links führen zu Google; dort gelten Googles Datenschutzbestimmungen.</p>
    </div>
  </div>
</div>
""" % (cubito_svg, group, test)


def film(mode, base):
    """Der Imagefilm im Blatt #film. Online liegt er neben der Seite; die heruntergeladene Datei holt ihn
    von dort (wie den Plan). Das Vorschaubild setzt ui.js erst beim Öffnen (data-poster), damit beim
    normalen Aufruf nichts vom Film geladen wird."""
    prefix = '' if mode == 'hosted' else base
    share = base + '#film'
    return ('<video class="film" controls playsinline preload="none" width="720" height="1280" '
            'data-poster="%sfilm/poster.jpg" aria-label="Eis gude! – der Film, 20 Sekunden">'
            '<source src="%sfilm/eisgude.mp4" type="video/mp4"></video>'
            '<p class="film-note">20 Sekunden Eis gude! – am besten mit Ton. Zum Weitergeben: '
            '<a href="%s">%s</a></p>'
            % (html.escape(prefix), html.escape(prefix), html.escape(share),
               html.escape(re.sub(r'^https?://', '', share))))


def read_bytes(*parts):
    with open(os.path.join(*parts), 'rb') as fh:
        return fh.read()


def service_worker(version):
    return """// Offline-Hülle der Online-Version: erst das Netz, sonst der Zwischenspeicher. Stand %s
var CACHE = 'hielos-%s';
var SHELL = ['./', 'index.html', 'schedule.json', 'fonts/nunito-latin.woff2', 'icons/icon-180.png', 'manifest.webmanifest'];
self.addEventListener('install', function (e) {
  e.waitUntil(caches.open(CACHE).then(function (c) { return c.addAll(SHELL); }).then(function () { return self.skipWaiting(); }));
});
self.addEventListener('activate', function (e) {
  e.waitUntil(caches.keys().then(function (keys) {
    return Promise.all(keys.filter(function (k) { return k !== CACHE; }).map(function (k) { return caches.delete(k); }));
  }).then(function () { return self.clients.claim(); }));
});
self.addEventListener('fetch', function (e) {
  var url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== location.origin || url.pathname.indexOf('/film/') >= 0) return;
  var key = url.pathname.endsWith('/schedule.json') ? 'schedule.json' : e.request;
  e.respondWith(fetch(e.request).then(function (r) {
    if (r.ok) { var copy = r.clone(); caches.open(CACHE).then(function (c) { c.put(key, copy); }); }
    return r;
  }).catch(function () {
    return caches.match(key, { ignoreSearch: true }).then(function (hit) {
      return hit || (e.request.mode === 'navigate' ? caches.match('index.html') : Response.error());
    });
  }));
});
""" % (version, version)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--schedule', help='schedule.json (Standard: ../data/schedule.json, sonst aus dem Netz)')
    ap.add_argument('--out', default=os.path.join(APP, 'build', 'web'))
    ap.add_argument('--strict', action='store_true', help='abbrechen, wenn im Impressum etwas fehlt')
    args = ap.parse_args()

    site = json.loads(read(WEB, 'site.json'))
    path = args.schedule or os.path.join(os.path.dirname(APP), 'data', 'schedule.json')
    if os.path.exists(path):
        raw = json.loads(read(path))
    else:
        with urllib.request.urlopen(site['scheduleUrl'], timeout=30) as r:
            raw = json.loads(r.read().decode('utf-8'))
    if raw.get('version') != 1:
        raise SystemExit('Unbekannte Plan-Version: %r' % raw.get('version'))

    impressum, datenschutz = legal(site, args.strict)
    out = args.out
    os.makedirs(out, exist_ok=True)

    font = read_bytes(STATIC, 'fonts', 'nunito-latin.woff2')
    write(os.path.join(out, 'index.html'),
          page('hosted', raw, site, impressum, datenschutz, 'fonts/nunito-latin.woff2'))
    write(os.path.join(out, 'Eis-gude.html'),
          page('standalone', raw, site, impressum, datenschutz,
               'data:font/woff2;base64,' + base64.b64encode(font).decode()))

    for source, slug in MD_PAGES.items():
        write(os.path.join(out, slug, 'index.html'), md_page(site, source, slug))
    write(os.path.join(out, 'android', 'index.html'), android_page(site))

    for folder in ('fonts', 'icons', 'film'):
        shutil.copytree(os.path.join(STATIC, folder), os.path.join(out, folder), dirs_exist_ok=True)
    shutil.copy(os.path.join(STATIC, 'og.png'), os.path.join(out, 'og.png'))

    base = site['baseUrl']
    write(os.path.join(out, 'manifest.webmanifest'), json.dumps({
        'name': 'Eis gude! – Eislaufen in Frankfurt',
        'short_name': 'Eis gude!',
        'description': OG_DESCRIPTION,
        'lang': 'de',
        'start_url': './',
        'scope': './',
        'display': 'standalone',
        'background_color': '#EAF6FD',
        'theme_color': '#0B1D3F',
        'icons': [
            {'src': 'icons/icon-192.png', 'sizes': '192x192', 'type': 'image/png', 'purpose': 'any maskable'},
            {'src': 'icons/icon-512.png', 'sizes': '512x512', 'type': 'image/png', 'purpose': 'any maskable'},
        ],
    }, ensure_ascii=False, indent=2) + '\n')
    version = raw.get('generated', '')
    write(os.path.join(out, 'sw.js'), service_worker(version))
    write(os.path.join(out, 'robots.txt'), 'User-agent: *\nAllow: /\n\nSitemap: %ssitemap.xml\n' % base)
    write(os.path.join(out, 'sitemap.xml'),
          '<?xml version="1.0" encoding="UTF-8"?>\n'
          '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
          '  <url><loc>%s</loc><lastmod>%s</lastmod><changefreq>hourly</changefreq></url>\n'
          '%s'
          '</urlset>\n' % (html.escape(base), version[:10],
                           ''.join('  <url><loc>%s%s/</loc></url>\n' % (html.escape(base), slug)
                                   for slug in MD_PAGES.values())))

    for name in sorted(os.listdir(out)):
        p = os.path.join(out, name)
        if os.path.isfile(p):
            print('%-22s %7.1f KB' % (name, os.path.getsize(p) / 1024))


if __name__ == '__main__':
    main()
