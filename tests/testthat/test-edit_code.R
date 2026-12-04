# edit_code() rewrites its file in place (by design); these tests drive it
# offline with mocked input, editor and API.

local_edit_session <- function(reply, src = c("x <- 1", "y <- 2"),
  env = parent.frame()) {
  dir <- new_temp_dir()
  do.call(on.exit, list(substitute(unlink(dir, recursive = TRUE),
    list(dir = dir)), add = TRUE), envir = env)
  f <- file.path(dir, "analysis.R")
  writeLines(src, f)
  id <- paste0("test-edit-code-", basename(dir))
  do.call(on.exit, list(substitute(drop_chatlog(id), list(id = id)),
    add = TRUE), envir = env)
  rec <- local_mock_completion(reply, env = env)
  nav <- local_write_code_mocks(c("make x 100", "GO!"), env = env)
  list(file = f, id = id, rec = rec, nav = nav)
}

test_that("edit_code writes the returned code block back to the file", {
  s <- local_edit_session("```r\nx <- 2\n```")
  out <- suppressMessages(capture.output(res <- edit_code(s$file,
    chatlog_id = s$id)))
  expect_equal(res, s$file)
  expect_equal(trimws(paste(readLines(s$file), collapse = "\n")), "x <- 2")
  expect_match(sent_prompt(s$rec), "make x 100", fixed = TRUE)
  expect_true(s$file %in% s$nav$navigated)
})

test_that("edit_code keeps the code block when the reply has a one-word lead-in", {
  # "Updated:" becomes "Updated." which parses as R; the code block must win
  s <- local_edit_session("Updated:\n```r\nx <- 100\n```")
  suppressMessages(capture.output(edit_code(s$file, chatlog_id = s$id)))
  expect_equal(trimws(paste(readLines(s$file), collapse = "\n")), "x <- 100")
})

test_that("edit_code writes an unfenced reply that is R code", {
  s <- local_edit_session("x <- 3\ny <- 4")
  suppressMessages(capture.output(edit_code(s$file, chatlog_id = s$id)))
  expect_equal(readLines(s$file), c("x <- 3", "y <- 4"))
})

test_that("edit_code leaves the file alone when no code is returned", {
  for (reply in c("Done:", "Done", "Sorry, I cannot help with that.")) {
    s <- local_edit_session(reply)
    suppressMessages(capture.output(edit_code(s$file, chatlog_id = s$id)))
    expect_equal(readLines(s$file), c("x <- 1", "y <- 2"), info = reply)
  }
})

test_that("unfenced_r_code accepts R code and rejects prose and bare words", {
  expect_equal(unfenced_r_code("x <- 1\ny <- 2\n"), "x <- 1\ny <- 2")
  expect_equal(unfenced_r_code("library(dplyr)"), "library(dplyr)")
  expect_equal(unfenced_r_code("Done"), "")
  expect_equal(unfenced_r_code("Done."), "")
  expect_equal(unfenced_r_code("42"), "")
  expect_equal(unfenced_r_code("Here is the code:"), "")
  expect_equal(unfenced_r_code(""), "")
})

test_that("edit_code leaves the file alone when the reply is truncated (HELP-9)", {
  s <- local_edit_session("```r\nx <- c(1,")
  local_mock_completion("```r\nx <- c(1,", finish_reason = "length")
  expect_error(suppressMessages(capture.output(edit_code(s$file,
    chatlog_id = s$id))), class = "openair_incomplete_response")
  expect_equal(readLines(s$file), c("x <- 1", "y <- 2"))
})

test_that("edit_code stops on a directory or a missing file before any call", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  id <- paste0("test-edit-code-dir-", basename(dir))
  on.exit(drop_chatlog(id), add = TRUE)
  local_no_completion()
  rec <- local_write_code_mocks(c("make x", "GO!"))
  expect_error(edit_code(dir, chatlog_id = id), "Did not find")
  expect_error(edit_code(file.path(dir, "nope.R"), chatlog_id = id),
    "Did not find")
  expect_equal(rec$prompts, 0L)
  expect_false(exists(id, envir = OpenAIR_env))
})
