# One contract for every is_*() and contains_*() predicate (TEXT-14, TEXT-9):
# non-character, NA or empty input is FALSE; a character vector is collapsed
# with "\n"; CRLF is accepted; the result is a single TRUE or FALSE (is_python()
# may return NA when it cannot check).

predicates <- list(
  is_r = is_r,
  is_python = is_python,
  is_json = is_json,
  is_xml = is_xml,
  contains_r_func = contains_r_func,
  contains_roxygen = contains_roxygen
)

bad_inputs <- list(
  number = 123,
  logical = TRUE,
  null = NULL,
  list = list("x <- 1"),
  na = NA_character_,
  na_logical = NA,
  na_in_vector = c("x <- 1", NA),
  empty_vector = character(0),
  empty_string = "",
  blank = "   \n\t ",
  blank_crlf = "\r\n\r\n"
)

for (name in names(predicates)) {
  local({
    pred <- predicates[[name]]
    test_that(paste(name, "returns FALSE silently for non-text input (TEXT-14)"), {
      for (input in names(bad_inputs)) {
        expect_silent(res <- pred(bad_inputs[[input]]))
        expect_identical(res, FALSE, info = input)
      }
    })
  })
}

test_that("the predicates accept CRLF line endings (TEXT-14)", {
  expect_true(is_r("x <- 1\r\ny <- 2\r\n"))
  expect_true(is_json("{\"a\":\r\n 1}\r\n"))
  expect_true(is_xml("<a>\r\n<b/>\r\n</a>\r\n"))
  expect_true(contains_r_func("f <- function(x)\r\n{\r\n  x\r\n}\r\n"))
  expect_true(contains_roxygen("#' Title\r\nf <- 1\r\n"))
})

test_that("is_python accepts CRLF line endings (TEXT-14)", {
  skip_if_no_python()
  expect_true(is_python("x = 1\r\nif x:\r\n    y = 2\r\n"))
})

test_that("the predicates collapse a character vector with newlines (TEXT-9)", {
  expect_identical(is_r(c("x <- 1", "y <- 2")), TRUE)
  expect_identical(is_json(c("{\"a\":", "1}")), TRUE)
  expect_identical(is_json(c("{\"a\":1}", "{\"b\":2}")), FALSE)
  expect_identical(is_xml(c("<a>", "<b/>", "</a>")), TRUE)
  expect_identical(is_xml(c("<a/>", "<b/>")), FALSE)
  expect_identical(contains_r_func(c("f <- function(x) {", "  x", "}")), TRUE)
  expect_identical(contains_roxygen(c("x <- 1", "#' doc")), TRUE)
})

test_that("is_json and is_xml judge the string as content only (TEXT-10)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  json_file <- file.path(dir, "f.json")
  xml_file <- file.path(dir, "f.xml")
  writeLines("{\"a\": 1}", json_file)
  writeLines("<a><b>1</b></a>", xml_file)

  expect_false(is_json(json_file))
  expect_false(is_xml(xml_file))
  # never fetched: a URL is just a string that is neither JSON nor XML
  expect_false(is_json("http://127.0.0.1:9/f.json"))
  expect_false(is_xml("http://127.0.0.1:9/f.xml"))
})

test_that("is_xml accepts XML without a declaration (TEXT-10)", {
  expect_true(is_xml("<root><element>value</element></root>"))
})

test_that("contains_roxygen finds indented roxygen lines (TEXT-14)", {
  expect_true(contains_roxygen("  #' indented"))
  expect_false(contains_roxygen("# a comment\nx <- \"#' not roxygen\""))
})

test_that("contains_r_func and contains_roxygen read an existing file", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  path <- file.path(dir, "f.R")
  writeLines(c("#' Double", "f <- function(x) {", "  x * 2", "}"), path)
  expect_true(contains_r_func(path))
  expect_true(contains_roxygen(path))
  # a directory is not a file
  expect_false(contains_r_func(dir))
  expect_false(contains_roxygen(dir))
})

test_that("a long single-line string is never taken for a path", {
  long <- paste(rep("f <- function(x) x;", 1000), collapse = " ")
  expect_silent(expect_true(contains_r_func(long)))
  expect_silent(expect_false(contains_roxygen(long)))
})
