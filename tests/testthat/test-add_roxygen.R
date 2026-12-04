test_that("add_roxygen errors on input without an R function, before any API call", {
  local_no_completion()
  # a mistyped path is read as text, with a warning (TEXT-8)
  expect_warning(
    expect_error(add_roxygen("nonexistent_file.R"),
      "does not contain a valid R function"),
    "looks like a file path")
})

test_that("add_roxygen returns documentation for a function string (live)", {
  skip_if_no_live_api()
  result <- add_roxygen("test_function <- function(x) { x + 1 }")
  expect_type(result, "character")
})

test_that("add_roxygen writes a documented copy of a file (live)", {
  skip_if_no_live_api()
  test_file <- tempfile(fileext = ".R")
  on.exit(unlink(test_file), add = TRUE)
  write("test_function <- function(x) { x + 1 } \n", test_file)
  out <- add_roxygen(test_file)
  on.exit(unlink(out), add = TRUE)
  expect_true(contains_roxygen(out))
})

# A reply per function: the docs for whichever function the prompt holds.
docs_for <- function(docs) {
  function(msgs) {
    prompt <- msgs$content[nrow(msgs)]
    for (name in names(docs)) {
      if (grepl(paste0(name, " <- function"), prompt, fixed = TRUE)) {
        return(docs[[name]])
      }
    }
    "no docs"
  }
}

write_src <- function(lines, env = parent.frame()) {
  dir <- new_temp_dir()
  do.call(on.exit, list(substitute(unlink(dir, recursive = TRUE),
    list(dir = dir)), add = TRUE), envir = env)
  f <- file.path(dir, "funs.R")
  writeLines(lines, f)
  f
}

test_that("add_roxygen puts each block directly above its own function (HELP-16)", {
  f <- write_src(c("f <- function(x) {", "  x + 1", "}", "",
    "g <- function(y) y * 2"))
  rec <- local_mock_completion(docs_for(list(
    f = "#' Add one\n#' @param x A number.",
    g = "```r\n#' Double\n#' @param y A number.\ng <- function(y) y * 2\n```")))

  path <- suppressMessages(add_roxygen(f))
  expect_equal(readLines(path), c(
    "#' Add one", "#' @param x A number.",
    "f <- function(x) {", "  x + 1", "}", "",
    "#' Double", "#' @param y A number.",
    "g <- function(y) y * 2"))
  # one request per function, each holding only that function
  expect_length(rec$calls, 2)
  prompts <- vapply(rec$calls, function(call) {
    call$msgs$content[nrow(call$msgs)]
  }, character(1))
  expect_false(grepl("g <- function", prompts[1], fixed = TRUE))
  expect_false(grepl("f <- function", prompts[2], fixed = TRUE))
  expect_equal(readLines(f)[1], "f <- function(x) {")
})

test_that("add_roxygen skips functions that already have docs (HELP-16)", {
  f <- write_src(c("#' Old doc", "#' @export", "f <- function(x) x", "",
    "g <- function(y) y"))
  rec <- local_mock_completion(docs_for(list(
    f = "#' New doc for f\n#' @export", g = "#' Doc for g")))

  path <- suppressMessages(add_roxygen(f))
  expect_length(rec$calls, 1)
  out <- readLines(path)
  expect_equal(out, c("#' Old doc", "#' @export", "f <- function(x) x", "",
    "#' Doc for g", "g <- function(y) y"))
  expect_equal(sum(out == "#' @export"), 1)
})

test_that("add_roxygen stops before any call when every function has docs (HELP-16)", {
  f <- write_src(c("#' Old doc", "f <- function(x) x"))
  local_no_completion()
  expect_error(add_roxygen(f), "already", class = "openair_nothing_to_document")
  expect_false(file.exists(sub("\\.R$", "_documented.R", f)))
})

test_that("add_roxygen stops when no documentation was extracted (HELP-16)", {
  f <- write_src("f <- function(x) x")
  local_mock_completion("Sorry, I cannot document this.")
  err <- tryCatch(suppressMessages(add_roxygen(f)), error = identity)
  expect_s3_class(err, "openair_invalid_output")
  expect_equal(err$output, "Sorry, I cannot document this.")
  expect_false(file.exists(sub("\\.R$", "_documented.R", f)))
})

test_that("add_roxygen inserts an indented reply at the function's indent (HELP-16)", {
  f <- write_src("f <- function(x) x")
  local_mock_completion("  #' Add one\n  #' @param x A number.")
  path <- suppressMessages(add_roxygen(f))
  expect_equal(readLines(path),
    c("#' Add one", "#' @param x A number.", "f <- function(x) x"))
})

test_that("add_roxygen returns the documented code for literal input (DESIGN-2)", {
  local_mock_completion("#' Identity\n#' @param x Anything.")
  res <- withVisible(suppressMessages(
    add_roxygen("id <- function(x) x\nhelper <- 1")))
  expect_true(res$visible)
  expect_equal(res$value,
    "#' Identity\n#' @param x Anything.\nid <- function(x) x\nhelper <- 1")
})

test_that("add_roxygen names the functions it skips because they start on another's line (HELP-16)", {
  # h starts on the line where f ends: a block for it would land inside f's
  # body. g shares its line only with a non-function and is documented.
  rec <- local_mock_completion(docs_for(list(f = "#' Doc f",
    g = "#' Doc g")))
  expect_warning(
    out <- suppressMessages(add_roxygen(paste0("f <- function() {\n  1\n}; ",
      "h <- function() 3\ng0 <- 1; g <- function() 2"))),
    "h\\(\\).*not documented")
  expect_length(rec$msgs, 2)
  expect_equal(strsplit(out, "\n")[[1]], c("#' Doc f",
    "f <- function() {", "  1", "}; h <- function() 3",
    "#' Doc g", "g0 <- 1; g <- function() 2"))

  # two definitions on one line: only the first is documented, with a warning
  local_mock_completion("#' Doc f")
  expect_warning(
    out <- suppressMessages(add_roxygen("f <- function() 1; g <- function() 2")),
    "g\\(\\)")
  expect_equal(out, "#' Doc f\nf <- function() 1; g <- function() 2")
})
