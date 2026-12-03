#' Extract messages from a response object or a chatlog object
#'
#' This function takes a response object or a chatlog object as input and
#' returns the messages. If the input is a response object, the function
#' extracts and returns the messages from the choices. If the input is a
#' chatlog object, the function returns the messages directly.
#'
#' @param x A response object (the list returned by [chat_completion()]) or a
#' chatlog object.
#' @return A data.frame of the messages: for a response, the `message` column
#' of its choices (one row per choice, with columns such as `role` and
#' `content`); for a chatlog, its `role` and `content` messages.
#' @export
#' @examples
#' # Using a response object, here a hand-built one shaped like the parsed
#' # reply of chat_completion()
#' response <- list(choices = data.frame(index = 0))
#' response$choices$message <- data.frame(role = "assistant",
#'   content = "This is a message.")
#' messages(response)
#'
#' # Using a chatlog object
#' cl <- start_chat(chatlog_id = "demo")
#' messages(cl)
#'
#' \dontrun{
#' # Using the stored log of a conversation (needs an API key)
#' chat("Hello, how are you?", chatlog_id = "demo")
#' messages(get_chatlog("demo"))
#' }
messages <- function(x) {
  # Check input format
  if (!is.list(x) & !is_chatlog(x)) {
    stop("Invalid parameter value. Expecting list or chatlog object.")
  }

  if (is_chatlog(x)) {
    return(x@messages)
  }

  # Extract the choices from the x
  choices <- x$choices
  # Check if the choices are a list
  if (!is.list(choices)) {
    stop("Invalid response format. Choices must be a list object.")
  }
  # flatten
  message <- choices$message

  # Return the choices
  return(message)
}
