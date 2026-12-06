# Set the OpenAI API key for the current R session

This function sets the environment variable `OPENAI_API_KEY`, which
[`chat_completion()`](https://openair-lib.org/dev/reference/chat_completion.md)
and every function built on it read, for the current R session only.

## Usage

``` r
openai_api_key(api_key)
```

## Arguments

- api_key:

  A character string containing the OpenAI API key. Leading and trailing
  whitespace is removed; a key that is empty or holds spaces or quotes
  is refused.

## Value

`NULL`, invisibly; the function is called for its side effect.

## Details

The recommended way to give TheOpenAIR your key is not this function but
your `~/.Renviron` file, which R reads at startup: add the line
`OPENAI_API_KEY=<your key>` (open the file with
`usethis::edit_r_environ()` or any editor) and restart R. The key then
stays out of your scripts and your `.Rhistory`. Use `openai_api_key()`
for a one-off session, preferably with a key that is not typed into the
script: in RStudio, e.g. `openai_api_key(rstudioapi::askForPassword())`
([`rstudioapi::askForPassword()`](https://rstudio.github.io/rstudioapi/reference/askForPassword.html)
fails outside RStudio); elsewhere, e.g.
`openai_api_key(readline("OpenAI API key: "))` in an interactive
session, though that shows the key as you paste it.

A key is required for the OpenAI API (`api.openai.com`); another
OpenAI-compatible provider set with `OPENAI_BASE_URL` may not need one,
see
[`chat_completion()`](https://openair-lib.org/dev/reference/chat_completion.md).

## See also

<https://developers.openai.com/api/reference/overview> for more
information on the OpenAI API.

## Author

Ulrich Matter umatter@protonmail.com

## Examples

``` r
if (FALSE) { # \dontrun{
# Better: put OPENAI_API_KEY=<your key> in ~/.Renviron and restart R.
# For this session only, without the key in the script (in RStudio):
openai_api_key(rstudioapi::askForPassword("OpenAI API key"))
# outside RStudio, in an interactive session:
openai_api_key(readline("OpenAI API key: "))
} # }
```
