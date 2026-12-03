# Test helpers: canned API responses, a chat_completion() mock and the
# live-test gate. Nothing in this file touches the network.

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
# or a function of the messages data.frame returning the reply text. Returns a
# recorder environment: `rec$msgs` holds the messages of the last call,
# `rec$calls` every call (msgs and the extra arguments).
local_mock_completion <- function(content = "Hello!", env = parent.frame()) {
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
      fake_response(reply)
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
