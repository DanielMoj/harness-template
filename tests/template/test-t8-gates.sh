#!/usr/bin/env bash
# T-8: infrastructure-error semantics and executable example-gate fixtures.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

CASE_ROOT="$(new_case_root)"
trap 'cleanup_case "$CASE_ROOT"' EXIT

ERROR_REPO="$CASE_ROOT/error-loop/repo"
mkdir -p "$(dirname "$ERROR_REPO")"
prepare_orchestrator_case TERROR "$ERROR_REPO"
set +e
(
  cd "$ERROR_REPO"
  PATH="$ERROR_REPO/tests/template/fixtures/fake-bin:$PATH" \
    FAKE_NOTIFY_LOG="$CASE_ROOT/error-notify.log" bash orchestrator/orchestrate.sh
) > "$CASE_ROOT/error-loop.log" 2>&1
error_loop_rc=$?
set -e
[ "$error_loop_rc" = 3 ]
(
  cd "$ERROR_REPO"
  test -f orchestrator/state/M0/parked
  grep -F 'Infrastruktur (Gate error)' orchestrator/state/M0/parked >/dev/null
  test ! -e orchestrator/state/M0/round
  test ! -e orchestrator/state/M0/5c-rebuild.done
  ! find orchestrator/state/M0 -maxdepth 1 -name 'rework-r*.done' -print -quit | grep -q .
  for attempt in 0 1 2; do
    test -f "orchestrator/state/M0/gates-r1-infra$attempt.done"
  done
  jq -e '.phase=="parked" and .round==1 and .needs_human==true and .exit==3' \
    orchestrator/state/summary.json >/dev/null
)
[ "$(grep -c 'Infrastruktur-Wiederholung' "$CASE_ROOT/error-loop.log")" = 2 ]
! grep -Eq '60-rework|62-rebuild|REBUILD M0' "$CASE_ROOT/error-loop.log"

MUT_REPO="$CASE_ROOT/mutgate/repo"
materialize_tree "$MUT_REPO"
mkdir -p "$MUT_REPO/src"
printf 'export const value = 1;\n' > "$MUT_REPO/src/core.js"
init_fixture_repo "$MUT_REPO"
MUT_BASE="$(git -C "$MUT_REPO" rev-parse HEAD)"
printf 'export const changed = 2;\n' >> "$MUT_REPO/src/core.js"
mkdir -p "$MUT_REPO/orchestrator/state/M0" "$MUT_REPO/orchestrator/handoff/M0"
cat > "$MUT_REPO/orchestrator/config.env" <<'EOF'
MUT_SCOPE_REGEX='^src/.*\.js$'
MUT_REPORT=reports/mutation/mutation.json
MUT_SCORE_MIN=65
MUT_SCORE_FLOOR=50
MUT_RATCHET_TOL=2
MUT_CMD='mkdir -p reports/mutation && cp tests/template/fixtures/mutgate/pass.json reports/mutation/mutation.json'
EOF
(
  cd "$MUT_REPO"
  ORCH="$MUT_REPO/orchestrator" REPO_ROOT="$MUT_REPO" MILESTONE=M0 ROUND=1 BASE_SHA="$MUT_BASE" \
    bash orchestrator/gates.d/86-mutgate.sh.example
) > "$CASE_ROOT/mut-pass.log" 2>&1
grep -F 'mutgate: pass' "$CASE_ROOT/mut-pass.log" >/dev/null

printf '90\n' > "$MUT_REPO/orchestrator/state/mut-baseline"
sed -i 's#pass.json#ratchet-fail.json#' "$MUT_REPO/orchestrator/config.env"
set +e
(
  cd "$MUT_REPO"
  ORCH="$MUT_REPO/orchestrator" REPO_ROOT="$MUT_REPO" MILESTONE=M0 ROUND=1 BASE_SHA="$MUT_BASE" \
    bash orchestrator/gates.d/86-mutgate.sh.example
) > "$CASE_ROOT/mut-ratchet.log" 2>&1
mut_ratchet_rc=$?
set -e
[ "$mut_ratchet_rc" = 1 ]
grep -F 'mutgate: fail' "$CASE_ROOT/mut-ratchet.log" >/dev/null

