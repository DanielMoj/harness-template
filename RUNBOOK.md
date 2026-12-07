# RUNBOOK — Betreiber-Handgriffe

## PARKED / Exit 3

1. `orchestrator/ESCALATION-<MS>.md`, Handoff, `gates.json` und referenzierte
   Gate-Logs lesen.
2. Nur die benannte Betreiber-/Infrastrukturursache oder echte Spec-Lücke
   beheben; keine Tests, Gates oder Schwellen abschwächen.
3. Bei einer Spec-Entscheidung ein ADR beziehungsweise eine freigegebene
   Spec-Änderung schreiben.
4. Den Parkmarker gezielt entfernen und die Entfernung committen:
   `git rm orchestrator/state/<MS>/parked && git commit -m "betreiber: <MS> fortsetzen"`.
   Der Marker ist versioniert; nach einem bloßen `rm` gilt der Arbeitsbaum
   als unsauber, und der PREFLIGHT bricht mit FATAL ab.
5. `bash start.sh <MS>`; offene `deps` bleiben weiterhin gesperrt.

## Arbiter meldet HUMAN

`ARBITER.md` enthält die konkrete Frage und beide widersprüchlichen
Spec-Stellen. Entscheide nur diese Frage, dokumentiere den Entscheid als ADR
oder Spec-Korrektur und entferne anschließend den Parkmarker. Ein
`RESOLVE`-Verdict ist bereits bindend und benötigt keinen Betreiberentscheid.

## FATAL / Exit 2

Die letzte `FATAL`-Zeile in `orchestrator/logs/orchestrate.log`,
`STATUS.md` und `state/summary.json` lesen. Häufige Ursachen:

- schmutziger Arbeitsbaum vor dem Lauf,
- fehlendes/ungültiges Manifest oder Rollenkommando,
- reale CLI-Flags stimmen nicht mit config.env überein,
- verbotenes Muster im Rollenkommando (die FATAL-Zeile nennt es, etwa
  `--approval-mode yolo` oder `resume`),
- QA-Routenprobe gescheitert (Abschnitt unten),
- `Verdict fehlt`, `Verdict veraltet` oder `Verdict passt nicht zur Runde`:
  Die Review-Phase hat kein Verdict der laufenden Runde geschrieben. Ein
  liegengebliebenes Verdict einer früheren Runde entscheidet nie über neuen
  Code. Zuerst das Reviewer-Log der genannten Runde lesen
  (`orchestrator/logs/<MS>-30-plan-review-r<N>-*.log` beziehungsweise
  `<MS>-50-code-review-r<N>-*.log`). Danach den in der Meldung genannten
  Phasenmarker mit `git rm` entfernen, committen und neu starten; die
  Review-Phase läuft dann in derselben Runde erneut. Ein bloßes `rm` genügt
  nicht, weil der Marker versioniert ist,
- wiederholter Transport- oder Territoriumsfehler,
- `Sicherung der Modellphase unvollständig`: Die Sicherung unter
  `/tmp/harness-model-baseline.<PID>.*` fehlte vor dem Manifestvergleich oder
  dem Rollback; nichts wurde zurückgesetzt oder gelöscht. Arbeitsbaum mit
  `git status` prüfen, dann neu starten,
- Doppelstart/aktiver Lock.

Ein verwaister Lock, der nur eine tote `pid` enthält, wird automatisch und
atomar übernommen. Enthält `orchestrator/.lock/` dagegen fremde Dateien,
bricht der Start absichtlich ab: zuerst die gegebenenfalls eingetragene PID
mit `kill -0 <PID>` prüfen, dann ausschließlich dieses Lock-Verzeichnis
gezielt entfernen. Einen Lock mit lebender PID niemals verändern. Ein
abgewiesener Doppelstart schreibt weder Heartbeat noch Notify-Ereignis; der
laufende Orchestrator bleibt die einzige Statusquelle.

## HALT / NEEDS_HUMAN: Modellphase hängt oder harte Grenze (Exit 2)

