# Packaging invariants (PKG-1, PKG-6, PKG-15, PKG-21).

test_that("the tiktoken counters are gone (PKG-6)", {
  ns <- asNamespace("TheOpenAIR")
  for (name in c("num_tokens", "num_tokens_file", "install_tiktoken")) {
    expect_false(exists(name, envir = ns, inherits = FALSE), info = name)
  }
  expect_false("reticulate" %in% names(getNamespaceImports(ns)))
})
