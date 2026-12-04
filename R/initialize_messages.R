#' Initialize a new messages object for OpenAI API chat completions
#'
#' This function initializes a new messages object, a data frame of messages
#' as sent to the chat completions endpoint by [chat_completion()]. By
#' default, it holds a single system message with the content "You are a
#' helpful assistant."; set `initial_role` and `initial_content` for another
#' message.
#'
#' @param initial_role A character string, the role of the message (default
#' `"system"`; the API also accepts `"user"`, `"assistant"` and others).
#' @param initial_content A character string, the content of the message.
#'
#' @return A data frame with one row and the character columns `role` and
#' `content`.
#' @author Ulrich Matter umatter@protonmail.com
#' @examples
#' initialize_messages()
#' initialize_messages(initial_content = "You answer in one sentence.")
#' initialize_messages("user", "Hello! How can I assist you today?")
#'
#' @keywords internal
#' @noRd

initialize_messages <- function(initial_role = "system",
  initial_content = "You are a helpful assistant.") {
  # Create a new data frame with the message
  messages <- data.frame(role = initial_role,
                         content = initial_content)

  # Return the resulting data frame
  return(messages)
}
