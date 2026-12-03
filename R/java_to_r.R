#' Convert Java code to R code
#'
#' This function takes Java code as input and returns the corresponding R code.
#' It uses GPT-4 powered chat to perform the code conversion.
#'
#' @param java A character string containing the Java code to be converted to R,
#' or a filename with the Java code.
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file already exists; if `TRUE`, it replaces
#' it. Only used for file input.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return If the input is a character string or URL, the resulting R code will
#' be printed and returned as a character string. If the input is a filename,
#' the resulting R code will be saved as a file with the same name as the input
#' file, but with the extension `.R`, and the filename will be returned. Output
#' that does not parse as R is not written: the function stops with an error of
#' class `openair_invalid_output` whose `output` field holds the code.
#'
#' @details This function is not guaranteed to provide perfect conversions and
#' might produce invalid R code in some cases. Users are encouraged to verify
#' the output code carefully.
#'
#' @examples
#' \dontrun{
#' # Convert a simple Java code snippet to R
#' java_code <- "public class HelloWorld {
#'                public static void main(String[] args) {
#'                  System.out.println(\"Hello, world!\");
#'                }
#'              }"
#' r_code <- java_to_r(java_code)
#' cat(r_code)
#'
#' # Convert Java code from a file and save the result to an R file
#' input_file <- "path/to/java_file.java"
#' output_file <- java_to_r(input_file)
#' }
#'
#' @export


java_to_r <- function(java, ..., overwrite = FALSE) {

  # import, process text
  java <- read_text(java)
  text <-
    java$text %>%
    paste0(collapse = "\n")
  filename <- unique(java$file)

  # never overwrite an existing file unless asked to (checked before the call)
  check_overwrite(output_path(filename, ".R"), overwrite)

  # initial user input
  n_msgs <- nrow(java_to_r_prompt)
  java_to_r_prompt$content[n_msgs] <-
    sprintf(fmt = java_to_r_prompt$content[n_msgs], text)

  # chat
  cli::cli_alert_info("Code writing in progress. Hold on tight!")
  resp <- chat_completion(java_to_r_prompt, ...)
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
  output <- gsub("^[Jj]ava", "", output)

  # validate output
  valid <- is_r(output)
  if (!valid) {
    cli::cli_alert_warning(paste0("The conversion from Java to R has ",
      "potentially resulted in invalid R code. Please verify the output code ",
      "carefully!"))
  }

  # Return the processed java as R code (literal or URL input: the code)
  output_file <- write_output(output, filename, ".R", overwrite = overwrite,
    valid = valid, what = "R code")
  if (is.null(output_file)) {
    message(output)
    return(output)
  }
  return(output_file)
}