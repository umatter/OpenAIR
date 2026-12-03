test_that("read_text_batches reads single-line literal text (TEXT-5)", {
  batches <- read_text_batches("Hello world")
  expect_length(batches, 1)
  expect_equal(batches[[1]]$text, "Hello world")
  expect_equal(batches[[1]]$file, "character string")
  expect_equal(batches[[1]]$line, 1)
  expect_equal(batches[[1]]$batch_index, 1)

  expect_equal(read_text_batches(""), list())
})

test_that("read_text_batches numbers batches and lines across the file (TEXT-5)", {
  path <- tempfile(fileext = ".txt")
  on.exit(unlink(path), add = TRUE)
  writeLines(paste("line", 1:5), path)

  batches <- read_text_batches(path, batch_size = 2)
  expect_length(batches, 3)
  all <- do.call(rbind, batches)
  expect_equal(all$text, paste("line", 1:5))
  expect_equal(all$line, 1:5)
  expect_equal(all$batch_index, c(1, 1, 2, 2, 3))
  expect_equal(unique(all$file), path)
})

test_that("read_text_batches splits multi-line literal text into batches", {
  batches <- read_text_batches("a\nb\nc", batch_size = 2)
  expect_equal(lapply(batches, `[[`, "text"), list(c("a", "b"), "c"))
  expect_equal(batches[[2]]$line, 3)
  expect_equal(batches[[2]]$batch_index, 2)
})

test_that("read_text_batches validates its arguments (TEXT-5, TEXT-9)", {
  expect_error(read_text_batches(NA_character_), "single string")
  expect_error(read_text_batches(c("a", "b")), "single string")
  expect_error(read_text_batches("a", batch_size = 0), "positive whole number")
  expect_error(read_text_batches("a", batch_size = 1.5), "positive whole number")
  expect_error(read_text_batches("a", batch_size = c(1, 2)),
    "positive whole number")
})

test_that("extract_entities with batch_size reaches the API for literal text (TEXT-5)", {
  rec <- local_mock_completion("entity,type\nParis,location")
  # suppressWarnings: readr's literal-data warning from read_csv() in
  # extract_entities() is a separate issue (helpers' pipeline)
  out <- suppressWarnings(suppressMessages(
    extract_entities("Barack Obama visited Paris", batch_size = 10)))
  expect_equal(length(rec$calls), 1)
})