sed -i "s#^MUT_CMD=.*#MUT_CMD='exit 127'#" "$MUT_REPO/orchestrator/config.env"
set +e
(
  cd "$MUT_REPO"
  ORCH="$MUT_REPO/orchestrator" REPO_ROOT="$MUT_REPO" MILESTONE=M0 ROUND=1 BASE_SHA="$MUT_BASE" \
    bash orchestrator/gates.d/86-mutgate.sh.example
) > "$CASE_ROOT/mut-error.log" 2>&1
mut_error_rc=$?
set -e
[ "$mut_error_rc" = 2 ]
grep -F 'Werkzeug starb vor der Mutation' "$CASE_ROOT/mut-error.log" >/dev/null

TRACE_REPO="$CASE_ROOT/trace/repo"
materialize_tree "$TRACE_REPO"
mkdir -p "$TRACE_REPO/docs" "$TRACE_REPO/tests/acceptance" \
  "$TRACE_REPO/orchestrator/handoff/M0"
printf '%s\n' '- K-TRACE-1: The fixture trace is exact.' > "$TRACE_REPO/docs/trace-spec.md"
cat > "$TRACE_REPO/orchestrator/milestones.json" <<'EOF'
[{"id":"M0","title":"Trace fixture","criteriaRef":["K-TRACE-1"],"deps":[],"effort":"low"}]
EOF
cat > "$TRACE_REPO/orchestrator/handoff/M0/CRITERIA.json" <<'EOF'
{"criteria":[{"id":"K-TRACE-1","quote":"- K-TRACE-1: The fixture trace is exact.","source":"docs/trace-spec.md"}],"open":[]}
EOF
printf '%s\n' '# K-TRACE-1' 'test -s docs/trace-spec.md' > "$TRACE_REPO/tests/acceptance/trace.sh"
init_fixture_repo "$TRACE_REPO"
TRACE_BASE="$(git -C "$TRACE_REPO" rev-parse HEAD)"
(
  cd "$TRACE_REPO"
  ORCH="$TRACE_REPO/orchestrator" REPO_ROOT="$TRACE_REPO" MILESTONE=M0 ROUND=1 BASE_SHA="$TRACE_BASE" \
    bash orchestrator/gates.d/70-trace.sh.example
) > "$CASE_ROOT/trace.log" 2>&1
grep -F 'trace: alle Kriterien sind wörtlich und beidseitig verknüpft' "$CASE_ROOT/trace.log" >/dev/null

GOLDEN_REPO="$CASE_ROOT/golden/repo"
materialize_tree "$GOLDEN_REPO"
mkdir -p "$GOLDEN_REPO/tests/golden"
printf 'old\n' > "$GOLDEN_REPO/tests/golden/value.txt"
init_fixture_repo "$GOLDEN_REPO"
GOLDEN_BASE="$(git -C "$GOLDEN_REPO" rev-parse HEAD)"
printf 'new\n' > "$GOLDEN_REPO/tests/golden/value.txt"
set +e
(
  cd "$GOLDEN_REPO"
  ORCH="$GOLDEN_REPO/orchestrator" REPO_ROOT="$GOLDEN_REPO" MILESTONE=M0 ROUND=1 BASE_SHA="$GOLDEN_BASE" \
    bash orchestrator/gates.d/87-golden-adr.sh.example
) > "$CASE_ROOT/golden-fail.log" 2>&1
golden_fail_rc=$?
set -e
[ "$golden_fail_rc" = 1 ]
mkdir -p "$GOLDEN_REPO/docs/decisions"
printf '# ADR fixture\n' > "$GOLDEN_REPO/docs/decisions/ADR-fixture.md"
git -C "$GOLDEN_REPO" add docs/decisions/ADR-fixture.md
(
  cd "$GOLDEN_REPO"
  ORCH="$GOLDEN_REPO/orchestrator" REPO_ROOT="$GOLDEN_REPO" MILESTONE=M0 ROUND=1 BASE_SHA="$GOLDEN_BASE" \
    bash orchestrator/gates.d/87-golden-adr.sh.example
) > "$CASE_ROOT/golden-pass.log" 2>&1
grep -F 'Änderung und ADR liegen im selben Meilenstein' "$CASE_ROOT/golden-pass.log" >/dev/null

