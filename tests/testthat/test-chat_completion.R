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
  rec <- local_mock_http()

  msgs <- data.frame(role = c("system", "user"),
    content = c("You are helpful.", "Hi there"))
  resp <- chat_completion(msgs, temperature = 0.2, max_tokens = 7)

  expect_equal(rec$url, "http://127.0.0.1:9/v1/chat/completions")
  expect_equal(httr2::req_get_method(rec$req), "POST")
  payload <- sent_payload(rec)
  expect_equal(payload$model, "gpt-mock")
  expect_equal(payload$messages[[2]], list(role = "user", content = "Hi there"))
  expect_equal(payload$temperature, 0.2)
  expect_equal(payload$max_tokens, 7)
  expect_false(any(c("n", "stop", "top_p", "user", "functions") %in%
    names(payload)))
  headers <- sent_headers(rec)
  expect_equal(headers[["Authorization"]], "Bearer sk-test-not-real")
  # the key is redacted when the request is printed (MOD-6)
  expect_false(grepl("sk-test-not-real",
    paste(utils::capture.output(print(rec$req)), collapse = "\n"),
    fixed = TRUE))

  expect_equal(messages_content(resp), "Hello!")
  expect_equal(usage(resp)$total_tokens, 15)
})

test_that("chat_completion sends a chatlog's messages", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  on.exit(drop_chatlog("test-cc-chatlog"), add = TRUE)
  rec <- local_mock_http()

  cl <- start_chat(chatlog_id = "test-cc-chatlog")
  chat_completion(cl, model = "gpt-explicit")
  payload <- sent_payload(rec)
  expect_equal(payload$model, "gpt-explicit")
  expect_equal(payload$messages[[1]]$role, "system")
})

test_that("chat_completion errors without an API key, before any request", {
  old <- set_env(OPENAI_API_KEY = "", OPENAI_BASE_URL = "")
  on.exit(restore_env(old), add = TRUE)
  local_no_http()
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
  local_mock_http(status = 401L, json = paste0('{"error":{"message":',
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
  local_mock_http(status = 400L, json = paste0('{"error":{"message":',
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
  local_mock_http(status = 502L, json = "<html>Bad gateway</html>")
  err <- tryCatch(chat_completion(one_msg()), openair_api_error = function(e) e)
  expect_identical(err$status, 502L)
  expect_true(is.na(err$type))
  expect_true(is.na(err$code))
  expect_equal(err$api_message, "Bad Gateway")
  expect_equal(conditionMessage(err), "OpenAI API error 502: Bad Gateway")
})

test_that("a status without a reason phrase still gives openair_api_error", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  # Cloudflare's 520 with an HTML page
  local_mock_http(status = 520L, json = "<html>cloudflare</html>")
  err <- tryCatch(chat_completion(one_msg()), error = function(e) e)
  expect_s3_class(err, "openair_api_error")
  expect_identical(err$status, 520L)
  expect_equal(err$api_message, "HTTP 520")
  expect_equal(conditionMessage(err), "OpenAI API error 520: HTTP 520")

  # 529 (overloaded) with a JSON error object without a message
  local_mock_http(status = 529L, json = '{"error":{"type":"overloaded_error"}}')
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
  local_mock_http(status = 200L,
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
  local_mock_http(status = 200L, json = "<html>ok</html>")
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
  local_mock_http(status = 429L, json = '{"error":"Rate limit reached"}')
  err <- tryCatch(chat_completion(one_msg()), openair_api_error = function(e) e)
  expect_identical(err$status, 429L)
  expect_equal(err$api_message, "Rate limit reached")
})

test_that("a transport failure raises openair_network_error", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_http(error = "Could not resolve host: api.example.invalid")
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
  local_mock_http(error = "Timeout was reached: [x] Operation timed out")
  expect_error(chat_completion(one_msg()), "Timeout was reached",
    class = "openair_network_error")
})

test_that("a successful call returns the parsed response, never NULL", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_http()
  resp <- withVisible(chat_completion(one_msg()))
  expect_true(resp$visible)
  expect_type(resp$value, "list")
  expect_equal(messages_content(resp$value), "Hello!")
})

# MOD-2: timeout and retry ----------------------------------------------------

test_that("the request is an httr2 request with timeout and retry (MOD-6)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  # the package defaults, whatever the developer's .Rprofile sets
  old_opts <- options(TheOpenAIR.max_tries = NULL, TheOpenAIR.timeout = NULL)
  on.exit(options(old_opts), add = TRUE)
  rec <- local_mock_http()
  chat_completion(one_msg())
  expect_s3_class(rec$req, "httr2_request")
  expect_equal(httr2::req_get_method(rec$req), "POST")
  expect_equal(rec$req$options$timeout_ms, 120 * 1000)

  policies <- rec$req$policies
  expect_equal(policies$retry_max_tries, 3)
  # transport failures are retried
  expect_true(policies$retry_on_failure)
  # 429 and 5xx are retried, other errors are not
  transient <- function(status) {
    policies$retry_is_transient(fake_http_response("{}", status))
  }
  for (status in c(429, 500, 502, 503, 504, 520, 529)) {
    expect_true(transient(status), info = status)
  }
  for (status in c(200, 400, 401, 403, 404, 422)) {
    expect_false(transient(status), info = status)
  }
  # exponential backoff from 1 s, at most 30 s between tries
  expect_equal(vapply(1:7, policies$retry_backoff, numeric(1)),
    c(1, 2, 4, 8, 16, 30, 30))
  # HTTP errors are not raised by httr2 but classified by chat_completion()
  expect_false(rec$req$policies$error_is_error(
    fake_http_response("{}", 500)))
})

test_that("TheOpenAIR.max_tries and TheOpenAIR.timeout are honoured", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  old_opts <- options(TheOpenAIR.max_tries = 5, TheOpenAIR.timeout = 7)
  on.exit(options(old_opts), add = TRUE)
  rec <- local_mock_http()
  chat_completion(one_msg())
  expect_equal(rec$req$policies$retry_max_tries, 5)
  expect_equal(rec$req$options$timeout_ms, 7000)
})

