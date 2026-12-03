test_that("Basic chat completion works (live)", {
  skip_if_no_live_api()
  msgs_df <- data.frame(role = c("system", "user", "assistant", "user"),
    content = c("You are a helpful assistant",
      "Who won the world series in 2020?",
      "The Los Angeles Dodgers won the World Series in 2020.",
      "Where was it played?"))
  resp <- chat_completion(msgs_df)
  expect_type(resp %>% id(), "character")
  expect_s3_class(resp %>% messages(), "data.frame")
  expect_type(resp %>% model(), "character")
  expect_s3_class(resp %>% usage(), "data.frame")
  resp %>% created()
  expect_type(resp %>% object(), "character")
})

test_that("chat_completion builds the payload and request it POSTs", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1/", OPENAI_MODEL = "gpt-mock")
  on.exit(restore_env(old), add = TRUE)
  rec <- local_mock_post()

  msgs <- data.frame(role = c("system", "user"),
    content = c("You are helpful.", "Hi there"))
  resp <- chat_completion(msgs, temperature = 0.2, max_tokens = 7)

  expect_equal(rec$url, "http://127.0.0.1:9/v1/chat/completions")
  payload <- jsonlite::fromJSON(rec$body, simplifyVector = FALSE)
  expect_equal(payload$model, "gpt-mock")
  expect_equal(payload$messages[[2]], list(role = "user", content = "Hi there"))
  expect_equal(payload$temperature, 0.2)
  expect_equal(payload$max_tokens, 7)
  expect_false(any(c("n", "stop", "top_p", "user", "functions") %in%
    names(payload)))
  headers <- unlist(lapply(rec$dots, function(x) x$headers))
  expect_equal(unname(headers[["Authorization"]]), "Bearer sk-test-not-real")

  expect_equal(messages_content(resp), "Hello!")
  expect_equal(usage(resp)$total_tokens, 15)
})

test_that("chat_completion sends a chatlog's messages", {
  old <- set_env(OPENAI_API_KEY = "sk-test-not-real",
    OPENAI_BASE_URL = "http://127.0.0.1:9/v1")
  on.exit(restore_env(old), add = TRUE)
  on.exit(drop_chatlog("test-cc-chatlog"), add = TRUE)
  rec <- local_mock_post()

  cl <- start_chat(chatlog_id = "test-cc-chatlog")
  chat_completion(cl, model = "gpt-explicit")
  payload <- jsonlite::fromJSON(rec$body, simplifyVector = FALSE)
  expect_equal(payload$model, "gpt-explicit")
  expect_equal(payload$messages[[1]]$role, "system")
})

test_that("chat_completion errors without an API key, before any request", {
  old <- set_env(OPENAI_API_KEY = "")
  on.exit(restore_env(old), add = TRUE)
  testthat::local_mocked_bindings(POST = function(...) stop("POST CALLED"),
    .package = "httr")
  expect_error(chat_completion(data.frame(role = "user", content = "x")),
    "API key is missing")
})
