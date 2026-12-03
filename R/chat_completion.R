#' Generate Text Using the OpenAI API's Chat Endpoint
#'
#' This function generates natural language text in a conversational style using
#' the OpenAI API's chat endpoint. It takes a series of chat messages as input,
#' as a data.frame, a chatlog object or a single string, and generates a text
#' completion based on the conversation history and the specified model
#' parameters.
#'
#' @section Configuration:
#' Three environment variables configure the request; each counts as unset
#' when it is empty or blank:
#' * `OPENAI_API_KEY`: the API key, sent as a Bearer token. Put it in your
#'   `~/.Renviron` file (see [openai_api_key()]). It is required for
#'   `api.openai.com`; for another base URL, e.g. a local server such as
#'   Ollama or vLLM, a request without a key is sent without an
#'   `Authorization` header.
#' * `OPENAI_BASE_URL`: the API to talk to, by default
#'   `https://api.openai.com/v1`. Set it (e.g. to
#'   `https://openrouter.ai/api/v1`) to use another OpenAI-compatible
#'   provider. A trailing `/` or `/chat/completions` is accepted. A key sent
#'   over plain `http://` (or with a URL without a scheme, which is sent as
#'   `http://`) to a host other than `localhost`, `127.0.0.1` or `::1` gives
#'   a warning, once per host and session.
#' * `OPENAI_MODEL`: the default for `model`.
#'
#' @param msgs The chat history to generate text from: a data.frame with the
#' columns `role` and `content` (one row per message, at least one row; other
#' columns, such as `name`, are sent as they are), a chatlog object, or a
#' single character string, which is sent as one user message. Every row
#' needs a `role`, and a `content` unless it is an assistant turn of a log
#' with a `function_call` or `tool_calls` column. Anything else stops before
#' the request.
#' @param functions An optional list of functions to use for the function call.
#' @param function_call An optional list specifying the function call to use.
#' @param model A character string specifying the ID of the model to use.
#' The default, `default_model()` (internal, not exported), is the
#' environment variable `OPENAI_MODEL` if it is set and not blank, otherwise
#' "gpt-5.4-mini".
#' @param temperature An optional numeric scalar specifying the sampling
#' temperature to use.
#' @param max_tokens An optional integer scalar specifying the maximum number of
#' tokens to generate in the text.
#' @param n An optional integer scalar specifying the number of text completions
#' to generate.
#' @param stop An optional character string or character vector specifying one
#' or more stop sequences to use when generating the text.
#' @param presence_penalty An optional numeric scalar specifying the presence
#' penalty to use when generating the text. The default value is NULL.
#' @param frequency_penalty An optional numeric scalar specifying the frequency
#' penalty to use when generating the text. The default value is NULL.
#' @param best_of Deprecated and ignored: `best_of` belongs to the legacy
#' completions endpoint, which chat completions does not accept. Supplying it
#' gives a deprecation warning and it is not sent; use `n` for several
#' completions. The argument will be removed in a future version.
#' @param logit_bias An optional named numeric vector (or named list of
#' numbers) mapping token ids to a bias between -100 and 100, e.g.
#' `c("50256" = -100)` to ban token 50256. It is sent as a JSON object.
#' @param stream Streaming is not supported yet: `stream = TRUE` stops with an
#' error. The default is \code{FALSE}.
#' @param top_p An optional numeric scalar specifying the top p sampling ratio.
#' The default value is NULL.
#' @param user A unique identifier representing your end-user, which can help
#' OpenAI to monitor and detect abuse.
#'
#' @section Errors:
#' `chat_completion()` never returns `NULL`. An HTTP error raises a condition
#' of class `c("openair_api_error", "openair_error", "error", "condition")`
#' with the fields `status` (integer), `type`, `code` and `api_message`, taken
#' from the error object of the JSON body when there is one, and a message
#' such as `OpenAI API error 401 (invalid_api_key): Incorrect API key
#' provided`. A transport failure (no connection, DNS, timeout) raises
#' `c("openair_network_error", "openair_error", "error", "condition")` with
#' the original message (the original condition is in its `parent` field).
#' A response with status 200 that holds an error object instead of
#' `choices` (sent by some OpenAI-compatible providers) is an
#' `openair_api_error` too. A 2xx body that is not JSON raises
#' `c("openair_invalid_response", "openair_error", "error", "condition")`,
#' with the body in its `body` field.
#' Catch all of them with `tryCatch(..., openair_error = function(e) ...)`.
#'
#' @section Timeout and retries:
#' The request is sent with [httr2::req_perform()]. A response with status
#' 429 (rate limit) or 5xx, or a transport failure, is retried with
#' exponential backoff (1 s, 2 s, 4 s, ..., at most 30 s between tries). A
#' `Retry-After` header, in seconds or as an HTTP date, sets the wait instead,
#' up to 60 s. Other errors (400, 401, 403, 404, 422, ...) are not retried.
#' Two options control this:
#' * `options(TheOpenAIR.max_tries = 3)`: the number of tries in total
#'   (1 disables retrying), a positive whole number.
#' * `options(TheOpenAIR.timeout = 120)`: the time limit in seconds for each
#'   try, a positive number.
#'
#' Any other value stops before the request.
#'
#' The API key is sent with [httr2::req_auth_bearer_token()], so it is
#' redacted when a request is printed.
#'
#' Streaming (`stream = TRUE`) is not supported yet.
#'
#' @return The parsed response, a list with the elements `id`, `object`,
#' `created`, `model`, `choices` (a data.frame whose `message` column holds the
#' replies) and `usage`; see [messages()], [messages_content()] and [usage()].
#' @author Ulrich Matter umatter@protonmail.com
#' @seealso <https://developers.openai.com/api/reference/overview> for more
#'   information on the OpenAI API.
#' @examples
#' \dontrun{
#' # needs an API key, see openai_api_key()
#' msgs_df <- data.frame(
#'   role = c(
#'     "system",
#'     "user",
#'     "assistant",
#'     "user"
#'   ),
#'   content = c(
#'     "You are a helpful assistant",
#'     "Who won the world series in 2020?",
#'     "The Los Angeles Dodgers won the World Series in 2020.",
#'     "Where was it played?"
#'   )
#' )
#' chat_completion(msgs_df)
#' }
#' @md
#' @export
chat_completion <- function(msgs, functions = NULL, function_call = NULL,
  model = default_model(), temperature = NULL, max_tokens = NULL, n = NULL,
  stop = NULL, presence_penalty = NULL, frequency_penalty = NULL,
  best_of = NULL, logit_bias = NULL, stream = FALSE, top_p = NULL,
  user = NULL) {
  # arguments chat completions does not support (MOD-3, CORE-5)
  if (isTRUE(stream)) {
    stop("Streaming is not supported yet: call chat_completion() with ",
      "stream = FALSE.", call. = FALSE)
  }
  if (!is.null(best_of)) {
    warning(structure(
      class = c("openair_deprecated", "deprecatedWarning", "warning",
        "condition"),
      list(message = paste0("`best_of` is deprecated and ignored: the chat ",
        "completions endpoint does not accept it. Use `n` for several ",
        "completions."), call = NULL)
    ))
  }
  if (!is.null(logit_bias)) {
    # a list must hold one number per token id, or unlist() would invent ids
    # from its names (list("50256" = c(1, 2)) -> "502561", "502562")
    if (is.list(logit_bias)) {
      logit_bias <- if (all(lengths(logit_bias) == 1) &&
          all(vapply(logit_bias, is.numeric, logical(1)))) {
        unlist(logit_bias)
      } else {
        NA_character_
      }
    }
    if (!is.numeric(logit_bias) || anyNA(logit_bias) ||
        is.null(names(logit_bias)) ||
        !all(grepl("^[0-9]+$", names(logit_bias)))) {
      stop("`logit_bias` must be a numeric vector named by token ids, ",
        "one number per id and no NA, e.g. c(\"50256\" = -100).",
        call. = FALSE)
    }
  }

  # the messages to send: a data.frame with role and content (CORE-12)
  msgs <- request_messages(msgs)

  # retry settings (MOD-2), checked here so that a bad option is reported as
  # such and not as a network error
  max_tries <- request_option("TheOpenAIR.max_tries", 3, whole = TRUE)
  timeout <- request_option("TheOpenAIR.timeout", 120)

  if (!is.character(model) || length(model) != 1 || is.na(model) ||
      !nzchar(trimws(model))) {
    stop("`model` must be a single model name, e.g. \"", default_model(),
      "\".", call. = FALSE)
  }

  # the endpoint: OpenAI unless OPENAI_BASE_URL names another OpenAI-compatible
  # provider, e.g. "https://openrouter.ai/api/v1" (SEC-4)
  api_endpoint <- chat_endpoint()
  # the key; optional for a provider other than api.openai.com, e.g. a local
  # server (SEC-4)
  api_key <- api_key_for(api_endpoint)

  # Construct API request payload
  payload <- list(
    model = model,
    messages = msgs
  )

  if (!is.null(functions)) {
    # Currently, only two models support the 'functions' argument
    # TODO: stop or warn ?
    supported_models <- c("gpt-3.5-turbo-0613", "gpt-4-0613")
    if (!any(model %in% supported_models)) {
      stop("The 'functions' argument is currently only supported for the ",
        paste(supported_models, collapse = ", "), " models.")
    }
    payload$functions <- functions

    if (!is.null(function_call)) {
      payload$function_call <- function_call
    }
  }

  if (!is.null(max_tokens)) {
    payload$max_tokens <- max_tokens
  }
  if (!is.null(n)) {
    payload$n <- n
  }
  if (!is.null(stop)) {
    payload$stop <- stop
  }
  if (!is.null(temperature)) {
    payload$temperature <- temperature
  }
  if (!is.null(top_p)) {
    payload$top_p <- top_p
  }
  if (!is.null(presence_penalty)) {
    payload$presence_penalty <- presence_penalty
  }
  if (!is.null(frequency_penalty)) {
    payload$frequency_penalty <- frequency_penalty
  }
  if (!is.null(logit_bias)) {
    # a named list serialises as a JSON object: {"50256": -100}
    payload$logit_bias <- as.list(logit_bias)
  }
  if (!is.null(user)) {
    payload$user <- user
  }

  # the request (MOD-6): everything is built before the tryCatch below, so
  # that only a failure of the request becomes an openair_network_error.
  # digits = NA: numbers at full precision, not rounded (CORE-11). 429, 5xx
  # and transport failures are retried with backoff (MOD-2); HTTP errors are
  # not raised by httr2 but classified below (CORE-1).
  req <- httr2::request(api_endpoint) %>%
    httr2::req_body_json(payload, auto_unbox = TRUE, digits = NA) %>%
    httr2::req_timeout(timeout) %>%
    httr2::req_retry(
      max_tries = max_tries,
      retry_on_failure = TRUE,
      is_transient = retry_is_transient,
      backoff = retry_backoff,
      after = retry_after_seconds
    ) %>%
    httr2::req_error(is_error = function(resp) FALSE)
  if (nzchar(api_key)) {
    # redacted when the request is printed
    req <- httr2::req_auth_bearer_token(req, api_key)
  }

  response <- tryCatch(
    httr2::req_perform(req),
    httr2_failure = abort_network_error
  )

  # an HTTP error is an openair_api_error (CORE-1)
  if (httr2::resp_status(response) >= 400) {
    abort_api_error(response)
  }

  # parse response; a 2xx body that is not JSON is an openair_invalid_response
  text <- response_text(response)
  resp <- tryCatch(
    jsonlite::fromJSON(text, simplifyVector = TRUE),
    error = function(e) {
      openair_abort(
        paste0("The API response (HTTP ", httr2::resp_status(response),
          ") is not valid JSON: ", conditionMessage(e)),
        class = "openair_invalid_response", body = text, parent = e)
    }
  )
  # some OpenAI-compatible providers send an error object with status 200
  if (is.list(resp) && !is.null(resp[["error"]]) &&
      is.null(resp[["choices"]])) {
    abort_api_error(response)
  }
  resp
}

