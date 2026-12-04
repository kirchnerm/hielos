#!/usr/bin/env python3
"""Store-Eintrag der App („Eis gude!“, intern Hielos) über die App Store Connect API pflegen.

    python3 tools/appstore.py status                      # zeigt, was in App Store Connect steht
    python3 tools/appstore.py push                        # Texte, Kategorie, Altersfreigabe, Preis, Bilder
    python3 tools/appstore.py push --replace-screenshots  # vorhandene Bilder vorher löschen

Zugang: ein API-Schlüssel (Team, Rolle „App-Manager“) als build/asc/AuthKey_<KEY_ID>.p8 und
build/asc/config.json mit {"keyId": "…", "issuerId": "…"}. build/ wird nicht committet.
Texte: appstore/de-DE.json. Bilder: build/appstore/screenshots/<Breite>x<Höhe>/ (tools/make_screenshots.sh).

Bewusst nicht angefasst: Name, Versionsnummer, Build-Auswahl, Rechte an Inhalten Dritter, App-Datenschutz
(„Datenerfassung“, gibt es in der API nicht), Kontaktdaten für die Prüfung – und eingereicht wird nichts.
Nur Python-Standardbibliothek; signiert wird mit openssl.
"""
import base64
import glob
import hashlib
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASC = os.path.join(ROOT, 'build', 'asc')
BUNDLE_ID = 'de.kirchnerm.hielos'
API = 'https://api.appstoreconnect.apple.com'
EDITABLE = {'PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY'}


# --- Zugang ---------------------------------------------------------------------------------

def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b'=').decode()


def der_to_raw(sig):
    """ECDSA-Signatur von openssl (DER) in die 64 Byte r‖s, die JWT erwartet."""
    assert sig[0] == 0x30
    i = 2 if sig[1] < 0x80 else 2 + (sig[1] & 0x7F)
    out = b''
    for _ in range(2):
        assert sig[i] == 0x02
        n = sig[i + 1]
        out += sig[i + 2:i + 2 + n].lstrip(b'\0').rjust(32, b'\0')
        i += 2 + n
    return out


def token():
    with open(os.path.join(ASC, 'config.json')) as fh:
        cfg = json.load(fh)
    key = os.path.join(ASC, 'AuthKey_%s.p8' % cfg['keyId'])
    now = int(time.time())
    head = b64url(json.dumps({'alg': 'ES256', 'kid': cfg['keyId'], 'typ': 'JWT'}).encode())
    body = b64url(json.dumps({'iss': cfg['issuerId'], 'iat': now, 'exp': now + 15 * 60,
                              'aud': 'appstoreconnect-v1'}).encode())
    signing_input = ('%s.%s' % (head, body)).encode()
    der = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', key], input=signing_input,
                         capture_output=True, check=True).stdout
    return '%s.%s.%s' % (head, body, b64url(der_to_raw(der)))


TOKEN = None


