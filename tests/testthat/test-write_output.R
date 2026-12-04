# write_output() and the file-writing helpers (HELP-8, HELP-3, HELP-4).

test_that("output_path derives sibling paths and none for literal or URL input", {
  expect_equal(output_path("d.v2/a.py", ".R"), "d.v2/a.R")
  expect_equal(output_path("d/a.R", "-pipe.R"), "d/a-pipe.R")
  expect_equal(output_path("d/noext", "-pipe.R"), "d/noext-pipe.R")
  expect_equal(output_path("d/a.R", ".R", output_file = "o.R"), "o.R")
  expect_null(output_path("character string", ".R"))
  expect_null(output_path("https://example.com/a.py", ".R"))
  expect_error(output_path("d/a.R", ".R"), "same as the input")
})

test_that("write_output writes, refuses to overwrite, and refuses invalid output", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  input <- file.path(dir, "a.py")

  path <- write_output("x <- 1", input, ".R")
  expect_equal(path, file.path(dir, "a.R"))
  expect_equal(readLines(path), "x <- 1")

  expect_error(write_output("x <- 2", input, ".R"),
    class = "openair_file_exists")
  expect_equal(readLines(path), "x <- 1")

  write_output("x <- 2", input, ".R", overwrite = TRUE)
  expect_equal(readLines(path), "x <- 2")

  err <- tryCatch(write_output("x <- (", input, ".R", overwrite = TRUE,
    valid = FALSE), error = identity)
  expect_s3_class(err, "openair_invalid_output")
  expect_equal(err$output, "x <- (")
  expect_equal(readLines(path), "x <- 2")

  expect_null(write_output("x <- 1", "character string", ".R"))
  expect_null(write_output("x <- 1", "https://example.com/a.py", ".R"))
})

# One row per file-writing helper: the call, the input file name, the reply,
# the expected output file name, the text it must hold and, for validating
# helpers, an invalid reply.
helper_cases <- list(
  list(name = "python_to_r", fun = function(f, ...) python_to_r(f, ...),
    input = "conv.py", src = "x = 5", reply = "x <- 5", out = "conv.R",
    expect_out = "x <- 5", invalid = "x <- ("),
  list(name = "java_to_r", fun = function(f, ...) java_to_r(f, ...),
    input = "Conv.java", src = "int x = 5;", reply = "x <- 5", out = "Conv.R",
    expect_out = "x <- 5", invalid = "x <- ("),
  list(name = "r_to_python", fun = function(f, ...) r_to_python(f, ...),
    input = "conv.R", src = "x <- 5", reply = "x = 5", out = "conv.py",
    expect_out = "x = 5",
    invalid = if (python_works()) "x = (" else NULL),
  list(name = "nested_to_pipe", fun = function(f, ...) nested_to_pipe(f, ...),
    input = "conv.R", src = "y <- sum(sqrt(1))",
    reply = "y <- 1 %>% sqrt() %>% sum()", out = "conv-pipe.R",
    expect_out = "y <- 1 %>% sqrt() %>% sum()", invalid = "y <- ("),
  list(name = "references_to_bibtex",
    fun = function(f, ...) references_to_bibtex(f, ...),
    input = "refs", src = "Doe, J. (2020). T.", reply = "@article{doe, title={T}}",
    out = "refs.bib",
    expect_out = "@article{doe, title={T}}", invalid = NULL),
  list(name = "write_test", fun = function(f, ...) write_test(f, ...),
    input = "f.R", src = "f <- function(x) {\n x + 1\n}",
    reply = "test_that('f', expect_equal(f(1), 2))", out = "test-f.R",
    expect_out = "test_that('f', expect_equal(f(1), 2))",
    invalid = "test_that('f', {"),
  list(name = "refactor", fun = function(f, ...) refactor(f, ...),
    input = "script.R", src = "y <- 1+1", reply = "y <- 1 + 1",
    out = "script_refactored.R",
    expect_out = "y <- 1 + 1", invalid = "y <- ("),
  list(name = "add_roxygen", fun = function(f, ...) add_roxygen(f, ...),
    input = "f.R", src = "f <- function(x) {\n x + 1\n}",
    reply = "#' Add one\n#' @param x A number.", out = "f_documented.R",
    # the docs, then the original code
    expect_out = "#' Add one\n#' @param x A number.\nf <- function(x) {\n x + 1\n}",
    invalid = NULL)
)

