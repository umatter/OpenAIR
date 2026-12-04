# Live tests never run model output: they check that it parses (TEST-4).

test_that("python_to_r converts Python code to R code (live)", {
  skip_if_no_live_api()
  python_code_string <- "x = 5\ny = 10\nprint(x + y)"

  # Character string input returns R code that parses
  r_code_string <- python_to_r(python_code_string)
  expect_type(r_code_string, "character")
  expect_true(is_r(r_code_string))

  # File input writes an .R file next to it whose content parses
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  python_file_path <- file.path(dir, "test_python_code.py")
  write(python_code_string, file = python_file_path)
  r_file_path <- python_to_r(python_file_path)  # returned invisibly
  expect_equal(r_file_path, file.path(dir, "test_python_code.R"))
  expect_true(is_r(readLines(r_file_path)))

  # Python syntax without a direct equivalent in R
  test_python_code <- "try:\n  x = 5\nexcept Exception as e:\n  print(e)"
  expect_message(python_to_r(test_python_code),
    "The Python code contains syntax that doesn't have a direct equivalent in R.")

  # Empty string: refused before the request (HELP-15)
  expect_error(python_to_r(""), class = "openair_empty_input")

  # Non-Python code string
  expect_message(python_to_r("This is not Python code."),
    "The input string does not appear to be valid Python code.")
})
