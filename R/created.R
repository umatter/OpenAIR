#' Extract Created DateTime from OpenAI API response
#'
#' This function extracts the date-time string of when the response was created
#' from the parsed HTTP response of an API call to the
#' OpenAI chat completions endpoint.
#'
#' @param response a list object representing the HTTP response
#' @return A `POSIXct` date-time in UTC, the time the response was created.
#'
#' @author Ulrich Matter umatter@protonmail.com
#' @examples
#' # A hand-built response, shaped like the list chat_completion() returns
#' response <- list(id = "chatcmpl-123", object = "chat.completion",
#'   created = 1700000000, model = "gpt-4o-mini",
#'   usage = list(prompt_tokens = 5, completion_tokens = 3, total_tokens = 8),
#'   choices = data.frame(index = 0))
#' response$choices$message <- data.frame(role = "assistant", content = "Hi!")
#' created(response)
#' @export
#'
created <- function(response) {
  # Check if the response is a list
  if (!is.list(response)) {
    stop("Invalid response format. Expected list object.")
  }

  # Seconds since the epoch: an integer, or a double after 2038 or when a
  # provider sends a float (CORE-13)
  datetime <- response$created
  if (!is.numeric(datetime) || length(datetime) != 1 || is.na(datetime)) {
    stop("Invalid response format. created must be a number (seconds since ",
      "1970-01-01).", call. = FALSE)
  }
  # a UTC date-time, in base R (PKG-1)
  as.POSIXct(datetime, origin = "1970-01-01", tz = "UTC")
}