# Retry policy of chat_completion() (MOD-2, MOD-6) ---------------------------

# Statuses worth another try: rate limits (429) and server errors (5xx).
retry_is_transient <- function(resp) {
  status <- httr2::resp_status(resp)
  status == 429 || status >= 500
}

# Seconds to wait before try i + 1: 1, 2, 4, ..., at most 30.
retry_backoff <- function(i) {
  min(30, 2^(i - 1))
}

# The wait a response's Retry-After header asks for, in seconds: a number of
# seconds or an HTTP date (counted from the response's Date header, else from
# now), at least 0 and at most 60. NA when there is no header or it cannot
# be read, so httr2 falls back to retry_backoff(). (httr2 calls it with the
# response only.)
retry_after_seconds <- function(resp) {
  cap <- 60
  value <- httr2::resp_header(resp, "Retry-After")
  if (is.null(value) || !nzchar(trimws(value))) {
    return(NA_real_)
  }
  value <- trimws(value)
  if (grepl("^[0-9]+(\\.[0-9]+)?$", value)) {
    wait <- as.numeric(value)
  } else {
    at <- parse_http_date(value)
    if (is.na(at)) {
      return(NA_real_)
    }
    now <- parse_http_date(httr2::resp_header(resp, "Date", default = ""))
    if (is.na(now)) {
      now <- Sys.time()
    }
    wait <- as.numeric(difftime(at, now, units = "secs"))
  }
  min(max(wait, 0), cap)
}

