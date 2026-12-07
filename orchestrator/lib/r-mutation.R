#!/usr/bin/env Rscript
# Mutationsadapter für orchestrator/gates.d/86-mutgate.sh (Preset r-paket, MUT_CMD).
# Mutiert mit dem CRAN-Paket muttest die geänderten R-Dateien aus MUT_FILES in einer schlanken
# Paketkopie außerhalb des Repos und schreibt den muttest-Bericht nach MUT_REPORT, unverändert bis
# auf den Status von Mutanten über dem Zeitlimit (RuntimeError -> Timeout, siehe unten).
# Der Bericht folgt dem Stryker-Schema (files -> mutants mit status, mutatorName, location);
# das Urteil (Score, Floor, Ratchet, Äquivalenz) fällt allein in 86-mutgate.
# Exit 0 = Lauf beendet und Bericht geschrieben (bei MUT_PRERUN_ONLY=1: Vorlauf grün, kein Bericht),
# 2 = Infrastruktur (dann fehlt der Bericht und 86-mutgate meldet error), 3 = schon unmutiert scheitern
# Tests (Abbruch vor dem ersten Mutanten, kein Bericht; die Tests stehen in unmutated.json neben
# MUT_REPORT, 86-mutgate meldet fail). Liegt im Betreiber-Territorium.
#
# Umgebung: MUT_FILES (kommagetrennt, von 86-mutgate), MUT_REPORT, REPO_ROOT,
# MUT_TEST_DIRS (Vorgabe: die vier Testordner der Rollen), MUT_WORKERS (Vorgabe 1),
# MUT_R_MUTATORS (kommagetrennte muttest-Funktionen ohne Argumente),
# MUT_TEST_EXCLUDE (regulärer Ausdruck auf den Testnamen, also den Dateinamen ohne "test-" und
# ".R" wie bei testthat::test_dir(filter); passende Testdateien laufen nicht; leer = keine Ausnahme),
# MUT_TEST_TIMEOUT (Zeitlimit je Mutant in Sekunden; leer = ohne Grenze, der Vorlauf läuft trotzdem),
# MUT_TEST_TIMEOUT_FACTOR (die Grenze ist mindestens das Faktorfache des unmutierten Vorlaufs;
# Vorgabe 5), MUT_STAGE_EXTRA_PATHS (weitere Pfade relativ zur Repo-Wurzel für die Paketkopie, etwa
# Testdaten außerhalb der Testordner; leer = keine), MUT_PRERUN_ONLY (1 = nur der unmutierte Vorlauf;
# setzt 86-mutgate bei Zurückstellung), MUT_FAIL_FAST (1 oder leer = der Testlauf eines Mutanten endet
# vor der nächsten Testdatei, sobald ein Test fehlgeschlagen ist; 0 = jeder Mutant durchläuft alle Tests;
# der unmutierte Vorlauf läuft immer vollständig), MUT_WATCH_SECONDS, MUT_WATCH_CPU, MUT_WATCH_MAXKILL
# (Wache für hängende Worker, orchestrator/lib/mut-watch.sh; MUT_WATCH_SECONDS leer = aus).

say <- function(...) cat("r-mutation: ", ..., "\n", sep = "")
infra <- function(...) {
  message("r-mutation: ", ...)
  quit(save = "no", status = 2)
}

for (pkg in c("muttest", "testthat", "pkgload", "R6", "jsonlite", "callr")) {
  if (!requireNamespace(pkg, quietly = TRUE)) infra("R-Paket fehlt: ", pkg)
}

