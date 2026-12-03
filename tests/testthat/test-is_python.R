skip_if_no_python <- function() {
  skip_if(all(!nzchar(Sys.which(c("python3", "python")))),
    "Python not installed")
}

test_that("is_python recognizes valid Python code", {
  skip_if_no_python()
  expect_true(is_python("print('Hello, World!')"))
  expect_true(is_python("x = 5"))
  code <-
"
x = 5
if x > 0:
    print('x is positive')
"
  expect_true(is_python(code))
  # syntax is checked, not run time: these parse
  expect_true(is_python("prit('Hello, World!')"))
  expect_true(is_python("x == 5"))
  expect_true(is_python("import numpy_not_installed_xyz"))
  expect_true(is_python(c("def f(x):", "    return x + 1")))
  expect_true(is_python("s = 'café'"))
})

test_that("is_python recognizes invalid Python code", {
  skip_if_no_python()
  expect_false(is_python("if x > 0\n    print('x is positive')"))
  expect_false(is_python("x = ("))
  expect_false(is_python("import sys; sys.exit(0)\nthis is not python code"))
  expect_false(is_python(""))
  expect_false(is_python(123))
  expect_false(is_python(NA_character_))
})

test_that("is_python never runs the code (SEC-2)", {
  skip_if_no_python()
  f <- tempfile()
  on.exit(unlink(f), add = TRUE)
  expect_true(is_python(sprintf("open(r'%s', 'w').write('ran')", f)))
  expect_false(file.exists(f))
  # would block on stdin if it were run
  expect_true(is_python("x = input()"))
})

test_that("is_python returns NA and warns once without an interpreter", {
  local_mocked_bindings(python_interpreter = function() "")
  reset_python_warning()
  on.exit(reset_python_warning(), add = TRUE)
  expect_warning(res <- is_python("x = 1"), "No Python interpreter")
  expect_true(is.na(res))
  expect_silent(res2 <- is_python("x = 1"))
  expect_true(is.na(res2))
})

test_that("r_to_python treats an unverifiable result as 'could not verify'", {
  local_mocked_bindings(is_python = function(code) NA)
  local_mock_completion("x = 5")
  expect_no_error(out <- suppressMessages(r_to_python("x <- 5")))
  expect_equal(out, "x = 5")
})
