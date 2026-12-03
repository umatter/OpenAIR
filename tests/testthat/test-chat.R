test_that("High-level chat conversation works (live)", {
  skip_if_no_live_api()
  chat("In one sentence, what is ChatGPT?")
  chat("Now say it in the style of the late Steve Jobs.")
})
