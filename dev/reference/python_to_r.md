# Convert Python code to R code

This function takes a Python code file or character string as input and
attempts to convert the code to R using the OpenAI API. Before the
request it stops on empty input and warns if the input does not parse as
Python (when a Python interpreter is available to check it). It reports
the total tokens used, when the API returns that number, and warns if
the output might not be valid R code.

## Usage

``` r
python_to_r(py, ..., overwrite = FALSE)
```

## Arguments

- py:

  A file path or character string containing the Python code to be
  converted.

- ...:

  Additional arguments to pass to the chat_completion() function.

- overwrite:

  Logical. If `FALSE` (default), the function stops before calling the
  API when the output file already exists; if `TRUE`, it replaces it.
  Only used for file input.

## Value

For literal text or a URL: the converted R code as a character string,
returned visibly; nothing is written. For a file: the converted R code
is written to a new file with the same name and a ".R" extension, and
its path is returned invisibly. For file input, output that does not
parse as R is not written: the function stops with an error of class
`openair_invalid_output` whose `output` field holds the converted code.
Literal or URL input returns such output all the same, with a message
that it may be invalid. Empty input stops with an error of class
`openair_empty_input` before any API call.

## Examples

``` r
if (FALSE) { # \dontrun{
# Convert a Python code string to R code
python_code <- "x = 5"
r_code <- python_to_r(python_code)
print(r_code)

# Convert a Python code file to an R code file (path returned invisibly)
python_file <- "path/to/your/python_file.py"
r_file <- python_to_r(python_file)
cat(readLines(r_file), sep = "\n")
} # }
```
