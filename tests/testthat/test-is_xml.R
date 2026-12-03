test_that("is_xml returns TRUE for valid input", {
  expect_true(is_xml('<?xml version="1.0"?><root><element>value</element></root>'))
})

test_that("is_xml returns FALSE for invalid input", {
  expect_false(is_xml('<root><element>value</element></root'))
})

test_that("is_xml returns FALSE for empty input, silently (TEST-12)", {
  expect_silent(res <- is_xml(""))
  expect_false(res)
})

test_that("is_xml returns FALSE for non-character input (TEXT-14)", {
  expect_silent(res <- is_xml(123))
  expect_false(res)
})
