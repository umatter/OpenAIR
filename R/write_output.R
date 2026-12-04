# Internal helpers for the file-writing task helpers (HELP-8). Not exported.

# The output path for a helper's result.
#
# input_file is the `file` column of read_text(): a path, a URL, or
# "character string" for literal input. ext_or_suffix starting with "." replaces
# the input's extension (".R" turns "a.py" into "a.R"); anything else is
# appended to the input path without its extension ("-pipe.R" turns "a.R" into
# "a-pipe.R"). An explicit output_file is used as given. Returns NULL when
# there is no sibling path to derive (literal-string or URL input).
output_path <- function(input_file, ext_or_suffix, output_file = NULL) {
  if (!is.null(output_file)) {
    return(output_file)
  }
  if (is.null(input_file) || length(input_file) != 1 || is.na(input_file) ||
      input_file == "character string" || R.utils::isUrl(input_file)) {
    return(NULL)
  }
  if (startsWith(ext_or_suffix, ".")) {
    replace_file_extension(input_file, ext_or_suffix)
  } else {
    paste0(file_sans_extension(input_file), ext_or_suffix)
  }
}

# Stop if `path` exists and may not be overwritten.
check_overwrite <- function(path, overwrite = FALSE) {
  if (!is.null(path) && !isTRUE(overwrite) && file.exists(path)) {
    cli::cli_abort(c(
      "Output file {.file {path}} already exists.",
      "i" = "Use {.code overwrite = TRUE} to replace it."),
      class = "openair_file_exists", path = path, call = NULL)
  }
  invisible(path)
}

# Stop with the output text attached, for output that failed validation.
abort_invalid_output <- function(text, path, what = "code") {
  cli::cli_abort(c(
    "The generated {what} failed validation; {.file {path}} was not written.",
    "i" = "The output is in the {.field output} field of this error."),
    class = "openair_invalid_output", output = text, path = path, call = NULL)
}

# Write a helper's text output next to its input file (or to output_file).
#
# Returns the path written, or NULL without writing when there is no path
# (literal-string or URL input and no output_file); the helper then returns the
# text itself. Stops if the path exists and overwrite is FALSE, and, with
# valid = FALSE, stops with an "openair_invalid_output" error carrying the
# text instead of writing it.
write_output <- function(text, input_file, ext_or_suffix, output_file = NULL,
  overwrite = FALSE, valid = TRUE, what = "code") {
  path <- output_path(input_file, ext_or_suffix, output_file)
  if (is.null(path)) {
    return(NULL)
  }
  if (!isTRUE(valid)) {
    abort_invalid_output(text, path, what = what)
  }
  check_overwrite(path, overwrite)
  writeLines(text, path)
  path
}

# Read one line of user input (wrapper so tests can mock it).
read_line <- function(prompt = "") {
  readline(prompt)
}

# interactive(), as a wrapper so tests can mock it.
is_interactive <- function() {
  interactive()
}

# The extension of a path's basename, including the dot ("" if none). A
# leading dot does not start an extension (see replace_file_extension()).
file_extension <- function(filename) {
  base <- sub("^.*[/\\\\]", "", filename)
  if (!grepl("^.+\\.[^.]*$", base)) {
    return("")
  }
  sub("^.+(\\.[^.]*)$", "\\1", base)
}
