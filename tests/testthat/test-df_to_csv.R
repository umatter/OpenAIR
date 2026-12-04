test_that("df_to_csv returns the CSV text of a data.frame", {
  example_data <- data.frame(
    Name = c("Alice", "Bob", "Carol"),
    Age = c(30, 25, 28),
    Height = c(168, 175, 162),
    stringsAsFactors = FALSE
  )
  result <- df_to_csv(example_data)
  expect_type(result, "character")
  expect_length(result, 1)
  expect_equal(result,
    "\"Name\",\"Age\",\"Height\"\n\"Alice\",30,168\n\"Bob\",25,175\n\"Carol\",28,162")
  expect_equal(utils::read.csv(text = result), example_data)
})

test_that("df_to_csv throws an error for invalid input", {
  expect_error(df_to_csv("nonexistent_file.csv"), "data.frame")
})

test_that("df_to_csv leaves no temporary file behind, even on error (HELP-22)", {
  before <- list.files(tempdir(), pattern = "\\.csv$")
  df_to_csv(data.frame(x = 1:2))
  bad <- data.frame(x = 1:2)
  bad$y <- list(1, 2:3)
  expect_error(df_to_csv(bad))
  expect_equal(list.files(tempdir(), pattern = "\\.csv$"), before)
})
