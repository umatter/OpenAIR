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

# Append messages to a (local) chatlog object without storing it.
append_messages <- function(cl, msgs) {
  cl@messages <- dplyr::bind_rows(cl@messages, msgs)
  cl
}

# Store a chatlog in OpenAIR_env under chatlog_id: the one commit point of
# chat() and regenerate(), reached only after a successful, valid response.
commit_chatlog <- function(cl, chatlog_id) {
  assign(chatlog_id, cl, envir = OpenAIR_env)
  invisible(cl)
}

# The assistant reply of a chat response, ready to be stored in a chatlog.
# Stops with "openair_invalid_response" if the response holds no message, so
# nothing is committed.
chat_reply <- function(resp) {
  msgs <- tryCatch(messages(resp), error = function(e) NULL)
  if (!is.data.frame(msgs) || nrow(msgs) < 1) {
    openair_abort(
      "The API response holds no message; the chatlog was not changed.",
      class = "openair_invalid_response")
  }
  msgs
}
