#!/usr/bin/env bash
# T-11: Betrieb ab 1.2.0, nach Befunden aus dem Einsatz. Status zu Beginn jeder Modellphase und jedes
# Gate-Laufs und nach Laufende (im Einsatz zeigte er die vorige Phase und nach Laufende einen
# Meilenstein in Arbeit); Leerlauf und harte Grenze einer Modellphase: Halt mit NEEDS_HUMAN ohne
# Rollback und ohne Retry, auch wenn das Log ein Transportmuster trägt (im Einsatz galt eine
# Zeitüberschreitung als Transportfehler); Mutation nur im Gate-Lauf vor dem Review
# (MUT_ONLY_BEFORE_REVIEW), mit und ohne QA und bei rein error endendem Lauf vor QA.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

CASE_ROOT="$(new_case_root)"
trap 'cleanup_case "$CASE_ROOT"' EXIT

run_orchestrator() {
  local repo="$1" log_file="$2" name
  name="$(basename "$(dirname "$repo")")"
  shift 2
  set +e
  (
    cd "$repo"
    PATH="$repo/tests/template/fixtures/fake-bin:$PATH" \
      FAKE_NOTIFY_LOG="$CASE_ROOT/$name-notify.log" "$@" bash orchestrator/orchestrate.sh
  ) > "$log_file" 2>&1
  LAST_RC=$?
  set -e
}
fail() { echo "T-11 FAIL: $*" >&2; exit 1; }

# 1. Status: Die Builder-Attrappe liest summary.json während 40-build, ein Fixture-Gate während der
#    Gates. Nach „Lauf beendet“ (MAX_MS_PER_RUN=1) ist M1 offen, nicht in Arbeit.
STATUS_REPO="$CASE_ROOT/status/repo"
mkdir -p "$(dirname "$STATUS_REPO")"
prepare_orchestrator_case T2 "$STATUS_REPO"
cat > "$STATUS_REPO/orchestrator/gates.d/05-status.sh" <<'EOF'
#!/usr/bin/env bash
echo "status-gate: phase=$(jq -r .phase "$ORCH/state/summary.json")"
EOF
chmod +x "$STATUS_REPO/orchestrator/gates.d/05-status.sh"
git -C "$STATUS_REPO" add --chmod=+x orchestrator/gates.d/05-status.sh
git -C "$STATUS_REPO" commit -qm 'fixture: status gate'
printf '%s\n' ACCEPTANCE_STATUS_PROBE=1 MAX_MS_PER_RUN=1 >> "$STATUS_REPO/orchestrator/config.env"
run_orchestrator "$STATUS_REPO" "$CASE_ROOT/status.log" env
[ "$LAST_RC" = 0 ] || fail "status rc=$LAST_RC"
(
  cd "$STATUS_REPO"
  test "$(cat src/M0-status-seen.txt)" = 40-build
  grep -F 'status-gate: phase=gates' orchestrator/state/M0/gate-status.log >/dev/null
  grep -F 'Lauf beendet.' "$CASE_ROOT/status.log" >/dev/null
  grep -F '| M0 |' STATUS.md | grep -F '| ✅ |' >/dev/null
  grep -F '| M1 |' STATUS.md | grep -F '| ⬜ | offen |' >/dev/null
  ! grep -F '🔨' STATUS.md
  test "$(sed -n 's/^`\([^`]*\)`.*/\1/p' STATUS.md)" = '▓░'
  jq -e '.phase=="done" and .needs_human==false' orchestrator/state/summary.json >/dev/null
)