for (case in helper_cases) {
  test_that(paste0(case$name, " writes a sibling file and returns its path (HELP-8)"), {
    local_editor_recorder()
    dir <- new_temp_dir()
    on.exit(unlink(dir, recursive = TRUE), add = TRUE)
    input <- file.path(dir, case$input)
    writeLines(case$src, input)
    local_mock_completion(case$reply)

    path <- suppressMessages(case$fun(input))
    expect_same_file(path, file.path(dir, case$out))
    expect_true(file.exists(path))
    expect_equal(trimws(paste(readLines(path), collapse = "\n")),
      case$expect_out)
    expect_equal(readLines(input), strsplit(case$src, "\n")[[1]])
  })

  test_that(paste0(case$name, " refuses to overwrite before any API call (HELP-8)"), {
    local_editor_recorder()
    dir <- new_temp_dir()
    on.exit(unlink(dir, recursive = TRUE), add = TRUE)
    input <- file.path(dir, case$input)
    writeLines(case$src, input)
    existing <- file.path(dir, case$out)
    writeLines("hand-written", existing)
    local_no_completion()

    expect_error(suppressMessages(case$fun(input)),
      class = "openair_file_exists")
    expect_equal(readLines(existing), "hand-written")
  })

  test_that(paste0(case$name, " overwrites with overwrite = TRUE (HELP-8)"), {
    local_editor_recorder()
    dir <- new_temp_dir()
    on.exit(unlink(dir, recursive = TRUE), add = TRUE)
    input <- file.path(dir, case$input)
    writeLines(case$src, input)
    existing <- file.path(dir, case$out)
    writeLines("hand-written", existing)
    local_mock_completion(case$reply)

    path <- suppressMessages(case$fun(input, overwrite = TRUE))
    expect_same_file(path, existing)
    expect_false(identical(readLines(existing), "hand-written"))
  })

  if (!is.null(case$invalid)) {
    test_that(paste0(case$name, " does not write output that failed validation (HELP-8)"), {
      dir <- new_temp_dir()
      on.exit(unlink(dir, recursive = TRUE), add = TRUE)
      input <- file.path(dir, case$input)
      writeLines(case$src, input)
      local_mock_completion(case$invalid)

      err <- tryCatch(suppressMessages(case$fun(input)), error = identity)
      expect_s3_class(err, "openair_invalid_output")
      expect_match(err$output, case$invalid, fixed = TRUE)
      expect_false(file.exists(file.path(dir, case$out)))
    })

    test_that(paste0(case$name, " returns literal input's invalid output with a warning (HELP-8)"), {
      local_mock_completion(case$invalid)
      msgs <- testthat::capture_messages(res <- withVisible(case$fun(case$src)))
      expect_true(res$visible)
      expect_match(res$value, case$invalid, fixed = TRUE)
      expect_true(any(grepl("invalid", msgs)))
    })
  }
}

test_that("refactor never touches the source and writes only the new code (HELP-3)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  input <- file.path(dir, "counter.R")
  writeLines(c("counter <- 0", "counter <- counter + 1"), input)
  # a fenced reply: the ```r tag is not written to the file (TEXT-1)
  local_mock_completion("```r\ncounter <- 100\n```")

  path <- suppressMessages(refactor(input))
  expect_equal(path, file.path(dir, "counter_refactored.R"))
  expect_equal(readLines(input), c("counter <- 0", "counter <- counter + 1"))
  out <- readLines(path)
  expect_false(any(grepl("OLD VERSION", out)))
  expect_false(any(grepl("counter <- 0", out, fixed = TRUE)))
  env <- new.env()
  sys.source(path, envir = env)
  expect_equal(env$counter, 100)
})

test_that("literal input still returns the text after an invalid-output warning", {
  local_mock_completion("x <- (")
  expect_equal(suppressMessages(python_to_r("x = 5")), "x <- (")
})

# write_code() (HELP-4) -------------------------------------------------------

test_that("write_code stops on an existing file before any other work (HELP-4)", {
  id <- "test-write-code-exists"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  writeLines("important <- 42", f)
  local_no_completion()
  rec <- local_write_code_mocks()

  expect_error(write_code(f, chatlog_id = id), class = "openair_file_exists")
  expect_equal(readLines(f), "important <- 42")
  expect_length(rec$navigated, 0)
  expect_false(exists(id, envir = OpenAIR_env))
})

test_that("write_code creates the file only after generation succeeds (HELP-4)", {
  id <- "test-write-code-fail"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  local_no_completion()
  local_write_code_mocks()

  expect_error(suppressMessages(write_code(f, chatlog_id = id)),
    "NETWORK CALL ATTEMPTED")
  expect_false(file.exists(f))
})

test_that("write_code writes the generated code to a new file (HELP-4)", {
  id <- "test-write-code-ok"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  local_mock_completion("```r\nx <- 1\n```")
  rec <- local_write_code_mocks()

  out <- suppressMessages(write_code(f, chatlog_id = id))
  expect_equal(out, f)
  expect_equal(trimws(paste(readLines(f), collapse = "\n")), "x <- 1")
  expect_true(f %in% rec$navigated)
})

