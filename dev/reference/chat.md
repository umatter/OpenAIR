# Start or continue a chat conversation

This function starts or continues a chat conversation by adding the
user's message to the conversation. If the conversation does not exist,
a new one will be initiated. The response can be displayed in the
console, returned as a character string, or returned as the full
response object of the API (see
[`chat_completion()`](https://openair-lib.org/dev/reference/chat_completion.md)).

## Usage

``` r
chat(
  message,
  chatlog_id = ".__CURRENTCHAT__",
  output = c("message_to_console", "message", "response_object"),
  ...
)
```

## Arguments

- message:

  A character string representing the message to be added to the chat
  conversation.

- chatlog_id:

  A character string representing the ID of the chat conversation to
  start or continue. Default is `".__CURRENTCHAT__"`.

- output:

  A character string indicating the output format of the response:
  "message_to_console" (the default), "message", or "response_object".

- ...:

  Additional arguments to pass to the chat_completion() function.
  `chat()` keeps one reply per turn, so `n` other than 1 stops with an
  error before any request; use
  [`chat_completion`](https://openair-lib.org/dev/reference/chat_completion.md)
  for several completions.

## Value

Depending on the value of the 'output' argument, this function returns
one of the following:

- "message_to_console" (default): the response text is printed to the
  console, and `NULL` is returned invisibly.

- "message": the response text as a character string.

- "response_object": the full response object (see
  [`chat_completion()`](https://openair-lib.org/dev/reference/chat_completion.md)).

## Details

The request is built from a copy of the stored conversation. The user
message and the reply are stored together, and only once a valid reply
has arrived: if the request fails (an `openair_error` from
[`chat_completion`](https://openair-lib.org/dev/reference/chat_completion.md)),
the stored conversation is left exactly as it was, and a new
conversation is not created.

Only the `role` and `content` of each message are stored, so extra
fields of a response (`refusal`, `annotations`, ...) are never sent back
to the API. A reply without text content (e.g. a function call or a
refusal) gives a warning and is stored as an empty string `""`, so user
and assistant messages keep alternating; `output = "message"` then
returns `""`. Use `output = "response_object"` or
[`chat_completion`](https://openair-lib.org/dev/reference/chat_completion.md)
to see the full response.

## Author

Ulrich Matter umatter@protonmail.com

## Examples

``` r
if (FALSE) { # \dontrun{
# Start a new chat and print the response to the console
chat("What's the weather like today?")

# Continue the chat, but return the response as a character vector
response_text <- chat("What about tomorrow's weather?", output = "message")
} # }
```
