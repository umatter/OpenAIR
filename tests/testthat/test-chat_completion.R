test_that("Basic chat completion works (live)", {
  skip_if_no_live_api()
  msgs_df <- data.frame(role = c("system", "user", "assistant", "user"),
    content = c("You are a helpful assistant",
      "Who won the world series in 2020?",
      "The Los Angeles Dodgers won the World Series in 2020.",
      "Where was it played?"))
  resp <- chat_completion(msgs_df)
  expect_type(resp %>% id(), "character")
  expect_s3_class(resp %>% messages(), "data.frame")
  expect_type(resp %>% model(), "character")
  expect_s3_class(resp %>% usage(), "data.frame")
  expect_s3_class(resp %>% created(), "POSIXct")
  expect_equal(resp %>% object(), "chat.completion")
})

test_that("chat_completion builds the payload and request it sends", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1/", OPENAI_MODEL = "gpt-mock")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()

  msgs <- data.frame(role = c("system", "user"),
    content = c("You are helpful.", "Hi there"))
  resp <- chat_completion(msgs, temperature = 0.2, max_tokens = 7)

  expect_equal(rec$url, "http://127.0.0.1:9/v1/chat/completions")
  expect_equal(rec$verb, "POST")
  payload <- sent_payload(rec)
  expect_equal(payload$model, "gpt-mock")
  expect_equal(payload$messages[[2]], list(role = "user", content = "Hi there"))
  expect_equal(payload$temperature, 0.2)
  expect_equal(payload$max_tokens, 7)
  expect_false(any(c("n", "stop", "top_p", "user", "functions") %in%
    names(payload)))
  headers <- unlist(lapply(rec$dots, function(x) x$headers))
  expect_equal(unname(headers[["Authorization"]]), "Bearer sk-test-not-real")

  expect_equal(messages_content(resp), "Hello!")
  expect_equal(usage(resp)$total_tokens, 15)
})

test_that("chat_completion sends a chatlog's messages", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  on.exit(drop_chatlog("test-cc-chatlog"), add = TRUE)
  rec <- local_mock_retry()

  cl <- start_chat(chatlog_id = "test-cc-chatlog")
  chat_completion(cl, model = "gpt-explicit")
  payload <- sent_payload(rec)
  expect_equal(payload$model, "gpt-explicit")
  expect_equal(payload$messages[[1]]$role, "system")
})

test_that("chat_completion errors without an API key, before any request", {
  old <- set_env(OPENAI_API_KEY = "", OPENAI_BASE_URL = "")
  on.exit(restore_env(old), add = TRUE)
  testthat::local_mocked_bindings(RETRY = function(...) stop("RETRY CALLED"),
    .package = "httr")
  err <- expect_error(chat_completion(data.frame(role = "user", content = "x")),
    "API key is missing", class = "openair_missing_key")
  expect_s3_class(err, "openair_error")
  # the message names what exists: OPENAI_API_KEY, ~/.Renviron and
  # openai_api_key(), not a non-existent `api_key` argument (SEC-5)
  expect_match(conditionMessage(err), "OPENAI_API_KEY", fixed = TRUE)
  expect_match(conditionMessage(err), "~/.Renviron", fixed = TRUE)
  expect_match(conditionMessage(err), "openai_api_key()", fixed = TRUE)
  expect_false(grepl("argument", conditionMessage(err)))
})

# CORE-1: errors are classed conditions, never a NULL return -------------------

one_msg <- function() data.frame(role = "user", content = "x")

test_that("an HTTP error raises openair_api_error with the body's fields", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_retry(status = 401L, json = paste0('{"error":{"message":',
    '"Incorrect API key provided: sk-test.","type":"invalid_request_error",',
    '"param":null,"code":"invalid_api_key"}}'))

  err <- tryCatch(chat_completion(one_msg()), error = function(e) e)
  expect_s3_class(err, c("openair_api_error", "openair_error", "error",
    "condition"), exact = TRUE)
  expect_identical(err$status, 401L)
  expect_equal(err$type, "invalid_request_error")
  expect_equal(err$code, "invalid_api_key")
  expect_equal(err$api_message, "Incorrect API key provided: sk-test.")
  expect_equal(conditionMessage(err), paste0("OpenAI API error 401 ",
    "(invalid_api_key): Incorrect API key provided: sk-test."))
})

