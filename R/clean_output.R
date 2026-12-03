#' Clean Output From Code Responses
#'
#' Extracts the content of the fenced code blocks in a reply, such as the
#' lines between a line ```` ```r ```` and a line ```` ``` ```` that a model wraps its code
#' in. It can be used for any kind of code or text content.
#'
#' A fence opens with a line of three or more backticks, optionally followed by
#' an info string (a language tag such as `r` or `python`, or an R Markdown
#' chunk header such as `{r label, echo=FALSE}`), and closes with a line of the
#' same number of backticks. The info string is dropped; the lines inside a
#' block are returned unchanged. A block that is never closed runs to the end
#' of the text. Triple backticks inside a line are not a fence.
#'
#' @param text A single character string, typically a model reply.
#'
#' @return A single character string: the content of the code block, or of
#'   all code blocks joined by a blank line, without the fence lines. Text
#'   without a code block is returned with leading and trailing whitespace
#'   removed.
#' @author Ulrich Matter umatter@protonmail.com
#' @keywords internal
#' @noRd
#' @examples
#' code_text <- "```r
#' example_code <- function(x) {
#'   return(x * 2)
#' }
#' ```"
#' clean_output(code_text)
#' # "example_code <- function(x) {\n  return(x * 2)\n}"
#'
#' clean_output("Two blocks:\n```r\nx <- 1\n```\nand\n```r\ny <- 2\n```")
#' # "x <- 1\n\ny <- 2"

clean_output <- function(text) {
  check_string(text)

  blocks <- Filter(function(x) x$type == "code", fence_segments(text))
  if (length(blocks) == 0) {
    return(trimws(text))
  }

  content <- vapply(blocks, function(x) x$content, character(1))
  content <- content[nzchar(trimws(content))]
  paste(content, collapse = "\n\n")
}
