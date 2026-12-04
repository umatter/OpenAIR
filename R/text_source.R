# Internal: how read_text(), read_text_batches() and count_tokens() read their
# `text` argument (TEXT-8). The caller checks it is a single string.
# - text containing a newline is literal text;
# - an existing regular file (not a directory) is a file;
# - an http(s) URL is a URL;
# - anything else is literal text. A string that looks like a file path (no
#   whitespace, a common file extension) or names a directory is still used
#   as text, with a warning, so a mistyped path is noticed.
# Returns "literal", "file" or "url".
text_source <- function(text) {
  if (grepl("\n", text, fixed = TRUE)) {
    return("literal")
  }
  if (is_regular_file(text)) {
    return("file")
  }
  if (is_url(text)) {
    return("url")
  }
  if (isTRUE(suppressWarnings(dir.exists(text)))) {
    cli::cli_warn(c("{.path {text}} is a directory, not a file.",
      "i" = "It is used as literal text."))
  } else if (looks_like_path(text)) {
    cli::cli_warn(c(
      "{.val {text}} looks like a file path, but no such file exists.",
      "i" = "It is used as literal text."))
  }
  "literal"
}

# TRUE if `text` is an http(s) URL, the only kind read_text() fetches. Replaces
# R.utils::isUrl() (PKG-15).
is_url <- function(text) {
  grepl("^https?://[^[:space:]]+$", text, ignore.case = TRUE)
}

# TRUE if `path` names an existing regular file (not a directory). A string too
# long to be a path is not one (file.info() would warn).
is_regular_file <- function(path) {
  isTRUE(suppressWarnings(utils::file_test("-f", path)))
}

# A single token ending in a common file extension, e.g. "script.py".
looks_like_path <- function(text) {
  extensions <- c("r", "rmd", "qmd", "rnw", "rd", "rda", "rds", "py", "ipynb",
    "java", "js", "ts", "c", "cc", "cpp", "h", "hpp", "jl", "sql", "sh", "m",
    "txt", "md", "markdown", "csv", "tsv", "json", "xml", "yml", "yaml",
    "html", "htm", "tex", "bib", "log", "pdf", "doc", "docx")
  !grepl("[[:space:]]", text) &&
    tolower(sub("^.*\\.", "", text)) %in% extensions &&
    grepl("[^./\\\\]\\.[^./\\\\]+$", text)
}

# The lines of `text` read from its source; LF and CRLF line endings.
read_source_lines <- function(text, source = text_source(text)) {
  switch(source,
    file = readLines(text, warn = FALSE, encoding = "UTF-8"),
    url = split_lines(fetch_url_text(text)),
    literal = split_lines(text)
  )
}

split_lines <- function(text) {
  if (!nzchar(text)) {
    return(character(0))
  }
  strsplit(text, "\r?\n")[[1]]
}

# The body of an http(s) URL as text. Uses the TheOpenAIR.timeout option (in
# seconds, default 120) and stops on a transport error or an HTTP error status,
# so an error page is never read as the document (TEXT-12).
fetch_url_text <- function(url) {
  timeout <- request_option("TheOpenAIR.timeout", 120)
  req <- httr2::request(url) %>%
    httr2::req_timeout(timeout) %>%
    httr2::req_error(is_error = function(resp) FALSE)
  response <- tryCatch(
    httr2::req_perform(req),
    httr2_failure = function(e) {
      cli::cli_abort("Could not read {.url {url}}.", parent = e,
        call = NULL)
    })
  status <- httr2::resp_status(response)
  if (status >= 400) {
    cli::cli_abort(c("Could not read {.url {url}}.",
      "x" = "The server answered with HTTP status {status}."),
      call = NULL)
  }
  response_text(response)
}
