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

test_that("a chatlog prints its id and messages (CORE-9)", {
  cl <- new("chatlog", messages = initialize_messages(initial_content = "Hi"),
    chatlog_id = "demo-print")
  expect_output(show(cl), "Chatlog ID: demo-print")
  expect_output(print(cl), "Chatlog ID: demo-print")
  out <- capture.output(cl)
  expect_match(out[1], "^Chatlog ID: demo-print")
  expect_true(any(grepl("system", out)))
  expect_false(any(grepl("An object of class", out)))
  # an empty log says so
  empty <- new("chatlog", messages = data.frame(role = character(0),
    content = character(0)), chatlog_id = "e")
  expect_output(show(empty), "no messages")
})

test_that("automatic chatlog ids never collide (CORE-8)", {
  a <- set_chatlog(initial_content = "first")
  b <- set_chatlog(initial_content = "second")
  c <- start_chat(initial_content = "third")
  on.exit(lapply(c(a@chatlog_id, b@chatlog_id, c@chatlog_id), drop_chatlog),
    add = TRUE)
  expect_length(unique(c(a@chatlog_id, b@chatlog_id, c@chatlog_id)), 3)
  expect_equal(get_chatlog(a@chatlog_id)@messages$content, "first")
  expect_equal(get_chatlog(b@chatlog_id)@messages$content, "second")
  expect_match(a@chatlog_id, "^\\.chatlog_")
})

test_that("an automatic id skips one already in use (CORE-8)", {
  ids <- vapply(1:20, function(i) new_chatlog_id(), character(1))
  expect_length(unique(ids), 20)
  taken <- new_chatlog_id()
  assign(taken, "placeholder", envir = OpenAIR_env)
  on.exit(drop_chatlog(taken), add = TRUE)
  expect_false(exists(new_chatlog_id(), envir = OpenAIR_env,
    inherits = FALSE))
})