test_that("Retry-After is honoured in seconds and as an HTTP date (MOD-6)", {
  resp <- function(...) fake_http_response("{}", 429L, headers = list(...))
  expect_equal(retry_after_seconds(resp(`Retry-After` = "2")), 2)
  expect_equal(retry_after_seconds(resp(`Retry-After` = "0.5")), 0.5)
  # an HTTP date counts from the response's Date header ...
  expect_equal(retry_after_seconds(resp(
    `Retry-After` = "Wed, 21 Oct 2026 07:28:05 GMT",
    Date = "Wed, 21 Oct 2026 07:28:00 GMT")), 5)
  # ... or from now when there is none
  at <- Sys.time() + 20
  later <- paste0("Mon, ", format(at, "%d", tz = "UTC"), " ",
    month.abb[as.integer(format(at, "%m", tz = "UTC"))], " ",
    format(at, "%Y %H:%M:%S", tz = "UTC"), " GMT")
  wait <- retry_after_seconds(resp(`Retry-After` = later))
  expect_true(wait > 15 && wait <= 20)
  # a date in the past means now; long waits are capped at 60 s
  expect_equal(retry_after_seconds(resp(
    `Retry-After` = "Wed, 21 Oct 2026 07:27:00 GMT",
    Date = "Wed, 21 Oct 2026 07:28:00 GMT")), 0)
  expect_equal(retry_after_seconds(resp(`Retry-After` = "3600")), 60)
  # no header or one that cannot be read: exponential backoff instead
  expect_true(is.na(retry_after_seconds(resp())))
  expect_true(is.na(retry_after_seconds(resp(`Retry-After` = "soon"))))
})

