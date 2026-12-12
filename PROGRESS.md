# PROGRESS — Langzeitgedächtnis des Builders

## Nachtrag 1.2.1 — 2026-12-08

Auftrag des Betreibers: Im Mutationsadapter des Presets `r-paket` endet der
Testlauf je Mutant beim ersten fehlgeschlagenen Test. Die Einstufung jedes
Mutanten darf sich nicht ändern, nur die Laufzeit; Schalter `MUT_FAIL_FAST`
mit Vorgabe 1, 0 = bisheriges Verhalten. Unverändert bleiben der unmutierte
Vorlauf über alle Tests, `MUT_TEST_EXCLUDE`, das Zeitlimit je Mutant samt
`MUT_TEST_TIMEOUT_FACTOR`, die Wache, `MUT_PRERUN_ONLY`, das Berichtsformat
und das Urteil in `86-mutgate`. Keine Schnittstellenänderung, daher 1.2.1.

### Änderungen

- `orchestrator/lib/r-mutation.R`: `MUT_FAIL_FAST` (leer oder 1: Abbruch;
  0: alle Tests; jeder andere Wert Exit 2). Mit Abbruch verbucht ein stummer
  Reporter (`HarnessFailFastReporter`, Unterklasse von `testthat::ListReporter`
  mit den Fähigkeiten von `SilentReporter`) die Tests jedes Mutanten. Vor
  jeder weiteren Testdatei fasst er die neu verbuchten Tests mit
  `as.data.frame()` zusammen und beendet den Ordner bei `failed > 0` über den
  Abbruchweg von testthat (Bedingungsklasse `testthat_abort_reporter`, wie
  `max_fails`); `test_dir()` gibt dann die bis dahin verbuchten Ergebnisse
  zurück. Spätere Ordner beginnen mit ausgelöstem Reporter: Paket laden,
  Helfer, `setup-*.R` und Abbau laufen wie im vollen Lauf, keine Testdatei;
  ein Fehler dort bleibt `RuntimeError` wie im vollen Lauf. Fängt eine
  künftige testthat-Fassung die Bedingung nicht mehr, gelten die Ergebnisse,
  die der Reporter verbucht hat. Der Vorlauf läuft immer ohne Abbruch; eine
  Logzeile nennt den Modus.
- Nachbesserung gegenüber dem freigegebenen Entwurf: Dieser stieg nach einem
  Ordner mit Fehlschlag aus und richtete spätere Ordner gar nicht mehr ein.
  Wirft deren Einrichten mit dem Mutanten einen Fehler (etwa ein Helfer, der
  auf oberster Ebene Paketcode aufruft), ist der volle Lauf `RuntimeError`,
  der Entwurf hätte `Killed` gemeldet. Die Gegenprobe
  `ordner-ohne-einrichten` belegt das.
- Begründung aus der Bestandsaufnahme an testthat 3.3.2 und muttest 0.3.0:
  muttest stuft nach den Spalten `failed` und `error` ein, ein Fehlschlag
  geht jedem Fehler vor (`Killed` vor `RuntimeError`). Ein Abbruch erhält
  die Einstufung, wenn bis zu ihm alles wie im vollen Lauf geschieht und er
  nur auf verbuchte Fehlschläge reagiert. Ein Abbruch in `test_that()`
  verbuchte testthat als Fehler (aus `Killed` würde `RuntimeError`); ein
  Abbruch schon beim Fehlschlag-Ereignis übersähe, dass testthat manche
  Fehlschläge verwirft (außerhalb von `test_that()` vor einem folgenden Test
  derselben Datei, in `describe()` vor `it()`), und machte aus `Killed`
  `Survived`. Ein Prototyp außerhalb des Repos mit elf Szenarien bestätigte
  das: Nur der Abbruch an Datei- und Ordnergrenzen über `failed` ergab in
  allen elf dieselbe Einstufung wie der volle Lauf.
- T-10: Fixture `tests/template/fixtures/r-mutfast/` (neun R-Dateien mit je
  einem `TRUE`; `boolean_literals` ergibt neun Mutanten, die Tests in zwei
  Ordnern legen den ersten Fehlschlag jedes Mutanten fest). Läufe mit
  `MUT_FAIL_FAST=0` und `=1` unter `trace()` auf `.record_result`. Geprüft:
  gleiche Einstufung je Mutant; einziger Wechsel `Timeout` → `Killed` beim
  Hänger nach dem ersten Fehlschlag; ein Fehler beim Einrichten des zweiten
  Ordners nach einem Fehlschlag im ersten bleibt `RuntimeError`; weniger
  verbuchte Tests bei frühem
  Fehlschlag, gleich viele bei spätem Fehlschlag, bei nur einem Fehler und
  beim Überlebenden; gleicher Score; ein Fehlschlag außerhalb von
  `test_that()`, den testthat verwirft, löst keinen Abbruch aus. Der rote
  Vorlauf nennt mit Abbruch beide roten Tests aus beiden Ordnern;
  `MUT_FAIL_FAST=2` endet mit Exit 2; ohne Wert gilt 1 (der Adapterhelfer
  entfernt `MUT_FAIL_FAST` aus der Umgebung des Aufrufers).
- Doku: `config.env.example` (`MUT_FAIL_FAST=1`), Preset `r-paket`
  (Mutationstests, Laufzeit), README (Konfiguration, T-10, Versionen),
  RUNBOOK; Version 1.2.1 in `CITATION.cff` und `.zenodo.json`.

### Belege

R 4.6.1, testthat 3.3.2, muttest 0.3.0, callr 3.8.0, shellcheck 0.11.0.

Gesamtlauf (Auszug):

```text
$ time bash tests/template/run-all.sh   # Start 2026-12-08 00:27:07
T-10 evidence fail-fast (Status ohne/mit Abbruch:Tests ohne/mit): first.R=Killed/Killed:14/5 last.R=Killed/Killed:14/14 erroronly.R=RuntimeError/RuntimeError:14/14 errorfail.R=Killed/Killed:14/11 survive.R=Survived/Survived:14/14 hangfirst.R=Timeout/Timeout:fehlerobjekt/fehlerobjekt hanglate.R=Timeout/Killed:fehlerobjekt/5 setupfail.R=RuntimeError/RuntimeError:fehlerobjekt/fehlerobjekt toplevel.R=Killed/Killed:14/11
T-10 PASS: install=tools/install-into.sh preset-blocks=config-env,toolchain m0=done gates=deps,lint,tests,trace,territory,mutgate,golden-adr R/=unchanged rbuildignore=complete r-tests=no-abort-after-10 mutation=muttest,score=83.33,fail@90,pass@65,reuse adapter=exclude,stage-extra,timeout,red-prerun,prerun-only,config-errors,timeout-inf,narrow-columns fail-fast=same-class,timeout-to-killed,later-folder-setup,fewer-tests,score=85.71,full-prerun,default-on,config-error
A6 PASS: T-1 T-2 T-3 T-4 MCP-Allowlist T-5B T-5 T-6 T-7 T-8 T-9 T-10 T-11
real	4m50.623s
(Exit 0)
```

Rot-Proben: je eine Kopie des Repos mit einer Variante von
`orchestrator/lib/r-mutation.R`, dann T-10 (Prüfskript außerhalb des Repos):

```text
$ bash rotproben.sh <template>   # 2026-12-08 00:20
== kontrolle: rc=0, 50s
T-10 PASS: …
== v1.2.0: rc=1, 31s
T-10 FAIL: MUT_FAIL_FAST ist ohne Wert nicht 1
== schalter-wirkungslos: rc=1, 52s          # meldet 1, bricht nie ab
T-10 FAIL: MUT_FAIL_FAST: R/first.R: Tests '14 1 0' / '14 1 0', erwartet weniger
== ereignisbasiert: rc=1, 49s               # Abbruch nach dem Fehlschlag-Ereignis
T-10 FAIL: MUT_FAIL_FAST: R/toplevel.R: Status Killed 2:28:TRUE → FALSE / Survived 2:28:TRUE → FALSE, erwartet Killed / Killed
== naiv: rc=1, 21s                          # Abbruch in add_result()
T-10 FAIL: mutgate rc=1
== abbruch-auch-bei-fehler: rc=1, 48s
T-10 FAIL: MUT_FAIL_FAST: R/erroronly.R: Tests '14 0 1' / '5 0 1', erwartet gleich
== vorlauf-mit-abbruch: rc=1, 52s
T-10 FAIL: MUT_FAIL_FAST: roter Vorlauf nennt nicht beide roten Tests
== ordner-ohne-einrichten: rc=1, 49s        # Entwurf: Ausstieg nach dem Ordner
T-10 FAIL: MUT_FAIL_FAST: R/setupfail.R: Status RuntimeError 3:29:TRUE → FALSE / Killed 3:29:TRUE → FALSE, erwartet RuntimeError / RuntimeError
```

`naiv` scheitert schon am mutgate-Lauf von T-10: Aus jedem `Killed` wird
`RuntimeError`, der Score fällt unter die Schwelle.

Ausnahme und Parallelmodus, je ein Paket mit einem Mutanten, Fehlschlag in
`test-a.R`, das Ereignis in `test-b.R`:

