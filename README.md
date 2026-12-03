# Hielos

iOS-App (SwiftUI, ab iOS 17): Welche Eisflächen der Eissporthalle Frankfurt sind gerade für den
öffentlichen Eislauf offen, wie lange noch, was ändert sich in der nächsten halben Stunde – und
was ist heute/morgen/an einem Datum um eine bestimmte Uhrzeit offen.

Daten: [hielos-data](https://github.com/kirchnerm/hielos-data) (`schedule.json` über GitHub Pages).
Inoffiziell, ohne Gewähr.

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

## Screenshots im Simulator

Der DEBUG-Build kennt ein paar Startargumente:

- `-startTab 1` öffnet direkt die Abfrage, `2` die Hinweise
- `-debugNow 2026-12-03T22:40:00+01:00` stellt die Uhr der Ansichten (nicht die der Hinweise)
- `-startAtBottom YES` zeigt gleich das Ende der Seite
- `-widgetSnapshots YES` rendert die Widgets als PNG nach Documents/widget-*.png