env_list <- function(name, default, split) {
  value <- Sys.getenv(name, default)
  items <- trimws(strsplit(value, split)[[1]])
  items[nzchar(items)]
}
repo <- normalizePath(Sys.getenv("REPO_ROOT", getwd()), mustWork = TRUE)
if (!file.exists(file.path(repo, "DESCRIPTION"))) infra("DESCRIPTION fehlt in ", repo)
report <- Sys.getenv("MUT_REPORT", "reports/mutation/mutation.json")
if (!grepl("^/", report)) report <- file.path(repo, report)
unmutated_report <- file.path(dirname(report), "unmutated.json")
test_dirs <- env_list("MUT_TEST_DIRS", "tests/testthat tests/acceptance tests/e2e tests/fuzz", "[[:space:]]+")
test_dirs <- test_dirs[dir.exists(file.path(repo, test_dirs))]
if (!length(test_dirs)) infra("kein Testordner vorhanden: ", Sys.getenv("MUT_TEST_DIRS"))
workers <- suppressWarnings(as.integer(Sys.getenv("MUT_WORKERS", "1")))
if (is.na(workers) || workers < 1L) infra("MUT_WORKERS muss eine positive Ganzzahl sein")
exclude <- Sys.getenv("MUT_TEST_EXCLUDE", "")
if (nzchar(exclude) && inherits(try(grepl(exclude, ""), silent = TRUE), "try-error")) {
  infra("MUT_TEST_EXCLUDE ist kein gültiger regulärer Ausdruck: ", exclude)
}
timeout <- if (nzchar(Sys.getenv("MUT_TEST_TIMEOUT"))) suppressWarnings(as.numeric(Sys.getenv("MUT_TEST_TIMEOUT"))) else Inf
if (is.na(timeout) || timeout <= 0) infra("MUT_TEST_TIMEOUT muss eine positive Zahl von Sekunden sein")
timeout_factor <- if (nzchar(Sys.getenv("MUT_TEST_TIMEOUT_FACTOR"))) suppressWarnings(as.numeric(Sys.getenv("MUT_TEST_TIMEOUT_FACTOR"))) else 5
# Unter 1 schützte der Vorlauf die Grenze nicht mehr: Wüchse der Testsatz über MUT_TEST_TIMEOUT,
# zählte jeder Mutant als Timeout.
if (is.na(timeout_factor) || !is.finite(timeout_factor) || timeout_factor < 1) {
  infra("MUT_TEST_TIMEOUT_FACTOR muss eine Zahl ab 1 sein")
}
extra_paths <- env_list("MUT_STAGE_EXTRA_PATHS", "", "[[:space:]]+")
unsafe <- extra_paths[grepl("^/", extra_paths) | grepl("(^|/)\\.\\.(/|$)", extra_paths)]
if (length(unsafe)) infra("unsicherer MUT_STAGE_EXTRA_PATHS-Eintrag: ", paste(unsafe, collapse = ", "))
prerun_only <- identical(Sys.getenv("MUT_PRERUN_ONLY", ""), "1")
fail_fast <- Sys.getenv("MUT_FAIL_FAST", "")
if (!fail_fast %in% c("", "0", "1")) infra("MUT_FAIL_FAST muss 0 oder 1 sein: ", fail_fast)
fail_fast <- !identical(fail_fast, "0")
watch_window <- Sys.getenv("MUT_WATCH_SECONDS", "")
if (nzchar(watch_window)) {
  if (!grepl("^[1-9][0-9]*$", watch_window)) infra("MUT_WATCH_SECONDS muss eine positive Ganzzahl sein: ", watch_window)
  watch_cpu <- Sys.getenv("MUT_WATCH_CPU", "90")
  if (!grepl("^[0-9]+$", watch_cpu) || as.integer(watch_cpu) < 1L || as.integer(watch_cpu) > 100L) {
    infra("MUT_WATCH_CPU muss eine Ganzzahl von 1 bis 100 sein: ", watch_cpu)
  }
  if (!grepl("^[0-9]+$", Sys.getenv("MUT_WATCH_MAXKILL", "5"))) {
    infra("MUT_WATCH_MAXKILL muss eine Ganzzahl ab 0 sein: ", Sys.getenv("MUT_WATCH_MAXKILL"))
  }
  watch_script <- file.path(repo, "orchestrator", "lib", "mut-watch.sh")
  if (!file.exists(watch_script)) infra("Wache fehlt: ", watch_script)
  if (!requireNamespace("processx", quietly = TRUE)) infra("R-Paket fehlt: processx")
}
mutator_names <- env_list(
  "MUT_R_MUTATORS",
  paste(
    "arithmetic_operators", "comparison_operators", "logical_operators", "boolean_literals",
    "condition_mutations", "numeric_literals", "na_literals", "string_literals",
    "index_mutations", sep = ","
  ),
  ","
)

