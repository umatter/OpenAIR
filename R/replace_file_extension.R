#' Replace File Extension
#'
#' This function replaces the file extension of a given filename with a
#' specified new extension. Only the last component of the path (the basename)
#' is changed; dots in parent directories are left alone.
#'
#' The extension is the part of the basename from its last dot on. A leading
#' dot does not start an extension, so `".Rprofile"` and `"noext"` have none
#' and get `new_extension` appended. Only the last extension is replaced:
#' `"file.tar.gz"` becomes `"file.tar<new_extension>"`.
#'
#' @param filename The input filename as a character string.
#' @param new_extension The new file extension to replace the old one
#' (including the dot, e.g., ".bib").
#' @return A character string representing the filename with the replaced file
#' extension. It is an error if that is the same path as `filename` (e.g.,
#' `replace_file_extension("x.R", ".R")`), so callers never overwrite their
#' input, or if `filename` ends in a path separator.
#' @author Ulrich Matter umatter@protonmail.com
#' @keywords internal
#' @noRd
#' @examples
#' # Replace the file extension of a text file with a BibTeX extension
#' replace_file_extension("example_document.txt", ".bib")
#' # "example_document.bib"
#'
#' # Dots in directory names are kept; extensionless files get one appended
#' replace_file_extension("project.v2/references", ".bib")
#' # "project.v2/references.bib"
replace_file_extension <- function(filename, new_extension) {
  # Validate input
  if (!is.character(filename) || length(filename) != 1 || is.na(filename)) {
    stop("filename must be a single character string.")
  }

  if (!is.character(new_extension) || length(new_extension) != 1 ||
      is.na(new_extension)) {
    stop("new_extension must be a single character string.")
  }

  # Replace the file extension of the basename with the new_extension
  new_filename <- paste0(file_sans_extension(filename), new_extension)

  if (identical(new_filename, filename) ||
      identical(normalizePath(new_filename, mustWork = FALSE),
        normalizePath(filename, mustWork = FALSE))) {
    cli::cli_abort(c("The new file name is the same as the input file name.",
      "x" = "{.file {filename}} would be overwritten."))
  }

  return(new_filename)
}

# The path without the extension of its basename (see replace_file_extension).
# Dots in parent directories and a leading dot of the basename are kept.
file_sans_extension <- function(filename) {
  dir_part <- sub("[^/\\\\]*$", "", filename)
  base <- substring(filename, nchar(dir_part) + 1)
  if (!nzchar(base)) {
    cli::cli_abort("{.file {filename}} does not name a file.")
  }
  # a dot at position 1 does not start an extension
  stem <- sub("^(.+)\\.[^.]*$", "\\1", base)
  paste0(dir_part, stem)
}