test_that("a 429 with an HTTP-date Retry-After waits and retries (MOD-6)", {
  # runs httr2's own retry loop; the HTTP transfer and the sleep are replaced
  skip_if_not(all(c("req_perform1", "sys_sleep") %in%
    ls(asNamespace("httr2"), all.names = TRUE)),
    "httr2 internals changed; the policy tests above still apply")
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  old_opts <- options(TheOpenAIR.max_tries = NULL)
  on.exit(options(old_opts), add = TRUE)

  queue <- NULL
  sent <- 0L
  slept <- numeric()
  testthat::local_mocked_bindings(
    req_perform1 = function(req, ...) {
      sent <<- sent + 1L
      out <- queue[[1]]
      queue <<- queue[-1]
      out
    },
    sys_sleep = function(seconds, ...) {
      slept <<- c(slept, seconds)
      invisible()
    },
    .package = "httr2"
  )

  limited <- fake_http_response('{"error":{"message":"Slow down"}}', 429L,
    headers = list(`Retry-After` = "Wed, 21 Oct 2026 07:28:03 GMT",
      Date = "Wed, 21 Oct 2026 07:28:00 GMT"))
  queue <- list(limited, fake_http_response())
  resp <- chat_completion(one_msg())
  expect_equal(messages_content(resp), "Hello!")
  expect_equal(sent, 2L)
  expect_equal(slept[slept > 0], 3)

  # a 429 that persists is an openair_api_error after max_tries tries
  sent <- 0L
  queue <- list(limited, limited, limited)
  expect_error(chat_completion(one_msg()), "Slow down",
    class = "openair_api_error")
  expect_equal(sent, 3L)

  # a transport failure is retried too, then an openair_network_error
  sent <- 0L
  queue <- rep(list(fake_http_failure("Could not resolve host")), 3)
  expect_error(chat_completion(one_msg()), "Could not resolve host",
    class = "openair_network_error")
  expect_equal(sent, 3L)

  # 401 is not retried
  sent <- 0L
  queue <- list(fake_http_response('{"error":{"message":"bad key"}}', 401L))
  expect_error(chat_completion(one_msg()), class = "openair_api_error")
  expect_equal(sent, 1L)
})

test_that("a bad retry option stops before the request, not as a network error", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  old_opts <- options(TheOpenAIR.max_tries = NULL, TheOpenAIR.timeout = NULL)
  on.exit(options(old_opts), add = TRUE)
  rec <- local_mock_http()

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
  rec <- local_mock_http()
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
  rec <- local_mock_http()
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
  rec <- local_mock_http()
  expect_error(chat_completion(one_msg(), stream = TRUE),
    "Streaming is not supported yet")
  expect_equal(rec$calls, 0L)
})

test_that("best_of gives a deprecation warning and is not sent", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_http()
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
  rec <- local_mock_http()
  chat_completion(one_msg(), model = "m", temperature = 0.5, max_tokens = 9,
    n = 1, stop = c("a", "b"), presence_penalty = 0.1,
    frequency_penalty = 0.2, logit_bias = c("7" = 1), stream = FALSE,
    top_p = 0.9, user = "u-1", tools = list(list(type = "function",
      `function` = list(name = "f"))), tool_choice = "auto",
    response_format = "json_object", seed = 1, max_completion_tokens = 9,
    reasoning_effort = "low")
  payload <- sent_payload(rec)
  expect_setequal(names(payload), c("model", "messages", "temperature",
    "max_tokens", "n", "stop", "presence_penalty", "frequency_penalty",
    "logit_bias", "top_p", "user", "tools", "tool_choice", "response_format",
    "seed", "max_completion_tokens", "reasoning_effort"))
  expect_equal(payload$stop, list("a", "b"))
  expect_equal(payload$user, "u-1")
})

test_that("numeric parameters are sent at full precision (CORE-11)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_http()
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
  local_no_http()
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
  rec <- local_mock_http()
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
  rec <- local_mock_http()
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
  rec <- local_mock_http()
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
  rec <- local_mock_http()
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
  rec <- local_mock_http()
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
  rec <- local_mock_http()
  expect_no_warning(chat_completion(one_msg()))
  expect_equal(rec$url, "http://localhost:11434/v1/chat/completions")
  expect_false("Authorization" %in% names(sent_headers(rec)))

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
  rec <- local_mock_http()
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
  expect_equal(rec$url, "http://noscheme.example.net/v1/chat/completions")
  Sys.setenv(OPENAI_BASE_URL = "localhost:11434/v1")
  expect_no_warning(chat_completion(one_msg()))
  OpenAIR_state$insecure_hosts <- NULL
  Sys.setenv(OPENAI_BASE_URL = "http://other.example.com/v1",
    OPENAI_API_KEY = "")
  expect_no_warning(chat_completion(one_msg()))
})

