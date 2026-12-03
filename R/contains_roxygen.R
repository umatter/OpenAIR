#' Check if a text file or character string contains Roxygen2 documentation
#'
#' This function reads a text file or a character string and returns TRUE if it
#' contains Roxygen2 documentation, that is, a line starting with `#'`
#' (indentation allowed).
#'
#' @param input A character string specifying the path to an existing text
#'   file, or the text to be checked for Roxygen2 documentation. A character
#'   vector with more than one element is treated as the lines of one text.
#'   Windows (CRLF) line endings are accepted.
#' @return A single `TRUE` or `FALSE` indicating whether the input contains
#'   Roxygen2 documentation. Non-character input, `NA` elements and empty or
#'   blank strings return `FALSE`.
#' @keywords internal
#' @noRd
#' @examples
#' contains_roxygen("#' Add one\nadd_one <- function(x) x + 1")
#' contains_roxygen("add_one <- function(x) x + 1")
contains_roxygen <- function(input) {
  # one string from a file or non-blank text, else FALSE (TEXT-14)
  text <- predicate_input(input)
  if (is.null(text)) {
    return(FALSE)
  }

  lines <- strsplit(text, "\n", fixed = TRUE)[[1]]
  any(grepl("^\\s*#'", lines))
}
