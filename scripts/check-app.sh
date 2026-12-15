#!/bin/bash
# Abre o app montado na maquina do GitHub e confere se ele grava o retrato e pede a recarga do widget.
# A resposta do macOS so e mostrada: a confirmacao real e no Mac do Rafael.
set -euo pipefail
cd "$(dirname "$0")/.."
case "$(uname -m)" in arm64) ARCH=arm64 ;; *) ARCH=x64 ;; esac
APP="$PWD/build/work-$ARCH/Agenda.app"
DIR="$HOME/Library/Application Support/Agenda"
LOG="$DIR/widget-reload.log"
JSON="$DIR/widget.json"
rm -rf "$DIR" "$HOME/Library/Application Support/AgendaPrivado"

open "$APP"
for _ in $(seq 1 45); do [ -s "$LOG" ] && break; sleep 1; done
sleep 4
echo "== widget-reload.log"; cat "$LOG" || true
echo "== widget.json"; cat "$JSON" || true; echo
echo "== log do macOS"
/usr/bin/log show --last 2m --style compact \
  --predicate '(subsystem == "com.apple.chrono") AND (eventMessage CONTAINS "reloadAllTimelines" OR eventMessage CONTAINS "AgendaWidget")' \
  | cut -c1-300 | tail -30 || true
pkill -x Agenda || true

grep -q "recarga pedida" "$LOG"
grep -q '"signedIn":false' "$JSON"
echo "app abriu, gravou o retrato e pediu a recarga"
