test_that("is_r accepts syntactically valid R code", {
  expect_true(is_r("x <- 5; y <- 10; z <- x + y"))
  # valid syntax that would fail at run time is still valid R
  expect_true(is_r("x <- 5 + 'a'"))
  expect_true(is_r("stop('x')"))
  expect_true(is_r("y <- undefined_object_xyz + 1"))
  expect_true(is_r("library(notapkgxyz)"))
})

test_that("is_r rejects invalid R code and non-code input", {
  expect_false(is_r("x <- ("))
  expect_false(is_r("if x > 0 print(x)"))
  expect_false(is_r(""))
  expect_false(is_r("   \n  "))
  expect_false(is_r(123))
  expect_false(is_r(NA_character_))
  expect_false(is_r(character(0)))
  expect_false(is_r(NULL))
})

test_that("is_r pastes a character vector into one script", {
  expect_true(is_r(c("f <- function(x) {", "  x + 1", "}")))
  expect_false(is_r(c("f <- function(x) {", "  x + 1")))
  expect_false(is_r(c("x <- 1", NA)))
})

test_that("is_r never evaluates the code (SEC-1)", {
  f <- tempfile()
  on.exit(unlink(f), add = TRUE)
  expect_true(is_r(sprintf('file.create("%s")', r_literal_path(f))))
  expect_false(file.exists(f))

  expect_silent(is_r('cat("SIDE EFFECT\\n")'))
  expect_true(is_r("assign('openair_injected', 42, envir = globalenv())"))
  expect_false(exists("openair_injected", envir = globalenv()))
})
