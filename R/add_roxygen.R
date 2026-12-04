#' Add Roxygen2 documentation to R functions
#'
#' This function adds Roxygen2 documentation to the R functions defined in a
#' file, a URL or a character string. Every function assigned at the top level
#' (`f <- function(x) ...`) that has no roxygen block yet is sent to the API on
#' its own, one request per function, and the block returned is inserted
#' directly above that function's definition. Functions that already have
#' roxygen documentation (a `#'` line directly above them, blank lines aside)
#' are left as they are and not sent. A function that starts on a line of an
#' earlier one (`f <- function() 1; g <- function() 2`) has no line of its own
#' for a block: it is skipped with a warning naming it. The code itself is only
#' parsed, never evaluated.
#'
#' @param file A file path, URL or character string with the R function(s) to
#' document (see [read_text()]).
#' @param overwrite Logical. If `FALSE` (default), the function stops before
#' calling the API when the output file (`<name>_documented.<ext>`) already
#' exists; if `TRUE`, it replaces it. Only used for file input. The input file
#' itself is never modified.
#' @param ... Additional arguments to pass to the chat_completion() function.
#' @return The documented code: the input with each new roxygen2 block
#' inserted above its function. For literal text or a URL it is returned as a
#' character string, visibly; nothing is written. For a file path it is written
#' to a new file next to the input, `<name>_documented.<ext>`, whose path is
#' returned invisibly; the input file is left untouched.
#'
#' Errors, all before anything is written: empty input (class
#' `openair_empty_input`) or input without an R function stops before any API
#' call, as does input whose functions are all documented already (class
#' `openair_nothing_to_document`); a reply without any `#'` line stops with an
#' error of class `openair_invalid_output` whose `output` field holds the
#' reply.
#' @examples
#' \dontrun{
#' # Returns the code with a roxygen2 block above `add_one`
#' add_roxygen("add_one <- function(x) x + 1")
#'
#' # Writes path/to/funs_documented.R
#' add_roxygen("path/to/funs.R")
#' }
#' @export
#' @author Ulrich Matter umatter@protonmail.com

add_roxygen <- function(file, ..., overwrite = FALSE) {

  # the code as one string; empty input stops before the call (HELP-15)
  input <- helper_input(file)

  # make sure the input holds an R function (only parsed, never run)
  if (!contains_r_func(input$text)) {
    stop("The input does not contain a valid R function.", call. = FALSE)
  }

  # the top-level function definitions without docs (HELP-16); a definition
  # that starts on a line of an earlier one has no line of its own for a block
  funs <- r_function_defs(input$lines)
  if (any(funs$shared)) {
    skipped <- funs$name[funs$shared]
    cli::cli_warn(c(
      "{.fn {skipped}} start{?s/} on a line of an earlier function and {?is/are} not documented.",
      "i" = "Put each function on its own line to document it."))
  }
  todo <- funs[!funs$documented & !funs$shared, , drop = FALSE]
  if (nrow(todo) == 0) {
    cli::cli_abort(
      "Every function in the input already has roxygen2 documentation; nothing was sent to the API.",
      class = "openair_nothing_to_document", call = NULL)
  }

  # output goes to <name>_documented.<ext>; never overwrite an existing file
  # unless asked to (checked before the call)
  suffix <- paste0("_documented", file_extension(input$file))
  check_overwrite(output_path(input$file, suffix), overwrite)

  # one request per function; every reply must hold a roxygen block
  blocks <- lapply(seq_len(nrow(todo)), function(i) {
    src <- paste0(input$lines[todo$first[i]:todo$last[i]], collapse = "\n")
    reply <- run_template(add_roxygen_prompt, src, ...,
      what = paste0("roxygen2 documentation for ", todo$name[i], "()"))
    block <- extract_roxygen2(reply)
    if (!nzchar(block)) {
      cli::cli_abort(c(
        "The reply for {.fn {todo$name[i]}} holds no roxygen2 lines; nothing was written.",
        "i" = "The reply is in the {.field output} field of this error."),
        class = "openair_invalid_output", output = reply, call = NULL)
    }
    sub("^\\s+", "", strsplit(block, "\n", fixed = TRUE)[[1]])
  })

  # insert each block directly above its function, at its indentation
  documented <- input$lines
  for (i in order(todo$first, decreasing = TRUE)) {
    line <- documented[todo$first[i]]
    indent <- sub("^(\\s*).*$", "\\1", line)
    documented <- append(documented, paste0(indent, blocks[[i]]),
      after = todo$first[i] - 1)
  }
  output <- paste0(documented, collapse = "\n")

  # literal or URL input: the code; file input: the path written (DESIGN-2)
  deliver_output(output, input$file, suffix, overwrite = overwrite,
    what = "documented code")
}

# The top-level function definitions in `lines` (a character vector, one
# line per element): a data.frame with the function's name, its first and last
# line, whether it already has roxygen docs (the closest non-blank line above
# it starts with #'), and whether it is `shared`: it starts on a line of an
# earlier definition (e.g. `f <- function() 1; g <- function() 2`), so a block
# above it would land above or inside that one. The code is parsed, never
# evaluated.
r_function_defs <- function(lines) {
  exprs <- parse(text = paste0(lines, collapse = "\n"), keep.source = TRUE)
  srcrefs <- attr(exprs, "srcref")
  keep <- vapply(exprs, is_function_assignment, logical(1))
  first <- vapply(srcrefs[keep], function(s) as.integer(s[1]), integer(1))
  last <- vapply(srcrefs[keep], function(s) as.integer(s[3]), integer(1))
  name <- vapply(exprs[keep], function(e) {
    paste0(deparse(e[[2]]), collapse = "")
  }, character(1))
  documented <- vapply(first, function(l) {
    above <- lines[seq_len(l - 1)]
    above <- above[nzchar(trimws(above))]
    length(above) > 0 && grepl("^\\s*#'", above[length(above)])
  }, logical(1))
  # srcrefs come in source order, so an earlier definition ends at or before
  # the running maximum of `last`
  ends_before <- c(0L, cummax(last)[-length(last)])[seq_along(first)]
  shared <- first <= ends_before
  data.frame(name = name, first = first, last = last,
    documented = documented, shared = shared, stringsAsFactors = FALSE)
}