```text
withr::defer(stop(...), teardown_env())   MUT_FAIL_FAST=0: RuntimeError   =1: Killed
Absturz (SIGKILL im Testprozess)          MUT_FAIL_FAST=0: RuntimeError   =1: Killed
teardown(stop(...))                       MUT_FAIL_FAST=0: Killed         =1: Killed
TESTTHAT_PARALLEL=true, nur Vorlauf       1.2.1 und 1.2.0: Exit 2, "testthat subprocess failed to start"
```

Weitere Prüfungen: `bash -n` für T-10 und `config.env.example`; shellcheck
für T-10 mit denselben fünf Hinweisen wie vorher (SC1091, SC2015,
3 × SC2251), für `config.env.example` neu nur SC2034 für `MUT_FAIL_FAST` wie
für jede Variable der per `source` gelesenen Datei; `parse()` für den
Adapter und die Fixture-Dateien. Abnahme an einem großen Paket aus dem
Einsatz: am 12.12.2026, siehe Abnahme.

### Abnahme — 2026-12-12

Gerechnet am Stand eines großen R-Pakets aus dem Einsatz mit
`MUT_FAIL_FAST=1`: 1074 Mutanten, 14 Worker. Verglichen wurde je Mutant mit
einem Lauf unter 1.2.0 am selben Stand.

- 1072 Mutanten sind gleich eingestuft.
- Ein Mutant wechselt von `Timeout` zu `Killed`. Das ist der beschriebene
  Hänger nach dem ersten Fehlschlag.
- Ein Mutant wechselt von `RuntimeError` zu `Killed`. Der Abbruch war nicht
  die Ursache: Einzelläufe mit und ohne Abbruch ergeben beide
  `RuntimeError`. Es war ein einzelner Fehlschlag, der sich nicht wiederholt
  hat.
- `Survived` bleibt bei 57, der Score ist gleich (94,47 %).
- Die Laufzeit liegt bei 28 % des Laufs unter 1.2.0: rund 4 h statt rund
  14 h 20 min.

Die Ausnahme unter „Bekannte Schulden“ deckt den Wechsel von `RuntimeError`
zu `Killed` nicht: Sie setzt einen schon verbuchten Fehlschlag voraus, und die
Einzelläufe zeigen keinen (kein Test schlägt fehl, fünf enden mit Fehler).
Der Wechsel ist daher ein Befund. Eine Prüfung am Code von muttest 0.3.0 und
des Adapters fand keinen Weg, auf dem der Abbruch eines Mutanten den Testlauf
eines anderen stört: Die Tests jedes Mutanten laufen in einem eigenen
R-Prozess, dessen Prozessbaum am Ende beendet wird, und in einer eigenen
Kopie des Pakets, die danach gelöscht wird; der Abbruch geschieht nur in
diesem Prozess. Der Betreiber hat 1.2.1 trotz des Befunds abgenommen.
Restrisiko: Die Ursache des Fehlschlags ist unbekannt. Er wirkt in Richtung
`RuntimeError` → `Killed`; ein solcher Fehlschlag könnte einen überlebenden
Mutanten verdecken. Hier blieb `Survived` gleich.

### Bekannte Schulden und offene Risiken

- Ausnahme von der gleichen Einstufung: Was erst in einer ausgelassenen
  Testdatei den ganzen Testlauf beendet hätte, fehlt mit Abbruch. Ein Hänger
  über das Zeitlimit ergibt `Killed` statt `Timeout` (Score gleich). Ein
  Absturz des Testprozesses oder ein Fehler, den testthat keinem Test
  zuordnet und der den Lauf beendet (belegt mit
  `withr::defer(stop(...), teardown_env())`; ein Fehler in `teardown()`
  beendet ihn nicht), ergibt `Killed` statt `RuntimeError`; der Mutant zählt
  dann im Score mit. Beides setzt einen schon verbuchten
  Fehlschlag voraus, der Mutant ist also von einem Test entdeckt. Vermeiden
  lässt es sich nur mit `MUT_FAIL_FAST=0`.
- Unabhängig vom Abbruch (testthat 3.3.2): Ein Fehlschlag außerhalb von
  `test_that()`, auf den in derselben Datei noch ein `test_that()` folgt,
  und ein Fehlschlag in `describe()` vor einem `it()` fehlen im Ergebnis;
  muttest sieht sie mit und ohne Abbruch nicht. Ein Mutant, den nur ein
  solcher Fehlschlag bemerkt, überlebt.
- Parallelmodus von testthat (`Config/testthat/parallel` oder
  `TESTTHAT_PARALLEL`): Der Adapter ruft `test_dir()` ohne `package`, und
  testthat startet dann keine Teilprozesse („testthat subprocess failed to
  start“). Das galt schon in 1.2.0; der Abbruch ändert daran nichts. Kein
  Umbau in 1.2.1.
- Der Abbruch nutzt zwei Eigenschaften von testthat 3.3.2, die keine
  zugesagte Schnittstelle sind: `start_file()` ist der erste Reporteraufruf
  einer Datei, und `with_reporter()` fängt die Abbruchbedingung. Fängt eine
  spätere Fassung sie nicht mehr, gibt der Rückfall die verbuchten Ergebnisse
  zurück; ruft sie `start_file()` nicht mehr auf, läuft jeder Mutant wieder
  voll, und T-10 meldet „erwartet weniger“. In beiden Fällen zählen nur
  verbuchte Ergebnisse, die Einstufung bliebe gleich.
- Zwischen Berichten mit `MUT_FAIL_FAST=0` und `=1` kann sich die Aufteilung
  zwischen `Killed` und `Timeout` verschieben, nie der Score. Wer Berichte
  vergleicht, fasst beides als entdeckt zusammen.
- `MUT_FAIL_FAST` gehört wie jede `MUT_*`-Einstellung zum Übernahme-Schlüssel
  von `86-mutgate`; Setzen oder Umstellen erzwingt einen neuen Lauf.

### Nächster klarer Einstiegspunkt

Datum der Fassung: 12.12.2026 (`CITATION.cff`, README-Abschnitt Versionen).
Nach Tag `v1.2.1`, Push und GitHub-Release: DOI der Fassung 1.2.1 in README
(Zitieren) und `CITATION.cff` eintragen. Für 1.3.0 vorgemerkt: Der Adapter
hält je Mutant den ersten fehlgeschlagenen Test mit seiner Meldung fest, damit
sich ein Wechsel wie in der Abnahme erklären lässt.

## Version 1.2.0 — 2026-11-29

Auftrag des Betreibers: die allgemein nützlichen Harness-Änderungen aus dem
ersten langen Einsatz des Presets `r-paket` übernehmen (Patch des Betreibers
zu Signal, Sicherung der Phase und Test-Gate, die übrigen freigegebenen
Punkte in neutraler Form), fünf Befunde zu Status, Zeitgrenzen, STOP und
QA-Routenprobe beheben und die Punkte 4a–4f der Harness-Liste umsetzen. Die Vorlage bleibt projektneutral; jede Änderung an Orchestrator,
Verifier, Gates oder `lib/` erhält einen Selbsttest; keine Prüfung, kein
Guard und keine Schwelle wird abgeschwächt, neue Schalter wirken nur, wenn
sie gesetzt sind.

### Änderungen

- Patch des Betreibers (`git apply --check -v` rc 0 für fünf Dateien, danach
  `git apply` rc 0): Ein Signal beendet den Lauf ohne Rollback (Exit 130 oder
  143); `require_snapshot` prüft vor Manifestvergleich und Rollback die
  Sicherung der Phase und endet ohne sie mit FATAL, ohne etwas zu löschen;
  das Test-Gate setzt `testthat.progress.max_fails = Inf`. Ergänzt: Die
  Sicherung trägt die PID des Orchestrators im Namen, und die Verlustprobe
  der Attrappe löscht nur die Sicherung des eigenen Laufs statt jeder
  `/tmp/harness-model-baseline.*`; `on_signal` beendet einen laufenden
  Modellversuch mit.
- Rollback (Befund aus dem Einsatz: Der Rollback löschte eine versionierte
  Datei): Versionierte Pfade kommen nicht mehr in die Löschliste.
  `git reset --hard` stellt sie wieder her, das folgende `rm -f` löschte sie.
- Status zu Beginn jeder Phase (Befund: `STATUS.md` und `summary.json`
  zeigten bis zum Phasenende die vorige Phase): `refresh_status` zu Beginn
  von `run_model` (vor der Sicherung) und von `run_gates`.
- Leerlauf und harte Grenze (Befund: Eine hängende Phase lief bis
  `PHASE_TIMEOUT` und galt dann als Transportfehler, mit Rollback und
  Retry): Der Modellversuch läuft im Hintergrund unter Aufsicht
  (`run_model_attempt`, `watch_model_attempt`). Leerlauf heißt:
  `PHASE_IDLE_TIMEOUT` Sekunden lang (Vorgabe 2700, 0 = aus) ändert sich weder
  eine Datei im Arbeitsbaum (ohne `.git` und `orchestrator/logs/`) noch die
  Größe des Modell-Logs. `PHASE_TIMEOUT` bleibt die harte Grenze; ohne
  `timeout`-Programm setzt die Aufsicht sie selbst durch. Beides endet mit
  `HALT:`, NEEDS_HUMAN und Exit 2, ohne Rollback und ohne Retry; die
  Sicherung der Phase bleibt unter `/tmp` zur Sichtung. `transport_error()`
  wertet rc 124 und 137 nicht mehr; echte Transportmuster werden wie bisher
  wiederholt.
