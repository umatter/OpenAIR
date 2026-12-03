# Live tests never run model output: they check that it parses (TEST-4).

test_that("r_to_python converts R code to Python code (live)", {
  skip_if_no_live_api()
  skip_if(!nzchar(python_interpreter()), "Python not installed")
  test_r_code <- "x <- 5; y <- 10; z <- x + y; print(z)"

  python_code <- r_to_python(test_r_code)
  expect_type(python_code, "character")
  expect_true(is_python(python_code))
  expect_match(paste(python_code, collapse = "\n"), "print")
})
