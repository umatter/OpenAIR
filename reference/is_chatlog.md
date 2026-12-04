# Determine if an object is a chatlog

This function checks if an object is a chatlog: an S4 object of class
`chatlog` or of a class that extends it.

## Usage

``` r
is_chatlog(object)
```

## Arguments

- object:

  An R object to check

## Value

`TRUE` if the object is a chatlog, `FALSE` otherwise

## Author

Ulrich Matter umatter@protonmail.com

## Examples

``` r
is_chatlog("Hello, World!")
#> [1] FALSE
# [1] FALSE

chat <- new("chatlog")
is_chatlog(chat)
#> [1] TRUE
# [1] TRUE
```
