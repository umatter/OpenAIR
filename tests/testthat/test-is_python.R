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
  # restore the session flag helper-mock.R set, so no later test warns
  old <- OpenAIR_state$python_warned
  reset_python_warning()
  on.exit(assign("python_warned", old, envir = OpenAIR_state), add = TRUE)
  expect_warning(res <- is_python("x = 1"), "No working Python interpreter")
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

# Interpreter choice (python3, python, py; candidates that cannot run Python
# are skipped) and its session cache. Each test starts from an empty cache and
# restores the session's afterwards, so skip_if_no_python() keeps its answer.
save_python_state <- function() {
  list(interpreter = OpenAIR_state$python_interpreter,
    warned = OpenAIR_state$python_warned)
}

restore_python_state <- function(old) {
  OpenAIR_state$python_interpreter <- old$interpreter
  OpenAIR_state$python_warned <- old$warned
}

clear_python_state <- function() {
  OpenAIR_state$python_interpreter <- NULL
  OpenAIR_state$python_warned <- NULL
}

# What Sys.which() returns for the candidates: a named character vector, ""
# for a candidate not on the PATH.
fake_path <- function(python3 = "", python = "", py = "") {
  c(python3 = python3, python = python, py = py)
}

test_that("python_interpreter skips a candidate that cannot run Python", {
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  stub <- "C:/Users/u/AppData/Local/Microsoft/WindowsApps/python3.exe"
  local_mocked_bindings(
    find_executables = function(x) fake_path(python3 = stub,
      python = "C:/Python312/python.exe")[x],
    python_works_at = function(path) path == "C:/Python312/python.exe")
  expect_equal(python_interpreter(), "C:/Python312/python.exe")
})

test_that("python_interpreter falls back to the py launcher", {
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  looked_up <- NULL
  local_mocked_bindings(
    find_executables = function(x) {
      looked_up <<- x
      fake_path(python3 = "WindowsApps/python3.exe",
        python = "WindowsApps/python.exe", py = "C:/Windows/py.exe")[x]
    },
    python_works_at = function(path) path == "C:/Windows/py.exe")
  expect_equal(python_interpreter(), "C:/Windows/py.exe")
  expect_equal(looked_up, c("python3", "python", "py"))
})

test_that("python_interpreter is '' and is_python NA when no candidate works", {
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  local_mocked_bindings(
    find_executables = function(x) fake_path(python3 = "a/python3",
      python = "a/python", py = "a/py")[x],
    python_works_at = function(path) FALSE)
  expect_equal(python_interpreter(), "")
  expect_warning(res <- is_python("x = 1"),
    "python3, python or py.*cannot run Python")
  expect_true(is.na(res))
})

test_that("the interpreter is chosen once per session; reset probes again", {
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  lookups <- 0
  probes <- character()
  works <- "b/python"
  local_mocked_bindings(
    find_executables = function(x) {
      lookups <<- lookups + 1
      fake_path(python3 = "b/python3", python = "b/python")[x]
    },
    python_works_at = function(path) {
      probes <<- c(probes, path)
      path %in% works
    })
  expect_equal(python_interpreter(), "b/python")
  expect_equal(python_interpreter(), "b/python")
  expect_equal(lookups, 1)
  expect_equal(probes, c("b/python3", "b/python"))

  # a failed search is cached too
  reset_python_interpreter()
  works <- character()
  probes <- character()
  expect_equal(python_interpreter(), "")
  expect_equal(python_interpreter(), "")
  expect_equal(lookups, 2)
  expect_equal(probes, c("b/python3", "b/python"))

  # after a reset the candidates are looked up and probed again
  reset_python_interpreter()
  works <- "b/python3"
  probes <- character()
  expect_equal(python_interpreter(), "b/python3")
  expect_equal(lookups, 3)
  expect_equal(probes, "b/python3")
})

test_that("a stub interpreter that exits non-zero is skipped (real probe)", {
  skip_on_os("windows")
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  stub_dir <- new_temp_dir()
  good_dir <- new_temp_dir()
  on.exit(unlink(c(stub_dir, good_dir), recursive = TRUE), add = TRUE)
  stub <- fake_interpreter(stub_dir, status = 9) # like the Store alias's 9009
  good <- fake_interpreter(good_dir, status = 0)
  lookups <- 0
  local_mocked_bindings(find_executables = function(x) {
    lookups <<- lookups + 1
    fake_path(python3 = stub, python = good)[x]
  })
  expect_equal(python_interpreter(), good)
  # is_python() uses the cached choice: no new lookup per call
  expect_true(is_python("x = 1"))
  expect_true(is_python("y = 2"))
  expect_equal(lookups, 1)
})

