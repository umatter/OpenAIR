test_that("Text only is parsed correctly", {
  expect_equal(parse_response("Hello world!"),
    list(list(type = "text", content = "Hello world!")))
})

test_that("Code block only is parsed correctly", {
  expect_equal(parse_response("```python\nprint('Hello world!')\n```"),
    list(list(type = "code", content = "print('Hello world!')",
      language = "python")))
})

test_that("Text and code block are parsed correctly", {
  expect_equal(
    parse_response("Hello world!\n\n```python\nprint('Hello world!')\n```"),
    list(
      list(type = "text", content = "Hello world!"),
      list(type = "code", content = "print('Hello world!')",
        language = "python")
    ))
})

test_that("Empty input is parsed correctly", {
  expect_equal(parse_response(""), list(list(type = "text", content = "")))
})

test_that("parse_response keeps text and code in order (TEXT-13)", {
  out <- parse_response(
    "Intro\n```r\nx <- 1\n```\nMiddle\n```\nplain\n```\nEnd")
  expect_equal(vapply(out, `[[`, "", "type"),
    c("text", "code", "text", "code", "text"))
  expect_equal(vapply(out, `[[`, "", "content"),
    c("Intro", "x <- 1", "Middle", "plain", "End"))
  expect_equal(out[[2]]$language, "r")
  expect_equal(out[[4]]$language, "plaintext")
})

test_that("parse_response handles nested fences and backticks in code (TEXT-13)", {
  out <- parse_response("```r\ncat('```')\n```")
  expect_equal(out, list(list(type = "code", content = "cat('```')",
    language = "r")))

  out <- parse_response("````md\n```r\nx <- 1\n```\n````")
  expect_length(out, 1)
  expect_equal(out[[1]]$content, "```r\nx <- 1\n```")
  expect_equal(out[[1]]$language, "md")
})

test_that("parse_response labels Rmd chunk headers with the engine (TEXT-13)", {
  out <- parse_response("```{r}\nx<-1\n```")
  expect_equal(out[[1]]$language, "r")
  out <- parse_response("```{python label, echo=FALSE}\nx = 1\n```")
  expect_equal(out[[1]]$language, "python")
  expect_equal(out[[1]]$content, "x = 1")
})

test_that("parse_response does not treat inline triple backticks as a fence", {
  out <- parse_response("Use ```x``` here.")
  expect_equal(out, list(list(type = "text", content = "Use ```x``` here.")))
})

test_that("parse_response requires a single string (TEXT-9)", {
  expect_error(parse_response(NA_character_), "single string")
  expect_error(parse_response(c("a", "b")), "single string")
})
