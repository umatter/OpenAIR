# Get a stored chatlog

This function returns a stored chatlog: by default the conversation of
[`chat()`](https://openair-lib.org/dev/reference/chat.md), or the one
stored under an id.
[`list_chatlogs()`](https://openair-lib.org/dev/reference/list_chatlogs.md)
lists the ids.

## Usage

``` r
get_chatlog(x = ".__CURRENTCHAT__")
```

## Arguments

- x:

  either a chatlog object, or a character string representing the id of
  a chatlog (the default is `".__CURRENTCHAT__"`, the current log of the
  chat()-function)

## Value

a chatlog object

## Errors

An id under which no chatlog is stored raises an error of class
`c("openair_chatlog_not_found", "openair_error", "error", "condition")`
that names the stored ids, with the unknown id in its `chatlog_id`
field.

## See also

[`list_chatlogs()`](https://openair-lib.org/dev/reference/list_chatlogs.md),
[`delete_chatlog()`](https://openair-lib.org/dev/reference/delete_chatlog.md),
[`clear_chatlog()`](https://openair-lib.org/dev/reference/clear_chatlog.md)

## Author

Ulrich Matter umatter@protonmail.com

## Examples

``` r
start_chat(initial_content = "You answer in one sentence.",
  chatlog_id = "demo")
#> Chatlog ID: demo
#>     role                     content
#> 1 system You answer in one sentence.
get_chatlog("demo")
#> Chatlog ID: demo
#>     role                     content
#> 1 system You answer in one sentence.
```
