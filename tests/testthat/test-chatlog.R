# The chatlog store: is_chatlog(), printing, ids, get/list/delete/clear and
# add_to_chatlog() (CORE-7 to CORE-10, CORE-17).

test_that("is_chatlog() accepts subclasses of chatlog (CORE-17)", {
  setClass("openair_test_sublog", contains = "chatlog",
    where = environment())
  on.exit(removeClass("openair_test_sublog", where = environment()),
    add = TRUE)
  sub <- new("openair_test_sublog", messages = initialize_messages(),
    chatlog_id = "sub")
  expect_true(is_chatlog(sub))
  expect_true(is_chatlog(new("chatlog")))
  expect_false(is_chatlog("chatlog"))
  expect_false(is_chatlog(structure(list(), class = "chatlog")))
})
