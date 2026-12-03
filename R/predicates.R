# Internal: the one input contract of the is_*() and contains_*() predicates
# (TEXT-14). Returns the input as one string, or NULL when the predicate must
# return FALSE:
# - non-character input, NA anywhere, or an empty vector -> NULL;
# - a character vector is collapsed with "\n" (one element per line);
# - CRLF line endings become "\n";
# - empty or blank text -> NULL.
predicate_text <- function(x) {
  if (!is.character(x) || length(x) == 0 || anyNA(x)) {
    return(NULL)
  }
  text <- gsub("\r\n", "\n", paste(x, collapse = "\n"), fixed = TRUE)
  if (!nzchar(trimws(text))) {
    return(NULL)
  }
  text
}

# Internal: predicate_text() for the contains_*() predicates, which also accept
# the path of an existing regular file (not a directory): a single line naming
# one is replaced by the file's text.
predicate_input <- function(x) {
  text <- predicate_text(x)
  if (!is.null(text) && length(x) == 1 &&
      !grepl("\n", text, fixed = TRUE) && utils::file_test("-f", text)) {
    text <- predicate_text(readLines(text, warn = FALSE))
  }
  text
}