test_that("an API error without a code names its type", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_retry(status = 400L, json = paste0('{"error":{"message":',
    '"This model maximum context length is 4097 tokens",',
    '"type":"invalid_request_error","code":null}}'))
  err <- tryCatch(chat_completion(one_msg()), openair_api_error = function(e) e)
  expect_identical(err$status, 400L)
  expect_true(is.na(err$code))
  expect_match(conditionMessage(err), paste0("^OpenAI API error 400 ",
    "\\(invalid_request_error\\): This model maximum context length"))
})

test_that("an HTTP error without a JSON body gives the reason phrase", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_retry(status = 502L, json = "<html>Bad gateway</html>")
  err <- tryCatch(chat_completion(one_msg()), openair_api_error = function(e) e)
  expect_identical(err$status, 502L)
  expect_true(is.na(err$type))
  expect_true(is.na(err$code))
  expect_equal(err$api_message, "Bad Gateway")
  expect_equal(conditionMessage(err), "OpenAI API error 502: Bad Gateway")
})

test_that("a status httr does not know still gives openair_api_error", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  # Cloudflare's 520 with an HTML page
  local_mock_retry(status = 520L, json = "<html>cloudflare</html>")
  err <- tryCatch(chat_completion(one_msg()), error = function(e) e)
  expect_s3_class(err, "openair_api_error")
  expect_identical(err$status, 520L)
  expect_equal(err$api_message, "HTTP 520")
  expect_equal(conditionMessage(err), "OpenAI API error 520: HTTP 520")

  # 529 (overloaded) with a JSON error object without a message
  local_mock_retry(status = 529L, json = '{"error":{"type":"overloaded_error"}}')
  err <- tryCatch(chat_completion(one_msg()), error = function(e) e)
  expect_s3_class(err, "openair_api_error")
  expect_identical(err$status, 529L)
  expect_equal(err$type, "overloaded_error")
  expect_equal(conditionMessage(err),
    "OpenAI API error 529 (overloaded_error): HTTP 529")
})

test_that("a 200 response holding an error object is an openair_api_error", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_retry(status = 200L,
    json = '{"error":{"message":"upstream","code":502}}')
  err <- tryCatch(chat_completion(one_msg()), error = function(e) e)
  expect_s3_class(err, c("openair_api_error", "openair_error", "error",
    "condition"), exact = TRUE)
  expect_identical(err$status, 200L)
  expect_equal(err$code, "502")
  expect_equal(err$api_message, "upstream")

  # the helpers see the same classed error, not a usage() failure
  expect_error(suppressMessages(python_to_r("x = 1")), "upstream",
    class = "openair_api_error")
})

test_that("a 2xx body that is not JSON is an openair_invalid_response", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_retry(status = 200L, json = "<html>ok</html>")
  err <- tryCatch(chat_completion(one_msg()), error = function(e) e)
  expect_s3_class(err, c("openair_invalid_response", "openair_error",
    "error", "condition"), exact = TRUE)
  expect_match(conditionMessage(err),
    "^The API response \\(HTTP 200\\) is not valid JSON: ")
  expect_equal(err$body, "<html>ok</html>")
})

test_that("an error sent as a bare string is the api_message", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_retry(status = 429L, json = '{"error":"Rate limit reached"}')
  err <- tryCatch(chat_completion(one_msg()), openair_api_error = function(e) e)
  expect_identical(err$status, 429L)
  expect_equal(err$api_message, "Rate limit reached")
})

test_that("a transport failure raises openair_network_error", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_retry(error = "Could not resolve host: api.example.invalid")
  err <- tryCatch(chat_completion(one_msg()), error = function(e) e)
  expect_s3_class(err, c("openair_network_error", "openair_error", "error",
    "condition"), exact = TRUE)
  expect_equal(conditionMessage(err),
    "Could not resolve host: api.example.invalid")
  expect_s3_class(err$parent, "error")
})

test_that("a timeout raises openair_network_error with curl's message", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_retry(error = "Timeout was reached: [x] Operation timed out")
  expect_error(chat_completion(one_msg()), "Timeout was reached",
    class = "openair_network_error")
})

