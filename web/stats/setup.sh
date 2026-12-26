#!/bin/bash
# Richtet die Besucherzählung (GoatCounter) für eisgude.de auf dem Server ein, der auch camaleon bedient.
# Siehe README.md in diesem Ordner. Lässt sich gefahrlos erneut ausführen, z. B. für ein Update.
#
#   web/stats/setup.sh kirchner@<server> du@example.com
#   GC_PASSWORD=… web/stats/setup.sh …   # ohne Rückfrage: Passwort fürs Dashboard vorgeben
#
# Vom Mac aus aufrufen. Das Skript kopiert sich und die Konfiguration auf den Server und läuft dort mit sudo weiter.
set -euo pipefail

VERSION=v2.7.0
SHA256_AMD64=98d221cb9c8ef2bf76d8daa9cca647839f8d8b0bb5bc7400ff9337c5da834511
SHA256_ARM64=ff5b2670b858bbe48802dfdc74130b6dcde2de9f5c1229b838eb9132769307dd
# Die Domain steht in web/site.json („stats.url“), damit Seite, Datenschutztext und Server zusammenpassen.
VHOST=${VHOST:-$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["stats"]["url"].split("//")[1].strip("/"))' "$(dirname "$0")/../site.json" 2>/dev/null || true)}
DB=/var/lib/goatcounter/db.sqlite3

remote() {
  local email="$1" dir="$2"
  [ -n "$VHOST" ] || { echo "Keine Domain angegeben." >&2; exit 1; }
  case "$(uname -m)" in
    x86_64)  arch=amd64; sum=$SHA256_AMD64 ;;
    aarch64) arch=arm64; sum=$SHA256_ARM64 ;;
    *) echo "Unbekannte Architektur: $(uname -m)" >&2; exit 1 ;;
  esac

  # 1. Programm (nur wenn die Version noch nicht installiert ist)
  if [ "$(/usr/local/bin/goatcounter version 2>/dev/null | grep -o 'v[0-9][0-9.]*' | head -1)" != "$VERSION" ]; then
    echo "→ GoatCounter $VERSION ($arch) installieren"
    curl -fsSL -o "$dir/gc.gz" "https://github.com/arp242/goatcounter/releases/download/$VERSION/goatcounter-$VERSION-linux-$arch.gz"
    echo "$sum  $dir/gc.gz" | sha256sum -c -
    gunzip -c "$dir/gc.gz" > "$dir/goatcounter"
    install -m 755 "$dir/goatcounter" /usr/local/bin/goatcounter
    RESTART=1
  fi

  # 2. Benutzer und Datenverzeichnis
  id goatcounter >/dev/null 2>&1 || useradd --system --home-dir /var/lib/goatcounter --shell /usr/sbin/nologin goatcounter
  install -d -o goatcounter -g goatcounter -m 750 /var/lib/goatcounter

  # 3. Seite anlegen (nur beim ersten Mal; fragt nach einem Passwort für das Dashboard)
  if [ ! -f "$DB" ]; then
    echo "→ Seite $VHOST anlegen, Login: $email"
    sudo -u goatcounter /usr/local/bin/goatcounter db create site -createdb \
      -db "sqlite+$DB" -vhost "$VHOST" -user.email "$email" ${GC_PASSWORD:+-password "$GC_PASSWORD"}
  fi

  # 4. systemd-Dienst
  if ! cmp -s "$dir/goatcounter.service" /etc/systemd/system/goatcounter.service; then
    install -m 644 "$dir/goatcounter.service" /etc/systemd/system/goatcounter.service
    systemctl daemon-reload
    RESTART=1
  fi
  systemctl enable goatcounter >/dev/null 2>&1
  if [ "${RESTART:-0}" = 1 ]; then systemctl restart goatcounter; else systemctl start goatcounter; fi

  # 5. Caddy: eigene Datei in conf.d, prüfen, bei Fehler die alte zurück
  install -d /etc/caddy/conf.d
  local frag=/etc/caddy/conf.d/eisgude.caddy
  sed -i "s/^STATS_HOST {/$VHOST {/" "$dir/eisgude.caddy"
  if ! cmp -s "$dir/eisgude.caddy" "$frag"; then
    [ -f "$frag" ] && cp "$frag" "$dir/eisgude.caddy.alt"
    install -m 644 "$dir/eisgude.caddy" "$frag"
    if ! caddy validate --config /etc/caddy/Caddyfile >/dev/null; then
      echo "Caddy-Konfiguration ungültig, nehme die Änderung zurück." >&2
      if [ -f "$dir/eisgude.caddy.alt" ]; then cp "$dir/eisgude.caddy.alt" "$frag"; else rm -f "$frag"; fi
      exit 1
    fi
    systemctl reload caddy
  fi

  sleep 1
  systemctl --no-pager --lines=5 status goatcounter || true
  echo
  echo "Fertig. Dashboard: https://$VHOST/ (Login: $email)"
}

if [ "${1:-}" = "--remote" ]; then
  [ "$(id -u)" = 0 ] || { echo "Auf dem Server mit sudo ausführen." >&2; exit 1; }
  remote "$2" "$(dirname "$0")"
  exit 0
fi

[ $# = 2 ] || { echo "Aufruf: $0 <benutzer>@<server> <login-email>" >&2; exit 1; }
HOST="$1"; EMAIL="$2"
HERE=$(cd "$(dirname "$0")" && pwd)
[ -n "$VHOST" ] || { echo "Keine Domain: stats.url in web/site.json fehlt." >&2; exit 1; }

# Vorher prüfen, ob die Domain schon auf den Server zeigt; sonst bekommt Caddy kein Zertifikat.
SSH_NAME=$(ssh -G "$HOST" | awk '/^hostname /{print $2}')
if [[ "$SSH_NAME" =~ ^[0-9.]+$ ]]; then SERVER_IP=$SSH_NAME; else SERVER_IP=$(dig +short A "$SSH_NAME" | tail -1); fi
DNS_IP=$(dig +short A "$VHOST" | tail -1)
if [ -n "$SERVER_IP" ] && [ "$SERVER_IP" != "$DNS_IP" ]; then
  echo "WARNUNG: $VHOST zeigt auf '${DNS_IP:-nichts}', der Server hat $SERVER_IP." >&2
  echo "         Erst den DNS-Eintrag setzen (A-Record für $VHOST → $SERVER_IP), sonst bekommt Caddy kein Zertifikat." >&2
  read -r -p "Trotzdem weitermachen? [j/N] " ok </dev/tty
  [ "$ok" = j ] || exit 1
fi

DIR=$(ssh "$HOST" mktemp -d)
scp -q "$HERE/setup.sh" "$HERE/goatcounter.service" "$HERE/eisgude.caddy" "$HOST:$DIR/"
# Das Dashboard-Passwort geht über stdin, nicht über die Kommandozeile von ssh.
if [ -n "${GC_PASSWORD:-}" ]; then
  printf '%s\n' "$GC_PASSWORD" | ssh "$HOST" "read -r GC_PASSWORD; sudo GC_PASSWORD=\"\$GC_PASSWORD\" VHOST='$VHOST' bash $DIR/setup.sh --remote '$EMAIL'; rc=\$?; rm -rf $DIR; exit \$rc"
else
  ssh -t "$HOST" "sudo VHOST='$VHOST' bash $DIR/setup.sh --remote '$EMAIL'; rc=\$?; rm -rf $DIR; exit \$rc"
fi
