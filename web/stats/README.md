# Besucherzählung (stats.eisgude.de)

Wie viele Leute eisgude.de aufrufen, zählt [GoatCounter](https://github.com/arp242/goatcounter), selbst betrieben
auf dem Hetzner-Server, der auch camaleon bedient. Ohne Cookies, ohne gespeicherte IP-Adressen, ohne fremde Dienste.

- Die Seite selbst bleibt auf GitHub Pages. Fällt der Server aus, fehlen nur die Zahlen.
- Gezählt wird nur in der Online-Version (`index.html`), nicht in `Eis-gude.html`. Aufrufe von `localhost` zählt
  GoatCounter von selbst nicht.
- Ein- und ausschalten über `stats` in `web/site.json`. Davon hängen das Skript in der Seite, die
  Datenschutzerklärung und die Domain auf dem Server ab (`privacy_counting` in `build.py`). Mit `--strict` bricht der Build ab, solange
  `stats.hoster` fehlt.

## Dateien

- `goatcounter.service`: systemd-Dienst, lauscht nur auf `127.0.0.1:8090`, Daten in `/var/lib/goatcounter/`
- `eisgude.caddy`: kommt nach `/etc/caddy/conf.d/`. Das camaleon-Deploy überschreibt nur `Caddyfile` und
  `camaleon.caddy`, diese Datei bleibt also erhalten. Caddy schreibt für diese Domain kein Zugriffsprotokoll.
- `setup.sh`: richtet alles ein. Lässt sich gefahrlos erneut ausführen, z. B. nach einer Änderung oder für ein Update
  (`VERSION` und Prüfsummen oben im Skript anpassen).

## Einrichten

1. DNS bei GoDaddy (dort liegt eisgude.de): A-Record `stats` → `89.167.99.230` (der Hetzner-Server).
   Prüfen mit `dig +short stats.eisgude.de`. Eine andere Domain: A-Record setzen, `stats.url` in `site.json` ändern.
2. `web/stats/setup.sh <benutzer>@<server> <login-email>`. Das Skript fragt nach dem sudo-Passwort und beim ersten
   Mal nach einem Passwort für das Dashboard.
3. Auf https://stats.eisgude.de/ anmelden. Die Zahlen kommen, sobald die Seite mit `stats` in `site.json` neu gebaut ist.

Die Firewall muss man nicht anfassen, alles läuft über die offenen Ports 80 und 443 von Caddy.
Backups: `/var/lib/goatcounter/db.sqlite3` steckt nicht im Backup-Skript von camaleon. Wenn die Zahlen wichtig
werden, dort ergänzen (gleiches Verfahren: `sqlite3 … ".backup …"`).