- STOP während einer Phase (Befund: galt als Territoriumsverletzung):
  `orchestrator/STOP` ist von der Territoriumsprüfung ausgenommen, übersteht den Rollback (`git clean -e`) und ist in
  `commit_phase` und `park` vom `git add` ausgeschlossen; es wirkt weiter vor
  der nächsten Phase.
- QA-Routenprobe (Befund: Ihre Eingabe machte den Arbeitsbaum für den
  nächsten Start unsauber): Die Eingabe heißt
  `qa-probe-<zeitstempel>-<versuch>-prompt.md`; `.gitignore` (auch die
  Vorlage des Installers) enthält `orchestrator/logs/qa-probe-*.md`.
- Status nach Laufende (4f; Befund: Der nächste Meilenstein stand als in
  Arbeit): `status.sh` führt den nach „Lauf beendet“ nur abgeleiteten
  nächsten Meilenstein als offen.
- Adapter `orchestrator/lib/r-mutation.R`: unmutierter Vorlauf (rot: Exit 3
  und `unmutated.json`), `MUT_PRERUN_ONLY`, Zeitlimit je Mutant über `callr`
  (`MUT_TEST_TIMEOUT`, `MUT_TEST_TIMEOUT_FACTOR`), `MUT_TEST_EXCLUDE`,
  `MUT_STAGE_EXTRA_PATHS`, `muttest(timeout = Inf)`, Abbruch nach Zeitlimit
  im Bericht als Timeout. 4a: An muttest gehen nur die Spalten
  `file,test,failed,error` und `dir`.
- 4b: Wache `orchestrator/lib/mut-watch.sh` (`MUT_WATCH_SECONDS`, Vorgabe
  aus, im Preset 1200): beendet mirai-Worker, die ohne Kindprozess mit hoher
  CPU-Last im Rahmencode hängen, höchstens `MUT_WATCH_MAXKILL` Mal, und räumt
  nach dem Steuerprozess auf. `watch.json` bringt die Zahl in den Kurzbefund.
- `86-mutgate`: roter Vorlauf ist `fail` mit Testnamen, ohne Flake-Rerun;
  `MUT_FLAKE_MARGIN`. 4c: `MUT_REUSE_PATHS`, Schlüssel über Dateien,
  `MUT_*`-Einstellungen, Gate und Werkzeugversionen, Datensatz in
  `orchestrator/state/mut-reuse.json`. 4e: `MUT_BASELINE_SCOPE=files`,
  Schlüssel ist die sortierte Dateimenge, `orchestrator/state/mut-baselines.json`.
- 4d: `MUT_ONLY_BEFORE_REVIEW=1`: Folgt auf einen Gate-Lauf einer nach QA,
  prüft der erste nur den Vorlauf und stellt die Mutation zurück
  (`GATES_DEFER_MUTATION`, `mutation_deferred` in `gates.json`). Endet dieser
  Lauf rein mit error, holt der Verifier die Mutation im selben Lauf nach.
  Der Orchestrator rechnet vor dem Review nach, falls der letzte Lauf noch
  etwas zurückgestellt hat; DONE mit zurückgestellter Mutation ist FATAL.
- Prompts 50 und 60: überlebende Mutanten aus `{{MUT_REPORT}}` als Befunde
  mit Zeile und Mutator; im Rework neue Tests gegen sie.
- Dokumentation: README, RUNBOOK (HALT, Signal, Eingriffe des Betreibers
  während eines Laufs, Mutationstests), Preset `r-paket`,
  `config.env.example`, `contracts/PROTOCOLS.md`,
  `orchestrator/gates.d/README.md`; Version 1.2.0 in `CITATION.cff` und
  `.zenodo.json`.
- Selbsttests: T-11 neu; T-4, T-6, T-7, T-8, T-9 und T-10 erweitert.

### Belege

Rot-Proben: dieselben Szenarien wie in den neuen Tests, in einer sonst
aktuellen Fixture-Kopie mit den Dateien aus `v1.1.1`
(`git show v1.1.1:<pfad>`; für Probe 3 auch die alte `.gitignore`, deren
neue Zeile die alte Namensform schon abdeckte):

```text
$ bash rotproben.sh <template>   # Prüfskript außerhalb des Repos, 2026-12-02 11:46
== 1 Rollback: versionierte Datei außerhalb des Territoriums (T-7 tracked)
rc=2
WARN: reviewer verletzt Territorium: BACKLOG.md — genau ein Retry mit Hinweis
FATAL: reviewer verletzt Territorium wiederholt: BACKLOG.md
BACKLOG.md gelöscht

== 2 STOP während 40-build (T-7 stop-phase)
rc=2
WARN: builder verletzt Territorium: orchestrator/STOP — genau ein Retry mit Hinweis
FATAL: builder verletzt Territorium wiederholt: orchestrator/STOP

== 3 zweiter Start nach gescheiterter QA-Routenprobe (T-6)
rc=2
FATAL: QA-Routenprobe strict fehlgeschlagen.
rc=2
FATAL: Arbeitsbaum vor Lauf nicht sauber: orchestrator/logs/qa-probe-20261202-114622-1.md

== 4 Status nach „Lauf beendet“ mit MAX_MS_PER_RUN=1 (T-11 status, T-4)
rc=0
| M1 | Zweites Mini-Meilenstein laeuft gruen | 🔨 | Phase done · Runde 1 |

== 5 Status während 40-build (T-11 status)
rc=0
summary.phase während 40-build: 30-plan-approved

== 6 harte Grenze PHASE_TIMEOUT=4 bei laufender Ausgabe (T-11 idle-hard)
rc=2
WARN: Transportfehler builder/40-build rc=124 — Retry 1/1 in 0s; keine Runde verbraucht
FATAL: builder/40-build rc=124; siehe /tmp/harness-rotprobe.tavFeT/hard/orchestrator/logs/M0-40-build-r1-a2-20261202-114637.log

== 7 Leerlauf: Attrappe schreibt eine Datei und schweigt; PHASE_TIMEOUT=6 (T-11 idle-silent)
rc=2
WARN: Transportfehler builder/40-build rc=124 — Retry 1/1 in 0s; keine Runde verbraucht
FATAL: builder/40-build rc=124; siehe /tmp/harness-rotprobe.tavFeT/idle/orchestrator/logs/M0-40-build-r1-a2-20261202-114649.log
Teilarbeit zurückgerollt

== 8 86-mutgate: rc 3 mit unmutated.json, ohne Bericht (T-8 mut2-red)
alt rc=2: mutgate: Werkzeug starb vor der Mutation (rc=3, Report fehlt: reports/mutation/mutation.json)

== 9 r-tests.R mit zwölf Fehlschlägen vor einer grünen Datei (T-10 many-fails)
alt rc=1: r-tests: fail — 12 Tests in tests/testthat; 12 fehlgeschlagen, 0 Fehler, 0 übersprungen

== 10 alter Adapter: roter Test im Satz, muttest-Grenze und Ergebnisspalten (T-10 Adapter)
alt rc=0
harness-probe-timeout: 6e+05 
harness-probe-cols: file,context,test,nb,failed,skipped,error,warning,user,system,real,passed,result 
Bericht trotz rotem Test: Killed 6

real	0m44.169s
```

Am neuen Stand prüfen dieselben Szenarien die Tests im Gesamtlauf unten:
`BACKLOG.md` nach dem Rollback wiederhergestellt (T-7 `tracked`); STOP ohne
Verletzung, Halt vor der nächsten Phase (T-7 `stop-phase`); der zweite Start
scheitert wieder an der Probe (T-6); M1 nach Laufende offen, während
`40-build` zeigt `summary.json` `40-build` (T-11 `status`); HALT nach
Leerlauf und harter Grenze ohne Retry, die Teilarbeit bleibt (T-11
`idle-*`); `mutgate: fail` mit Testnamen (T-8 `mut2-red`); T-10 verlangt
`r-tests: fail — 14 Tests in tests/testthat; 12 fehlgeschlagen, 0 Fehler,
0 übersprungen`, `harness-probe-timeout: Inf`, die Spalten
`file,test,failed,error,dir` und für den roten Vorlauf Exit 3.

Referenzlauf vor jeder Änderung: `A6 PASS` für zwölf Prüfungen, 1 min 52 s.
shellcheck meldete beim Betreiber gegenüber v1.1.1 fünf neue Warnungen,
alle behoben. Vier am 29.11.: unbenutzte Schleifenvariablen in
`orchestrator/orchestrate.sh` und `orchestrator/lib/mut-watch.sh`, ein
unbenutztes `MUT2_LAST` und ein ungequotetes `done` als grep-Argument in
T-8. Eine weitere bei der Nachprüfung am 02.12. mit shellcheck 0.11.0: ein
ungequotetes `done` als Argument von `status.sh` in T-4 (SC1010). Hier ist
shellcheck nicht installiert und lief nicht erneut.

