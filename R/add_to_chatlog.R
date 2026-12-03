#' Add data to a chat log
#'
#' This function appends messages to a chat log stored in the package's
#' private chat environment. The messages are given either as a data.frame
#' with the columns `role` and `content`, or as another chatlog, whose
#' messages are appended in order.
#'
#' @param msgs A data.frame with the columns `role` and `content` holding the
#' messages to be added, or a chatlog object whose messages are added.
#' @param chatlog_id The id of the stored chatlog to add `msgs` to. Required:
#' a chatlog in `msgs` cannot be added to itself.
#'
#' @details
#' Only the \code{role} and \code{content} columns are kept, as character:
#' any other column (e.g. \code{refusal} or \code{annotations} from an API
#' response) is dropped, so it is never sent back to the API. The log stored
#' under `chatlog_id` keeps its id; a chatlog given in `msgs` is not changed.
#'
#' @return The updated chatlog object with the newly added messages.
#' @author Ulrich Matter umatter@protonmail.com
#' @examples
#' # Start a chat log, then add a user message and a reply to it
#' start_chat(chatlog_id = "demo")
#' new_msgs <- data.frame(
#'   role = c("user", "assistant"),
#'   content = c("Hello!", "Hi! How can I help?")
#' )
#' updated <- add_to_chatlog(new_msgs, chatlog_id = "demo")
#' updated@messages
#'
#' # Append one log's messages to another
#' start_chat(initial_content = "You are terse.", chatlog_id = "demo2")
#' add_to_chatlog(get_chatlog("demo"), chatlog_id = "demo2")
#' @export
add_to_chatlog <- function(msgs, chatlog_id = NULL) {
  target <- if (!is.null(chatlog_id)) chatlog_key(chatlog_id)
  if (is_chatlog(msgs)) {
    # a chatlog is appended to another log, never to itself (CORE-7)
    if (is.null(target) || identical(target, msgs@chatlog_id)) {
      stop("A chatlog cannot be added to itself: give `chatlog_id`, the id ",
        "of another stored chatlog to add its messages to.", call. = FALSE)
    }
    msgs <- msgs@messages
  } else if (!is.data.frame(msgs)) {
    stop("`msgs` must be a data.frame with the columns 'role' and ",
      "'content', or a chatlog.", call. = FALSE)
  } else if (is.null(target)) {
    stop("`chatlog_id` is missing: give the id of the stored chatlog to ",
      "add the messages to.", call. = FALSE)
  }

  # the latest stored state of the target log, stored back under its id
  current <- append_messages(get_chatlog(target), msgs)
  assign(target, current, envir = OpenAIR_env)
  current
}