# MOD-1: tools and tool_choice; functions and function_call deprecated ---------

weather_fun <- list(name = "get_weather", description = "Weather in a city",
  parameters = list(type = "object",
    properties = list(city = list(type = "string")),
    required = list("city")))
weather_tool <- list(type = "function", `function` = weather_fun)

tool_call_json <- paste0('{"id":"x","object":"chat.completion",',
  '"created":1,"model":"m","choices":[{"index":0,"message":{',
  '"role":"assistant","content":null,"tool_calls":[{"id":"call_1",',
  '"type":"function","function":{"name":"get_weather",',
  '"arguments":"{\\"city\\":\\"Bern\\"}"}}]},"finish_reason":"tool_calls"}],',
  '"usage":{"prompt_tokens":1,"completion_tokens":1,"total_tokens":2}}')

test_that("tools and tool_choice are sent as given (MOD-1)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_http()
  chat_completion(one_msg(), model = "any-model", tools = list(weather_tool),
    tool_choice = "required")
  payload <- sent_payload(rec)
  expect_equal(payload$tools, list(weather_tool))
  expect_equal(payload$tool_choice, "required")
  expect_false(any(c("functions", "function_call") %in% names(payload)))

  # a single tool is wrapped in a list; tool_choice may name a function
  chat_completion(one_msg(), tools = weather_tool,
    tool_choice = list(type = "function",
      `function` = list(name = "get_weather")))
  payload <- sent_payload(rec)
  expect_equal(payload$tools, list(weather_tool))
  expect_equal(payload$tool_choice$`function`$name, "get_weather")
})

test_that("functions works with any model, deprecated, as tools (MOD-1)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_http()
  # no -0613 whitelist: the API decides which models take tools
  expect_warning(expect_warning(
    chat_completion(one_msg(), model = "gpt-5.4-mini",
      functions = list(weather_fun),
      function_call = list(name = "get_weather")),
    "`functions` is deprecated", class = "deprecatedWarning"),
    "`function_call` is deprecated", class = "deprecatedWarning")
  payload <- sent_payload(rec)
  expect_false(any(c("functions", "function_call") %in% names(payload)))
  expect_equal(payload$tools, list(weather_tool))
  expect_equal(payload$tool_choice,
    list(type = "function", `function` = list(name = "get_weather")))

  # "auto" and "none" carry over as they are
  suppressWarnings(chat_completion(one_msg(), functions = list(weather_fun),
    function_call = "none"))
  expect_equal(sent_payload(rec)$tool_choice, "none")

  # the deprecation warnings are cli warnings with the classes kept
  cnd <- expect_warning(chat_completion(one_msg(),
    functions = list(weather_fun)), class = "openair_deprecated")
  expect_true(all(inherits(cnd, c("openair_deprecated", "deprecatedWarning",
    "rlang_warning"), which = TRUE) > 0))
  expect_null(cnd$call)
})

test_that("tool_choice without tools warns but is sent (MOD-1)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_http()
  # function_call on its own is no longer dropped, but OpenAI rejects a
  # tool_choice without tools, so it warns
  expect_warning(expect_warning(
    chat_completion(one_msg(), function_call = "auto"),
    "`function_call` is deprecated", class = "openair_deprecated"),
    "without `tools`", class = "openair_tool_choice_without_tools")
  expect_equal(sent_payload(rec)$tool_choice, "auto")

  expect_warning(chat_completion(one_msg(), tool_choice = "none"),
    "without `tools`", class = "openair_tool_choice_without_tools")
  expect_equal(sent_payload(rec)$tool_choice, "none")

  # with tools, or tools added through extra_body, no warning
  expect_no_warning(chat_completion(one_msg(), tools = weather_tool,
    tool_choice = "auto"))
  expect_no_warning(chat_completion(one_msg(), tool_choice = "auto",
    extra_body = list(tools = list(weather_tool))))
  expect_equal(rec$calls, 4L)
})