```text
$ bash tests/template/run-all.sh   # Start 2026-12-02 12:03:52 CET; Auszug: Abschnittsköpfe, Ergebnis- und die neuen Belegzeilen
===== test-t1-bootstrap.sh =====
T-1 PASS: bootstrap=2 summary=contract-v1 repo-env=absent mcp-manifest=pinned secrets=isolated tunnel=0
===== test-t2-rework.sh =====
T-2 PASS: milestones=2 gates=2 red=1 rework=1 transport-retry=1 territory-retry=1 done=2 exit=0
===== test-t3-ladder.sh =====
T-3 PASS: rebuild=r4 arbiter=HUMAN arbiter-effort=reviewer-cmd parked=M0 escalation=present,resume=git-rm exit=3
===== test-t4-ops.sh =====
T-4 PASS: notify=DONE,PARKED watchdog=STALE double-start=isolated foreign-lock=FATAL status-precedence=parked status-after-run=next-open watchdog-exit=1
===== ../../orchestrator/mcp/tests/test_allowlist.py =====
test_allowlist: 72/72 OK
===== test-t6-qa-autonomy.sh =====
T-6 evidence probe: Approval mode overridden to "default" because the current folder is not trusted.
T-6 PASS: qa=active qa-park=pre-round qa-probe=logged,strict-FATAL,input-ignored,restart-clean autonomy0=8-distinct-phases digit-free-ids=2
===== test-t7-integrity.sh =====
T-7 evidence signal.log: [20261202-120452] Abbruch durch Signal INT: kein Rollback; vor dem Neustart den Arbeitsbaum prüfen (git status).
T-7 evidence loss.log: [20261202-120455] FATAL: Sicherung der Modellphase unvollständig (/tmp/harness-model-baseline.237810.5UcRDu, fehlt: Sicherungsverzeichnis oder Log-Manifest); nichts zurückgesetzt, nichts gelöscht. Arbeitsbaum prüfen.
T-7 evidence tracked.log: [20261202-120456] WARN: reviewer verletzt Territorium: BACKLOG.md — genau ein Retry mit Hinweis
T-7 evidence stop-phase.log: [20261202-120505] FATAL: STOP-Datei gefunden — vor der nächsten Phase angehalten.
T-7 evidence stop-violation.log: [20261202-120508] WARN: builder verletzt Territorium: docs/forbidden-by-builder.md — genau ein Retry mit Hinweis
T-7 PASS: hidden-territory=rollback tracked-file=restored stop=not-territory,not-committed signal=exit-130 snapshot-loss=FATAL logs=hash-protected env=allowlisted flags=expanded ban-list=yolo,bypass,auto,resume safe-edit-modes=auto_edit,auto-edit verdict-round=stale,missing=FATAL resume=git-rm guards=explicit preflight=contracts manifest=cycle qa-bound=validated deps=FATAL identity=FATAL preset-hooks=accepted
===== test-t8-gates.sh =====
T-8 evidence mut2-red: mutgate: fail (unmutierter Vorlauf rot, kein Mutant gelaufen; 1 Tests: tests/unit/test-a.R: a fails [fehlgeschlagen])
T-8 evidence mut2-flake-off: mutgate: fail (score=62.5 required=65 baseline=n/a floor=50; 2.50 Punkte unter der Schwelle, mehr als MUT_FLAKE_MARGIN=0, ohne Flake-Rerun)
T-8 evidence mut2-flake-far: mutgate: fail (score=62.5 required=82.5 baseline=n/a floor=50; 20.00 Punkte unter der Schwelle, mehr als MUT_FLAKE_MARGIN=5, ohne Flake-Rerun)
T-8 evidence mut2-reuse-2: mutgate: pass (übernommen aus M0 r1, c23de53; score=62.5 required=60.50 baseline=62.5 floor=50)
T-8 evidence mut2-reuse-approval: mutgate: pass (übernommen aus M0 r1, c23de53; score=71.43 required=60.50 baseline=71.43 floor=50)
T-8 evidence mut2-scope-other: mutgate: pass (score=62.5 required=60 baseline=62.5 floor=50)
T-8 evidence mut2-scope-global: mutgate: fail (score=62.5 required=98.00 baseline=100 floor=50; 35.50 Punkte unter der Schwelle, mehr als MUT_FLAKE_MARGIN=0, ohne Flake-Rerun)
T-8 evidence mut2-defer: mutgate: zurückgestellt bis zum Gate-Lauf nach QA (MUT_ONLY_BEFORE_REVIEW; unmutierter Vorlauf grün)
T-8 evidence defer-verifier: verifier: Lauf rein error, kein Lauf nach QA folgt; zurückgestellte Mutation läuft jetzt
T-8 evidence watch: mut-watch: Worker 281561 rechnet seit 3s zu 102 % ohne Kindprozess: hängt im Rahmencode, wird beendet
T-8 PASS: gate-error=2-retries-no-round rc5=fail mutgate=pass,ratchet-fail,error,red-prerun,flake-margin,reuse,baseline-scope,deferral trace=pass golden-adr=fail,pass territory-marker=current mut-watch=hung-worker,maxkill,cleanup
===== test-t9-install.sh =====
T-9 PASS: project-files=untouched merge=gitignore,gitattributes,Rbuildignore quellen=ignored katalog=versioned exec-bits=100755(filemode=false) fresh-clone=executable docs-conflict=reported dry-run=no-change idempotent=yes dirty=FATAL
===== test-t10-r-paket.sh =====
T-10 evidence reuse: mutgate: pass (übernommen aus M1 r1, 331a886; score=83.33 required=81.33 baseline=83.33 floor=50)
T-10 evidence adapter: r-mutation: Zeitlimit je Mutant: 5 s (MUT_TEST_TIMEOUT=5 s, 1 × unmutierter Lauf = 1 s)
T-10 evidence adapter timeouts: r-mutation: 1 Mutanten über dem Zeitlimit, im Bericht als Timeout
T-10 evidence adapter columns: harness-probe-cols: file,test,failed,error,dir 
T-10 PASS: install=tools/install-into.sh preset-blocks=config-env,toolchain m0=done gates=deps,lint,tests,trace,territory,mutgate,golden-adr R/=unchanged rbuildignore=complete r-tests=no-abort-after-10 mutation=muttest,score=83.33,fail@90,pass@65,reuse adapter=exclude,stage-extra,timeout,red-prerun,prerun-only,config-errors,timeout-inf,narrow-columns
===== test-t11-phasen.sh =====
T-11 evidence status: 40-build; | M1 | Zweites Mini-Meilenstein laeuft gruen | ⬜ | offen |
T-11 evidence idle-silent: [20261202-120654] HALT: Modellphase builder/40-build (M0 r1, Versuch 1) beendet, ohne Aktivität seit 3s (PHASE_IDLE_TIMEOUT; weder Dateien im Arbeitsbaum noch das Modell-Log haben sich geändert). Kein
T-11 evidence idle-hard: [20261202-120700] HALT: Modellphase builder/40-build (M0 r1, Versuch 1) beendet, harte Grenze PHASE_TIMEOUT=4s erreicht. Kein Rollback: Arbeitsbaum steht zur Sichtung; Sicherung der Phase unter /tmp/h
T-11 evidence idle-transport: [20261202-120706] HALT: Modellphase builder/40-build (M0 r1, Versuch 1) beendet, harte Grenze PHASE_TIMEOUT=4s erreicht. Kein Rollback: Arbeitsbaum steht zur Sichtung; Sicherung der Phase unter /tmp/h
T-11 evidence idle-hard-nobin: [20261202-120721] HALT: Modellphase builder/40-build (M0 r1, Versuch 1) beendet, harte Grenze PHASE_TIMEOUT=4s erreicht. Kein Rollback: Arbeitsbaum steht zur Sichtung; Sicherung der Phase unter /tmp/h
T-11 evidence mut-off: call prerun=0 files=src/setup.txt;call prerun=0 files=src/setup.txt;call prerun=0 files=src/kapitel-eins.txt;call prerun=0 files=src/kapitel-eins.txt
T-11 evidence mut-on: call prerun=1 files=src/setup.txt;call prerun=0 files=src/setup.txt;call prerun=1 files=src/kapitel-eins.txt;call prerun=0 files=src/kapitel-eins.txt
T-11 evidence mut-on-noqa: call prerun=0 files=src/setup.txt;call prerun=0 files=src/kapitel-eins.txt
T-11 evidence mut-on-error: call prerun=1 files=src/setup.txt;call prerun=0 files=src/setup.txt;call prerun=1 files=src/setup.txt;call prerun=0 files=src/setup.txt;call prerun=1 files=src/kapitel-eins.txt;call prerun=0 files=src/kapitel-eins.txt
T-11 PASS: status=phase-start,gates,run-end-open idle=halt,no-rollback,no-retry hard-limit=halt,also-without-timeout-binary transport-pattern+124=no-retry active=not-idle mut-only-before-review=off,on,no-qa,pure-error
===== test-t5-behavior.sh =====
T-5B PASS: territory-enforcement flag-ban sandbox-guard lock-orphan qa-park mcp-allowlist executed
===== test-t5-inventory.py =====
T-5 PASS: target=versioned rows=112 static=101 behavior=6 omitted=5 categories=ORCH=12,AGENT=5,D12=64,PATCH=15,D14=7,NEW=9 exact-ids=PASS cross-file=PASS
A6 PASS: T-1 T-2 T-3 T-4 MCP-Allowlist T-5B T-5 T-6 T-7 T-8 T-9 T-10 T-11
real	4m16.066s
(Exit 0)
```

### Bekannte Schulden und offene Risiken

- Ohne `timeout`-Programm beendet die Aufsicht nur den Hauptprozess des
  Versuchs, keine Prozessgruppe.
- Die Aufsicht tastet je ein Zehntel der kleineren Grenze ab, höchstens alle
  60 s; Leerlauf wird bis zu einen Schritt später erkannt. Jeder Schritt
  durchsucht den Arbeitsbaum mit `find -newer` bis zum ersten Treffer.
