test_that("contains_r_func finds every form of function definition (TEXT-4)", {
  defs <- c(
    "f <- function(x) x",
    "print.foo <- function(x) {\n  cat('foo')\n}",
    "my.fun <- function(x) x",
    "f = function(x) x",
    "`my fun` <- function(x) x",
    "(function(x) x) -> f",
    "f <- (function(x) x)",
    "f <<- function() 1",
    "f <- g <- function() 1",
    "x <- 1\nf <- function(a,\n  b) {\n  a + b\n}\ny <- 2"
  )
  for (def in defs) {
    expect_identical(contains_r_func(def), TRUE, info = def)
  }
})

test_that("contains_r_func finds a \\(x) lambda definition (TEXT-4)", {
  # the lambda syntax is R >= 4.1.0; on R 4.0 it does not parse, so FALSE is
  # right there and the package's own floor stays R 4.0.0 (PKG-20)
  skip_if(getRversion() < "4.1.0", "\\(x) needs R >= 4.1.0")
  expect_identical(contains_r_func("f <- \\(x) x + 1"), TRUE)
})

test_that("contains_r_func is FALSE for broken or function-free code (TEXT-4)", {
  not_defs <- c(
    "f <- function(x {",
    "f <- function( ))) {{",
    "my_f <- function(x",
    "x <- 1",
    "lapply(1:3, function(i) i)",
    "function(x) x",
    "# f <- function(x) x",
    "Here is a function: f <- function(x) x"
  )
  for (def in not_defs) {
    expect_identical(contains_r_func(def), FALSE, info = def)
  }
})

test_that("add_roxygen and write_test accept dotted function names (TEXT-4)", {
  local_mock_completion("#' Read data\nread.data <- function(path) read.csv(path)")
  expect_no_error(suppressMessages(
    add_roxygen("read.data <- function(path) read.csv(path)")))

  local_mock_completion("test_that('x', expect_true(TRUE))")
  expect_no_error(suppressMessages(
    write_test("print.foo <- function(x, ...) {\n  cat('foo')\n}")))
})

test_that("add_roxygen and write_test refuse broken code before any call (TEXT-4)", {
  local_no_completion()
  expect_error(add_roxygen("f <- function(x {"), "valid R function")
  expect_error(write_test("my_f <- function(x"), "valid R function")
})
