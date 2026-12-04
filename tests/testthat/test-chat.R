test_that("High-level chat conversation works (live)", {
  skip_if_no_live_api()
  chat("In one sentence, what is ChatGPT?")
  chat("Now say it in the style of the late Steve Jobs.")
})

test_that("chat() appends the user message and the reply to the chatlog", {
  id <- "test-chat-state"
  on.exit(drop_chatlog(id), add = TRUE)
  rec <- local_mock_completion("Hello back!")

  out <- chat("Hi", chatlog_id = id, output = "message")
  expect_equal(out, "Hello back!")
  log <- get_chatlog(id)@messages
  expect_equal(log$role, c("system", "user", "assistant"))
  expect_equal(log$content[2:3], c("Hi", "Hello back!"))

  chat("Again", chatlog_id = id, output = "message")
  expect_equal(rec$msgs$role, c("system", "user", "assistant", "user"))
  expect_equal(nrow(get_chatlog(id)@messages), 5)
})

test_that("chat() returns the response object on request", {
  id <- "test-chat-response"
  on.exit(drop_chatlog(id), add = TRUE)
  local_mock_completion("Hi")
  resp <- chat("Hi", chatlog_id = id, output = "response_object")
  expect_equal(resp$id, "chatcmpl-test")
})

test_that("chat() prints the reply to the console by default", {
  id <- "test-chat-console"
  on.exit(drop_chatlog(id), add = TRUE)
  local_mock_completion("Plain answer.")
  shown <- cli::cli_fmt(chat("Hi", chatlog_id = id))
  expect_true(any(grepl("Plain answer.", shown, fixed = TRUE)))
})

test_that("chat() rejects an unknown output mode before any API call", {
  local_no_completion()
  expect_error(chat("Hi", chatlog_id = "test-chat-bad", output = "nope"),
    "Argument output needs to be one of")
})

test_that("%c% chats on the current chat", {
  # set aside a current chat left by an earlier (e.g. live) test, restore it
  current <- ".__CURRENTCHAT__"
  if (exists(current, envir = OpenAIR_env, inherits = FALSE)) {
    saved <- get(current, envir = OpenAIR_env)
    on.exit(assign(current, saved, envir = OpenAIR_env), add = TRUE)
  }
  drop_chatlog(current)
  on.exit(drop_chatlog(current), add = TRUE, after = FALSE)
  local_mock_completion("infix reply")
  expect_equal("Hi" %c% "message", "infix reply")
})

test_that("chat() prints replies verbatim, never as cli/glue markup (SEC-3)", {
  id <- "test-chat-verbatim"
  on.exit(drop_chatlog(id), add = TRUE)
  local_mock_completion("Your pid is {Sys.getpid()} and {.emph x} {{double}}.")
  shown <- paste(cli::cli_fmt(chat("Hi", chatlog_id = id)), collapse = "\n")
  expect_match(shown, "{Sys.getpid()}", fixed = TRUE)
  expect_false(grepl(as.character(Sys.getpid()), shown, fixed = TRUE))
  expect_match(shown, "{.emph x} {{double}}.", fixed = TRUE)
})

test_that("chat() prints replies with glue-like braces without error (SEC-3)", {
  id <- "test-chat-braces"
  on.exit(drop_chatlog(id), add = TRUE)
  local_mock_completion(paste0("Use {col} inside glue.\n\n",
    "```r\nglue::glue('{col}')\n```"))
  expect_no_error(shown <- cli::cli_fmt(chat("Hi", chatlog_id = id)))
  shown <- paste(shown, collapse = "\n")
  expect_match(shown, "Use {col} inside glue.", fixed = TRUE)
  expect_match(shown, "glue::glue('{col}')", fixed = TRUE)
})
