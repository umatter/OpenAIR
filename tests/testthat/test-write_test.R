test_that("write_test errors on input without an R function, before any API call", {
  local_no_completion()
  # a mistyped path is read as text, with a warning (TEXT-8)
  expect_warning(
    expect_error(write_test("nonexistent_file.R"),
      "does not contain a valid R function"),
    "looks like a file path")
})

test_that("write_test returns character for valid input (live)", {
  skip_if_no_live_api()
  result <- write_test("test_function <- function(x) { x + 1 }")
  expect_type(result, "character")
})