`HALT: Modellphase <Rolle>/<Phase> (…) beendet, ohne Aktivität seit …` oder
`… harte Grenze PHASE_TIMEOUT=…s erreicht`. Der Orchestrator hat den Versuch
samt Kindprozessen beendet und nichts zurückgerollt; `summary.json` trägt
`needs_human` und den Grund, Notify meldet NEEDS_HUMAN. Leerlauf heißt: In
`PHASE_IDLE_TIMEOUT` Sekunden haben sich weder Dateien im Arbeitsbaum (außer
`orchestrator/logs/`) noch die Größe des Modell-Logs geändert.

1. Modell-Log (`orchestrator/logs/<MS>-<Phase>-r<N>-a<V>-*.log`) und
   `git status` lesen.
2. Teilarbeit verwerfen: `git reset --hard` und `git clean -fd` (ohne `-x`,
   ignorierte Dateien bleiben). Hat die Rolle ignorierte Dateien geändert,
   stellt die im HALT genannte Sicherung
   (`/tmp/harness-model-baseline.<PID>.*/files/`) sie wieder her; danach die
   Sicherung löschen.
3. Ursache beheben: hängende CLI, Netz oder eine zu knappe Grenze. Eine CLI,
   die ihr Log erst am Ende schreibt (`claude -p` im Textmodus), braucht
   laufende Ausgabe (etwa `--output-format stream-json`; das Flag vor dem
   Einsatz im echten `--help` belegen) oder ein höheres
   `PHASE_IDLE_TIMEOUT`; 0 schaltet die Erkennung ab.
4. Neu starten; die Phase läuft von vorn, ein Phasenmarker wurde nicht
   gesetzt.

Echte Transportfehler (Muster in `transport_error`) werden weiter
wiederholt. rc 124 und 137 allein gelten seit 1.2.0 nicht mehr als
Transportfehler; ein Versuch, der an der harten Grenze endet, wird nicht mit
derselben Grenze wiederholt.

## Abbruch durch Signal (Exit 130 oder 143)

Strg+C (INT) oder `kill <PID aus orchestrator/.lock/pid>` (TERM) beenden den
Lauf. Ein laufender Modellversuch endet mit, nichts wird zurückgerollt, und
`summary.json` trägt `needs_human`. Vor dem Neustart `git status` prüfen und
Teilarbeit wie unter HALT verwerfen. Ein laufender Gate-Lauf wird erst nach
seinem Ende abgebrochen.

## PREFLIGHT: QA-Routenprobe fehlgeschlagen

`FATAL: QA-Routenprobe strict fehlgeschlagen.` Die vorangehende WARN-Zeile in
`orchestrator/logs/orchestrate.log` nennt rc und das Probe-Log
`orchestrator/logs/qa-probe-<zeitstempel>-<versuch>.log` mit der vollständigen
CLI-Ausgabe. Die Eingabe der Probe liegt als
`qa-probe-<zeitstempel>-<versuch>-prompt.md` daneben und ist git-ignoriert;
ein Neustart scheitert deshalb nicht am Arbeitsbaum. Häufige Ursachen:

- `Approval mode overridden to "default" because the current folder is not
  trusted.` (Gemini CLI 0.65.0, gleichlautend Qwen Code 0.26.0): Der Ordner
  gilt der CLI nicht als vertraut. Die Gemini CLI liest dann auch
  `~/.gemini/.env` nicht, die Probe scheitert meist an der fehlenden
  Anmeldung; käme sie trotzdem durch, liefe QA ohne Schreib- und Shellrechte.
  Abhilfe: `security.folderTrust.enabled=false` in `~/.gemini/settings.json`
  (bei Qwen Code `~/.qwen/settings.json`, dort ist Ordner-Vertrauen ohne
  Eintrag aus) oder das Zielrepo in `~/.gemini/trustedFolders.json`
  eintragen.
- `Gemini CLI is not running in a trusted directory.` (Headless-Abbruch der
  Gemini CLI): dieselbe Ursache, dieselbe Abhilfe.
- Fehlender oder nicht freigeschalteter Schlüssel, Modell unbekannt, kein
  Guthaben: Die Fehlermeldung des Anbieters steht im Probe-Log. Gemini 4 Argon
  hat keinen kostenlosen Zugang; die Abrechnung des Projekts muss aktiv sein.
- rc 124: Zeitüberschreitung (`QA_PROBE_TIMEOUT`). Ein Hänger ohne Terminal
  ist für den Druckmodus der Antigravity CLI gemeldet (Weg B unten).
