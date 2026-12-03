blocks <- list(
  list(type = "text", content = "Hello world!"),
  list(type = "code", content = "print('Hello world!')")
)

test_that("Text blocks are extracted correctly", {
  expect_equal(extract_blocks(blocks, "text"),
    list(list(type = "text", content = "Hello world!")))
})

test_that("Code blocks are extracted correctly", {
  expect_equal(extract_blocks(blocks, "code"),
    list(list(type = "code", content = "print('Hello world!')")))
})

test_that("Non-existent block type returns an empty list", {
  expect_equal(extract_blocks(blocks, "unknown"), list())
})

test_that("Empty input list returns an empty list", {
  expect_equal(extract_blocks(list(), "text"), list())
})