RC5_REPO="$CASE_ROOT/rc5/repo"
materialize_tree "$RC5_REPO"
cat > "$RC5_REPO/orchestrator/gates.d/10-rc5.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
source "$ORCH/gates.d/_lib.sh"
gate_load_config
gate_run_configured TEST_CMD rc5
EOF
chmod +x "$RC5_REPO/orchestrator/gates.d/10-rc5.sh"
printf "TEST_CMD='exit 5'\n" > "$RC5_REPO/orchestrator/config.env"
init_fixture_repo "$RC5_REPO"
set +e
(cd "$RC5_REPO" && ROUND=1 bash orchestrator/verifier.sh M0) > "$CASE_ROOT/rc5.log" 2>&1
rc5_rc=$?
set -e
[ "$rc5_rc" = 1 ]
jq -e '.result=="fail" and .gates.rc5=="fail"' \
  "$RC5_REPO/orchestrator/state/M0/gates.json" >/dev/null

TERRITORY_REPO="$CASE_ROOT/territory-gate/repo"
materialize_tree "$TERRITORY_REPO"
init_fixture_repo "$TERRITORY_REPO"
TERRITORY_BASE="$(git -C "$TERRITORY_REPO" rev-parse HEAD)"
mkdir -p "$TERRITORY_REPO/src" "$TERRITORY_REPO/orchestrator/state/M0"
printf 'phase change\n' > "$TERRITORY_REPO/src/change.txt"
printf '2026-08-06T00:00:00+02:00\tbuilder\t40-build\t1\t%s\n' "$TERRITORY_BASE" \
  > "$TERRITORY_REPO/orchestrator/state/M0/territory-ok"
(
  cd "$TERRITORY_REPO"
  git add -A
  git commit -qm 'fixture: model phase'
)
(
  cd "$TERRITORY_REPO"
  ORCH="$TERRITORY_REPO/orchestrator" REPO_ROOT="$TERRITORY_REPO" MILESTONE=M0 ROUND=1 \
    bash orchestrator/gates.d/82-territory.sh.example
) > "$CASE_ROOT/territory-pass.log" 2>&1
sed -i 's/\t1\t/\t2\t/' "$TERRITORY_REPO/orchestrator/state/M0/territory-ok"
set +e
(
  cd "$TERRITORY_REPO"
  ORCH="$TERRITORY_REPO/orchestrator" REPO_ROOT="$TERRITORY_REPO" MILESTONE=M0 ROUND=1 \
    bash orchestrator/gates.d/82-territory.sh.example
) > "$CASE_ROOT/territory-stale.log" 2>&1
territory_stale_rc=$?
set -e
[ "$territory_stale_rc" = 1 ]

