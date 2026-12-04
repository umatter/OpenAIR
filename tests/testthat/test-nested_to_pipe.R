test_that("nested_to_pipe throws an error for invalid input, before any API call", {
  local_no_completion()
  input <- "invalid_input <- (x + y"
  expect_error(nested_to_pipe(input), "The input does not contain valid R code.")
})

test_that("nested_to_pipe does not run the input code (SEC-1)", {
  marker <- tempfile()
  on.exit(unlink(marker), add = TRUE)
  rec <- local_mock_completion("```r\nx <- 1 %>% sqrt()\n```")
  out <- suppressMessages(
    nested_to_pipe(sprintf('writeLines("ran", "%s")', r_literal_path(marker))))
  expect_false(file.exists(marker))
  expect_equal(length(rec$calls), 1)
})

test_that("nested_to_pipe errors if the input exceeds the token limit, before any API call", {
  local_no_completion()
  long_input <- paste(rep(
    "result <- mean(sqrt(abs(rnorm(10, 0, 1))), na.rm = TRUE)", 200),
    collapse = "\n")
  expect_error(nested_to_pipe(long_input, n_tokens_limit = 3000),
    "more than the limit of 3000", class = "openair_input_too_long")
})

test_that("nested_to_pipe returns a character string for valid input (live)", {
  skip_if_no_live_api()
  input <- "result <- mean(sqrt(abs(rnorm(10, 0, 1))), na.rm = TRUE)"
  output <- nested_to_pipe(input)
  expect_type(output, "character")
})

test_that("nested_to_pipe writes a -pipe.R file for file input (live)", {
  skip_if_no_live_api()
  input_file <- tempfile(fileext = ".R")
  on.exit(unlink(input_file), add = TRUE)
  write("result <- mean(sqrt(abs(rnorm(10, 0, 1))), na.rm = TRUE)", input_file)
  output_file <- nested_to_pipe(input_file)
  on.exit(unlink(output_file), add = TRUE)
  expect_true(file.exists(output_file))
  expect_match(output_file, "-pipe.R$")
})
