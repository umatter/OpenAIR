#' Extract Entities from a Text
#'
#' This function takes a character string or a path to a text file and returns
#' a tibble describing the entities found in the text. The type of entities to
#' be searched for and extracted can be defined by the user.
#'
#' @param text A character string containing the text to be processed, a path
#' to a text file, or a URL (see [read_text()]).
#' @param entity_types A character vector containing names of entity types to
#' be extracted. Defaults to c("locations", "persons", "organizations").
#' @param batch_size An integer: the number of lines sent per request (one API
#' call per batch, see [read_text_batches()]). Set this to NULL to process all
#' at once.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @return A tibble with the character columns `name`, `entity_type` and
#' `description`, one row per entity, the batches' rows in order. Nothing is
#' written. Empty input (error class `openair_empty_input`) stops before any API
#' call. The reply is read as CSV text, never as a path; a reply without the
#' three columns stops with an error of class `openair_invalid_output` whose
#' `output` field holds the reply.
#' @author Ulrich Matter umatter@protonmail.com
#' @examples
#'  \dontrun{
#' extract_entities("Hello, how are you?")
#' extract_entities("path/to/text/file.txt",  batch_size = 100)
#' }
#'
#' @export
extract_entities <- function(text, entity_types=c("locations", "persons",
  "organizations"), batch_size = NULL, ...) {

  if (!is.character(entity_types) || length(entity_types) == 0 ||
      anyNA(entity_types)) {
    cli::cli_abort(
      "{.arg entity_types} must be a character vector without NAs.")
  }
  types <- paste0(entity_types, collapse = ", ")

  # the text as one batch, or batches of `batch_size` lines; each batch is
  # its own lines joined with "\n" (HELP-6). Empty input stops before any
  # call (HELP-15); a batch of blank lines is skipped.
  if (is.null(batch_size)) {
    batches <- list(helper_input(text)$text)
  } else {
    batches <-
      read_text_batches(text, batch_size = batch_size) %>%
      lapply(FUN = function(x) paste0(x$text, collapse = "\n"))
    batches <- Filter(function(b) nzchar(trimws(b)), batches)
    check_input_text(if (length(batches) > 0) unlist(batches) else "")
  }

  results_list <-
    lapply(batches, FUN = function(tbatch) {
      reply <- run_template(extract_entities_prompt, c(types, tbatch), ...,
        what = "entities")
      parse_entities(reply)
    })

  # stack results
  tibble::as_tibble(do.call(rbind, results_list))
}

# The entities of one reply (already through clean_output()) as a data.frame
# with the character columns name, entity_type and description (HELP-13). The
# reply is CSV text: it is read with read.csv(text = ), never as a path or
# URL. A blank reply gives no rows; a reply without the three columns stops
# with "openair_invalid_output".
parse_entities <- function(reply) {
  cols <- c("name", "entity_type", "description")
  if (!nzchar(trimws(reply))) {
    return(data.frame(name = character(0), entity_type = character(0),
      description = character(0), stringsAsFactors = FALSE))
  }
  df <- tryCatch(
    utils::read.csv(text = reply, colClasses = "character",
      strip.white = TRUE, check.names = FALSE, stringsAsFactors = FALSE),
    error = function(e) NULL)
  if (!is.null(df)) {
    names(df) <- tolower(trimws(names(df)))
  }
  if (is.null(df) || !all(cols %in% names(df))) {
    cli::cli_abort(c(
      "The reply is not a CSV table with the columns {.field {cols}}.",
      "i" = "The reply is in the {.field output} field of this error."),
      class = "openair_invalid_output", output = reply, call = NULL)
  }
  df[, cols, drop = FALSE]
}