test_that("a named list of tools or functions is sent as an array (MOD-1)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_http()
  other_tool <- list(type = "function", `function` = list(name = "other"))
  chat_completion(one_msg(), tools = list(weather = weather_tool,
    other = other_tool))
  expect_match(rec$body, '"tools":[{', fixed = TRUE)
  expect_equal(sent_payload(rec)$tools, list(weather_tool, other_tool))

  suppressWarnings(chat_completion(one_msg(),
    functions = list(weather = weather_fun, other = list(name = "other"))))
  expect_match(rec$body, '"tools":[{', fixed = TRUE)
  expect_equal(sent_payload(rec)$tools, list(weather_tool, other_tool))
})

test_that("old and new tool arguments cannot be mixed (MOD-1)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_no_http()
  expect_error(suppressWarnings(chat_completion(one_msg(),
    functions = list(weather_fun), tools = list(weather_tool))),
    "either `tools` or the deprecated `functions`")
  expect_error(suppressWarnings(chat_completion(one_msg(),
    tools = list(weather_tool), function_call = "auto",
    tool_choice = "auto")),
    "either `tool_choice` or the deprecated `function_call`")
  expect_error(chat_completion(one_msg(), tools = "get_weather"),
    "`tools` must be a list")
})

test_that("a tool-call reply is returned intact (MOD-1)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_http(json = tool_call_json)
  resp <- expect_no_warning(chat_completion(one_msg(),
    tools = list(weather_tool)))
  expect_equal(resp$choices$finish_reason, "tool_calls")
  expect_true(is.na(messages_content(resp)))
  calls <- tool_calls(resp)
  expect_s3_class(calls, "data.frame")
  expect_equal(calls$id, "call_1")
  expect_equal(calls$type, "function")
  expect_equal(calls$name, "get_weather")
  expect_equal(jsonlite::fromJSON(calls$arguments), list(city = "Bern"))

  # a reply without tool calls gives an empty data.frame of the same shape
  local_mock_http()
  calls <- tool_calls(chat_completion(one_msg()))
  expect_equal(nrow(calls), 0)
  expect_named(calls, c("id", "type", "name", "arguments"))
  expect_error(tool_calls("x"), "list")
})

test_that("a tool result is sent back as the API expects (MOD-1)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  local_mock_http(json = tool_call_json)
  resp <- chat_completion("What's the weather in Bern?",
    tools = weather_tool, tool_choice = "required")
  calls <- tool_calls(resp)

  # the follow-up as documented in ?tool_calls: the assistant row carries
  # the reply's tool calls, the tool row the call id and the tool's result
  msgs <- data.frame(
    role = c("user", "assistant", "tool"),
    content = c("What's the weather in Bern?", NA, '{"temp_c": 4}')
  )
  msgs$tool_calls <- list(NULL, resp$choices$message$tool_calls[[1]], NULL)
  msgs$tool_call_id <- c(NA, NA, calls$id[1])

  rec <- local_mock_http()
  expect_no_warning(chat_completion(msgs, tools = weather_tool))
  sent <- sent_payload(rec)$messages
  expect_length(sent, 3)
  expect_equal(vapply(sent, `[[`, "", "role"),
    c("user", "assistant", "tool"))
  # the user message: its content; no call id, no tool calls
  expect_equal(sent[[1]]$content, "What's the weather in Bern?")
  expect_null(sent[[1]]$tool_call_id)
  expect_length(sent[[1]]$tool_calls, 0)
  # the assistant message: no content, the tool calls as an array of
  # objects exactly as the API sent them
  expect_null(sent[[2]]$content)
  expect_null(sent[[2]]$tool_call_id)
  expect_equal(sent[[2]]$tool_calls, list(list(id = "call_1",
    type = "function", `function` = list(name = "get_weather",
      arguments = '{"city":"Bern"}'))))
  # the tool message: the call id it answers and the result as a string
  expect_equal(sent[[3]]$tool_call_id, "call_1")
  expect_equal(sent[[3]]$content, '{"temp_c": 4}')
  expect_length(sent[[3]]$tool_calls, 0)
  expect_false(is.null(sent_payload(rec)$tools))
})

# MOD-4: response_format, seed, max_completion_tokens, reasoning_effort,
# extra_body ----------------------------------------------------------------

