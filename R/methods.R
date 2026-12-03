#' @import methods
NULL

#' Print a chatlog
#'
#' A chatlog prints as its id followed by its messages.
#'
#' @param object A chatlog object.
#' @return `object`, invisibly.
#' @examples
#' start_chat(initial_content = "You answer in one sentence.",
#'   chatlog_id = "demo")
#' @export
setMethod("show", "chatlog", function(object) {
  # S4 objects autoprint through show(), not print() (CORE-9)
  cat("Chatlog ID: ", object@chatlog_id, "\n", sep = "")
  if (nrow(object@messages) == 0) {
    cat("(no messages)\n")
  } else {
    print(object@messages)
  }
  invisible(object)
})