test_that("the interpreter probe does not see OPENAI_API_KEY (SEC-2)", {
  skip_on_os("windows")
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  script <- fake_interpreter(dir, status = 0)
  local_mocked_bindings(
    find_executables = function(x) fake_path(python3 = script)[x])
  old_env <- set_env(OPENAI_API_KEY = "sk-secret-probe")
  on.exit(restore_env(old_env), add = TRUE)

  expect_equal(python_interpreter(), script)
  expect_equal(readLines(file.path(dir, "seen"), warn = FALSE), "UNSET")
  expect_equal(Sys.getenv("OPENAI_API_KEY"), "sk-secret-probe")
})

test_that("python_works_at: 0 works, a timeout or failed start is unknown", {
  status <- 0L
  local_mocked_bindings(run_python = function(path, args) status)
  expect_true(python_works_at("p"))
  status <- 1L
  expect_false(python_works_at("p"))
  status <- 9009L # the Store alias run with arguments
  expect_false(python_works_at("p"))
  status <- 124L # what system2() reports on a timeout
  expect_true(is.na(python_works_at("p")))
  status <- NA_integer_ # could not be started
  expect_true(is.na(python_works_at("p")))
})

test_that("a probe that times out is not cached; the next call probes again", {
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  probes <- 0
  local_mocked_bindings(
    find_executables = function(x) fake_path(python3 = "c/python3")[x],
    python_works_at = function(path) {
      probes <<- probes + 1
      if (probes == 1) NA else TRUE # slow first start, then fine
    })
  expect_equal(python_interpreter(), "")
  expect_null(OpenAIR_state$python_interpreter)
  expect_equal(python_interpreter(), "c/python3")
  expect_equal(python_interpreter(), "c/python3")
  expect_equal(probes, 2)
})

test_that("a timed-out candidate does not hide a later one that works", {
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  local_mocked_bindings(
    find_executables = function(x) fake_path(python3 = "d/python3",
      python = "d/python")[x],
    python_works_at = function(path) if (path == "d/python3") NA else TRUE)
  expect_equal(python_interpreter(), "d/python")
  expect_equal(OpenAIR_state$python_interpreter, "d/python")
})

test_that("is_python is NA after a timed-out probe and TRUE once it answers", {
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  OpenAIR_state$python_warned <- TRUE
  probes <- 0
  local_mocked_bindings(
    find_executables = function(x) fake_path(python3 = "e/python3")[x],
    python_works_at = function(path) {
      probes <<- probes + 1
      if (probes == 1) NA else TRUE
    },
    run_python = function(path, args) 0L)
  expect_true(is.na(is_python("x = 1")))
  expect_true(is_python("x = 1"))
})

test_that("the warning names a timeout as a possible reason", {
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  local_mocked_bindings(
    find_executables = function(x) fake_path(python3 = "f/python3")[x],
    python_works_at = function(path) NA)
  expect_warning(res <- is_python("x = 1"), "did not answer within")
  expect_true(is.na(res))
})

# A fake interpreter that runs only the probe: it exits 0 if its arguments are
# exactly `-c` and `import ast`, else 1, so a probe that mangles its command
# line fails here even though every real-Python test would just skip.
probe_checking_interpreter <- function(dir) {
  script <- file.path(dir, "probepython")
  writeLines(c("#!/bin/sh",
    "if [ \"$#\" -eq 2 ] && [ \"$1\" = \"-c\" ] && [ \"$2\" = \"import ast\" ]; then",
    "  exit 0",
    "fi",
    "exit 1"), script)
  Sys.chmod(script, "0755")
  script
}

test_that("the probe sends exactly -c 'import ast' (real probe)", {
  skip_on_os("windows")
  old <- save_python_state()
  on.exit(restore_python_state(old), add = TRUE)
  clear_python_state()
  dir <- new_temp_dir()
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  script <- probe_checking_interpreter(dir)
  expect_true(python_works_at(script))
  local_mocked_bindings(
    find_executables = function(x) fake_path(python3 = script)[x])
  expect_equal(python_interpreter(), script)
})

test_that("the probe agrees with a direct run of a real python3", {
  skip_on_os("windows")
  py <- unname(Sys.which("python3"))
  skip_if(!nzchar(py), "python3 is not on the PATH")
  # checked without the probe: does this python3 run code at all?
  direct <- suppressWarnings(system2(py, c("-c", shQuote("import ast")),
    stdout = FALSE, stderr = FALSE, timeout = 30))
  skip_if(!identical(as.integer(direct), 0L), "python3 cannot run Python")
  expect_true(python_works_at(py))
})
