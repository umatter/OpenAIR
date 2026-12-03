test_that("extract_r_code works correctly", {

  # Test with a valid input string
  input_string <- "This is a text string with R code and comments.\n# A comment\nx <- 5\ny = 10\nz <- x + y\nAnother line of text."
  expected_output <- c("# A comment", "x <- 5", "y = 10", "z <- x + y")
  test_output <- extract_r_code(input_string)
  expect_equal(test_output, expected_output)

  # Test with an empty input string
  test_output_empty <- extract_r_code("")
  expect_equal(test_output_empty, character(0))

  # Test with an input string that has no R code or comments
  input_no_code <- "This is a text string without R code and comments."
  test_output_no_code <- extract_r_code(input_no_code)
  expect_equal(test_output_no_code, character(0))

  # Test with an input string that only contains R code
  input_only_code <- "x <- 5\ny = 10\nz <- x + y"
  expected_output_only_code <- c("x <- 5", "y = 10", "z <- x + y")
  test_output_only_code <- extract_r_code(input_only_code)
  expect_equal(test_output_only_code, expected_output_only_code)
})

test_that("extract_r_code drops prose that contains ( or = (TEXT-7)", {
  out <- extract_r_code(
    "Here is the code (see below):\nx <- 1\nThe result = 2 in theory.")
  expect_equal(out, "x <- 1")
})

test_that("extract_r_code keeps multi-line expressions whole (TEXT-7)", {
  expect_equal(extract_r_code("f <- function(x) {\n  x + 1\n}"),
    c("f <- function(x) {", "  x + 1", "}"))

  piped <- "Use this:\nmtcars %>%\n  subset(cyl == 4) %>%\n  head\nDone."
  expect_equal(extract_r_code(piped),
    c("mtcars %>%", "  subset(cyl == 4) %>%", "  head"))
})

test_that("extract_r_code keeps lines starting with s (TEXT-7)", {
  expect_equal(extract_r_code("summary(x)\nsd(x)"), c("summary(x)", "sd(x)"))
})

test_that("extract_r_code keeps every run of code between prose (TEXT-7)", {
  out <- extract_r_code("First:\nx <- 1\nThen we add two.\ny <- x + 2")
  expect_equal(out, c("x <- 1", "y <- x + 2"))
})

test_that("extract_r_code accepts CRLF and vectors (TEXT-7, TEXT-9)", {
  expect_equal(extract_r_code("x <- 1\r\ny <- 2\r\n"), c("x <- 1", "y <- 2"))
  expect_equal(extract_r_code(c("Some text.", "x <- 1", "y <- 2")),
    c("x <- 1", "y <- 2"))
  expect_equal(extract_r_code(character(0)), character(0))
  expect_error(extract_r_code(NA_character_), "character vector")
  expect_error(extract_r_code(1), "character vector")
})

test_that("extract_r_code drops an introduction ending in a colon", {
  expect_equal(extract_r_code("Here is the code:\nx <- 1"), "x <- 1")
  expect_equal(extract_r_code("Steps:\nmtcars %>%\n  head()"),
    c("mtcars %>%", "  head()"))
})

test_that("extract_r_code returns no lone words or comments as code", {
  expect_equal(extract_r_code("Done"), character(0))
  expect_equal(extract_r_code("# only a comment"), character(0))
})
