# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

An R package that wraps the OpenAI chat-completions API. The repo is `OpenAIR`, but the
**package name is `TheOpenAIR`** (`library(TheOpenAIR)`, `test_check("TheOpenAIR")`). Site:
openair-lib.org (pkgdown, `_pkgdown.yml`, deployed to `gh-pages` by CI): the released version
at the root, the development version at openair-lib.org/dev/.

Version 0.2.0 (CRAN has 0.1.0) is one breaking release. `NEWS.md` lists every user-visible change
under "Breaking changes", "Security", "New features" and "Bug fixes", written for users; a
user-visible change gets an entry there in the same commit. pkgdown renders it as the changelog.

## Commands

`devtools` is not installed on this machine; use the underlying packages directly.

```bash
Rscript -e 'roxygen2::roxygenise()'                          # regenerate NAMESPACE and man/ after editing roxygen comments
Rscript -e 'testthat::test_local()'                          # all tests
Rscript -e 'testthat::test_local(filter = "read_text")'      # one test file (regex on test-<name>.R)
Rscript -e 'rcmdcheck::rcmdcheck(args = c("--no-manual", "--as-cran"))'   # what CI runs
Rscript -e 'pkgdown::build_site()'                           # local site into docs/ (gitignored)
```

CI (`.github/workflows/R-CMD-check.yaml`) is r-lib's check-standard matrix: macOS and Windows
on R release, Ubuntu on devel, release and oldrel-1; live API tests never run there.
`pkgdown.yaml` builds the site from `README.md` (there is no `index.md`) and deploys it to
`gh-pages` with the built-in `GITHUB_TOKEN` (job permission `contents: write`); the
`GH_PAGES_TOKEN` secret is obsolete and can be deleted. `_pkgdown.yml` sets
`development: mode: auto`: a version with a fourth component (`0.2.0.9000`) is built into
`docs/dev/` (red version badge, `noindex`), a release version (`0.2.0`) into `docs/`. The
workflow tells the two apart by which `index.html` exists and deploys with `clean: true`, so
pages of removed objects disappear: a release site replaces the root of `gh-pages` except
`dev/` (`clean-exclude`), a development site replaces only `dev/` (`target-folder`). Pushes
to `main` therefore update /dev/ while `main` carries a `.9000` version, and the root while it
carries a release version; publishing a GitHub release rebuilds the root from the tag. To
rebuild a release's site by hand: `gh workflow run pkgdown.yaml --ref main -f ref=v0.2.0`
(the `ref` input is the tag or commit to build; empty builds the branch run from). A local
`pkgdown::build_site()` writes into `docs/dev/` while the version is `.9000`. All non-PR runs
share one concurrency group (`pkgdown-true`): a run still waiting there is cancelled when a newer
one is queued, so check that a release run completed rather than was cancelled. README.md is also
the CRAN and GitHub page, so its links stay absolute: on /dev/ its "function reference" link opens
the released reference.

`NAMESPACE` and `man/*.Rd` are roxygen output: change the `#'` comments in `R/` and
regenerate, never edit them by hand. Roxygen markdown is on (`Roxygen: list(markdown = TRUE)` in
`DESCRIPTION`): backticks are code, `[fun()]` is a link, `*` starts a list item, and `__x__`
is bold, so put names such as `".__CURRENTCHAT__"` in backticks.

### Tests and the API key

Live API tests are opt-in. Each one calls `skip_if_no_live_api()` (from
`tests/testthat/helper-mock.R`) first inside its `test_that()`; it skips unless
`OPENAI_API_KEY` is set **and** `OPENAI_LIVE_TESTS=true`, so a key in `~/.Renviron` alone
never makes `test_local()` or `rcmdcheck` issue billed calls. Live tests make real, billed
calls whose results depend on model output; they must never `eval()` model output or run it
with Python, only check it parses (`is_r()`, `is_python()`) or its structure. Still run with
`env -u OPENAI_API_KEY` to stay offline.

