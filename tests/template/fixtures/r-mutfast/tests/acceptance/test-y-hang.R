# Fixture: the hang-late mutant loops here, after its failed test in the first folder.
test_that("hang-late mutant loops in a later file", {
  while (!ff_hang_late()) NULL
  succeed()
})