test_that("write_code with overwrite = TRUE keeps the file if generation fails (HELP-4)", {
  id <- "test-write-code-overwrite"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  writeLines("important <- 42", f)
  local_no_completion()
  local_write_code_mocks()

  expect_error(suppressMessages(write_code(f, chatlog_id = id,
    overwrite = TRUE)), "NETWORK CALL ATTEMPTED")
  expect_equal(readLines(f), "important <- 42")
})

test_that("write_code with overwrite = TRUE replaces the file after generation", {
  id <- "test-write-code-replace"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  writeLines("important <- 42", f)
  local_mock_completion("```r\nx <- 1\n```")
  local_write_code_mocks()

  suppressMessages(write_code(f, chatlog_id = id, overwrite = TRUE))
  expect_equal(trimws(paste(readLines(f), collapse = "\n")), "x <- 1")
})

test_that("write_code does not write a prose-only reply as code (SEC-1 follow-up)", {
  id <- "test-write-code-prose"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  # "Done:" becomes "Done." after the colon rewrite, which parses as a symbol
  local_mock_completion("Done:")
  local_write_code_mocks()

  out <- suppressMessages(capture.output(write_code(f, chatlog_id = id)))
  expect_false(file.exists(f))
})

test_that("write_code writes an unfenced reply that is R code", {
  id <- "test-write-code-unfenced"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  local_mock_completion("x <- 1\ny <- x + 1")
  local_write_code_mocks()

  suppressMessages(capture.output(write_code(f, chatlog_id = id)))
  expect_equal(readLines(f), c("x <- 1", "y <- x + 1"))
})

test_that("overwrite comes after ... so unnamed extra arguments still reach chat_completion()", {
  helpers <- list(add_roxygen, java_to_r, nested_to_pipe, python_to_r,
    r_to_python, references_to_bibtex, refactor, write_code, write_test)
  for (f in helpers) {
    args <- names(formals(f))
    expect_true(match("overwrite", args) > match("...", args))
  }
})

# HELP-9: a truncated or filtered reply is never written ----------------------

for (case in helper_cases) {
  for (reason in c("length", "content_filter")) {
    test_that(paste0(case$name, " never writes a reply with finish_reason ",
      reason, " (HELP-9)"), {
      local_editor_recorder()
      dir <- new_temp_dir()
      on.exit(unlink(dir, recursive = TRUE), add = TRUE)
      input <- file.path(dir, case$input)
      writeLines(case$src, input)
      local_mock_completion(case$reply, finish_reason = reason)

      err <- tryCatch(suppressMessages(case$fun(input)), error = identity)
      expect_s3_class(err, c("openair_incomplete_response", "openair_error"))
      expect_equal(err$finish_reason, reason)
      expect_equal(err$output, case$reply)
      expect_false(file.exists(file.path(dir, case$out)))
      expect_equal(readLines(input), strsplit(case$src, "\n")[[1]])
    })
  }

  test_that(paste0(case$name, " does not return a truncated conversion of ",
    "literal input (HELP-9)"), {
    local_editor_recorder()
    local_mock_completion(case$reply, finish_reason = "length")
    expect_error(suppressMessages(case$fun(case$src)),
      "finish_reason \"length\"", class = "openair_incomplete_response")
  })
}

test_that("a truncated BibTeX reply is not written (HELP-9 report case)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  input <- file.path(dir, "refs")
  writeLines("Doe, J. (2020). T.", input)
  local_mock_completion(
    "```\n@article{a,\n  title={Foo},\n  author={Bar, B",
    finish_reason = "length")
  expect_error(suppressMessages(references_to_bibtex(input)),
    class = "openair_incomplete_response")
  expect_false(file.exists(file.path(dir, "refs.bib")))
})

test_that("a reply without content is refused before clean_output (HELP-9)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  input <- file.path(dir, "conv.R")
  writeLines("y <- sum(sqrt(1))", input)
  testthat::local_mocked_bindings(chat_completion = function(...) {
    resp <- fake_response("x", finish_reason = "content_filter")
    resp$choices$message$content <- NA
    resp
  })
  expect_error(suppressMessages(nested_to_pipe(input)),
    "finish_reason \"content_filter\"", class = "openair_incomplete_response")
  expect_false(file.exists(file.path(dir, "conv-pipe.R")))
})

test_that("write_code does not write a truncated reply (HELP-9)", {
  id <- "test-write-code-truncated"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  local_mock_completion("```r\nx <- c(1,", finish_reason = "length")
  local_write_code_mocks()
  expect_error(suppressMessages(write_code(f, chatlog_id = id)),
    class = "openair_incomplete_response")
  expect_false(file.exists(f))
})
