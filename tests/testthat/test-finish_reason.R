# check_finish_reason() and its callers (HELP-9).

test_that("check_finish_reason passes complete replies", {
  resp <- fake_response("done")
  expect_invisible(check_finish_reason(resp, "error"))
  expect_no_warning(check_finish_reason(resp, "warn"))
  expect_identical(check_finish_reason(resp, "error"), resp)
  # other reasons (e.g. a tool call) are not truncation
  expect_no_warning(check_finish_reason(fake_response("x",
    finish_reason = "tool_calls"), "warn"))
})

test_that("check_finish_reason warns or errors on length and content_filter", {
  for (reason in c("length", "content_filter")) {
    resp <- fake_response("partial", finish_reason = reason)
    expect_warning(check_finish_reason(resp), paste0("\"", reason, "\""),
      class = "openair_incomplete_response_warning")
    err <- tryCatch(check_finish_reason(resp, action = "error"),
      error = identity)
    expect_s3_class(err, c("openair_incomplete_response", "openair_error",
      "error", "condition"), exact = TRUE)
    expect_equal(err$finish_reason, reason)
    expect_equal(err$output, "partial")
    expect_match(conditionMessage(err), "nothing was written")
  }
  # the explanation names both token limits and the context length
  expect_warning(check_finish_reason(fake_response("x",
    finish_reason = "length")),
    "max_completion_tokens or max_tokens limit, or the model's context length",
    fixed = TRUE)
  expect_error(check_finish_reason(fake_response("x"), action = "nope"))
})

test_that("check_finish_reason looks at every choice", {
  resp <- fake_response(c("a", "b"), n = 2)
  resp$choices$finish_reason <- c("stop", "length")
  expect_warning(check_finish_reason(resp), "\"length\"")
})

test_that("check_finish_reason(action = \"error\") refuses missing content", {
  resp <- fake_response("x", finish_reason = "function_call")
  resp$choices$message$content <- NA
  expect_error(check_finish_reason(resp, "error"), "no text content",
    class = "openair_incomplete_response")
  # chat() handles missing content itself (stored as "", CORE-4)
  expect_no_warning(check_finish_reason(resp, "warn"))
})

test_that("chat() warns on a truncated reply and names the reason", {
  id <- "test-chat-truncated"
  on.exit(drop_chatlog(id), add = TRUE)
  local_mock_completion("Once upon a", finish_reason = "length")
  expect_warning(out <- chat("story", chatlog_id = id, output = "message"),
    "finish_reason \"length\"", class = "openair_incomplete_response_warning")
  expect_equal(out, "Once upon a")
  expect_equal(get_chatlog(id)@messages$content[3], "Once upon a")
})

test_that("chat() warns on a filtered reply", {
  id <- "test-chat-filtered"
  on.exit(drop_chatlog(id), add = TRUE)
  local_mock_completion("partial", finish_reason = "content_filter")
  expect_warning(chat("x", chatlog_id = id, output = "message"),
    "content_filter")
})

test_that("extract_entities does not parse a truncated reply", {
  local_mock_completion("type,entity\nlocations,Par",
    finish_reason = "length")
  expect_error(suppressMessages(extract_entities("Paris is nice.")),
    class = "openair_incomplete_response")
})
