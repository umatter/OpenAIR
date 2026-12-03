# run_template(), the one request pipeline of the template helpers
# (DESIGN-1), and the conventions every helper shares through it: input
# checked before the paid call (HELP-15), optional size check (HELP-18), token
# usage reported only when present (HELP-17), one return convention
# (DESIGN-2).

tpl <- data.frame(role = c("system", "user"),
  content = c("System 100% sure.", "Convert: %s. Done."))

test_that("run_template fills the last row only and returns the cleaned reply", {
  rec <- local_mock_completion("```r\nx <- 1\n```")
  out <- suppressMessages(run_template(tpl, "a %d b", what = "R code"))
  expect_equal(out, "x <- 1")
  expect_equal(rec$msgs$content,
    c("System 100% sure.", "Convert: a %d b. Done."))
})

test_that("run_template fills several %s slots in order", {
  tpl2 <- data.frame(role = "user", content = "Types: %s. Text: %s")
  rec <- local_mock_completion("ok")
  suppressMessages(run_template(tpl2, c("persons", "Hello"), what = "x"))
  expect_equal(sent_prompt(rec), "Types: persons. Text: Hello")
})

test_that("run_template passes ... to chat_completion()", {
  rec <- local_mock_completion("ok")
  suppressMessages(run_template(tpl, "x", temperature = 0, what = "x"))
  expect_equal(rec$calls[[1]]$args, list(temperature = 0))
})

test_that("run_template refuses empty input before any API call (HELP-15)", {
  local_no_completion()
  for (input in list("", "  \n\t ", character(0), NA_character_)) {
    expect_error(run_template(tpl, input, what = "R code"),
      class = "openair_empty_input")
  }
})

test_that("run_template checks the input size before any API call (HELP-18)", {
  local_no_completion()
  expect_error(run_template(tpl, "a b c d e", max_input_words = 4,
    what = "R code"), "more than the limit of 4", class = "openair_input_too_long")
  rec <- local_mock_completion("ok")
  expect_equal(suppressMessages(run_template(tpl, "a b c d",
    max_input_words = 4, what = "R code")), "ok")
})

test_that("run_template reports token usage only when the response has it (HELP-17)", {
  local_mock_completion("ok")
  msgs <- testthat::capture_messages(run_template(tpl, "x", what = "R code"))
  expect_true(any(grepl("Total tokens used: 15", msgs, fixed = TRUE)))
  local_mock_completion("ok", usage = FALSE)
  msgs <- testthat::capture_messages(out <- run_template(tpl, "x",
    what = "R code"))
  expect_equal(out, "ok")
  expect_false(any(grepl("tokens", msgs)))
})

test_that("run_template refuses a truncated reply", {
  local_mock_completion("```r\nx <- c(1,", finish_reason = "length")
  expect_error(suppressMessages(run_template(tpl, "x", what = "R code")),
    class = "openair_incomplete_response")
})

# Every helper, through run_template ------------------------------------------

text_helpers <- list(
  python_to_r = function(x, ...) python_to_r(x, ...),
  r_to_python = function(x, ...) r_to_python(x, ...),
  java_to_r = function(x, ...) java_to_r(x, ...),
  refactor = function(x, ...) refactor(x, ...),
  nested_to_pipe = function(x, ...) nested_to_pipe(x, ...),
  references_to_bibtex = function(x, ...) references_to_bibtex(x, ...),
  write_test = function(x, ...) write_test(x, ...),
  add_roxygen = function(x, ...) add_roxygen(x, ...),
  extract_entities = function(x, ...) extract_entities(x, ...),
  extract_entities_batched = function(x, ...) extract_entities(x,
    batch_size = 2, ...)
)

for (name in names(text_helpers)) {
  fun <- text_helpers[[name]]

  test_that(paste0(name, " refuses empty input before any API call (HELP-15)"), {
    local_no_completion()
    expect_error(suppressMessages(fun("")), class = "openair_empty_input")
    expect_error(suppressMessages(fun(" \n \n")),
      class = "openair_empty_input")
    empty <- tempfile(fileext = ".txt")
    on.exit(unlink(empty), add = TRUE)
    file.create(empty)
    expect_error(suppressMessages(fun(empty)), class = "openair_empty_input")
  })
}