test_that("response_format takes \"json_object\" or a JSON schema (MOD-4)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_http()
  chat_completion(one_msg(), response_format = "json_object")
  expect_equal(sent_payload(rec)$response_format, list(type = "json_object"))

  schema <- list(name = "city", strict = TRUE, schema = list(type = "object",
    properties = list(name = list(type = "string")),
    required = list("name"), additionalProperties = FALSE))
  chat_completion(one_msg(), response_format = schema)
  expect_equal(sent_payload(rec)$response_format,
    list(type = "json_schema", json_schema = schema))

  # a complete response_format object is sent as it is
  full <- list(type = "json_schema", json_schema = schema)
  chat_completion(one_msg(), response_format = full)
  expect_equal(sent_payload(rec)$response_format, full)
  expect_equal(rec$calls, 3L)

  for (bad in list("yaml", list(schema = list()), 1, c("json_object", "x"))) {
    expect_error(chat_completion(one_msg(), response_format = bad),
      "`response_format` must be")
  }
  expect_equal(rec$calls, 3L)
})

test_that("seed, max_completion_tokens and reasoning_effort are sent (MOD-4)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_http()
  chat_completion(one_msg(), seed = 42, max_completion_tokens = 500,
    reasoning_effort = "low")
  payload <- sent_payload(rec)
  expect_equal(payload$seed, 42)
  expect_match(rec$body, '"seed":42', fixed = TRUE)
  expect_equal(payload$max_completion_tokens, 500)
  expect_equal(payload$reasoning_effort, "low")
  expect_false("max_tokens" %in% names(payload))

  # max_tokens stays max_tokens, for OpenAI-compatible providers
  chat_completion(one_msg(), max_tokens = 20)
  payload <- sent_payload(rec)
  expect_equal(payload$max_tokens, 20)
  expect_false("max_completion_tokens" %in% names(payload))

  expect_error(chat_completion(one_msg(), seed = 1.5), "`seed`")
  expect_error(chat_completion(one_msg(), max_completion_tokens = 0),
    "`max_completion_tokens`")
  expect_error(chat_completion(one_msg(), reasoning_effort = c("a", "b")),
    "`reasoning_effort`")
  expect_equal(rec$calls, 2L)
})

test_that("extra_body is merged into the payload last (MOD-4)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_http()
  chat_completion(one_msg(), temperature = 0.5, model = "m",
    extra_body = list(temperature = 0.1, top_k = 40,
      provider = list(order = list("a", "b"))))
  payload <- sent_payload(rec)
  expect_equal(payload$temperature, 0.1)
  expect_equal(payload$top_k, 40)
  expect_equal(payload$provider, list(order = list("a", "b")))
  expect_equal(payload$model, "m")

  # a field is replaced as a whole, not merged, and NULL removes a field
  chat_completion(one_msg(), response_format = "json_object",
    temperature = 0.5,
    extra_body = list(response_format = list(type = "text"),
      temperature = NULL))
  payload <- sent_payload(rec)
  expect_equal(payload$response_format, list(type = "text"))
  expect_false("temperature" %in% names(payload))

  for (bad in list(list(1), "x", list(a = 1, 2))) {
    expect_error(chat_completion(one_msg(), extra_body = bad),
      "`extra_body` must be a named list")
  }
  expect_equal(rec$calls, 2L)
})

test_that("extra_body replaces array and object fields whole (MOD-4)", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_http()
  other_tool <- list(type = "function", `function` = list(name = "other"))

  # an array (unnamed list) given by another argument
  chat_completion(one_msg(), tools = list(weather_tool),
    extra_body = list(tools = list(other_tool)))
  expect_equal(sent_payload(rec)$tools, list(other_tool))

  # the messages (a data.frame)
  chat_completion(one_msg(), extra_body = list(
    messages = list(list(role = "user", content = "override"))))
  expect_equal(sent_payload(rec)$messages,
    list(list(role = "user", content = "override")))

  # an object of another type: no mixture of the two
  schema <- list(name = "c", schema = list(type = "object",
    required = list("a", "b")))
  chat_completion(one_msg(), response_format = schema,
    extra_body = list(response_format = list(type = "json_object")))
  expect_equal(sent_payload(rec)$response_format, list(type = "json_object"))
  expect_equal(rec$calls, 3L)
})
