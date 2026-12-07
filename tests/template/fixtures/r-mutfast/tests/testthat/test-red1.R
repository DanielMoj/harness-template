# Fixture: red without any mutant; excluded by MUT_TEST_EXCLUDE='^red' except in the red pre-run case.
test_that("red one", expect_equal(1, 2))
