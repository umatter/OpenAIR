# Test helpers: canned API responses, a chat_completion() mock and the
# live-test gate. Nothing in this file touches the network.

# A test that leaves OPENAI_API_KEY, OPENAI_BASE_URL or OPENAI_MODEL changed
# would make later tests depend on test order (and could undo a caller's
# offline OPENAI_BASE_URL): testthat reports it as a "Global state has
# changed" warning on that test.
if (exists("set_state_inspector", envir = asNamespace("testthat"))) {
  testthat::set_state_inspector(function() {
    list(openai_env = Sys.getenv(
      c("OPENAI_API_KEY", "OPENAI_BASE_URL", "OPENAI_MODEL"),
      unset = NA, names = TRUE))
  })
}

# A canned chat-completions response as a JSON string.
fake_response_json <- function(content = "Hello!", finish_reason = "stop",
  n = 1, usage = TRUE, id = "chatcmpl-test", model = "gpt-test",
  created = 1700000000, role = "assistant", ...) {
  content <- rep_len(content, n)
  choices <- lapply(seq_len(n), function(i) {
    list(
      index = i - 1L,
      message = list(role = role, content = content[[i]]),
      finish_reason = finish_reason
    )
  })
  body <- list(
    id = id,
    object = "chat.completion",
    created = created,
    model = model,
    choices = choices
  )
  if (isTRUE(usage)) {
    body$usage <- list(prompt_tokens = 10L, completion_tokens = 5L,
      total_tokens = 15L)
  }
  body <- c(body, list(...))
  as.character(jsonlite::toJSON(body, auto_unbox = TRUE))
}

# A canned response parsed exactly as chat_completion() parses the HTTP body,
# so choices$message is the nested data.frame real code sees.
fake_response <- function(content = "Hello!", finish_reason = "stop", n = 1,
  usage = TRUE, ...) {
  jsonlite::fromJSON(
    fake_response_json(content = content, finish_reason = finish_reason,
      n = n, usage = usage, ...),
    simplifyVector = TRUE
  )
}

# Replace chat_completion() for the calling test. `content` is the reply text,
# or a function of the messages data.frame returning the reply text;
# `finish_reason` is the reply's finish_reason ("length" for a truncated
# reply); `usage = FALSE` leaves out the usage block, as some OpenAI-compatible
# servers do. Returns a recorder environment: `rec$msgs` holds the messages of
# the last call, `rec$calls` every call (msgs and the extra arguments).
local_mock_completion <- function(content = "Hello!", finish_reason = "stop",
  usage = TRUE, env = parent.frame()) {
  rec <- new.env(parent = emptyenv())
  rec$calls <- list()
  rec$msgs <- NULL
  testthat::local_mocked_bindings(
    chat_completion = function(msgs, ...) {
      if (methods::is(msgs, "chatlog")) {
        msgs <- msgs@messages
      }
      rec$msgs <- msgs
      rec$calls[[length(rec$calls) + 1]] <- list(msgs = msgs, args = list(...))
      reply <- if (is.function(content)) content(msgs) else content
      fake_response(reply, finish_reason = finish_reason, usage = usage)
    },
    .env = env
  )
  rec
}

# Make any attempt to reach the API fail loudly in the calling test.
local_no_completion <- function(env = parent.frame()) {
  testthat::local_mocked_bindings(
    chat_completion = function(...) stop("NETWORK CALL ATTEMPTED"),
    .env = env
  )
}

# The last message's content as sent to chat_completion().
sent_prompt <- function(rec) {
  rec$msgs$content[nrow(rec$msgs)]
}

# Offline tests must not depend on Python being installed. Without an
# interpreter is_python() returns NA and warns once per session; mark the
# warning as given so it never surfaces in an unrelated test (r_to_python()
# calls is_python() for real). test-is_python.R tests the warning itself.
OpenAIR_state$python_warned <- TRUE