files <- env_list("MUT_FILES", "", ",")
files <- files[grepl("^R/[^/]+\\.[Rr]$", files) & file.exists(file.path(repo, files))]

# Schlanke Paketkopie: nur, was Laden und Testen brauchen; das Harness bleibt außen vor. Tests, die
# Dateien außerhalb der Testordner lesen, brauchen diese über MUT_STAGE_EXTRA_PATHS: Fehlt eine, bricht
# der Test ab, und muttest führte jeden Mutanten, den kein Test scheitern lässt, als RuntimeError.
stage <- file.path(tempfile("harness-mutation-"), "pkg")
dir.create(stage, recursive = TRUE)
for (part in unique(c("DESCRIPTION", "NAMESPACE", "R", "inst", "data", "src", extra_paths, test_dirs))) {
  source <- file.path(repo, part)
  if (!file.exists(source)) next
  target <- file.path(stage, dirname(part))
  dir.create(target, recursive = TRUE, showWarnings = FALSE)
  if (!file.copy(source, target, recursive = TRUE, overwrite = TRUE)) infra("Kopie fehlgeschlagen: ", part)
}

mutators <- unlist(lapply(mutator_names, function(name) {
  factory <- get0(name, envir = asNamespace("muttest"), mode = "function")
  if (is.null(factory)) infra("unbekannter muttest-Mutator: ", name)
  made <- factory()
  if (inherits(made, "Mutator")) list(made) else made
}), recursive = FALSE)

old_wd <- setwd(stage)
plan <- if (length(files)) muttest::muttest_plan(mutators = mutators, source_files = files) else NULL
dir.create(dirname(report), recursive = TRUE, showWarnings = FALSE)
unlink(c(report, unmutated_report))
if (is.null(plan) || nrow(plan) == 0) {
  # Ohne Mutanten gibt muttest keinen Bericht aus; der leere Bericht gibt diesen Befund wieder.
  empty <- lapply(files, function(path) {
    list(language = "r", source = paste(readLines(path), collapse = "\n"), mutants = list())
  })
  names(empty) <- files
  jsonlite::write_json(list(schemaVersion = "1.0", files = if (length(empty)) empty else structure(list(), names = character())),
    report, auto_unbox = TRUE, pretty = TRUE)
  say("keine Mutanten für: ", if (length(files)) paste(files, collapse = ", ") else "(keine R-Datei im Umfang)")
  quit(save = "no", status = 0)
}

