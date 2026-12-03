# The one request pipeline of the template helpers (DESIGN-1, DESIGN-2).
# Not exported.

# A helper's input as one string: read_text() decides whether `x` is literal
# text, a file or a URL (TEXT-8), the lines are joined with "\n", and empty or
# blank input stops here, before any other check or API call (HELP-15).
# Returns list(text, file, lines); `file` is the path or URL, or
# "character string" for literal input (see write_output()).
helper_input <- function(x) {
  df <- read_text(x)
  text <- paste0(df$text, collapse = "\n")
  check_input_text(text)
  list(text = text, file = unique(df$file), lines = df$text)
}

# Stop unless every input is a non-blank string (HELP-15).
check_input_text <- function(inputs) {
  blank <- !is.character(inputs) || length(inputs) == 0 ||
    anyNA(inputs) || any(!nzchar(trimws(inputs)))
  if (blank) {
    cli::cli_abort(
      "The input is empty; nothing was sent to the API.",
      class = "openair_empty_input", call = NULL)
  }
  invisible(inputs)
}

# Stop if the inputs hold more than `max_input_words` tokens as count_tokens()
# counts them (words and punctuation; an approximation, not the model's
# tokenizer) (HELP-18).
check_input_size <- function(inputs, max_input_words) {
  n <- count_text_tokens(inputs)
  if (n > max_input_words) {
    cli::cli_abort(c(
      "The input has {n} tokens, more than the limit of {max_input_words}; nothing was sent to the API.",
      "i" = "Tokens are words and punctuation as counted by {.fn count_tokens}, an approximation of the model's tokens."),
      class = "openair_input_too_long", n_tokens = n,
      limit = max_input_words, call = NULL)
  }
  invisible(inputs)
}

# Report a response's token usage, if the response has a usage block (it is
# optional for OpenAI-compatible servers) (HELP-17).
report_usage <- function(resp) {
  total <- tryCatch(resp$usage$total_tokens, error = function(e) NULL)
  if (is.numeric(total) && length(total) == 1 && !is.na(total)) {
    cli::cli_inform("Total tokens used: {total}")
  }
  invisible(resp)
}

# Fill a prompt template and return the model's reply as cleaned text.
#
# template is a messages data.frame (role, content) from R/sysdata.rda; the
# last row's content holds one %s per element of `inputs` (see
# data-raw/prompts.R). Steps, in order:
# 1. every input must be non-blank (HELP-15) and, with max_input_words, the
#    inputs together no longer than that many tokens (HELP-18), both checked
#    before the paid call;
# 2. the inputs are sprintf-ed into the last row, always as arguments, never
#    as part of the format;
# 3. chat_completion(template, ...);
# 4. the token usage is reported when the response has it (HELP-17);
# 5. check_finish_reason(action = "error"): a truncated, filtered or empty
#    reply stops with "openair_incomplete_response" (HELP-9);
# 6. messages_content() then clean_output(): the code without its fences.
# `what` names the output in the progress message ("R code").
run_template <- function(template, inputs, ..., max_input_words = NULL,
  what) {
  check_input_text(inputs)
  if (!is.null(max_input_words)) {
    check_input_size(inputs, max_input_words)
  }

  n_msgs <- nrow(template)
  template$content[n_msgs] <- do.call(sprintf,
    c(list(fmt = template$content[n_msgs]), as.list(inputs)))

  cli::cli_alert_info("Generating {what}. Hold on tight!")
  resp <- chat_completion(template, ...)
  report_usage(resp)
  check_finish_reason(resp, action = "error")

  resp %>%
    messages_content() %>%
    utils::head(1) %>%
    clean_output()
}

# Hand a helper's output back (DESIGN-2). For file input the text is written
# through write_output() (next to the input, or to output_file) and the path is
# returned invisibly; for literal or URL input nothing is written and the text
# is returned visibly. `valid = FALSE` refuses to write (see write_output()).
deliver_output <- function(output, input_file, ext_or_suffix,
  output_file = NULL, overwrite = FALSE, valid = TRUE, what = "code") {
  path <- write_output(output, input_file, ext_or_suffix,
    output_file = output_file, overwrite = overwrite, valid = valid,
    what = what)
  if (is.null(path)) {
    return(output)
  }
  cli::cli_alert_success("Wrote {what} to {.file {path}}.")
  invisible(path)
}
