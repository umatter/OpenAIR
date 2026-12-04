# The prompt templates are internal objects built by data-raw/prompts.R into
# R/sysdata.rda (HELP-2, HELP-19, HELP-20, PKG-17).

prompt_names <- c("add_roxygen_prompt", "extract_entities_prompt",
  "java_to_r_prompt", "nested_to_pipe_prompt", "python_to_r_prompt",
  "r_to_python_prompt", "refactor_prompt", "references_to_bibtex_prompt",
  "write_test_prompt")

test_that("every template is an internal object of the namespace (HELP-2)", {
  ns <- asNamespace("TheOpenAIR")
  for (name in prompt_names) {
    expect_true(exists(name, envir = ns, inherits = FALSE), info = name)
    expect_false(name %in% getNamespaceExports(ns), info = name)
  }
})

test_that("every template is a plain role/content data.frame (HELP-19)", {
  ns <- asNamespace("TheOpenAIR")
  for (name in prompt_names) {
    tpl <- get(name, envir = ns, inherits = FALSE)
    expect_identical(class(tpl), "data.frame", info = name)
    expect_identical(names(tpl), c("role", "content"), info = name)
    expect_type(tpl$content, "character")
    expect_true(all(tpl$role %in% c("system", "user", "assistant")),
      info = name)
    expect_identical(tpl$role[nrow(tpl)], "user", info = name)
  }
})

test_that("only the last row holds the %s slots, one per input (HELP-19)", {
  ns <- asNamespace("TheOpenAIR")
  slots <- c(extract_entities_prompt = 2)
  for (name in prompt_names) {
    tpl <- get(name, envir = ns, inherits = FALSE)
    last <- tpl$content[nrow(tpl)]
    expected <- if (name %in% names(slots)) slots[[name]] else 1
    expect_equal(lengths(regmatches(last, gregexpr("%s", last, fixed = TRUE))),
      expected, info = name)
    # no other sprintf conversion in the row that is formatted
    expect_false(grepl("%", gsub("%s", "", last, fixed = TRUE), fixed = TRUE),
      info = name)
  }
})

test_that("templates are plain ASCII without HTML entities (HELP-20, PKG-17)", {
  ns <- asNamespace("TheOpenAIR")
  for (name in prompt_names) {
    tpl <- get(name, envir = ns, inherits = FALSE)
    expect_true(all(stringi::stri_enc_isascii(tpl$content)), info = name)
    expect_false(any(grepl("&[a-z]+;", tpl$content)), info = name)
  }
  expect_match(nested_to_pipe_prompt$content[3], "(%>%)", fixed = TRUE)
})

test_that("a user object named like a template is never sent (HELP-2)", {
  # restore the session's own refactor_prompt, if it has one
  if (exists("refactor_prompt", envir = globalenv(), inherits = FALSE)) {
    old <- get("refactor_prompt", envir = globalenv(), inherits = FALSE)
    on.exit(assign("refactor_prompt", old, envir = globalenv()), add = TRUE)
  } else {
    on.exit(rm("refactor_prompt", envir = globalenv()), add = TRUE)
  }
  assign("refactor_prompt",
    data.frame(role = "user", content = "USER GLOBAL OBJECT %s"),
    envir = globalenv())
  rec <- local_mock_completion("```r\ny <- 2\n```")
  suppressMessages(refactor("y <- 1+1"))
  expect_false(grepl("USER GLOBAL OBJECT", sent_prompt(rec), fixed = TRUE))
  expect_match(sent_prompt(rec), "Please refactor it", fixed = TRUE)
})