- Der Ausschluss von STOP in `park()` ist vorsorglich; kein eigener Test.
- Vertagt: ein Gate für einen vollen Mutationslauf über feste Dateien mit
  Übernahme des Berichts aus `86-mutgate`; `notify.sh` sendet bei leerem
  `NOTIFY_ENABLED`, obwohl das Log `NOTIFY=aus` meldet; Freigabeschlüssel
  äquivalenter Mutanten mit Quellzeile; Archiv der Mutationsberichte je
  Gate-Lauf; fehlende geschützte Eingaben vor den Gates als error; QA-Zitate
  nur wörtlich mit Fundstelle.

### Nächster klarer Einstiegspunkt

Nach Commit, Tag `v1.2.0` und GitHub-Release: DOI der Fassung 1.2.0 in README
(Zitieren) und `CITATION.cff` eintragen.

## Nachtrag 1.1.1 — 2026-10-23

Auftrag des Betreibers: Lücke in `verdict()` schließen; das Verdict muss aus
der aktuellen Runde stammen, ein fehlendes oder älteres Verdict ist FATAL mit
klarer Meldung; Testfall in T-7, Suite grün, Commit, Tag `v1.1.1`, Push.

### Änderungen

- `verdict()` in `orchestrator/orchestrate.sh` erhält Runde und Phasenmarker
  und prüft `.round` gegen die laufende Runde: `Verdict fehlt`,
  `Verdict veraltet` (Runde kleiner) oder `Verdict passt nicht zur Runde`
  (andere Runde) enden mit FATAL. Die Meldung nennt Datei, gefundene und
  erwartete Runde sowie den Wiederanlauf.
- `verdict()` lief bisher in einer Befehlsersetzung; die FATAL-Zeile ging
  dadurch in die Variable statt auf die Konsole (nur `orchestrate.log` und
  der Status zeigten sie). Das Ergebnis steht jetzt in `VERDICT_VALUE`, wie
  bei `EXPANDED_ROLE_CMD` und `LAST_GATE_RC`; `fatal` läuft in der Hauptshell.
- Beim Prüfen des Wiederanlaufs gefunden: Phasen- und Parkmarker sind
  versioniert. Ein bloßes `rm` lässt den Arbeitsbaum unsauber, der PREFLIGHT
  bricht ab. Die Verdict-Meldung, der Fortsetzungstext in
  `ESCALATION-<MS>.md` (`park()`), RUNBOOK und README nennen deshalb
  `git rm` und einen Commit.
- Prompts 30 und 50, `orchestrator/handoff/SCHEMA.md` und
  `contracts/PROTOCOLS.md` verlangen `"round": <laufende Runde>`.
- T-7: Die Reviewer-Attrappe gibt in Runde 1 trotz rotem Gate PASS und
  schreibt in Runde 2 kein Verdict → FATAL `Verdict veraltet`; danach
  Wiederanlauf nach der Meldung (`git rm` des Markers, Commit) → frisches
  Verdict der Runde 2, M0 fertig. Zweiter Fall: Plan-Review ohne Verdict →
  FATAL `Verdict fehlt`. T-3 prüft den Fortsetzungstext mit `git rm`.
- Grenze: Innerhalb einer Runde unterscheidet die Prüfung die
  Infrastruktur-Wiederholungen der Gates nicht; zwischen ihnen ändert sich der
  Code nicht, es laufen nur die Gates erneut.

### Belege

Rot-Probe: dasselbe Szenario gegen `orchestrator/orchestrate.sh` aus `HEAD`
(v1.1.0), Attrappe mit der neuen Probe:

```text
alt: rc=0
[20261023-223154] RUN reviewer 50-code-review (M0 r1, Versuch 1)
[20261023-223155] RUN reviewer 50-code-review (M0 r2, Versuch 1)
[20261023-223156] === M0 DONE ===
alt: verdict-code.json M0 = {"round":1,"verdict":"PASS"}
alt: Tag done/M0 = vorhanden
alt: Review-Log r2 = fake-model: role=reviewer phase=50-code-review milestone=M0 round=2 scenario=T2 args=reviewer --fixture-safe
```

Wiederanlauf nach `Verdict veraltet` (neuer Orchestrator):

```text
1) Lauf mit Probe:
rc=2 FATAL: Verdict veraltet: orchestrator/handoff/M0/verdict-code.json stammt aus Runde 1, erwartet R
2) nur rm, Probe aus:
rc=2 FATAL: Arbeitsbaum vor Lauf nicht sauber: orchestrator/state/M0/code-review-r2-infra0.done
3) git rm + Commit:
rc=0 === M0 DONE ===
{"round":2,"verdict":"PASS"}
```

Entparken nach bisherigem RUNBOOK (`rm orchestrator/state/<MS>/parked`):

```text
1) Park:
rc=3
   parked versioniert: orchestrator/state/setup/parked
2) nur rm:
rc=2 FATAL: Arbeitsbaum vor Lauf nicht sauber: orchestrator/state/setup/parked
```

```text
$ bash tests/template/run-all.sh   # Start 2026-10-23 22:33:34 CEST; Auszug: Abschnittsköpfe, Ergebnis- und Belegzeilen
===== test-t1-bootstrap.sh =====
T-1 PASS: bootstrap=2 summary=contract-v1 repo-env=absent mcp-manifest=pinned secrets=isolated tunnel=0
===== test-t2-rework.sh =====
T-2 PASS: milestones=2 gates=2 red=1 rework=1 transport-retry=1 territory-retry=1 done=2 exit=0
===== test-t3-ladder.sh =====
T-3 PASS: rebuild=r4 arbiter=HUMAN arbiter-effort=reviewer-cmd parked=M0 escalation=present,resume=git-rm exit=3
===== test-t4-ops.sh =====
T-4 PASS: notify=DONE,PARKED watchdog=STALE double-start=isolated foreign-lock=FATAL status-precedence=parked watchdog-exit=1
===== ../../orchestrator/mcp/tests/test_allowlist.py =====
test_allowlist: 72/72 OK
===== test-t6-qa-autonomy.sh =====
T-6 PASS: qa=active qa-park=pre-round qa-probe=logged,strict-FATAL autonomy0=8-distinct-phases digit-free-ids=2
===== test-t7-integrity.sh =====
T-7 evidence stale-verdict.log: [20261023-223447] FATAL: Verdict veraltet: orchestrator/handoff/M0/verdict-code.json stammt aus Runde 1, erwartet Runde 2; die Review-Phase hat kein neues Verdict geschrieben. Nach Sichtung des Reviewer-Logs git rm orchestrator/state/M0/code-review-r2-infra0.done, committen und neu starten; die Review-Phase läuft dann erneut.
T-7 evidence missing-verdict.log: [20261023-223454] FATAL: Verdict fehlt: orchestrator/handoff/M0/verdict-plan.json (erwartet: Runde 1). Nach Sichtung des Reviewer-Logs git rm orchestrator/state/M0/plan-r1-reviewed.done, committen und neu starten; die Review-Phase läuft dann erneut.
T-7 PASS: hidden-territory=rollback logs=hash-protected env=allowlisted flags=expanded ban-list=yolo,bypass,auto,resume safe-edit-modes=auto_edit,auto-edit verdict-round=stale,missing=FATAL resume=git-rm guards=explicit preflight=contracts manifest=cycle qa-bound=validated deps=FATAL identity=FATAL preset-hooks=accepted
===== test-t8-gates.sh =====
T-8 PASS: gate-error=2-retries-no-round rc5=fail mutgate=pass,ratchet-fail,error trace=pass golden-adr=fail,pass territory-marker=current
===== test-t9-install.sh =====
T-9 PASS: project-files=untouched merge=gitignore,gitattributes,Rbuildignore quellen=ignored katalog=versioned exec-bits=100755(filemode=false) fresh-clone=executable docs-conflict=reported dry-run=no-change idempotent=yes dirty=FATAL
===== test-t10-r-paket.sh =====
T-10 PASS: install=tools/install-into.sh preset-blocks=config-env,toolchain m0=done gates=deps,lint,tests,trace,territory,mutgate,golden-adr R/=unchanged rbuildignore=complete mutation=muttest,score=83.33,fail@90,pass@65
===== test-t5-behavior.sh =====
T-5B PASS: territory-enforcement flag-ban sandbox-guard lock-orphan qa-park mcp-allowlist executed
===== test-t5-inventory.py =====
T-5 PASS: target=versioned rows=112 static=101 behavior=6 omitted=5 categories=ORCH=12,AGENT=5,D12=64,PATCH=15,D14=7,NEW=9 exact-ids=PASS cross-file=PASS
A6 PASS: T-1 T-2 T-3 T-4 MCP-Allowlist T-5B T-5 T-6 T-7 T-8 T-9 T-10
real	2m0.352s
(Exit 0)
```

## Umbau 1.1.0 — 2026-10-23

Auftrag: `04_Auftrag_Harness_Umbau.md`, Abschnitte A bis H; QA Weg A mit
Ersatz Weg C (H1), Rollenkommandos nach H8. Ausgeführt von Claude Code mit
Claude Opus 5.5 als Betreiber-Werkzeug. Umgebung: WSL2, Ubuntu 26.04, Checkout
auf `/mnt/c` mit `core.filemode=false`.

