#' Check if a text file or character string contains an R function definition
#'
#' This function parses a text file or a character string as R code and returns
#' TRUE if it contains a function definition assigned to a name, such as
#' `f <- function(x) x`, `f = function(x) x`, `(function(x) x) -> f`,
#' `print.foo <- function(x) ...`, `` `my fun` <- function(x) x `` or
#' `f <- \(x) x`. Code that does not parse as a whole gives FALSE. The code is
#' only parsed, never evaluated.
#'
#' @param input A character string specifying the path to an existing text
#'   file, or the text to be checked for an R function definition. A character
#'   vector with more than one element is treated as the lines of one script.
#'   Windows (CRLF) line endings are accepted.
#' @return A single `TRUE` or `FALSE` indicating whether the input
#'   contains a valid R function definition. Non-character input, `NA`
#'   elements and empty or blank strings return `FALSE`.
#' @keywords internal
#' @noRd
#' @examples
#' # Create a temporary file with an R function definition
#' temp_file <- tempfile(fileext = ".R")
#' writeLines("example_function <- function(x) {\n  return(x * 2)\n}",
#' temp_file)
#'
#' # Check if the temporary file contains an R function definition
#' result <- contains_r_func(temp_file)
#' print(result) # Should print TRUE
#'
#' # Check if a character string contains an R function definition
#' result <- contains_r_func(
#'  "example_function <- function(x) { return(x * 2) }")
#' print(result) # Should print TRUE
#'
#' # Incomplete code is not a function definition
#' contains_r_func("example_function <- function(x {") # FALSE
#'
#' # Remove the temporary file
#' file.remove(temp_file)
contains_r_func <- function(input) {
  # one string from a file or non-blank text, else FALSE (TEXT-14)
  text <- predicate_input(input)
  if (is.null(text)) {
    return(FALSE)
  }

  # parse the whole input once; code that does not parse has no definition
  exprs <- tryCatch(parse(text = text, keep.source = FALSE),
    error = function(e) NULL)
  if (length(exprs) == 0) {
    return(FALSE)
  }

  any(vapply(exprs, is_function_assignment, logical(1)))
}

# TRUE if `expr` assigns a function definition: `<-`, `=` or `<<-` (the parser
# turns `->` and `->>` into these) whose value is `function(...)` or `\(...)`,
# in parentheses or not, possibly through a chain such as
# `f <- g <- function() 1`.
is_function_assignment <- function(expr) {
  if (!is.call(expr) || length(expr) != 3 ||
      !(as.character(expr[[1]])[1] %in% c("<-", "=", "<<-"))) {
    return(FALSE)
  }
  value <- expr[[3]]
  while (is.call(value) && identical(value[[1]], as.name("("))) {
    value <- value[[2]]
  }
  if (is.call(value) && identical(value[[1]], as.name("function"))) {
    return(TRUE)
  }
  is_function_assignment(value)
}
