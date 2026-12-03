#' Convert Text to Tidy-Text Format
#'
#' This function takes a character string, a path to a text file or a URL as
#' input and converts it to tidy-text format. The resulting tibble contains one
#' row for each line of the input text, along with the file name, and line
#' number.
#'
#' `text` is read as follows:
#' * text containing a newline is literal text;
#' * the path of an existing regular file (not a directory) is read from the
#'   file;
#' * an `http://` or `https://` URL is downloaded (with the timeout of the
#'   `TheOpenAIR.timeout` option, default 120 seconds; an HTTP error status is
#'   an error);
#' * anything else is literal text. A string that looks like a file path (no
#'   spaces and a common file extension such as `.R`, `.py` or `.txt`) but does
#'   not exist, or that names a directory, gives a warning, so that a mistyped
#'   path is not silently used as the text.
#'
#' @param text A single character string: the text to be converted, a path to
#' a text file, or an http(s) URL.
#'
#' @return A tibble containing the converted text in tidy-text format,
#' with columns `text`, `file` (the path or URL, or `"character string"` for
#' literal text), `line` and `batch_index` (always 1).
#'
#' @examples
#' read_text("Hello, how are you?")
#' read_text("Hello!\nHow are you?")
#'
#' # A file is read line by line
#' path <- tempfile(fileext = ".txt")
#' writeLines(c("First line.", "Second line."), path)
#' read_text(path)
#' unlink(path)
#'
#'@export

read_text <- function(text) {
  check_string(text)

  # literal text, a file or a URL (TEXT-8)
  source <- text_source(text)
  lines <- read_source_lines(text, source)
  fn <- if (source == "literal") "character string" else text

  # convert to tidy-text format
  text_df <-
    tibble::tibble(text = lines,
                   file = rep(fn, length(lines)),
                   line = seq_along(lines),
                   batch_index = rep(1, length(lines)))
  return(text_df)
}