# 1.2.0: 86-mutgate mit einer MUT_CMD-Attrappe, die jeden Aufruf zählt.
M2_REPO="$CASE_ROOT/mutgate2/repo"
materialize_tree "$M2_REPO"
mkdir -p "$M2_REPO/src" "$M2_REPO/tests/unit"
printf 'export const value = 1;\n' > "$M2_REPO/src/core.js"
printf 'export const other = 1;\n' > "$M2_REPO/src/other.js"
printf 'data v1\n' > "$M2_REPO/src/data.txt"
printf 'unit test v1\n' > "$M2_REPO/tests/unit/core.test.txt"
init_fixture_repo "$M2_REPO"
M2_BASE="$(git -C "$M2_REPO" rev-parse HEAD)"
printf 'export const changed = 2;\n' >> "$M2_REPO/src/core.js"
mkdir -p "$M2_REPO/orchestrator/state/M0" "$M2_REPO/orchestrator/handoff/M0"
MUT_LOG="$CASE_ROOT/mut-calls.log"
M2_STATE="$M2_REPO/orchestrator/state"
mut2_config() {
  {
    printf '%s\n' "MUT_SCOPE_REGEX='^src/.*\\.js\$'" 'MUT_REPORT=reports/mutation/mutation.json' \
      'MUT_SCORE_MIN=65' 'MUT_SCORE_FLOOR=50' 'MUT_RATCHET_TOL=2' \
      "MUT_CMD='bash tests/template/fixtures/mutgate/fake-mut.sh'" "FAKE_MUT_LOG='$MUT_LOG'" \
      'FAKE_MUT_SOURCE=tests/template/fixtures/mutgate/score-62.json'
    printf '%s\n' "$@"
  } > "$M2_REPO/orchestrator/config.env"
}
mut2_run() {
  local name="$1"
  shift
  : > "$MUT_LOG"
  set +e
  (
    cd "$M2_REPO"
    env ORCH="$M2_REPO/orchestrator" REPO_ROOT="$M2_REPO" MILESTONE=M0 ROUND=1 BASE_SHA="$MUT2_BASE" "$@" \
      bash orchestrator/gates.d/86-mutgate.sh.example
  ) > "$CASE_ROOT/$name.log" 2>&1
  MUT2_RC=$?
  set -e
  MUT2_CALLS="$(grep -c '^call ' "$MUT_LOG" || true)"
}
mut2_expect() {
  local name="$1" rc="$2" calls="$3" text="$4"
  [ "$MUT2_RC" = "$rc" ] && [ "$MUT2_CALLS" = "$calls" ] && grep -Fq -- "$text" "$CASE_ROOT/$name.log" \
    || { echo "T-8 FAIL: $name rc=$MUT2_RC Aufrufe=$MUT2_CALLS (erwartet rc=$rc, $calls, '$text')" >&2; cat "$CASE_ROOT/$name.log" >&2; exit 1; }
}
MUT2_BASE="$M2_BASE"

# Roter unmutierter Vorlauf: fail mit Testnamen, ohne Flake-Rerun; rc 3 ohne unmutated.json bleibt error.
mut2_config 'FAKE_MUT_MODE=red'
mut2_run mut2-red
mut2_expect mut2-red 1 1 'mutgate: fail (unmutierter Vorlauf rot, kein Mutant gelaufen; 1 Tests: tests/unit/test-a.R: a fails [fehlgeschlagen])'
mut2_config 'FAKE_MUT_MODE=red-empty'
mut2_run mut2-red-empty
mut2_expect mut2-red-empty 2 1 'Werkzeug starb vor der Mutation (rc=3'

# Flake-Rerun: leer wie bis 1.1.1 (immer einer), sonst nur bis MUT_FLAKE_MARGIN Punkte unter der Schwelle.
mut2_config
mut2_run mut2-flake-default
mut2_expect mut2-flake-default 1 2 'genau ein Flake-Rerun'
mut2_config 'MUT_FLAKE_MARGIN=0'
mut2_run mut2-flake-off
mut2_expect mut2-flake-off 1 1 '2.50 Punkte unter der Schwelle, mehr als MUT_FLAKE_MARGIN=0, ohne Flake-Rerun'
mut2_config 'MUT_FLAKE_MARGIN=5'
mut2_run mut2-flake-near
mut2_expect mut2-flake-near 1 2 'mutgate: fail (score=62.50 required=65'
mut2_config 'MUT_FLAKE_MARGIN=5' 'MUT_SCORE_MIN=82.5'
mut2_run mut2-flake-far
mut2_expect mut2-flake-far 1 1 '20.00 Punkte unter der Schwelle, mehr als MUT_FLAKE_MARGIN=5, ohne Flake-Rerun'
mut2_config 'MUT_FLAKE_MARGIN=abc'
mut2_run mut2-flake-bad
mut2_expect mut2-flake-bad 2 0 'MUT_FLAKE_MARGIN muss leer oder eine Zahl ab 0 sein: abc'
# Hat die Wache Worker beendet (watch.json neben dem Bericht), nennt es der Kurzbefund.
mut2_config 'MUT_SCORE_MIN=60' 'FAKE_MUT_WATCH=2'
mut2_run mut2-watch-note
mut2_expect mut2-watch-note 0 1 'floor=50; Wache beendete 2 hängende Worker, deren Mutanten zählen nicht)'
rm -f "$M2_STATE/mut-baseline"

