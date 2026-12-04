#' Check if a Character String Contains Valid Python Code
#'
#' This function checks whether a character string is syntactically valid
#' Python code. It never runs the code: it asks a Python interpreter to parse
#' it with the `ast` module, with a 10-second timeout and with the
#' `OPENAI_API_KEY` environment variable removed from the child process. Code
#' that parses but would fail at run time (e.g., a misspelled function name or
#' a missing import) counts as valid.
#'
#' @param code A character string containing code to be checked for Python code
#' validity. A character vector with more than one element is treated as the
#' lines of one script (one element per line). Windows (CRLF) line endings are
#' accepted.
#'
#' @return `TRUE` if `code` parses as Python code, `FALSE` if it does not, and
#' `NA` if it could not be checked (no Python interpreter found, the
#' interpreter could not be started, or the check timed out). Non-character
#' input, `NA` elements and empty or blank strings return `FALSE`.
#' @details The interpreter is `python3` if it is on the `PATH`, otherwise
#' `python`. Without either, `is_python()` warns (once per session) and
#' returns `NA`.
#' @examples
#' \dontrun{
#' # Valid Python code
#' is_python("print('Hello, World!')")
#'
#' # Invalid Python code (missing colon)
#' is_python("if x > 0\n    print(x)")
#'}
#' @export
#'
is_python <- function(code) {
  # one string from non-blank text without NAs, else FALSE (TEXT-14)
  code <- predicate_text(code)
  if (is.null(code)) {
    return(FALSE)
  }

  py <- python_interpreter()
  if (!nzchar(py)) {
    if (!isTRUE(OpenAIR_state$python_warned)) {
      OpenAIR_state$python_warned <- TRUE
      warning("No Python interpreter (python3 or python) found on the PATH; ",
        "cannot check Python code. is_python() returns NA.", call. = FALSE)
    }
    return(NA)
  }

  # Write the input code to a temporary file
  temp_file <- tempfile(fileext = ".py")
  on.exit(unlink(temp_file), add = TRUE)
  writeLines(enc2utf8(code), temp_file, useBytes = TRUE)

  # The child process must not see the API key. Unset it for the call and
  # restore it afterwards (system2(env = ) would not work on Windows, where it
  # only prefixes the command line).
  old_key <- Sys.getenv("OPENAI_API_KEY", unset = NA)
  if (!is.na(old_key)) {
    Sys.unsetenv("OPENAI_API_KEY")
    on.exit(Sys.setenv(OPENAI_API_KEY = old_key), add = TRUE)
  }

  # Parse (never run) the file; a failed launch counts as "could not check"
  check <- paste0("import ast,sys; ",
    "ast.parse(open(sys.argv[1], encoding='utf-8').read())")
  status <- tryCatch(
    suppressWarnings(system2(py,
      args = c("-c", shQuote(check), shQuote(temp_file)),
      stdout = FALSE, stderr = FALSE, timeout = 10)),
    error = function(e) NA_integer_)

  if (identical(as.integer(status), 0L)) {
    TRUE
  } else if (identical(as.integer(status), 1L)) {
    FALSE
  } else {
    # timeout (124), or the interpreter could not be started or failed
    NA
  }
}

# The Python interpreter used by is_python(): python3, else python, else "".
python_interpreter <- function() {
  candidates <- find_executables(c("python3", "python"))
  candidates <- candidates[nzchar(candidates)]
  if (length(candidates) == 0) {
    return("")
  }
  unname(candidates[1])
}

# Sys.which(), wrapped so tests can mock the PATH lookup.
find_executables <- function(x) {
  Sys.which(x)
}

# Let is_python() warn again about a missing interpreter (used by tests).
reset_python_warning <- function() {
  OpenAIR_state$python_warned <- NULL
  invisible(NULL)
}
