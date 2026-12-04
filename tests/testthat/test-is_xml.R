
# Begin the test
test_that("is_xml function works correctly", {
  # Test that function returns TRUE for valid input
  test_that("is_xml returns TRUE for valid input", {
    # Test function with valid input
    expect_true(is_xml('<?xml version="1.0"?><root><element>value</element></root>'))
  })
  
  # Test that function returns FALSE for invalid input
  test_that("is_xml returns FALSE for invalid input", {
    # Test function with invalid input
    expect_false(is_xml('<root><element>value</element></root'))
  })
  
  # Test that function returns FALSE for empty input
  test_that("is_xml returns FALSE for empty input", {
    # Test function with empty input
    expect_false(is_xml(''))
  })
  
  # Non-character input is FALSE, without a warning (TEXT-14)
  test_that("is_xml returns FALSE for non-character input", {
    expect_silent(res <- is_xml(123))
    expect_false(res)
  })
})