### Gelieferte Artefakte und Verträge

- A: Verbotslisten in `orchestrator/orchestrate.sh` erweitert. Neu gesperrt:
  `--approval-mode=yolo`, `--approval-mode yolo`, alles mit
  `dangerously-bypass` (auch `--dangerously-bypass-approvals-and-sandbox`),
  `--approval-mode auto` (H1), dazu beim Abgleich mit den echten `--help`
  gefunden `--allow-dangerously-skip-permissions` (Claude Code; der alte
  Ausdruck verlangte `--` direkt vor `dangerously`), `--permission-mode auto`
  (Claude Code, Klassifikator), `--approve-for-me` (Codex, automatische
  Prüfung), `--session-file` (Gemini, lädt eine Sitzung) und die
  Unterkommandos `resume`/`fork` (`codex exec resume --last`). `auto_edit` und
  `auto-edit` bleiben erlaubt. FATAL nennt das gefundene Muster. T-7: zehn
  Negativfälle nach dem Muster der `EXTRA_FLAGS`-Prüfung (Flag wörtlich im
  Kommando, damit die Sperrliste erreicht wird) und zwei Positivfälle
  (`--approval-mode auto_edit`, `--approval-mode auto-edit`) samt strikter
  Routenprobe.
- H1: Die strikte QA-Routenprobe schreibt die CLI-Ausgabe nach
  `orchestrator/logs/qa-probe-<ts>-<n>.log`; Log-Zeilen nennen den Pfad.
  T-6: simulierte Vertrauens-Rückstufung endet mit FATAL, Meldung im
  Probe-Log. `${QA_MODEL:-}` verhindert einen Abbruch unter `set -u`, wenn
  `QA_MODEL` fehlt.
- B: `projektierung/presets/r-paket/PRESET.md`; Gate-Kommandos im
  Betreiber-Territorium: `orchestrator/lib/r-deps.R`, `r-tests.R`,
  `r-check.sh`, `r-mutation.R`.
- C/H4/H5/H7: `tools/install-into.sh`; T-9.
- D/H1/H2/H3/H8: auskommentierter Drei-Anbieter-Block in
  `config.env.example`, `orchestrator/policies/qa-gemini.toml`; README
  Abschnitt 6 und 8, RUNBOOK.
- E: muttest-Adapter `orchestrator/lib/r-mutation.R`; muttest 0.3.0 schreibt
  bereits das Stryker-Schema, der Adapter reicht den Bericht unverändert durch.
- F: Fixture-Paket `tests/template/fixtures/r-paket/` (eine Funktion
  `clamp_add`, ein Abnahmetest), Szenario T-10 mit Skip-Exit 77 ohne R;
  `run-all.sh` wertet 77 nur bei T-10 als übersprungen und sagt das in der
  Schlusszeile.
- H8: T-3 belegt, dass der Schiedsrichter über `REVIEWER_CMD` dieselben
  Flags (`--effort max`) erhält; der Orchestrator braucht dafür keine Änderung.
- Testinfrastruktur: `materialize_tree` übernimmt die Dateimodi aus dem
  Git-Index statt aus dem Arbeitsbaum (auf `/mnt/c` sind fast alle Dateien
  lokal ausführbar); die Test-Repos entsprechen damit einem frischen Klon.
- G: README (Abschnitte 3 bis 8, 10 bis 12, 15, 16), RUNBOOK, AGENTS.md
  Regel 8, `orchestrator/gates.d/README.md`, STATUS.md über
  `orchestrator/status.sh`, Version 1.1.0 in `CITATION.cff` (Konzept-DOI bis
  zur Archivierung) und `.zenodo.json`.

### Belege an den echten Werkzeugen (23.10.2026)

Versionen: `codex-cli 0.164.0`, Gemini CLI `0.65.0`, `2.1.309 (Claude Code)`,
Qwen Code `0.26.0` (nur für `--help` und Quelltext, isoliert per
`npm install --ignore-scripts` ins Arbeitsverzeichnis der Sitzung, nicht
global), R 4.6.1, testthat 3.3.2, pkgload 1.5.3, muttest 0.3.0, pkgdown
2.2.1, bubblewrap 0.11.1, ripgrep 15.1.0.

- `--help`: Codex `-m/--model`, `-c/--config` („If it fails to parse as TOML,
  the raw string is used as a literal“), `-s/--sandbox` (read-only,
  workspace-write, danger-full-access), `--dangerously-bypass-approvals-and-sandbox`,
  `--approve-for-me`. Claude Code `--effort <level>` (low, medium, high, xhigh,
  max), `--permission-mode` (acceptEdits, auto, bypassPermissions, manual,
  dontAsk, plan), `--allowedTools`, `--allow-dangerously-skip-permissions`.
  Gemini `--approval-mode` (default, auto_edit, yolo, plan), `--policy`,
  `--allowed-tools` als veraltet markiert. Qwen Code `--approval-mode` (plan,
  default, auto-edit, auto, yolo), `--auth-type` (darunter openai),
  `--allowed-tools`.
- `codex debug models`: `gpt-6-astra` mit low, medium, high, xhigh, max,
  ultra. `codex models` ist kein Befehl; die CLI reicht ihn als Prompt an die
  interaktive Oberfläche weiter: `Error: stdin is not a terminal`.
- Modell-ID Gemini 4 Argon: ai.google.dev, Modellseite „Stable:
  gemini-4-argon“; geminicli.com/docs/cli/model: „Gemini CLI has not been
  optimized for Gemini 4 Argon“. Die eingebaute Modellliste der Gemini CLI
  0.65.0 enthält keine Gemini-4-Kennung.
- Gemini CLI 0.65.0, Quelltext des Pakets: `--policy` lädt im Nutzer-Tier
  (4 + priority/1000) und ersetzt `~/.gemini/policies`; Standardregel im
  Headless-Modus: `run_shell_command` → deny (Tier 1.010); verkettete
  Kommandos werden zerlegt und einzeln geprüft. Ordner-Vertrauen ist
  vorgegeben an (`folderTrust?.enabled ?? true`), `~/.gemini/.env` wird nur
  bei vertrautem Ordner gelesen; Meldung wörtlich:
  `Approval mode overridden to "default" because the current folder is not trusted.`
- Qwen Code 0.26.0, Quelltext: `--allowed-tools` landet in
  `permissions.allow`; eine Regel ohne `*` wie `run_shell_command(Rscript)`
  passt auf `Rscript` und `Rscript …`. Ordner-Vertrauen ist vorgegeben aus
  (`?? false`), dieselbe Rückstufungsmeldung; `~/.qwen/.env` ist als
  Nutzerdatei immer lesbar; ohne `--approval-mode` gilt `auto`.
- Gemini-Policy, Headless, `--approval-mode auto_edit`, Modell
  `gemini-3.8-flash` (die Policy ist modellunabhängig): mit
  `--policy qa-gemini.toml` liefen `Rscript -e 'cat(6*7)'` → `42`,
  `python3 -c …` und `Rscript … && python3 …` → `Tool execution denied by
  policy.`; ohne `--policy` alle drei verweigert.
- Claude Code, `-p --permission-mode acceptEdits`, Modell `claude-haiku-5-5`:
  mit `--allowedTools "Bash(Rscript:*)"` lief `Rscript` (`42`),
  `python3 -c …` und die Verkettung standen in `permission_denials`; ohne die
  Regel alle drei verweigert. Reine Lesebefehle wie `whoami` lässt Claude Code
  auch ohne Regel zu.
- Codex-Sandbox ohne Modellaufruf, `codex sandbox -c
  sandbox_mode=workspace-write -- curl … https://example.com`:
  `curl: (6) Could not resolve host: example.com`; dieselbe Abfrage ohne
  Sandbox: `http=200`. Schreiben im Arbeitsverzeichnis und unter `/tmp` ist in
  der Sandbox erlaubt.
- `claude -p --output-format json`: Ergebnisobjekt mit `modelUsage` (je
  antwortendem Modell), `permission_denials`, `safety_stops`.
- pkgdown 2.2.1: `build_site_github_pages()` setzt
  `override = list(destination = dest_dir)` (Vorgabe `"docs"`);
  `clean_site()` bricht auf einem nicht von pkgdown gebauten, nicht leeren
  Ziel mit „is non-empty and not built by pkgdown“ ab.
- muttest 0.3.0: `JSONMutationReporter` schreibt `$schema` des
  Stryker-Mutation-Testing-Report-Schemas, `files` → `mutants` mit `id`,
  `mutatorName`, `replacement`, `location.start.line`, `status` (Killed,
  Survived, NoCoverage, RuntimeError). Probe am Fixture: 6 Mutanten, 5 Killed,
  1 Survived (`> → >=`, Zeile mit `if (total > upper)`); die jq-Logik von
  86-mutgate ergibt 83.33.

Echter PREFLIGHT mit dem Beispielblock (Weg A), Template-Kopie,
`orchestrator/STOP` gesetzt, `setsid -w … < /dev/null` aus einer Shell ohne
Terminal (`tty`: „not a tty“):

