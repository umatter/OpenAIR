test_that("references_to_bibtex function works correctly (live)", {
  skip_if_no_live_api()
  references <- paste0("Doe, J., & Smith, J. (2020). The title of the paper. ",
    "Journal of Scientific Computing, 12, 45-67.")
  bibtex_output <- references_to_bibtex(references)
  expect_match(bibtex_output, "^[@|\n@].+\\{.+,.+\\}", all = TRUE)
})
