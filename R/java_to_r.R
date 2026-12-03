#' Convert Java code to R code
#'
#' This function takes Java code as input and returns the corresponding R code.
#' The conversion is done by the chat model set with the `OPENAI_MODEL`
#' environment variable (see [chat_completion()]).
#'
#' @param java A character string containing the Java code to be converted to R,
#' or a filename with the Java code.
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file already exists; if `TRUE`, it replaces
#' it. Only used for file input.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return For literal text or a URL: the resulting R code as a character
#' string, returned visibly; nothing is written or printed. For a file: the
#' resulting R code is saved as a file with the same name as the input file, but
#' with the extension `.R`, and its path is returned invisibly. For file input,
#' output that does not parse as R is not written: the function stops with an
#' error of class `openair_invalid_output` whose `output` field holds the code.
#' Literal or URL input returns such output all the same, with a message that
#' it may be invalid. Empty input
#' stops with an error of class `openair_empty_input` before any API call.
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

  # the code as one string; empty input stops before the call (HELP-15)
  input <- helper_input(java)

  # never overwrite an existing file unless asked to (checked before the call)
  check_overwrite(output_path(input$file, ".R"), overwrite)

  output <- run_template(java_to_r_prompt, input$text, ..., what = "R code")

  # validate output
  valid <- is_r(output)
  if (!valid) {
    cli::cli_alert_warning(paste0("The conversion from Java to R has ",
      "potentially resulted in invalid R code. Please verify the output code ",
      "carefully!"))
  }

  # literal or URL input: the code; file input: the path written (DESIGN-2)
  deliver_output(output, input$file, ".R", overwrite = overwrite,
    valid = valid, what = "R code")
}
