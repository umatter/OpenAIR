# Opt-in live tests of chat_completion() against the OpenAI API (MOD-1,
# MOD-4, HELP-9). Each test skips unless OPENAI_API_KEY is set and
# OPENAI_LIVE_TESTS=true; the calls are billed, so the prompts are short and
# the replies bounded. They assert structure, never wording, and never run
# model output. Facts checked against a live probe of 2026-12-04 (default
# model gpt-5.4-mini).

# The tests that depend on OpenAI's own answers (status codes, what the
# default model accepts or rejects) skip for another OPENAI_BASE_URL.
skip_if_not_openai <- function() {
  base <- trimws(Sys.getenv("OPENAI_BASE_URL"))
  testthat::skip_if(nzchar(base) && !grepl("^https://api\\.openai\\.com",
    base), "OPENAI_BASE_URL is not api.openai.com")
}

# The tests of what the default model accepts or rejects skip when
# OPENAI_MODEL names another model.
skip_if_not_default_model <- function() {
  skip_if_not_openai()
  model <- trimws(Sys.getenv("OPENAI_MODEL"))
  testthat::skip_if(nzchar(model) && !identical(model, "gpt-5.4-mini"),
    "OPENAI_MODEL names another model than the default gpt-5.4-mini")
}

live_weather <- list(type = "function", `function` = list(
  name = "get_weather",
  description = "Get the current weather for a city",
  parameters = list(type = "object",
    properties = list(city = list(type = "string")),
    required = list("city"), additionalProperties = FALSE)))

test_that("the default model answers (live)", {
  skip_if_no_live_api()
  resp <- chat_completion("Reply with the word OK.",
    max_completion_tokens = 200)
  expect_true(startsWith(model(resp), default_model()))
  expect_type(messages_content(resp), "character")
  expect_true(nzchar(messages_content(resp)))
  expect_equal(object(resp), "chat.completion")
})

test_that("max_completion_tokens, reasoning_effort and seed are accepted (live)", {
  skip_if_no_live_api()
  # reasoning_effort is for reasoning models only
  skip_if_not_default_model()
  resp <- chat_completion("Reply with the word OK.",
    max_completion_tokens = 200, reasoning_effort = "low", seed = 42)
  expect_equal(resp$choices$finish_reason[1], "stop")
  expect_true(nzchar(messages_content(resp)))
})

test_that("response_format json_object returns JSON (live)", {
  skip_if_no_live_api()
  resp <- chat_completion(
    "Return a JSON object with the keys a = 1 and b = \"x\". JSON only.",
    response_format = "json_object", max_completion_tokens = 200)
  expect_true(is_json(messages_content(resp)))
})

test_that("response_format with a JSON schema returns its keys (live)", {
  skip_if_no_live_api()
  person <- list(name = "person", strict = TRUE, schema = list(
    type = "object",
    properties = list(name = list(type = "string"),
      age = list(type = "integer")),
    required = list("name", "age"), additionalProperties = FALSE))
  resp <- chat_completion("Make up a person.", response_format = person,
    max_completion_tokens = 200)
  out <- jsonlite::fromJSON(messages_content(resp))
  expect_true(all(c("name", "age") %in% names(out)))
})

test_that("a required tool call is returned by tool_calls() (live)", {
  skip_if_no_live_api()
  resp <- chat_completion("What's the weather in Bern?",
    tools = live_weather, tool_choice = "required",
    max_completion_tokens = 200)
  expect_equal(resp$choices$finish_reason[1], "tool_calls")
  calls <- tool_calls(resp)
  expect_gte(nrow(calls), 1)
  expect_equal(calls$name[1], "get_weather")
  expect_true(all(vapply(calls$arguments, is_json, logical(1))))
  expect_true("city" %in% names(jsonlite::fromJSON(calls$arguments[1])))
})

test_that("a tool result sent back as a data.frame is answered (live)", {
  skip_if_no_live_api()
  question <- "What's the weather in Bern?"
  r1 <- chat_completion(question, tools = live_weather,
    tool_choice = "required", max_completion_tokens = 200)
  calls <- tool_calls(r1)
  expect_gte(nrow(calls), 1)
  # the follow-up as documented in ?tool_calls; one tool row per call
  n <- nrow(calls)
  msgs <- data.frame(
    role = c("user", "assistant", rep("tool", n)),
    content = c(question, NA, rep('{"temp_c": 4, "sky": "cloudy"}', n))
  )
  msgs$tool_calls <- c(list(NULL, r1$choices$message$tool_calls[[1]]),
    rep(list(NULL), n))
  msgs$tool_call_id <- c(NA, NA, calls$id)
  r2 <- chat_completion(msgs, tools = live_weather,
    max_completion_tokens = 300)
  expect_equal(r2$choices$finish_reason[1], "stop")
  expect_type(messages_content(r2), "character")
  expect_true(nzchar(messages_content(r2)))
})

test_that("a tiny max_completion_tokens truncates the reply (live)", {
  skip_if_no_live_api()
  resp <- chat_completion("Write a 300-word essay on the R language.",
    max_completion_tokens = 20)
  expect_equal(resp$choices$finish_reason[1], "length")
  expect_error(check_finish_reason(resp, action = "error"),
    class = "openair_incomplete_response")
})

test_that("an unknown model is a 404 openair_api_error (live)", {
  skip_if_no_live_api()
  skip_if_not_openai()
  err <- tryCatch(chat_completion("Hi", model = "no-such-model-openair-test"),
    error = identity)
  expect_s3_class(err, "openair_api_error")
  expect_equal(err$status, 404L)
})

test_that("an invalid key is a 401 openair_api_error (live)", {
  skip_if_no_live_api()
  skip_if_not_openai()
  old <- set_env(OPENAI_API_KEY = "sk-invalid-openair-test-key")
  on.exit(restore_env(old), add = TRUE)
  err <- tryCatch(chat_completion("Hi"), error = identity)
  expect_s3_class(err, "openair_api_error")
  expect_equal(err$status, 401L)
})

test_that("the default model rejects max_tokens with a 400 (live)", {
  skip_if_no_live_api()
  skip_if_not_default_model()
  # max_tokens is sent unchanged (not translated); GPT-5 models refuse it
  err <- tryCatch(chat_completion("Hi", max_tokens = 50), error = identity)
  expect_s3_class(err, "openair_api_error")
  expect_equal(err$status, 400L)
})