# TRUE if a Python interpreter is found AND actually answers (a stub such as
# the Windows Store "python" alias is on the PATH but cannot parse code).
python_works <- function() {
  nzchar(python_interpreter()) && isTRUE(is_python("x = 1"))
}

skip_if_no_python <- function() {
  testthat::skip_if(!python_works(), "No working Python interpreter")
}

# Live API tests are opt-in: they need a key AND OPENAI_LIVE_TESTS=true.
skip_if_no_live_api <- function() {
  testthat::skip_on_cran()
  if (!nzchar(Sys.getenv("OPENAI_API_KEY")) ||
      !identical(Sys.getenv("OPENAI_LIVE_TESTS"), "true")) {
    testthat::skip(paste0("Live API tests disabled ",
      "(set OPENAI_API_KEY and OPENAI_LIVE_TESTS=true to run them)."))
  }
}

# A fresh temporary directory; the caller removes it with on.exit().
new_temp_dir <- function() {
  dir <- tempfile("openair-test-")
  dir.create(dir)
  dir
}

# A fake httr response with `status` and body `json`.
fake_http_response <- function(json = fake_response_json(), status = 200L,
  url = "http://127.0.0.1:9/v1/chat/completions") {
  structure(
    list(
      url = url,
      status_code = as.integer(status),
      headers = list(`content-type` = "application/json"),
      content = charToRaw(json)
    ),
    class = "response"
  )
}

# Replace httr::RETRY (chat_completion()'s only HTTP call) for the calling
# test. It answers with `status` and the JSON string `json`, or, if `error` is
# a message, fails as a transport error would. The returned recorder holds the
# verb, url, request body, the RETRY settings (times, pause_base, pause_cap,
# terminate_on) and the other arguments (headers, content type, timeout) in
# $dots; $calls counts the calls.
local_mock_retry <- function(json = fake_response_json(), status = 200L,
  error = NULL, env = parent.frame()) {
  rec <- new.env(parent = emptyenv())
  rec$calls <- 0L
  testthat::local_mocked_bindings(
    RETRY = function(verb, url = NULL, ..., body = NULL, times = 3,
      pause_base = 1, pause_cap = 60, terminate_on = NULL) {
      rec$calls <- rec$calls + 1L
      rec$verb <- verb
      rec$url <- url
      rec$body <- body
      rec$times <- times
      rec$pause_base <- pause_base
      rec$pause_cap <- pause_cap
      rec$terminate_on <- terminate_on
      rec$dots <- list(...)
      if (!is.null(error)) {
        stop(error)
      }
      fake_http_response(json, status, url)
    },
    .package = "httr",
    .env = env
  )
  rec
}

# Replace httr::GET (how read_text(), read_text_batches() and count_tokens()
# fetch a URL) for the calling test. It answers with `status` and the text
# `body`, or, if `error` is a message, fails as a transport error would. The
# returned recorder holds the url and the other arguments (the timeout) in
# $dots; $calls counts the calls.
local_mock_get <- function(body = "", status = 200L, error = NULL,
  env = parent.frame()) {
  rec <- new.env(parent = emptyenv())
  rec$calls <- 0L
  testthat::local_mocked_bindings(
    GET = function(url = NULL, ...) {
      rec$calls <- rec$calls + 1L
      rec$url <- url
      rec$dots <- list(...)
      if (!is.null(error)) {
        stop(error)
      }
      resp <- fake_http_response(body, status, url)
      resp$headers <- list(`content-type` = "text/plain; charset=utf-8")
      resp
    },
    .package = "httr",
    .env = env
  )
  rec
}

# The JSON payload a mocked RETRY received, as a list.
sent_payload <- function(rec) {
  jsonlite::fromJSON(rec$body, simplifyVector = FALSE)
}

# Set environment variables; returns the previous values for restore_env().
set_env <- function(...) {
  vars <- c(...)
  old <- Sys.getenv(names(vars), unset = NA, names = TRUE)
  do.call(Sys.setenv, as.list(vars))
  old
}

