test_that("Regenerate function works (live)", {
  skip_if_no_live_api()
  id <- "test-regen-live"
  on.exit(drop_chatlog(id), add = TRUE)
  chat("Tell me a joke.", chatlog_id = id)
  message1 <- regenerate(chatlog_id = id, output = "message")
  expect_type(message1, "character")
  expect_true(nzchar(message1))
  expect_equal(get_chatlog(id)@messages$content[3], message1)
  response_object <- regenerate(chatlog_id = id, output = "response_object")
  expect_type(response_object, "list")
  expect_true(all(c("id", "object", "created", "model", "usage", "choices") %in%
    names(response_object)))
  log <- get_chatlog(id)@messages
  expect_equal(log$role, c("system", "user", "assistant"))
  expect_equal(log$content[3], messages_content(response_object))
})

# CORE-2: regenerate() is transactional ---------------------------------------

seed_chatlog <- function(id, roles, contents) {
  cl <- methods::new("chatlog",
    messages = data.frame(role = roles, content = contents),
    chatlog_id = id)
  assign(id, cl, envir = OpenAIR_env)
  cl
}

test_that("regenerate() replaces the last reply on success", {
  id <- "test-regen-ok"
  on.exit(drop_chatlog(id), add = TRUE)
  seed_chatlog(id, c("system", "user", "assistant"),
    c("You are helpful.", "q", "good answer"))
  rec <- local_mock_completion("better answer")

  out <- regenerate(chatlog_id = id, output = "message")
  expect_equal(out, "better answer")
  # the old reply is not sent
  expect_equal(rec$msgs$content, c("You are helpful.", "q"))
  log <- get_chatlog(id)@messages
  expect_equal(log$role, c("system", "user", "assistant"))
  expect_equal(log$content, c("You are helpful.", "q", "better answer"))
})

test_that("a failed regenerate() leaves the stored log exactly as before", {
  id <- "test-regen-fail"
  on.exit(drop_chatlog(id), add = TRUE)
  seed_chatlog(id, c("system", "user", "assistant"),
    c("You are helpful.", "q", "good answer"))
  before <- get_chatlog(id)
  # force msgs as the real chat_completion() does (see test-chat.R)
  testthat::local_mocked_bindings(chat_completion = function(msgs, ...) {
    force(msgs)
    openair_abort("Could not resolve host", class = "openair_network_error")
  })
  for (i in 1:3) {
    expect_error(regenerate(chatlog_id = id), class = "openair_network_error")
  }
  expect_identical(get_chatlog(id), before)
})

test_that("regenerate() stops when the last message is not a reply", {
  id <- "test-regen-user-last"
  on.exit(drop_chatlog(id), add = TRUE)
  seed_chatlog(id, c("system", "user"), c("You are helpful.", "q"))
  before <- get_chatlog(id)
  local_no_completion()
  expect_error(regenerate(chatlog_id = id), "not an assistant reply")
  expect_identical(get_chatlog(id), before)

  seed_chatlog(id, "system", "You are helpful.")
  expect_error(regenerate(chatlog_id = id), "not an assistant reply")
})

test_that("regenerate() stops without a chatlog", {
  local_no_completion()
  expect_error(regenerate(chatlog_id = "test-regen-none"), "No chatlog found")
  # an id naming a base object is not a chatlog either
  expect_error(regenerate(chatlog_id = "c"), "No chatlog found")
})

test_that("regenerate() with n > 1 stops before any request", {
  id <- "test-regen-n"
  on.exit(drop_chatlog(id), add = TRUE)
  seed_chatlog(id, c("system", "user", "assistant"), c("s", "q", "a"))
  before <- get_chatlog(id)
  local_no_completion()
  expect_error(regenerate(chatlog_id = id, n = 3),
    "regenerate() supports n = 1", fixed = TRUE)
  expect_identical(get_chatlog(id), before)
})

test_that("regenerate() renders the reply like chat() and returns NULL (CORE-15)", {
  id <- "test-regen-console"
  on.exit(drop_chatlog(id), add = TRUE)
  seed_chatlog(id, c("system", "user", "assistant"), c("s", "q", "a"))
  local_mock_completion("New {answer}.\n\n```r\nx <- 1\n```")
  shown <- cli::cli_fmt(out <- withVisible(regenerate(chatlog_id = id)))
  expect_null(out$value)
  expect_false(out$visible)
  shown <- paste(shown, collapse = "\n")
  # verbatim text, and the code block without its fences
  expect_match(shown, "New {answer}.", fixed = TRUE)
  expect_match(shown, "x <- 1", fixed = TRUE)
  expect_false(grepl("```", shown, fixed = TRUE))
})

test_that("regenerate() checks the output mode with match.arg (CORE-14)", {
  local_no_completion()
  err <- expect_error(regenerate("test-regen-none", output = "x"))
  expect_match(conditionMessage(err),
    "'arg' should be one of .*message_to_console.*message.*response_object")
})

test_that("regenerate() with NULL output prints to the console (CORE-14)", {
  id <- "test-regen-null-output"
  on.exit(drop_chatlog(id), add = TRUE)
  seed_chatlog(id, c("system", "user", "assistant"), c("s", "q", "a"))
  local_mock_completion("Fresh reply.")
  shown <- cli::cli_fmt(out <- withVisible(regenerate(id, output = NULL)))
  expect_null(out$value)
  expect_false(out$visible)
  expect_match(paste(shown, collapse = "\n"), "Fresh reply.", fixed = TRUE)
})
