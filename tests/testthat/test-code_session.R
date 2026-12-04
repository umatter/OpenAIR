# write_code() and edit_code(): interactive only, RStudio optional (HELP-7),
# one session per file (HELP-10), replies stored in the session (HELP-14),
# never writing prose (HELP-11).

test_that("write_code stops early in a non-interactive session (HELP-7)", {
  id <- "test-code-noninteractive"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  local_no_completion()
  rec <- local_write_code_mocks(interactive = FALSE)
  expect_error(write_code(f, chatlog_id = id), "interactive",
    class = "openair_not_interactive")
  expect_equal(rec$prompts, 0L)
  expect_length(rec$navigated, 0)
  expect_false(file.exists(f))
  expect_false(exists(id, envir = OpenAIR_env))
})

test_that("edit_code stops early in a non-interactive session (HELP-7)", {
  id <- "test-code-noninteractive-edit"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  writeLines("x <- 1", f)
  local_no_completion()
  rec <- local_write_code_mocks(interactive = FALSE)
  expect_error(edit_code(f, chatlog_id = id), class = "openair_not_interactive")
  expect_equal(rec$prompts, 0L)
  expect_equal(readLines(f), "x <- 1")
})

test_that("write_code and edit_code work without RStudio (HELP-7)", {
  id <- "test-code-no-rstudio"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  local_mock_completion("```r\nx <- 1\n```")
  rec <- local_write_code_mocks(rstudio = FALSE)
  suppressMessages(write_code(f, chatlog_id = id))
  expect_equal(readLines(f), "x <- 1")

  local_mock_completion("```r\nx <- 2\n```")
  rec <- local_write_code_mocks(rstudio = FALSE)
  suppressMessages(edit_code(f, chatlog_id = id))
  expect_equal(readLines(f), "x <- 2")
  expect_length(rec$navigated, 0)
})

test_that("the default session is per file (HELP-10)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  a <- file.path(dir, "a.R")
  b <- file.path(dir, "b.R")
  writeLines("secret_from_file_a <- 1", a)
  writeLines("b <- 2", b)
  on.exit(drop_chatlog(code_session_id(a)), add = TRUE)
  on.exit(drop_chatlog(code_session_id(b)), add = TRUE)

  rec <- local_mock_completion("```r\nx <- 1\n```")
  local_write_code_mocks(c("change it", "GO!"))
  suppressMessages(edit_code(a))
  local_write_code_mocks(c("change it", "GO!"))
  suppressMessages(edit_code(b))

  sent <- rec$calls[[2]]$msgs
  expect_equal(sent$role, c("system", "user"))
  expect_false(any(grepl("secret_from_file_a", sent$content, fixed = TRUE)))
})

test_that("the session id is the file's normalized path (HELP-10)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  f <- file.path(dir, "new.R")
  old <- setwd(dir)
  # leave dir before it is removed: Windows cannot delete the working directory
  on.exit(setwd(old), add = TRUE, after = FALSE)
  # the same id before and after the file exists, relative or absolute
  id <- code_session_id("new.R")
  writeLines("x <- 1", f)
  expect_equal(code_session_id("new.R"), id)
  expect_equal(code_session_id(f), id)
  expect_false(identical(code_session_id("other.R"), id))
})

test_that("the reply is stored in the session (HELP-14)", {
  id <- "test-code-history"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  rec <- local_mock_completion("```r\nx <- 1\n```")
  local_write_code_mocks(c("make x", "GO!"))
  suppressMessages(write_code(f, chatlog_id = id))

  stored <- get_chatlog(id)@messages
  expect_equal(stored$role, c("system", "user", "assistant"))
  expect_equal(stored$content[3], "```r\nx <- 1\n```")

  local_write_code_mocks(c("now vectorise it", "GO!"))
  suppressMessages(edit_code(f, chatlog_id = id))
  expect_equal(rec$msgs$role, c("system", "user", "assistant", "user"))
  expect_equal(get_chatlog(id)@messages$role,
    c("system", "user", "assistant", "user", "assistant"))
})

test_that("a failed request leaves the session unchanged (HELP-14)", {
  id <- "test-code-failed"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  local_no_completion()
  local_write_code_mocks()
  expect_error(suppressMessages(write_code(f, chatlog_id = id)),
    "NETWORK CALL ATTEMPTED")
  expect_false(exists(id, envir = OpenAIR_env))
})

test_that("edit_code never writes code fished out of prose (HELP-11)", {
  id <- "test-code-prose"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  writeLines(c("x <- 1", "y <- 2", "z <- x + y"), f)
  for (reply in c("I changed it:\nx <- 100",
    "Change line 1 to\nx <- 100\nand keep the rest.")) {
    local_mock_completion(reply)
    local_write_code_mocks(c("make x 100", "GO!"))
    suppressMessages(capture.output(edit_code(f, chatlog_id = id)))
    expect_equal(readLines(f), c("x <- 1", "y <- 2", "z <- x + y"),
      info = reply)
  }
})

test_that("the reply's prose is a message, shown verbatim and suppressible", {
  id <- "test-code-prose-message"
  on.exit(drop_chatlog(id), add = TRUE)
  f <- tempfile(fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  reply <- "Here it is:\n```r\nx <- 1\n```\nIt sets {x} to one."

  # nothing goes to standard output, so suppressMessages() silences it all
  local_mock_completion(reply)
  local_write_code_mocks(c("make x", "GO!"))
  expect_silent(suppressMessages(write_code(f, chatlog_id = id)))
  local_mock_completion(reply)
  local_write_code_mocks(c("make x", "GO!"))
  expect_silent(suppressMessages(edit_code(f, chatlog_id = id)))

  # the prose is still shown, braces and all (not interpolated)
  local_mock_completion(reply)
  local_write_code_mocks(c("make x", "GO!"))
  msgs <- testthat::capture_messages(write_code(f, chatlog_id = id,
    overwrite = TRUE))
  expect_true(any(grepl("It sets {x} to one.", msgs, fixed = TRUE)))
  local_mock_completion(reply)
  local_write_code_mocks(c("make x", "GO!"))
  msgs <- testthat::capture_messages(edit_code(f, chatlog_id = id))
  expect_true(any(grepl("It sets {x} to one.", msgs, fixed = TRUE)))
  expect_equal(readLines(f), "x <- 1")
})
