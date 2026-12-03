#' Convert nested R code to pipe syntax
#'
#' This function takes an R script containing traditional (nested syntax) R
#' code and converts it to magrittr-style syntax, using the pipe (%>%) operator.
#' It also validates the input and output code to ensure proper R syntax.
#'
#' @param r A file path or character string containing the R code to be
#' converted.
#' @param n_tokens_limit The maximum number of tokens allowed in the input text
#' (default: 3000), checked before the API call. Tokens are words and
#' punctuation as counted by [count_tokens()], an approximation of the model's
#' tokens; longer input stops with an error of class `openair_input_too_long`.
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file already exists; if `TRUE`, it replaces
#' it. Only used for file input.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return For literal text or a URL: the converted R code as a character
#' string, returned visibly; nothing is written. For a file path: the converted
#' code is written to a new file with the same name and a "-pipe.R" suffix, and
#' its path is returned invisibly. Input that is empty or does not parse as R
#' stops before any API call. For file input, output that does not parse as R
#' is not written: the function stops with an error of class
#' `openair_invalid_output` whose `output` field holds the code. Literal or URL
#' input returns such output all the same, with a message that it may be
#' invalid.
#'
#' @examples
#' \dontrun{
#' # Converting a character string
#' input <- "result <- mean(sqrt(abs(rnorm(10, 0, 1))), na.rm = TRUE)"
#' output <- nested_to_pipe(input)
#' cat(output)
#'
#' # Converting a file
#' # Create a temporary input file
#' input_file <- tempfile(fileext = ".R")
#' write("result <- mean(sqrt(abs(rnorm(10, 0, 1))), na.rm = TRUE)", input_file)
#'
#' # Convert the file using nested_to_pipe
#' output_file <- nested_to_pipe(input_file)
#'
#' # Check the converted file content
#' cat(readLines(output_file))
#' }
#' @export

nested_to_pipe <- function(r, n_tokens_limit = 3000, ..., overwrite = FALSE) {

  # the code as one string; empty input stops before the call (HELP-15)
  input <- helper_input(r)

  # make sure the input is R code (only parsed, never run)
  if (!is_r(input$text)) {
    stop("The input does not contain valid R code.", call. = FALSE)
  }

  # never overwrite an existing file unless asked to (checked before the call)
  check_overwrite(output_path(input$file, "-pipe.R"), overwrite)

  # the size limit is checked before the call, too (HELP-18)
  output <- run_template(nested_to_pipe_prompt, input$text, ...,
    max_input_words = n_tokens_limit, what = "R code")

  # validate output
  valid <- is_r(output)
  if (!valid) {
    cli::cli_alert_warning(paste0("The conversion has potentially resulted in ",
      "invalid R code. Please verify the output code carefully!"))
  }

  # literal or URL input: the code; file input: the path written (DESIGN-2)
  deliver_output(output, input$file, "-pipe.R", overwrite = overwrite,
    valid = valid, what = "R code")
}
