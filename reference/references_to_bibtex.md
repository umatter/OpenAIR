# Convert references in plain text to BibTeX format

This function takes a character string or a file path to plain text
references and converts them into BibTeX format. The function reads the
input text, processes it, and returns a character string containing the
references in BibTeX format. If a file path is provided, the function
instead writes the BibTeX entries to a .bib file in the same directory.

## Usage

``` r
references_to_bibtex(references, ..., overwrite = FALSE)
```

## Arguments

- references:

  A character string or a file path to a file containing the plain text
  references to convert.

- ...:

  Additional arguments to pass to the chat_completion() function.

- overwrite:

  Logical. If `FALSE` (default), the function stops before calling the
  API when the output file already exists; if `TRUE`, it replaces it.
  Only used for file input.

## Value

For literal text or a URL: a character string containing the references
in BibTeX format, returned visibly; nothing is written. For a file path:
the BibTeX entries are written to a .bib file with the same name in the
same directory, and its path is returned invisibly. Empty input stops
with an error of class `openair_empty_input` before any API call.

## See also

<https://ctan.org/pkg/bibtex> for more information on BibTeX format

## Author

Ulrich Matter umatter@protonmail.com

## Examples

``` r
if (FALSE) { # \dontrun{
# Convert plain text references to BibTeX format
references <- "Doe, J., & Smith, J. (2020). The title of the paper.
Journal of Scientific Computing, 12, 45-67."
references_to_bibtex(references)
} # }
```
