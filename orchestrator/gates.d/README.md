# Gate-Steckplätze

Aktiv ist nur eine ausführbare Datei `NN-name.sh` direkt in diesem
Verzeichnis. Dateien `*.sh.example` sind entkoppelte Vorlagen und werden
nicht automatisch ausgeführt.

Ein Gate erhält:

- `REPO_ROOT`: absolute Repo-Wurzel,
- `ORCH`: absolutes Orchestrator-Verzeichnis,
- `MILESTONE`, `ROUND`, `BASE_SHA`,
- `GATE_ARTIFACT_DIR` für Bilder/Reports,
- `GATES_PROGRESS_JSON` mit den Status bereits gelaufener Gates,
- `GATES_DEFER_MUTATION` (1, wenn auf diesen Lauf einer nach QA folgt und
  `MUT_ONLY_BEFORE_REVIEW=1` gilt) und `GATE_MUTATION_DEFERRED_FILE`, in die
  ein Gate sein Skript einträgt, wenn es die Mutation zurückstellt.

Exit 0 = pass, 1 = fail, 2 = error/Infrastructure. Die letzte nichtleere
stdout-Zeile ist der Kurzbefund. Ausführliche Diagnose geht nach stdout oder
stderr und landet vollständig in `state/<MS>/gate-<name>.log`.

Aktivierung, Beispiel:

```bash
cp orchestrator/gates.d/10-deps.sh.example orchestrator/gates.d/10-deps.sh
chmod +x orchestrator/gates.d/10-deps.sh
git add --chmod=+x orchestrator/gates.d/10-deps.sh
```

Mit `core.filemode=false` (etwa auf `/mnt/c` unter WSL) trägt ein
gewöhnliches `git add` die Kopie als 100644 ein; in einem frischen Klon wäre
das Gate dann nicht aktiv.

Für R-Pakete stehen die Kommandos der Wrapper unter `orchestrator/lib/`
(`r-deps.R`, `r-tests.R`, `r-check.sh`, `r-mutation.R` mit der Wache
`mut-watch.sh`); Konfiguration im Preset
`projektierung/presets/r-paket/PRESET.md`.

Vertrag von `86-mutgate` mit `MUT_CMD`: Bericht im Stryker-Schema nach
`MUT_REPORT`; Exit 3 mit `unmutated.json` neben dem Bericht heißt roter
unmutierter Vorlauf (fail ohne Flake-Rerun); bei `MUT_PRERUN_ONLY=1` nur der
Vorlauf, grün ist Exit 0 ohne Bericht; optional `watch.json`
(`{"killed_workers": n}`) von einer Wache für hängende Worker. Ein Kommando,
das `MUT_PRERUN_ONLY` nicht kennt und voll rechnet, wird normal bewertet.

Die Beispiele referenzieren ausschließlich `config.env`-Variablen und
Repo-Dateien. Sie enthalten keinen Pfad und kein Kommando aus dem
Extraktionsprojekt.

## Zusätzliche Formate

`90-laengenkorridor.sh.example` erwartet einen Anker mit `bands`:

```json
{"bands":[{"path":"kapitel/01.md","min_words":1000,"max_words":1400}]}
```

Kontinuität, Zitate und Datengates werden als konfigurierte Kommandos
ausgeführt. Ein Judge-Kommando muss genau ein JSON-Objekt mit
`{"verdict":"PASS|FAIL","reason":"..."}` auf stdout liefern.
