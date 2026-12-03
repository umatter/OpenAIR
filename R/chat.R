#' Start or continue a chat conversation
#'
#' This function starts or continues a chat conversation by adding the user's
#' message to the conversation.
#' If the conversation does not exist, a new one will be initiated. The response
#' can be displayed in the console, returned as a character string, or
#' returned as the full response object of the API (see [chat_completion()]).
#'
#' @param message A character string representing the message to be added to the
#' chat conversation.
#' @param chatlog_id A character string representing the ID of the chat
#' conversation to start or continue. Default is `".__CURRENTCHAT__"`.
#' @param output A character string indicating the output format of the
#' response. Default is "message_to_console". Valid options are 
#' "message_to_console", "message", or "response_object".
#' @param ... Additional arguments to pass to the chat_completion() function.
#' \code{chat()} keeps one reply per turn, so \code{n} other than 1 stops
#' with an error before any request; use \code{\link{chat_completion}} for
#' several completions.
#' @author Ulrich Matter umatter@protonmail.com
#'
#' @details The request is built from a copy of the stored conversation. The
#' user message and the reply are stored together, and only once a valid reply
#' has arrived: if the request fails (an \code{openair_error} from
#' \code{\link{chat_completion}}), the stored conversation is left exactly as
#' it was, and a new conversation is not created.
#'
#' Only the \code{role} and \code{content} of each message are stored, so
#' extra fields of a response (\code{refusal}, \code{annotations}, ...) are
#' never sent back to the API. A reply without text content (e.g. a function
#' call or a refusal) gives a warning and is stored as an empty string
#' \code{""}, so user and assistant messages keep alternating;
#' \code{output = "message"} then returns \code{""}. Use
#' \code{output = "response_object"} or \code{\link{chat_completion}} to see
#' the full response.
#'
#' @return Depending on the value of the 'output' argument, this function
#' returns one of the following:
#' * "message_to_console" (default): the response text is printed to the
#'   console, and `NULL` is returned invisibly.
#' * "message": the response text as a character string.
#' * "response_object": the full response object (see [chat_completion()]).
#'
#' @examples
#' \dontrun{
#' # Start a new chat and print the response to the console
#' chat("What's the weather like today?")
#'
#' # Continue the chat, but return the response as a character vector
#' response_text <- chat("What about tomorrow's weather?", output = "message")
#' }
#' @export


chat <- function(message, chatlog_id = ".__CURRENTCHAT__", 
  output = "message_to_console", ...) {

  # check input validity
  if (!output %in% c("message_to_console", "message", "response_object")) {
    stop(paste0("Argument output needs to be one of 'message_to_console', ",
      "'message', or 'response_object"))
  }

  # one reply per turn (CORE-6)
  check_single_completion("chat", list(...)[["n"]])

  # build the request from a local copy of the log; the stored log is only
  # replaced once a valid reply has arrived, so a failed request leaves it
  # exactly as it was (CORE-3)
  if (!exists(chatlog_id, envir = OpenAIR_env, inherits = FALSE)) {
    cl <- new_chatlog(chatlog_id)
  } else {
    cl <- get_chatlog(chatlog_id)
  }
  cl <- append_messages(cl,
    initialize_messages(initial_role = "user", initial_content = message))

  resp <- chat_completion(cl, ...)
  reply <- chat_reply(resp)

  # commit user message and reply together
  commit_chatlog(append_messages(cl, reply), chatlog_id)

  if (output == "message_to_console") {
    # show response message in console
    # (verbatim: the reply is never interpreted as cli/glue markup)
    resp_parts <-  parse_response(reply$content)

    for (i in seq_along(resp_parts)) {
      part <- resp_parts[[i]]
      if (part$type == "text") {
        cli::cli_verbatim(part$content)
        cli::cli_text()
      } else {
        cli::cli_code(part$content)
        cli::cli_text()
      }
    }
  }

  if (output == "message") {
    return(reply$content)
  }

  if (output == "response_object") {
    # return full response object
    return(resp)
  }
}
