# The response accessors on a canned response, offline (TEST-5).

test_that("the accessors return the fields of a response", {
  resp <- fake_response("Hi there", id = "chatcmpl-1", model = "gpt-acc")
  expect_equal(id(resp), "chatcmpl-1")
  expect_equal(model(resp), "gpt-acc")
  expect_equal(object(resp), "chat.completion")
  expect_equal(messages_content(resp), "Hi there")
  expect_equal(messages(resp)$role, "assistant")
  expect_equal(usage(resp)$total_tokens, 15)
})

test_that("created() is a UTC date-time, in base R (PKG-1, PKG-3)", {
  resp <- fake_response(created = 1700000000L)
  when <- created(resp)
  expect_s3_class(when, "POSIXct")
  expect_equal(attr(when, "tzone"), "UTC")
  expect_equal(format(when, "%Y-%m-%d %H:%M:%S"), "2023-11-14 22:13:20")
  expect_equal(as.numeric(when), 1700000000)
})

test_that("created() accepts double and float timestamps (CORE-13)", {
  # after 2038 jsonlite parses the timestamp as a double
  expect_equal(created(list(created = 3e9)),
    as.POSIXct(3e9, origin = "1970-01-01", tz = "UTC"))
  float <- jsonlite::fromJSON('{"created": 1700000000.0}')
  expect_equal(format(created(float), "%Y-%m-%d"), "2023-11-14")
  expect_error(created(list(created = "1700000000")), "must be a number")
  expect_error(created(list(created = c(1, 2))), "must be a number")
  expect_error(created(list()), "must be a number")
})

test_that("usage() says a usage block must be a list (CORE-14)", {
  expect_error(usage(list(usage = "a")), "usage must be a list")
})
