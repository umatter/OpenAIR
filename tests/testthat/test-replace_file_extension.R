test_that("replace_file_extension replaces the extension of the basename", {
  expect_equal(replace_file_extension("example_document.txt", ".bib"),
    "example_document.bib")
  expect_equal(replace_file_extension("a/b.py", ".R"), "a/b.R")
  expect_equal(replace_file_extension("/home/u/proj/x.txt", ".bib"),
    "/home/u/proj/x.bib")
})

test_that("dots in parent directories are left alone (TEXT-2)", {
  expect_equal(replace_file_extension("dir.with.dots/file", ".bib"),
    "dir.with.dots/file.bib")
  expect_equal(replace_file_extension("dir.v2/script.py", ".R"),
    "dir.v2/script.R")
  expect_equal(replace_file_extension("/home/u/.config/x", ".R"),
    "/home/u/.config/x.R")
})

test_that("an extensionless file gets the extension appended (TEXT-2)", {
  expect_equal(replace_file_extension("noext", ".bib"), "noext.bib")
  # a leading dot does not start an extension
  expect_equal(replace_file_extension(".Rprofile", ".bak"), ".Rprofile.bak")
  expect_equal(replace_file_extension(".hidden.txt", ".bib"), ".hidden.bib")
})

test_that("only the last extension is replaced", {
  # documented behaviour: file.tar.gz -> file.tar<new_extension>
  expect_equal(replace_file_extension("file.tar.gz", ".bib"), "file.tar.bib")
})

test_that("replace_file_extension errors instead of returning the input path", {
  expect_error(replace_file_extension("script.R", ".R"), "same as the input")
  expect_error(replace_file_extension("noext", ""), "same as the input")
  expect_error(replace_file_extension("a.b/", ".R"), "does not name a file")
})

test_that("replace_file_extension validates its arguments", {
  expect_error(replace_file_extension(c("a", "b"), ".R"), "single character")
  expect_error(replace_file_extension("a.txt", 1), "single character")
})
