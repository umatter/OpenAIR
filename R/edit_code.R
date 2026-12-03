#' Edit code based on user's input
#'
#' The `edit_code` function prompts the user to provide a plain English
#' description of how the code in a given file should be modified. The function
#' then generates the modified code based on the user's input and writes it back
#' to the specified file. Only code is written: the code block of the reply, or
#' a reply without one that is entirely R code. If neither is returned, the file
#' is left unchanged.
#'
#' @param filename A character string representing the name of the file
#' containing the code to be edited.
#' @param chatlog_id An optional character string representing the chatlog ID.
#' Defaults to ".__CURRENTCODEFILE__". This ID is used to maintain the
#' conversation history with the AI.
#' @param ... Additional arguments to pass to the chat_completion() function.
#' @return Returns the name of the file containing the modified code.
#'
#' @examples
#' \dontrun{
#' # Edit code in an existing file based on user input
#' modified_code_file <- edit_code("example_code.R")
#' 
#' # Check the content of the modified code file
#' cat(readLines(modified_code_file))
#' }
#' @export
edit_code <- function(filename, chatlog_id = ".__CURRENTCODEFILE__", ...) {
    if (!file.exists(filename)){
      stop("Did not find ", filename, " !", 
        "Are you sure this is the right path?\n")
    }

    # import, process text
    imported_code_to_edit <- read_text(filename)
    code_to_edit <-
      imported_code_to_edit$text %>%
      paste0(collapse = "\n")

    # check if code writing session was already initialized
    # if not, initialize new session
    if (!exists(chatlog_id, envir = OpenAIR_env)) {
      # initialize chatlog
      cl <- start_chat(chatlog_id=chatlog_id)

    } else {
      # fetch current chat status
      cl <- get_chatlog(chatlog_id)
    }

    # open the file to edit
    rstudioapi::navigateToFile(filename)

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
    resp <-
      initialize_messages(initial_role = "user", initial_content = message) %>%
      add_to_chatlog(chatlog_id) %>%
      chat_completion(...)

    # a truncated or filtered reply is never written to the file (HELP-9)
    check_finish_reason(resp, action = "error")

    # process response
    messages <-
      resp %>%
      messages()

    # update chatlog
    add_to_chatlog(messages)

    # process, format output
    resp_parts <- parse_response(messages$content)
    code <-
      extract_blocks(resp_parts, "code") %>%
      extract_blocks_content() %>%
      unlist() %>%
      paste0(collapse = "\n")

    text <-
      extract_blocks(resp_parts, "text") %>%
      extract_blocks_content() %>%
      unlist() %>%
      str_replace(pattern = "\\:$", replacement = ".") %>%
      paste0(collapse = "\n")

    # Use the code block if there is one. Otherwise use the whole reply if it
    # is R code (an unfenced answer), and only then R-looking lines from it.
    # The prose around a code block is never written as code.
    reply_is_code <- FALSE
    if (nchar(code) == 0) {
      code <- unfenced_r_code(messages$content)
      reply_is_code <- nchar(code) > 0
    }
    if (nchar(code) == 0) {
      code <- paste0(extract_r_code(text), collapse = "\n")
    }

    # Write the output back to the file being edited (in place by design)
    if (nchar(code) == 0) {
      cli::cli_alert_danger("No clearly defined code block has been returned!")
    } else {
      write_output(code, NULL, NULL, output_file = filename, overwrite = TRUE)
    }
    rstudioapi::navigateToFile(filename)

    if (nchar(text) == 0 || reply_is_code) {
      cli::cli_alert_success("Here you go!")
    } else {
      cat(text)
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
