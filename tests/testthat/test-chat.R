test_that("High-level chat conversation works (live)", {
  skip_if_no_live_api()
  id <- "test-chat-live"
  on.exit(drop_chatlog(id), add = TRUE)
  first <- chat("In one sentence, what is R?", chatlog_id = id,
    output = "message")
  expect_type(first, "character")
  expect_true(nzchar(first))
  second <- chat("Now say it in five words.", chatlog_id = id,
    output = "message")
  expect_true(nzchar(second))
  log <- get_chatlog(id)@messages
  expect_equal(log$role, c("system", "user", "assistant", "user", "assistant"))
  expect_equal(log$content[c(3, 5)], c(first, second))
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
    "should be one of")
})

test_that("%c% chats on the current chat", {
  local_current_chat()
  rec <- local_mock_completion("infix reply")
  expect_equal("Hi" %c% "message", "infix reply")
  expect_equal(rec$msgs$role, c("system", "user"))
  expect_equal(get_chatlog()@messages$content[2:3], c("Hi", "infix reply"))
})

test_that("local_current_chat() isolates and restores the current chat (TEST-7)", {
  # the outer call keeps this test's own left-over chat from leaking out
  current <- local_current_chat()
  left_over <- methods::new("chatlog",
    messages = data.frame(role = c("system", "user"),
      content = c("s", "left over")),
    chatlog_id = current)
  assign(current, left_over, envir = OpenAIR_env)

  isolated <- function() {
    local_current_chat()
    rec <- local_mock_completion("fresh")
    "Hi" %c% "message"
    rec$msgs$content
  }
  sent <- isolated()
  expect_false("left over" %in% sent)
  expect_identical(get(current, envir = OpenAIR_env), left_over)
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

test_that("chat() never mistakes a base object for a chatlog", {
  # ids are looked up in OpenAIR_env only: "mean" starts a new log
  on.exit(drop_chatlog("mean"), add = TRUE)
  drop_chatlog("mean")
  rec <- local_mock_completion("fresh")
  expect_equal(chat("hi", chatlog_id = "mean", output = "message"), "fresh")
  expect_equal(rec$msgs$role, c("system", "user"))
  expect_true(is_chatlog(get_chatlog("mean")))
  expect_equal(get_chatlog("mean")@messages$content[3], "fresh")
})

# CORE-3: a failed request leaves the stored log unchanged --------------------

test_that("chat() leaves the stored log unchanged when the request fails", {
  id <- "test-chat-fail"
  on.exit(drop_chatlog(id), add = TRUE)
  local_mock_completion("first reply")
  chat("Hi", chatlog_id = id, output = "message")
  before <- get_chatlog(id)

  # force msgs as the real chat_completion() does: under magrittr's lazy
  # evaluation an unforced argument would hide a log changed before the call
  testthat::local_mocked_bindings(chat_completion = function(msgs, ...) {
    force(msgs)
    openair_abort("OpenAI API error 500: boom", class = "openair_api_error")
  })
  expect_error(chat("Again", chatlog_id = id, output = "message"),
    class = "openair_api_error")
  expect_error(chat("And again", chatlog_id = id, output = "message"),
    class = "openair_api_error")
  expect_identical(get_chatlog(id), before)
})

test_that("chat() does not create a log when the first request fails", {
  id <- "test-chat-fail-new"
  drop_chatlog(id)
  on.exit(drop_chatlog(id), add = TRUE)
  testthat::local_mocked_bindings(chat_completion = function(msgs, ...) {
    force(msgs)
    openair_abort("Could not resolve host", class = "openair_network_error")
  })
  expect_error(chat("Hi", chatlog_id = id), class = "openair_network_error")
  expect_false(exists(id, envir = OpenAIR_env, inherits = FALSE))
})

test_that("chat() over the real chat_completion() keeps the log on HTTP 400", {
  id <- "test-chat-http-fail"
  on.exit(drop_chatlog(id), add = TRUE)
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)

  local_mock_http()
  chat("hello", chatlog_id = id, output = "message")
  before <- get_chatlog(id)

  local_mock_http(status = 400L, json = paste0('{"error":{"message":',
    '"maximum context length is 4097 tokens","type":"invalid_request_error",',
    '"code":"context_length_exceeded"}}'))
  expect_error(chat("hello again", chatlog_id = id),
    "OpenAI API error 400 \\(context_length_exceeded\\)",
    class = "openair_api_error")
  expect_identical(get_chatlog(id), before)
})

test_that("chat() commits nothing for a response without a message", {
  id <- "test-chat-invalid"
  on.exit(drop_chatlog(id), add = TRUE)
  local_mock_completion("ok")
  chat("Hi", chatlog_id = id, output = "message")
  before <- get_chatlog(id)
  testthat::local_mocked_bindings(chat_completion = function(...) {
    list(id = "x", choices = list())
  })
  expect_error(chat("Again", chatlog_id = id),
    class = "openair_invalid_response")
  expect_identical(get_chatlog(id), before)
})

# CORE-4: only role and content are stored and replayed ------------------------

extra_fields_json <- paste0('{"id":"x","object":"chat.completion",',
  '"created":1,"model":"m","choices":[{"index":0,"message":{',
  '"role":"assistant","content":"answer","refusal":null,"annotations":[],',
  '"reasoning_content":"thinking..."},"finish_reason":"stop"}],',
  '"usage":{"prompt_tokens":1,"completion_tokens":1,"total_tokens":2}}')

function_call_json <- paste0('{"id":"x","object":"chat.completion",',
  '"created":1,"model":"m","choices":[{"index":0,"message":{',
  '"role":"assistant","content":null,"function_call":{"name":"f",',
  '"arguments":"{}"}},"finish_reason":"function_call"}],',
  '"usage":{"prompt_tokens":1,"completion_tokens":1,"total_tokens":2}}')

test_that("chat() stores role and content only and never replays extras", {
  id <- "test-chat-extras"
  on.exit(drop_chatlog(id), add = TRUE)
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)

  local_mock_http(json = extra_fields_json)
  expect_equal(chat("hello", chatlog_id = id, output = "message"), "answer")
  log <- get_chatlog(id)@messages
  expect_named(log, c("role", "content"))
  expect_type(log$content, "character")

  rec <- local_mock_http()
  chat("again", chatlog_id = id, output = "message")
  sent <- sent_payload(rec)$messages
  expect_length(sent, 4)
  for (m in sent) expect_named(m, c("role", "content"))
  expect_false(grepl("reasoning_content|annotations|refusal", rec$body))
})

