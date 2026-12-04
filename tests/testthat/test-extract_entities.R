test_that("Entity extraction works (live)", {
  skip_if_no_live_api()
  text <- paste("Marie Curie worked in Paris at the University of Paris.",
    "She won the Nobel Prize in Physics in 1903.")
  out <- extract_entities(text)
  expect_s3_class(out, "tbl_df")
  expect_equal(names(out), c("name", "entity_type", "description"))
  expect_gt(nrow(out), 0)
})

# A reply listing every city of the prompt that it was asked about.
cities_reply <- function(msgs) {
  prompt <- msgs$content[nrow(msgs)]
  cities <- c("Zurich", "Geneva", "Bern", "Basel")
  found <- cities[vapply(cities, grepl, logical(1), x = prompt, fixed = TRUE)]
  paste0("```csv\n\"name\",\"entity_type\",\"description\"\n",
    paste0("\"", found, "\",\"locations\",\"A city\"", collapse = "\n"),
    "\n```")
}

test_that("extract_entities sends each batch, lines joined by newlines (HELP-6)", {
  f <- tempfile(fileext = ".txt")
  on.exit(unlink(f), add = TRUE)
  writeLines(c("Line one mentions Zurich", "line two mentions Geneva",
    "Line three mentions Bern", "line four mentions Basel"), f)
  rec <- local_mock_completion(cities_reply)

  expect_no_warning(out <- suppressMessages(
    extract_entities(f, batch_size = 2)))
  expect_length(rec$calls, 2)
  prompts <- vapply(rec$calls, function(call) {
    call$msgs$content[nrow(call$msgs)]
  }, character(1))
  expect_match(prompts[1], "Line one mentions Zurich\nline two mentions Geneva",
    fixed = TRUE)
  expect_false(grepl("Bern", prompts[1], fixed = TRUE))
  expect_match(prompts[2], "Line three mentions Bern\nline four mentions Basel",
    fixed = TRUE)
  expect_false(grepl("Zurich", prompts[2], fixed = TRUE))
  expect_equal(out$name, c("Zurich", "Geneva", "Bern", "Basel"))
})

test_that("extract_entities batches literal text (HELP-6)", {
  rec <- local_mock_completion(cities_reply)
  out <- suppressMessages(extract_entities("I went from Bern\nto Basel",
    batch_size = 1))
  expect_length(rec$calls, 2)
  expect_equal(out$name, c("Bern", "Basel"))
})

test_that("extract_entities parses a fenced CSV reply into a tibble (HELP-13)", {
  local_mock_completion(cities_reply)
  expect_no_warning(out <- suppressMessages(
    extract_entities("I live in Bern.")))
  expect_s3_class(out, "tbl_df")
  expect_equal(names(out), c("name", "entity_type", "description"))
  expect_equal(out$name, "Bern")
  expect_equal(out$description, "A city")
})

test_that("extract_entities never reads a reply as a file path (HELP-13)", {
  secret <- tempfile(fileext = ".csv")
  on.exit(unlink(secret), add = TRUE)
  writeLines(c("name,entity_type,description", "SECRET,x,y"), secret)
  local_mock_completion(secret)
  err <- tryCatch(suppressMessages(extract_entities("I live in Bern.")),
    error = identity)
  expect_s3_class(err, "openair_invalid_output")
  expect_equal(err$output, secret)
})

test_that("extract_entities refuses a reply without the expected columns (HELP-13)", {
  local_mock_completion("\"Bern\",\"locations\",\"Swiss capital\"")
  expect_error(suppressMessages(extract_entities("I live in Bern.")),
    class = "openair_invalid_output")
})

test_that("extract_entities returns no rows for a header-only reply (HELP-13)", {
  local_mock_completion("name,entity_type,description")
  out <- suppressMessages(extract_entities("Nothing here."))
  expect_equal(nrow(out), 0)
  expect_equal(names(out), c("name", "entity_type", "description"))
})
