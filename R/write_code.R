#' Write code based on user's input
#'
#' The `write_code` function prompts the user to provide a plain English
#' description of a program or function and the programming language it should
#' be written in. The function then generates the code based on the user's input
#' and writes it to a specified file.
#'
#' @param filename A character string representing the name of the file where
#' the generated code will be saved.
#' @param chatlog_id An optional character string, the ID of the chatlog that
#' keeps the conversation history. The default, `NULL`, uses one session per
#' file, keyed by the file's normalized path, so [edit_code()] on the same file
#' continues the conversation and other files are never sent along.
#' @param overwrite Logical. If `FALSE` (default) and `filename` already exists,
#' the function stops before doing anything else (no prompt, no API call, and
#' the file is left untouched). If `TRUE`, an existing file is replaced, but
#' only once the code has been generated.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @details `write_code()` is interactive: it reads the instructions from the
#' console, and in a non-interactive session (e.g. `Rscript`) it stops at once
#' with an error of class `openair_not_interactive`. In RStudio the file is
#' shown in the editor; elsewhere it is only written.
#'
#' The file is created (or replaced) only after the API returned code: a code
#' block, or a reply without one that is entirely R code. If the call fails or
#' no code is returned, nothing is written; the explanatory text around a code
#' block is never written to the file. The instructions and the reply are
#' stored in the session only once a complete reply has arrived.
#'
#' @author Ulrich Matter
#' @return Returns the name of the file containing the generated code.
#'
#' @examples
#' \dontrun{
#' # Generate code based on user input and save it to a file
#' generated_code_file <- write_code(tempfile(fileext = ".R"))
#'
#' # Check the content of the generated code file
#' cat(readLines(generated_code_file), sep = "\n")
#'
#' # Clean up
#' unlink(generated_code_file)
#' }
#' @export

write_code <-
  function(filename, chatlog_id = NULL, ..., overwrite = FALSE) {

    # interactive by design (HELP-7); never truncate an existing file unless
    # asked to; both checked before anything else
    check_interactive("write_code")
    check_overwrite(filename, overwrite)

    # one session per file unless the caller names one (HELP-10)
    if (is.null(chatlog_id)) {
      chatlog_id <- code_session_id(filename)
    }

    # Initialize an empty character vector to store input text
    input_text <- character(0)

    # Prompt the user for input, and add each line to the input vector
    cli::cli_h2(paste0("Explain in plain English what the program you want to ",
      "write should do and in what language it should be written."))
    cli::cli_h2("Type 'GO!' to finish.\n")
    while (TRUE) {
      input_line <- read_line("Instruction:")
      if (tolower(input_line) == "go!") {
        break
      }
      input_text <- c(input_text, input_line)
    }

    # make prompt more robust
    instructions <- paste0("Return everything in one code block! Do not add ",
      "any explanations, simply return the code.")
    input_text <- c(input_text, instructions)
    message <- paste0(input_text, collapse = "\n")

    # add new message to conversation, send
    cli::cli_alert_info("Code writing in progress. Hold on tight!")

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
      extract_blocks(resp_parts, "text")  %>%
      extract_blocks_content() %>%
      unlist() %>%
      sub(pattern = ":$", replacement = ".") %>%
      paste0(collapse = "\n")

    # Use the code block if there is one, else the whole reply if it is R
    # code (an unfenced answer). The prose is never written as code.
    reply_is_code <- FALSE
    if (nchar(code) == 0) {
      code <- unfenced_r_code(reply_msgs$content)
      reply_is_code <- nchar(code) > 0
    }

    # Write the output to the file (only now that generation succeeded)
    if (nchar(code) == 0) {
      cli::cli_alert_danger("No clearly defined code block has been returned!")
    } else {
      write_output(code, NULL, NULL, output_file = filename,
        overwrite = overwrite)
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