# An HTTP date ("Wed, 21 Oct 2026 07:28:00 GMT") as POSIXct, read without the
# locale (the month names are English whatever LC_TIME says); NA otherwise.
parse_http_date <- function(x) {
  pattern <- paste0("^(?:[A-Za-z]{3}, )?([0-9]{1,2}) ([A-Za-z]{3}) ",
    "([0-9]{4}) ([0-9]{2}):([0-9]{2}):([0-9]{2}) GMT$")
  parts <- regmatches(x, regexec(pattern, x, perl = TRUE))[[1]]
  if (length(parts) != 7) {
    return(as.POSIXct(NA))
  }
  month <- match(tolower(parts[3]), tolower(month.abb))
  if (is.na(month)) {
    return(as.POSIXct(NA))
  }
  num <- as.numeric(parts[-c(1, 3)])
  ISOdatetime(num[2], month, num[1], num[3], num[4], num[5], tz = "GMT")
}

# The body of an httr2 response as UTF-8 text, "" if there is none.
response_text <- function(response) {
  if (!httr2::resp_has_body(response)) {
    return("")
  }
  tryCatch(httr2::resp_body_string(response, encoding = "UTF-8"),
    error = function(e) "")
}

# The value of a request option (TheOpenAIR.max_tries, TheOpenAIR.timeout):
# a single finite positive number, a whole one if `whole`.
request_option <- function(name, default, whole = FALSE) {
  value <- getOption(name, default)
  ok <- is.numeric(value) && length(value) == 1 && !is.na(value) &&
    is.finite(value) && value > 0 && (!whole || value == round(value))
  if (!ok) {
    stop("Option `", name, "` must be a single positive ",
      if (whole) "whole ", "number, e.g. options(", name, " = ", default,
      ").", call. = FALSE)
  }
  value
}

