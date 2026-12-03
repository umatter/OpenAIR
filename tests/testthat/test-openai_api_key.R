test_that("openai_api_key() trims and sets the key (SEC-5)", {
  old <- set_env(OPENAI_API_KEY = "")
  on.exit(restore_env(old), add = TRUE)
  expect_invisible(openai_api_key("  sk-test-not-real\n"))
  expect_equal(Sys.getenv("OPENAI_API_KEY"), "sk-test-not-real")
})

test_that("openai_api_key() refuses what cannot be a key (SEC-5)", {
  old <- set_env(OPENAI_API_KEY = "sk-before")
  on.exit(restore_env(old), add = TRUE)
  for (bad in list(NULL, NA_character_, "", "   ", c("a", "b"), 42,
    "sk-a b", "\"sk-quoted\"", "'sk-quoted'")) {
    expect_error(openai_api_key(bad), "API key", fixed = TRUE)
  }
  # the error never echoes the key
  err <- expect_error(openai_api_key("sk-secret value"))
  expect_false(grepl("sk-secret", conditionMessage(err), fixed = TRUE))
  # a refused key leaves the old one in place
  expect_equal(Sys.getenv("OPENAI_API_KEY"), "sk-before")
})
