#' Extract roxygen2 documentation lines from a function definition
#'
#' This function takes a character vector containing the lines of a function
#' definition and returns a character string containing only the lines
#' belonging to the roxygen2 documentation (lines starting with "#'", possibly
#' indented).
#'
#' @param func_def A character vector containing the lines of a function
#' definition; each element may itself hold several lines (LF or CRLF line
#' endings), so a whole file as one string works too.
#' @return A single character string containing the roxygen2 documentation
#' lines, one per line (an empty string if there are none).
#' @export
#' @examples
#' func_def <- c(
#'   "#' Extracts object from a response list",
#'   "#'",
#'   "#' @export",
#'   "object <- function(response) {",
#'   "  if (!is.list(response)) {",
#'   "    stop('Invalid response format. Expected list object.')",
#'   "  }",
#'   "}")
#'
#' roxygen2_docu <- extract_roxygen2(func_def)
#' print(roxygen2_docu)
extract_roxygen2 <- function(func_def) {
  if (!is.character(func_def) || anyNA(func_def)) {
    cli::cli_abort("{.arg func_def} must be a character vector without NAs.")
  }

  # every element, split into lines; CRLF line endings are dropped (TEXT-6)
  lines <- unlist(strsplit(func_def, "\r?\n"))
  lines <- sub("\r$", "", lines)
  roxygen2_lines <- grep("^\\s*#'", lines, value = TRUE)
  paste(roxygen2_lines, collapse = "\n")
}
