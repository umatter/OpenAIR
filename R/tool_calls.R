#' Extract the tool calls from an OpenAI API response
#'
#' When a request offers tools (the `tools` argument of [chat_completion()])
#' and the model decides to call one, the reply has no text content and
#' `finish_reason` `"tool_calls"`. This function returns those calls of the
#' first choice, one row per call. Running the tools and sending their
#' results back (as messages with role `"tool"`) is up to you.
#'
#' @param response A list object representing the parsed response of a call
#'   to [chat_completion()].
#' @return A data.frame with the character columns `id` (the call id to quote
#'   in the tool's reply), `type` (`"function"`), `name` (the function's name)
#'   and `arguments` (its arguments as a JSON string, e.g. for
#'   `jsonlite::fromJSON()`), with no rows if the reply calls no tool.
#' @seealso [chat_completion()]
#' @examples
#' # a tool-call reply, parsed as chat_completion() parses it
#' reply <- list(choices = list(list(
#'   index = 0,
#'   message = list(role = "assistant", content = NULL, tool_calls = list(
#'     list(id = "call_1", type = "function", `function` = list(
#'       name = "get_weather", arguments = '{"city": "Bern"}'))
#'   )),
#'   finish_reason = "tool_calls"
#' )))
#' resp <- jsonlite::fromJSON(
#'   jsonlite::toJSON(reply, auto_unbox = TRUE, null = "null"))
#' calls <- tool_calls(resp)
#' calls$name
#' jsonlite::fromJSON(calls$arguments)
#' @export
tool_calls <- function(response) {
  if (!is.list(response)) {
    stop("Invalid response format. Expected list object.")
  }
  none <- data.frame(id = character(0), type = character(0),
    name = character(0), arguments = character(0), stringsAsFactors = FALSE)

  message <- if (is.data.frame(response$choices)) {
    response$choices$message
  }
  if (!is.data.frame(message) || !"tool_calls" %in% names(message) ||
      nrow(message) < 1) {
    return(none)
  }
  calls <- message$tool_calls[[1]]
  if (!is.data.frame(calls) || nrow(calls) == 0) {
    return(none)
  }
  fun <- calls[["function"]]
  column <- function(df, name) {
    if (is.data.frame(df) && name %in% names(df)) {
      as.character(df[[name]])
    } else {
      rep(NA_character_, nrow(calls))
    }
  }
  data.frame(id = column(calls, "id"), type = column(calls, "type"),
    name = column(fun, "name"), arguments = column(fun, "arguments"),
    stringsAsFactors = FALSE)
}
