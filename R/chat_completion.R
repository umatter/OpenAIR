#' Generate Text Using the OpenAI API's Chat Endpoint
#'
#' This function generates natural language text in a conversational style using
#' the OpenAI API's chat endpoint. It takes a series of chat messages as input,
#' either as a data.frame or a chatlog object, and generates a text completion
#' based on the conversation history and the specified model parameters.
#'
#' By default, requests go to the OpenAI API. Set the environment variable
#' `OPENAI_BASE_URL` (e.g., to `https://openrouter.ai/api/v1`) to use another
#' OpenAI-compatible provider; the API key is then read from `OPENAI_API_KEY`.
#'
#' @param msgs A data.frame containing the chat history to generate text from or
#' a chatlog object
#' @param functions An optional list of functions to use for the function call.
#' @param function_call An optional list specifying the function call to use.
#' @param model A character string specifying the ID of the model to use.
#' The default value is the environment variable `OPENAI_MODEL` if set,
#' otherwise "gpt-3.5-turbo".
#' @param temperature An optional numeric scalar specifying the sampling
#' temperature to use.
#' @param max_tokens An optional integer scalar specifying the maximum number of
#' tokens to generate in the text.
#' @param n An optional integer scalar specifying the number of text completions
#' to generate.
#' @param stop An optional character string or character vector specifying one
#' or more stop sequences to use when generating the text.
#' @param presence_penalty An optional numeric scalar specifying the presence
#' penalty to use when generating the text. The default value is NULL.
#' @param frequency_penalty An optional numeric scalar specifying the frequency
#' penalty to use when generating the text. The default value is NULL.
#' @param best_of Deprecated and ignored: `best_of` belongs to the legacy
#' completions endpoint, which chat completions does not accept. Supplying it
#' gives a deprecation warning and it is not sent; use `n` for several
#' completions. The argument will be removed in a future version.
#' @param logit_bias An optional named numeric vector (or named list of
#' numbers) mapping token ids to a bias between -100 and 100, e.g.
#' `c("50256" = -100)` to ban token 50256. It is sent as a JSON object.
#' @param stream Streaming is not supported yet: `stream = TRUE` stops with an
#' error. The default is \code{FALSE}.
#' @param top_p An optional numeric scalar specifying the top p sampling ratio.
#' The default value is NULL.
#' @param user A unique identifier representing your end-user, which can help
#' OpenAI to monitor and detect abuse.
#'
#' @section Errors:
#' `chat_completion()` never returns `NULL`. An HTTP error raises a condition
#' of class `c("openair_api_error", "openair_error", "error", "condition")`
#' with the fields `status` (integer), `type`, `code` and `api_message`, taken
#' from the error object of the JSON body when there is one, and a message
#' such as `OpenAI API error 401 (invalid_api_key): Incorrect API key
#' provided`. A transport failure (no connection, DNS, timeout) raises
#' `c("openair_network_error", "openair_error", "error", "condition")` with
#' the original message (the original condition is in its `parent` field).
#' Catch both with `tryCatch(..., openair_error = function(e) ...)`.
#'
#' @section Timeout and retries:
#' The request is sent with [httr::RETRY()]. A response with status 429 (rate
#' limit) or 5xx, or a transport failure, is retried with exponential backoff
#' (1 s base, at most 30 s between tries; a 429's `Retry-After` header is
#' honoured); 400, 401, 403, 404 and 422 are not retried. Two options control
#' this:
#' * `options(TheOpenAIR.max_tries = 3)`: the number of tries in total
#'   (1 disables retrying).
#' * `options(TheOpenAIR.timeout = 120)`: the time limit in seconds for each
#'   try.
#'
#' @return The parsed response, a list with the elements `id`, `object`,
#' `created`, `model`, `choices` (a data.frame whose `message` column holds the
#' replies) and `usage`; see [messages()], [messages_content()] and [usage()].
#' @author Ulrich Matter umatter@protonmail.com
#' @seealso \url{https://platform.openai.com/docs/} for more information on the
#' OpenAI API.
#' @examples
#' \dontrun{
#' openai_api_key("your_api_key_here")
#' msgs_df <- data.frame(
#'   role = c(
#'     "system",
#'     "user",
#'     "assistant",
#'     "user"
#'   ),
#'   content = c(
#'     "You are a helpful assistant",
#'     "Who won the world series in 2020?",
#'     "The Los Angeles Dodgers won the World Series in 2020.",
#'     "Where was it played?"
#'   )
#' )
#' chat_completion(msgs_df)
#' }
#' @md
#' @export
chat_completion <- function(msgs, functions = NULL, function_call = NULL,
  model = Sys.getenv("OPENAI_MODEL", "gpt-3.5-turbo"), temperature = NULL, max_tokens = NULL, n = NULL,
  stop = NULL, presence_penalty = NULL, frequency_penalty = NULL,
  best_of = NULL, logit_bias = NULL, stream = FALSE, top_p = NULL,
  user = NULL) {
  # arguments chat completions does not support (MOD-3, CORE-5)
  if (isTRUE(stream)) {
    stop("Streaming is not supported yet: call chat_completion() with ",
      "stream = FALSE.", call. = FALSE)
  }
  if (!is.null(best_of)) {
    warning(structure(
      class = c("openair_deprecated", "deprecatedWarning", "warning",
        "condition"),
      list(message = paste0("`best_of` is deprecated and ignored: the chat ",
        "completions endpoint does not accept it. Use `n` for several ",
        "completions."), call = NULL)
    ))
  }
  if (!is.null(logit_bias)) {
    if (is.list(logit_bias)) {
      logit_bias <- unlist(logit_bias)
    }
    if (!is.numeric(logit_bias) || is.null(names(logit_bias)) ||
        !all(grepl("^[0-9]+$", names(logit_bias)))) {
      stop("`logit_bias` must be a numeric vector named by token ids, ",
        "e.g. c(\"50256\" = -100).", call. = FALSE)
    }
  }

  # the relevant API endpoint
  # (defaults to OpenAI; set the environment variable OPENAI_BASE_URL to use any
  # OpenAI-compatible provider, e.g., "https://openrouter.ai/api/v1")
  base_url <- sub("/+$", "", Sys.getenv("OPENAI_BASE_URL", "https://api.openai.com/v1"))
  API_ENDPOINT <- paste0(base_url, "/chat/completions")

  # Fetch api_key from environment variable
  api_key <- Sys.getenv("OPENAI_API_KEY")

  # Check that API key is provided
  if (is.null(api_key) | api_key == "") {
    stop(paste0("API key is missing. Provide it as the 'api_key' argument or ",
      "set it as the environment variable 'OPENAI_API_KEY'."))
  }

  # Check if part of a chat session
  if (is_chatlog(msgs)) {
    chatlog_id <- msgs@chatlog_id
    msgs <- msgs@messages
  } else {
    chatlog_id <- "No chat session id"
  }

  # Construct API request payload
  payload <- list(
    model = model,
    messages = msgs
  )

  if (!is.null(functions)) {
    # Currently, only two models support the 'functions' argument
    # TODO: stop or warn ?
    supported_models <- c("gpt-3.5-turbo-0613", "gpt-4-0613")
    if (!any(model %in% supported_models)) {
      stop("The 'functions' argument is currently only supported for the ",
        paste(supported_models, collapse = ", "), " models.")
    }
    payload$functions <- functions

    if (!is.null(function_call)) {
      payload$function_call <- function_call
    }
  }

  if (!is.null(max_tokens)) {
    payload$max_tokens <- max_tokens
  }
  if (!is.null(n)) {
    payload$n <- n
  }
  if (!is.null(stop)) {
    payload$stop <- stop
  }
  if (!is.null(temperature)) {
    payload$temperature <- temperature
  }
  if (!is.null(top_p)) {
    payload$top_p <- top_p
  }
  if (!is.null(presence_penalty)) {
    payload$presence_penalty <- presence_penalty
  }
  if (!is.null(frequency_penalty)) {
    payload$frequency_penalty <- frequency_penalty
  }
  if (!is.null(logit_bias)) {
    # a named list serialises as a JSON object: {"50256": -100}
    payload$logit_bias <- as.list(logit_bias)
  }
  if (!is.null(user)) {
    payload$user <- user
  }

  # Make API request: retry 429, 5xx and transport failures with backoff
  # (MOD-2); a transport failure that persists is an openair_network_error
  response <- tryCatch(
    httr::RETRY(
      "POST",
      url = API_ENDPOINT,
      httr::add_headers(`Authorization` = paste0("Bearer ", api_key)),
      httr::content_type_json(),
      httr::timeout(getOption("TheOpenAIR.timeout", 120)),
      body = jsonlite::toJSON(payload, auto_unbox = TRUE),
      times = getOption("TheOpenAIR.max_tries", 3),
      pause_base = 1,
      pause_cap = 30,
      terminate_on = c(400, 401, 403, 404, 422)
    ),
    error = abort_network_error
  )

  # an HTTP error is an openair_api_error (CORE-1)
  if (httr::http_error(response)) {
    abort_api_error(response)
  }

  # parse response
  jsonlite::fromJSON(
    httr::content(response, "text", encoding = "UTF-8"),
    simplifyVector = TRUE
  )
}
