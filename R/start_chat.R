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
#' @param chatlog_id A single non-empty character string, the ID of this
#' conversation (or a chatlog, whose id is used). Per default, a new id is
#' made up that no stored chatlog uses, of the form
#' `".chatlog_<date and time>_<number>"`.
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
#' # set_chatlog() does the same
#' cl <- set_chatlog(initial_content = "Welcome to our chat!")
#' is_chatlog(cl)
#'
#' @export
start_chat <- function(initial_role = "system",
  initial_content = "You are a helpful assistant.", show = FALSE,
  chatlog_id = NULL){

  cl <- set_chatlog(initial_role = initial_role,
    initial_content = initial_content, chatlog_id = chatlog_id)

  if (show == TRUE) {
    # Open current chatlog
    utils::View(cl@messages,
                title = paste0("Current chat (ID: ",
                               cl@chatlog_id,
                               ")"))
  }

  return(cl)
}

#' @description
#' `set_chatlog()` is the same without the `show` argument (its third
#' argument is `chatlog_id`); both remain for compatibility.
#' @rdname start_chat
#' @export
set_chatlog <- function(initial_role = "system",
  initial_content = "You are a helpful assistant.", chatlog_id = NULL) {

  # Create a new data frame with the initial system message
  msgs <- data.frame(role = initial_role,
                     content = initial_content)

  # Create the id of the current chat: unique, even for logs created in the
  # same second (CORE-8)
  if (is.null(chatlog_id)) {
    chatlog_id <- new_chatlog_id()
  } else {
    # the ids get_chatlog() and delete_chatlog() accept, nothing else
    chatlog_id <- chatlog_key(chatlog_id)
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
# per-session counter, checked against OpenAIR_env (CORE-8). `time` is an
# argument so a test can build a known id.
new_chatlog_id <- function(time = Sys.time()) {
  repeat {
    count <- (if (is.null(OpenAIR_state$chatlog_counter)) 0L else
      OpenAIR_state$chatlog_counter) + 1L
    OpenAIR_state$chatlog_counter <- count
    id <- paste0(".chatlog_", format(time, "%Y%m%d%H%M%S"), "_", count)
    if (!exists(id, envir = OpenAIR_env, inherits = FALSE)) {
      return(id)
    }
  }
}
