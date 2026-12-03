# Test the function
test_that("count_tokens() correctly counts the number of tokens in a text string", {

  # Test with a simple string
  expect_equal(count_tokens("This is a test."), 5)

  # Test with a string containing special characters
  expect_equal(count_tokens("Hello, world! This is a test."), 9)

  # Test with an empty string
  expect_equal(count_tokens(""), 0)

  # Test with a string containing only whitespace
  expect_equal(count_tokens("    "), 0)

  # Test with a file path
  test_file_path <- tempfile()
  on.exit(unlink(test_file_path), add = TRUE)
  writeLines("This is a test.", test_file_path)
  expect_equal(count_tokens(test_file_path), 5)

  # Test with a long string
  long_string <- paste(rep("This is a test.", 1000), collapse = " ")
  expect_equal(count_tokens(long_string), 5000)

  # Test with a string containing non-ASCII characters
  expect_equal(count_tokens("Voilà! C'est un test."), 8)
})

test_that("count_tokens rejects NA and vectors (TEXT-12, TEXT-9)", {
  expect_error(count_tokens(NA_character_), "single string")
  expect_error(count_tokens(c("a b", "c")), "single string")
  expect_error(count_tokens(1), "single string")
})

test_that("count_tokens never counts a directory as a file (TEXT-8)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  expect_warning(n <- count_tokens(dir), "directory")
  expect_gt(n, 0)
})

test_that("count_tokens fetches a URL with a timeout and stops on HTTP errors (TEXT-12)", {
  rec <- local_mock_get("one two three")
  expect_equal(count_tokens("https://example.org/a.txt"), 3)
  timeouts <- Filter(function(x) inherits(x, "request") &&
      !is.null(x$options$timeout_ms), rec$dots)
  expect_length(timeouts, 1)

  local_mock_get("<html><body>Server error</body></html>", status = 500L)
  expect_error(count_tokens("https://example.org/a.txt"), "500")
})
