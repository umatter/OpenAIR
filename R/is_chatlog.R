#' Determine if an object is a chatlog
#'
#' This function checks if an object is a chatlog: an S4 object of class
#' `chatlog` or of a class that extends it.
#'
#' @param object An R object to check
#' @return `TRUE` if the object is a chatlog, `FALSE` otherwise
#' @author Ulrich Matter umatter@protonmail.com
#' @export
#' @examples
#' is_chatlog("Hello, World!")
#' # [1] FALSE
#'
#' chat <- new("chatlog")
#' is_chatlog(chat)
#' # [1] TRUE
is_chatlog <- function(object) {
  # an S4 test, so subclasses count and an S3 list classed "chatlog" does not
  # (CORE-17)
  isS4(object) && methods::is(object, "chatlog")
}
