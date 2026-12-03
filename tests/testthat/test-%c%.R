test_that("High-level inflix chat function works (live)", {
  skip_if_no_live_api()
  resp <- "Say hello in one word." %c% "response_object"
  expect_type(resp, "list")
})
