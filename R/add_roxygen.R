#' Add Roxygen2 documentation to an R function
#'
#' This function adds Roxygen2 documentation to an R function.
#'
#' @param file A character string indicating the path to the file containing the
#' R function.
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file (`<name>_documented.<ext>`) already
#' exists; if `TRUE`, it replaces it. Only used for file input. The input file
#' itself is never modified.
#' @param ... Additional arguments to pass to the chat_completion() function.
#' @return If the input is a character string or URL, this function returns the
#' roxygen2 documentation as a character string. If the input is a file path,
#' it writes the documentation followed by the original code to a new file
#' next to the input, `<name>_documented.<ext>`, and returns that path; the
#' input file is left untouched.
#' @export
#' @author Ulrich Matter umatter@protonmail.com

add_roxygen <- function(file, ..., overwrite = FALSE) {

  # import, process text
  r_function <- read_text(file)
  text <-
    r_function$text %>%
    paste0(collapse = "\n")

  # Make sure intput is an R function
  if (!contains_r_func(text) | nchar(text) == 0) {
    stop("The input does not contain a valid R function.")
  }

  # output goes to <name>_documented.<ext>; never overwrite an existing file
  # unless asked to (checked before the call)
  filename <- unique(r_function$file)
  suffix <- paste0("_documented", file_extension(filename))
  check_overwrite(output_path(filename, suffix), overwrite)

  # initial user input
  n_msgs <- nrow(add_roxygen_prompt)
  add_roxygen_prompt$content[n_msgs] <-
    sprintf(fmt = add_roxygen_prompt$content[n_msgs], text)

  # chat
  cli::cli_alert_info("Code documentation in progress. Hold on tight!")
  resp <- chat_completion(add_roxygen_prompt, ...)
  total_tokens_used <- usage(resp)$total_tokens
  info_token <- paste0("Total tokens used: ", total_tokens_used)
  cli::cli_inform(info_token)

  # a truncated or filtered reply is never written or returned (HELP-9)
  check_finish_reason(resp, action = "error")

  # extract roxygen2 documentation
  output <-
    resp %>%
    messages_content() %>%
    extract_roxygen2()

  # prepare output (literal or URL input: return the documentation)
  documented <- paste0(c(output, r_function$text), collapse = "\n")
  output_file <- write_output(documented, filename, suffix,
    overwrite = overwrite, what = "documented code")
  if (is.null(output_file)) {
    return(output)
  }
  cli::cli_alert_success("Wrote documented code to {.file {output_file}}")
  return(output_file)
}