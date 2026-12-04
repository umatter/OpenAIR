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

  # occupy the very id the next call would build (fixed time, next counter
  # value), so only the check against OpenAIR_env can avoid it
  at <- as.POSIXct("2026-01-02 03:04:05")
  n <- OpenAIR_state$chatlog_counter
  taken <- paste0(".chatlog_20260102030405_", n + 1L)
  assign(taken, "placeholder", envir = OpenAIR_env)
  on.exit(drop_chatlog(taken), add = TRUE)
  id <- new_chatlog_id(time = at)
  expect_equal(id, paste0(".chatlog_20260102030405_", n + 2L))
  expect_identical(get(taken, envir = OpenAIR_env), "placeholder")
  expect_false(exists(id, envir = OpenAIR_env, inherits = FALSE))
})

test_that("start_chat() and set_chatlog() accept the ids get_chatlog() does", {
  before <- list_chatlogs()
  for (bad in list(NA_character_, "", c("a", "b"), 1)) {
    expect_error(start_chat(chatlog_id = bad),
      "single non-empty character string")
    expect_error(set_chatlog(chatlog_id = bad),
      "single non-empty character string")
  }
  expect_equal(list_chatlogs(), before)
  expect_false(exists("NA", envir = OpenAIR_env, inherits = FALSE))
})

test_that("get_chatlog() names the stored ids for an unknown id (CORE-10)", {
  id <- "test-get-known"
  on.exit(drop_chatlog(id), add = TRUE)
  start_chat(chatlog_id = id)
  err <- expect_error(get_chatlog("test-no-such-log"),
    class = "openair_chatlog_not_found")
  expect_match(conditionMessage(err), "test-no-such-log", fixed = TRUE)
  expect_match(conditionMessage(err), id, fixed = TRUE)
  expect_equal(err$chatlog_id, "test-no-such-log")
  expect_error(get_chatlog(c("a", "b")), "single")
  expect_error(get_chatlog(NA_character_), "single")
})

test_that("list_chatlogs() lists every stored id, hidden ones too (CORE-10)", {
  a <- start_chat()
  b <- "test-list-named"
  on.exit(lapply(c(a@chatlog_id, b), drop_chatlog), add = TRUE)
  start_chat(chatlog_id = b)
  ids <- list_chatlogs()
  expect_type(ids, "character")
  expect_true(all(c(a@chatlog_id, b) %in% ids))
  expect_identical(ids, sort(ids))
  # only chatlogs are listed
  assign("test-not-a-log", 1, envir = OpenAIR_env)
  on.exit(drop_chatlog("test-not-a-log"), add = TRUE)
  expect_false("test-not-a-log" %in% list_chatlogs())
})

test_that("delete_chatlog() removes a stored log and returns it (CORE-10)", {
  id <- "test-delete"
  on.exit(drop_chatlog(id), add = TRUE)
  cl <- start_chat(initial_content = "Be brief.", chatlog_id = id)
  expect_invisible(out <- delete_chatlog(id))
  expect_identical(out, cl)
  expect_false(id %in% list_chatlogs())
  expect_error(get_chatlog(id), class = "openair_chatlog_not_found")
  expect_error(delete_chatlog(id), class = "openair_chatlog_not_found")
  # a chatlog object stands for its id
  start_chat(chatlog_id = id)
  delete_chatlog(get_chatlog(id))
  expect_false(id %in% list_chatlogs())
})

test_that("clear_chatlog() keeps only the system messages (CORE-10)", {
  id <- "test-clear-system"
  on.exit(drop_chatlog(id), add = TRUE)
  # an empty log stays empty: no NA row is made up
  assign(id, new("chatlog", messages = data.frame(role = character(0),
    content = character(0)), chatlog_id = id), envir = OpenAIR_env)
  out <- clear_chatlog(id)
  expect_equal(nrow(out@messages), 0)
  expect_false(anyNA(get_chatlog(id)@messages))
  # a user message first is not kept as if it were the system prompt
  assign(id, new("chatlog", messages = data.frame(
    role = c("user", "assistant", "system", "user"),
    content = c("q", "a", "Be brief.", "q2")), chatlog_id = id),
    envir = OpenAIR_env)
  expect_equal(clear_chatlog(id)@messages$content, "Be brief.")
  expect_equal(get_chatlog(id)@messages$role, "system")
  expect_equal(rownames(get_chatlog(id)@messages), "1")
  # a chatlog object stands for its id, as in delete_chatlog()
  cl <- start_chat(initial_content = "Sys", chatlog_id = id)
  add_to_chatlog(data.frame(role = "user", content = "q"), chatlog_id = id)
  expect_equal(clear_chatlog(cl)@messages$content, "Sys")
  expect_equal(get_chatlog(id)@messages$content, "Sys")
  expect_error(clear_chatlog(NA_character_), "single non-empty")
})

test_that("add_to_chatlog() appends a chatlog to another log (CORE-7)", {
  a <- "test-add-src"
  b <- "test-add-target"
  on.exit(lapply(c(a, b), drop_chatlog), add = TRUE)
  start_chat(initial_content = "A system", chatlog_id = a)
  add_to_chatlog(data.frame(role = "user", content = "from a"), a)
  start_chat(initial_content = "B system", chatlog_id = b)

  out <- add_to_chatlog(get_chatlog(a), chatlog_id = b)
  expect_equal(out@chatlog_id, b)
  expect_equal(get_chatlog(b)@chatlog_id, b)
  expect_equal(get_chatlog(b)@messages$content,
    c("B system", "A system", "from a"))
  # the source log is untouched
  expect_equal(get_chatlog(a)@messages$content, c("A system", "from a"))
})

test_that("add_to_chatlog() refuses what it cannot add (CORE-7)", {
  a <- "test-add-self"
  on.exit(drop_chatlog(a), add = TRUE)
  cl <- start_chat(initial_content = "A system", chatlog_id = a)
  # a chatlog without a target id would be added to itself
  expect_error(add_to_chatlog(cl), "itself")
  expect_error(add_to_chatlog(cl, chatlog_id = a), "itself")
  expect_equal(get_chatlog(a)@messages$content, "A system")
  # a data.frame needs the id of the log to add to
  expect_error(add_to_chatlog(data.frame(role = "user", content = "x")),
    "chatlog_id")
  # an unknown target is the not-found error
  expect_error(add_to_chatlog(data.frame(role = "user", content = "x"),
    "test-add-missing"), class = "openair_chatlog_not_found")
  # neither a data.frame nor a chatlog
  expect_error(add_to_chatlog("hello", a), "data.frame")
})

test_that("delete_chatlog() names its argument chatlog_id (DESIGN-4)", {
  expect_named(formals(delete_chatlog), "chatlog_id")
  expect_named(formals(clear_chatlog), "chatlog_id")
  id <- "test-delete-named"
  on.exit(drop_chatlog(id), add = TRUE)
  start_chat(chatlog_id = id)
  delete_chatlog(chatlog_id = id)
  expect_false(id %in% list_chatlogs())
})
