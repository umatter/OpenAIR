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
  had_current <- exists(".__CURRENTCHAT__", envir = OpenAIR_env)
  skip_if(had_current, "a current chat exists")
  on.exit(drop_chatlog(".__CURRENTCHAT__"), add = TRUE)
  local_mock_completion("infix reply")
  expect_equal("Hi" %c% "message", "infix reply")
})
