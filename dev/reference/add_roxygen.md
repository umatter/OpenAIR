# Add Roxygen2 documentation to R functions

This function adds Roxygen2 documentation to the R functions defined in
a file, a URL or a character string. Every function assigned at the top
level (`f <- function(x) ...`) that has no roxygen block yet is sent to
the API on its own, one request per function, and the block returned is
inserted directly above that function's definition. Functions that
already have roxygen documentation (a `#'` line directly above them,
blank lines aside) are left as they are and not sent. A function that
starts on a line of an earlier one
(`f <- function() 1; g <- function() 2`) has no line of its own for a
block: it is skipped with a warning naming it. The code itself is only
parsed, never evaluated.

## Usage

``` r
add_roxygen(file, ..., overwrite = FALSE)
```

## Arguments

- file:

  A file path, URL or character string with the R function(s) to
  document (see
  [`read_text()`](https://openair-lib.org/dev/reference/read_text.md)).

- ...:

  Additional arguments to pass to the chat_completion() function.

- overwrite:

  Logical. If `FALSE` (default), the function stops before calling the
  API when the output file (`<name>_documented.<ext>`) already exists;
  if `TRUE`, it replaces it. Only used for file input. The input file
  itself is never modified.

## Value

The documented code: the input with each new roxygen2 block inserted
above its function. For literal text or a URL it is returned as a
character string, visibly; nothing is written. For a file path it is
written to a new file next to the input, `<name>_documented.<ext>`,
whose path is returned invisibly; the input file is left untouched.

Errors, all before anything is written: empty input (class
`openair_empty_input`) or input without an R function stops before any
API call, as does input whose functions are all documented already
(class `openair_nothing_to_document`); a reply without any `#'` line
stops with an error of class `openair_invalid_output` whose `output`
field holds the reply.

## Author

Ulrich Matter umatter@protonmail.com

## Examples

``` r
if (FALSE) { # \dontrun{
# Returns the code with a roxygen2 block above `add_one`
add_roxygen("add_one <- function(x) x + 1")

# Writes path/to/funs_documented.R
add_roxygen("path/to/funs.R")
} # }
```
