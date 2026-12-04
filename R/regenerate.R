#' Regenerate the last response in an ongoing chat
#'
#' This function replaces the last response in a chatlog with a newly
#' generated one. The output can be displayed as a message in the console,
#' returned as a message, or returned as a response object.
#'
#' The last message of the chatlog must be an assistant reply; otherwise
#' \code{regenerate()} stops. The new reply is requested without that last
#' reply, and the stored chatlog is only changed once a valid new reply has
#' arrived: if the request fails, the old reply is kept.
#'
#' @param chatlog_id A character string specifying the ID of the chatlog
#' (default: `".__CURRENTCHAT__"`)
#' @param output A character string specifying the output format. Options are
#' 'message_to_console', 'message', or 'response_object'
#' (default: 'message_to_console')
#' @param ... Additional arguments to pass to the chat_completion() function.
#' As in \code{\link{chat}}, \code{n} other than 1 stops with an error.
#' @return If output is 'message_to_console', the function prints the reply to
#' the console as a message and returns `NULL` invisibly. If output is
#' 'message', the function returns a character string containing the reply. If
#' output is 'response_object', the function returns the full response object.
#' @export
#' @examples
#' \dontrun{
#' # Start a chat under the id "demo"
#' chat("Hello, how are you?", chatlog_id = "demo")
#'
#' # Regenerate the last reply and display it in the console
#' regenerate("demo")
#'
#' # Regenerate the last reply and return it as a character string
#' reply <- regenerate("demo", output = "message")
#'
#' # Regenerate the last reply and return the full response object
#' response_object <- regenerate("demo", output = "response_object")
#'
#' # Without an id, regenerate() works on the conversation of chat()
#' chat("Tell me a joke.")
#' regenerate()
#' }
regenerate <- function(chatlog_id = ".__CURRENTCHAT__", 
  output = "message_to_console", ...) {

  # check input validity
  if (!output %in% c("message_to_console", "message", "response_object")) {
    stop("Argument output needs to be one of 'message_to_console', 'message', ",
      "or 'response_object'")
  }
  # one reply per turn (CORE-6)
  check_single_completion("regenerate", list(...)[["n"]])

  # check if chat is ongoing
  if (!exists(chatlog_id, envir = OpenAIR_env, inherits = FALSE)) {
    stop("No chatlog found. Please start a new chat with chat() first.")
  }
  cl <- get_chatlog(chatlog_id)

  # only an assistant reply can be regenerated (CORE-2)
  n_msgs <- nrow(cl@messages)
  if (n_msgs == 0 || !identical(cl@messages$role[n_msgs], "assistant")) {
    stop("The last message in chatlog '", chatlog_id, "' is not an ",
      "assistant reply; there is nothing to regenerate.", call. = FALSE)
  }

  # drop the last reply in a local copy only; the stored log is replaced
  # once a valid new reply has arrived, so a failure leaves it unchanged
  cl@messages <- cl@messages[-n_msgs, , drop = FALSE]
  resp <- chat_completion(cl, ...)
  reply <- chat_reply(resp)
  commit_chatlog(append_messages(cl, reply), chatlog_id)

  if (output == "message_to_console") {
    # show response message in console
    return(message(reply$content))
  }

  if (output == "message") {

    return(reply$content)

  }

  if (output == "response_object") {
    # return full response object
    return(resp)
  }
}
