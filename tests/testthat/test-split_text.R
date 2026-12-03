
test_that("split_text returns the correct number of chunks and tokens", {
  text <- "This is an example of a large text string that will be split into chunks of N tokens each by our custom R function."
  N <- 5

  result <- split_text(text, N)

  expected_num_chunks <- ceiling(length(strsplit(text, "\\s+")[[1]]) / N)
  expect_equal(length(result), expected_num_chunks)

  for (chunk in result[-length(result)]) {
    expect_equal(length(strsplit(chunk, "\\s+")[[1]]), N)
  }
})

test_that("split_text works with non-integer N values", {
  text <- "This is an example of a large text string that will be split into chunks of N tokens each by our custom R function."
  N <- 5.2

  expect_error(split_text(text, N), "must be a positive integer")
})

test_that("split_text works with negative N values", {
  text <- "This is an example of a large text string that will be split into chunks of N tokens each by our custom R function."
  N <- -5

  expect_error(split_text(text, N), "must be a positive integer")
})

test_that("split_text returns a character vector (TEXT-11)", {
  expect_identical(split_text("a b c d", 2), c("a b", "c d"))
  expect_identical(split_text("a b c", 2), c("a b", "c"))
})

test_that("split_text ignores leading and trailing whitespace (TEXT-11)", {
  expect_identical(split_text("  leading and trailing  ", 2),
    c("leading and", "trailing"))
  expect_identical(split_text("one two\n", 1), c("one", "two"))
  expect_identical(split_text("", 2), character(0))
  expect_identical(split_text("   ", 2), character(0))
})

test_that("split_text validates its arguments (TEXT-11, TEXT-9)", {
  expect_error(split_text("a b", c(1, 2)), "must be a positive integer")
  expect_error(split_text("a b", NA), "must be a positive integer")
  expect_error(split_text("a b", "2"), "must be a positive integer")
  expect_error(split_text(c("a b c", "d e f"), 2), "single string")
  expect_error(split_text(NA_character_, 2), "single string")
})
