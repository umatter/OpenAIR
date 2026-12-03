#' Add data to a chat log
#'
#' This function appends messages to a chat log stored in the package's
#' private chat environment. The messages are given either as a data.frame
#' with the columns `role` and `content`, or as a chatlog object.
#'
#' @param msgs A data.frame with the columns `role` and `content`, or a
#' chatlog object, holding the messages to be added.
#' @param chatlog_id The id of the stored chatlog to add `msgs` to. Required
#' when `msgs` is a data.frame.
#'
#' @details
#' Only the \code{role} and \code{content} columns are kept, as character:
#' any other column (e.g. \code{refusal} or \code{annotations} from an API
#' response) is dropped, so it is never sent back to the API.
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
#' @export
add_to_chatlog <- function(msgs, chatlog_id = NULL) {

  if (is.data.frame(msgs) & !is.null(chatlog_id)) {

    # make sure latest state of log is used
    current <- get_chatlog(chatlog_id)
    # update the chatlog
    current <- append_messages(current, msgs)
    assign(chatlog_id, current, envir = OpenAIR_env)

    return(current)
  }

  if (is_chatlog(msgs)){

    # make sure latest state of log is used
    current <- get_chatlog(msgs@chatlog_id)
    # update the chatlog
    current <- append_messages(current, msgs@messages)
    assign(chatlog_id, current, envir = OpenAIR_env)

    return(current)

  }
}
