# Print a chatlog

A chatlog prints as its id followed by its messages.

## Usage

``` r
# S4 method for class 'chatlog'
show(object)
```

## Arguments

- object:

  A chatlog object.

## Value

`object`, invisibly.

## Examples

``` r
start_chat(initial_content = "You answer in one sentence.",
  chatlog_id = "demo")
#> Chatlog ID: demo
#>     role                     content
#> 1 system You answer in one sentence.
```
