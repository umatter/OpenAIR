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

test_that("start_chat() and set_chatlog() return the stored chatlog (PKG-3, PKG-4)", {
  id <- "test-start-doc"
  on.exit(drop_chatlog(id), add = TRUE)
  cl <- start_chat(initial_content = "Be brief.", chatlog_id = id)
  expect_true(is_chatlog(cl))
  expect_equal(cl@chatlog_id, id)
  expect_equal(cl@messages$role, "system")
  expect_equal(cl@messages$content, "Be brief.")
  expect_identical(get_chatlog(id), cl)
})

test_that("clear_chatlog() returns the cleared chatlog invisibly (PKG-3)", {
  id <- "test-clear-doc"
  on.exit(drop_chatlog(id), add = TRUE)
  start_chat(initial_content = "Be brief.", chatlog_id = id)
  add_to_chatlog(data.frame(role = c("user", "assistant"),
    content = c("q", "a")), chatlog_id = id)
  expect_invisible(out <- clear_chatlog(id))
  expect_true(is_chatlog(out))
  expect_equal(out@messages$content, "Be brief.")
  expect_identical(get_chatlog(id), out)
})

test_that("initialize_messages() gives one role/content row (PKG-4)", {
  m <- initialize_messages(initial_content = "Hi")
  expect_equal(m, data.frame(role = "system", content = "Hi"))
  expect_equal(initialize_messages("user", "Hello")$role, "user")
})
