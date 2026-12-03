#!/bin/sh
# Logik-Tests der Web-App mit dem JavaScriptCore des Macs (kein Node nötig).
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
JSC=/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc
TZ=America/New_York "$JSC" -e "var ROOT='$ROOT';" "$ROOT/web/tests/hielos.test.js"