def call(method, path, body=None, params=None, ok404=False):
    global TOKEN
    TOKEN = TOKEN or token()
    url = path if path.startswith('http') else API + path
    if params:
        url += '?' + urllib.parse.urlencode(params)
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={
        'Authorization': 'Bearer ' + TOKEN, 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode('utf-8', 'replace')
        if ok404 and e.code == 404:
            return None
        try:
            errors = json.loads(text).get('errors', [])
            text = '\n  '.join('%s: %s' % (x.get('title'), x.get('detail')) for x in errors) or text
        except ValueError:
            pass
        raise SystemExit('%s %s → HTTP %d\n  %s' % (method, path, e.code, text))


def get(path, **params):
    return call('GET', path, params=params or None)


def rel(type_, id_):
    return {'data': {'type': type_, 'id': id_}}


# --- Lesen ----------------------------------------------------------------------------------

def app():
    found = get('/v1/apps', **{'filter[bundleId]': BUNDLE_ID})['data']
    if not found:
        raise SystemExit('Keine App mit Bundle-ID %s gefunden.' % BUNDLE_ID)
    return found[0]


def app_info(app_id):
    infos = get('/v1/apps/%s/appInfos' % app_id)['data']
    editable = [i for i in infos if i['attributes'].get('state', i['attributes'].get('appStoreState')) in EDITABLE]
    return (editable or infos)[0]


def version(app_id):
    versions = get('/v1/apps/%s/appStoreVersions' % app_id, **{'filter[platform]': 'IOS'})['data']
    editable = [v for v in versions if v['attributes'].get('appStoreState') in EDITABLE
                or v['attributes'].get('appVersionState') in EDITABLE]
    if not editable:
        raise SystemExit('Keine bearbeitbare App-Store-Version gefunden.')
    return editable[0]


def localization(path, locale):
    for loc in get(path, limit=50)['data']:
        if loc['attributes']['locale'] == locale:
            return loc
    return None


def status():
    a = app()
    at = a['attributes']
    print('App: %s (%s), Hauptsprache %s, Inhalte Dritter: %s' % (
        at['name'], a['id'], at.get('primaryLocale'), at.get('contentRightsDeclaration')))
    info = app_info(a['id'])
    print('App-Informationen: %s' % info['attributes'].get('state', info['attributes'].get('appStoreState')))
    for loc in get('/v1/appInfos/%s/appInfoLocalizations' % info['id'])['data']:
        la = loc['attributes']
        print('  %s: Name „%s“, Untertitel „%s“, Datenschutz %s' % (
            la['locale'], la.get('name'), la.get('subtitle'), la.get('privacyPolicyUrl')))
    cat = call('GET', '/v1/appInfos/%s/primaryCategory' % info['id'], ok404=True)
    print('  Kategorie: %s' % ((cat or {}).get('data') or {}).get('id'))
    age = get('/v1/appInfos/%s/ageRatingDeclaration' % info['id'])['data']
    unset = [k for k, v in age['attributes'].items() if v is None]
    print('  Altersfreigabe: %d Angaben offen' % len(unset))

    for v in get('/v1/apps/%s/appStoreVersions' % a['id'], **{'filter[platform]': 'IOS'})['data']:
        va = v['attributes']
        build = call('GET', '/v1/appStoreVersions/%s/build' % v['id'], ok404=True)
        build = (build or {}).get('data')
        print('Version %s: %s, Copyright „%s“, Build %s' % (
            va['versionString'], va.get('appStoreState') or va.get('appVersionState'), va.get('copyright'),
            build['attributes']['version'] if build else '–'))
        for loc in get('/v1/appStoreVersions/%s/appStoreVersionLocalizations' % v['id'])['data']:
            la = loc['attributes']
            sets = get('/v1/appStoreVersionLocalizations/%s/appScreenshotSets' % loc['id'],
                       include='appScreenshots')
            shots = ', '.join('%s: %d' % (s['attributes']['screenshotDisplayType'],
                                          len(s['relationships']['appScreenshots'].get('data') or []))
                              for s in sets['data']) or 'keine'
            print('  %s: Beschreibung %d Zeichen, Stichwörter %d, Support %s, Bilder %s' % (
                la['locale'], len(la.get('description') or ''), len(la.get('keywords') or ''),
                la.get('supportUrl'), shots))
        review = call('GET', '/v1/appStoreVersions/%s/appStoreReviewDetail' % v['id'], ok404=True)
        review = (review or {}).get('data')
        print('  Prüfung: %s' % ('Notizen da' if review and review['attributes'].get('notes') else 'leer'))

    builds = get('/v1/builds', **{'filter[app]': a['id'], 'sort': '-uploadedDate', 'limit': 5,
                                   'include': 'preReleaseVersion'})
    versions = {x['id']: x['attributes']['version'] for x in builds.get('included', [])}
    for b in builds['data']:
        pre = b['relationships']['preReleaseVersion']['data']
        print('Build %s (%s): %s' % (versions.get(pre['id']) if pre else '?', b['attributes']['version'],
                                     b['attributes']['processingState']))
    price = call('GET', '/v1/apps/%s/appPriceSchedule' % a['id'], ok404=True)
    print('Preis: %s' % ('festgelegt' if price and price.get('data') else 'nicht festgelegt'))
    avail = call('GET', '/v1/apps/%s/appAvailabilityV2' % a['id'], ok404=True)
    print('Verfügbarkeit: %s' % ('festgelegt' if avail and avail.get('data') else 'nicht festgelegt'))


# --- Schreiben ------------------------------------------------------------------------------

def upload_screenshot(set_id, path):
    name = os.path.basename(path)
    with open(path, 'rb') as fh:
        data = fh.read()
    shot = call('POST', '/v1/appScreenshots', {'data': {
        'type': 'appScreenshots', 'attributes': {'fileName': name, 'fileSize': len(data)},
        'relationships': {'appScreenshotSet': rel('appScreenshotSets', set_id)}}})['data']
    for op in shot['attributes']['uploadOperations']:
        chunk = data[op['offset']:op['offset'] + op['length']]
        headers = {h['name']: h['value'] for h in op.get('requestHeaders') or []}
        req = urllib.request.Request(op['url'], data=chunk, method=op['method'], headers=headers)
        with urllib.request.urlopen(req, timeout=120):
            pass
    call('PATCH', '/v1/appScreenshots/%s' % shot['id'], {'data': {
        'type': 'appScreenshots', 'id': shot['id'],
        'attributes': {'uploaded': True, 'sourceFileChecksum': hashlib.md5(data).hexdigest()}}})
    for _ in range(60):
        state = get('/v1/appScreenshots/%s' % shot['id'])['data']['attributes']['assetDeliveryState']
        if state['state'] == 'COMPLETE':
            print('    %s ✓' % name)
            return
        if state['state'] == 'FAILED':
            raise SystemExit('    %s abgelehnt: %s' % (name, state.get('errors')))
        time.sleep(2)
    print('    %s: Apple verarbeitet noch' % name)


def review_notes(meta):
    """Hinweise für die Prüfung: eine Zeichenkette oder eine Liste von Zeilen; Apple nimmt höchstens 4000 Zeichen."""
    notes = meta['reviewNotes']
    if not isinstance(notes, str):
        notes = '\n'.join(notes)
    size = len(notes.encode('utf-8'))
    if size > 4000:
        raise SystemExit('reviewNotes: %d Bytes – höchstens 4000.' % size)
    return notes


def push(replace_screenshots):
    with open(os.path.join(ROOT, 'appstore', 'de-DE.json')) as fh:
        meta = json.load(fh)
    notes = review_notes(meta)  # vor dem ersten Schreibzugriff prüfen
    locale = meta['locale']
    a = app()

    # App-Informationen: Untertitel, Datenschutz, Kategorie, Altersfreigabe
    info = app_info(a['id'])
    loc = localization('/v1/appInfos/%s/appInfoLocalizations' % info['id'], locale)
    # Den Namen pflegst du selbst in App Store Connect (er muss im ganzen Store eindeutig sein).
    attrs = {'subtitle': meta['subtitle'], 'privacyPolicyUrl': meta['privacyPolicyUrl']}
    if loc:
        call('PATCH', '/v1/appInfoLocalizations/%s' % loc['id'],
             {'data': {'type': 'appInfoLocalizations', 'id': loc['id'], 'attributes': attrs}})
    else:
        attrs.update(locale=locale, name=a['attributes']['name'])
        call('POST', '/v1/appInfoLocalizations', {'data': {
            'type': 'appInfoLocalizations', 'attributes': attrs,
            'relationships': {'appInfo': rel('appInfos', info['id'])}}})
    print('Untertitel, Datenschutz-URL ✓')

    call('PATCH', '/v1/appInfos/%s' % info['id'], {'data': {
        'type': 'appInfos', 'id': info['id'],
        'relationships': {'primaryCategory': rel('appCategories', meta['primaryCategory'])}}})
    print('Kategorie %s ✓' % meta['primaryCategory'])

    age = get('/v1/appInfos/%s/ageRatingDeclaration' % info['id'])['data']
    known_bools = {'advertising', 'gambling', 'healthOrWellnessTopics', 'lootBox', 'messagingAndChat',
                   'parentalControls', 'ageAssurance', 'socialMedia', 'socialMediaAgeRestricted',
                   'sharedLocation', 'datingAndRelationships', 'unrestrictedWebAccess', 'userGeneratedContent'}
    skip = {'kidsAgeBand', 'developerAgeRatingInfoUrl', 'gracRatingClassificationNumber', 'ageRatingOverride'}
    answers = {}
    for k, v in age['attributes'].items():
        if k in skip:
            continue
        if k in known_bools or isinstance(v, bool):
            answers[k] = False
        elif k in ('ageRatingOverrideV2', 'koreaAgeRatingOverride'):
            answers[k] = 'NONE'
        elif v is None or isinstance(v, str):
            answers[k] = 'NONE'
    call('PATCH', '/v1/ageRatingDeclarations/%s' % age['id'],
         {'data': {'type': 'ageRatingDeclarations', 'id': age['id'], 'attributes': answers}})
    print('Altersfreigabe: überall „keine“ ✓')

    # Version: Copyright, Texte, Bilder, Hinweise für die Prüfung
    v = version(a['id'])
    call('PATCH', '/v1/appStoreVersions/%s' % v['id'], {'data': {
        'type': 'appStoreVersions', 'id': v['id'], 'attributes': {'copyright': meta['copyright']}}})
    print('Version %s: Copyright ✓' % v['attributes']['versionString'])

    vloc = localization('/v1/appStoreVersions/%s/appStoreVersionLocalizations' % v['id'], locale)
    attrs = {'description': '\n'.join(meta['description']), 'keywords': meta['keywords'],
             'promotionalText': meta['promotionalText'], 'supportUrl': meta['supportUrl']}
    if vloc:
        call('PATCH', '/v1/appStoreVersionLocalizations/%s' % vloc['id'],
             {'data': {'type': 'appStoreVersionLocalizations', 'id': vloc['id'], 'attributes': attrs}})
    else:
        attrs['locale'] = locale
        vloc = call('POST', '/v1/appStoreVersionLocalizations', {'data': {
            'type': 'appStoreVersionLocalizations', 'attributes': attrs,
            'relationships': {'appStoreVersion': rel('appStoreVersions', v['id'])}}})['data']
    print('Beschreibung, Werbetext, Stichwörter, Support-URL ✓')

    sets = {s['attributes']['screenshotDisplayType']: s for s in get(
        '/v1/appStoreVersionLocalizations/%s/appScreenshotSets' % vloc['id'], include='appScreenshots')['data']}
    for display, size in meta['screenshots'].items():
        files = sorted(glob.glob(os.path.join(ROOT, 'build', 'appstore', 'screenshots', size, '*.png')))
        if not files:
            raise SystemExit('Keine Bilder in build/appstore/screenshots/%s – erst tools/make_screenshots.sh' % size)
        s = sets.get(display)
        if s:
            existing = s['relationships']['appScreenshots'].get('data') or []
            if existing and not replace_screenshots:
                print('Bilder %s: %d schon da, übersprungen (--replace-screenshots ersetzt sie)' % (display, len(existing)))
                continue
            for shot in existing:
                call('DELETE', '/v1/appScreenshots/%s' % shot['id'])
        else:
            s = call('POST', '/v1/appScreenshotSets', {'data': {
                'type': 'appScreenshotSets', 'attributes': {'screenshotDisplayType': display},
                'relationships': {'appStoreVersionLocalization': rel('appStoreVersionLocalizations', vloc['id'])}}})['data']
        print('Bilder %s (%s):' % (display, size))
        for path in files:
            upload_screenshot(s['id'], path)

    review = call('GET', '/v1/appStoreVersions/%s/appStoreReviewDetail' % v['id'], ok404=True)
    review = (review or {}).get('data')
    if review:
        call('PATCH', '/v1/appStoreReviewDetails/%s' % review['id'], {'data': {
            'type': 'appStoreReviewDetails', 'id': review['id'],
            'attributes': {'notes': notes, 'demoAccountRequired': False}}})
    else:
        call('POST', '/v1/appStoreReviewDetails', {'data': {
            'type': 'appStoreReviewDetails', 'attributes': {'notes': notes, 'demoAccountRequired': False},
            'relationships': {'appStoreVersion': rel('appStoreVersions', v['id'])}}})
    print('Hinweise für die Prüfung ✓ (Kontaktdaten bleiben dir überlassen)')

    # Preis: kostenlos; Verfügbarkeit: alle Länder – nur, wenn noch nichts festgelegt ist
    price = call('GET', '/v1/apps/%s/appPriceSchedule' % a['id'], ok404=True)
    if price and price.get('data'):
        print('Preis: schon festgelegt, unverändert')
    else:
        points = get('/v1/apps/%s/appPricePoints' % a['id'], **{'filter[territory]': 'DEU', 'limit': 200})['data']
        free = next(p for p in points if float(p['attributes']['customerPrice']) == 0)
        call('POST', '/v1/appPriceSchedules', {
            'data': {'type': 'appPriceSchedules', 'relationships': {
                'app': rel('apps', a['id']),
                'baseTerritory': rel('territories', 'DEU'),
                'manualPrices': {'data': [{'type': 'appPrices', 'id': '${free}'}]}}},
            'included': [{'type': 'appPrices', 'id': '${free}', 'attributes': {'startDate': None},
                          'relationships': {'appPricePoint': rel('appPricePoints', free['id'])}}]})
        print('Preis: kostenlos ✓')

    avail = call('GET', '/v1/apps/%s/appAvailabilityV2' % a['id'], ok404=True)
    if avail and avail.get('data'):
        print('Verfügbarkeit: schon festgelegt, unverändert')
    else:
        territories = get('/v1/territories', limit=200)['data']
        refs = [{'type': 'territoryAvailabilities', 'id': '${%s}' % t['id']} for t in territories]
        call('POST', '/v2/appAvailabilities', {
            'data': {'type': 'appAvailabilities', 'attributes': {'availableInNewTerritories': True},
                     'relationships': {'app': rel('apps', a['id']), 'territoryAvailabilities': {'data': refs}}},
            'included': [{'type': 'territoryAvailabilities', 'id': '${%s}' % t['id'], 'attributes': {'available': True},
                          'relationships': {'territory': rel('territories', t['id'])}} for t in territories]})
        print('Verfügbarkeit: alle %d Länder ✓' % len(territories))


if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else 'status'
    if cmd == 'status':
        status()
    elif cmd == 'push':
        push('--replace-screenshots' in sys.argv)
    else:
        raise SystemExit(__doc__)
