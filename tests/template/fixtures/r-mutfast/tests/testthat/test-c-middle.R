# Fixture: middle test file of the first folder.
test_that("error-fail mutant fails here", expect_true(ff_error_fail()))

test_that("top-level mutant fails here", expect_true(ff_top_level()))

test_that("hang-first mutant would fail here", expect_true(ff_hang_first()))

test_that("setup-fail mutant fails here", expect_true(ff_setup_fail()))

test_that("the survivor is only checked for its type", expect_true(is.logical(ff_survive())))