# The messages of a request as a data.frame with role and content (CORE-12):
# a chatlog's messages, a single string as one user message, or a data.frame
# that has the two columns, at least one row and a role in every row.
request_messages <- function(msgs) {
  if (is_chatlog(msgs)) {
    msgs <- msgs@messages
  } else if (is.character(msgs) && length(msgs) == 1 && !is.na(msgs)) {
    msgs <- initialize_messages(initial_role = "user", initial_content = msgs)
  }
  ok <- is.data.frame(msgs) && all(c("role", "content") %in% names(msgs)) &&
    nrow(msgs) > 0 && !anyNA(msgs$role) && content_ok(msgs)
  if (!ok) {
    stop("`msgs` must be a data.frame with the columns 'role' and ",
      "'content' and at least one row, a chatlog, or a single character ",
      "string. Every message needs a role, and content unless it is an ",
      "assistant turn of a log with a 'function_call' or 'tool_calls' ",
      "column.", call. = FALSE)
  }
  msgs
}

# NA content is left out of the JSON message, so it is allowed only where the
# API accepts a message without content: an assistant turn of a log that
# carries function or tool calls (CORE-12).
content_ok <- function(msgs) {
  missing <- is.na(msgs$content)
  if (!any(missing)) return(TRUE)
  calls <- any(c("function_call", "tool_calls") %in% names(msgs))
  calls && all(msgs$role[missing] %in% "assistant")
}