# Übernahme (MUT_REUSE_PATHS): gleiche Eingaben wie beim letzten bestandenen Lauf rechnen nicht neu.
rm -f "$M2_STATE/mut-baseline" "$M2_STATE/mut-reuse.json"
mut2_config 'MUT_SCORE_MIN=60' "MUT_REUSE_PATHS='src tests/unit'"
mut2_run mut2-reuse-1
mut2_expect mut2-reuse-1 0 1 'mutgate: pass (score=62.5 required=60'
jq -e '.milestone=="M0" and .round==1 and .detected==5 and (.survivors|length)==3 and (.key|length)==64' \
  "$M2_STATE/mut-reuse.json" >/dev/null
mut2_run mut2-reuse-2
mut2_expect mut2-reuse-2 0 0 'mutgate: pass (übernommen aus M0 r1'
grep -F 'mutgate: überlebend src/core.js:6 ArithmeticOperator' "$CASE_ROOT/mut2-reuse-2.log" >/dev/null
printf 'data v2\n' > "$M2_REPO/src/data.txt"
mut2_run mut2-reuse-data
mut2_expect mut2-reuse-data 0 1 'mutgate: pass (score=62.5'
printf 'unit test v2\n' > "$M2_REPO/tests/unit/core.test.txt"
mut2_run mut2-reuse-test
mut2_expect mut2-reuse-test 0 1 'mutgate: pass (score=62.5'
mut2_config 'MUT_SCORE_MIN=60' "MUT_REUSE_PATHS='src tests/unit'" 'MUT_WORKERS=2'
mut2_run mut2-reuse-setting
mut2_expect mut2-reuse-setting 0 1 'mutgate: pass (score=62.5'
mut2_run mut2-reuse-again
mut2_expect mut2-reuse-again 0 0 'übernommen'
printf '%s\n' '{"approved":[{"file":"src/core.js","mutator":"ArithmeticOperator","line":6}]}' \
  > "$M2_REPO/orchestrator/handoff/M0/MUT-EQUIV-APPROVED.json"
mut2_run mut2-reuse-approval
mut2_expect mut2-reuse-approval 0 0 'mutgate: pass (übernommen aus M0 r1'
grep -F 'score=71.43' "$CASE_ROOT/mut2-reuse-approval.log" >/dev/null
rm -f "$M2_REPO/orchestrator/handoff/M0/MUT-EQUIV-APPROVED.json"
# Die Übernahme mit Freigabe hob die Baseline auf 71.43; ohne sie gilt für den Fehlschlag MUT_SCORE_MIN.
jq -e '. == 71.43' "$M2_STATE/mut-baseline" >/dev/null
rm -f "$M2_STATE/mut-baseline"
cp "$M2_STATE/mut-reuse.json" "$CASE_ROOT/reuse-before-fail.json"
mut2_config 'MUT_SCORE_MIN=95' "MUT_REUSE_PATHS='src tests/unit'" 'MUT_WORKERS=2'
mut2_run mut2-reuse-fail
mut2_expect mut2-reuse-fail 1 2 'liegt unter 95; neu gerechnet'
cmp -s "$CASE_ROOT/reuse-before-fail.json" "$M2_STATE/mut-reuse.json"
mut2_config 'MUT_SCORE_MIN=60'
mut2_run mut2-reuse-off-1
mut2_expect mut2-reuse-off-1 0 1 'mutgate: pass (score=62.5'
mut2_run mut2-reuse-off-2
mut2_expect mut2-reuse-off-2 0 1 'mutgate: pass (score=62.5'