test_that("a reply without content warns, is stored as \"\" and renders", {
  id <- "test-chat-null-content"
  on.exit(drop_chatlog(id), add = TRUE)
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_http(json = function_call_json)

  expect_warning(shown <- cli::cli_fmt(chat("hi", chatlog_id = id)),
    "no text content \\(finish_reason \"function_call\"\\)")
  # the empty reply renders as blank output, not "NA" or an error
  expect_type(shown, "character")
  expect_true(length(shown) > 0)
  expect_true(all(trimws(shown) == ""))
  log <- get_chatlog(id)@messages
  expect_named(log, c("role", "content"))
  expect_equal(log$role, c("system", "user", "assistant"))
  expect_equal(log$content[3], "")

  expect_warning(out <- chat("hi", chatlog_id = id, output = "message"),
    "stored in the chatlog as an empty message")
  expect_identical(out, "")
})

test_that("a refusal is named in the warning", {
  id <- "test-chat-refusal"
  on.exit(drop_chatlog(id), add = TRUE)
  testthat::local_mocked_bindings(chat_completion = function(...) {
    resp <- fake_response("x")
    resp$choices$message$content <- NA
    resp$choices$message$refusal <- "I can't help with that."
    resp
  })
  expect_warning(chat("hi", chatlog_id = id, output = "message"),
    "The model refused: I can't help with that.")
  expect_equal(get_chatlog(id)@messages$content[3], "")
})

test_that("add_to_chatlog() keeps role and content only", {
  id <- "test-add-columns"
  on.exit(drop_chatlog(id), add = TRUE)
  start_chat(chatlog_id = id)
  add_to_chatlog(data.frame(role = "assistant", content = "a",
    refusal = NA, annotations = I(list(list()))), id)
  log <- get_chatlog(id)@messages
  expect_named(log, c("role", "content"))
  expect_equal(log$content, c("You are a helpful assistant.", "a"))
})

# CORE-6: one reply per turn --------------------------------------------------

test_that("chat() with n > 1 stops before any request", {
  id <- "test-chat-n"
  on.exit(drop_chatlog(id), add = TRUE)
  local_mock_completion("ok")
  chat("Hi", chatlog_id = id, output = "message")
  before <- get_chatlog(id)
  local_no_completion()
  expect_error(chat("Again", chatlog_id = id, n = 2),
    "chat() supports n = 1; use chat_completion() for several completions",
    fixed = TRUE)
  expect_identical(get_chatlog(id), before)
})

test_that("chat() with n = 1 is sent as usual", {
  id <- "test-chat-n1"
  on.exit(drop_chatlog(id), add = TRUE)
  rec <- local_mock_completion("one")
  expect_equal(chat("Hi", chatlog_id = id, output = "message", n = 1), "one")
  expect_equal(rec$calls[[1]]$args$n, 1)
})

test_that("chat() stores one reply even if the API sends several", {
  id <- "test-chat-n-server"
  on.exit(drop_chatlog(id), add = TRUE)
  testthat::local_mocked_bindings(chat_completion = function(...) {
    fake_response(c("A", "B"), n = 2)
  })
  expect_equal(chat("Hi", chatlog_id = id, output = "message"), "A")
  expect_equal(get_chatlog(id)@messages$role, c("system", "user",
    "assistant"))
})

test_that("chat() checks the output mode with match.arg (CORE-14)", {
  local_no_completion()
  err <- expect_error(chat("Hi", chatlog_id = "test-chat-bad", output = "x"))
  expect_match(conditionMessage(err),
    "'arg' should be one of .*message_to_console.*message.*response_object")
})

test_that("%c% with NULL output prints to the console (CORE-16)", {
  local_current_chat()
  local_mock_completion("infix console")
  shown <- cli::cli_fmt(out <- "Hi" %c% NULL)
  expect_null(out)
  expect_true(any(grepl("infix console", shown, fixed = TRUE)))
})

test_that("chat() stores a tool-call reply as \"\" and names the tool (MOD-1)", {
  id <- "test-chat-tool-call"
  on.exit(drop_chatlog(id), add = TRUE)
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_http(json = paste0('{"id":"x","object":"chat.completion",',
    '"created":1,"model":"m","choices":[{"index":0,"message":{',
    '"role":"assistant","content":null,"tool_calls":[{"id":"call_1",',
    '"type":"function","function":{"name":"get_weather",',
    '"arguments":"{}"}}]},"finish_reason":"tool_calls"}]}'))
  expect_warning(out <- chat("weather?", chatlog_id = id, output = "message",
    tools = list(list(type = "function",
      `function` = list(name = "get_weather")))),
    "tool calls \\(get_weather\\)")
  expect_identical(out, "")
  log <- get_chatlog(id)@messages
  expect_named(log, c("role", "content"))
  expect_equal(log$content[3], "")
})