test_that("a successful call returns the parsed response, never NULL", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_retry()
  resp <- withVisible(chat_completion(one_msg()))
  expect_true(resp$visible)
  expect_type(resp$value, "list")
  expect_equal(messages_content(resp$value), "Hello!")
})

# MOD-2: timeout and retry ----------------------------------------------------

test_that("the request goes through httr::RETRY with timeout and backoff", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  # the package defaults, whatever the developer's .Rprofile sets
  old_opts <- options(TheOpenAIR.max_tries = NULL, TheOpenAIR.timeout = NULL)
  on.exit(options(old_opts), add = TRUE)
  rec <- local_mock_retry()
  chat_completion(one_msg())
  expect_equal(rec$verb, "POST")
  expect_equal(rec$times, 3)
  expect_equal(rec$pause_base, 1)
  expect_equal(rec$pause_cap, 30)
  expect_equal(rec$terminate_on, c(400, 401, 403, 404, 422))
  # 429 and 5xx are retried
  expect_false(any(c(429, 500, 502, 503, 504) %in% rec$terminate_on))
  timeouts <- Filter(function(x) inherits(x, "request") &&
    !is.null(x$options$timeout_ms), rec$dots)
  expect_length(timeouts, 1)
  expect_equal(timeouts[[1]]$options$timeout_ms, 120 * 1000)
})

test_that("TheOpenAIR.max_tries and TheOpenAIR.timeout are honoured", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  old_opts <- options(TheOpenAIR.max_tries = 5, TheOpenAIR.timeout = 7)
  on.exit(options(old_opts), add = TRUE)
  rec <- local_mock_retry()
  chat_completion(one_msg())
  expect_equal(rec$times, 5)
  timeouts <- Filter(function(x) inherits(x, "request") &&
    !is.null(x$options$timeout_ms), rec$dots)
  expect_equal(timeouts[[1]]$options$timeout_ms, 7000)
})

test_that("a bad retry option stops before the request, not as a network error", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  old_opts <- options(TheOpenAIR.max_tries = NULL, TheOpenAIR.timeout = NULL)
  on.exit(options(old_opts), add = TRUE)
  rec <- local_mock_retry()

  for (bad in list("3", 0, -1, 2.5, NA_real_, c(1, 2))) {
    options(TheOpenAIR.max_tries = bad)
    err <- tryCatch(chat_completion(one_msg()), error = function(e) e)
    expect_false(inherits(err, "openair_network_error"))
    expect_match(conditionMessage(err),
      "Option `TheOpenAIR.max_tries` must be a single positive whole number")
  }
  options(TheOpenAIR.max_tries = NULL)
  for (bad in list("120", 0, Inf, NA_real_)) {
    options(TheOpenAIR.timeout = bad)
    expect_error(chat_completion(one_msg()),
      "Option `TheOpenAIR.timeout` must be a single positive number")
  }
  expect_equal(rec$calls, 0L)

  # a fractional timeout is fine
  options(TheOpenAIR.timeout = 0.5)
  chat_completion(one_msg())
  expect_equal(rec$calls, 1L)
})

# CORE-5, MOD-3: arguments ----------------------------------------------------

test_that("logit_bias is sent as a JSON object keyed by token id", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  chat_completion(one_msg(), logit_bias = c("50256" = -100, "1234" = 5.5))
  expect_match(rec$body, '"logit_bias":{"50256":-100,"1234":5.5}',
    fixed = TRUE)
  expect_equal(sent_payload(rec)$logit_bias,
    list(`50256` = -100, `1234` = 5.5))

  chat_completion(one_msg(), logit_bias = list(`42` = 1))
  expect_equal(sent_payload(rec)$logit_bias, list(`42` = 1))
})