```text
orchestrate.sh rc=2
[20261023-203352] CONFIG: AUTONOMY=2 PLAN<=2 REWORK<=8 REBUILD@r4 ARBITER+2 TIMEOUT=3600 RETRY=2x/120s GATE_ERROR_RETRIES=2 MAX_MS=4 QA=1(ab nie) ROLE_GUARDS=on NOTIFY=aus BUILDER=codex REVIEWER=claude
[20261023-203356] QA-Routenprobe bestanden (gemini-4-argon); Ausgabe: orchestrator/logs/qa-probe-20261023-203352-1.log
[20261023-203356] === M0 start ===
[20261023-203356] FATAL: STOP-Datei gefunden — vor der nächsten Phase angehalten.
--- Probe-Log ---
Warning: 256-color support not detected. Using a terminal with at least 256-color support is recommended for a better visual experience.
OK
```

Damit bestanden: `--help` aller drei CLIs mit den Pflicht-Flags
(`--sandbox --model --config`, `--permission-mode --model --effort
--allowedTools`, `--approval-mode --policy --model`), die sicheren Modi, die
Verbotslisten und die QA-Routenprobe ohne Terminal. FATAL folgt erst durch die
STOP-Datei vor der ersten Modellphase.

Builder- und Reviewer-Kommando je einmal wie in `run_model`
(`env -i PROMPT_FILE PATH HOME LANG bash -c "$CMD"`), Prompt „Antworte nur:
OK“: Builder rc=0, `OK`, 7 s; Reviewer rc=0, `OK`, 9 s. Codex-Sitzungsdatei:
`"model":"gpt-6-astra","effort":"max","sandbox":{"type":"workspace-write","network_access":false,…},"approval":"never"`.
Claude-Code-Transkript: `"model":"claude-opus-5-5"`, `"effort":"max"`.
Weg C wurde nicht ausgeführt (kein OpenRouter-Schlüssel, Qwen Code nicht
installiert); Flags und Shell-Regel sind über `--help` und den Quelltext von
0.26.0 belegt.

Rot-Probe: die neuen T-7-Sperrfälle gegen `orchestrator/orchestrate.sh` aus
`HEAD` (vor dem Umbau), je eine Modellphase:

```text
alt: --approval-mode=yolo                             rc=0 (kein FATAL, PREFLIGHT bestanden)
alt: --approval-mode yolo                             rc=0 (kein FATAL, PREFLIGHT bestanden)
alt: --dangerously-bypass-approvals-and-sandbox       rc=0 (kein FATAL, PREFLIGHT bestanden)
alt: --approval-mode auto                             rc=0 (kein FATAL, PREFLIGHT bestanden)
alt: --allow-dangerously-skip-permissions             rc=0 (kein FATAL, PREFLIGHT bestanden)
alt: resume --last                                    rc=0 (kein FATAL, PREFLIGHT bestanden)
```

### Messung H4: Mehraufwand je Modellaufruf

Je Lauf ein Orchestrator-Aufruf mit `AUTONOMY_LEVEL=0`, also genau eine
Modellphase (10-acceptance, Attrappe), danach Rücksetzen auf den
Ausgangscommit; ignorierte Quellen bleiben liegen. Median aus drei Läufen.
Textspiegel: `quellen/text` ohne `_ocr` (174 Quellen laut `INDEX.tsv`, 303
Dateien, 39 MB); Rohdaten synthetisch (`/dev/urandom`, 900 MB und 400 MB).

```text
/mnt/c (Windows-Temp, 9p)
ohne Quellen                       3.70 s  (Läufe: 3.69 3.70 3.70)
Textspiegel: 303 Dateien, 39M
mit Textspiegel                    24.20 s  (Läufe: 23.97 24.20 24.23)
Rohdaten (synthetisch): 1.3G
mit Textspiegel + 1,3 GB Rohdaten  56.50 s  (Läufe: 56.90 55.31 56.50)

WSL-Dateisystem (ext4, ~/.cache)
ohne Quellen                       0.40 s  (Läufe: 0.40 0.41 0.40)
Textspiegel: 303 Dateien, 39M
mit Textspiegel                    3.96 s  (Läufe: 3.98 3.96 3.93)
```

Mehraufwand auf `/mnt/c`: rund 20 s je Aufruf für den Textspiegel, rund 32 s
zusätzlich für 1,3 GB Rohdaten. Er wächst vor allem mit der Dateizahl (je
Datei mehrere Prozessstarts in `snapshot_worktree` und `ownership_check`).
Messordner wurden danach gelöscht. Messskript (Kern):

```bash
prepare_orchestrator_case T2 "$REPO"   # tests/template/lib.sh
sed -i 's/^AUTONOMY_LEVEL=3$/AUTONOMY_LEVEL=0/; s/^ACCEPTANCE_TERRITORY_PROBE=1$/ACCEPTANCE_TERRITORY_PROBE=0/; s/^ACCEPTANCE_TRANSPORT_PROBE=1$/ACCEPTANCE_TRANSPORT_PROBE=0/' "$REPO/orchestrator/config.env"
# je Lauf: git reset --hard <start>; Tags löschen; git clean -qfd -e config.env -e toolchain.json;
# orchestrator/state/M0, handoff/M0 und Logs entfernen; dann Wanduhrzeit von
# bash orchestrator/orchestrate.sh (genau eine Phase) messen
```

### Ausgeführte Befehle und echter Output

```text
$ bash -n orchestrator/orchestrate.sh orchestrator/lib/r-check.sh tools/install-into.sh tests/template/*.sh
$ Rscript -e "invisible(parse('<datei>'))"   # für orchestrator/lib/*.R
(keine Ausgabe; Exit 0)

$ bash tests/template/run-all.sh   # Start 2026-10-23 20:56:25 CEST; Auszug: Abschnittsköpfe, Ergebnis- und Belegzeilen
===== test-t1-bootstrap.sh =====
T-1 PASS: bootstrap=2 summary=contract-v1 repo-env=absent mcp-manifest=pinned secrets=isolated tunnel=0
===== test-t2-rework.sh =====
T-2 PASS: milestones=2 gates=2 red=1 rework=1 transport-retry=1 territory-retry=1 done=2 exit=0
===== test-t3-ladder.sh =====
T-3 PASS: rebuild=r4 arbiter=HUMAN arbiter-effort=reviewer-cmd parked=M0 escalation=present exit=3
===== test-t4-ops.sh =====
T-4 PASS: notify=DONE,PARKED watchdog=STALE double-start=isolated foreign-lock=FATAL status-precedence=parked watchdog-exit=1
===== ../../orchestrator/mcp/tests/test_allowlist.py =====
test_allowlist: 72/72 OK
===== test-t6-qa-autonomy.sh =====
T-6 evidence probe: Approval mode overridden to "default" because the current folder is not trusted.
T-6 PASS: qa=active qa-park=pre-round qa-probe=logged,strict-FATAL autonomy0=8-distinct-phases digit-free-ids=2
===== test-t7-integrity.sh =====
T-7 evidence ban-gemini-yolo-eq.log: [20261023-205722] FATAL: gefährlicher Bypass-/Full-Access-/Auto-Freigabe-Modus in Rollenkommando gefunden: --approval-mode=yolo
T-7 evidence ban-gemini-yolo-space.log: [20261023-205723] FATAL: gefährlicher Bypass-/Full-Access-/Auto-Freigabe-Modus in Rollenkommando gefunden: --approval-mode yolo
T-7 evidence ban-codex-bypass.log: [20261023-205724] FATAL: gefährlicher Bypass-/Full-Access-/Auto-Freigabe-Modus in Rollenkommando gefunden: dangerously-bypass-approvals-and-sandbox
T-7 evidence ban-codex-bypass-generic.log: [20261023-205725] FATAL: gefährlicher Bypass-/Full-Access-/Auto-Freigabe-Modus in Rollenkommando gefunden: dangerously-bypass-hook-trust
T-7 evidence ban-qwen-auto.log: [20261023-205726] FATAL: gefährlicher Bypass-/Full-Access-/Auto-Freigabe-Modus in Rollenkommando gefunden: --approval-mode auto
T-7 evidence ban-claude-allow-skip.log: [20261023-205727] FATAL: gefährlicher Bypass-/Full-Access-/Auto-Freigabe-Modus in Rollenkommando gefunden: dangerously-skip-permissions
T-7 evidence ban-claude-auto.log: [20261023-205728] FATAL: gefährlicher Bypass-/Full-Access-/Auto-Freigabe-Modus in Rollenkommando gefunden: --permission-mode auto
T-7 evidence ban-codex-approve-for-me.log: [20261023-205729] FATAL: gefährlicher Bypass-/Full-Access-/Auto-Freigabe-Modus in Rollenkommando gefunden: --approve-for-me
T-7 evidence ban-codex-resume.log: [20261023-205730] FATAL: Resume-/Session-Flags sind verboten; jede Phase ist eine frische Session: resume
T-7 evidence ban-gemini-session-file.log: [20261023-205731] FATAL: Resume-/Session-Flags sind verboten; jede Phase ist eine frische Session: --session-file
T-7 evidence allow-gemini-auto-edit.log: [20261023-205733] QA-Routenprobe bestanden (fake-qa); Ausgabe: orchestrator/logs/qa-probe-20261023-205732-1.log
T-7 evidence allow-qwen-auto-edit.log: [20261023-205734] QA-Routenprobe bestanden (fake-qa); Ausgabe: orchestrator/logs/qa-probe-20261023-205734-1.log
T-7 PASS: hidden-territory=rollback logs=hash-protected env=allowlisted flags=expanded ban-list=yolo,bypass,auto,resume safe-edit-modes=auto_edit,auto-edit guards=explicit preflight=contracts manifest=cycle qa-bound=validated deps=FATAL identity=FATAL preset-hooks=accepted
===== test-t8-gates.sh =====
T-8 PASS: gate-error=2-retries-no-round rc5=fail mutgate=pass,ratchet-fail,error trace=pass golden-adr=fail,pass territory-marker=current
===== test-t9-install.sh =====
T-9 evidence install: install-into: neu 89, unverändert 0, Konflikte 1, Ausführungsrechte nachgetragen 0
T-9 evidence modes: 15 executables 100755, control git add -> 100644
T-9 evidence docs: - docs/ ist im Zielrepo ignoriert (.gitignore:2:docs/); Specs und ADRs unter docs/ würden nie versioniert
T-9 PASS: project-files=untouched merge=gitignore,gitattributes,Rbuildignore quellen=ignored katalog=versioned exec-bits=100755(filemode=false) fresh-clone=executable docs-conflict=reported dry-run=no-change idempotent=yes dirty=FATAL
===== test-t10-r-paket.sh =====
T-10 evidence mutation: mutgate: pass (score=83.33 required=65 baseline=83.33 floor=50)
T-10 evidence toolchain: toolchain: runtime R ok — Rscript (R) version 4.6.1 (2026-06-24)
T-10 evidence gates: {"deps":"pass","lint":"pass","tests":"pass","trace":"pass","territory":"pass","mutgate":"pass","golden-adr":"pass"}
T-10 evidence check: r-check: pass — Status: OK
T-10 PASS: install=tools/install-into.sh preset-blocks=config-env,toolchain m0=done gates=deps,lint,tests,trace,territory,mutgate,golden-adr R/=unchanged rbuildignore=complete mutation=muttest,score=83.33,fail@90,pass@65
===== test-t5-behavior.sh =====
T-5B PASS: territory-enforcement flag-ban sandbox-guard lock-orphan qa-park mcp-allowlist executed
===== test-t5-inventory.py =====
T-5 PASS: target=versioned rows=112 static=101 behavior=6 omitted=5 categories=ORCH=12,AGENT=5,D12=64,PATCH=15,D14=7,NEW=9 exact-ids=PASS cross-file=PASS
A6 PASS: T-1 T-2 T-3 T-4 MCP-Allowlist T-5B T-5 T-6 T-7 T-8 T-9 T-10
real	1m50.086s
(Exit 0)
```

