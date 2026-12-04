#' Count the number of tokens in a text string
#'
#' This function takes a file path, URL or character string as input and
#' returns the number of tokens in the text. Tokens are defined as words and/or
#' special characters. This is an offline approximation; it is not the
#' tokenization an OpenAI model uses.
#'
#' @param text A single character string: a file path, an http(s) URL or the
#'   text to be tokenized. It is interpreted as in [read_text()]; a URL is
#'   downloaded with the timeout of the `TheOpenAIR.timeout` option (default
#'   120 seconds), and an HTTP error status is an error, so an error page is
#'   never counted.
#'
#' @return An integer representing the number of tokens in the text.
#'
#' @examples
#' # A character string
#' count_tokens("This is a test string.")
#'
#' # A file path
#' test_file_path <- tempfile()
#' writeLines("This is a test.", test_file_path)
#' count_tokens(test_file_path)
#' file.remove(test_file_path)
#'
#' \dontrun{
#' # A URL (needs an internet connection)
#' count_tokens("https://www.r-project.org/Licenses/GPL-3")
#' }
#'
#' @importFrom stringi stri_split_regex
#'
#' @export
count_tokens <- function(text) {
  check_string(text)

  # literal text, a file or a URL (TEXT-8, TEXT-12)
  count_text_tokens(read_source_lines(text))
}

# Internal: the count_tokens() count of text that is already read (a
# character vector), without interpreting it as a path or URL. Used by
# run_template()'s size check (HELP-18).
count_text_tokens <- function(text) {
  # Tokenize the text
  tokens <- unlist(stri_split_regex(text, "\\s+|(?=\\W)|(?<=\\W)"))

  # Remove empty and whitespace-only tokens
  tokens <- tokens[tokens != "" & !grepl("^\\s+$", tokens)]

  length(tokens)
}
