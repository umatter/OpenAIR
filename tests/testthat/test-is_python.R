# Skip unless a Python interpreter is found AND actually answers (a stub such
# as the Windows Store "python" alias is on the PATH but cannot parse code).
skip_if_no_python <- function() {
  skip_if(!nzchar(python_interpreter()), "Python not installed")
  skip_if(is.na(suppressWarnings(is_python("x = 1"))),
    "Python interpreter does not run")
}

# A fake interpreter: a shell script that records the OPENAI_API_KEY it sees
# (or "UNSET") in `seen` and exits with `status`. It ignores its arguments.
fake_interpreter <- function(dir, status = 0, seen = file.path(dir, "seen")) {
  script <- file.path(dir, "fakepython")
  writeLines(c("#!/bin/sh",
    sprintf("printf '%%s' \"${OPENAI_API_KEY-UNSET}\" > '%s'", seen),
    sprintf("exit %d", status)), script)
  Sys.chmod(script, "0755")
  script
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

test_that("is_python hides OPENAI_API_KEY from the child process (SEC-2)", {
  skip_on_os("windows")
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  script <- fake_interpreter(dir, status = 0)
  local_mocked_bindings(python_interpreter = function() script)
  old <- set_env(OPENAI_API_KEY = "sk-secret-probe")
  on.exit(restore_env(old), add = TRUE)

  expect_true(is_python("x = 1"))
  seen <- readLines(file.path(dir, "seen"), warn = FALSE)
  expect_false(any(grepl("sk-secret-probe", seen, fixed = TRUE)))
  expect_equal(seen, "UNSET")
  # the parent's key is restored afterwards
  expect_equal(Sys.getenv("OPENAI_API_KEY"), "sk-secret-probe")
})

test_that("is_python restores an unset key as unset (SEC-2)", {
  skip_on_os("windows")
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  script <- fake_interpreter(dir, status = 0)
  local_mocked_bindings(python_interpreter = function() script)
  old <- Sys.getenv("OPENAI_API_KEY", unset = NA)
  Sys.unsetenv("OPENAI_API_KEY")
  on.exit(if (!is.na(old)) Sys.setenv(OPENAI_API_KEY = old), add = TRUE)

  expect_true(is_python("x = 1"))
  expect_true(is.na(Sys.getenv("OPENAI_API_KEY", unset = NA)))
})

test_that("is_python maps exit status 1 to FALSE and others to NA (SEC-2)", {
  skip_on_os("windows")
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  status <- 1
  local_mocked_bindings(
    python_interpreter = function() fake_interpreter(dir, status = status))
  expect_false(is_python("x = 1"))
  status <- 2
  expect_true(is.na(is_python("x = 1")))
  status <- 124 # what system2() reports on a timeout
  expect_true(is.na(is_python("x = 1")))
})

test_that("is_python returns NA when the interpreter cannot be started (SEC-2)", {
  local_mocked_bindings(
    python_interpreter = function() file.path(tempdir(), "no-such-python"))
  expect_no_error(res <- is_python("x = 1"))
  expect_true(is.na(res))
})