`tests/testthat/test-live_api.R` is the live check of `chat_completion()` against OpenAI
(run alone: `OPENAI_LIVE_TESTS=true Rscript -e 'testthat::test_local(filter = "live_api")'`,
11 short calls, those that should succeed bounded by `max_completion_tokens`): the default model answers
(`model()` starts with `default_model()`); `max_completion_tokens` + `reasoning_effort = "low"`
+ `seed` are accepted; `response_format` `"json_object"` and a strict `name`+`schema` return
JSON; `tool_choice = "required"` gives `tool_calls()` rows with JSON arguments; the tool
round trip as a data.frame (see `?tool_calls`) is answered; a tiny `max_completion_tokens`
gives `finish_reason` `"length"` and `openair_incomplete_response`; an unknown model is a 404
and an invalid key a 401 `openair_api_error`; `max_tokens` on the default model is a 400.
The status-code tests skip for another `OPENAI_BASE_URL`; the `reasoning_effort` and
`max_tokens` ones (`skip_if_not_default_model()`) also for another `OPENAI_MODEL`.

Prefer offline tests. `helper-mock.R` provides `fake_response()` (a canned chat-completions
response parsed with `jsonlite::fromJSON(simplifyVector = TRUE)` exactly as
`chat_completion()` does, so `choices$message` is the nested data.frame real code sees),
`local_mock_completion(content, finish_reason, usage)` (mocks `chat_completion()`; `finish_reason =
"length"` fakes a truncated reply, `usage = FALSE` a response without a usage block; returns a recorder whose
`$msgs` holds the messages sent; `sent_prompt(rec)` is the last one's content) and
`local_no_completion()` (makes any API call fail, for input-validation tests),
`local_write_code_mocks(lines, interactive, rstudio)` (for `write_code()`/`edit_code()`: makes
the internal `is_interactive()` return `interactive` (default `TRUE`), feeds `read_line()`,
stubs `rstudioapi::isAvailable()` (returns `rstudio`) and records `navigateToFile()`),
`local_editor_recorder(interactive = FALSE)` (for `write_test()`: pins `is_interactive()` and
records `file.edit()` calls in `$opened` instead of opening an editor), `local_current_chat()`
(gives the test an empty `".__CURRENTCHAT__"` and restores the one it set aside, for tests of
`chat()`, `%c%` or `regenerate()` without an id; other chat tests use their own `chatlog_id`
and `drop_chatlog()` it on exit, TEST-7) and `skip_if_no_python()` (skips unless a working interpreter is
found and parses code; mock `find_executables()`/`python_works_at()` and save/restore
`OpenAIR_state$python_interpreter` to test the choice). It also marks `is_python()`'s missing-interpreter warning as given,
so offline results do not depend on Python being installed. Test the HTTP
layer with httr2's own mocking (`httr2::local_mocked_responses()`, MOD-6): `local_mock_http(json,
status, error, headers)` answers every httr2 request with a canned status, body (a string, or a
list sent through `httr2::response_json()`) and headers, or fails as a transport error with
message `error` (an `httr2_failure` whose `parent` holds curl's message, `fake_http_failure()`);
`json` may also be a function of the request. Its recorder holds the last httr2 request in
`$req` (url, options such as `timeout_ms`, the retry `policies`), its url in `$url`, its JSON body
as a string in `$body` and the request count in `$calls`; `sent_payload(rec)` is the body as a
list, `sent_headers(rec)` the headers with the redacted `Authorization` revealed, and
`fake_http_response()` builds a response by hand (e.g. to call a retry policy on it).
`local_no_http()` makes any request fail. A mocked response skips httr2's retry loop; the one
test that runs the loop (a 429 with an HTTP-date `Retry-After`) mocks httr2's internal
`req_perform1()` and `sys_sleep()` and skips if they are renamed. URL input to `read_text()`,
`read_text_batches()` and `count_tokens()` is fetched with httr2 too (internal
`fetch_url_text()`); `local_mock_get(body, status, error)` answers it with text.
`withr` is not a dependency: clean up temp files with `on.exit()` inside `test_that()`.
Set configuration variables with `set_env()` and put them back with `on.exit(restore_env(old))`,
saving every variable the test changes (`Sys.setenv()` on one not in `set_env()` leaks it);
`helper-mock.R` registers a testthat state inspector, so a test that leaves `OPENAI_API_KEY`,
`OPENAI_BASE_URL` or `OPENAI_MODEL` changed gets a "Global state has changed" warning.

## Architecture

**One HTTP call site.** `chat_completion()` (`R/chat_completion.R`) is the only function that
talks to the network for chat: it builds the payload and sends it with httr2 (MOD-6):
`request() %>% req_body_json(auto_unbox = TRUE, digits = NA) %>% req_timeout() %>% req_retry() %>%
req_error(is_error = function(resp) FALSE)`, plus `req_auth_bearer_token()` when there is a key
(redacted when printed). 429, 5xx and transport failures are retried (`retry_is_transient()`,
`retry_backoff()`: 1, 2, 4, ... s, at most 30; `retry_after_seconds()` honours `Retry-After` in
seconds or as an HTTP date, read without the locale by `parse_http_date()`, capped at 60 s);
`options(TheOpenAIR.max_tries = 3, TheOpenAIR.timeout = 120)`. It returns the parsed JSON as a
list and never `NULL`: an HTTP error raises
`openair_api_error` (fields `status`, `type`, `code`, `api_message` from the body's error
object; also for a 200 whose body holds an error object instead of `choices`), a transport
failure or timeout `openair_network_error` (curl's message; the `httr2_failure` in `parent`), a
2xx body that is not JSON `openair_invalid_response`; all inherit `openair_error` (constructors in
`R/errors.R`). The request and both options (single positive numbers, checked by
`request_option()`) are built before the `tryCatch(httr2_failure = )` around
`httr2::req_perform()`, so only a failed request is a network error. Configuration is entirely
through environment variables, read by internal helpers at the bottom of `R/chat_completion.R`
(SEC-4), each empty or blank value counting as unset (`env_setting()`): `OPENAI_API_KEY`
(`~/.Renviron` recommended, `openai_api_key()` for one session), `OPENAI_BASE_URL` (any
OpenAI-compatible provider, default `https://api.openai.com/v1`; a trailing `/chat/completions` is
stripped, `chat_endpoint()`) and `OPENAI_MODEL` (default `gpt-5.4-mini`, `default_model()`).
`api_key_for()` requires a key only for `api.openai.com` (else `openair_missing_key`); other hosts
get no `Authorization` header without one, and a key sent over plain `http` (or a base URL without
a scheme, which `chat_endpoint()` sends as `http://`, as libcurl would) to a non-local host warns once per host
(`openair_insecure_url`, hosts in `OpenAIR_state$insecure_hosts`). `msgs` is checked by
`request_messages()` (CORE-12; a single string is one user message; NA role is refused, NA
content too except on assistant rows of a log with a `function_call`/`tool_calls` column, since
jsonlite drops NA keys) and numbers in the
body are sent at full precision (`digits = NA`, CORE-11). Only the fields given are sent
(NULL entries dropped). Tools (MOD-1, `request_tools()`): `tools`/`tool_choice` pass through
(a single tool is wrapped in a list); the deprecated `functions`/`function_call` warn
(`cli::cli_warn()`, classes `openair_deprecated`/`deprecatedWarning`, like `best_of`) and are mapped onto them, and mixing
old and new is an error; no model allow-list, the API decides. A tool-call reply (content `NA`,
`finish_reason` `"tool_calls"`) is returned intact. Newer fields (MOD-4): `response_format`
(`request_response_format()`: `"json_object"`/`"text"`, a `name`+`schema` list wrapped as
`json_schema`, or a list with `type` as is), `seed`, `max_completion_tokens` (OpenAI reasoning
models need it), `reasoning_effort`, and
`extra_body`, applied last at the top level (`payload[names(extra_body)] <- extra_body`, as in
OpenAI's SDKs: a field is replaced whole, never merged; `NULL` removes it). A `tool_choice` left
without `tools` after that warns (`openair_tool_choice_without_tools`) and is still sent; a named
list of tools is sent as an array (`as_list_of()` unnames). New
arguments were appended after `user`, so positional calls keep working. `stream = TRUE` is an
error (streaming is future work, e.g. via `httr2::req_perform_connection()`).
The default `gpt-5.4-mini` rejects `max_tokens`, `stop`, `logit_bias` and
`reasoning_effort = "minimal"` with a 400 (live probe 2026-12-04); it accepts `temperature`.
`max_tokens` is deliberately sent unchanged, never translated into `max_completion_tokens`,
because other OpenAI-compatible providers and older models expect it. A tool result goes back
as a data.frame `msgs` (assistant row: content `NA`, list column `tool_calls` holding
`resp$choices$message$tool_calls[[1]]`; tool row: `tool_call_id`), documented in `?tool_calls`;
the other rows serialise with an empty `tool_calls`, which OpenAI accepts.

**Export surface (DESIGN-3).** Since 0.2.0 the text and message plumbing (`clean_output()`,
`replace_file_extension()`, `extract_blocks()`, `extract_blocks_content()`, `extract_r_code()`,
`contains_r_func()`, `contains_roxygen()`, `df_to_csv()`, `split_text()`, `read_text_batches()`,
`initialize_messages()`) is internal: `@keywords internal` + `@noRd`, so no man page, and no
exported help page may link to it. `tests/testthat/test-packaging.R` pins the exported set; export
or un-export a function and update that list. `set_chatlog()` is `start_chat()` without `show`,
documented on its page (both in `R/start_chat.R`).

**Response accessors.** `messages()`, `messages_content()`, `usage()`, `id()`, `model()`,
`created()`, `object()` and `tool_calls()` (`R/tool_calls.R`: the first choice's tool calls as a
data.frame `id`, `type`, `name`, `arguments`; no rows without any) each pull one field out of
that response list; the rest of the package
composes them with `%>%` rather than indexing the list directly.

**Stateful chat.** Conversations are S4 `chatlog` objects (`R/class.R`: slots `messages`
data.frame of `role`/`content`, and `chatlog_id`) stored by id in the package-private
environment `OpenAIR_env` (created in `R/zzz.R`; removing that file breaks every chat
function). `chat()` uses the id `".__CURRENTCHAT__"`. `get_chatlog()` raises
`openair_chatlog_not_found` (naming the stored ids) for an unknown id; `list_chatlogs()` and
`delete_chatlog()` list and remove logs; `clear_chatlog()` keeps only the `system` rows
(CORE-10). Every function taking a stored log's id (`start_chat()`/`set_chatlog()`,
`get_chatlog()`, `clear_chatlog()`, `delete_chatlog()`, `add_to_chatlog()`) checks it with the
internal `chatlog_key()`: a single non-empty string, or a chatlog standing for its id. Automatic
ids (`new_chatlog_id(time)`) carry a per-session counter and skip ids already stored (CORE-8).
`add_to_chatlog()` appends a data.frame, or another chatlog's messages, to the stored log
`chatlog_id` (required; a chatlog is never added to itself, CORE-7). `is_chatlog()` is an S4 test
that accepts subclasses (CORE-17), and a chatlog prints through a `show()` method (CORE-9).
`chat()` is transactional (CORE-3): it builds
the request from a local copy of the log (a fresh one from `new_chatlog()` if absent, not yet
stored), appends the user message, calls `chat_completion()`, and only after a valid reply
stores user message and reply together with `commit_chatlog()` (`R/chat_internal.R`); a failed
request leaves `OpenAIR_env` exactly as before. It then renders the reply with the internal
`render_reply()` (`parse_response()` + `cli`, text verbatim), which `regenerate()` shares
(CORE-15); both check `output` with `match.arg()` (CORE-14). `regenerate()` likewise (CORE-2): it stops unless the last message
is an assistant reply, drops it only in the local copy, and commits the new reply on success. Stored
messages hold only `role` and `content`, as character (CORE-4: `chat_columns()`, applied by
`add_to_chatlog()` and `append_messages()`), so provider extras such as `refusal` or
`annotations` are never replayed; `chat_reply()` turns a reply without text content into `""`
with a warning (naming the tools for a tool-call reply: `chat()` does not run tools).
`write_code()`/`edit_code()` (`R/code_session.R`) are interactive by design: they stop at once
with `openair_not_interactive` unless `is_interactive()` (HELP-7), touch RStudio only through
`open_in_rstudio()` (guarded by `rstudioapi::isAvailable()`), default to one session per file
(`chatlog_id = NULL` → `code_session_id(filename)`, keyed by the normalized directory plus file
name, HELP-10), and talk to the API through `code_session_request()`, transactional like `chat()`:
user message and assistant reply are committed together (HELP-14). They write only a fenced code
block or a reply that is entirely R code (`unfenced_r_code()`); no lines are fished out of prose
(HELP-11).
`%c%` is `chat()` on the current chat with an `output` mode (`"message_to_console"`, `"message"`,
`"response_object"`; `NULL` is the console, CORE-16) and no other arguments.

