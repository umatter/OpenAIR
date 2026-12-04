#' Convert Python code to R code
#'
#' This function takes a Python code file or character string as input and
#' attempts to convert the code to R using the OpenAI API. The function provides
#' feedback on the total tokens used during the conversion and warns if the
#' output might not be valid R code.
#'
#' @param py A file path or character string containing the Python code to be
#' converted.
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file already exists; if `TRUE`, it replaces
#' it. Only used for file input.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return If the input is a character string or URL, the function returns the
#' converted R code as a character string. If the input is a file, the function
#' writes the converted R code to a new file with the same name and a ".R"
#' extension, and returns the output file path. Output that does not parse as R
#' is not written: the function stops with an error of class
#' `openair_invalid_output` whose `output` field holds the converted code.
#'
#' @examples
#' \dontrun{
#' # Convert a Python code string to R code
#' python_code <- "x = 5"
#' r_code <- python_to_r(python_code)
#' print(r_code)
#'
#' # Convert a Python code file to an R code file
#' python_file <- "path/to/your/python_file.py"
#' r_file <- python_to_r(python_file)
#' cat(readLines(r_file), sep = "\n")
#' }
#'
#' @export

python_to_r <- function(py, ..., overwrite = FALSE) {

  # import, process text
  py <- read_text(py)
  text <-
    py$text %>%
    paste0(collapse = "\n")
  filename <- unique(py$file)

  # never overwrite an existing file unless asked to (checked before the call)
  check_overwrite(output_path(filename, ".R"), overwrite)

  # initial user input
  n_msgs <- nrow(python_to_r_prompt)
  python_to_r_prompt$content[n_msgs] <-
    sprintf(fmt = python_to_r_prompt$content[n_msgs], text)

  # chat
  cli::cli_alert_info("R-code writing in progress. Hold on tight!")
  resp <- chat_completion(python_to_r_prompt, ...)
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

  # validate output
  valid <- is_r(output)
  if (!valid) {
    cli::cli_alert_warning(paste0("The conversion from Python to R has ",
    "potentially resulted in invalid R code. Please verify the output code ",
    "carefully!"))
  }

  # check for Python syntax that doesn't have a direct equivalent in R
  if (grepl("try:\\n|except Exception as e:\\n", text)) {
    cli::cli_alert_warning("The Python code contains syntax that doesn't have a direct equivalent in R.")
  }

  # check for empty string input
  if (text == "") {
    return("")
  }

  # check for non-Python code string
  if (!grepl("=", text)) {
    cli::cli_alert_warning("The input string does not appear to be valid Python code.")
  }

  # Return the processed py as R (literal or URL input: the code itself)
  output_file <- write_output(output, filename, ".R", overwrite = overwrite,
    valid = valid, what = "R code")
  if (is.null(output_file)) {
    return(output)
  }
  return(output_file)
}
