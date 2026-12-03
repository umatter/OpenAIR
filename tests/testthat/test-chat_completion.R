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
