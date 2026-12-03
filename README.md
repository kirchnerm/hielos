# Hielos

iOS-App (SwiftUI, ab iOS 17): Welche Eisflächen der Eissporthalle Frankfurt sind gerade für den
öffentlichen Eislauf offen, wie lange noch, was ändert sich in der nächsten halben Stunde – und
was ist heute/morgen/an einem Datum um eine bestimmte Uhrzeit offen.

Daten: [hielos-data](https://github.com/kirchnerm/hielos-data) (`schedule.json` über GitHub Pages).
Inoffiziell, ohne Gewähr.

## Aufbau

- `HielosKit/` – Swift-Paket: Datenmodell, Abfragen, Texte, Laden + Zwischenspeicher. Tests: `swift test`
- `Hielos/` – App (Tabs „Jetzt“, „Abfrage“, „Hinweise“), lokale Hinweise, Hintergrund-Aktualisierung
- `HielosWidget/` – Widget (klein, mittel, Sperrbildschirm)
- `Shared/` – Widget-Ansichten, auch in der App (für Vorschaubilder im DEBUG-Build: `-widgetSnapshots YES`)
- App und Widget teilen den Plan über die App Group `group.de.kirchnerm.hielos`
- `project.yml` – Projektdefinition für [XcodeGen](https://github.com/yonaskolb/XcodeGen);
  nach Änderungen an Dateien/Einstellungen `xcodegen generate` ausführen.

## Bauen

```sh
open Hielos.xcodeproj          # Xcode, Scheme „Hielos“
cd HielosKit && swift test     # Logik-Tests ohne Simulator
```
