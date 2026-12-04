test_that("High-level infix chat function works (live)", {
  skip_if_no_live_api()
  local_current_chat()
  resp <- "Say hello in one word." %c% "response_object"
  expect_type(resp, "list")
  expect_true(nzchar(messages_content(resp)))
  expect_equal(get_chatlog()@messages$role, c("system", "user", "assistant"))
})
