test_that("add_to_chatlog() appends a data.frame of messages (PKG-1)", {
  id <- "test-add-df"
  on.exit(drop_chatlog(id), add = TRUE)
  start_chat(initial_content = "Be brief.", chatlog_id = id)
  out <- add_to_chatlog(data.frame(role = c("user", "assistant"),
    content = c("q", "a")), chatlog_id = id)
  expect_equal(out@messages$role, c("system", "user", "assistant"))
  expect_equal(get_chatlog(id)@messages$content, c("Be brief.", "q", "a"))
  expect_type(get_chatlog(id)@messages$content, "character")
})
