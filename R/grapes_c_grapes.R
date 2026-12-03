#' Send a message in the current chat and assign the response to a variable
#'
#' This operator sends a message in the current conversation of [chat()]
#' (the chatlog `".__CURRENTCHAT__"`) and returns the response in the
#' specified output format.
#'
#' The operator always uses the current conversation and the default request
#' settings (the model in `OPENAI_MODEL`, or the package default). To use
#' another chatlog or pass arguments such as `model` or `temperature`, call
#' [chat()] instead, e.g. `chat(message, chatlog_id = "demo", output =
#' "message", model = "gpt-5.4")`.
#'
#' @param message A character string containing the message to be sent.
#' @param output A character string specifying the output format, the right-hand
#' side of the operator: "message_to_console", "message", or
#' "response_object". An operator has no default for its right-hand side:
#' give one of the three, or `NULL` for "message_to_console".
#'
#' @return Depending on the value of the 'output' argument, this function
#' returns one of the following:
#' * "message_to_console": the response text is printed to the console, and
#'   `NULL` is returned invisibly.
#' * "message": the response text as a character string.
#' * "response_object": the full response object (see [chat_completion()]).
#'
#' @author Ulrich Matter umatter@protonmail.com
#' @export
#'
#' @examples
#' \dontrun{
#' # Send a message and assign the response to a variable
#' response_var <- "Hello!" %c% "message"
#'
#' # Print the response
#' print(response_var)
#'
#' # Send a message and return the full response object
#' response_obj <- "Hello!" %c% "response_object"
#'
#' # Print the response
#' print(response_obj)
#'}
`%c%` <- function(message, output) {
  # send the message in the current chat; chat() checks `output` and takes
  # NULL as "message_to_console" (CORE-16)
  chat(message = message, output = output)
}
