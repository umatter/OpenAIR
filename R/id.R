#' Extract ID from OpenAI API response
#'
#' This function extracts the ID from the parsed HTTP response of an API call
#' to the OpenAI chat completions endpoint.
#'
#' @param response a list object representing the HTTP response
#' @return a character string representing the ID from the response
#'
#' @author Ulrich Matter umatter@protonmail.com
#' @examples
#' # A hand-built response, shaped like the list chat_completion() returns
#' response <- list(id = "chatcmpl-123", object = "chat.completion",
#'   created = 1700000000, model = "gpt-4o-mini",
#'   usage = list(prompt_tokens = 5, completion_tokens = 3, total_tokens = 8),
#'   choices = data.frame(index = 0))
#' response$choices$message <- data.frame(role = "assistant", content = "Hi!")
#' id(response)
#' @export
#'
#'
id <- function(response) {
  # Check if the response is a list
  if (!is.list(response)) {
    stop("Invalid response format. Expected list object.")
  }

  # Extract the ID from the response
  id <- response$id

  # Check if the ID is a character string
  if (!is.character(id)) {
    stop("Invalid response format. ID must be a character string.")
  }

  # Return the ID
  return(id)
}
