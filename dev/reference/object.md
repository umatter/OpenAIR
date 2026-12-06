# Extract object information from OpenAI API response

This function extracts the object data from the parsed HTTP response of
an API call to the OpenAI chat completions endpoint (provides
information about the endpoint).

## Usage

``` r
object(response)
```

## Arguments

- response:

  a list object representing the HTTP response

## Value

A character string, the object type of the response (`"chat.completion"`
for the chat completions endpoint).

## Author

Ulrich Matter umatter@protonmail.com

## Examples

``` r
# A hand-built response, shaped like the list chat_completion() returns
response <- list(id = "chatcmpl-123", object = "chat.completion",
  created = 1700000000, model = "gpt-4o-mini",
  usage = list(prompt_tokens = 5, completion_tokens = 3, total_tokens = 8),
  choices = data.frame(index = 0))
response$choices$message <- data.frame(role = "assistant", content = "Hi!")
object(response)
#> [1] "chat.completion"
```