# Baseline je Umfang (MUT_BASELINE_SCOPE=files) gegen die globale Vorgabe.
rm -f "$M2_STATE/mut-baseline" "$M2_STATE/mut-baselines.json"
mut2_config 'MUT_BASELINE_SCOPE=files' 'FAKE_MUT_SOURCE=tests/template/fixtures/mutgate/pass.json'
mut2_run mut2-scope-core
mut2_expect mut2-scope-core 0 1 'mutgate: pass (score=100 required=65 baseline=100'
jq -e '."src/core.js"==100' "$M2_STATE/mut-baselines.json" >/dev/null
test ! -e "$M2_STATE/mut-baseline"
git -C "$M2_REPO" add -A
git -C "$M2_REPO" commit -qm 'fixture: core.js geaendert'
MUT2_BASE="$(git -C "$M2_REPO" rev-parse HEAD)"
printf 'export const other = 2;\n' >> "$M2_REPO/src/other.js"
mut2_config 'MUT_BASELINE_SCOPE=files' 'MUT_SCORE_MIN=60'
mut2_run mut2-scope-other
mut2_expect mut2-scope-other 0 1 'mutgate: pass (score=62.5 required=60 baseline=62.5'
jq -e '."src/core.js"==100 and ."src/other.js"==62.5' "$M2_STATE/mut-baselines.json" >/dev/null
mut2_config 'MUT_BASELINE_SCOPE=files' 'FAKE_MUT_SOURCE=tests/template/fixtures/mutgate/ratchet-fail.json' 'MUT_FLAKE_MARGIN=0'
mut2_run mut2-scope-ratchet
mut2_expect mut2-scope-ratchet 1 1 'mutgate: fail (score=25 required=60.50 baseline=62.5'
printf '100\n' > "$M2_STATE/mut-baseline"
mut2_config 'MUT_SCORE_MIN=60' 'MUT_FLAKE_MARGIN=0'
mut2_run mut2-scope-global
mut2_expect mut2-scope-global 1 1 'mutgate: fail (score=62.5 required=98.00 baseline=100'

# Zurückstellung (MUT_ONLY_BEFORE_REVIEW): nur der unmutierte Vorlauf; der Gate-Lauf nach QA rechnet.
rm -f "$M2_STATE/mut-baseline" "$M2_STATE/mut-baselines.json" "$CASE_ROOT/deferred.list"
mut2_config 'MUT_SCORE_MIN=60'
mut2_run mut2-defer GATES_DEFER_MUTATION=1 GATE_MUTATION_DEFERRED_FILE="$CASE_ROOT/deferred.list"
mut2_expect mut2-defer 0 1 'mutgate: zurückgestellt bis zum Gate-Lauf nach QA'
grep -Fxq 'call prerun=1 files=src/other.js' "$MUT_LOG"
grep -Fxq 'orchestrator/gates.d/86-mutgate.sh.example' "$CASE_ROOT/deferred.list"
test ! -e "$M2_REPO/reports/mutation/mutation.json"
test ! -e "$M2_STATE/mut-baseline"
rm -f "$CASE_ROOT/deferred.list"
mut2_config 'MUT_SCORE_MIN=60' 'FAKE_MUT_PRERUN=ignore'
mut2_run mut2-defer-ignored GATES_DEFER_MUTATION=1 GATE_MUTATION_DEFERRED_FILE="$CASE_ROOT/deferred.list"
mut2_expect mut2-defer-ignored 0 1 'mutgate: pass (score=62.5'
test ! -e "$CASE_ROOT/deferred.list"
mut2_config 'FAKE_MUT_MODE=red'
mut2_run mut2-defer-red GATES_DEFER_MUTATION=1 GATE_MUTATION_DEFERRED_FILE="$CASE_ROOT/deferred.list"
mut2_expect mut2-defer-red 1 1 'mutgate: fail (unmutierter Vorlauf rot'
test ! -e "$CASE_ROOT/deferred.list"

