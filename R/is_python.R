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
#' @details The interpreter is the first of `python3`, `python` and `py` (the
#' Windows Python launcher) that is on the `PATH` and can run Python: each
#' candidate is tried once with `-c "import ast"`, and one that cannot run it,
#' such as the Microsoft Store alias that Windows puts on the `PATH` in place
#' of Python, is skipped. The choice is made once per session, except that a
#' candidate that did not answer within 10 seconds (a slow first start) is
#' tried again on the next call. Without a working interpreter, `is_python()`
#' warns (once per session) and returns `NA`.
#' @examples
#' \donttest{
#' # Needs a Python interpreter; without one, a warning and NA
#' # Valid Python code
#' is_python("print('Hello, World!')")
#'
#' # Invalid Python code (missing colon)
#' is_python("if x > 0\n    print(x)")
#' }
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
      warning("No working Python interpreter found: python3, python or py ",
        "is not on the PATH, cannot run Python (such as the Windows Store ",
        "alias, which is skipped) or did not answer within 10 seconds; ",
        "cannot check Python code. is_python() returns NA.", call. = FALSE)
    }
    return(NA)
  }

  # Write the input code to a temporary file
  temp_file <- tempfile(fileext = ".py")
  on.exit(unlink(temp_file), add = TRUE)
  writeLines(enc2utf8(code), temp_file, useBytes = TRUE)

  # Parse (never run) the file; a failed launch counts as "could not check"
  check <- paste0("import ast,sys; ",
    "ast.parse(open(sys.argv[1], encoding='utf-8').read())")
  status <- run_python(py, c("-c", shQuote(check), shQuote(temp_file)))

  if (identical(status, 0L)) {
    TRUE
  } else if (identical(status, 1L)) {
    FALSE
  } else {
    # timeout (124), or the interpreter could not be started or failed
    NA
  }
}

# Run a Python interpreter with `args`, output discarded and a 10-second
# timeout, and return its exit status (NA if it could not be started). The
# child process must not see the API key: it is unset for the call and
# restored afterwards (system2(env = ) would not work on Windows, where it
# only prefixes the command line).
run_python <- function(path, args) {
  old_key <- Sys.getenv("OPENAI_API_KEY", unset = NA)
  if (!is.na(old_key)) {
    Sys.unsetenv("OPENAI_API_KEY")
    on.exit(Sys.setenv(OPENAI_API_KEY = old_key), add = TRUE)
  }
  status <- tryCatch(
    suppressWarnings(system2(path, args = args,
      stdout = FALSE, stderr = FALSE, timeout = 10)),
    error = function(e) NA_integer_)
  as.integer(status)
}

# Whether the interpreter at `path` can run Python: TRUE if the probe exits 0,
# FALSE if it exits with any other status (the Windows Store alias for
# python3/python exits non-zero when given arguments), NA if that is unknown
# because the probe timed out (124) or could not be started.
python_works_at <- function(path) {
  status <- run_python(path, c("-c", shQuote("import ast")))
  if (is.na(status) || identical(status, 124L)) {
    NA
  } else {
    identical(status, 0L)
  }
}

# The Python interpreter used by is_python(): the first of python3, python and
# py that is on the PATH and can run Python, else "". Chosen once per session
# because is_python() runs after every conversion; reset_python_interpreter()
# forgets the choice. A failed search is cached only if every candidate failed
# for certain: if one timed out or could not be started (a slow first start),
# this call returns "" and the next one searches again.
python_interpreter <- function() {
  cached <- OpenAIR_state$python_interpreter
  if (!is.null(cached)) {
    return(cached)
  }
  found <- find_executables(c("python3", "python", "py"))
  unknown <- FALSE
  for (path in unname(found[nzchar(found)])) {
    works <- python_works_at(path)
    if (isTRUE(works)) {
      OpenAIR_state$python_interpreter <- path
      return(path)
    }
    if (is.na(works)) {
      unknown <- TRUE
    }
  }
  if (!unknown) {
    OpenAIR_state$python_interpreter <- ""
  }
  ""
}

# Sys.which(), wrapped so tests can mock the PATH lookup.
find_executables <- function(x) {
  Sys.which(x)
}

# Choose the interpreter again on the next call (used by tests).
reset_python_interpreter <- function() {
  OpenAIR_state$python_interpreter <- NULL
  invisible(NULL)
}

# Let is_python() warn again about a missing interpreter (used by tests).
reset_python_warning <- function() {
  OpenAIR_state$python_warned <- NULL
  invisible(NULL)
}
