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
})

test_that("is_python recognizes invalid Python code", {
  skip_if_no_python()
  expect_false(is_python("prit('Hello, World!')"))
  expect_false(is_python("x == 5"))
  expect_false(is_python("if x > 0\n    print('x is positive')"))
})
