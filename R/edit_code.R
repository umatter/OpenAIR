#' Edit code based on user's input
#'
#' The `edit_code` function prompts the user to provide a plain English
#' description of how the code in a given file should be modified. The function
#' then generates the modified code based on the user's input and writes it back
#' to the specified file. Only code is written: the code block of the reply, or
#' a reply without one that is entirely R code. If neither is returned (e.g. code
#' lines mixed with prose), the file is left unchanged.
#'
#' `edit_code()` is interactive: it reads the instructions from the console, and
#' in a non-interactive session (e.g. `Rscript`) it stops at once with an error
#' of class `openair_not_interactive`. In RStudio the file is shown in the
#' editor; elsewhere it is only rewritten. The instructions and the reply are
#' stored in the session only once a complete reply has arrived.
#'
#' @param filename A character string representing the name of the file
#' containing the code to be edited.
#' @param chatlog_id An optional character string, the ID of the chatlog that
#' keeps the conversation history. The default, `NULL`, uses one session per
#' file, keyed by the file's normalized path, so other files are never sent
#' along, and a session started by [write_code()] on the same file continues.
#' @param ... Additional arguments to pass to the chat_completion() function.
#' @return Returns the name of the file containing the modified code.
#'
#' @examples
#' \dontrun{
#' # Edit code in an existing file based on user input
#' f <- tempfile(fileext = ".R")
#' writeLines("x <- c(3, 1, 2)", f)
#' modified_code_file <- edit_code(f)
#'
#' # Check the content of the modified code file
#' cat(readLines(modified_code_file), sep = "\n")
#'
#' # Clean up
#' unlink(f)
#' }
#' @export
edit_code <- function(filename, chatlog_id = NULL, ...) {
    # interactive by design (HELP-7)
    check_interactive("edit_code")
    # a directory is not a file to edit (read_text() would take its name as
    # literal code)
    if (!is_regular_file(filename)){
      stop("Did not find ", filename, " !",
        "Are you sure this is the right path?\n")
    }

    # one session per file unless the caller names one (HELP-10)
    if (is.null(chatlog_id)) {
      chatlog_id <- code_session_id(filename)
    }

    # import, process text
    imported_code_to_edit <- read_text(filename)
    code_to_edit <-
      imported_code_to_edit$text %>%
      paste0(collapse = "\n")

    # show the file to edit (RStudio only)
    open_in_rstudio(filename)

    # Initialize the instructions text
    input_text <- c("Here is the code I am currently working on:\n",
                    code_to_edit)

    # Prompt the user for input, and add each line to the input vector
    cli::cli_h2(paste0("Explain in plain English how the code should be ",
      "modified. Type 'GO!' to finish.\n"))
    while (TRUE) {
      input_line <- read_line("Instruction:")
      if (tolower(input_line) == "go!") {
        break
      }
      input_text <- c(input_text, input_line)
    }

    # make prompt more robust
    instructions <- paste0("\n Make sure to return everything in one code ",
      "block! Do not add any explanations, simply return the code in one code ",
      "block.")
    input_text <- c(input_text, instructions)
    message <- paste0(input_text, collapse = "\n")

    # add new message to conversation, send
    # the session stores the instructions and the reply together, only
    # once a complete reply has arrived (HELP-14, HELP-9)
    resp <- code_session_request(message, chatlog_id, ...)

    # process response
    reply_msgs <-
      resp %>%
      messages()

    # process, format output
    resp_parts <- parse_response(reply_msgs$content)
    code <-
      extract_blocks(resp_parts, "code") %>%
      extract_blocks_content() %>%
      unlist() %>%
      paste0(collapse = "\n")

    text <-
      extract_blocks(resp_parts, "text") %>%
      extract_blocks_content() %>%
      unlist() %>%
      sub(pattern = ":$", replacement = ".") %>%
      paste0(collapse = "\n")

    # Use the code block if there is one, else the whole reply if it is R
    # code (an unfenced answer). Code lines mixed with prose are never picked
    # out of the reply and written (HELP-11), nor is the prose around a code
    # block.
    reply_is_code <- FALSE
    if (nchar(code) == 0) {
      code <- unfenced_r_code(reply_msgs$content)
      reply_is_code <- nchar(code) > 0
    }

    # Write the output back to the file being edited (in place by design)
    if (nchar(code) == 0) {
      cli::cli_alert_danger("No clearly defined code block has been returned!")
    } else {
      write_output(code, NULL, NULL, output_file = filename, overwrite = TRUE)
    }
    open_in_rstudio(filename)

    if (nchar(text) == 0 || reply_is_code) {
      cli::cli_alert_success("Here you go!")
    } else {
      # a message, so it can be suppressed; verbatim, so braces in the
      # reply are not interpolated
      cli::cli_verbatim(text)
    }

    return(filename)
  }

# A reply without a code block, as code: the whole reply if it parses as R and
# holds at least one call, else "". A one-word answer such as "Done" parses (as
# a symbol) but is not code. Used by edit_code() and write_code().
unfenced_r_code <- function(reply) {
  reply <- sub("\\s+$", "", paste0(reply, collapse = "\n"))
  exprs <- tryCatch(parse(text = reply, keep.source = FALSE),
    error = function(e) NULL)
  if (length(exprs) > 0 && any(vapply(exprs, is.call, logical(1)))) {
    reply
  } else {
    ""
  }
}
