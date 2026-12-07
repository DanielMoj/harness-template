#!/usr/bin/env bash
# T-10: Preset r-paket von Anfang bis Ende. Das Harness wird mit tools/install-into.sh in ein
# Fixture-Paket eingesetzt, M0 läuft mit den Modellattrappen und den R-Gates des Presets
# (Konfigurationszeilen und toolchain.json unverändert aus PRESET.md), danach prüft ein echter
# muttest-Lauf den Adapter gegen 86-mutgate, dazu der Adapter an einem eigenen kleinen Paket, der
# Abbruch je Mutant (MUT_FAIL_FAST) am Fixture r-mutfast und das Test-Gate mit mehr als zehn
# Fehlschlägen. Ohne R endet der Test mit "übersprungen: R fehlt" und
# Exit 77, nie mit PASS.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

if ! command -v Rscript >/dev/null 2>&1; then
  echo 'T-10 übersprungen: R fehlt'
  exit 77
fi
missing_r="$(Rscript -e 'p <- c("testthat", "pkgload"); cat(p[!vapply(p, requireNamespace, logical(1), quietly = TRUE)])' 2>/dev/null || echo Rscript-defekt)"
if [ -n "$missing_r" ]; then
  echo "T-10 übersprungen: R-Pakete fehlen: $missing_r"
  exit 77
fi

CASE_ROOT="$(new_case_root)"
trap 'cleanup_case "$CASE_ROOT"' EXIT

TEMPLATE="$CASE_ROOT/template"
materialize_tree "$TEMPLATE"
init_fixture_repo "$TEMPLATE"
FIXTURE="$TEMPLATE/tests/template/fixtures/r-paket"
PRESET="$TEMPLATE/projektierung/presets/r-paket/PRESET.md"
FAKE="$TEMPLATE/tests/template/fake-model.sh"

