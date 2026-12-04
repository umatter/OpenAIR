#' Send a message in the current chat and assign the response to a variable
#'
#' This operator sends a message in the current conversation of [chat()]
#' (the chatlog `".__CURRENTCHAT__"`) and returns the response in the
#' specified output format.
#'
#' @param message A character string containing the message to be sent.
#' @param output A character string specifying the output format, the right-hand
#' side of the operator: "message_to_console", "message", or
#' "response_object".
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
  # send the message and return the response
  chat(message = message, output = output)
}
