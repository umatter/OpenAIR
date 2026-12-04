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
