# Count the number of tokens in a text string

This function takes a file path, URL or character string as input and
returns the number of tokens in the text. Tokens are defined as words
and/or special characters. This is an offline approximation; it is not
the tokenization an OpenAI model uses.

## Usage

``` r
count_tokens(text)
```

## Arguments

- text:

  A single character string: a file path, an http(s) URL or the text to
  be tokenized. It is interpreted as in
  [`read_text()`](https://openair-lib.org/dev/reference/read_text.md); a
  URL is downloaded with the timeout of the `TheOpenAIR.timeout` option
  (default 120 seconds), and an HTTP error status is an error, so an
  error page is never counted.

## Value

An integer representing the number of tokens in the text.

## Examples

``` r
# A character string
count_tokens("This is a test string.")
#> [1] 6

# A file path
test_file_path <- tempfile()
writeLines("This is a test.", test_file_path)
count_tokens(test_file_path)
#> [1] 5
file.remove(test_file_path)
#> [1] TRUE

if (FALSE) { # \dontrun{
# A URL (needs an internet connection)
count_tokens("https://www.r-project.org/Licenses/GPL-3")
} # }
```
