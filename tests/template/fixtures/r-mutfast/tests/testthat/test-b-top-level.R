# Fixture: testthat 3 drops a failed expectation outside test_that() when a test of the same file
# follows; muttest therefore never sees it, and the run must not stop on it.
expect_true(ff_top_level())

test_that("a test after the top-level expectation", expect_true(is.function(ff_top_level)))
