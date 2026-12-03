#' Refactor R Code with AI Assistance
#' 
#' This function refactors R code with the assistance of an AI chatbot.
#' 
#' @param file character, file name of a file containing R code to be refactored
#' or a character string containing R code to be refactored
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file (`<name>_refactored.<ext>`) already
#' exists; if `TRUE`, it replaces it. Only used for file input. The input file
#' itself is never modified.
#' @param ... Additional arguments to pass to the chat_completion() function.
#' 
#' @return The refactored code as a character string (if the input `file` was a
#' character string or URL), or the path of the file it was written to (if the
#' input was a file name). File output goes to a new file next to the input,
#' `<name>_refactored.<ext>`, which contains only the refactored code; the
#' input file is left untouched. Output that does not parse as R is not
#' written: the function stops with an error of class `openair_invalid_output`
#' whose `output` field holds the code.
#' 
#' @examples
#' \dontrun{
#' # Create a sample R function file
#' cat("my_sum <- function(a, b) {", "return(a + b)", "}",
#'  file = "sample_function.R")
#'
#' # Refactor the R function and write the output to sample_function_refactored.R
#' refactor(file = "sample_function.R")
#'
#' # Refactor a character string and return the code
#' refactored_function <- refactor("my_sum <- function(a, b) { return(a + b) }")
#' }
#' @export
refactor <- function(file, ..., overwrite = FALSE) {

  # import, process text
  r_code <- read_text(file)
  text <-
    r_code$text %>%
    paste0(collapse = "\n")

  # Make sure intput is R code
  if (!is_r(text) | nchar(text) == 0) {
    stop("The input does not contain a valid R code.")
  }

  # output goes to <name>_refactored.<ext>; never overwrite an existing file
  # unless asked to (checked before the call)
  filename <- unique(r_code$file)
  suffix <- paste0("_refactored", file_extension(filename))
  check_overwrite(output_path(filename, suffix), overwrite)

  # initial user input
  n_msgs <- nrow(refactor_prompt)
  refactor_prompt$content[n_msgs] <-
    sprintf(fmt = refactor_prompt$content[n_msgs], text)


  # chat
  cli::cli_alert_info("Code writing in progress. Hold on tight!")
  resp <- chat_completion(refactor_prompt, ...)
  total_tokens_used <- usage(resp)$total_tokens
  info_token <- paste0("Total tokens used: ", total_tokens_used)
  cli::cli_inform(info_token)

  # a truncated or filtered reply is never written or returned (HELP-9)
  check_finish_reason(resp, action = "error")

  # extract refactored R code
  output <-
    resp %>%
    messages_content() %>%
    clean_output()

  # validate output
  valid <- is_r(output)
  if (!valid) {
    cli::cli_alert_warning(paste0("Refactoring has potentially resulted in ",
      "invalid R code. Verify the generated code carefully!"))
  }

  # prepare output (literal or URL input: return the code)
  output_file <- write_output(output, filename, suffix, overwrite = overwrite,
    valid = valid, what = "R code")
  if (is.null(output_file)) {
    return(output)
  }
  cli::cli_alert_success("Wrote refactored version to {.file {output_file}}")
  return(output_file)
}
