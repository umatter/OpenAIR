
#' Clear a chat log
#'
#' This function clears a chat log, leaving only its system messages (none,
#' if it has none). To remove the log altogether, use [delete_chatlog()].
#'
#' @param chatlog_id character string indicating the name of the chat log to
#'   clear, or a chatlog object. Default is `".__CURRENTCHAT__"`, the log of
#'   [chat()].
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
  # an id or a chatlog object, as in delete_chatlog()
  chatlog_id <- chatlog_key(chatlog_id)
  # get the current chatlog
  current <- get_chatlog(chatlog_id)
  # keep the system messages only: an empty log stays empty, and a first
  # message that is not a system message is not kept (CORE-10)
  system <- current@messages$role %in% "system"
  current@messages <- current@messages[system, , drop = FALSE]
  rownames(current@messages) <- NULL
  assign(chatlog_id, current, envir = OpenAIR_env)
  invisible(current)
}
