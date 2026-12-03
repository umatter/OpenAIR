# Two paths name the same existing file. Compared normalized with "/", because
# on Windows dirname() returns "/" while tempfile() and normalizePath() give
# "\\" (and tempdir() may be an 8.3 short name), so the strings differ.
expect_same_file <- function(path, expected) {
  expect_equal(normalizePath(path, winslash = "/", mustWork = TRUE),
    normalizePath(expected, winslash = "/", mustWork = TRUE))
}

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

test_that("write_test writes the code without its fences (HELP-5)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  input <- file.path(dir, "foo.R")
  writeLines("foo <- function(x) x + 1", input)
  local_editor_recorder()
  local_mock_completion(
    "```r\ntest_that('foo adds one', {\n  expect_equal(foo(1), 2)\n})\n```")
  path <- suppressMessages(write_test(input))
  out <- readLines(path)
  expect_false(any(grepl("```", out, fixed = TRUE)))
  expect_true(is_r(out))
  expect_equal(out[1], "test_that('foo adds one', {")
})

test_that("write_test returns literal input's tests without fences (HELP-5)", {
  local_mock_completion("```r\ntest_that('f', expect_equal(f(1), 2))\n```")
  out <- suppressMessages(write_test("f <- function(x) x + 1"))
  expect_equal(out, "test_that('f', expect_equal(f(1), 2))")
})

test_that("write_test refuses to write tests that do not parse (HELP-5)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  input <- file.path(dir, "foo.R")
  writeLines("foo <- function(x) x + 1", input)
  local_editor_recorder()
  local_mock_completion("test_that('foo', {\n  expect_equal(foo(1), 2)\n")
  err <- tryCatch(suppressMessages(write_test(input)), error = identity)
  expect_s3_class(err, "openair_invalid_output")
  expect_false(file.exists(file.path(dir, "test-foo.R")))
})

test_that("write_test puts a package's tests in tests/testthat (HELP-12)", {
  pkg <- new_temp_dir()
  on.exit(unlink(pkg, recursive = TRUE), add = TRUE)
  writeLines("Package: foo", file.path(pkg, "DESCRIPTION"))
  dir.create(file.path(pkg, "R"))
  input <- file.path(pkg, "R", "foo.R")
  writeLines("foo <- function(x) x + 1", input)
  local_editor_recorder()
  local_mock_completion("test_that('foo', expect_equal(foo(1), 2))")

  path <- suppressMessages(write_test(input))
  expected <- file.path(pkg, "tests", "testthat", "test-foo.R")
  expect_true(file.exists(expected))
  expect_same_file(path, expected)
  # nothing new in R/, where it would become package code
  expect_equal(list.files(file.path(pkg, "R")), "foo.R")

  # an existing test file is not replaced
  local_no_completion()
  expect_error(suppressMessages(write_test(input)),
    class = "openair_file_exists")
})

test_that("write_test writes test-<name>.R next to a file outside a package (HELP-12)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  # an R/ directory without a DESCRIPTION one level up is not a package
  dir.create(file.path(dir, "R"))
  input <- file.path(dir, "R", "bar.R")
  writeLines("bar <- function(x) x", input)
  local_editor_recorder()
  local_mock_completion("test_that('bar', expect_equal(bar(1), 1))")

  path <- suppressMessages(write_test(input))
  expect_true(file.exists(path))
  expect_same_file(path, file.path(dir, "R", "test-bar.R"))
})

test_that("write_test returns the path invisibly and opens no editor when not interactive (HELP-12, DESIGN-2)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  input <- file.path(dir, "baz.R")
  writeLines("baz <- function(x) x", input)
  local_mock_completion("test_that('baz', expect_equal(baz(1), 1))")
  ed <- local_editor_recorder()

  res <- withVisible(suppressMessages(write_test(input)))
  expect_false(res$visible)
  expect_same_file(res$value, file.path(dir, "test-baz.R"))
  expect_length(ed$opened, 0)
})

test_that("write_test opens the test file it wrote in an interactive session (HELP-12)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  input <- file.path(dir, "qux.R")
  writeLines("qux <- function(x) x", input)
  local_mock_completion("test_that('qux', expect_equal(qux(1), 1))")
  ed <- local_editor_recorder(interactive = TRUE)

  path <- suppressMessages(write_test(input))
  expect_same_file(path, file.path(dir, "test-qux.R"))
  expect_equal(ed$opened, path)

  # literal input writes nothing and opens nothing
  out <- suppressMessages(write_test("qux <- function(x) x"))
  expect_type(out, "character")
  expect_equal(ed$opened, path)
})
