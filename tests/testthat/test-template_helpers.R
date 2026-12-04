# Offline tests of the template helpers: chat_completion() is mocked, and each
# test asserts which prompt template was filled and what was sent.

test_that("r_to_python sends the R-to-Python template", {
  rec <- local_mock_completion("```python\nx = 5\n```")
  out <- suppressMessages(r_to_python("x <- 5"))
  expect_match(sent_prompt(rec), "containing R code: x <- 5", fixed = TRUE)
  expect_match(sent_prompt(rec), "into well-documented Python code",
    fixed = TRUE)
  expect_match(out, "x = 5", fixed = TRUE)
})

test_that("java_to_r sends the Java-to-R template", {
  rec <- local_mock_completion("x <- 5")
  java <- "int x = 5;"
  out <- suppressMessages(java_to_r(java))
  expect_match(sent_prompt(rec), "containing Java code: int x = 5;",
    fixed = TRUE)
  expect_match(sent_prompt(rec), "into well-documented R code", fixed = TRUE)
  expect_equal(out, "x <- 5")
})

test_that("refactor sends the refactor template", {
  rec <- local_mock_completion("```r\ny <- 1 + 1\n```")
  out <- suppressMessages(refactor("y <- 1+1"))
  expect_match(sent_prompt(rec), "could be further improved. Please refactor it",
    fixed = TRUE)
  expect_match(sent_prompt(rec), "y <- 1+1", fixed = TRUE)
  expect_match(out, "y <- 1 + 1", fixed = TRUE)
})

test_that("add_roxygen sends the roxygen template and returns the documented code", {
  rec <- local_mock_completion(
    "#' Add one\n#' @param x A number.\nf <- function(x) x + 1")
  out <- suppressMessages(add_roxygen("f <- function(x) {\n x + 1\n}"))
  expect_match(sent_prompt(rec),
    "Please add a detailed roxygen2 documentation", fixed = TRUE)
  expect_match(sent_prompt(rec), "f <- function(x)", fixed = TRUE)
  expect_equal(out,
    "#' Add one\n#' @param x A number.\nf <- function(x) {\n x + 1\n}")
})

test_that("write_test sends the testthat template", {
  rec <- local_mock_completion("test_that('f', expect_equal(f(1), 2))")
  out <- suppressMessages(write_test("f <- function(x) {\n x + 1\n}"))
  expect_match(sent_prompt(rec), "write a test for the following R function",
    fixed = TRUE)
  expect_match(sent_prompt(rec), "f <- function(x)", fixed = TRUE)
  expect_equal(out, "test_that('f', expect_equal(f(1), 2))")
})

test_that("nested_to_pipe sends the pipe template", {
  rec <- local_mock_completion("```r\nres <- c(1, 4) %>% sqrt() %>% sum()\n```")
  out <- suppressMessages(nested_to_pipe("res <- sum(sqrt(c(1, 4)))"))
  expect_match(sent_prompt(rec),
    "written in traditional R-style programming:\nres <- sum(sqrt(c(1, 4)))\n",
    fixed = TRUE)
  expect_match(sent_prompt(rec), "Rewrite this code in the tidyverse-style",
    fixed = TRUE)
  expect_match(out, "%>% sqrt()", fixed = TRUE)
})

test_that("references_to_bibtex sends the BibTeX template", {
  rec <- local_mock_completion("@article{doe2020, title={T}}")
  out <- suppressMessages(references_to_bibtex("Doe, J. (2020). T. J, 1."))
  expect_match(sent_prompt(rec),
    "Here is another list of literature references to be converted",
    fixed = TRUE)
  expect_match(sent_prompt(rec), "Doe, J. (2020). T. J, 1.", fixed = TRUE)
  expect_equal(out, "@article{doe2020, title={T}}")
})

test_that("extract_entities sends the entity template and parses the CSV", {
  rec <- local_mock_completion(paste0(
    "\"name\",\"entity_type\",\"description\"\n",
    "\"Bern\",\"locations\",\"A city\""))
  out <- suppressMessages(extract_entities("I live in Bern.",
    entity_types = c("locations", "persons")))
  expect_match(sent_prompt(rec),
    "Please extract the following entities from the text below: locations, persons",
    fixed = TRUE)
  expect_match(sent_prompt(rec), "I live in Bern.", fixed = TRUE)
  expect_equal(out$name, "Bern")
  expect_equal(out$entity_type, "locations")
})

test_that("python_to_r sends the Python-to-R template (HELP-1)", {
  rec <- local_mock_completion("x <- 5")
  out <- suppressMessages(python_to_r("x = 5"))
  expect_match(sent_prompt(rec), "containing Python code: x = 5", fixed = TRUE)
  expect_match(sent_prompt(rec), "into well-documented R code", fixed = TRUE)
  expect_equal(out, "x <- 5")
})

test_that("converters do not run the model's code (SEC-1)", {
  marker <- tempfile()
  on.exit(unlink(marker), add = TRUE)
  reply <- sprintf('writeLines("ran", "%s")', r_literal_path(marker))
  # the reply must be valid R, or the test passes without testing anything
  expect_true(is_r(reply))
  local_mock_completion(reply)
  suppressMessages(python_to_r("x = 5"))
  suppressMessages(java_to_r("int x = 5;"))
  suppressMessages(refactor("x <- 5"))
  expect_false(file.exists(marker))
})

test_that("file names are not interpreted as cli markup (SEC-3)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  f <- file.path(dir, "fn_{undefined_object_xyz}.R")
  writeLines("f <- function(x) {\n x + 1\n}", f)
  local_mock_completion("#' Add one\nf <- function(x) x + 1")
  expect_no_error(shown <- testthat::capture_messages(add_roxygen(f)))
  expect_true(any(grepl("{undefined_object_xyz}", shown, fixed = TRUE)))
})
