# Delete a stored chatlog

This function removes a chatlog from the package's private chat
environment, so the conversation is gone. To keep the system message and
start over, use
[`clear_chatlog()`](https://openair-lib.org/dev/reference/clear_chatlog.md)
instead.

## Usage

``` r
delete_chatlog(chatlog_id)
```

## Arguments

- chatlog_id:

  The id of a stored chatlog, or a chatlog object. There is no default:
  give `".__CURRENTCHAT__"` to delete the conversation of
  [`chat()`](https://openair-lib.org/dev/reference/chat.md).

## Value

The deleted chatlog, invisibly.

## Errors

An id under which no chatlog is stored raises an
`openair_chatlog_not_found` error, as in
[`get_chatlog()`](https://openair-lib.org/dev/reference/get_chatlog.md).

## See also

[`list_chatlogs()`](https://openair-lib.org/dev/reference/list_chatlogs.md),
[`clear_chatlog()`](https://openair-lib.org/dev/reference/clear_chatlog.md)

## Examples

``` r
start_chat(chatlog_id = "demo")
#> Chatlog ID: demo
#>     role                      content
#> 1 system You are a helpful assistant.
delete_chatlog("demo")
"demo" %in% list_chatlogs()
#> [1] FALSE
```
