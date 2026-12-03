test_that("clean_output function works correctly", {
  # Test with the example provided in the function documentation
  code_text <- "```
example_code <- function(x) {
  return(x * 2)
}
```"
  expected_output <- "example_code <- function(x) {\n  return(x * 2)\n}"
  expect_equal(clean_output(code_text), expected_output)

  # Inline triple backticks are not a fence: the text is returned trimmed
  code_text <- "```example_code <- function(x) {return(x * 2)}```"
  expect_equal(clean_output(code_text), code_text)

  # Test with a string without '```' markers
  code_text <- "example_code <- function(x) {return(x * 2)}"
  expected_output <- "example_code <- function(x) {return(x * 2)}"
  expect_equal(clean_output(code_text), expected_output)

  # Test with an empty string
  code_text <- ""
  expected_output <- ""
  expect_equal(clean_output(code_text), expected_output)
})

test_that("clean_output drops the info string of the opening fence (TEXT-1)", {
  expect_equal(clean_output("```r\nx <- 1\n```"), "x <- 1")
  expect_equal(clean_output("```python\nprint(1)\n```"), "print(1)")
  expect_equal(clean_output("```java\nint x = 5;\n```"), "int x = 5;")
  expect_equal(clean_output("```{r}\nx <- 1\n```"), "x <- 1")
  expect_equal(clean_output("```{r setup, echo=FALSE}\nx <- 1\n```"), "x <- 1")
  expect_equal(clean_output("``` r  \nx <- 1\n```"), "x <- 1")
})

test_that("clean_output never alters the text inside a block (TEXT-1)", {
  r_code <- "f <- function(y) {}\ng <- function() {NULL}\nh <- function(x) {x}"
  expect_equal(clean_output(paste0("```r\n", r_code, "\n```")), r_code)

  json <- "{\"a\": {}, \"b\": {\"c\": 1}}"
  expect_equal(clean_output(paste0("```json\n", json, "\n```")), json)

  bib <- paste0("@article{smith2020,\n  title = {Foo},\n",
    "  journal={Econometrica},\n  publisher={Springer}\n}")
  expect_equal(clean_output(paste0("```bibtex\n", bib, "\n```")), bib)
  expect_equal(clean_output(paste0("Here you go:\n\n```\n", bib, "\n```\n")),
    bib)

  glue <- "glue::glue('{x} and {y}')"
  expect_equal(clean_output(paste0("```r\n", glue, "\n```")), glue)
})

test_that("clean_output joins several blocks into one string (TEXT-3)", {
  reply <- "Here:\n```r\nx <- 1\n```\nand\n```r\ny <- 2\n```"
  out <- clean_output(reply)
  expect_length(out, 1)
  expect_equal(out, "x <- 1\n\ny <- 2")
  expect_true(is_r(out))
})

test_that("clean_output returns unfenced text trimmed (TEXT-1)", {
  expect_equal(clean_output("  x <- 1\n\n"), "x <- 1")
  expect_equal(clean_output("\n"), "")
})

test_that("clean_output closes a fence only on the same backtick count (TEXT-13)", {
  # backticks inside the code
  expect_equal(clean_output("```r\ncat('```')\n```"), "cat('```')")
  # a 4-backtick fence around a 3-backtick fence
  inner <- "Some text\n```r\nx <- 1\n```"
  expect_equal(clean_output(paste0("````markdown\n", inner, "\n````")), inner)
  # a longer run of backticks does not close a 3-backtick fence
  expect_equal(clean_output("```\na\n````\nb\n```"), "a\n````\nb")
  # an unclosed fence runs to the end of the text
  expect_equal(clean_output("```r\nx <- 1\ny <- 2"), "x <- 1\ny <- 2")
})

test_that("clean_output accepts CRLF line endings", {
  expect_equal(clean_output("```r\r\nx <- 1\r\ny <- 2\r\n```\r\n"),
    "x <- 1\ny <- 2")
})

test_that("clean_output requires a single string (TEXT-3, TEXT-9)", {
  expect_error(clean_output(c("```a\nx\n```", "```b\ny\n```")),
    "single string")
  expect_error(clean_output(NA_character_), "single string")
  expect_error(clean_output(character(0)), "single string")
  expect_error(clean_output(1), "single string")
})

test_that("converted code no longer starts with the fence language (TEXT-1)", {
  rec <- local_mock_completion("```r\nx <- c(1, 2)\nf <- function(y) {}\n```")
  out <- suppressMessages(python_to_r("x = [1, 2]"))
  expect_equal(out, "x <- c(1, 2)\nf <- function(y) {}")

  rec <- local_mock_completion("```r\nx <- 5L\n```")
  expect_equal(suppressMessages(java_to_r("int x = 5;")), "x <- 5L")

  rec <- local_mock_completion("```python\nx = 5\n```")
  expect_equal(suppressMessages(r_to_python("x <- 5")), "x = 5")

  rec <- local_mock_completion(
    "```bibtex\n@book{a,\n  publisher={Springer}\n}\n```")
  expect_equal(suppressMessages(references_to_bibtex("A. Book. Springer.")),
    "@book{a,\n  publisher={Springer}\n}")
})
