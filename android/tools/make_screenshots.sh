#!/bin/sh
# Screenshots für Google Play im laufenden Emulator bzw. am angeschlossenen Gerät aufnehmen.
# Vorher: ./gradlew :app:installDebug (die Debug-Version kennt die Extras „jetzt“ und „tab“).
# Aufruf im Ordner app/: android/tools/make_screenshots.sh
#
# Play erlaubt höchstens 2:1, daher wird der Bildschirm für die Aufnahmen auf 1080 × 2160 gestellt.
# Danach werden Bildschirmgröße, Nachtmodus und Statusleiste zurückgesetzt.
set -eu
cd "$(dirname "$0")/../.."
ADB=${ADB:-$HOME/Library/Android/sdk/platform-tools/adb}
PKG=de.kirchner.eisgude
ACT=$PKG/de.kirchnerm.hielos.MainActivity
OUT=playstore/screenshots
mkdir -p "$OUT"

night_before=$($ADB shell cmd uimode night | awk '{print $NF}')
cleanup() {
    $ADB shell am broadcast -a com.android.systemui.demo -e command exit >/dev/null || true
    $ADB shell wm size reset || true
    $ADB shell cmd uimode night "$night_before" >/dev/null || true
}
trap cleanup EXIT

$ADB shell wm size 1080x2160
# Ruhige Statusleiste: Demo-Modus mit fester Uhrzeit, vollem Akku, ohne Mitteilungen.
$ADB shell settings put global sysui_demo_allowed 1
demo() { $ADB shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }
demo enter
demo battery -e level 100 -e plugged false
demo network -e wifi show -e level 4 -e fully true -e mobile hide
demo notifications -e visible false

shot() { # name hhmm jetzt tab
    demo clock -e hhmm "$2"
    $ADB shell am force-stop $PKG
    $ADB shell am start -n $ACT --es jetzt "$3" --ei tab "$4" >/dev/null
    sleep 5
    $ADB exec-out screencap -p > "$OUT/$1.png"
    echo "$OUT/$1.png"
}

$ADB shell cmd uimode night no >/dev/null
shot 1-jetzt 1605 2026-12-22T16:05 0
shot 2-abfrage 1605 2026-12-22T16:05 1
shot 3-hinweise 1605 2026-12-22T16:05 2
$ADB shell cmd uimode night yes >/dev/null
shot 4-abends 2140 2026-12-22T21:40 0
