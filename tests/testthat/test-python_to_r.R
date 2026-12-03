test_that("python_to_r converts Python code to R code (live)", {
  skip_if_no_live_api()
  # Test with a Python code string
  python_code_string <- "x = 5\ny = 10\nprint(x + y)"
  expected_output <- 15

  # Convert the Python code to R code and evaluate it
  r_code_string <- python_to_r(python_code_string)
  r_output <- eval(parse(text = r_code_string))
  expect_equal(r_output, expected_output)

  # Test with a Python code file
  python_file_path <- file.path(tempdir(), "test_python_code.py")
  on.exit(unlink(c(python_file_path,
    file.path(tempdir(), "test_python_code.R"))), add = TRUE)
  write(python_code_string, file = python_file_path)
  r_file_path <- python_to_r(python_file_path)
  r_code_string <- readLines(r_file_path) %>% paste(collapse = "\n")
  r_output <- eval(parse(text = r_code_string))
  expect_equal(r_output, expected_output)

  # Python syntax without a direct equivalent in R
  test_python_code <- "try:\n  x = 5\nexcept Exception as e:\n  print(e)"
  expect_message(python_to_r(test_python_code),
    "The Python code contains syntax that doesn't have a direct equivalent in R.")

  # Empty string
  expect_equal(python_to_r(""), "")

  # Non-Python code string
  expect_message(python_to_r("This is not Python code."),
    "The input string does not appear to be valid Python code.")
})
