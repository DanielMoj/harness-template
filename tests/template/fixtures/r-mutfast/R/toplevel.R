# Fixture for the fail-fast mutation self-test: a failed expectation outside test_that() that testthat does not record, then a failed test.
ff_top_level <- function() TRUE
