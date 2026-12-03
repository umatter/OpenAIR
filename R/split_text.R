#' Split Text into Chunks
#'
#' This function splits a text string into a vector of strings with a
#'  specified number of tokens each. Tokens are separated by whitespace;
#'  leading and trailing whitespace is ignored, and the tokens of a chunk are
#'  joined by single spaces.
#'
#' @param text A single character string containing the text to be split.
#' @param N A positive whole number, the number of tokens per chunk.
#'
#' @return A character vector containing the chunks of text with N tokens each
#'   (the last chunk may have fewer). Empty or blank text gives
#'   `character(0)`.
#' @keywords internal
#' @noRd
#'
#' @examples
#' large_text <- "This is an example of a large text string
#' that will be split into chunks of N tokens each by our custom R function."
#' num_tokens_per_chunk <- 5
#' split_text(large_text, num_tokens_per_chunk)
split_text <- function(text, N) {
  check_string(text)
  # Check if the input N is a positive integer
  if (!is.numeric(N) || length(N) != 1 || is.na(N) || N <= 0 ||
      round(N) != N) {
    cli::cli_abort("{.arg N} must be a positive integer.")
  }

  # Tokenize the input text; no empty tokens from surrounding whitespace
  tokens <- strsplit(trimws(text), "\\s+")[[1]]
  tokens <- tokens[nzchar(tokens)]

  # Chunk k holds tokens (k - 1) * N + 1 to k * N
  chunk <- (seq_along(tokens) - 1) %/% N
  unname(vapply(split(tokens, chunk), paste, character(1), collapse = " "))
}
