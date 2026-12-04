#' Check if the provided string is in valid XML format.
#'
#' The string is judged as XML text only: a file path or URL is never read, and
#' nothing is fetched from the network while parsing.
#'
#' @param input_string A character string to be checked for XML format. A
#'   character vector with more than one element is treated as the lines of
#'   one text. Windows (CRLF) line endings are accepted.
#'
#' @return A single `TRUE` if the input is a well-formed XML document,
#'   otherwise `FALSE`. Non-character input, `NA` elements and empty or blank
#'   strings return `FALSE`.
#'
#' @author Ulrich Matter umatter@protonmail.com
#'
#' @examples
#' is_xml('<?xml version="1.0"?><root><element>value</element></root>')
#' # TRUE
#'
#' is_xml('<root><element>value</element></root>')
#' # TRUE (the XML declaration is optional)
#'
#' is_xml('<root><element>value</element></root')
#' # FALSE
#'
#' is_xml('')
#' # FALSE
#' @export
is_xml <- function(input_string) {
  # one string from non-blank text without NAs, else FALSE (TEXT-14)
  text <- predicate_text(input_string)
  if (is.null(text)) {
    return(FALSE)
  }

  # parse the bytes (a character string would be read as a path or URL)
  tryCatch({
    xml2::read_xml(charToRaw(enc2utf8(text)), options = c("NOBLANKS", "NONET"))
    TRUE
  }, error = function(e) {
    FALSE
  })
}
