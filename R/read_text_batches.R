#' Load data from text files in batches
#'
#' This function reads a text, a text file or a URL (see [read_text()] for how
#' `text` is interpreted) and splits its lines into batches of `batch_size`
#' lines.
#'
#' @param text A single character string: the text itself, a path to a text
#' file, or an http(s) URL.
#' @param batch_size A positive whole number, the number of lines per batch
#' (default is 3500).
#' @return A list of data.frames, one per batch, with columns `text` (one line
#' each), `file` (the path or URL, or `"character string"` for literal text),
#' `line` (the line number in the whole text) and `batch_index` (the number of
#' the batch). Empty text gives an empty list.
#' @author Ulrich Matter umatter@protonmail.com
#' @examples
#' path <- tempfile(fileext = ".txt")
#' writeLines(c("First line.", "Second line.", "Third line."), path)
#' batches <- read_text_batches(path, batch_size = 2)
#' length(batches)
#' batches[[2]]
#' unlink(path)
#' @keywords internal
#' @noRd
read_text_batches <- function(text, batch_size = 3500) {
  check_string(text)
  if (!is.numeric(batch_size) || length(batch_size) != 1 ||
      is.na(batch_size) || batch_size < 1 || batch_size != round(batch_size)) {
    cli::cli_abort("{.arg batch_size} must be a single positive whole number.")
  }

  # literal text, a file or a URL, decided once (TEXT-5, TEXT-8)
  source <- text_source(text)
  lines <- read_source_lines(text, source)
  fn <- if (source == "literal") "character string" else text

  # batch k holds lines (k - 1) * batch_size + 1 to k * batch_size
  index <- seq_along(lines)
  batch <- (index - 1) %/% batch_size + 1
  batches <- lapply(split(index, batch), function(i) {
    data.frame(text = lines[i],
               file = fn,
               line = i,
               batch_index = batch[i],
               stringsAsFactors = FALSE)
  })
  unname(batches)
}