Gegenprobe T-10 ohne R (`env -i PATH=<nur dirname und bash>`):
`T-10 übersprungen: R fehlt`, Exit 77.

### Bekannte Schulden und offene Risiken

- QA Weg C ist nur über `--help` und den Quelltext belegt, die Routenprobe
  ist offen; Weg B (Antigravity) ist dokumentiert, nicht konfiguriert.
- Den Wortlaut des Modellwechsel-Hinweises im Textmodus von `claude -p`
  dokumentiert Anthropic nicht; das RUNBOOK nennt geprüfte Nachweise
  (Sitzungsprotokoll, optional `--output-format json`).
- Die Verbotslisten erfassen keine Kurzflags (`-y`, `-c`, `-r`) und keine
  Freigaben in CLI-Einstellungsdateien unter `HOME` (README Abschnitt 8).
- Der Mehraufwand des Textspiegels (rund 20 s je Modellaufruf auf `/mnt/c`)
  entsteht vor allem aus Prozessstarts je Datei; gebündeltes Hashen könnte ihn
  senken, ohne die Prüfung abzuschwächen. Nicht Teil dieses Auftrags.
- Beobachtung außerhalb des Auftrags: `verdict()` prüft das Feld `round`
  nicht gegen die laufende Runde; schreibt ein Reviewer-Lauf kein neues
  Verdict, liest der Orchestrator das der Vorrunde. Behoben in 1.1.1.
- Zenodo vergibt die DOI für 1.1.0 erst mit der Archivierung (GitHub-Release);
  danach `CITATION.cff` und README Abschnitt 16 nachtragen.
- Die Probeaufrufe der echten CLIs liegen als gewöhnliche Sitzungsdaten unter
  `~/.codex/sessions`, `~/.claude/projects` und `~/.gemini/tmp`.

### Nächster klarer Einstiegspunkt

Schritt 5 der Startanleitung: `tools/install-into.sh` im Zielrepo, offene
Punkte nach dem Bericht lösen (docs/ und pkgdown), danach das Preset
`r-paket`, Abschnitt „Einsetzen in ein bestehendes Paket“.

## Rework 1 — 2026-08-06

### Gelieferte Artefakte und Verträge

- R1: `orchestrator/secrets.env` wird unversioniert mit Modus 600 angelegt;
  Bootstrap migriert Tunnel-/API-Geheimnisse. Modellphasen laufen mit
  `env -i` und rollenbezogener Allowlist. Rekursives MCP-`grep` ist auf vier
  Verzeichniswurzeln beschränkt und erzwingt `--exclude=*.env`.
- R2: `changed_paths()` prüft ungetrackte Pfade ohne
  `--exclude-standard`, filtert nur die versionierte
  `artifact-paths.allowlist` und schützt jedes vorherige Modelllog/Prompt per
  Hash-Snapshot. Lock-Anlage ist atomar; Doppelstarts verändern den laufenden
  Heartbeat nicht.
- R3/R4: Git-Identität, Vertragspfade, Kriterienformat, deps-Zyklen,
  Ziel-deps, Prompt-Rendering und expandierte Rollenkommandos scheitern
  benannt. Git-Commit/Tag/PROGRESS-Fehler werden explizit geprüft.
  `ROLE_GUARDS=off` ist der einzige Abschalter und erscheint in Log/Summary.
- R5: Reine Gate-Infrastrukturfehler werden zweimal in derselben Runde
  wiederholt und danach als Infrastruktur geparkt. rc 126/127 sind
  standardmäßig `error`, sonstige rc>0 `fail`; `GATE_ERROR_CODES` ist
  konfigurierbar. Territory-Marker binden Runde und Phasen-Basis-SHA.
- R6: Manifestindex-basierte QA-Pflicht, aktive Fake-QA, QA-Park und
  rundenbezogene Marker ermöglichen ziffernlose IDs und acht eindeutige
  Autonomiestufe-0-Fortschritte.
- R7: Reviewer-/QA-Territoriumshooks, fertige Preset-Zeilen und
  `docs/template/` als löschbarer interner Dokumentraum.
- R8: eindeutige Versuchszähler in Logs, versioniertes `T5-SOLL.md`, sechs
  ausgeführte T‑5-Verhaltensbelege, synthetische Mutgate-/Trace-/Golden-
  Fixtures, aktualisierte Prompt-/Ankerhinweise sowie
  `REWORK-1-NACHWEIS.md`.

### Ausgeführte Befehle und echter Output

```text
$ bash -n bootstrap.sh orchestrator/orchestrate.sh orchestrator/mcp/start.sh orchestrator/status.sh orchestrator/verifier.sh orchestrator/gates.d/_lib.sh orchestrator/gates.d/82-territory.sh.example tests/template/*.sh tests/template/fixtures/gates/*.sh
$ python3 -m py_compile orchestrator/mcp/server.py orchestrator/mcp/tests/test_allowlist.py tests/template/test-t5-inventory.py
(keine Ausgabe; Exit 0)

$ python3 orchestrator/mcp/tests/test_allowlist.py
test_allowlist: 63/63 OK

$ bash tests/template/test-t6-qa-autonomy.sh
T-6 PASS: qa=active qa-park=pre-round autonomy0=8-distinct-phases digit-free-ids=2

$ bash tests/template/test-t7-integrity.sh
T-7 PASS: hidden-territory=rollback logs=hash-protected env=allowlisted flags=expanded guards=explicit preflight=contracts manifest=cycle qa-bound=validated deps=FATAL identity=FATAL preset-hooks=accepted

$ bash tests/template/test-t8-gates.sh
T-8 PASS: gate-error=2-retries-no-round rc5=fail mutgate=pass,ratchet-fail,error trace=pass golden-adr=fail,pass territory-marker=current

$ HARNESS_MCP_PYTHON=<externes-python-mit-mcp-1.28.1> bash tests/template/run-all.sh
A6 PASS: T-1 T-2 T-3 T-4 MCP-Allowlist T-5B T-5 T-6 T-7 T-8
```

Die vollständigen Negativausgaben stehen in
`docs/template/ABNAHME.md`; die Zuordnung jedes historischen Befunds in
`docs/template/REWORK-1-NACHWEIS.md`.

### Bekannte Schulden und offene Risiken

- Der echte Cloudflare-Tunnelpfad blieb bewusst ungeöffnet (`tunnel=0`).
- B‑14 wird gemäß Auftrag nicht rückwirkend verändert.
- R1–R8 und der Push gehören in diesem Template-Wartungslauf zum
  Betreiber-Werkzeug; die Abschlusskontrolle vergleicht lokalen und
  entfernten Hash und verlangt einen leeren Arbeitsbaum.
- Die geforderte frische, unbeteiligte Repro-Prüfung beider historischer
  Abnahmeberichte steht noch aus.

### Nächster klarer Einstiegspunkt

Nach den atomaren R1–R8-Paketcommits und dem Push startet eine frische
Prüfersitzung, die ausschließlich die Repro-Kommandos aus
`docs/template/abnahme/abnahme-lauf1.md` und `abnahme-lauf2.md` nachfährt.