# Verifier: Ein Lauf mit zurückgestellter Mutation trägt mutation_deferred; ist er rein error, folgt kein
# Lauf nach QA, und der Verifier rechnet die Mutation im selben Lauf nach.
deferral_verifier_case() {
  local name="$1" other_rc="$2" repo
  repo="$CASE_ROOT/$name/repo"
  materialize_tree "$repo"
  mkdir -p "$repo/src"
  printf 'export const value = 1;\n' > "$repo/src/core.js"
  cp "$repo/orchestrator/gates.d/86-mutgate.sh.example" "$repo/orchestrator/gates.d/86-mutgate.sh"
  printf '#!/usr/bin/env bash\necho "other: rc=%s"\nexit %s\n' "$other_rc" "$other_rc" > "$repo/orchestrator/gates.d/10-other.sh"
  chmod +x "$repo/orchestrator/gates.d/86-mutgate.sh" "$repo/orchestrator/gates.d/10-other.sh"
  {
    printf '%s\n' "MUT_SCOPE_REGEX='^src/.*\\.js\$'" 'MUT_SCORE_MIN=60' "FAKE_MUT_LOG='$MUT_LOG'" \
      "MUT_CMD='bash tests/template/fixtures/mutgate/fake-mut.sh'" \
      'FAKE_MUT_SOURCE=tests/template/fixtures/mutgate/score-62.json'
  } > "$repo/orchestrator/config.env"
  init_fixture_repo "$repo"
  printf 'export const changed = 2;\n' >> "$repo/src/core.js"
  : > "$MUT_LOG"
  set +e
  (cd "$repo" && GATES_DEFER_MUTATION=1 ROUND=1 bash orchestrator/verifier.sh M0) > "$CASE_ROOT/$name.log" 2>&1
  set -e
  VERIFY_CALLS="$(grep -c '^call ' "$MUT_LOG" || true)"
  VERIFY_GATES="$repo/orchestrator/state/M0/gates.json"
}
deferral_verifier_case defer-verifier-pass 0
[ "$VERIFY_CALLS" = 1 ]
jq -e '.mutation_deferred==true and .result=="pass" and (.summaries.mutgate|startswith("mutgate: zurückgestellt"))' \
  "$VERIFY_GATES" >/dev/null
deferral_verifier_case defer-verifier-error 2
[ "$VERIFY_CALLS" = 2 ]
diff -u <(printf '%s\n' 'call prerun=1 files=src/core.js' 'call prerun=0 files=src/core.js') "$MUT_LOG"
jq -e '(has("mutation_deferred")|not) and .result=="error" and .gates.mutgate=="pass"
  and (.summaries.mutgate|startswith("mutgate: pass (score=62.5"))' "$VERIFY_GATES" >/dev/null
grep -F 'zurückgestellte Mutation läuft jetzt' "$CASE_ROOT/defer-verifier-error.log" >/dev/null

# Wache für hängende Mutations-Worker (lib/mut-watch.sh) mit Attrappen-Prozessen: rechnend ohne
# Kindprozess, wartend mit Kindprozess, ruhend. Nur der rechnende hängt im Sinne der Wache.
WATCH_DIR="$CASE_ROOT/watch"
mkdir -p "$WATCH_DIR/stage/R" "$WATCH_DIR/report"
cat > "$WATCH_DIR/launch.sh" <<'EOF'
sleep 300 & echo "ctrl $!" > "$1/pids"
python3 -c 'while True: pass' 'mirai::daemon(busy)' & echo "busy $!" >> "$1/pids"
python3 -c 'while True: pass' 'mirai::daemon(busy2)' & echo "busy2 $!" >> "$1/pids"
python3 -c 'import subprocess; subprocess.run(["sleep", "300"])' 'mirai::daemon(child)' & echo "child $!" >> "$1/pids"
python3 -c 'import time; time.sleep(300)' 'mirai::daemon(idle)' & echo "idle $!" >> "$1/pids"
echo done >> "$1/pids"
wait
EOF
setsid bash "$WATCH_DIR/launch.sh" "$WATCH_DIR" >/dev/null 2>&1 &
for _ in $(seq 1 50); do grep -qx 'done' "$WATCH_DIR/pids" 2>/dev/null && break; sleep 0.1; done
watch_pid() { awk -v n="$1" '$1==n {print $2}' "$WATCH_DIR/pids"; }
alive() { kill -0 "$1" 2>/dev/null; }
W_CTRL="$(watch_pid ctrl)"; W_BUSY="$(watch_pid busy)"; W_BUSY2="$(watch_pid busy2)"
W_CHILD="$(watch_pid child)"; W_IDLE="$(watch_pid idle)"
MUT_WATCH_SECONDS=3 MUT_WATCH_STEP=1 MUT_WATCH_CPU=50 MUT_WATCH_MAXKILL=1 \
  bash "$REPO_ROOT/orchestrator/lib/mut-watch.sh" "$W_CTRL" "$WATCH_DIR/stage" "$WATCH_DIR/report" \
  > "$WATCH_DIR/watch.log" 2>&1 &
