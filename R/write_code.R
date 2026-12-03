#' Write code based on user's input
#'
#' The `write_code` function prompts the user to provide a plain English
#' description of a program or function and the programming language it should
#' be written in. The function then generates the code based on the user's input
#' and writes it to a specified file.
#'
#' @param filename A character string representing the name of the file where
#' the generated code will be saved.
#' @param chatlog_id An optional character string representing the chatlog ID.
#' Defaults to ".__CURRENTCODEFILE__". This ID is used to maintain the
#' conversation history with the chatbot API.
#' @param overwrite Logical. If `FALSE` (default) and `filename` already exists,
#' the function stops before doing anything else (no prompt, no API call, and
#' the file is left untouched). If `TRUE`, an existing file is replaced, but
#' only once the code has been generated.
#' @param ... Additional arguments to pass to the chat_completion() function.
#'
#' @details The file is created (or replaced) only after the API returned code:
#' a code block, or a reply without one that is entirely R code. If the call
#' fails or no code is returned, nothing is written; the explanatory text
#' around a code block is never written to the file.
#'
#' @author Ulrich Matter
#' @return Returns the name of the file containing the generated code.
#'
#' @examples
#' \dontrun{
#' # Generate code based on user input and save it to a file
#' generated_code_file <- write_code("example_code.R")
#'
#' # Check the content of the generated code file
#' cat(readLines(generated_code_file))
#'
#' # Clean up
#' unlink(generated_code_file)
#' }
#' @export

write_code <- 
  function(filename, chatlog_id = ".__CURRENTCODEFILE__", ...,
    overwrite = FALSE) {

    # never truncate an existing file unless asked to; check before anything
    check_overwrite(filename, overwrite)

    # check if code writing session was already initialized
    # if not, initialize new session
    if (!exists(chatlog_id, envir = OpenAIR_env)) {
      # initialize chatlog
      cl <- start_chat(chatlog_id = chatlog_id)

    } else {
      # fetch current chat status
      cl <- get_chatlog(chatlog_id)

    }

    # open the file if it exists (it is only created once code was generated)
    if (file.exists(filename)) {
      rstudioapi::navigateToFile(filename)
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
      extract_blocks(resp_parts, "text")  %>%
      extract_blocks_content() %>%
      unlist() %>%
      str_replace(pattern = "\\:$", replacement = ".") %>%
      paste0(collapse = "\n")

    # Use the code block if there is one, else the whole reply if it is R
    # code (an unfenced answer). The prose is never written as code.
    reply_is_code <- FALSE
    if (nchar(code) == 0) {
      code <- unfenced_r_code(messages$content)
      reply_is_code <- nchar(code) > 0
    }

    # Write the output to the file (only now that generation succeeded)
    if (nchar(code) == 0) {
      cli::cli_alert_danger("No clearly defined code block has been returned!")
    } else {
      write_output(code, NULL, NULL, output_file = filename,
        overwrite = overwrite)
    }
    if (file.exists(filename)) {
      rstudioapi::navigateToFile(filename)
    }

    if (nchar(text) == 0 || reply_is_code) {
      cli::cli_alert_success("Here you go!")
    } else {
      cat(text)
    }

    return(filename)
  }
