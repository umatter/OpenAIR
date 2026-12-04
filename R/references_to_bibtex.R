#' Convert references in plain text to BibTeX format
#'
#' This function takes a character string or a file path to plain text
#' references and converts them into BibTeX format. The function reads the input
#' text, processes it, and returns a character string containing the references
#' in BibTeX format. If a file path is provided, the function instead writes the
#' BibTeX entries to a .bib file in the same directory.
#'
#' @param references A character string or a file path to a file containing the
#' plain text references to convert.
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file already exists; if `TRUE`, it replaces
#' it. Only used for file input.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return For literal text or a URL: a character string containing the
#' references in BibTeX format, returned visibly; nothing is written. For a
#' file path: the BibTeX entries are written to a .bib file with the same name
#' in the same directory, and its path is returned invisibly. Empty input stops
#' with an error of class `openair_empty_input` before any API call.
#' @author Ulrich Matter umatter@protonmail.com
#' @seealso \url{https://ctan.org/pkg/bibtex} for more information on BibTeX
#' format
#' @examples
#' \dontrun{
#' # Convert plain text references to BibTeX format
#' references <- "Doe, J., & Smith, J. (2020). The title of the paper.
#' Journal of Scientific Computing, 12, 45-67."
#' references_to_bibtex(references)
#' }
#' @export


references_to_bibtex <- function(references, ..., overwrite = FALSE) {

  # the references as one string; empty input stops before the call (HELP-15)
  input <- helper_input(references)

  # never overwrite an existing file unless asked to (checked before the call)
  check_overwrite(output_path(input$file, ".bib"), overwrite)

  output <- run_template(references_to_bibtex_prompt, input$text, ...,
    what = "BibTeX entries")

  # literal or URL input: the entries; file input: the path written (DESIGN-2)
  deliver_output(output, input$file, ".bib", overwrite = overwrite,
    what = "BibTeX entries")
}
