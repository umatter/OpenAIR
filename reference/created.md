# Extract Created DateTime from OpenAI API response

This function extracts the date-time string of when the response was
created from the parsed HTTP response of an API call to the OpenAI chat
completions endpoint.

## Usage

``` r
created(response)
```

## Arguments

- response:

  a list object representing the HTTP response

## Value

A `POSIXct` date-time in UTC, the time the response was created.

## Author

Ulrich Matter umatter@protonmail.com
