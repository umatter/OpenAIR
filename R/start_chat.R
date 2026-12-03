
#' Start a new chat session
#'
#' This function starts a new chat session: it creates a chatlog with one
#' initial message (by default the system message "You are a helpful
#' assistant.") and stores it under `chatlog_id`, replacing a chatlog stored
#' there before. Continue the conversation with
#' `chat(..., chatlog_id = chatlog_id)`.
#'
#' @param initial_role A character string, the role of the initial message
#' (default `"system"`).
#' @param initial_content A character string, the content of the initial
#' message.
#' @param show Logical, if TRUE, the current chat log is displayed via View().
#' Default is FALSE.
#' @param chatlog_id A character string representing the ID of this
#' conversation. Per default, a new id is made up that no stored chatlog
#' uses, of the form `".chatlog_<date and time>_<number>"`.
#'
#' @return The new chatlog object (an S4 object of class `chatlog`), whose
#' `chatlog_id` slot holds the id it is stored under.
#'
#' @examples
#' # Start a new chat session with the default system message
#' cl <- start_chat()
#' cl@chatlog_id
#'
#' # Start a named chat session with a custom system message
#' cl <- start_chat(initial_content = "You answer in one sentence.",
#'   chatlog_id = "demo")
#' cl@messages
#'
#'@export
start_chat <- function(initial_role="system",
  initial_content = "You are a helpful assistant.", show = FALSE,
  chatlog_id = NULL){

 cl <- set_chatlog(initial_role = initial_role,
  initial_content = initial_content, chatlog_id)

  if (show == TRUE) {
    # Open current chatlog
    utils::View(cl@messages,
                title = paste0("Current chat (ID: ",
                               cl@chatlog_id,
                               ")"))
  }

  return(cl)
}
