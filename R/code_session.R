# Internal helpers of the interactive code sessions write_code() and
# edit_code() (HELP-7, HELP-10, HELP-14). Not exported.

# Stop unless the session is interactive: both functions read their
# instructions from the console (HELP-7).
check_interactive <- function(fun) {
  if (!is_interactive()) {
    cli::cli_abort(c(
      "{.fn {fun}} is interactive: it reads your instructions from the console.",
      "i" = "Use {.fn chat_completion} or {.fn chat} in scripts."),
      class = "openair_not_interactive", call = NULL)
  }
  invisible(TRUE)
}

# Show a file in the RStudio editor, if RStudio is running; otherwise do
# nothing (HELP-7).
open_in_rstudio <- function(path) {
  if (file.exists(path) && rstudioapi::isAvailable()) {
    rstudioapi::navigateToFile(path)
  }
  invisible(path)
}

# The default chatlog id of a code session: one session per file, keyed by
# the file's normalized path (HELP-10). The directory is normalized and the
# file name appended, so the id is the same before and after the file exists
# and for relative and absolute paths.
code_session_id <- function(filename) {
  path <- file.path(normalizePath(dirname(filename), mustWork = FALSE),
    basename(filename))
  paste0(".__CODEFILE__", path)
}

# Send `message` as the next user turn of session `chatlog_id` and return the
# response. Transactional like chat() (CORE-3): the request is built from a
# local copy of the session (a fresh one if absent), and the user message and
# the assistant reply are stored together only once a complete reply has
# arrived (HELP-14); a failed or truncated request leaves the session as it
# was.
code_session_request <- function(message, chatlog_id, ...) {
  if (!exists(chatlog_id, envir = OpenAIR_env, inherits = FALSE)) {
    cl <- new_chatlog(chatlog_id)
  } else {
    cl <- get_chatlog(chatlog_id)
  }
  cl <- append_messages(cl,
    initialize_messages(initial_role = "user", initial_content = message))

  resp <- chat_completion(cl, ...)

  # a truncated or filtered reply is never written to the file (HELP-9)
  check_finish_reason(resp, action = "error")
  commit_chatlog(append_messages(cl, chat_reply(resp)), chatlog_id)
  resp
}
