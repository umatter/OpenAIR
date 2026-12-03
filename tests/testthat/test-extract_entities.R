test_that("Entity extraction works (live)", {
  skip_if_no_live_api()
  extract_entities(trump)
})
