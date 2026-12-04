#' Write test for an R function
#'
#' This function reads an R function from a file and generates a test file with
#' documentation.
#'
#' @param file The file path of the R function.
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the test file (`<name>-test.R`) already exists; if
#' `TRUE`, it replaces it. Only used for file input.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return If the input is a character string or URL, the function returns the
#' generated output without creating a test file. Otherwise, it creates a test
#' file `<name>-test.R` next to the input, opens it with [utils::file.edit()]
#' and returns the file name.
#'
#' @examples
#' \dontrun{
#' # Write test for an R function
#' write_test("path/to/file.R")
#' }
#' @export
write_test <- function(file, ..., overwrite = FALSE) {

  # import, process text
  r_function <- read_text(file)

  # Read the content of the file
  text <-
    r_function$text %>%
    paste0(collapse = "\n")

  # Make sure intput is an R function
  if (!contains_r_func(text) || nchar(text) == 0) {
    stop("The input does not contain a valid R function.")
  }

  # never overwrite an existing file unless asked to (checked before the call)
  filename <- unique(r_function$file)
  check_overwrite(output_path(filename, "-test.R"), overwrite)

  # Create user input
  n_msgs <- nrow(write_test_prompt)
  write_test_prompt$content[n_msgs] <-
    sprintf(fmt = write_test_prompt$content[n_msgs], text)

  # chat
  cli::cli_alert_info("Test-writing in progress. Hold on tight!")
  resp <- chat_completion(write_test_prompt, ...)
  total_tokens_used <- usage(resp)$total_tokens
  info_token <- paste0("Total tokens used: ", total_tokens_used)
  cli::cli_inform(info_token)

  # a truncated or filtered reply is never written or returned (HELP-9)
  check_finish_reason(resp, action = "error")

  # extract output
  output <-
    resp %>%
    messages_content()

  # Prepare/process output (literal or URL input: return the test code)
  output_file <- write_output(output, filename, "-test.R",
    overwrite = overwrite, what = "test code")
  if (is.null(output_file)) {
    return(output)
  }
  utils::file.edit(output_file)
  return(output_file)
}
