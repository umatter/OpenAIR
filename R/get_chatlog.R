#' Get a stored chatlog
#'
#' This function returns a stored chatlog: by default the conversation of
#' [chat()], or the one stored under an id. [list_chatlogs()] lists the ids.
#'
#' @param x either a chatlog object, or a character string representing the id
#' of a chatlog (the default is `".__CURRENTCHAT__"`, the current log of the
#' chat()-function)
#' @return a chatlog object
#'
#' @section Errors:
#' An id under which no chatlog is stored raises an error of class
#' `c("openair_chatlog_not_found", "openair_error", "error", "condition")`
#' that names the stored ids, with the unknown id in its `chatlog_id` field.
#'
#' @author Ulrich Matter umatter@protonmail.com
#' @seealso [list_chatlogs()], [delete_chatlog()], [clear_chatlog()]
#' @examples
#' start_chat(initial_content = "You answer in one sentence.",
#'   chatlog_id = "demo")
#' get_chatlog("demo")
#'
#' @export
get_chatlog <- function(x = ".__CURRENTCHAT__") {
  chatlog_id <- chatlog_key(x)
  check_chatlog_exists(chatlog_id)
  get(chatlog_id, envir = OpenAIR_env, inherits = FALSE)
}

#' List the stored chatlogs
#'
#' This function lists the ids of every chatlog stored in the package's
#' private chat environment, including the conversation of [chat()]
#' (`".__CURRENTCHAT__"`) and those of [write_code()] and [edit_code()], whose
#' ids start with a dot.
#'
#' @return A sorted character vector of chatlog ids (`character(0)` if none
#' is stored).
#' @seealso [get_chatlog()], [delete_chatlog()]
#' @examples
#' start_chat(chatlog_id = "demo")
#' list_chatlogs()
#' @export
list_chatlogs <- function() {
  ids <- ls(envir = OpenAIR_env, all.names = TRUE, sorted = FALSE)
  keep <- vapply(ids, function(id) is_chatlog(get(id, envir = OpenAIR_env)),
    logical(1))
  sort(ids[keep])
}

#' Delete a stored chatlog
#'
#' This function removes a chatlog from the package's private chat
#' environment, so the conversation is gone. To keep the system message and
#' start over, use [clear_chatlog()] instead.
#'
#' @param chatlog_id The id of a stored chatlog, or a chatlog object. There
#' is no default: give `".__CURRENTCHAT__"` to delete the conversation of
#' [chat()].
#' @return The deleted chatlog, invisibly.
#' @section Errors:
#' An id under which no chatlog is stored raises an
#' `openair_chatlog_not_found` error, as in [get_chatlog()].
#' @seealso [list_chatlogs()], [clear_chatlog()]
#' @examples
#' start_chat(chatlog_id = "demo")
#' delete_chatlog("demo")
#' "demo" %in% list_chatlogs()
#' @export
delete_chatlog <- function(chatlog_id) {
  # the argument is named like those of clear_chatlog(), chat() and
  # regenerate() (DESIGN-4)
  chatlog_id <- chatlog_key(chatlog_id)
  cl <- get_chatlog(chatlog_id)
  rm(list = chatlog_id, envir = OpenAIR_env)
  invisible(cl)
}

# The id a chatlog object or an id string stands for.
chatlog_key <- function(x) {
  if (is_chatlog(x)) {
    x <- x@chatlog_id
  }
  if (!is.character(x) || length(x) != 1 || is.na(x) || !nzchar(x)) {
    stop("A chatlog id must be a single non-empty character string.",
      call. = FALSE)
  }
  x
}

# Stop with "openair_chatlog_not_found", naming the stored ids, unless a
# chatlog is stored under `chatlog_id` (CORE-10).
check_chatlog_exists <- function(chatlog_id) {
  if (exists(chatlog_id, envir = OpenAIR_env, inherits = FALSE) &&
      is_chatlog(get(chatlog_id, envir = OpenAIR_env))) {
    return(invisible(TRUE))
  }
  ids <- list_chatlogs()
  stored <- if (length(ids) == 0) {
    "No chatlogs are stored."
  } else {
    paste0("Stored chatlogs: ", paste0("\"", ids, "\"", collapse = ", "),
      ".")
  }
  openair_abort(
    paste0("No chatlog with the id \"", chatlog_id, "\". ", stored,
      " Start one with start_chat() or chat()."),
    class = "openair_chatlog_not_found", chatlog_id = chatlog_id)
}
