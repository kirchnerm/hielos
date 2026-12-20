#!/bin/sh
# Android-Grafiken aus den SVGs von tools/make_brand.py erzeugen. Aufruf im Ordner app/:
#
#     python3 tools/make_brand.py      # erst die SVGs, falls Cubito sich geändert hat
#     android/tools/make_assets.sh
#
# Schreibt Cubito (fünf Stimmungen), die Wortmarke (hell/dunkel) und den Vordergrund des
# adaptiven App-Icons nach android/app/src/main/res.
set -eu
cd "$(dirname "$0")/../.."
RES=android/app/src/main/res
RENDER="swift android/tools/render_png.swift"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Cubito: 640 px reichen für 208 dp bei ~3x.
for m in offen letzte-runde gleich zu kein-plan; do
    name=$(echo "cubito_$m" | tr '-' '_')
    $RENDER build/brand/cubito-$m.svg "$RES/drawable-nodpi/$name.png" 640
done

# Wortmarke: hell für helle Flächen, dunkel (weiße Schrift) für Nachtmodus.
$RENDER Shared/Brand.xcassets/Wordmark.imageset/wordmark-hell.svg "$RES/drawable-nodpi/wordmark.png" 600
$RENDER Shared/Brand.xcassets/Wordmark.imageset/wordmark-dunkel.svg "$RES/drawable-night-nodpi/wordmark.png" 600

# Adaptives Icon: Vordergrund = Icon ohne gelben Grund, auf die sichere Zone verkleinert
# (sichtbar sind 72 von 108 dp). Der Grund ist die Farbe ic_launcher_background.
python3 - build/brand/icon.svg "$TMP/fg.svg" <<'PY'
import sys
s = open(sys.argv[1]).read()
s = s.replace('<rect width="1024" height="1024" fill="#FFC93C"/>', '', 1)
head, body = s.split('>', 1)
body = body.rsplit('</svg>', 1)[0]
open(sys.argv[2], 'w').write(head + '><g transform="translate(512 512) scale(0.667) translate(-512 -512)">'
                             + body + '</g></svg>')
PY
$RENDER "$TMP/fg.svg" "$RES/drawable-nodpi/ic_launcher_foreground.png" 432
echo "Android-Grafiken geschrieben."
