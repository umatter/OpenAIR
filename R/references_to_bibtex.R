#' Convert references in plain text to BibTeX format
#'
#' This function takes a character string or a file path to plain text
#' references and converts them into BibTeX format. The function reads the input
#' text, processes it, and returns a character string containing the references
#' in BibTeX format. If a file path is provided, the function also writes the
#' BibTeX entries to a .bib file in the same directory.
#'
#' @param references A character string or a file path to a file containing the
#' plain text references to convert.
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file already exists; if `TRUE`, it replaces
#' it. Only used for file input.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return A character string containing the references in BibTeX format or, if
#' a file path is provided, the function writes the BibTeX entries to a .bib
#' file in the same directory and returns the file path of the newly created
#' .bib file.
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

  # import, process text
  references <- read_text(references)
  text <-
    references$text %>%
    paste0(collapse = "\n")
  filename <- unique(references$file)

  # never overwrite an existing file unless asked to (checked before the call)
  check_overwrite(output_path(filename, ".bib"), overwrite)

  # initial user input
  n_msgs <- nrow(references_to_bibtex_prompt)
  references_to_bibtex_prompt$content[n_msgs] <-
    sprintf(fmt = references_to_bibtex_prompt$content[n_msgs], text)

  # chat
  cli::cli_alert_info("Bibtex writing in progress. Hold on tight!")
  resp <- chat_completion(references_to_bibtex_prompt, ...)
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

  # Return the BibTeX entries (literal or URL input) or the file written
  output_file <- write_output(output, filename, ".bib", overwrite = overwrite,
    what = "BibTeX")
  if (is.null(output_file)) {
    return(output)
  }
  return(output_file)
}