- `Ripgrep is not available`: kein Abbruchgrund, die Suche ist nur langsamer;
  `ripgrep` installieren.

Nachstellen ohne Terminal, aus der Repo-Wurzel:

```bash
echo "Antworte nur: OK" | timeout 300 gemini -m gemini-4-argon --approval-mode auto_edit \
  --policy orchestrator/policies/qa-gemini.toml > /tmp/qa-probe.txt 2>&1; echo "rc=$?"; cat /tmp/qa-probe.txt
```

Erwartet sind `rc=0` und `OK`. Zwischen zwei Versuchen wartet der PREFLIGHT
`QA_PROBE_SLEEP` Sekunden (Vorgabe 300).

## QA-Zugang

- **Weg A, Gemini CLI (gewählt):** bezahlter Gemini-API-Schlüssel in
  `~/.gemini/.env` (`GEMINI_API_KEY=…`, Modus 600), Ordner-Vertrauen wie oben,
  `ripgrep`, Kommando und Policy nach `config.env.example`. Die Gemini CLI
  bedient seit 18.06.2026 keine Privat-, Google-AI-Pro- und Ultra-Konten mehr;
  „Login with Google“ fällt damit weg.
- **Weg B, Antigravity CLI (`agy`, nicht gewählt):** Flags vor dem Einsatz mit
  `agy --help` belegen; als sicherer Modus ist in Drittdokumentation
  `--mode accept-edits` genannt, die Shell-Freigabe läuft über
  `permissions.allow` in den Einstellungen. `--dangerously-skip-permissions`
  bleibt verboten (der Wächter sperrt es). Die Einstellung
  `toolPermission: always-proceed` wirkt wie ein Bypass, steht aber nicht im
  Kommando: Der Betreiber prüft die Antigravity-Einstellungen vor jedem Lauf
  und lässt diese Einstellung aus. Für `agy -p` ist ein Hänger ohne Terminal
  gemeldet (google-antigravity/antigravity-cli, Issue 318); der Orchestrator
  startet Rollen genau so.
- **Weg C, Qwen Code (Ersatz):** OpenRouter-Konto mit Guthaben; in
  `~/.qwen/.env` stehen `OPENAI_API_KEY`, `OPENAI_BASE_URL` und
  `OPENAI_MODEL`. Qwen Code liest diese Datei auch unter `env -i`.
  `--approval-mode auto-edit` (Bindestrich); ohne den Schalter liefe Qwen Code
  im Klassifikator-Modus `auto`.
- Läuft keiner der Wege: `QA_ENABLED=0`. Ist `QA_REQUIRED_FROM` gesetzt, parkt
  der Meilenstein dort; kein anderes Modell stillschweigend eintragen.

Allgemein gilt: Freigaben in den Einstellungsdateien der CLIs unter `HOME`
(`tools.allowed` in `~/.gemini/settings.json`, `permissions.allow` in
`~/.qwen/settings.json` oder `~/.claude/settings.json`) sieht der Wächter
nicht. Sie vor einem Lauf zu prüfen ist Betreiberpflicht.

## Modellwechsel im Reviewer-Log

Claude Code kann markierte Anfragen automatisch auf einem anderen Modell
wiederholen; der Hinweis erscheint in der Sitzung, und die Antwort trägt das
Modell, das geantwortet hat. Laut Anthropic betrifft das Fable 5 und Fable 5.1
ebenso wie Opus 5.5: Bei Opus 5.5 fallen Biologie- und eng gefasste
„frontier LLM development“-Anfragen auf Opus 5 zurück, offensive
Cybersecurity-Anfragen auf Opus 4.8. Im Textmodus von `claude -p` steht im
Phasenlog `orchestrator/logs/<MS>-<phase>-r<runde>-a<versuch>-*.log` nur die
Schlussantwort; den Wortlaut des Hinweises dokumentiert Anthropic nicht.
Nachweise:

- Sitzungsprotokoll von Claude Code: Jede `-p`-Sitzung liegt unter
  `~/.claude/projects/<Repo-Pfad mit - statt />/<sitzung>.jsonl`.
  `jq -r 'select(.type=="assistant") | .message.model' <datei> | sort | uniq -c`
  listet die antwortenden Modelle; mehr als `claude-opus-5-5` heißt Wechsel.
