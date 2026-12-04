# Internal conditions and response checks (CORE-1, HELP-9). Not exported.
#
# Every error the package raises about a request or a reply inherits from
# "openair_error", so callers can catch them all with
# tryCatch(..., openair_error = function(e) ...).

# Raise an error condition of class c(class, "openair_error", "error",
# "condition") carrying the named fields in `...`.
openair_abort <- function(message, class, ...) {
  stop(structure(
    class = c(class, "openair_error", "error", "condition"),
    list(message = message, call = NULL, ...)
  ))
}

# Raise "openair_api_error" for an httr2 response with an error status. The
# fields status, type, code and api_message are taken from the JSON body's
# error object when there is one; a body that is not JSON (e.g. a proxy's HTML
# page) leaves type and code NA and api_message the HTTP reason phrase (or
# "HTTP <status>" for a status without one, such as Cloudflare's 520). It is
# also used for a 2xx body holding an error object.
abort_api_error <- function(response) {
  status <- as.integer(httr2::resp_status(response))
  text <- response_text(response)
  body <- tryCatch(jsonlite::fromJSON(text, simplifyVector = FALSE),
    error = function(e) NULL)
  err <- if (is.list(body)) body$error else NULL

  scalar <- function(x) {
    if (is.null(x) || length(x) != 1 || is.na(x) || !nzchar(x)) {
      NA_character_
    } else {
      as.character(x)
    }
  }
  if (is.list(err)) {
    type <- scalar(err$type)
    code <- scalar(err$code)
    api_message <- scalar(err$message)
  } else {
    # some providers send the error as a bare string
    type <- NA_character_
    code <- NA_character_
    api_message <- scalar(if (is.character(err)) err else NULL)
  }
  if (is.na(api_message)) {
    api_message <- httr2::resp_status_desc(response)
    if (is.na(api_message) || status < 400) {
      api_message <- paste("HTTP", status)
    }
  }

  label <- if (!is.na(code)) code else type
  openair_abort(
    paste0("OpenAI API error ", status,
      if (!is.na(label)) paste0(" (", label, ")"), ": ", api_message),
    class = "openair_api_error",
    status = status, type = type, code = code, api_message = api_message
  )
}

# Raise "openair_network_error" for a transport failure (DNS, refused
# connection, timeout). httr2 reports it as "Failed to perform HTTP request."
# with curl's error as its parent; the message is curl's, and the httr2
# condition is kept in `parent`.
abort_network_error <- function(error) {
  cause <- error$parent
  message <- if (inherits(cause, "condition")) {
    conditionMessage(cause)
  } else {
    conditionMessage(error)
  }
  openair_abort(message, class = "openair_network_error", parent = error)
}

# Check a response's finish_reason (HELP-9).
#
# "length" (the reply hit max_completion_tokens, max_tokens or the context
# window) and "content_filter" (the provider withheld or cut the reply) mean
# the reply is incomplete. With action = "warn" (chat()) a warning names the
# reason. With action = "error" (every helper that writes files or returns
# converted code) an "openair_incomplete_response" error is raised instead,
# so a truncated reply is never written or returned; a reply without text
# content is refused the same way. The error carries `finish_reason` and the
# reply text in `output`. Returns `resp` invisibly when it passes.
check_finish_reason <- function(resp, action = c("warn", "error")) {
  action <- match.arg(action)
  choices <- if (is.list(resp)) resp$choices else NULL
  reasons <- if (is.list(choices)) choices$finish_reason else NULL
  reasons <- as.character(reasons)
  bad <- unique(reasons[!is.na(reasons) &
    reasons %in% c("length", "content_filter")])

  content <- if (is.list(choices) && is.list(choices$message)) {
    choices$message$content
  } else {
    NULL
  }
  no_content <- action == "error" &&
    (is.null(content) || length(content) == 0 || all(is.na(content)))

  if (length(bad) == 0 && !no_content) {
    return(invisible(resp))
  }

  explain <- c(
    length = paste0("it hit the max_completion_tokens or max_tokens limit, ",
      "or the model's context length"),
    content_filter = "the provider's content filter withheld or cut it"
  )
  if (length(bad) > 0) {
    reason <- bad[1]
    why <- paste0("The model's reply is incomplete (finish_reason \"", reason,
      "\": ", explain[[reason]], ")")
  } else {
    reason <- if (length(reasons) > 0) reasons[1] else NA_character_
    why <- paste0("The model's reply has no text content (finish_reason \"",
      reason, "\")")
  }

  if (action == "warn") {
    warning(structure(
      class = c("openair_incomplete_response_warning", "warning",
        "condition"),
      list(message = paste0(why, "."), call = NULL, finish_reason = reason)
    ))
    return(invisible(resp))
  }
  openair_abort(
    paste0(why, "; it was not used and nothing was written. ",
      "The reply is in the `output` field of this error."),
    class = "openair_incomplete_response",
    finish_reason = reason,
    output = if (is.null(content)) NA_character_ else as.character(content)
  )
}
