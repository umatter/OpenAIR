#' Check if the provided string is in valid JSON format.
#'
#' The string is judged as JSON text only: a file path or URL is never read.
#'
#' @param input_string A character string to be checked for JSON format. A
#'   character vector with more than one element is treated as the lines of
#'   one text. Windows (CRLF) line endings are accepted.
#'
#' @return A single `TRUE` if the input is valid JSON, otherwise `FALSE`.
#'   Non-character input, `NA` elements and empty or blank strings return
#'   `FALSE`.
#'
#' @author Ulrich Matter umatter@protonmail.com
#'
#' @examples
#' is_json('{"name": "John", "age": 30}')
#' # TRUE
#'
#' is_json('{"name": "John", age: 30}')
#' # FALSE
#'
#' is_json('')
#' # FALSE
#' @export
is_json <- function(input_string) {
  # one string from non-blank text without NAs, else FALSE (TEXT-14)
  text <- predicate_text(input_string)
  if (is.null(text)) {
    return(FALSE)
  }

  # validate() parses the string itself; fromJSON() would read a path or URL
  isTRUE(as.vector(jsonlite::validate(text)))
}
