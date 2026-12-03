# Internal helpers for the stateful chat functions chat() and regenerate().
# Not exported.

# A new chatlog with the default system message, NOT stored in OpenAIR_env
# (chat() stores it only once the first reply has arrived, CORE-3).
new_chatlog <- function(chatlog_id) {
  methods::new("chatlog",
    messages = initialize_messages(initial_role = "system",
      initial_content = "You are a helpful assistant."),
    chatlog_id = chatlog_id)
}

# Keep only the role and content columns of a messages data.frame, as
# character (CORE-4). Anything else a provider sends (refusal, annotations,
# function_call, reasoning_content, ...) is dropped, so it is never stored in
# a chatlog or replayed to the API.
chat_columns <- function(msgs) {
  if (!is.data.frame(msgs) || !all(c("role", "content") %in% names(msgs))) {
    stop("Messages need the columns 'role' and 'content'.", call. = FALSE)
  }
  data.frame(
    role = as.character(msgs$role),
    content = as.character(msgs$content),
    stringsAsFactors = FALSE
  )
}

# Append messages to a (local) chatlog object without storing it. The result
# holds role and content only.
append_messages <- function(cl, msgs) {
  # base rbind: both sides are role/content data.frames (PKG-1)
  cl@messages <- rbind(chat_columns(cl@messages), chat_columns(msgs))
  cl
}

# Store a chatlog in OpenAIR_env under chatlog_id: the one commit point of
# chat() and regenerate(), reached only after a successful, valid response.
commit_chatlog <- function(cl, chatlog_id) {
  assign(chatlog_id, cl, envir = OpenAIR_env)
  invisible(cl)
}

# The assistant reply of a chat response as a role/content data.frame, ready
# to be stored in a chatlog. Stops with "openair_invalid_response" if the
# response holds no message, so nothing is committed. Warns when the reply is
# incomplete (finish_reason "length" or "content_filter"). A reply without text
# content (NA or missing, e.g. a tool-call reply or a refusal) is stored
# as "" with a warning naming the tools or the refusal, so the log keeps its user/assistant alternation and
# rendering it cannot fail (CORE-4).
chat_reply <- function(resp) {
  msgs <- tryCatch(messages(resp), error = function(e) NULL)
  if (!is.data.frame(msgs) || nrow(msgs) < 1) {
    openair_abort(
      "The API response holds no message; the chatlog was not changed.",
      class = "openair_invalid_response")
  }
  # a truncated or filtered reply is kept, with a warning (HELP-9)
  check_finish_reason(resp, action = "warn")

  if (!"role" %in% names(msgs)) {
    msgs$role <- "assistant"
  }
  if (!"content" %in% names(msgs)) {
    msgs$content <- NA_character_
  }

  empty <- is.na(msgs$content)
  if (any(empty)) {
    refusal <- if ("refusal" %in% names(msgs)) msgs$refusal[empty][1] else NA
    reason <- resp$choices$finish_reason[empty][1]
    calls <- tool_calls(resp)
    why <- if (length(refusal) == 1 && !is.na(refusal)) {
      paste0("The model refused: ", refusal)
    } else if (nrow(calls) > 0) {
      # chat() does not run tools (MOD-1)
      paste0("The model's reply holds tool calls (",
        paste(calls$name, collapse = ", "), ") and no text; chat() does ",
        "not run tools")
    } else {
      paste0("The model's reply has no text content (finish_reason \"",
        if (length(reason) == 1) reason else NA, "\")")
    }
    warning(why, ". It is stored in the chatlog as an empty message; use ",
      "chat_completion() to see the full response.", call. = FALSE)
    msgs$content[empty] <- ""
  }
  # one reply per turn (n > 1 is refused before the request, CORE-6)
  chat_columns(msgs)[1, , drop = FALSE]
}

# chat() and regenerate() keep one reply per turn (CORE-6): stop before the
# request if `n` asks for several completions.
check_single_completion <- function(fun, n) {
  if (!is.null(n) && !isTRUE(all.equal(as.numeric(n), 1))) {
    stop(fun, "() supports n = 1; use chat_completion() for several ",
      "completions.", call. = FALSE)
  }
  invisible(TRUE)
}

# Print a reply to the console, the "message_to_console" output of chat() and
# regenerate() (CORE-15): text parts verbatim (never interpreted as cli/glue
# markup, SEC-3), code blocks as code. Returns NULL invisibly.
render_reply <- function(content) {
  for (part in parse_response(content)) {
    if (part$type == "text") {
      cli::cli_verbatim(part$content)
    } else {
      cli::cli_code(part$content)
    }
    cli::cli_text()
  }
  invisible(NULL)
}
