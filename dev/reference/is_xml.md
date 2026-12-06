# Check if the provided string is in valid XML format.

The string is judged as XML text only: a file path or URL is never read,
and nothing is fetched from the network while parsing.

## Usage

``` r
is_xml(input_string)
```

## Arguments

- input_string:

  A character string to be checked for XML format. A character vector
  with more than one element is treated as the lines of one text.
  Windows (CRLF) line endings are accepted.

## Value

A single `TRUE` if the input is a well-formed XML document, otherwise
`FALSE`. Non-character input, `NA` elements and empty or blank strings
return `FALSE`.

## Author

Ulrich Matter umatter@protonmail.com

## Examples

``` r
is_xml('<?xml version="1.0"?><root><element>value</element></root>')
#> [1] TRUE
# TRUE

is_xml('<root><element>value</element></root>')
#> [1] TRUE
# TRUE (the XML declaration is optional)

is_xml('<root><element>value</element></root')
#> [1] FALSE
# FALSE

is_xml('')
#> [1] FALSE
# FALSE
```
