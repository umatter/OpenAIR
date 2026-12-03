#' Write test for an R function
#'
#' This function reads R code with at least one function definition (a file, a
#' URL or a character string) and generates testthat tests for it.
#'
#' For a file, the tests go where testthat finds them. If the file sits in the
#' `R/` directory of a package (a `DESCRIPTION` file one level up), they are
#' written to `tests/testthat/test-<name>.R` of that package (the directory is
#' created if needed); otherwise to `test-<name>.R` next to the input file.
#'
#' @param file A file path, URL or character string with the R function(s) to
#' test (see [read_text()]).
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the test file already exists; if `TRUE`, it replaces
#' it. Only used for file input.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return For literal text or a URL: the generated test code as a character
#' string, returned visibly; nothing is written. For a file: the path of the
#' test file written (see Details), returned invisibly; in an interactive
#' session the file is also opened with [utils::file.edit()]. Input that is
#' empty (error class `openair_empty_input`) or holds no R function stops
#' before any API call. For file input, test code that does not parse as R is
#' not written: the function stops with an error of class
#' `openair_invalid_output` whose `output` field holds the code. Literal or URL
#' input returns such code all the same, with a message that it may be
#' invalid.
#'
#' @examples
#' \dontrun{
#' # Write tests for a function of a package: creates
#' # path/to/pkg/tests/testthat/test-file.R
#' write_test("path/to/pkg/R/file.R")
#' }
#' @export
write_test <- function(file, ..., overwrite = FALSE) {

  # the code as one string; empty input stops before the call (HELP-15)
  input <- helper_input(file)

  # make sure the input holds an R function (only parsed, never run)
  if (!contains_r_func(input$text)) {
    stop("The input does not contain a valid R function.", call. = FALSE)
  }

  # never overwrite an existing file unless asked to (checked before the call)
  test_file <- test_file_path(input$file)
  check_overwrite(test_file, overwrite)

  output <- run_template(write_test_prompt, input$text, ...,
    what = "test code")

  # validate output (HELP-5)
  valid <- is_r(output)
  if (!valid) {
    cli::cli_alert_warning(paste0("The generated tests are potentially ",
      "invalid R code. Please verify them carefully!"))
  }

  # literal or URL input: the code; file input: the path written (DESIGN-2)
  if (is.null(test_file)) {
    return(output)
  }
  if (valid) {
    dir.create(dirname(test_file), recursive = TRUE, showWarnings = FALSE)
  }
  path <- deliver_output(output, input$file, NULL, output_file = test_file,
    overwrite = overwrite, valid = valid, what = "test code")
  if (is_interactive()) {
    utils::file.edit(path)
  }
  invisible(path)
}

# Where write_test() puts the tests for `input_file` (HELP-12): the package's
# tests/testthat/test-<name>.R if the file is in a package's R/ directory (a
# DESCRIPTION one level up), else test-<name>.R next to it. NULL for literal or
# URL input.
test_file_path <- function(input_file) {
  if (length(input_file) != 1 || is.na(input_file) ||
      input_file == "character string" || is_url(input_file)) {
    return(NULL)
  }
  name <- paste0("test-", file_sans_extension(basename(input_file)), ".R")
  # "/" throughout, also on Windows, where dirname() already returns "/"
  dir <- normalizePath(dirname(input_file), winslash = "/", mustWork = FALSE)
  if (basename(dir) == "R" &&
      file.exists(file.path(dirname(dir), "DESCRIPTION"))) {
    return(file.path(dirname(dir), "tests", "testthat", name))
  }
  file.path(dirname(input_file), name)
}
