#' Set up a new chatlog
#'
#' This function sets up a new chatlog object for a conversation.
#'
#' @param initial_role A character string, the role of the initial message
#' (default `"system"`).
#' @param initial_content A character string, the content of the initial
#' message.
#' @param chatlog_id A character string representing the ID of this
#' conversation. Per default, a new id is made up that no stored chatlog
#' uses, of the form `".chatlog_<date and time>_<number>"`.
#' @return A new chatlog object, also stored under its `chatlog_id`.
#' @export
#' @examples
#' cl <- set_chatlog(initial_content = "Welcome to our chat!")
#' is_chatlog(cl)
#' cl@messages
set_chatlog <- function(initial_role="system", 
  initial_content = "You are a helpful assistant.", chatlog_id=NULL) {

  # Create a new data frame with the initial system message
  msgs <- data.frame(role = initial_role,
                     content = initial_content)

  # Create the id of the current chat: unique, even for logs created in the
  # same second (CORE-8)
  if (is.null(chatlog_id)) {
    chatlog_id <- new_chatlog_id()
  }

  # Create a new chatlog object
  chatlog <- new("chatlog", 
                 messages = msgs, 
                 chatlog_id = chatlog_id)

  # Prepare chat environment, store chatlog object there
  assign(chatlog_id, chatlog, envir=OpenAIR_env)

  return(chatlog)
}

# A chatlog id that no stored chatlog uses: the time to the second plus a
# per-session counter, checked against OpenAIR_env (CORE-8).
new_chatlog_id <- function() {
  repeat {
    count <- (if (is.null(OpenAIR_state$chatlog_counter)) 0L else
      OpenAIR_state$chatlog_counter) + 1L
    OpenAIR_state$chatlog_counter <- count
    id <- paste0(".chatlog_", format(Sys.time(), "%Y%m%d%H%M%S"), "_", count)
    if (!exists(id, envir = OpenAIR_env, inherits = FALSE)) {
      return(id)
    }
  }
}