- Wer den Nachweis im Phasenlog selbst haben will, ergänzt im
  `REVIEWER_CMD` `--output-format json`. Das Log endet dann mit einem
  JSON-Objekt; `jq -r '.modelUsage | keys[]' <log>` nennt jedes Modell, das in
  der Phase geantwortet hat. Verdicts und Handoffs bleiben unverändert.
- Ohne Wechsel: In Claude Code unter Config > MODEL & OUTPUT „Switch models
  when a message is flagged“ ausschalten. Eine markierte Anfrage hält dann laut
  Anthropic an, statt das Modell zu wechseln; wie sich das im Druckmodus
  zeigt, ist nicht dokumentiert und hier nicht geprüft. Das ist eine
  Betreiberentscheidung.

## Codex CLI

- Warnung wegen `bwrap` beim Start: `sudo apt install bubblewrap`; die
  Linux-Sandbox nimmt das erste `bwrap` im `PATH`.
- Den Modellkatalog zeigt `codex debug models` (`codex models` gibt es in
  0.164.0 nicht). Lehnt ein echter Aufruf `gpt-6-astra` ab, ist das Modell für
  das Konto nicht freigeschaltet; die Rolle muss neu besetzt werden.
- `--sandbox workspace-write` hat kein Netz. Fehlt dem Builder ein Paket, ist
  das ein Fall für das deps-Gate, nicht für eine Netzfreigabe.

## Ausführungsrechte

Auf `/mnt/c` gilt `core.filemode=false`; ein gewöhnliches `git add` trägt neue
Dateien als 100644 ein. Prüfen mit
`git ls-files -s orchestrator/*.sh orchestrator/lib/*.sh orchestrator/gates.d/[0-9][0-9]-*.sh`
(jede Zeile 100755), nachtragen mit `git add --chmod=+x <datei>` und
committen. `core.filemode` bleibt auf `/mnt/c` `false`.

## Bootstrap und Einsetzen

- `bash bootstrap.sh --no-start --non-interactive` öffnet keinen Editor und
  nimmt den Tunnelmodus `quick`; danach `orchestrator/config.env` bearbeiten.
  Interaktiv öffnet der erste Lauf `${EDITOR:-vi}` (etwa `EDITOR=nano` setzen)
  und fragt auch mit `--no-start` nach dem Tunnelmodus.
- `tools/install-into.sh` (im Template) endet mit Exit 3, wenn offene Punkte
  bleiben: Konflikte mit vorhandenen Dateien, ein ignoriertes `docs/`,
  pkgdown nach `docs/` oder CRLF im Index. Der Bericht nennt jeden Punkt und
  bei pkgdown die nötigen Änderungen; das Skript selbst ändert diese
  Projektdateien nicht.

## STOP

`touch orchestrator/STOP` hält den Orchestrator vor der nächsten Phase mit
FATAL/Exit 2. Nach Sichtung die Datei gezielt entfernen und neu starten.

STOP darf auch während einer Modellphase oder eines Gate-Laufs entstehen. Die
Datei gilt nicht als Territoriumsverletzung, bleibt beim Rollback eines
Versuchs liegen (`git clean -e orchestrator/STOP`) und wird nie committet.
Der laufende Versuch wird nicht abgebrochen: Endet er regulär, wird die Phase
committet und der Orchestrator hält danach; wird er verworfen
(Transportfehler, Territoriumsverletzung), hält er vor dem nächsten Versuch.
Sofort abbrechen: erst STOP anlegen, dann den Modellprozess beenden (der
Versuch wird zurückgerollt, FATAL) oder den Orchestrator per Signal (kein
Rollback, Abschnitt Abbruch durch Signal).

## Eingriffe des Betreibers während eines Laufs

- Während einer Modellphase nichts im Arbeitsbaum anlegen oder ändern außer
  `orchestrator/STOP`. Die Territoriumsprüfung erfasst auch ignorierte
  Dateien und rechnet jede Änderung der laufenden Rolle zu; ein neuer Pfad
  wird beim Rollback gelöscht. Daten außerhalb vorbereiten und zwischen zwei
  Phasen kopieren.
