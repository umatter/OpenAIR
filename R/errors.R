# Internal conditions and response checks (CORE-1). Not exported.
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

# Raise "openair_api_error" for a non-2xx httr response. The fields status,
# type, code and api_message are taken from the JSON body's error object when
# there is one; a body that is not JSON (e.g. a proxy's HTML page) leaves type
# and code NA and api_message the HTTP reason phrase.
abort_api_error <- function(response) {
  status <- as.integer(httr::status_code(response))
  text <- tryCatch(httr::content(response, "text", encoding = "UTF-8"),
    error = function(e) "")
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
    api_message <- httr::http_status(status)$reason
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
# connection, timeout), keeping the original message and condition.
abort_network_error <- function(error) {
  openair_abort(conditionMessage(error), class = "openair_network_error",
    parent = error)
}
