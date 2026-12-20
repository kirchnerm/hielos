# Eis gude!

iOS-App (SwiftUI, ab iOS 17), früher „Hielos“: Welche Eisflächen der Eissporthalle Frankfurt sind gerade für den
öffentlichen Eislauf offen, wie lange noch, was ändert sich in der nächsten halben Stunde – und
was ist heute/morgen/an einem Datum um eine bestimmte Uhrzeit offen.

Daten: [hielos-data](https://github.com/kirchnerm/hielos-data) (`schedule.json` über GitHub Pages).
Inoffiziell, ohne Gewähr.

Der Name „Eis gude!“ steht überall, wo Nutzer ihn sehen (Homescreen, App Store, Wortmarke, Web).
Intern heißt alles weiter „Hielos“: Bundle-ID `de.kirchnerm.hielos`, App Group, Targets, `HielosKit`,
die Repos und die Daten-URL – sie umzubenennen würde TestFlight und App Store Connect brechen.

## Aufbau

- `HielosKit/` – Swift-Paket: Datenmodell, Abfragen, Stimmungen, Texte, Laden + Zwischenspeicher. Tests: `swift test`
- `Hielos/` – App (Tabs „Jetzt“, „Abfrage“, „Hinweise“), lokale Hinweise, Hintergrund-Aktualisierung
- `HielosWidget/` – Widget (klein, mittel, Sperrbildschirm)
- `Shared/` – was App und Widget teilen: Farben und Cubito (`Brand.swift`), Grafiken (`Brand.xcassets`),
  Widget-Ansichten
- `tools/` – zeichnet die Grafiken (siehe unten)
- App und Widget teilen den Plan über die App Group `group.de.kirchnerm.hielos`
- `project.yml` – Projektdefinition für [XcodeGen](https://github.com/yonaskolb/XcodeGen);
  nach Änderungen an Dateien/Einstellungen `xcodegen generate` ausführen.
- `android/` – dieselbe App für Android (siehe unten). **Bei Änderungen an HielosKit `android/…/kit/` nachziehen.**

## Bauen

```sh
open Hielos.xcodeproj          # Xcode, Scheme „Hielos“
cd HielosKit && swift test     # Logik-Tests ohne Simulator
```

## Gestaltung

Cubito, der Eiswürfel mit dem roten Schal, zeigt die Stimmung der Halle (`Mood` in HielosKit):
„Eis gude!“ (offen), „Letzte Runde!“ (alles Offene schließt in höchstens 30 Min.), „Gleich geht’s los.“
(öffnet in höchstens 30 Min.), „Alles zu.“ und „Kein Plan.“. Gelb heißt offen, Rot markiert die Uhrzeit
im Tagesbalken; die Farben stehen in `Shared/Brand.swift`.

Cubito, Wortmarke und App-Icon sind gezeichnet, nicht gemalt – nach einer Änderung in
`tools/make_brand.py` neu erzeugen:

```sh
python3 tools/make_brand.py    # Bildsätze nach Shared/Brand.xcassets, alles Weitere nach build/brand/
swift tools/make_icon.swift build/brand/icon.svg Hielos/Assets.xcassets/AppIcon.appiconset/AppIcon.png
```

## Web-App

`web/` – dieselbe App für den Browser: „Jetzt“ und „Abfrage“ wie auf dem iPhone, statt „Hinweise“ ein
Wochenplan; ab 760 px Breite stehen alle Ansichten nebeneinander (dazu „Später heute“ und die Zeiten,
in denen alle Flächen offen sind). Kein Framework, nur Python-Standardbibliothek zum Bauen.

- `web/src/hielos.js` – Logik, Gegenstück zu HielosKit. **Bei Änderungen an HielosKit nachziehen.**
- `web/src/ui.js`, `style.css`, `index.html` – Oberfläche; `impressum.html`, `datenschutz.html` – Rechtliches
- `web/site.json` – Adresse der Seite und Angaben fürs Impressum
- `PRIVACY.md` und `SUPPORT.md` werden beim Bauen zu `datenschutz/` und `hilfe/` – die Datenschutz- und
  Support-Adresse im App Store (https://eisgude.de/datenschutz/, https://eisgude.de/hilfe/)
- `web/static/` – Schrift (Nunito, OFL), Icons (aus dem App-Icon), Vorschaubild `og.png` (`web/tools/og.html`)

```sh
python3 web/build.py           # nach build/web: index.html (Online-Version) und Eis-gude.html (eine Datei)
web/tests/run.sh               # Logik-Tests (JavaScriptCore des Macs, kein Node nötig)
```

Online geht sie über die Action in [hielos-data](https://github.com/kirchnerm/hielos-data), die bei jedem
Lauf `python3 web/build.py --strict` mit dem frischen Plan ausführt. `Eis-gude.html` funktioniert per
Doppelklick ohne Server: Plan, Grafiken und Schrift stecken drin, mit Netz holt sie den aktuellen Plan.
Die Seite kennt `?jetzt=2026-12-04T16:50`, `?tab=1` und `?farbe=hell|dunkel` für Screenshots;
der Klicktest steht in `web/tests/ui-test.html`. Icons nach einer Änderung am App-Icon neu skalieren:
`for s in 180 192 512; do sips -z $s $s Hielos/Assets.xcassets/AppIcon.appiconset/AppIcon.png --out web/static/icons/icon-$s.png; done`

## Android-App

`android/` – native App (Kotlin, Jetpack Compose, ab Android 8): dieselben Tabs „Jetzt“, „Abfrage“,
„Hinweise“, dazu ein Widget (klein wie auf dem iPhone; ab vier Spalten Breite die mittlere Form mit Cubito).
Paketname im Play Store: `de.kirchner.eisgude` (Code-Namespace intern `de.kirchnerm.hielos`).

- `app/src/main/java/de/kirchnerm/hielos/kit/` – Logik, Gegenstück zu HielosKit; die Tests in
  `app/src/test` sind dieselben Fälle wie in HielosKit und lesen dieselbe Fixture
- `ui/` – Oberfläche, Datei für Datei nach `Hielos/` und `Shared/`; Schrift ist Nunito wie im Web
- `widget/` – Widget mit [Glance](https://developer.android.com/develop/ui/compose/glance)
- `Hints.kt` – Hinweise. Android plant keine Mitteilungen im Voraus: Die App stellt einen Wecker auf den
  nächsten Hinweis. Minutengenau nur mit der Erlaubnis „Wecker & Erinnerungen“ (ab Android 14 schaltet der
  Nutzer sie selbst ein, der Tab „Hinweise“ bietet das an); ohne kommt ein Hinweis bis zu 5 Min. früher oder später.
- Hintergrund-Aktualisierung über WorkManager, etwa alle 3 Stunden

```sh
cd android
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
./gradlew :app:testDebugUnitTest   # Logik-Tests
./gradlew :app:assembleDebug       # app/build/outputs/apk/debug/app-debug.apk
./gradlew :app:bundleRelease       # für Google Play (Upload-Schlüssel, siehe app/build.gradle.kts)
```

Cubito, Wortmarke und App-Icon nach einer Änderung in `tools/make_brand.py` auch für Android neu erzeugen:
`android/tools/make_assets.sh`. Der Debug-Build kennt für Screenshots
`adb shell am start -n de.kirchner.eisgude/de.kirchnerm.hielos.MainActivity --es jetzt 2026-12-04T16:50 --ei tab 1`
und `--ez widget true` (legt das Widget auf den Startbildschirm).

## Screenshots im Simulator

Der DEBUG-Build kennt ein paar Startargumente:

- `-startTab 1` öffnet direkt die Abfrage, `2` die Hinweise
- `-debugNow 2026-12-03T22:40:00+01:00` stellt die Uhr der Ansichten (nicht die der Hinweise)
- `-startAtBottom YES` zeigt gleich das Ende der Seite
- `-widgetSnapshots YES` rendert die Widgets als PNG nach Documents/widget-*.png
