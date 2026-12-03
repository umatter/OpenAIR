# Internal: split a reply into text and fenced code segments (TEXT-1, TEXT-13).
#
# Shared by clean_output() and parse_response(). The text is read line by line
# (LF or CRLF line endings):
# - an opening fence is a line of 3 or more backticks, optionally indented,
#   followed by an info string without backticks (```r, ```{r label}, ...);
# - the block ends at a line holding the same number of backticks and nothing
#   else, or at the end of the text;
# - the info string is dropped; its first word, or the engine of an Rmd
#   chunk header such as {r ...}, becomes the block's language;
# - the lines inside a block are returned exactly as they are, joined by "\n".
# Text segments are trimmed; whitespace-only text segments are dropped.
#
# Returns a list of segments, each list(type = "text", content = ...) or
# list(type = "code", content = ..., language = ...).
fence_segments <- function(text) {
  lines <- strsplit(text, "\r?\n")[[1]]
  open_re <- "^[ \t]*(`{3,})([^`]*)$"
  close_re <- "^[ \t]*(`{3,})[ \t]*$"

  segments <- list()
  buffer <- character(0)
  in_code <- FALSE
  fence <- ""
  language <- ""

  add_text <- function(buffer) {
    content <- trimws(paste(buffer, collapse = "\n"))
    if (nzchar(content)) {
      segments[[length(segments) + 1]] <<- list(type = "text",
        content = content)
    }
  }
  add_code <- function(buffer, language) {
    segments[[length(segments) + 1]] <<- list(type = "code",
      content = paste(buffer, collapse = "\n"), language = language)
  }

  for (line in lines) {
    if (!in_code) {
      m <- regmatches(line, regexec(open_re, line))[[1]]
      if (length(m) > 0) {
        add_text(buffer)
        buffer <- character(0)
        in_code <- TRUE
        fence <- m[2]
        language <- fence_language(m[3])
      } else {
        buffer <- c(buffer, line)
      }
    } else {
      m <- regmatches(line, regexec(close_re, line))[[1]]
      if (length(m) > 0 && identical(m[2], fence)) {
        add_code(buffer, language)
        buffer <- character(0)
        in_code <- FALSE
      } else {
        buffer <- c(buffer, line)
      }
    }
  }
  if (in_code) {
    add_code(buffer, language)
  } else {
    add_text(buffer)
  }
  segments
}

# The language named by a fence's info string: its first word, or the engine of
# an Rmd chunk header ("{r label, echo=FALSE}" -> "r"); "plaintext" if none.
fence_language <- function(info) {
  info <- trimws(info)
  if (startsWith(info, "{")) {
    info <- sub("^\\{[ \t]*\\.?", "", info)
    language <- sub("[ \t,}].*$", "", info)
  } else {
    language <- sub("[ \t].*$", "", info)
  }
  language <- tolower(language)
  if (!nzchar(language)) "plaintext" else language
}

# Internal: stop unless `x` is a single non-NA string (TEXT-9).
check_string <- function(x, arg = deparse(substitute(x)),
  call = parent.frame()) {
  if (!is.character(x) || length(x) != 1 || is.na(x)) {
    cli::cli_abort(c("{.arg {arg}} must be a single string.",
      "x" = "It is {describe_input(x)}."), call = call)
  }
  invisible(x)
}

describe_input <- function(x) {
  if (is.null(x)) {
    return("NULL")
  }
  if (is.character(x) && length(x) == 1 && is.na(x)) {
    return("NA")
  }
  paste0("a ", class(x)[1], " vector of length ", length(x))
}