# Ein Mutant gilt als entdeckt, sobald ein Test eines der Rollenordner ihn bemerkt. Die Tests eines
# Mutanten laufen in einem eigenen R-Prozess; nach `timeout` Sekunden wird er samt Kindprozessen
# beendet, und der Mutant zählt als Timeout (entdeckt). Testdateien, deren Testname auf `exclude`
# passt, laufen nicht; ein Ordner ohne verbleibende Testdatei wird übersprungen. Mit `fail_fast`
# entfallen alle weiteren Testdateien, sobald testthat einen Test mit failed > 0 verbucht hat;
# Einrichten und Abbau jedes Ordners laufen weiter. muttest stuft dann wie nach dem vollen Lauf ein:
# Ein Fehlschlag geht jedem Fehler vor (Killed), und bis zum Abbruch läuft alles wie im vollen Lauf.
HarnessTestStrategy <- R6::R6Class("HarnessTestStrategy",
  inherit = muttest::TestStrategy,
  public = list(
    dirs = NULL,
    exclude = NULL,
    timeout = NULL,
    fail_fast = FALSE,
    timeout_tag = "harness-timeout:",
    initialize = function(dirs, exclude, timeout, fail_fast = FALSE) {
      self$dirs <- dirs
      self$exclude <- exclude
      self$timeout <- timeout
      self$fail_fast <- fail_fast
    },
    execute = function(path, plan, reporter) {
      run_tests <- function(dirs, exclude, reporter, fail_fast) {
        filter <- if (nzchar(exclude)) exclude
        # Stummer Reporter für fail_fast; er wird hier definiert, weil callr die Funktion ohne ihre
        # Umgebung überträgt. Er verbucht wie der ListReporter von test_dir(). Vor jeder weiteren
        # Testdatei fasst er die neu verbuchten Tests mit testthat zusammen (Spalte failed, dieselbe,
        # die muttest liest). Ab dem ersten Fehlschlag beendet er den Ordner vor jeder Testdatei über
        # den Abbruchweg von testthat (Klasse testthat_abort_reporter, wie bei max_fails); test_dir()
        # gibt dann die verbuchten Ergebnisse zurück. Ein Fehler (error) löst nicht aus. Abgebrochen
        # wird nur an der Dateigrenze: Innerhalb von test_that() verbuchte testthat die Bedingung als
        # Fehler, und nur die verbuchten Tests zählen, denn testthat verwirft etwa einen Fehlschlag
        # außerhalb von test_that(), auf den in derselben Datei noch ein test_that() folgt. Spätere
        # Ordner beginnen mit tripped = TRUE: Paket laden, Helfer, setup-Dateien und Abbau laufen wie
        # im vollen Lauf, keine Testdatei. Ein Fehler dort macht den Mutanten in beiden Läufen zum
        # RuntimeError.
        fail_fast_reporter <- if (fail_fast) R6::R6Class("HarnessFailFastReporter",
          inherit = testthat::ListReporter,
          public = list(
            checked = 0L,
            tripped = FALSE,
            initialize = function(tripped = FALSE) {
              super$initialize()
              # Fähigkeiten wie SilentReporter, der hier bisher lief (ListReporter meldet parallel_updates).
              self$capabilities$parallel_updates <- FALSE
              self$tripped <- tripped
            },
            start_file = function(name) {
              recorded <- self$get_results()
              if (length(recorded) > self$checked) {
                fresh <- structure(recorded[seq.int(self$checked + 1L, length(recorded))],
                  class = "testthat_results")
                self$checked <- length(recorded)
                if (any(as.data.frame(fresh)$failed > 0)) self$tripped <- TRUE
              }
              if (self$tripped) {
                stop(structure(class = c("harness_fail_fast", "testthat_abort_reporter", "error", "condition"),
                  list(message = "r-mutation: Fehlschlag verbucht, weitere Testdateien entfallen", call = NULL)))
              }
              super$start_file(name)
            }
          )
        )
        results <- list()
        tripped <- FALSE
        for (dir in dirs) {
          # full.names = FALSE wie in test_dir: Der Filter gilt dem Testnamen, nicht dem Pfad.
          if (!length(testthat::find_test_scripts(dir, filter = filter, invert = TRUE, full.names = FALSE))) next
          used <- if (fail_fast) fail_fast_reporter$new(tripped) else reporter
          outcome <- as.data.frame(tryCatch(
            testthat::test_dir(dir, filter = filter, invert = TRUE,
              reporter = used, stop_on_failure = FALSE, load_package = "source"
            ),
            # Fängt testthat die Abbruchbedingung einmal nicht mehr selbst, gelten die Ergebnisse,
            # die der Reporter bis dahin verbucht hat.
            harness_fail_fast = function(cnd) used$get_results()
          ))
          # Nur die Spalten, die muttest (failed, error) und der Vorlauf (file, test) lesen. Die
          # Listenspalte result hält die Expectation-Objekte, und muttest bewahrt jedes Ergebnis bis
          # zum Ende des Laufs im Steuerprozess auf; im Einsatz waren das rund 18 MiB je Mutant.
          outcome <- outcome[intersect(c("file", "test", "failed", "error"), names(outcome))]
          outcome$dir <- rep(dir, nrow(outcome))
          results[[length(results) + 1L]] <- outcome
          if (fail_fast && any(outcome$failed > 0)) tripped <- TRUE
        }
        if (!length(results)) return(list())
        do.call(rbind, results)
      }
      limit <- self$timeout
      tag <- self$timeout_tag
      tryCatch(
        callr::r(run_tests, args = list(self$dirs, self$exclude, reporter, self$fail_fast),
          timeout = limit, cleanup_tree = TRUE
        ),
        callr_timeout_error = function(e) {
          stop(structure(class = c("harness_timeout", "error", "condition"), list(
            message = paste0(tag, " Tests nach ", limit, " s abgebrochen (MUT_TEST_TIMEOUT)"),
            call = NULL
          )))
        }
      )
    }
  )
)