test_that("logit_bias must be numeric and named by token ids", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  expect_error(chat_completion(one_msg(), logit_bias = c(-100)),
    "named by token ids")
  expect_error(chat_completion(one_msg(), logit_bias = c(hello = -100)),
    "named by token ids")
  expect_error(chat_completion(one_msg(), logit_bias = c("1" = "a")),
    "named by token ids")
  # one number per id: a vector element would make unlist() invent ids
  expect_error(chat_completion(one_msg(),
    logit_bias = list("50256" = c(1, 2))), "one number per id")
  expect_error(chat_completion(one_msg(), logit_bias = list("1" = "a")),
    "named by token ids")
  expect_error(chat_completion(one_msg(), logit_bias = c("1" = NA_real_)),
    "no NA")
  expect_error(chat_completion(one_msg(), logit_bias = list("1" = NA_real_)),
    "no NA")
  expect_equal(rec$calls, 0L)
})

test_that("stream = TRUE stops before any request", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  expect_error(chat_completion(one_msg(), stream = TRUE),
    "Streaming is not supported yet")
  expect_equal(rec$calls, 0L)
})

test_that("best_of gives a deprecation warning and is not sent", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  expect_warning(chat_completion(one_msg(), best_of = 2, n = 2),
    "`best_of` is deprecated and ignored", class = "deprecatedWarning")
  payload <- sent_payload(rec)
  expect_false("best_of" %in% names(payload))
  expect_equal(payload$n, 2)
})

test_that("every supported argument is sent", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  chat_completion(one_msg(), model = "m", temperature = 0.5, max_tokens = 9,
    n = 1, stop = c("a", "b"), presence_penalty = 0.1,
    frequency_penalty = 0.2, logit_bias = c("7" = 1), stream = FALSE,
    top_p = 0.9, user = "u-1")
  payload <- sent_payload(rec)
  expect_setequal(names(payload), c("model", "messages", "temperature",
    "max_tokens", "n", "stop", "presence_penalty", "frequency_penalty",
    "logit_bias", "top_p", "user"))
  expect_equal(payload$stop, list("a", "b"))
  expect_equal(payload$user, "u-1")
})

test_that("numeric parameters are sent at full precision (CORE-11)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  chat_completion(one_msg(), temperature = 0.123456, top_p = 0.99999,
    presence_penalty = 1e-7, logit_bias = c("7" = 0.123456))
  expect_match(rec$body, "\"temperature\":0.123456", fixed = TRUE)
  payload <- sent_payload(rec)
  expect_equal(payload$temperature, 0.123456)
  expect_equal(payload$top_p, 0.99999)
  expect_equal(payload$presence_penalty, 1e-7)
  expect_equal(payload$logit_bias[["7"]], 0.123456)
})

test_that("chat_completion() checks msgs before any request (CORE-12)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  testthat::local_mocked_bindings(RETRY = function(...) stop("RETRY CALLED"),
    .package = "httr")
  bad <- list(
    list(role = "user", content = "x"),
    data.frame(user = "x"),
    data.frame(role = character(0), content = character(0)),
    data.frame(role = NA_character_, content = "x"),
    data.frame(role = "user", content = NA),
    data.frame(role = c("system", "user"), content = c("s", NA)),
    data.frame(role = "assistant", content = NA_character_),
    c("a", "b"),
    NA_character_,
    42
  )
  for (msgs in bad) {
    expect_error(chat_completion(msgs), "`msgs` must be", fixed = TRUE)
  }
})

test_that("NA content is sent only on an assistant call turn (CORE-12)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  # an assistant row of a log with a function_call or tool_calls column may
  # have no content (the API allows it there)
  msgs <- data.frame(role = c("user", "assistant"), content = c("q", NA),
    function_call = c(NA, "f"))
  chat_completion(msgs)
  expect_equal(rec$calls, 1L)
  # anywhere else it is an error before the request
  msgs$role[2] <- "user"
  expect_error(chat_completion(msgs), "`msgs` must be", fixed = TRUE)
  expect_equal(rec$calls, 1L)
})

test_that("a single string is sent as one user message (CORE-12)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  chat_completion("Hi there")
  expect_equal(sent_payload(rec)$messages,
    list(list(role = "user", content = "Hi there")))
  # extra columns of a data.frame are sent as they are
  chat_completion(data.frame(role = "user", content = "x", name = "ann"))
  expect_equal(sent_payload(rec)$messages[[1]]$name, "ann")
})

# SEC-4: OPENAI_BASE_URL, OPENAI_MODEL and the key -----------------------------