**High-level task helpers** (`python_to_r`, `r_to_python`, `java_to_r`, `refactor`,
`add_roxygen`, `write_test`, `nested_to_pipe`, `extract_entities`, `references_to_bibtex`)
share one pattern, implemented once in `R/run_template.R` (DESIGN-1); a helper is only
`helper_input()` → its own input checks → `check_overwrite()` → `run_template()` → output
validation → `deliver_output()`:

- `helper_input(x)`: `read_text()`, lines joined with `"\n"`, and empty or blank input stops
  with `openair_empty_input` before any other check (HELP-15).
- `run_template(template, inputs, ..., max_input_words = NULL, what)`: checks every input is
  non-blank and, with `max_input_words`, not longer than that many `count_tokens()`-style
  tokens (`openair_input_too_long`; `nested_to_pipe()` passes `n_tokens_limit`, HELP-18), both
  before the paid call; `sprintf`s the inputs into the last row; `chat_completion(...)`; reports
  `Total tokens used` only when the response has a usage block (HELP-17);
  `check_finish_reason(action = "error")`; `messages_content()` → `clean_output()`.
- `deliver_output()`: the return convention (DESIGN-2), see step 5.

1. `read_text()` accepts a file path, URL or literal string and returns a tibble
   (`text`, `file`, `line`, `batch_index`); `file == "character string"` marks literal input.
   One rule decides which (`text_source()` in `R/text_source.R`, TEXT-8, shared with
   `read_text_batches()` and `count_tokens()`): text with a newline is literal, an existing
   regular file (not a directory) is read, an http(s) URL is fetched (timeout option, HTTP
   error status is an error), anything else is literal, with a warning if it looks like a path
   (no spaces, common extension) or names a directory. Input must be a single string
   (`check_string()`, `R/fences.R`).
