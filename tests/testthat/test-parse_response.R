test_that("Text only is parsed correctly", {
  expect_equal(parse_response("Hello world!"),
    list(list(type = "text", content = "Hello world!")))
})

test_that("Code block only is parsed correctly", {
  expect_equal(parse_response("```python\nprint('Hello world!')\n```"),
    list(list(type = "code", content = "print('Hello world!')\n",
      language = "python")))
})

test_that("Text and code block are parsed correctly", {
  expect_equal(
    parse_response("Hello world!\n\n```python\nprint('Hello world!')\n```"),
    list(
      list(type = "text", content = "Hello world!\n\n"),
      list(type = "code", content = "print('Hello world!')\n",
        language = "python")
    ))
})

test_that("Empty input is parsed correctly", {
  expect_equal(parse_response(""), list(list(type = "text", content = "")))
})