restore_env <- function(old) {
  unset <- names(old)[is.na(old)]
  if (length(unset) > 0) Sys.unsetenv(unset)
  if (any(!is.na(old))) do.call(Sys.setenv, as.list(old[!is.na(old)]))
}

# Remove a chatlog from the package environment (no-op if absent).
drop_chatlog <- function(chatlog_id) {
  if (exists(chatlog_id, envir = OpenAIR_env, inherits = FALSE)) {
    rm(list = chatlog_id, envir = OpenAIR_env)
  }
}

# Give the calling test an empty current chat (`".__CURRENTCHAT__"`, used by
# chat(), %c% and regenerate() without an id): a current chat left by earlier
# tests is set aside, and on exit the test's own is dropped and the old one
# restored, so no test sees or leaks another's conversation (TEST-7).
local_current_chat <- function(env = parent.frame()) {
  current <- ".__CURRENTCHAT__"
  saved <- if (exists(current, envir = OpenAIR_env, inherits = FALSE)) {
    get(current, envir = OpenAIR_env)
  }
  drop_chatlog(current)
  restore <- function() {
    drop_chatlog(current)
    if (!is.null(saved)) assign(current, saved, envir = OpenAIR_env)
  }
  do.call(on.exit, list(substitute(restore()), add = TRUE), envir = env)
  invisible(current)
}

# Drive an interactive code session (write_code(), edit_code()) offline: the
# session counts as interactive (is_interactive(), unless `interactive =
# FALSE`), read_line() answers with `lines` in turn (and counts its calls in
# the recorder's $prompts), rstudioapi::isAvailable() returns `rstudio`, and
# rstudioapi::navigateToFile() only records the files it was asked to open (in
# $navigated).
local_write_code_mocks <- function(lines = c("make x", "GO!"),
  interactive = TRUE, rstudio = TRUE, env = parent.frame()) {
  rec <- new.env(parent = emptyenv())
  rec$navigated <- character(0)
  rec$prompts <- 0L
  queue <- lines
  testthat::local_mocked_bindings(
    read_line = function(prompt = "") {
      rec$prompts <- rec$prompts + 1L
      line <- queue[1]
      queue <<- queue[-1]
      line
    },
    is_interactive = function() interactive,
    .env = env
  )
  testthat::local_mocked_bindings(
    isAvailable = function(...) rstudio,
    navigateToFile = function(file, ...) {
      rec$navigated <- c(rec$navigated, file)
      invisible(NULL)
    },
    .package = "rstudioapi",
    .env = env
  )
  rec
}

# Pin whether the session counts as interactive (the internal
# is_interactive(), FALSE by default) and record utils::file.edit() calls: the
# editor option stores the file in the recorder's $opened instead of opening an
# editor. For write_test(), which opens its test file in interactive sessions.
local_editor_recorder <- function(interactive = FALSE, env = parent.frame()) {
  rec <- new.env(parent = emptyenv())
  rec$opened <- character(0)
  testthat::local_mocked_bindings(is_interactive = function() interactive,
    .env = env)
  old <- options(editor = function(file, ...) {
    rec$opened <- c(rec$opened, file)
    invisible(NULL)
  })
  do.call(on.exit, list(substitute(options(old), list(old = old)), add = TRUE),
    envir = env)
  rec
}

# Windows-safe path helpers (CI runs windows-latest).
# A path pasted into R source as a string literal: backslashes would be read
# as escapes ("C:\Users" is an invalid \U escape), so use "/" separators,
# which R accepts on every platform.
r_literal_path <- function(path) gsub("\\", "/", path, fixed = TRUE)

# Two paths name the same existing file, whatever their separators or 8.3
# short names (write_test() returns a normalizePath(winslash = "/") path).
expect_same_file <- function(path, expected) {
  testthat::expect_equal(normalizePath(path, winslash = "/", mustWork = TRUE),
    normalizePath(expected, winslash = "/", mustWork = TRUE))
}