test_that("empty OPENAI_BASE_URL and OPENAI_MODEL count as unset (SEC-4)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real", OPENAI_BASE_URL = "",
    OPENAI_MODEL = "")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  chat_completion(one_msg())
  expect_equal(rec$url, "https://api.openai.com/v1/chat/completions")
  expect_equal(sent_payload(rec)$model, "gpt-5.4-mini")
  # blank counts as empty
  Sys.setenv(OPENAI_BASE_URL = "  ", OPENAI_MODEL = " ")
  chat_completion(one_msg())
  expect_equal(rec$url, "https://api.openai.com/v1/chat/completions")
  expect_equal(sent_payload(rec)$model, "gpt-5.4-mini")
})

test_that("the default model is gpt-5.4-mini, OPENAI_MODEL overrides it", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1", OPENAI_MODEL = "")
  on.exit(restore_env(old), add = TRUE)
  Sys.unsetenv("OPENAI_MODEL")
  rec <- local_mock_retry()
  chat_completion(one_msg())
  expect_equal(sent_payload(rec)$model, "gpt-5.4-mini")
  Sys.setenv(OPENAI_MODEL = "gpt-env")
  chat_completion(one_msg())
  expect_equal(sent_payload(rec)$model, "gpt-env")
  expect_error(chat_completion(one_msg(), model = c("a", "b")), "`model`")
})

test_that("a full .../chat/completions URL is accepted (SEC-4)", {
  # OPENAI_BASE_URL is saved too, so restore_env() puts back the caller's
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real", OPENAI_BASE_URL = "")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  for (url in c("https://example.com/v1/chat/completions/",
    "https://example.com/v1/chat/completions", "https://example.com/v1/")) {
    Sys.setenv(OPENAI_BASE_URL = url)
    chat_completion(one_msg())
    expect_equal(rec$url, "https://example.com/v1/chat/completions")
  }
})

test_that("a key is optional for a base URL other than api.openai.com (SEC-4)", {
  old <- set_env(OPENAI_API_KEY = "", OPENAI_BASE_URL = "http://localhost:11434/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_retry()
  expect_no_warning(chat_completion(one_msg()))
  expect_equal(rec$url, "http://localhost:11434/v1/chat/completions")
  headers <- unlist(lapply(rec$dots, function(x) x$headers))
  expect_false("Authorization" %in% names(headers))

  # api.openai.com still needs one
  Sys.setenv(OPENAI_BASE_URL = "https://API.openai.com/v1")
  expect_error(chat_completion(one_msg()), class = "openair_missing_key")
})

test_that("a key sent over http to another host warns once (SEC-4)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://llm.example.com/v1")
  on.exit(restore_env(old), add = TRUE)
  OpenAIR_state$insecure_hosts <- NULL
  on.exit(OpenAIR_state$insecure_hosts <- NULL, add = TRUE)
  rec <- local_mock_retry()
  expect_warning(chat_completion(one_msg()), "plain http",
    class = "openair_insecure_url")
  expect_no_warning(chat_completion(one_msg()))
  expect_equal(rec$calls, 2L)

  # no warning for https, for local hosts, or without a key
  for (url in c("https://llm.example.com/v1", "http://localhost:8000/v1",
    "http://127.0.0.1:8000/v1", "http://[::1]:8000/v1",
    "HTTP://LocalHost/v1")) {
    Sys.setenv(OPENAI_BASE_URL = url)
    expect_no_warning(chat_completion(one_msg()))
  }
  # a base URL without a scheme goes out as http (libcurl's guess)
  OpenAIR_state$insecure_hosts <- NULL
  Sys.setenv(OPENAI_BASE_URL = "noscheme.example.net/v1")
  expect_warning(chat_completion(one_msg()), "noscheme.example.net",
    class = "openair_insecure_url")
  Sys.setenv(OPENAI_BASE_URL = "localhost:11434/v1")
  expect_no_warning(chat_completion(one_msg()))
  OpenAIR_state$insecure_hosts <- NULL
  Sys.setenv(OPENAI_BASE_URL = "http://other.example.com/v1",
    OPENAI_API_KEY = "")
  expect_no_warning(chat_completion(one_msg()))
})
