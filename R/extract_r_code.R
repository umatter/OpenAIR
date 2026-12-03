#' Extract R code and comments from a given input string.
#'
#' This function takes an input string that mixes R code with other text, such
#' as a model reply without a code block, and returns the lines that are R
#' code. The input is split into lines, and each maximal run of consecutive
#' lines that parses as R code and contains at least one call (an assignment,
#' a function call, ...) is kept, together with the comments inside it; the
#' other lines are dropped. Multi-line expressions (a function body, a piped
#' chain) are kept whole. The code is only parsed, never evaluated.
#'
#' @param input_string A character string containing R code and comments, mixed
#' with other text. The string may contain multiple lines separated by newline
#' characters (LF or CRLF); a character vector is treated as one line or more
#' per element.
#'
#' @return A character vector containing R code and comment lines extracted from
#' the input string, in their original order. Each element in the vector
#' corresponds to one line of code or a comment. `character(0)` if there is no
#' code.
#' @keywords internal
#' @noRd
#'
#' @examples
#' example_string <-
#' "This is a text string with R code and comments.
#' # A comment
#' x <- 5
#' y = 10
#' z <- x + y
#' Another line of text."
#' extract_r_code(example_string)
extract_r_code <- function(input_string) {
  if (!is.character(input_string) || anyNA(input_string)) {
    cli::cli_abort(
      "{.arg input_string} must be a character vector without NAs.")
  }

  # Split the input into lines (LF or CRLF)
  lines <- unlist(strsplit(input_string, "\r?\n"))
  lines <- sub("\r$", "", lines)

  # Keep each longest run of lines that parses and holds a call (TEXT-7)
  keep <- logical(length(lines))
  i <- 1
  while (i <= length(lines)) {
    run <- code_run(lines, i)
    if (is.null(run)) {
      i <- i + 1
    } else {
      keep[run[1]:run[2]] <- TRUE
      i <- run[2] + 1
    }
  }

  lines[keep]
}

# The longest run of lines starting at line `i` that parses as R and holds at
# least one call, as c(first, last) without leading or trailing blank lines
# and lone words; NULL if there is none.
code_run <- function(lines, i) {
  if (!nzchar(trimws(lines[i]))) {
    return(NULL)
  }
  j <- length(lines)
  while (j >= i) {
    status <- parse_status(lines[i:j])
    if (isTRUE(status)) {
      return(trim_run(lines, i, j))
    }
    # a syntax error at line k of the chunk fails every longer chunk too
    j <- min(j - 1, i + status - 2)
  }
  NULL
}

# TRUE if `lines` parse and hold a call; otherwise the line of the parse error
# (relative to `lines`), or the number of lines if it holds no call.
parse_status <- function(lines) {
  exprs <- tryCatch(parse(text = lines, keep.source = FALSE),
    error = function(e) e)
  if (inherits(exprs, "error")) {
    at <- regmatches(conditionMessage(exprs),
      regexec("<text>:([0-9]+):", conditionMessage(exprs)))[[1]]
    return(if (length(at) == 2) as.integer(at[2]) else length(lines))
  }
  if (any(vapply(exprs, is.call, logical(1)))) TRUE else length(lines)
}

# Drop blank lines and lone words ("Done.", a symbol or constant on its own
# line) from both ends of the run lines[i:j], and an introduction ending in a
# colon ("First:", which R would continue as a `:` call) from its start, as
# long as the rest still holds code.
trim_run <- function(lines, i, j) {
  droppable <- function(k, intro = FALSE) {
    if (!nzchar(trimws(lines[k])) || (intro && grepl(":\\s*$", lines[k]))) {
      return(TRUE)
    }
    exprs <- tryCatch(parse(text = lines[k], keep.source = FALSE),
      error = function(e) NULL)
    length(exprs) == 1 && !is.call(exprs[[1]])
  }
  while (j > i && droppable(j) && isTRUE(parse_status(lines[i:(j - 1)]))) {
    j <- j - 1
  }
  while (i < j && droppable(i, intro = TRUE) && isTRUE(parse_status(lines[(i + 1):j]))) {
    i <- i + 1
  }
  c(i, j)
}
