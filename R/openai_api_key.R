#' Set the OpenAI API key for the current R session
#'
#' This function sets the environment variable `OPENAI_API_KEY`, which
#' [chat_completion()] and every function built on it read, for the current
#' R session only.
#'
#' The recommended way to give TheOpenAIR your key is not this function but
#' your `~/.Renviron` file, which R reads at startup: add the line
#' `OPENAI_API_KEY=<your key>` (open the file with
#' `usethis::edit_r_environ()` or any editor) and restart R. The key then
#' stays out of your scripts and your `.Rhistory`. Use `openai_api_key()` for
#' a one-off session, preferably with a key that is not typed into the
#' script: in RStudio, e.g. `openai_api_key(rstudioapi::askForPassword())`
#' (`rstudioapi::askForPassword()` fails outside RStudio); elsewhere, e.g.
#' `openai_api_key(readline("OpenAI API key: "))` in an interactive session,
#' though that shows the key as you paste it.
#'
#' A key is required for the OpenAI API (`api.openai.com`); another
#' OpenAI-compatible provider set with `OPENAI_BASE_URL` may not need one, see
#' [chat_completion()].
#'
#' @param api_key A character string containing the OpenAI API key. Leading
#' and trailing whitespace is removed; a key that is empty or holds spaces or
#' quotes is refused.
#' @return `NULL`, invisibly; the function is called for its side effect.
#' @author Ulrich Matter umatter@protonmail.com
#' @seealso <https://developers.openai.com/api/reference/overview> for more
#'   information on the OpenAI API.
#' @examples
#' \dontrun{
#' # Better: put OPENAI_API_KEY=<your key> in ~/.Renviron and restart R.
#' # For this session only, without the key in the script (in RStudio):
#' openai_api_key(rstudioapi::askForPassword("OpenAI API key"))
#' # outside RStudio, in an interactive session:
#' openai_api_key(readline("OpenAI API key: "))
#' }
#' @export
openai_api_key <- function(api_key) {
  # the error never repeats the key (SEC-5)
  if (!is.character(api_key) || length(api_key) != 1 || is.na(api_key)) {
    stop("The API key must be a single character string.", call. = FALSE)
  }
  api_key <- trimws(api_key)
  if (!nzchar(api_key) || grepl("[[:space:]\"'`]", api_key)) {
    stop("The API key is empty or holds spaces or quotes; copy it again ",
      "without them.", call. = FALSE)
  }
  Sys.setenv(OPENAI_API_KEY = api_key)
  invisible(NULL)
}