# The value of a configuration environment variable, trimmed; `default` when
# it is unset, empty or blank (SEC-4).
env_setting <- function(name, default = "") {
  value <- trimws(Sys.getenv(name))
  if (nzchar(value)) value else default
}

# The model used when a call does not name one: OPENAI_MODEL, else
# "gpt-5.4-mini".
default_model <- function() {
  env_setting("OPENAI_MODEL", "gpt-5.4-mini")
}

# The chat completions URL: OPENAI_BASE_URL (default
# https://api.openai.com/v1) without trailing slashes or a pasted
# /chat/completions, plus /chat/completions (SEC-4).
chat_endpoint <- function() {
  base_url <- env_setting("OPENAI_BASE_URL", "https://api.openai.com/v1")
  base_url <- sub("/+$", "", base_url)
  base_url <- sub("/chat/completions$", "", base_url)
  # a URL without a scheme is sent as http, as libcurl would guess (httr2
  # does not guess)
  if (!nzchar(url_scheme(base_url))) {
    base_url <- paste0("http://", base_url)
  }
  paste0(sub("/+$", "", base_url), "/chat/completions")
}

# The scheme and host of a URL, lower case ("" if there is none). Handles
# bracketed IPv6 hosts and URLs without a scheme.
url_scheme <- function(url) {
  if (grepl("^[A-Za-z][A-Za-z0-9+.-]*://", url)) {
    tolower(sub("://.*$", "", url))
  } else {
    ""
  }
}
url_host <- function(url) {
  rest <- sub("^[A-Za-z][A-Za-z0-9+.-]*://", "", url)
  rest <- sub("[/?#].*$", "", rest)
  rest <- sub("^.*@", "", rest)
  host <- if (startsWith(rest, "[")) {
    sub("^\\[([^]]*)\\].*$", "\\1", rest)
  } else {
    sub(":[0-9]*$", "", rest)
  }
  tolower(host)
}

# Is the host this machine?
is_local_host <- function(host) {
  host %in% c("localhost", "::1") || grepl("\\.localhost$", host) ||
    grepl("^127\\.[0-9]+\\.[0-9]+\\.[0-9]+$", host)
}

# The API key for a request to `endpoint` (SEC-4, SEC-5): OPENAI_API_KEY,
# trimmed. Without one, a request to api.openai.com stops with
# "openair_missing_key"; any other provider gets "" (no Authorization header).
# A key that would go over plain http to a host that is not local warns, once
# per host and session; a URL without a scheme counts as http, since libcurl
# sends it as http.
api_key_for <- function(endpoint) {
  api_key <- env_setting("OPENAI_API_KEY")
  host <- url_host(endpoint)
  if (!nzchar(api_key)) {
    if (identical(host, "api.openai.com")) {
      openair_abort(paste0("API key is missing. Set OPENAI_API_KEY in your ",
        "~/.Renviron file (or call openai_api_key() for this session)."),
        class = "openair_missing_key")
    }
    return("")
  }
  if (url_scheme(endpoint) %in% c("http", "") && !is_local_host(host) &&
      !host %in% OpenAIR_state$insecure_hosts) {
    OpenAIR_state$insecure_hosts <- c(OpenAIR_state$insecure_hosts, host)
    warning(structure(
      class = c("openair_insecure_url", "warning", "condition"),
      list(message = paste0("OPENAI_BASE_URL uses plain http (or no ",
        "scheme, which is sent as http): your API key ",
        "is sent unencrypted to ", host, ". Use https unless the network ",
        "is trusted. (Shown once per host and session.)"),
        call = NULL)
    ))
  }
  api_key
}