2. A **prompt template** — a messages data.frame, the internal object `<name>_prompt` in
   `R/sysdata.rda` — has the input `sprintf`-ed into the `%s` of its last row's `content`.
3. `chat_completion(template, ...)` → `messages_content()` → `clean_output()` strips the
   ```` ``` ```` fences and returns one string (several blocks joined by a blank line; the
   info string such as `r` or `{r label}` dropped; the text inside a block never altered;
   unfenced text trimmed). The one fence parser is the internal `fence_segments()`
   (`R/fences.R`, TEXT-1/TEXT-13), shared with `parse_response()`: line-anchored fences of 3+
   backticks closed by the same count. Helpers must not patch its output (no
   `gsub("^python", ...)`). Before that, `check_finish_reason(resp, action = "error")` (`R/errors.R`, HELP-9) raises
   `openair_incomplete_response` on `finish_reason` `"length"` or `"content_filter"` or on a
   reply without content, so a truncated reply is never written or returned; `chat()` and
   `regenerate()` call it with `action = "warn"`. `write_code()`/`edit_code()` call it too.
4. Output is sanity-checked (`is_r()`, `is_python()`, `is_json()`, `is_xml()` only parse it;
   they never run it) and a `cli` warning is raised. Every `is_*()`/`contains_*()` predicate
   shares one input contract, `predicate_text()` (`R/predicates.R`, TEXT-14): non-character,
   `NA` or blank input is `FALSE` without a warning, a vector is collapsed with `"\n"`, CRLF is
   accepted, and the result is one `TRUE`/`FALSE` (`is_python()` may be `NA`). `is_python()`'s
   interpreter is `python_interpreter()`: the first of `python3`, `python`, `py` that
   `find_executables()` (`Sys.which()`) finds and `python_works_at()` can run `-c "import ast"`
   with (the Windows Store alias cannot), cached for the session in `OpenAIR_state`
   (`reset_python_interpreter()` clears it). `python_works_at()` is `TRUE`/`FALSE`/`NA`: a probe
   that timed out (124) or could not start is `NA`, unknown, and a failed search is cached only
   when every candidate was `FALSE`, so a slow first start is probed again on the next call.
   Both run the child through
   `run_python()`, which hides `OPENAI_API_KEY` from it. `is_json()` and
   `is_xml()` judge the string as content, never as a path or URL; `contains_r_func()` parses
   the whole input and looks for assignments of `function`/`\(x)` definitions.
5. Literal or URL input returns the text visibly and writes nothing (`java_to_r()` no longer
   prints it). File input returns the output path **invisibly**, with a `cli` "Wrote ... to"
   line. File input is written next to the original
   through the internal `write_output()` (`R/write_output.R`), which derives the sibling path
   (`".R"`-style extension via `replace_file_extension()`, or a suffix such as `"-pipe.R"`),
   refuses to replace an existing file unless the helper's `overwrite = TRUE`, and refuses to
   write output that failed validation (error class `openair_invalid_output`, text in its
   `output` field). Each helper also calls `check_overwrite()` before the API call so a
   refused write costs nothing. The input file is never modified: `refactor()` writes
   `<name>_refactored.<ext>`, `add_roxygen()` `<name>_documented.<ext>`. `add_roxygen()`
   (HELP-16) finds the top-level function definitions with `r_function_defs()` (parse +
   srcref), skips those with a `#'` line directly above (stops with
   `openair_nothing_to_document` if none is left) and, with a warning naming them, those
   that start on a line of an earlier definition, sends **one request per function**, and
   inserts each reply's `#'` lines above its own function (a reply without any stops with
   `openair_invalid_output`); literal input returns the documented code. `write_test()`
   (HELP-12, `test_file_path()`) writes `tests/testthat/test-<name>.R` when the input sits in a
   package's `R/` (a `DESCRIPTION` one level up; the directory is created), else a sibling
   `test-<name>.R`, and opens it with `file.edit()` only if `is_interactive()`; its output is
   cleaned and must parse (HELP-5). `extract_entities()` (HELP-6, HELP-13) sends each batch
   (its own lines joined with `"\n"`) through `run_template()` and reads every cleaned reply
   with `utils::read.csv(text = )` in `parse_entities()`, never as a path; a reply without
   the `name`/`entity_type`/`description` columns is `openair_invalid_output`; it writes
   nothing and returns a tibble of character columns. `edit_code()` is the one in-place
   writer, by design.

The prompt templates are **internal objects** (HELP-2): their only source is
`data-raw/prompts.R` (build-ignored), which also states the `%s` contract (last row is a `user`
message with one `%s` per input, two for `extract_entities_prompt`, and no other `%`; plain
ASCII). To change one, edit that script, run `Rscript data-raw/prompts.R` from the package root
and commit the regenerated `R/sysdata.rda` with it; `tests/testthat/test-prompts.R` checks the
contract. They are not package data any more (the package ships no datasets since `trump` was removed,
PKG-21), so `TheOpenAIR::`
calls find them unattached and a user object with the same name cannot shadow them. Prompt
wording is unchanged from the old `.rda` files apart from fixes (`%&gt;%`, non-ASCII quotes, lost
line breaks, a missing article). Each helper fills the template matching its name
(`python_to_r()` used to fill `r_to_python_prompt`, HELP-1); the offline tests in
`tests/testthat/test-template_helpers.R` assert which template text each helper sends.

**One token counter.** `count_tokens()` is an offline regex word/punctuation count, an
approximation and not a model's tokenization. The tiktoken counters (`num_tokens()`,
`num_tokens_file()`, `install_tiktoken()`) and the `reticulate` dependency were removed in
0.2.0 (PKG-6).

## Dependencies

Every package the code calls at run time is in `Imports` (cli, httr2, jsonlite, magrittr,
methods, rstudioapi, stringi, tibble, utils, xml2); `Suggests` holds only testthat (>= 3.1.7,
for `local_mocked_bindings()`). Since 0.2.0
(PKG-1, PKG-15) dplyr, readr, lubridate, stringr, R.utils and reticulate are gone: use base R
for one-liners (`rbind()` of role/content data.frames, `as.POSIXct(x, origin = "1970-01-01",
tz = "UTC")`, `sub()`, the internal `is_url()`). tibble stays because `read_text()` and
`extract_entities()` return tibbles; stringi stays for `count_tokens()`'s Unicode-aware split.
`tests/testthat/test-packaging.R` walks the namespace's functions for `pkg::` calls and
imports and fails if one is not in `Imports`, if `Imports` lists an unused package, or if a
`Suggests` package is called. A new runtime dependency goes under `Imports`; a base package
such as `stats` counts too. httr2 replaced httr in 0.2.0 (MOD-6), declared `httr2 (>= 1.2.0)`:
`req_retry(retry_on_failure =)` is 1.0.4, the test helpers' `req_get_*()` 1.2.0. `Depends: R (>= 4.1.0)`
(PKG-20, MOD-6): httr2 needs R 4.1. R/ still uses `%>%`, not `|>` or `\(x)` (house style);
data.frames rely on 4.0's `stringsAsFactors = FALSE`. `withr` and `rlang` arrive with httr2 but
are not declared, so neither R/ nor tests call them directly.

## Review report

`.claude/code_review_report.md` (2026-12-03, commit 5a5d685) lists 102 verified issues with ids
such as `SEC-1`, `CORE-2` and `HELP-8`. Commits that fix one cite its id. `.claude/` is
build-ignored, and pkgdown does not render it. Keep repo-only notes there, not at the top level,
where they would trigger an R CMD check NOTE and be published on openair-lib.org.
