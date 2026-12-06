# Extract Entities from a Text

This function takes a character string or a path to a text file and
returns a tibble describing the entities found in the text. The type of
entities to be searched for and extracted can be defined by the user.

## Usage

``` r
extract_entities(
  text,
  entity_types = c("locations", "persons", "organizations"),
  batch_size = NULL,
  ...
)
```

## Arguments

- text:

  A character string containing the text to be processed, a path to a
  text file, or a URL (see
  [`read_text()`](https://openair-lib.org/dev/reference/read_text.md)).

- entity_types:

  A character vector containing names of entity types to be extracted.
  Defaults to c("locations", "persons", "organizations").

- batch_size:

  An integer: the number of lines sent per request (one API call per
  batch). Set this to NULL to process all at once.

- ...:

  Additional arguments to pass to the chat_completion() function.

## Value

A tibble with the character columns `name`, `entity_type` and
`description`, one row per entity, the batches' rows in order. Nothing
is written. Empty input (error class `openair_empty_input`) stops before
any API call. The reply is read as CSV text, never as a path; a reply
without the three columns stops with an error of class
`openair_invalid_output` whose `output` field holds the reply.

## Author

Ulrich Matter umatter@protonmail.com

## Examples

``` r
if (FALSE) { # \dontrun{
extract_entities("Hello, how are you?")
extract_entities("path/to/text/file.txt",  batch_size = 100)
} # }
```
