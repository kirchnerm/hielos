# Play Console: App-Inhalte für „Eis gude!“

Antworten zum Abklicken unter *Richtlinien und Programme › App-Inhalte* (Stand Dezember 2026, App-Version 1.0).
Grundlage: Die App hat kein Konto, keine Werbung, kein Tracking, keine Bibliotheken Dritter; einziger Netzabruf ist
`schedule.json` von GitHub Pages.

## Datenschutzerklärung
- URL: `https://eisgude.de/datenschutz/`

## App-Zugriff
- **Alle Funktionen sind ohne besondere Zugriffsrechte verfügbar.** (Keine Anmeldung, kein Code, kein Abo.)

## Werbung
- **Nein**, die App enthält keine Werbung.

## Einstufung des Inhalts (IARC-Fragebogen)
- E-Mail für die Einstufung: `gude@eisgude.de`
- Kategorie: **Alle anderen App-Typen** (Dienstprogramm/Information, kein Spiel, kein soziales Netzwerk)
- Gewalt, Angst, Sexualität, Nacktheit, vulgäre Sprache, Drogen, Alkohol, Tabak, Glücksspiel: **alles Nein**
- Können Nutzer miteinander interagieren oder Inhalte austauschen? **Nein**
- Teilt die App den Standort des Nutzers mit anderen? **Nein**
- Können Nutzer digitale Waren kaufen? **Nein**
- Ist die App ein Webbrowser oder eine Suchmaschine? **Nein** (der Link zur Halle öffnet den normalen Browser)
- Erwartetes Ergebnis: USK 0 / PEGI 3 / IARC 3+

## Zielgruppe und Inhalte
- Altersgruppen: **13–15, 16–17, 18 und älter** (ohne „unter 13“)
  - Warum: Wer Kinder unter 13 einschließt, fällt unter die Familienrichtlinie mit zusätzlichen Pflichten und
    Prüfungen. Die App funktioniert für Kinder genauso, sie wird nur nicht ausdrücklich für sie angeboten.
- Könnte die App unbeabsichtigt Kinder ansprechen? **Nein** – es ist ein Fahrplan-Werkzeug für die
  Öffnungszeiten einer Eishalle. (Cubito ist eine Comicfigur; falls Google das anders sieht, verlangt es eine
  Anpassung – dann hier „Ja“ wählen und den Hinweis „nicht für Kinder entwickelt“ akzeptieren.)

## Datensicherheit
- Erhebt oder teilt deine App erforderliche Nutzerdatentypen? **Nein**
  - Begründung: Die App überträgt keine Nutzerdaten an den Entwickler oder Dritte. Der Abruf von
    `schedule.json` ist eine gewöhnliche Anfrage an einen Webserver; Plan und Einstellungen bleiben auf dem
    Gerät. Die Android-Gerätesicherung zählt nicht, sie läuft über das System und das Google-Konto des Nutzers.
- Damit entfallen die Fragen zu Verschlüsselung und Löschanfragen.

## Werbe-ID
- Verwendet die App eine Werbe-ID? **Nein** (keine `AD_ID`-Berechtigung, auch nicht über Bibliotheken).

## Behörden-App
- **Nein**

## Finanzfunktionen
- **Meine App bietet keine Finanzfunktionen.**

## Gesundheit
- **Meine App hat keine Gesundheitsfunktionen.**

## Nachrichten-App
- **Nein**

## Hinweise zu Berechtigungen
- `SCHEDULE_EXACT_ALARM` braucht keine eigene Erklärung (nur `USE_EXACT_ALARM` wäre auf Wecker- und
  Kalender-Apps beschränkt). Die App fragt den Nutzer, und ohne Erlaubnis kommen Hinweise auf ±5 Min.
- `FOREGROUND_SERVICE` kommt über WorkManager in die App, ohne Dienst-Typ. Die App startet selbst keinen
  Vordergrunddienst. Fragt die Console trotzdem nach einer Erklärung, Bescheid geben: Dann kann die Berechtigung
  im Manifest entfernt werden.

## Store-Einstellungen (nicht unter App-Inhalte)
- App oder Spiel: **App**, Kategorie: **Sport**
- Tags (optional): z. B. „Sport“, „Wintersport“
- Kontakt: `gude@eisgude.de`, Website `https://eisgude.de/hilfe/` (schon per API eingetragen)
