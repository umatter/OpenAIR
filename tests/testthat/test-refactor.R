test_that("refactor stops for input that is not R code, before any API call", {
  local_no_completion()
  invalid_test_file <- tempfile(fileext = ".R")
  on.exit(unlink(invalid_test_file), add = TRUE)
  write("This is not a valid R function file.\n", invalid_test_file)
  expect_error(refactor(invalid_test_file),
    "The input does not contain a valid R code.")
})

test_that("refactor returns a character string for a valid input (live)", {
  skip_if_no_live_api()
  result <- refactor("my_sum <- function(a, b) { return(a + b) }")
  expect_type(result, "character")
})