usage_cases <- list(
  list(fun = function() python_to_r("x = 5"), reply = "x <- 5"),
  list(fun = function() r_to_python("x <- 5"), reply = "x = 5"),
  list(fun = function() java_to_r("int x = 5;"), reply = "x <- 5"),
  list(fun = function() refactor("x <- 5"), reply = "x <- 5"),
  list(fun = function() nested_to_pipe("y <- sum(x)"), reply = "y <- x %>% sum()"),
  list(fun = function() references_to_bibtex("Doe (2020)."),
    reply = "@article{doe, title={T}}"),
  list(fun = function() write_test("f <- function(x) x"),
    reply = "test_that('f', expect_equal(f(1), 1))"),
  list(fun = function() add_roxygen("f <- function(x) x"),
    reply = "#' Identity"),
  list(fun = function() extract_entities("I live in Bern."),
    reply = "name,entity_type,description\nBern,locations,A city")
)

test_that("helpers keep the reply when the response has no usage block (HELP-17)", {
  for (case in usage_cases) {
    local_mock_completion(case$reply, usage = FALSE)
    expect_no_error(suppressMessages(out <- case$fun()))
    expect_false(is.null(out))
  }
})

test_that("literal input returns the text visibly (DESIGN-2)", {
  local_mock_completion("x <- 5")
  res <- withVisible(suppressMessages(java_to_r("int x = 5;")))
  expect_true(res$visible)
  expect_equal(res$value, "x <- 5")
  res <- withVisible(suppressMessages(python_to_r("x = 5")))
  expect_true(res$visible)
})

test_that("java_to_r does not print the converted code (DESIGN-2)", {
  local_mock_completion("x_converted <- 5")
  msgs <- testthat::capture_messages(java_to_r("int x = 5;"))
  expect_false(any(grepl("x_converted", msgs, fixed = TRUE)))
})

test_that("python_to_r judges its input before the call, not with a regex (HELP-15)", {
  rec <- local_mock_completion("print('hi')")
  msgs <- testthat::capture_messages(python_to_r("print('hi')"))
  expect_false(any(grepl("does not appear to be valid Python", msgs)))
  # the try/except note comes before the request
  local_no_completion()
  msgs <- testthat::capture_messages(expect_error(
    python_to_r("try:\n  x = 1\nexcept Exception as e:\n  pass\n"),
    "NETWORK CALL ATTEMPTED"))
  expect_true(any(grepl("direct equivalent in R", msgs, fixed = TRUE)))
})

test_that("nested_to_pipe counts tokens of the text it has, not of a path (HELP-18)", {
  local_no_completion()
  long_input <- paste(rep(
    "result <- mean(sqrt(abs(rnorm(10, 0, 1))), na.rm = TRUE)", 200),
    collapse = "\n")
  expect_error(nested_to_pipe(long_input, n_tokens_limit = 3000),
    class = "openair_input_too_long")
  # a one-line input is counted as text, without a read_text() path warning
  rec <- local_mock_completion("```r\nx <- y %>% f()\n```")
  expect_no_warning(suppressMessages(nested_to_pipe("x <- f(y)")))
})

file_cases <- list(
  list(fun = function(f) python_to_r(f), input = "a.py", src = "x = 5",
    reply = "x <- 5", out = "a.R"),
  list(fun = function(f) r_to_python(f), input = "a.R", src = "x <- 5",
    reply = "x = 5", out = "a.py"),
  list(fun = function(f) java_to_r(f), input = "A.java", src = "int x = 5;",
    reply = "x <- 5", out = "A.R"),
  list(fun = function(f) refactor(f), input = "a.R", src = "x <- 5",
    reply = "x <- 5", out = "a_refactored.R"),
  list(fun = function(f) nested_to_pipe(f), input = "a.R", src = "y <- f(x)",
    reply = "y <- x %>% f()", out = "a-pipe.R"),
  list(fun = function(f) references_to_bibtex(f), input = "refs.txt",
    src = "Doe (2020).", reply = "@article{doe, title={T}}", out = "refs.bib")
)

test_that("file input returns the output path invisibly and says so (DESIGN-2)", {
  # one parent directory, removed once: on.exit() in a loop would only see the
  # last iteration's directory
  parent <- new_temp_dir()
  on.exit(unlink(parent, recursive = TRUE), add = TRUE)
  for (case in file_cases) {
    dir <- tempfile("case-", tmpdir = parent)
    dir.create(dir)
    input <- file.path(dir, case$input)
    writeLines(case$src, input)
    local_mock_completion(case$reply)
    msgs <- testthat::capture_messages(res <- withVisible(case$fun(input)))
    expect_false(res$visible, info = case$out)
    expect_equal(res$value, file.path(dir, case$out))
    expect_true(any(grepl(case$out, msgs, fixed = TRUE)), info = case$out)
  }
})