W_WATCH=$!
for _ in $(seq 1 20); do
  grep -q 'höchstens 1 Maßnahmen erreicht' "$WATCH_DIR/watch.log" && break
  sleep 1
done
# Genau einer der beiden rechnenden Worker ist beendet (MAXKILL=1), die anderen leben.
killed=0
alive "$W_BUSY" || killed=$((killed+1))
alive "$W_BUSY2" || killed=$((killed+1))
[ "$killed" = 1 ] || { cat "$WATCH_DIR/watch.log" >&2; echo "T-8 FAIL: Wache beendete $killed rechnende Worker" >&2; exit 1; }
alive "$W_CHILD" && alive "$W_IDLE"
jq -e '.killed_workers==1' "$WATCH_DIR/report/watch.json" >/dev/null
grep -F 'ohne Kindprozess: hängt im Rahmencode, wird beendet' "$WATCH_DIR/watch.log" >/dev/null
# Endet der Steuerprozess, räumt die Wache übrige Worker samt Kindprozessen ab und endet selbst.
kill "$W_CTRL"
for _ in $(seq 1 30); do alive "$W_WATCH" || break; sleep 1; done
! alive "$W_WATCH"
! alive "$W_CHILD" && ! alive "$W_IDLE" && ! alive "$W_BUSY" && ! alive "$W_BUSY2"
grep -F "Steuerprozess $W_CTRL beendet" "$WATCH_DIR/watch.log" >/dev/null

printf 'T-8 evidence gate-error: '
grep -m1 -F 'Infrastruktur-Wiederholung 1/2' "$CASE_ROOT/error-loop.log"
printf 'T-8 evidence gate-park: '
grep -m1 -F 'Infrastruktur (Gate error)' "$CASE_ROOT/error-loop.log"
printf 'T-8 evidence mut-pass: '; tail -n 1 "$CASE_ROOT/mut-pass.log"
printf 'T-8 evidence mut-ratchet: '; tail -n 1 "$CASE_ROOT/mut-ratchet.log"
printf 'T-8 evidence mut-error: '; tail -n 1 "$CASE_ROOT/mut-error.log"
printf 'T-8 evidence trace: '; tail -n 1 "$CASE_ROOT/trace.log"
printf 'T-8 evidence golden-fail: '; tail -n 1 "$CASE_ROOT/golden-fail.log"
printf 'T-8 evidence golden-pass: '; tail -n 1 "$CASE_ROOT/golden-pass.log"
printf 'T-8 evidence rc5: '; grep -m1 -F 'gate rc5: fail' "$CASE_ROOT/rc5.log"
printf 'T-8 evidence territory-stale: '; tail -n 1 "$CASE_ROOT/territory-stale.log"
for evidence in mut2-red mut2-flake-off mut2-flake-far mut2-reuse-2 mut2-reuse-approval mut2-scope-other mut2-scope-global mut2-defer; do
  printf 'T-8 evidence %s: ' "$evidence"; tail -n 1 "$CASE_ROOT/$evidence.log"
done
printf 'T-8 evidence defer-verifier: %s\n' "$(grep -F 'zurückgestellte Mutation läuft jetzt' "$CASE_ROOT/defer-verifier-error.log")"
printf 'T-8 evidence watch: %s\n' "$(grep -m1 -F 'hängt im Rahmencode' "$WATCH_DIR/watch.log")"
echo 'T-8 PASS: gate-error=2-retries-no-round rc5=fail mutgate=pass,ratchet-fail,error,red-prerun,flake-margin,reuse,baseline-scope,deferral trace=pass golden-adr=fail,pass territory-marker=current mut-watch=hung-worker,maxkill,cleanup'
