test_that("add_roxygen errors on input without an R function, before any API call", {
  local_no_completion()
  # a mistyped path is read as text, with a warning (TEXT-8)
  expect_warning(
    expect_error(add_roxygen("nonexistent_file.R"),
      "does not contain a valid R function"),
    "looks like a file path")
})

test_that("add_roxygen returns documentation for a function string (live)", {
  skip_if_no_live_api()
  result <- add_roxygen("test_function <- function(x) { x + 1 }")
  expect_type(result, "character")
})

test_that("add_roxygen writes a documented copy of a file (live)", {
  skip_if_no_live_api()
  test_file <- tempfile(fileext = ".R")
  on.exit(unlink(test_file), add = TRUE)
  write("test_function <- function(x) { x + 1 } \n", test_file)
  out <- add_roxygen(test_file)
  on.exit(unlink(out), add = TRUE)
  expect_true(contains_roxygen(out))
})