skipped <- if (nzchar(exclude)) unlist(lapply(test_dirs, function(dir) {
  file.path(dir, testthat::find_test_scripts(dir, filter = exclude, full.names = FALSE))
}))
say(nrow(plan), " Mutanten in ", paste(files, collapse = ", "), "; Tests: ", paste(test_dirs, collapse = ", "),
  if (length(skipped)) paste0("; ausgelassen nach MUT_TEST_EXCLUDE='", exclude, "': ", paste(skipped, collapse = ", ")))

# Unmutierter Vorlauf mit demselben Testsatz in einer eigenen Kopie, immer vor dem ersten Mutanten und
# immer vollständig, auch bei MUT_FAIL_FAST=1, denn er nennt alle roten Tests.
# Scheitern darin schon Tests, endet der Lauf hier mit Exit 3: Über einem roten Vorlauf zählte jeder
# Mutant als entdeckt (Fehlschlag) oder als RuntimeError (nur Fehler, im Score nicht gezählt); der
# Lauf wäre wertlos und kostete Stunden. Sonst ist die Grenze mindestens das Faktorfache seiner
# Laufzeit: Ein gewachsener Testsatz soll nicht jeden Mutanten über die Grenze treiben, denn ein
# Timeout zählt als entdeckt.
base <- tempfile("harness-mutation-base-")
dir.create(base)
if (!file.copy(stage, base, recursive = TRUE)) infra("Kopie für den unmutierten Testlauf fehlgeschlagen")
setwd(file.path(base, "pkg"))
started <- proc.time()[["elapsed"]]
unmutated <- tryCatch(
  HarnessTestStrategy$new(test_dirs, exclude, Inf, fail_fast = FALSE)$execute(test_dirs[1], NULL, "silent"),
  error = function(e) infra("unmutierter Testlauf gescheitert: ", conditionMessage(e))
)
seconds <- proc.time()[["elapsed"]] - started
setwd(stage)
unlink(base, recursive = TRUE)
red <- if (length(unmutated)) unmutated[unmutated$failed > 0 | unmutated$error, , drop = FALSE]
say("unmutierter Testlauf: ", round(seconds, 1), " s; ", if (length(unmutated)) nrow(unmutated) else 0L,
  " Tests, davon ", sum(red$failed > 0 & !red$error), " fehlgeschlagen, ", sum(red$error), " abgebrochen")
