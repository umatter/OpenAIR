#' Convert nested R code to pipe syntax
#'
#' This function takes an R script containing traditional (nested syntax) R
#' code and converts it to magrittr-style syntax, using the pipe (%>%) operator.
#' It also validates the input and output code to ensure proper R syntax.
#'
#' @param r A file path or character string containing the R code to be
#' converted.
#' @param n_tokens_limit The maximum number of tokens allowed in the input text
#' (default: 3000).
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file already exists; if `TRUE`, it replaces
#' it. Only used for file input.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return If r is a character string or URL, the function returns the converted
#' R code as a character string. If r is a file path, the function writes the
#' converted code to a new file with the same name and a "-pipe.R" suffix, and
#' returns the path to the output file. Output that does not parse as R is not
#' written: the function stops with an error of class `openair_invalid_output`
#' whose `output` field holds the code.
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

  # import, process text
  r <- read_text(r)
  text <-
    r$text %>%
    paste0(collapse = "\n")

  # Make sure intput is an R function
  if (!is_r(text) | nchar(text) == 0) {
    stop("The input does not contain valid R code.")
  }

  # Make sure the text input is not too long
  n_tokens <- count_tokens(text)
  if (n_tokens_limit < n_tokens) {
    stop("Text input contains too many tokens!")
  }

  # never overwrite an existing file unless asked to (checked before the call)
  filename <- unique(r$file)
  check_overwrite(output_path(filename, "-pipe.R"), overwrite)

  # initial user input
  n_msgs <- nrow(nested_to_pipe_prompt)
  nested_to_pipe_prompt$content[n_msgs] <-
    sprintf(fmt = nested_to_pipe_prompt$content[n_msgs], text)

  # chat
  cli::cli_alert_info("Code writing in progress. Hold on tight!")
  resp <- chat_completion(nested_to_pipe_prompt, ...)
  total_tokens_used <- usage(resp)$total_tokens
  info_token <- paste0("Total tokens used: ", total_tokens_used)
  cli::cli_inform(info_token)

  # a truncated or filtered reply is never written or returned (HELP-9)
  check_finish_reason(resp, action = "error")

  # extract output
  output <-
    resp %>%
    messages_content() %>%
    clean_output()

  # validate output
  valid <- is_r(output)
  if (!valid) {
    cli::cli_alert_warning(paste0("The conversion has potentially resulted in ",
      "invalid R code. Please verify the output code carefully!"))
  }

  # Return the R code (literal or URL input) or the file written
  output_file <- write_output(output, filename, "-pipe.R",
    overwrite = overwrite, valid = valid, what = "R code")
  if (is.null(output_file)) {
    return(output)
  }
  return(output_file)
}
