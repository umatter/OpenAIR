#' Check if a character string contains valid R code
#'
#' This function checks whether a character string is syntactically valid R
#' code. It only parses the code with [parse()]; it never evaluates it, so
#' checking code has no side effects. Code that parses but would fail at run
#' time (e.g., `x <- 5 + 'a'` or `library(notapkg)`) counts as valid.
#'
#' @param code A character string containing the R code to be checked. A
#' character vector with more than one element is treated as the lines of one
#' script (pasted together with `"\n"`).
#'
#' @return `TRUE` if `code` parses as R code, `FALSE` otherwise. Non-character
#' input, `NA` elements and empty or blank strings return `FALSE`.
#'
#' @examples
#' # Valid R code
#' valid_code <- "x <- 5; y <- 10; z <- x + y"
#' is_r(valid_code)
#'
#' # Invalid R code (unbalanced parenthesis)
#' invalid_code <- "x <- (5 + 1"
#' is_r(invalid_code)
#'
#' # The code is parsed, not run: this does not create a file
#' is_r("file.create('never_created.txt')")
#'
#' @export
is_r <- function(code) {
  # Make sure input is a non-empty character vector without NAs
  if (!is.character(code) || length(code) == 0 || anyNA(code)) {
    return(FALSE)
  }
  code <- paste0(code, collapse = "\n")
  if (!nzchar(trimws(code))) {
    return(FALSE)
  }

  # Parse only; never evaluate
  tryCatch({
    parse(text = code, keep.source = FALSE)
    TRUE
  }, error = function(e) {
    FALSE
  })
}