# 2. Leerlauf und harte Grenze. Jeder Fall läuft im T2-Szenario; die Probe greift in 40-build.
phase_case() {
  local name="$1" probe="$2" repo
  shift 2
  repo="$CASE_ROOT/$name/repo"
  mkdir -p "$(dirname "$repo")"
  prepare_orchestrator_case T2 "$repo"
  printf '%s\n' "ACCEPTANCE_IDLE_PROBE=$probe" "$@" >> "$repo/orchestrator/config.env"
  run_orchestrator "$repo" "$CASE_ROOT/$name.log" env
  CASE_REPO="$repo"
}
halted_without_rollback() {
  local name="$1" cause="$2" snapshot
  [ "$LAST_RC" = 2 ] || fail "$name rc=$LAST_RC"
  grep -F "HALT: Modellphase builder/40-build (M0 r1, Versuch 1) beendet, $cause" "$CASE_ROOT/$name.log" >/dev/null \
    || fail "$name ohne erwartete HALT-Zeile"
  ! grep -F 'Transportfehler builder/40-build' "$CASE_ROOT/$name.log" >/dev/null || fail "$name wurde als Transportfehler wiederholt"
  ! grep -F 'FATAL' "$CASE_ROOT/$name.log" >/dev/null || fail "$name endete mit FATAL statt HALT"
  (
    cd "$CASE_REPO"
    test -z "$(find orchestrator/logs -maxdepth 1 -name 'M0-40-build-r1-a2-*.log' -print -quit)"
    test ! -e orchestrator/state/M0/5-built.done
    test ! -e orchestrator/.lock
    jq -e --arg cause "$cause" '.phase=="40-build" and .needs_human==true and .exit==2 and (.reason|contains($cause))' \
      orchestrator/state/summary.json >/dev/null
  )
  grep -Fx needs_human "$CASE_ROOT/$name-notify.log" >/dev/null || fail "$name ohne NEEDS_HUMAN"
  # Die Sicherung der Phase bleibt zur Sichtung erhalten; das Log nennt sie.
  snapshot="$(grep -o '/tmp/harness-model-baseline\.[0-9]*\.[A-Za-z0-9]*' "$CASE_ROOT/$name.log" | head -n 1)"
  [ -n "$snapshot" ] && [ -d "$snapshot/files" ] || fail "$name: Sicherung fehlt ($snapshot)"
  rm -rf -- "$snapshot"
}
phase_case idle-silent silent PHASE_IDLE_TIMEOUT=3
halted_without_rollback idle-silent 'ohne Aktivität seit 3s'
(
  # Kein Rollback: Was die Rolle vor dem Hänger schrieb, steht zur Sichtung im Arbeitsbaum.
  cd "$CASE_REPO"
  test -f src/idle-partial.txt
  git status --porcelain --untracked-files=all | grep -F 'src/idle-partial.txt' >/dev/null
)
! pgrep -f 'sleep 31' >/dev/null || fail 'idle-silent: Modellprozess läuft noch'
phase_case idle-hard chatty PHASE_TIMEOUT=4 PHASE_IDLE_TIMEOUT=0
halted_without_rollback idle-hard 'harte Grenze PHASE_TIMEOUT=4s erreicht'
grep -F 'fake-model: tick' "$(find "$CASE_REPO/orchestrator/logs" -maxdepth 1 -name 'M0-40-build-r1-a1-*.log' -print -quit)" >/dev/null
# rc 124 mit Transportmuster im Log ist kein Transportfehler mehr.
phase_case idle-transport transport PHASE_TIMEOUT=4 PHASE_IDLE_TIMEOUT=0
halted_without_rollback idle-transport 'harte Grenze PHASE_TIMEOUT=4s erreicht'
grep -F 'HTTP 503 temporarily unavailable' "$(find "$CASE_REPO/orchestrator/logs" -maxdepth 1 -name 'M0-40-build-r1-a1-*.log' -print -quit)" >/dev/null
! pgrep -f 'sleep 32' >/dev/null || fail 'idle-transport: Modellprozess läuft noch'
# Ohne timeout-Programm setzt die Aufsicht die harte Grenze selbst durch: PATH mit allen Programmen
# außer timeout.
NOBIN="$CASE_ROOT/no-timeout-bin"
mkdir -p "$NOBIN"
for tool in /usr/bin/* /bin/*; do
  name="$(basename "$tool")"
  [ "$name" != timeout ] || continue
  [ -e "$NOBIN/$name" ] || [ -L "$NOBIN/$name" ] || ln -s "$tool" "$NOBIN/$name"
done
PATH="$NOBIN" command -v timeout >/dev/null && fail 'timeout ist im Ersatz-PATH noch sichtbar'
# config.env wird nach dem cd in die Repo-Wurzel gelesen; $PWD bleibt deshalb wörtlich stehen.
# shellcheck disable=SC2016
phase_case idle-hard-nobin chatty PHASE_TIMEOUT=4 PHASE_IDLE_TIMEOUT=0 \
  'PATH="$PWD/tests/template/fixtures/fake-bin:'"$NOBIN"'"'
halted_without_rollback idle-hard-nobin 'harte Grenze PHASE_TIMEOUT=4s erreicht'
# Eine Rolle, die laufend Dateien ändert, ist nicht im Leerlauf.
phase_case idle-active active PHASE_IDLE_TIMEOUT=2
[ "$LAST_RC" = 0 ] || fail "idle-active rc=$LAST_RC"
! grep -F 'HALT:' "$CASE_ROOT/idle-active.log" >/dev/null || fail 'idle-active wurde gestoppt'
git -C "$CASE_REPO" rev-parse -q --verify refs/tags/done/M1 >/dev/null

# 3. MUT_ONLY_BEFORE_REVIEW im T6-Szenario (aktive QA) mit aktivem 86-mutgate und zählender Attrappe.
mut_case() {
  local name="$1" switch="$2" qa="$3" flaky="${4:-0}" repo
  repo="$CASE_ROOT/$name/repo"
  mkdir -p "$(dirname "$repo")"
  prepare_orchestrator_case T6 "$repo"
  cp "$repo/orchestrator/gates.d/86-mutgate.sh.example" "$repo/orchestrator/gates.d/86-mutgate.sh"
  chmod +x "$repo/orchestrator/gates.d/86-mutgate.sh"
  git -C "$repo" add --chmod=+x orchestrator/gates.d/86-mutgate.sh
  if [ "$flaky" = 1 ]; then
    # Erster Aufruf: Infrastrukturfehler; danach grün. So endet der erste Lauf vor QA rein mit error.
    cat > "$repo/orchestrator/gates.d/15-flaky.sh" <<EOF
#!/usr/bin/env bash
n=\$((\$(cat '$CASE_ROOT/$name-flaky.count' 2>/dev/null || echo 0) + 1))
echo "\$n" > '$CASE_ROOT/$name-flaky.count'
[ "\$n" != 1 ] || { echo "flaky: intentional infrastructure error" >&2; exit 2; }
echo "flaky: pass (call \$n)"
EOF
    chmod +x "$repo/orchestrator/gates.d/15-flaky.sh"
    git -C "$repo" add --chmod=+x orchestrator/gates.d/15-flaky.sh
  fi
  git -C "$repo" commit -qm 'fixture: mutgate'
  cat >> "$repo/orchestrator/config.env" <<EOF
MUT_SCOPE_REGEX='^src/.*\.txt\$'
MUT_REPORT=reports/mutation/mutation.json
MUT_SCORE_MIN=60
MUT_CMD='bash tests/template/fixtures/mutgate/fake-mut.sh'
FAKE_MUT_LOG='$CASE_ROOT/$name-mut.log'
FAKE_MUT_SOURCE=tests/template/fixtures/mutgate/score-62.json
MUT_ONLY_BEFORE_REVIEW=$switch
EOF
  if [ "$qa" = 0 ]; then
    sed -i -e 's/^QA_ENABLED=1$/QA_ENABLED=0/' -e 's/^QA_REQUIRED_FROM=setup$/QA_REQUIRED_FROM=/' \
      "$repo/orchestrator/config.env"
  fi
  : > "$CASE_ROOT/$name-mut.log"
  run_orchestrator "$repo" "$CASE_ROOT/$name.log" env
  [ "$LAST_RC" = 0 ] || { tail -n 30 "$CASE_ROOT/$name.log" >&2; fail "$name rc=$LAST_RC"; }
  for ms in setup kapitel-eins; do
    test -f "$repo/orchestrator/state/$ms/8-done.done" || fail "$name: $ms nicht fertig"
    ! jq -e 'has("mutation_deferred")' "$repo/orchestrator/state/$ms/gates.json" >/dev/null \
      || fail "$name: letzter Gate-Lauf von $ms hat die Mutation zurückgestellt"
  done
  MUT_CASE_REPO="$repo"
  MUT_CASE_LOG="$CASE_ROOT/$name-mut.log"
}
# gates.json des n-ten Gate-Commits eines Meilensteins (1 = erster Lauf der Runde).
gates_at() {
  local repo="$1" ms="$2" n="$3" commit
  commit="$(git -C "$repo" log --reverse --format=%H --grep="^orch($ms): gates r1 " | sed -n "${n}p")"
  git -C "$repo" show "$commit:orchestrator/state/$ms/gates.json"
}
calls() { grep -c "$2" "$1" || true; }

mut_case mut-off '' 1
# Schalter aus (wie 1.1.1): vor und nach QA je ein voller Mutationslauf.
[ "$(calls "$MUT_CASE_LOG" '^call prerun=0 files=src/setup.txt$')" = 2 ] || fail 'mut-off: setup nicht zweimal voll'
[ "$(calls "$MUT_CASE_LOG" 'prerun=1')" = 0 ] || fail 'mut-off: Vorlauf allein ohne Schalter'

mut_case mut-on 1 1
# Schalter an: vor QA nur der Vorlauf, nach QA der volle Lauf; das Review sieht den vollen.
for ms in setup kapitel-eins; do
  [ "$(calls "$MUT_CASE_LOG" "^call prerun=1 files=src/$ms.txt\$")" = 1 ] || fail "mut-on: $ms ohne Vorlauf allein"
  [ "$(calls "$MUT_CASE_LOG" "^call prerun=0 files=src/$ms.txt\$")" = 1 ] || fail "mut-on: $ms nicht genau einmal voll"
  gates_at "$MUT_CASE_REPO" "$ms" 1 | jq -e '.mutation_deferred==true and (.summaries.mutgate|startswith("mutgate: zurückgestellt"))' >/dev/null \
    || fail "mut-on: erster Gate-Lauf von $ms nicht zurückgestellt"
  gates_at "$MUT_CASE_REPO" "$ms" 2 | jq -e '(has("mutation_deferred")|not) and (.summaries.mutgate|startswith("mutgate: pass (score=62.5"))' >/dev/null \
    || fail "mut-on: Gate-Lauf nach QA von $ms ohne gerechnete Mutation"
done

mut_case mut-on-noqa 1 0
# Ohne QA folgt kein Lauf nach QA: Die Mutation rechnet im ersten und einzigen Lauf.
[ "$(calls "$MUT_CASE_LOG" '^call ')" = 2 ] || fail 'mut-on-noqa: nicht genau ein Lauf je Meilenstein'
[ "$(calls "$MUT_CASE_LOG" 'prerun=1')" = 0 ] || fail 'mut-on-noqa: zurückgestellt ohne QA'

mut_case mut-on-error 1 1 1
# Erster Lauf vor QA rein error: kein QA und kein Lauf nach QA folgen, der Verifier rechnet die Mutation
# im selben Lauf nach; das Review dieses Laufs sieht sie. Die Infra-Wiederholung läuft dann mit QA.
gates_at "$MUT_CASE_REPO" setup 1 | jq -e '.result=="error" and (has("mutation_deferred")|not)
  and (.summaries.mutgate|startswith("mutgate: pass (score=62.5"))' >/dev/null || fail 'mut-on-error: Mutation nicht nachgeholt'
diff -u <(printf '%s\n' 'call prerun=1 files=src/setup.txt' 'call prerun=0 files=src/setup.txt' \
  'call prerun=1 files=src/setup.txt' 'call prerun=0 files=src/setup.txt') <(grep 'files=src/setup.txt$' "$MUT_CASE_LOG") \
  || fail 'mut-on-error: Reihenfolge der Mutationsaufrufe'
grep -F 'Gate error für setup: Infrastruktur-Wiederholung 1/2' "$CASE_ROOT/mut-on-error.log" >/dev/null
test -f "$MUT_CASE_REPO/orchestrator/state/setup/qa-r1.done"

printf 'T-11 evidence status: %s; %s\n' "$(cat "$STATUS_REPO/src/M0-status-seen.txt")" \
  "$(grep -F '| M1 |' "$STATUS_REPO/STATUS.md")"
for evidence in idle-silent idle-hard idle-transport idle-hard-nobin; do
  printf 'T-11 evidence %s: ' "$evidence"
  grep -m1 -F 'HALT:' "$CASE_ROOT/$evidence.log" | cut -c1-200
done
for evidence in mut-off mut-on mut-on-noqa mut-on-error; do
  printf 'T-11 evidence %s: %s\n' "$evidence" "$(paste -sd ';' "$CASE_ROOT/$evidence-mut.log")"
done
echo 'T-11 PASS: status=phase-start,gates,run-end-open idle=halt,no-rollback,no-retry hard-limit=halt,also-without-timeout-binary transport-pattern+124=no-retry active=not-idle mut-only-before-review=off,on,no-qa,pure-error'
