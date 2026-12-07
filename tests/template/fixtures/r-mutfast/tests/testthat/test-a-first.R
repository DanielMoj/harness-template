# Fixture: first test file of the first folder.
test_that("hang-first mutant loops before any failure", {
  while (!ff_hang_first()) NULL
  succeed()
})

test_that("first mutant fails in the first file", expect_true(ff_first()))

test_that("hang-late mutant fails in the first file", expect_true(ff_hang_late()))

test_that("error-only mutant stops with an error", {
  if (!ff_error_only()) stop("mutant error")
  succeed()
})

test_that("error-fail mutant stops with an error first", {
  if (!ff_error_fail()) stop("mutant error")
  succeed()
})
