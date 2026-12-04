
#' Clear a chat log
#'
#' This function clears a chat log, leaving only the initial (system) message.
#'
#' @param chatlog_id character string indicating the name of the chat log to
#'   clear. Default is `".__CURRENTCHAT__"`, the log of [chat()].
#' @return The cleared chatlog object, invisibly. It is also stored under
#'   `chatlog_id`.
#' @author Ulrich Matter umatter@protonmail.com
#' @export
#' @examples
#' start_chat(initial_content = "You are terse.", chatlog_id = "demo")
#' add_to_chatlog(data.frame(role = c("user", "assistant"),
#'   content = c("Hi", "Hello.")), chatlog_id = "demo")
#' cleared <- clear_chatlog("demo")
#' cleared@messages
clear_chatlog <- function(chatlog_id = ".__CURRENTCHAT__") {
  # get the current chatlog
  current <- get_chatlog(chatlog_id)
  # remove all but the initial (system) message
  current@messages <- current@messages[1, ]
  assign(chatlog_id, current, envir = OpenAIR_env)
  invisible(current)
}
