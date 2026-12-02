#!/usr/bin/env bash
# Wache für hängende Mutations-Worker (Preset r-paket). r-mutation.R startet sie vor muttest, wenn
# MUT_WATCH_SECONDS gesetzt ist, und beendet sie danach. Liegt im Betreiber-Territorium. Nur Linux (/proc).
#
# Beobachtet werden nur Prozesse in der Prozessgruppe des Steuerprozesses, deren Kommandozeile
# "mirai::daemon(" enthält. Die Tests eines Mutanten laufen im callr-Kindprozess; ein gesunder Worker
# rechnet je Mutant nur Sekunden selbst (Kopieren, Rückgabe, Aufräumen). Rechnet ein Worker
# MUT_WATCH_SECONDS lang ohne Kindprozess zu mindestens MUT_WATCH_CPU Prozent, hängt er in diesem
# Rahmencode: Die Wache protokolliert Zustand, Arbeitsordner und Mutation, beendet ihn (TERM, nach 15 s
# KILL) und zählt die Maßnahme in watch.json neben dem Bericht. muttest führt den Mutanten danach als
# RuntimeError, außerhalb des Scores. Höchstens MUT_WATCH_MAXKILL Maßnahmen. Endet der Steuerprozess,
# auch von außen, beendet die Wache übrig gebliebene Worker samt Kindprozessen.
#
# Aufruf: mut-watch.sh <PID des Steuerprozesses> <Paketkopie> <Berichtsordner>
# Umgebung: MUT_WATCH_SECONDS, MUT_WATCH_CPU (Vorgabe 90), MUT_WATCH_MAXKILL (Vorgabe 5);
# MUT_WATCH_STEP nur für Selbsttests (Vorgabe ein Zehntel des Fensters, 1 bis 60 s).
set -u

ctrl="${1:?Aufruf: mut-watch.sh <Steuerprozess> <Paketkopie> <Berichtsordner>}"
stage="${2:?Paketkopie fehlt}"
report_dir="${3:?Berichtsordner fehlt}"
window="${MUT_WATCH_SECONDS:-}"
thresh="${MUT_WATCH_CPU:-90}"
maxkill="${MUT_WATCH_MAXKILL:-5}"
step="${MUT_WATCH_STEP:-}"
say() { printf 'mut-watch: %s\n' "$*"; }
for value in "$ctrl" "$window" "$thresh" "$maxkill" ${step:+"$step"}; do
  case "$value" in ''|*[!0-9]*) say "ungültiger Wert: '$value'" >&2; exit 2 ;; esac
done
if [ -z "$step" ]; then
  step=$((window / 10))
  [ "$step" -ge 1 ] || step=1
  [ "$step" -le 60 ] || step=60
fi

pg="$(ps -o pgid= -p "$ctrl" 2>/dev/null | tr -d ' ')"
[ -n "$pg" ] || { say "Steuerprozess $ctrl läuft nicht; Wache endet"; exit 0; }
tck="$(getconf CLK_TCK)"
started="$(date +%s)"
kills=0
nap=""
declare -A t0=() c0=()

workers() { pgrep -g "$pg" -f 'mirai::daemon\(' 2>/dev/null || true; }

# utime + stime in Ticks; Felder 14 und 15 von /proc/<pid>/stat, gezählt nach "(comm)".
ticks() {
  local stat rest
  stat="$(cat "/proc/$1/stat" 2>/dev/null)" || return 1
  rest="${stat##*) }"
  # shellcheck disable=SC2086
  set -- $rest
  echo $(( ${12} + ${13} ))
}

terminate() {
  local pid="$1"
  kill -TERM "$pid" 2>/dev/null || return 0
  for _ in $(seq 1 15); do
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 1
  done
  kill -KILL "$pid" 2>/dev/null || true
}

record() {
  mkdir -p "$report_dir"
  printf '{"killed_workers":%s}\n' "$kills" > "$report_dir/watch.json.tmp" \
    && mv -f "$report_dir/watch.json.tmp" "$report_dir/watch.json"
}

# Befunde vor dem Beenden. Die älteste Mutantenkopie seit dem Start der Wache gehört zum hängenden
# Mutanten; fertige Kopien löscht muttest.
forensics() {
  local w="$1" tmp="${TMPDIR:-/tmp}" copy="" t d r b
  say "  Zustand: $(grep -E '^(State|VmRSS|VmSwap)' "/proc/$w/status" 2>/dev/null | tr -s '\t ' ' ' | paste -sd ';' -)"
  say "  Arbeitsordner: $(readlink "/proc/$w/cwd" 2>/dev/null || echo '?')"
  while read -r t d; do
    [ "${t%.*}" -ge "$started" ] || continue
    [ -d "$d/R" ] || continue
    copy="$d"
    break
  done < <(find "$tmp" -mindepth 2 -maxdepth 2 -type d -path "$tmp/Rtmp*/*" -printf '%T@ %p\n' 2>/dev/null | sort -n)
  if [ -z "$copy" ]; then
    say "  keine Mutantenkopie gefunden"
    return 0
  fi
  say "  Mutantenkopie: $copy"
  for r in "$copy"/R/*.[Rr]; do
    [ -f "$r" ] || continue
    b="$(basename "$r")"
    [ -f "$stage/R/$b" ] || continue
    cmp -s "$stage/R/$b" "$r" && continue
    say "  Mutation in R/$b:"
    diff -U0 "$stage/R/$b" "$r" 2>/dev/null | sed -n '3,8p' | sed 's/^/      /'
  done
}

trap '[ -z "$nap" ] || kill "$nap" 2>/dev/null; say "beendet: $kills Maßnahmen"; exit 0' TERM INT
say "aktiv: Fenster ${window}s, ab ${thresh} % CPU ohne Kindprozess, höchstens $maxkill Maßnahmen (Steuerprozess $ctrl)"
while :; do
  if ! kill -0 "$ctrl" 2>/dev/null; then
    left="$(workers)"
    for w in $left; do
      for child in $(pgrep -P "$w" 2>/dev/null); do kill -TERM "$child" 2>/dev/null; done
      terminate "$w"
    done
    say "Steuerprozess $ctrl beendet; übrige Worker beendet: $(wc -w <<<"$left"); $kills Maßnahmen"
    exit 0
  fi
  now="$(date +%s)"
  for w in $(workers); do
    c="$(ticks "$w")" || continue
    if [ -z "${t0[$w]:-}" ]; then
      t0[$w]="$now"
      c0[$w]="$c"
      continue
    fi
    dt=$((now - t0[$w]))
    [ "$dt" -ge "$window" ] || continue
    pct=$(( (c - c0[$w]) * 100 / (tck * dt) ))
    if [ "$pct" -ge "$thresh" ] && [ -z "$(pgrep -P "$w" 2>/dev/null)" ]; then
      if [ "$kills" -ge "$maxkill" ]; then
        say "Worker $w rechnet zu ${pct} % ohne Kindprozess; höchstens $maxkill Maßnahmen erreicht, keine Maßnahme"
      else
        say "Worker $w rechnet seit ${dt}s zu ${pct} % ohne Kindprozess: hängt im Rahmencode, wird beendet"
        forensics "$w"
        terminate "$w"
        kills=$((kills + 1))
        record
        say "Worker $w beendet (Maßnahme $kills); muttest führt seinen Mutanten als RuntimeError"
      fi
    fi
    t0[$w]="$now"
    c0[$w]="$c"
  done
  sleep "$step" &
  nap=$!
  wait "$nap"
  nap=""
done
