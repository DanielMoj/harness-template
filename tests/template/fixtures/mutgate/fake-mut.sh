#!/usr/bin/env bash
# MUT_CMD-Attrappe für die Selbsttests von 86-mutgate: protokolliert jeden Aufruf und spielt einen
# Bericht oder einen roten Vorlauf ein. Steuerung über die Umgebung (aus config.env):
#   FAKE_MUT_LOG     Datei, an die je Aufruf eine Zeile angehängt wird (Pflicht)
#   FAKE_MUT_SOURCE  Bericht im Stryker-Schema, der nach MUT_REPORT kopiert wird
#   FAKE_MUT_MODE    report (Vorgabe) | red (rc 3 mit unmutated.json) | red-empty (rc 3 ohne Datei)
#   FAKE_MUT_PRERUN  honor (Vorgabe: bei MUT_PRERUN_ONLY=1 nur der Vorlauf, rc 0) | ignore
#   FAKE_MUT_WATCH   Zahl beendeter Worker, die wie von mut-watch.sh in watch.json steht (leer = keine)
set -euo pipefail

: "${FAKE_MUT_LOG:?FAKE_MUT_LOG fehlt}"
printf 'call prerun=%s files=%s\n' "${MUT_PRERUN_ONLY:-0}" "${MUT_FILES:-}" >> "$FAKE_MUT_LOG"
report="$REPO_ROOT/${MUT_REPORT:-reports/mutation/mutation.json}"
mkdir -p "$(dirname "$report")"
case "${FAKE_MUT_MODE:-report}" in
  red)
    printf '%s\n' '{"seconds":0.1,"tests":[{"file":"tests/unit/test-a.R","test":"a fails","status":"fehlgeschlagen"}]}' \
      > "$(dirname "$report")/unmutated.json"
    exit 3
    ;;
  red-empty)
    exit 3
    ;;
esac
if [ "${MUT_PRERUN_ONLY:-0}" = 1 ] && [ "${FAKE_MUT_PRERUN:-honor}" = honor ]; then
  exit 0
fi
cp "${FAKE_MUT_SOURCE:?FAKE_MUT_SOURCE fehlt}" "$report"
if [ -n "${FAKE_MUT_WATCH:-}" ]; then
  printf '{"killed_workers":%s}\n' "$FAKE_MUT_WATCH" > "$(dirname "$report")/watch.json"
fi
