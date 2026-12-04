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
