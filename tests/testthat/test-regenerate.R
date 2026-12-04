test_that("Regenerate function works (live)", {
  skip_if_no_live_api()
  chat("Tell me a joke.")
  message1 <- regenerate(output = "message")
  response_object <- regenerate(output = "response_object")
  expect_type(response_object, "list")
  expect_true(all(c("id", "object", "created", "model", "usage", "choices") %in%
    names(response_object)))
})
