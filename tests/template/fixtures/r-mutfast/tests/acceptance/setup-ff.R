# Fixture: setup code runs before any test file of this folder and outside test_that(); an error here
# ends the whole test run of the mutant, so the full run reports it as RuntimeError. The fail-fast run
# must still set this folder up after an earlier failed test, or the mutant would turn into Killed.
if (!ff_setup_fail()) stop("setup of the second folder fails for the setup-fail mutant")