preset_block() {
  # Erster Codeblock nach dem Marker <!-- preset-test: NAME --> in PRESET.md.
  awk -v marker="<!-- preset-test: $1 -->" '
    $0 == marker { found = 1; next }
    found && /^```/ { if (inside) exit; inside = 1; next }
    inside { print }
  ' "$PRESET"
}

# Bestehendes Paket ohne Abnahmetests; den Abnahmetest schreibt der Reviewer in ACCEPTANCE.
PKG="$CASE_ROOT/paket"
mkdir -p "$PKG"
cp -a "$FIXTURE/." "$PKG/"
rm -rf "$PKG/tests/acceptance" "$PKG/spec.md"
init_fixture_repo "$PKG"
git -C "$PKG" config core.filemode false
INITIAL="$(git -C "$PKG" rev-parse HEAD)"

bash "$TEMPLATE/tools/install-into.sh" "$PKG" > "$CASE_ROOT/install.log" 2>&1
git -C "$PKG" commit -qm 'harness: einsetzen'

{
  cat <<EOF
PROJECT_SLUG=acceptance-tr
AUTONOMY_LEVEL=3
ACCEPTANCE_SCENARIO=TR
BUILDER_MODEL=fake-builder
BUILDER_CMD='bash $FAKE builder --fixture-safe'
BUILDER_HELP_CMD='bash $FAKE --help'
BUILDER_REQUIRED_FLAGS='--fixture-safe'
BUILDER_SAFE_MODE_PATTERN='--fixture-safe'
BUILDER_ENV_ALLOWLIST='ACCEPTANCE_SCENARIO'
REVIEWER_MODEL=fake-reviewer
REVIEWER_CMD='bash $FAKE reviewer --fixture-safe'
REVIEWER_HELP_CMD='bash $FAKE --help'
REVIEWER_REQUIRED_FLAGS='--fixture-safe'
REVIEWER_SAFE_MODE_PATTERN='--fixture-safe'
REVIEWER_ENV_ALLOWLIST='ACCEPTANCE_SCENARIO'
QA_ENABLED=0
QA_REQUIRED_FROM=
PHASE_TIMEOUT=120
MAX_ROUNDS_PLAN=2
MAX_ROUNDS_REWORK=2
RETRY_MAX=1
RETRY_SLEEP=0
GATE_ERROR_RETRIES=1
MAX_MS_PER_RUN=1
LADDER_ENABLED=0
NOTIFY_ENABLED=0
PUSH_REMOTE=0
BOOTSTRAP_AUTO=0
ROLE_GUARDS=on
EOF
  preset_block config-env
} > "$PKG/orchestrator/config.env"
grep -Fx "REBUILD_PATHS='R tests/testthat'" "$PKG/orchestrator/config.env" >/dev/null
grep -Fx "MUT_SCOPE_REGEX='^R/.*\\.R\$'" "$PKG/orchestrator/config.env" >/dev/null
preset_block toolchain > "$PKG/toolchain.json"
jq -e '.runtimes[0].command=="Rscript" and .manifests[0].path=="DESCRIPTION"' "$PKG/toolchain.json" >/dev/null
cat > "$PKG/orchestrator/milestones.json" <<'EOF'
[
  {
    "id": "M0",
    "title": "Toolchain, Preset und Gates auf dem vorhandenen Paket",
    "criteriaRef": ["K-M0-1", "K-M0-2", "K-M0-3"],
    "deps": [],
    "effort": "low"
  }
]
EOF
mkdir -p "$PKG/docs"
cp "$FIXTURE/spec.md" "$PKG/docs/99-acceptance-fixture.md"
for gate in 10-deps 20-lint 30-tests 70-trace 82-territory 86-mutgate 87-golden-adr; do
  cp "$PKG/orchestrator/gates.d/$gate.sh.example" "$PKG/orchestrator/gates.d/$gate.sh"
  chmod +x "$PKG/orchestrator/gates.d/$gate.sh"
  git -C "$PKG" add --chmod=+x "orchestrator/gates.d/$gate.sh"
done
git -C "$PKG" add -A
git -C "$PKG" commit -qm 'betreiber: Spec, Manifest und Gates'
git -C "$PKG" ls-files -s 'orchestrator/gates.d/[0-9][0-9]-*.sh' > "$CASE_ROOT/gate-modes.txt"
test "$(grep -c '^100755 ' "$CASE_ROOT/gate-modes.txt")" = 7
(cd "$PKG" && bash orchestrator/lib/toolchain.sh verify) > "$CASE_ROOT/toolchain.log" 2>&1

set +e
(
  cd "$PKG"
  bash orchestrator/orchestrate.sh M0
) > "$CASE_ROOT/run.log" 2>&1
run_rc=$?
set -e
if [ "$run_rc" != 0 ]; then
  tail -n 60 "$CASE_ROOT/run.log" >&2
  for gate_log in "$PKG"/orchestrator/state/M0/gate-*.log; do
    [ -f "$gate_log" ] && { echo "== $gate_log" >&2; tail -n 30 "$gate_log" >&2; }
  done
  echo "T-10 FAIL: orchestrate.sh M0 rc=$run_rc" >&2
  exit 1
fi
(
  cd "$PKG"
  test -f orchestrator/state/M0/8-done.done
  git rev-parse -q --verify refs/tags/done/M0 >/dev/null
  jq -e '.result=="pass" and ([.gates[]] | all(.=="pass"))
    and (.gates | keys) == ["deps","golden-adr","lint","mutgate","territory","tests","trace"]' \
    orchestrator/state/M0/gates.json >/dev/null
  # M0 für ein bestehendes Paket: nichts unter R/ geändert.
  git diff --quiet "$INITIAL" HEAD -- R
  test -f tests/acceptance/test-clamp-acceptance.R
  grep -F 'r-deps: pass' orchestrator/state/M0/gate-deps.log >/dev/null
  grep -F 'r-tests: tests/acceptance: 1 Testdatei(en)' orchestrator/state/M0/gate-tests.log >/dev/null
  grep -F 'r-tests: pass — 4 Tests in tests/testthat, tests/acceptance' orchestrator/state/M0/gate-tests.log >/dev/null
  grep -F 'r-check: pass — Status:' orchestrator/state/M0/gate-lint.log >/dev/null
  # Vollständige .Rbuildignore: R CMD check sieht keine Harness-Dateien.
  ! grep -E 'Non-standard files?/director|hidden files and directories \.\.\. NOTE' orchestrator/state/M0/gate-lint.log
  grep -F 'mutgate: pass (kein geänderter Mutations-Scope)' orchestrator/state/M0/gate-mutgate.log >/dev/null
  # Wie im PREFLIGHT toleriert: der Statusheartbeat nach dem letzten Commit.
  test -z "$(git status --porcelain | grep -vE '^ M (STATUS\.md|orchestrator/state/summary\.json)$' || true)"
)

# Befund aus dem Einsatz: Das Test-Gate brach einen Testordner nach zehn Fehlschlägen ab. Jetzt laufen
# alle Dateien.
FAILS="$CASE_ROOT/many-fails"
mkdir -p "$FAILS"
cp -a "$FIXTURE/." "$FAILS/"
rm -rf "$FAILS/tests/acceptance"
for i in $(seq 1 12); do printf 'test_that("fails %s", expect_equal(%s, 0))\n' "$i" "$i"; done \
  > "$FAILS/tests/testthat/test-a-fails.R"
printf 'test_that("passes after the failures", expect_equal(clamp_add(1, 1), 2))\n' > "$FAILS/tests/testthat/test-b-pass.R"
set +e
(cd "$FAILS" && Rscript "$TEMPLATE/orchestrator/lib/r-tests.R" tests/testthat) > "$CASE_ROOT/many-fails.log" 2>&1
many_rc=$?
set -e
[ "$many_rc" = 1 ] || { tail -n 20 "$CASE_ROOT/many-fails.log" >&2; echo "T-10 FAIL: r-tests rc=$many_rc" >&2; exit 1; }
grep -F 'r-tests: fail — 14 Tests in tests/testthat; 12 fehlgeschlagen, 0 Fehler, 0 übersprungen' \
  "$CASE_ROOT/many-fails.log" >/dev/null \
  || { tail -n 20 "$CASE_ROOT/many-fails.log" >&2; echo 'T-10 FAIL: r-tests zählt nicht alle Tests' >&2; exit 1; }

MUTATION=übersprungen
ADAPTER_CASES=übersprungen
FAIL_FAST_CASES=übersprungen
if Rscript -e 'quit(status = if (requireNamespace("muttest", quietly = TRUE)) 0 else 1)' >/dev/null 2>&1; then
  MUT_BASE="$(git -C "$PKG" rev-parse HEAD)"
  sed -i '1a # Changed for the mutation adapter self-test; behaviour is unchanged.' "$PKG/R/clamp.R"
  git -C "$PKG" commit -qam 'fixture: R/clamp.R geändert'
  run_mutgate() {
    local minimum="$1" log_file="$2" rc
    set +e
    (
      cd "$PKG"
      MUT_SCORE_MIN="$minimum" ORCH="$PKG/orchestrator" REPO_ROOT="$PKG" MILESTONE=M1 ROUND=1 \
        BASE_SHA="$MUT_BASE" bash orchestrator/gates.d/86-mutgate.sh
    ) > "$log_file" 2>&1
    rc=$?
    set -e
    return "$rc"
  }
  if run_mutgate 90 "$CASE_ROOT/mut-strict.log"; then strict_rc=0; else strict_rc=$?; fi
  [ "$strict_rc" = 1 ] || { cat "$CASE_ROOT/mut-strict.log" >&2; echo "T-10 FAIL: mutgate strict rc=$strict_rc" >&2; exit 1; }
  if run_mutgate 65 "$CASE_ROOT/mut-pass.log"; then pass_rc=0; else pass_rc=$?; fi
  [ "$pass_rc" = 0 ] || { cat "$CASE_ROOT/mut-pass.log" >&2; echo "T-10 FAIL: mutgate rc=$pass_rc" >&2; exit 1; }
  REPORT="$PKG/reports/mutation/mutation.json"
  # Echter muttest-Bericht: Stryker-Felder, reale Status, der Grenzfall > → >= überlebt.
  jq -e '.files["R/clamp.R"].mutants | length > 0
    and all(.[]; (.status | IN("Killed","Survived","NoCoverage","RuntimeError","Timeout"))
      and (.mutatorName | type == "string") and (.location.start.line | type == "number"))
    and any(.[]; .status == "Killed")
    and any(.[]; .status == "Survived" and .mutatorName == "> → >=")' "$REPORT" >/dev/null
  expected="$(jq -r '[.files[].mutants[]] as $m
    | ([$m[] | select(.status=="Killed" or .status=="Timeout")] | length) as $d
    | ([$m[] | select(.status=="Survived" or .status=="NoCoverage")] | length) as $u
    | (10000 * $d / ($d + $u) | round) / 100' "$REPORT")"
  grep -F "mutgate: pass (score=$expected required=65" "$CASE_ROOT/mut-pass.log" >/dev/null
  grep -F "mutgate: fail (score=$expected required=90" "$CASE_ROOT/mut-strict.log" >/dev/null
  grep -F 'r-mutation: ' "$CASE_ROOT/mut-pass.log" >/dev/null
  test -z "$(git -C "$PKG" status --porcelain --untracked-files=no | grep -vE '^ M (STATUS\.md|orchestrator/state/summary\.json)$' || true)"
  # Preset-Block: Flake-Grenze 5 (6.67 Punkte unter 90, kein Rerun), Wache ohne Maßnahme, Übernahme bei
  # gleichen Eingaben ohne neuen muttest-Lauf.
  grep -F 'mehr als MUT_FLAKE_MARGIN=5, ohne Flake-Rerun' "$CASE_ROOT/mut-strict.log" >/dev/null
  grep -F 'mut-watch: aktiv' "$CASE_ROOT/mut-pass.log" >/dev/null
  grep -F 'mut-watch: beendet: 0 Maßnahmen' "$CASE_ROOT/mut-pass.log" >/dev/null
  if run_mutgate 65 "$CASE_ROOT/mut-reuse.log"; then reuse_rc=0; else reuse_rc=$?; fi
  [ "$reuse_rc" = 0 ] || { cat "$CASE_ROOT/mut-reuse.log" >&2; echo "T-10 FAIL: Übernahme rc=$reuse_rc" >&2; exit 1; }
  grep -F "mutgate: pass (übernommen aus M1 r1" "$CASE_ROOT/mut-reuse.log" >/dev/null
  ! grep -F 'r-mutation: ' "$CASE_ROOT/mut-reuse.log" >/dev/null
  MUTATION="muttest,score=$expected,fail@90,pass@65,reuse"
  printf 'T-10 evidence mutation: %s\n' "$(grep -m1 -F 'mutgate: pass' "$CASE_ROOT/mut-pass.log")"
  printf 'T-10 evidence reuse: %s\n' "$(tail -n 1 "$CASE_ROOT/mut-reuse.log")"

  # Adapter r-mutation.R an einem eigenen kleinen Paket: Testauswahl, Zusatzpfad der Paketkopie,
  # Zeitlimit je Mutant (Endlosschleife), roter Vorlauf, reiner Vorlauf, Konfigurationsfehler. Unter
  # trace(): muttest erhält timeout = Inf, und an muttest gehen nur die schmalen Ergebnisspalten.
  ADAPTER="$TEMPLATE/orchestrator/lib/r-mutation.R"
  MF="$CASE_ROOT/mutfix"
  mkdir -p "$MF/R" "$MF/tests/testthat" "$MF/tests/fixtures"
  printf '%s\n' 'Package: mutfix' 'Version: 0.0.1' 'Title: Mutation Adapter Fixture' \
    'Description: Marked fixture for the harness self-test.' 'License: MIT' 'Encoding: UTF-8' > "$MF/DESCRIPTION"
  printf 'export(count_to)\n' > "$MF/NAMESPACE"
  printf '%s\n' 'count_to <- function(n) {' '  i <- 0' '  while (i < n) i <- i + 1' '  i' '}' > "$MF/R/count.R"
  printf 'test_that("count_to counts up", expect_equal(count_to(5), 5))\n' > "$MF/tests/testthat/test-count.R"
  printf 'test_that("red always fails", expect_true(FALSE))\n' > "$MF/tests/testthat/test-red.R"
  printf 'test_that("fixture readable", expect_equal(readLines("../fixtures/data.txt"), "fixture"))\n' \
    > "$MF/tests/testthat/test-fixture.R"
  printf 'fixture\n' > "$MF/tests/fixtures/data.txt"
  run_adapter() {
    local name="$1"
    shift
    set +e
    (
      cd "$MF"
      # Ohne MUT_FAIL_FAST aus der Umgebung des Aufrufers: mf-full prüft die Vorgabe.
      env -u MUT_FAIL_FAST REPO_ROOT="$MF" MUT_FILES=R/count.R MUT_REPORT=reports/mutation/mutation.json \
        MUT_TEST_DIRS=tests/testthat MUT_TEST_EXCLUDE='^red$' MUT_STAGE_EXTRA_PATHS=tests/fixtures \
        MUT_TEST_TIMEOUT=5 MUT_TEST_TIMEOUT_FACTOR=1 MUT_WORKERS=2 \
        MUT_R_MUTATORS=arithmetic_operators,comparison_operators ADAPTER="$ADAPTER" "$@"
    ) > "$CASE_ROOT/$name.log" 2>&1
    ADAPTER_RC=$?
    set -e
  }
  adapter_expect() {
    local name="$1" rc="$2" text="$3"
    [ "$ADAPTER_RC" = "$rc" ] && grep -Fq -- "$text" "$CASE_ROOT/$name.log" \
      || { tail -n 30 "$CASE_ROOT/$name.log" >&2; echo "T-10 FAIL: $name rc=$ADAPTER_RC (erwartet $rc, '$text')" >&2; exit 1; }
  }
  MF_REPORT="$MF/reports/mutation/mutation.json"
  MF_UNMUTATED="$MF/reports/mutation/unmutated.json"
  TRACE_EXPR='trace("muttest", quote(cat("harness-probe-timeout:", timeout, "\n")), where = asNamespace("muttest"), print = FALSE)
    trace(".record_result", quote(if (is.data.frame(test_results)) cat("harness-probe-cols:", paste(names(test_results), collapse = ","), "\n")), where = asNamespace("muttest"), print = FALSE)
    source(Sys.getenv("ADAPTER"))'
  run_adapter mf-full Rscript -e "$TRACE_EXPR"
  adapter_expect mf-full 0 'Mutanten über dem Zeitlimit, im Bericht als Timeout'
  grep -F "ausgelassen nach MUT_TEST_EXCLUDE='^red\$': tests/testthat/test-red.R" "$CASE_ROOT/mf-full.log" >/dev/null
  grep -F 'harness-probe-timeout: Inf' "$CASE_ROOT/mf-full.log" >/dev/null
  grep -F 'harness-probe-cols: file,test,failed,error,dir' "$CASE_ROOT/mf-full.log" >/dev/null
  ! grep -E 'harness-probe-cols:.*result' "$CASE_ROOT/mf-full.log" >/dev/null
  jq -e '[.files["R/count.R"].mutants[].status] | (index("Timeout") != null) and (index("Killed") != null)' \
    "$MF_REPORT" >/dev/null
  run_adapter mf-red MUT_TEST_EXCLUDE= Rscript "$ADAPTER"
  adapter_expect mf-red 3 'Abbruch vor dem ersten Mutanten'
  jq -e '.tests | any(.test == "red always fails" and .status == "fehlgeschlagen")' "$MF_UNMUTATED" >/dev/null
  test ! -e "$MF_REPORT"
  run_adapter mf-noextra MUT_STAGE_EXTRA_PATHS= Rscript "$ADAPTER"
  adapter_expect mf-noextra 3 'Abbruch vor dem ersten Mutanten'
  jq -e '.tests | any(.test == "fixture readable" and .status == "abgebrochen")' "$MF_UNMUTATED" >/dev/null
  run_adapter mf-prerun MUT_PRERUN_ONLY=1 Rscript "$ADAPTER"
  adapter_expect mf-prerun 0 'nur Vorlauf (MUT_PRERUN_ONLY=1): grün'
  test ! -e "$MF_REPORT"
  run_adapter mf-factor MUT_TEST_TIMEOUT_FACTOR=0.5 Rscript "$ADAPTER"
  adapter_expect mf-factor 2 'MUT_TEST_TIMEOUT_FACTOR muss eine Zahl ab 1 sein'
  run_adapter mf-regex 'MUT_TEST_EXCLUDE=(' Rscript "$ADAPTER"
  adapter_expect mf-regex 2 'MUT_TEST_EXCLUDE ist kein gültiger regulärer Ausdruck'
  run_adapter mf-unsafe MUT_STAGE_EXTRA_PATHS=../outside Rscript "$ADAPTER"
  adapter_expect mf-unsafe 2 'unsicherer MUT_STAGE_EXTRA_PATHS-Eintrag'
  ADAPTER_CASES="exclude,stage-extra,timeout,red-prerun,prerun-only,config-errors,timeout-inf,narrow-columns"

  # MUT_FAIL_FAST am Fixture r-mutfast: Jede R-Datei ergibt mit boolean_literals genau einen Mutanten,
  # und die Tests legen den ersten Fehlschlag jedes Mutanten an eine bekannte Stelle. Beide Läufe unter
  # trace(): je Mutant die Zahl der verbuchten Tests, failed und error, oder "fehlerobjekt", wenn
  # muttest statt Ergebnissen einen Fehler bekommt (Zeitlimit, Fehler beim Einrichten eines Ordners).
  # Die Einstufung bleibt gleich; einziger erlaubter Wechsel ist Timeout -> Killed, wenn der Hänger erst
  # nach dem ersten Fehlschlag käme. Ein späterer Ordner wird auch nach dem Fehlschlag eingerichtet, ein
  # Fehler dort bleibt RuntimeError. Mit Abbruch laufen weniger Tests, der Vorlauf bleibt vollständig.
  grep -F 'Testlauf je Mutant endet nach der ersten Testdatei mit Fehlschlag (MUT_FAIL_FAST=1)' \
    "$CASE_ROOT/mf-full.log" >/dev/null || { echo 'T-10 FAIL: MUT_FAIL_FAST ist ohne Wert nicht 1' >&2; exit 1; }
  FF="$CASE_ROOT/mutfast"
  mkdir -p "$FF"
  cp -a "$TEMPLATE/tests/template/fixtures/r-mutfast/." "$FF/"
  FF_FILES="$(cd "$FF" && printf '%s\n' R/*.R | paste -sd, -)"
  FF_REPORT="$FF/reports/mutation/mutation.json"
  FF_PROBE='trace(".record_result", quote(cat("harness-probe-ff:", row[["filename"]], if (is.data.frame(test_results)) paste(nrow(test_results), sum(test_results[["failed"]]), sum(test_results[["error"]])) else "fehlerobjekt", "\n")), where = asNamespace("muttest"), print = FALSE)
    source(Sys.getenv("ADAPTER"))'
  run_fastfix() {
    local name="$1"
    shift
    set +e
    (
      cd "$FF"
      env REPO_ROOT="$FF" MUT_FILES="$FF_FILES" MUT_REPORT=reports/mutation/mutation.json \
        MUT_TEST_DIRS='tests/testthat tests/acceptance' MUT_TEST_EXCLUDE='^red' \
        MUT_TEST_TIMEOUT=5 MUT_TEST_TIMEOUT_FACTOR=1 MUT_WORKERS=2 \
        MUT_R_MUTATORS=boolean_literals ADAPTER="$ADAPTER" "$@"
    ) > "$CASE_ROOT/$name.log" 2>&1
    ADAPTER_RC=$?
    set -e
  }
  ff_fail() {
    tail -n 30 "$CASE_ROOT/ff-fast.log" >&2
    echo "T-10 FAIL: MUT_FAIL_FAST: $*" >&2
    exit 1
  }
  # Status und id des einzigen Mutanten einer Datei; die Sonde: "Testzeilen failed error" oder "fehlerobjekt".
  ff_status() {
    jq -r --arg f "$2" '.files[$f].mutants | if length == 1 then "\(.[0].status) \(.[0].id)" else "Mutanten=\(length)" end' "$1"
  }
  ff_tests() {
    sed -n "s|^harness-probe-ff: $2 \\(.*[^ ]\\) *\$|\\1|p" "$1"
  }
  ff_score() {
    jq -r '[.files[].mutants[]] as $m
      | ([$m[] | select(.status=="Killed" or .status=="Timeout")] | length) as $d
      | ([$m[] | select(.status=="Survived" or .status=="NoCoverage")] | length) as $u
      | (10000 * $d / ($d + $u) | round) / 100' "$1"
  }
  run_fastfix ff-full MUT_FAIL_FAST=0 Rscript -e "$FF_PROBE"
  adapter_expect ff-full 0 'Testlauf je Mutant über alle Tests (MUT_FAIL_FAST=0)'
  cp "$FF_REPORT" "$CASE_ROOT/ff-full.json"
  run_fastfix ff-fast MUT_FAIL_FAST=1 Rscript -e "$FF_PROBE"
  adapter_expect ff-fast 0 'Testlauf je Mutant endet nach der ersten Testdatei mit Fehlschlag (MUT_FAIL_FAST=1)'
  cp "$FF_REPORT" "$CASE_ROOT/ff-fast.json"
  [ "$(jq '[.files[].mutants[]] | length' "$CASE_ROOT/ff-full.json")" = 9 ] \
    && [ "$(jq '[.files[].mutants[]] | length' "$CASE_ROOT/ff-fast.json")" = 9 ] || ff_fail 'nicht genau 9 Mutanten'
  FF_EVIDENCE=""
  # Datei, Status ohne und mit Abbruch, Verhältnis der verbuchten Tests.
  while read -r file want_full want_fast relation; do
    got_full="$(ff_status "$CASE_ROOT/ff-full.json" "$file")"
    got_fast="$(ff_status "$CASE_ROOT/ff-fast.json" "$file")"
    [ "${got_full%% *}" = "$want_full" ] && [ "${got_fast%% *}" = "$want_fast" ] \
      || ff_fail "$file: Status $got_full / $got_fast, erwartet $want_full / $want_fast"
    [ "${got_full#* }" = "${got_fast#* }" ] || ff_fail "$file: verschiedene Mutanten ($got_full / $got_fast)"
    tests_full="$(ff_tests "$CASE_ROOT/ff-full.log" "$file")"
    tests_fast="$(ff_tests "$CASE_ROOT/ff-fast.log" "$file")"
    case "$relation" in
      weniger) [ "${tests_fast%% *}" -lt "${tests_full%% *}" ] ;;
      gleich) [ -n "$tests_full" ] && [ "$tests_fast" = "$tests_full" ] ;;
      fehlerobjekt) [ "$tests_full" = fehlerobjekt ] && [ "$tests_fast" = fehlerobjekt ] ;;
      fehlerobjekt-nur-voll) [ "$tests_full" = fehlerobjekt ] && [ "${tests_fast%% *}" -gt 0 ] ;;
      *) false ;;
    esac || ff_fail "$file: Tests '$tests_full' / '$tests_fast', erwartet $relation"
    FF_EVIDENCE="$FF_EVIDENCE ${file#R/}=${want_full}/${want_fast}:${tests_full%% *}/${tests_fast%% *}"
  done <<'EOF'
R/first.R Killed Killed weniger
R/last.R Killed Killed gleich
R/erroronly.R RuntimeError RuntimeError gleich
R/errorfail.R Killed Killed weniger
R/survive.R Survived Survived gleich
R/hangfirst.R Timeout Timeout fehlerobjekt
R/hanglate.R Timeout Killed fehlerobjekt-nur-voll
R/setupfail.R RuntimeError RuntimeError fehlerobjekt
R/toplevel.R Killed Killed weniger
EOF
  [ "$(ff_score "$CASE_ROOT/ff-full.json")" = "$(ff_score "$CASE_ROOT/ff-fast.json")" ] \
    || ff_fail "Score $(ff_score "$CASE_ROOT/ff-full.json") / $(ff_score "$CASE_ROOT/ff-fast.json")"
  # Der Vorlauf läuft auch mit Abbruch über alle Tests und nennt beide roten Tests aus beiden Ordnern.
  run_fastfix ff-red MUT_TEST_EXCLUDE= MUT_FAIL_FAST=1 Rscript "$ADAPTER"
  adapter_expect ff-red 3 'Abbruch vor dem ersten Mutanten'
  jq -e '[.tests[] | select(.status == "fehlgeschlagen") | .file] | sort
    == ["tests/acceptance/test-red2.R", "tests/testthat/test-red1.R"]' \
    "$FF/reports/mutation/unmutated.json" >/dev/null || ff_fail 'roter Vorlauf nennt nicht beide roten Tests'
  run_fastfix ff-bad MUT_FAIL_FAST=2 Rscript "$ADAPTER"
  adapter_expect ff-bad 2 'MUT_FAIL_FAST muss 0 oder 1 sein: 2'
  FAIL_FAST_CASES="same-class,timeout-to-killed,later-folder-setup,fewer-tests,score=$(ff_score "$CASE_ROOT/ff-fast.json"),full-prerun,default-on,config-error"
  printf 'T-10 evidence adapter: %s\n' "$(grep -m1 -F 'Zeitlimit je Mutant' "$CASE_ROOT/mf-full.log")"
  printf 'T-10 evidence adapter timeouts: %s\n' "$(grep -m1 -F 'im Bericht als Timeout' "$CASE_ROOT/mf-full.log")"
  printf 'T-10 evidence adapter columns: %s\n' "$(grep -m1 -F 'harness-probe-cols:' "$CASE_ROOT/mf-full.log")"
  printf 'T-10 evidence fail-fast (Status ohne/mit Abbruch:Tests ohne/mit):%s\n' "$FF_EVIDENCE"
else
  echo 'T-10 Mutationsadapter übersprungen: muttest fehlt'
fi

printf 'T-10 evidence toolchain: %s\n' "$(grep -m1 -F 'runtime R ok' "$CASE_ROOT/toolchain.log")"
printf 'T-10 evidence gates: %s\n' "$(jq -c '.gates' "$PKG/orchestrator/state/M0/gates.json")"
printf 'T-10 evidence check: %s\n' "$(grep -m1 -F 'r-check: pass' "$PKG/orchestrator/state/M0/gate-lint.log")"
echo "T-10 PASS: install=tools/install-into.sh preset-blocks=config-env,toolchain m0=done gates=deps,lint,tests,trace,territory,mutgate,golden-adr R/=unchanged rbuildignore=complete r-tests=no-abort-after-10 mutation=$MUTATION adapter=$ADAPTER_CASES fail-fast=$FAIL_FAST_CASES"
