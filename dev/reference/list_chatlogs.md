# List the stored chatlogs

This function lists the ids of every chatlog stored in the package's
private chat environment, including the conversation of
[`chat()`](https://openair-lib.org/dev/reference/chat.md)
(`".__CURRENTCHAT__"`) and those of
[`write_code()`](https://openair-lib.org/dev/reference/write_code.md)
and [`edit_code()`](https://openair-lib.org/dev/reference/edit_code.md),
whose ids start with a dot.

## Usage

``` r
list_chatlogs()
```

## Value

A sorted character vector of chatlog ids (`character(0)` if none is
stored).

## See also

[`get_chatlog()`](https://openair-lib.org/dev/reference/get_chatlog.md),
[`delete_chatlog()`](https://openair-lib.org/dev/reference/delete_chatlog.md)

## Examples

``` r
start_chat(chatlog_id = "demo")
#> Chatlog ID: demo
#>     role                      content
#> 1 system You are a helpful assistant.
list_chatlogs()
#> [1] "demo"  "demo2"
```
