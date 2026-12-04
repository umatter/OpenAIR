test_that("is_json returns TRUE for valid input", {
  expect_true(is_json('{"name": "John", "age": 30}'))
})

test_that("is_json returns FALSE for invalid input", {
  expect_false(is_json('{"name": "John", age: 30}'))
})

test_that("is_json returns FALSE for empty input, silently (TEST-12)", {
  expect_silent(res <- is_json(""))
  expect_false(res)
})

test_that("is_json returns FALSE for non-character input (TEXT-14)", {
  expect_silent(res <- is_json(123))
  expect_false(res)
})
