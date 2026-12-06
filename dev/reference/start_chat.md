# Start a new chat session

This function starts a new chat session: it creates a chatlog with one
initial message (by default the system message "You are a helpful
assistant.") and stores it under `chatlog_id`, replacing a chatlog
stored there before. Continue the conversation with
`chat(..., chatlog_id = chatlog_id)`.

`set_chatlog()` is the same without the `show` argument (its third
argument is `chatlog_id`); both remain for compatibility.

## Usage

``` r
start_chat(
  initial_role = "system",
  initial_content = "You are a helpful assistant.",
  show = FALSE,
  chatlog_id = NULL
)

set_chatlog(
  initial_role = "system",
  initial_content = "You are a helpful assistant.",
  chatlog_id = NULL
)
```

## Arguments

- initial_role:

  A character string, the role of the initial message (default
  `"system"`).

- initial_content:

  A character string, the content of the initial message.

- show:

  Logical, if TRUE, the current chat log is displayed via View().
  Default is FALSE.

- chatlog_id:

  A single non-empty character string, the ID of this conversation (or a
  chatlog, whose id is used). Per default, a new id is made up that no
  stored chatlog uses, of the form
  `".chatlog_<date and time>_<number>"`.

## Value

The new chatlog object (an S4 object of class `chatlog`), whose
`chatlog_id` slot holds the id it is stored under.

## Examples

``` r
# Start a new chat session with the default system message
cl <- start_chat()
cl@chatlog_id
#> [1] ".chatlog_20261206110436_1"

# Start a named chat session with a custom system message
cl <- start_chat(initial_content = "You answer in one sentence.",
  chatlog_id = "demo")
cl@messages
#>     role                     content
#> 1 system You answer in one sentence.

# set_chatlog() does the same
cl <- set_chatlog(initial_content = "Welcome to our chat!")
is_chatlog(cl)
#> [1] TRUE
```
