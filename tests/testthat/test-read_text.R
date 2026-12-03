test_that("read_text handles character strings correctly", {
  text <- "Hello, how are you?\nI'm doing well, thanks!"

  result <- read_text(text)

  expect_s3_class(result, "tbl_df")
  expect_equal(nrow(result), 2)
  expect_equal(ncol(result), 4)
  expect_equal(unique(result$file), "character string")
  expect_equal(result$line, c(1, 2))
  expect_equal(unique(result$batch_index), 1)
})

test_that("read_text handles text files correctly", {
  text <- "Hello, how are you?\nI'm doing well, thanks!"
  temp_file <- tempfile(fileext = ".txt")
  on.exit(unlink(temp_file), add = TRUE)
  writeLines(text, con = temp_file)

  result <- read_text(temp_file)

  expect_s3_class(result, "tbl_df")
  expect_equal(nrow(result), 2)
  expect_equal(ncol(result), 4)
  expect_equal(unique(result$file), temp_file)
  expect_equal(result$line, c(1, 2))
  expect_equal(unique(result$batch_index), 1)
})

test_that("read_text warns about a path-like string that does not exist (TEXT-8)", {
  expect_warning(result <- read_text("non_existent_file.txt"),
    "looks like a file path")
  expect_equal(result$text, "non_existent_file.txt")
  expect_equal(unique(result$file), "character string")

  expect_warning(read_text("scrpit.py"), "looks like a file path")
  expect_warning(read_text("dir/analysis.R"), "looks like a file path")
})

test_that("read_text reads one word as literal text, without a warning (TEXT-8)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  old <- setwd(dir)
  on.exit(setwd(old), add = TRUE, after = FALSE)
  writeLines("file content", "DESCRIPTION")
  dir.create("R")

  # text with a newline is a literal even if a line names a file
  expect_silent(result <- read_text("DESCRIPTION\nmore"))
  expect_equal(result$text, c("DESCRIPTION", "more"))
  expect_equal(unique(result$file), "character string")

  # an existing regular file is read
  expect_equal(read_text("DESCRIPTION")$text, "file content")

  # a sentence with an extension-like ending is a literal, silently
  expect_silent(result <- read_text("Please convert main.py"))
  expect_equal(result$text, "Please convert main.py")
})

test_that("read_text never reads a directory (TEXT-8)", {
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  expect_warning(result <- read_text(dir), "directory")
  expect_equal(result$text, dir)
  expect_equal(unique(result$file), "character string")
})

test_that("read_text reads an http(s) URL with a timeout (TEXT-8)", {
  rec <- local_mock_get("line one\r\nline two\n")
  result <- read_text("https://example.org/doc.txt")
  expect_equal(rec$url, "https://example.org/doc.txt")
  expect_equal(result$text, c("line one", "line two"))
  expect_equal(unique(result$file), "https://example.org/doc.txt")
  # the TheOpenAIR.timeout option, 120 s by default
  expect_equal(rec$req$options$timeout_ms, 120 * 1000)
})

test_that("read_text stops on an HTTP error instead of reading the error page", {
  local_mock_get("<html>Not Found</html>", status = 404L)
  expect_error(read_text("https://example.org/missing.txt"), "404")
})

test_that("read_text stops on a transport failure of a URL", {
  rec <- local_mock_get(error = "Could not resolve host: example.org")
  err <- expect_error(read_text("https://example.org/a.txt"),
    "Could not read")
  expect_s3_class(err$parent, "httr2_failure")
  expect_equal(rec$calls, 1L)
})

test_that("read_text accepts CRLF and empty literals", {
  expect_equal(read_text("a\r\nb")$text, c("a", "b"))
  expect_equal(nrow(read_text("")), 0)
})

test_that("read_text requires a single string (TEXT-9)", {
  expect_error(read_text(c("a", "b")), "single string")
  expect_error(read_text(NA_character_), "single string")
  expect_error(read_text(character(0)), "single string")
  expect_error(read_text(1), "single string")
})

test_that("read_text reads a long single-line string silently", {
  long <- paste(rep("This is a test.", 1000), collapse = " ")
  expect_silent(result <- read_text(long))
  expect_equal(result$text, long)
})
