#' Convert R Code to Python Code
#'
#' This function takes an R code file as input and uses a language model to
#' convert the R code to Python code. The converted Python code is then either
#' returned as a character string or written to a file, depending on the input.
#'
#' @param r The R code file to be converted to Python code. This should be a
#' file path in the form of a character string.
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file already exists; if `TRUE`, it replaces
#' it. Only used for file input.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return If the input is a character string or URL, the converted Python
#' code will be returned as a character string. Otherwise, a new Python file
#' will be created with the same name as the input file but with a ".py"
#' extension, and the function will return the file path of the newly created
#' Python file. Output that does not parse as Python is not written: the
#' function stops with an error of class `openair_invalid_output` whose
#' `output` field holds the code. If no Python interpreter is available to
#' check it, the output is written unchecked (see [is_python()]).
#'
#' @examples
#' \dontrun{
#' # Convert R code to Python code and display the result as a character string
#' r_to_python("example.R")
#'
#' # Convert R code to Python code, replacing an existing example.py
#' r_to_python("example.R", overwrite = TRUE)
#'}
#' @export
r_to_python <- function(r, ..., overwrite = FALSE) {

  # import, process text
  r <- read_text(r)
  text <-
    r$text %>%
    paste0(collapse = "\n")
  filename <- unique(r$file)

  # never overwrite an existing file unless asked to (checked before the call)
  check_overwrite(output_path(filename, ".py"), overwrite)

  # initial user input
  n_msgs <- nrow(r_to_python_prompt)
  r_to_python_prompt$content[n_msgs] <-
    sprintf(fmt = r_to_python_prompt$content[n_msgs], text)

  # chat
  cli::cli_alert_info("Python-code writing in progress. Hold on tight!")
  resp <- chat_completion(r_to_python_prompt, ...)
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

  output <- gsub("^python", "", output)

  # validate output (NA means it could not be checked, e.g. no Python)
  valid <- !isFALSE(is_python(output))
  if (!valid) {
    cli::cli_alert_warning(paste0("The conversion from R to Python has ",
    "potentially resulted in invalid Python code. Please verify the output ",
    "code carefully!"))
  }

  # Return the Python code (literal or URL input) or the file written
  output_file <- write_output(output, filename, ".py", overwrite = overwrite,
    valid = valid, what = "Python code")
  if (is.null(output_file)) {
    return(output)
  }
  return(output_file)
}