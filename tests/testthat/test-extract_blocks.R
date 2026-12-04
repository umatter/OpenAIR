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

test_that("Blocks without a type are skipped (TEXT-15)", {
  expect_equal(extract_blocks(list(list(content = "no type")), "code"), list())
  expect_equal(extract_blocks(list(list(content = "no type"), blocks[[2]]),
    "code"), list(blocks[[2]]))
})

test_that("Several block types can be extracted at once (TEXT-15)", {
  expect_equal(extract_blocks(blocks, c("code", "text")), blocks)
})

test_that("extract_blocks works on parse_response output", {
  parts <- parse_response("Intro\n```r\nx <- 1\n```")
  expect_equal(extract_blocks(parts, "code"),
    list(list(type = "code", content = "x <- 1", language = "r")))
})
