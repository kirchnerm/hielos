#!/bin/bash
# Bildschirmfotos für den App Store aufnehmen und zu Werbebildern zusammensetzen.
#
#   tools/make_screenshots.sh <Simulator-UDID> [<Simulator-UDID> …]
#
# Je Simulator landen die Rohbilder in build/appstore/raw/<Breite>x<Höhe>/ und die fertigen Bilder in
# build/appstore/screenshots/<Breite>x<Höhe>/. Apple verlangt „iPhone mit Dynamic Island (mittel)“,
# also z. B. iPhone 18 Pro (1206 × 2622); dazu passt „groß“ = iPhone 18 Pro Max (1320 × 2868).
# Der Simulator wird danach wieder so hinterlassen, wie er war (Statusleiste, Aussehen, Einstellungen).
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
ID=de.kirchnerm.hielos
APP=build/DerivedData/Build/Products/Debug-iphonesimulator/Hielos.app

xcodebuild -project Hielos.xcodeproj -scheme Hielos -configuration Debug \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData build -quiet

for SIM in "$@"; do
    was_booted=$(xcrun simctl list devices | grep -c "$SIM) (Booted)" || true)
    xcrun simctl boot "$SIM" 2>/dev/null || true
    xcrun simctl bootstatus "$SIM" >/dev/null
    xcrun simctl install "$SIM" "$APP"
    look=$(xcrun simctl ui "$SIM" appearance)
    tmp=$(mktemp -d)

    # App neu starten, warten, Bildschirm fotografieren. Uhrzeit in der Statusleiste passend zur App.
    shot() {
        local name=$1 clock=$2; shift 2
        xcrun simctl status_bar "$SIM" override --time "$clock" --dataNetwork wifi --wifiMode active \
            --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
        xcrun simctl terminate "$SIM" $ID >/dev/null 2>&1 || true
        xcrun simctl launch "$SIM" $ID "$@" >/dev/null
        sleep 6
        xcrun simctl io "$SIM" screenshot "$tmp/$name.png" >/dev/null 2>&1
    }

    xcrun simctl ui "$SIM" appearance light
    shot jetzt 17:15 -debugNow 2026-12-03T17:15:00+01:00
    shot abfrage 17:15 -debugNow 2026-12-03T17:15:00+01:00 -startTab 1
    # Hinweise für zwei Flächen an; die Vorschau rechnet mit der echten Uhrzeit.
    xcrun simctl spawn "$SIM" defaults write $ID notificationSettings -data \
        "$(printf '%s' '{"areaIds":["grosse-halle","aussenflaeche"],"leadMinutes":30}' | xxd -p | tr -d '\n')"
    shot hinweise "$(date +%H:%M)" -startTab 2
    xcrun simctl spawn "$SIM" defaults delete $ID notificationSettings
    shot widgets 17:15 -debugNow 2026-12-03T17:15:00+01:00 -widgetSnapshots YES
    cp "$(xcrun simctl get_app_container "$SIM" $ID data)"/Documents/widget-*.png "$tmp/"
    xcrun simctl ui "$SIM" appearance dark
    shot abends 22:40 -debugNow 2026-12-03T22:40:00+01:00

    # Aufräumen
    xcrun simctl ui "$SIM" appearance "$look"
    xcrun simctl status_bar "$SIM" clear
    xcrun simctl terminate "$SIM" $ID >/dev/null 2>&1 || true
    [ "$was_booted" = 0 ] && xcrun simctl shutdown "$SIM"

    size=$(sips -g pixelWidth -g pixelHeight "$tmp/jetzt.png" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w "x" h}')
    raw=build/appstore/raw/$size
    rm -rf "$raw" && mkdir -p "$raw" && mv "$tmp"/*.png "$raw/" && rmdir "$tmp"
    swift tools/compose_screenshots.swift "$raw" "build/appstore/screenshots/$size"
done
