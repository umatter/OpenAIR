test_that("Messages function works (live)", {
  skip_if_no_live_api()
  chatlog_id <- "testid"
  on.exit(suppressWarnings(rm(list = chatlog_id, envir = OpenAIR_env)),
    add = TRUE)

  # Using a response object
  messages_from_response <- "tell me a joke" %c% "response_object" %>%
    messages()
  expect_type(messages_from_response$content, "character")

  # Using a chatlog object
  chat("tell me a joke", chatlog_id = chatlog_id)
  messages_from_chatlog <- messages(get_chatlog(chatlog_id))
  expect_s3_class(messages_from_chatlog, "data.frame")
  expect_true(nrow(messages_from_chatlog) > 0)
})
