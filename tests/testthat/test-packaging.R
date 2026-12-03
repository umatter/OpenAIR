# Packaging invariants (PKG-1, PKG-6, PKG-15, PKG-21).

test_that("the tiktoken counters are gone (PKG-6)", {
  ns <- asNamespace("TheOpenAIR")
  for (name in c("num_tokens", "num_tokens_file", "install_tiktoken")) {
    expect_false(exists(name, envir = ns, inherits = FALSE), info = name)
  }
  expect_false("reticulate" %in% names(getNamespaceImports(ns)))
})

# The packages the namespace's own code calls with :: or :::, and those its
# NAMESPACE imports from.
used_packages <- function() {
  ns <- asNamespace("TheOpenAIR")
  found <- character()
  walk <- function(x) {
    if (is.call(x)) {
      head <- x[[1]]
      if (is.name(head) && as.character(head) %in% c("::", ":::")) {
        found <<- c(found, as.character(x[[2]]))
      }
      for (part in as.list(x)) if (!missing(part)) walk(part)
    } else if (is.function(x)) {
      walk(body(x))
      for (f in formals(x)) if (!missing(f)) walk(f)
    } else if (is.pairlist(x) || is.list(x)) {
      for (part in x) if (!missing(part)) walk(part)
    }
  }
  for (name in ls(ns, all.names = TRUE)) {
    obj <- get(name, envir = ns)
    if (is.function(obj)) walk(obj)
  }
  imported <- setdiff(names(getNamespaceImports(ns)), c("base", ""))
  setdiff(unique(c(found, imported)), c("base", "TheOpenAIR"))
}

description_field <- function(field) {
  desc <- read.dcf(system.file("DESCRIPTION", package = "TheOpenAIR"))
  if (!field %in% colnames(desc)) return(character())
  value <- desc[1, field]
  pkgs <- trimws(gsub("\\(.*\\)", "", strsplit(value, ",")[[1]]))
  pkgs[nzchar(pkgs)]
}

test_that("every package used at run time is in Imports (PKG-1)", {
  used <- used_packages()
  expect_equal(setdiff(used, description_field("Imports")), character())
})

test_that("Imports lists only packages the code uses (PKG-1, PKG-15)", {
  expect_equal(setdiff(description_field("Imports"), used_packages()),
    character())
})

test_that("Suggests holds no package the code calls (PKG-1)", {
  expect_equal(intersect(description_field("Suggests"), used_packages()),
    character())
})

test_that("no heavy dependency for a one-liner (PKG-1, PKG-15)", {
  heavy <- c("dplyr", "readr", "lubridate", "data.table", "R.utils",
    "reticulate", "stringr", "tidyr")
  declared <- c(description_field("Imports"), description_field("Suggests"))
  expect_equal(intersect(heavy, declared), character())
})

test_that("the package ships no datasets (PKG-21)", {
  lazydata <- getNamespaceInfo(asNamespace("TheOpenAIR"), "lazydata")
  expect_equal(ls(lazydata, all.names = TRUE), character())
})

test_that("no unused text fixtures are installed (PKG-18)", {
  expect_equal(system.file("text", package = "TheOpenAIR"), "")
})

test_that("DESCRIPTION has https URLs, BugReports and the current API reference (PKG-10, PKG-11)", {
  desc <- read.dcf(system.file("DESCRIPTION", package = "TheOpenAIR"))
  urls <- trimws(strsplit(desc[1, "URL"], ",")[[1]])
  expect_equal(urls,
    c("https://openair-lib.org", "https://github.com/umatter/OpenAIR"))
  expect_equal(unname(desc[1, "BugReports"]),
    "https://github.com/umatter/OpenAIR/issues")
  expect_match(desc[1, "Description"],
    "<https://developers.openai.com/api/reference/overview>", fixed = TRUE)
  expect_false(grepl("platform.openai.com", desc[1, "Description"],
    fixed = TRUE))
})

test_that("Depends states the real minimum R version (PKG-20, MOD-6)", {
  # httr2 needs R >= 4.1
  desc <- read.dcf(system.file("DESCRIPTION", package = "TheOpenAIR"))
  expect_match(desc[1, "Depends"], "R (>= 4.1.0)", fixed = TRUE)
})

test_that("the HTTP layer is httr2, not httr (MOD-6)", {
  imports <- description_field("Imports")
  expect_true("httr2" %in% imports)
  expect_false("httr" %in% imports)
  # req_retry(retry_on_failure) is httr2 1.0.4, the req_get_*() the test
  # helpers use 1.2.0
  desc <- read.dcf(system.file("DESCRIPTION", package = "TheOpenAIR"))
  expect_match(desc[1, "Imports"], "httr2 (>= 1.2.0)", fixed = TRUE)
})

test_that("Suggests requires the testthat the suite uses (PKG-1)", {
  # local_mocked_bindings() is testthat 3.1.7, expect_no_error() 3.1.5
  desc <- read.dcf(system.file("DESCRIPTION", package = "TheOpenAIR"))
  expect_match(desc[1, "Suggests"], "testthat (>= 3.1.7)", fixed = TRUE)
})

# The functions NAMESPACE exports, read from the file (load_all() exports
# everything, so getNamespaceExports() would not tell).
exported_functions <- function() {
  lines <- readLines(system.file("NAMESPACE", package = "TheOpenAIR"))
  exports <- sub("^export\\((.*)\\)$", "\\1", grep("^export\\(", lines,
    value = TRUE))
  gsub("\"", "", exports)
}

test_that("internal plumbing is not exported (DESIGN-3)", {
  exports <- exported_functions()
  internal <- c("clean_output", "replace_file_extension", "extract_blocks",
    "extract_blocks_content", "extract_r_code", "contains_r_func",
    "contains_roxygen", "df_to_csv", "split_text", "read_text_batches",
    "initialize_messages")
  for (name in internal) {
    expect_false(name %in% exports, info = name)
    # still there for the package's own use
    expect_true(exists(name, envir = asNamespace("TheOpenAIR"),
      inherits = FALSE), info = name)
  }
  user_facing <- c("chat", "%c%", "regenerate", "chat_completion",
    "openai_api_key", "start_chat", "set_chatlog", "get_chatlog",
    "list_chatlogs", "delete_chatlog", "clear_chatlog", "add_to_chatlog",
    "is_chatlog", "messages", "messages_content", "usage", "id", "model",
    "created", "object", "tool_calls", "read_text", "count_tokens",
    "parse_response",
    "is_r", "is_python", "is_json", "is_xml", "python_to_r", "r_to_python",
    "java_to_r", "refactor", "add_roxygen", "write_test", "nested_to_pipe",
    "extract_entities", "references_to_bibtex", "write_code", "edit_code",
    "extract_roxygen2",
    "%>%")
  expect_setequal(exports, user_facing)
})

test_that("NEWS.md opens with the DESCRIPTION version (PKG-16)", {
  news <- system.file("NEWS.md", package = "TheOpenAIR")
  skip_if(!nzchar(news), "NEWS.md is not installed")
  desc <- read.dcf(system.file("DESCRIPTION", package = "TheOpenAIR"))
  expect_true(package_version(desc[1, "Version"]) >= "0.2.0")
  first <- grep("^# ", readLines(news), value = TRUE)[1]
  expect_equal(first, paste("# TheOpenAIR", desc[1, "Version"]))
  for (section in c("Breaking changes", "Security", "New features",
    "Bug fixes")) {
    expect_true(any(readLines(news) == paste("##", section)), info = section)
  }
})