- Zwischen der letzten Modellphase und den Gates nicht committen, parken oder
  entparken: `82-territory` verlangt, dass der Commit der letzten Modellphase
  unmittelbar vor HEAD liegt.
- Eine Betreiberdatei zwischen zwei Phasen ändern: STOP während des Reviews
  anlegen, den Halt nach dem Review-Commit abwarten, nur diese Datei stagen
  und committen (kein `git add -A`, sonst gerät mehr in den Commit), STOP
  entfernen und neu starten.

## Mutationstests (86-mutgate)

- `mutgate: fail (unmutierter Vorlauf rot, …)` nennt Tests, die schon ohne
  Mutation in der Paketkopie des Mutationslaufs scheitern. Häufig fehlt dort
  eine Datei (`MUT_STAGE_EXTRA_PATHS`), oder ein Test löst Pfade nicht über
  `REPO_ROOT` auf. Über einem roten Vorlauf zählte jeder Mutant als entdeckt;
  deshalb läuft kein Mutant.
- `mutgate: pass (übernommen aus …)`: Mit `MUT_REUSE_PATHS` übernimmt das
  Gate die Zählung des letzten bestandenen Laufs, wenn mutierte Dateien, die
  Dateien unter diesen Pfaden und die `MUT_*`-Einstellungen gleich sind.
  Ändert der Betreiber Eingaben außerhalb dieser Pfade, etwa ignorierte Daten
  unter `reference/`, entfernt er die Übernahme:
  `git rm orchestrator/state/mut-reuse.json` und committen.
- `MUT_BASELINE_SCOPE=files` führt die Baseline je Menge der mutierten
  Dateien in `orchestrator/state/mut-baselines.json`. Eine alte globale
  `orchestrator/state/mut-baseline` bleibt dabei liegen und wird nicht
  gelesen; nicht mehr gebraucht, per `git rm` entfernen.
- `mutgate: zurückgestellt …` (`MUT_ONLY_BEFORE_REVIEW=1`) im Gate-Lauf vor
  QA ist kein Prüfergebnis. Review und DONE sehen immer einen Lauf mit
  gerechneter Mutation; endet der zurückgestellte Lauf rein mit error, rechnet
  der Verifier die Mutation im selben Lauf nach.
- Zeilen `mut-watch:` im Gate-Log stammen von der Wache
  (`MUT_WATCH_SECONDS`). Eine Maßnahme nennt Worker, Zustand, Arbeitsordner
  und Mutation; der Mutant zählt als RuntimeError nicht im Score, der
  Kurzbefund nennt die Zahl beendeter Worker.
- `r-mutation: Testlauf je Mutant endet nach der ersten Testdatei mit
  Fehlschlag (MUT_FAIL_FAST=1)` im Gate-Log ist die Vorgabe seit 1.2.1.
  Gegenüber einem Bericht mit `MUT_FAIL_FAST=0` kann ein Mutant als `Killed`
  statt `Timeout` erscheinen; beides zählt als entdeckt, der Score bleibt
  gleich. Selten steht ein Mutant als `Killed` statt `RuntimeError`, wenn erst
  eine ausgelassene Testdatei den Testprozess zum Absturz gebracht hätte;
  dann zählt er mit und hebt den Score. Für einen Vergleich `MUT_FAIL_FAST=0`
  setzen. Wie jede `MUT_*`-Einstellung gehört der Schalter zum
  Übernahme-Schlüssel; nach einer Änderung rechnet der nächste Lauf neu.

## Tunnel neu starten

```bash
tmux kill-session -t mcp-<slug>
bash bootstrap.sh --non-interactive
```

Quick Tunnel erzeugt eine neue URL. Beim benannten Tunnel bleiben Hostname
und zufälliger MCP-Pfad stabil. Die aktuelle Connector-Adresse steht lokal
in `orchestrator/mcp/connector.url` und wird nie committet.

## Watchdog

Cron-Beispiel (alle 15 Minuten):

```cron
*/15 * * * * cd /pfad/zum/repo && bash orchestrator/watchdog.sh
```

Nur wenn eine Lock-PID lebt und der `summary.json`-Heartbeat älter als 30
Minuten ist, wird STALE gemeldet. Leeres `NOTIFY_URL` deaktiviert Versand.