if (NROW(red)) {
  tests <- lapply(seq_len(nrow(red)), function(i) list(
    file = file.path(red$dir[i], red$file[i]),
    # Einen Fehler außerhalb von test_that() führt testthat ohne Testnamen.
    test = if (is.na(red$test[i])) "(außerhalb von test_that())" else red$test[i],
    status = if (red$error[i]) "abgebrochen" else "fehlgeschlagen"
  ))
  for (entry in tests) say("rot: ", entry$file, ": ", entry$test, " [", entry$status, "]")
  jsonlite::write_json(list(seconds = round(seconds, 1), tests = tests), unmutated_report,
    auto_unbox = TRUE, pretty = TRUE)
  say("Abbruch vor dem ersten Mutanten: Schon unmutiert scheitern ", nrow(red), " Tests (", unmutated_report, ")")
  quit(save = "no", status = 3)
}
if (prerun_only) {
  say("nur Vorlauf (MUT_PRERUN_ONLY=1): grün, keine Mutanten gelaufen, kein Bericht")
  quit(save = "no", status = 0)
}
if (is.finite(timeout)) {
  limit <- max(timeout, ceiling(timeout_factor * seconds))
  say("Zeitlimit je Mutant: ", limit, " s (MUT_TEST_TIMEOUT=", timeout, " s, ", timeout_factor,
    " × unmutierter Lauf = ", ceiling(timeout_factor * seconds), " s)")
  timeout <- limit
} else {
  say("Zeitlimit je Mutant: keins (MUT_TEST_TIMEOUT leer)")
}
say(if (fail_fast) "Testlauf je Mutant endet nach der ersten Testdatei mit Fehlschlag (MUT_FAIL_FAST=1)"
  else "Testlauf je Mutant über alle Tests (MUT_FAIL_FAST=0)")

# Wache für hängende Worker: läuft neben muttest und endet mit dem Steuerprozess (mut-watch.sh).
watch <- NULL
if (nzchar(watch_window)) {
  watch <- processx::process$new("bash", c(watch_script, Sys.getpid(), stage, dirname(report)),
    stdout = "", stderr = "")
}

muttest::muttest(
  plan,
  path = test_dirs[1],
  reporter = muttest::MultiReporter$new(
    muttest::ProgressMutationReporter$new(),
    muttest::JSONMutationReporter$new(path = report)
  ),
  test_strategy = HarnessTestStrategy$new(test_dirs, exclude, timeout, fail_fast = fail_fast),
  workers = workers,
  # Die eigene Grenze von muttest (mirai .timeout, Vorgabe 600 s) zählt ab dem Einreihen in die
  # Warteschlange und führt zu RuntimeError; das Zeitlimit je Mutant setzt HarnessTestStrategy.
  timeout = Inf
)
if (!is.null(watch)) {
  watch$signal(tools::SIGTERM)
  watch$wait(10000)
}
setwd(old_wd)
if (!file.exists(report)) infra("muttest hat keinen Bericht geschrieben: ", report)

# muttest führt den Abbruch nach dem Zeitlimit als RuntimeError; im Stryker-Schema heißt er Timeout
# und zählt in 86-mutgate als entdeckt.
doc <- jsonlite::read_json(report, simplifyVector = FALSE)
timed_out <- 0L
for (file in names(doc$files)) {
  for (i in seq_along(doc$files[[file]]$mutants)) {
    mutant <- doc$files[[file]]$mutants[[i]]
    reason <- if (is.character(mutant$statusReason)) mutant$statusReason else ""
    if (identical(mutant$status, "RuntimeError") && startsWith(reason, HarnessTestStrategy$public_fields$timeout_tag)) {
      doc$files[[file]]$mutants[[i]]$status <- "Timeout"
      timed_out <- timed_out + 1L
    }
  }
}
if (timed_out) {
  jsonlite::write_json(doc, report, auto_unbox = TRUE, null = "null", na = "null", pretty = TRUE, digits = NA)
  say(timed_out, " Mutanten über dem Zeitlimit, im Bericht als Timeout")
}
say("Bericht: ", report)
