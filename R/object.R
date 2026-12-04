#' Extract object information from OpenAI API response
#'
#' This function extracts the object data from the parsed HTTP response of an
#' API call to the OpenAI chat completions endpoint (provides information about
#' the endpoint).
#'
#' @param response a list object representing the HTTP response
#' @return A character string, the object type of the response
#' (`"chat.completion"` for the chat completions endpoint).
#' @author Ulrich Matter umatter@protonmail.com
#' @examples
#' # A hand-built response, shaped like the list chat_completion() returns
#' response <- list(id = "chatcmpl-123", object = "chat.completion",
#'   created = 1700000000, model = "gpt-4o-mini",
#'   usage = list(prompt_tokens = 5, completion_tokens = 3, total_tokens = 8),
#'   choices = data.frame(index = 0))
#' response$choices$message <- data.frame(role = "assistant", content = "Hi!")
#' object(response)
#' @export
#'
object <- function(response) {
  # Check if the response is a list
  if (!is.list(response)) {
    stop("Invalid response format. Expected list object.")
  }

  # Extract the object from the response
  object <-  response$object

  # Check if the object is a character string
  if (!is.character(object)) {
    stop("Invalid response format. object must be a character string.")
  }

  # Return the object
  return(object)
}
