# Code review: TheOpenAIR (R package)

**Scope:** repository `/home/umatter/tools/OpenAIR` at commit `5a5d685` ("Add CLAUDE.md with dev commands and architecture notes", package version 0.1.1), reviewed 2026-12-03. Everything under `R/` (57 files), `tests/testthat/` (26 files), `data/*.rda`, `inst/`, `DESCRIPTION`, `NAMESPACE`, `man/`, README/index.md, `_pkgdown.yml`, `.Rbuildignore`/`.gitignore` and the GitHub Actions workflows. No file in the repository was modified by the review; all scratch work ran in a separate directory.

## Method

- **Six dimension reviewers**, each reading its files in full: core API and chat state; high-level helpers and prompt data; text/parsing utilities; packaging, CRAN, docs and CI; tests; security and modernization.
- **Adversarial verification of every batch.** A separate verifier re-read the cited code and tried to reproduce each finding offline in R 4.3.3 (`pkgload::load_all`, or an installed build in a scratch library). Every run used `env -u OPENAI_API_KEY`; `chat_completion()` or `httr::POST` was mocked with `testthat::local_mocked_bindings`, and the two scripts that set a dummy key pointed `OPENAI_BASE_URL` at `http://127.0.0.1:9`, so no request reached the network. The verifier re-rated severity and recorded corrections, which this report applies.
- **A completeness critic** read every `R/` file that no reviewer had listed and added cross-cutting findings.
- **Result:** 162 raw findings verified (138 confirmed, 24 partially confirmed), 1 refuted, **102 unique issues** after merging duplicates (1 critical, 14 high, 32 medium, 43 low, 12 nit).
- **Merging.** The reviewers overlapped heavily; the same defect often appears two to seven times (is_r() was reported seven ways, the clean_output tag leak four, the `functions`/-0613 gate three). Each issue lists every source finding; Appendix B maps all 162. A merged issue keeps the highest severity the evidence supports and the most precise reproduction. Three deliberate exceptions:
  - **CORE-9** (chatlog print method) is low: one source said medium but its verifier called that "generous" for a cosmetic issue; the other said nit.
  - **HELP-7** (RStudio requirement) is medium: one source kept high, the other's verifier lowered it to low. The functions fail fast with a clear message and lose no data on their own (the data loss is HELP-4), but two exported functions are unusable outside RStudio.
  - **TEXT-5** (read_text_batches) is medium rather than high: it errors cleanly before any API call and corrupts nothing; the batching damage is in HELP-6.
- Related but distinct defects stay separate and cross-reference each other (for example the is_r() and is_python() execution issues, or chat()'s missing rollback and regenerate()'s premature delete). Test files that merely encode a source bug as expected behaviour were merged into that source bug (test-is_r.R and test-nested_to_pipe.R:25 into SEC-1, the untested contains_r_func and replace_file_extension findings into TEXT-4 and TEXT-2).

## Executive summary

TheOpenAIR passes `R CMD check --as-cran` with no errors or warnings and has a sensible shape: one HTTP call site, chat state in a package-private environment, and a consistent read -> template -> request -> clean -> validate pipeline for its helpers. Underneath that, three things make it unsafe and unreliable to use as it stands. First, the code-validation helpers and the chat console renderer execute untrusted text: `is_r()` evaluates model output and whole user scripts, `is_python()` runs generated Python with the API key in its environment, and `chat()` evaluates `{...}` in replies. Second, every API failure is turned into an invisible NULL, which the chat state and all helpers then mishandle (dangling user turns, deleted history, misleading errors). Third, several file-writing helpers destroy or corrupt user files, and the shared output cleaner breaks nearly every converted result (stray `r` tag line, deleted `{x}` bodies). The test suite cannot catch any of this: almost all of it is gated on a live key, and offline only 10 of 48 exported functions run. Most fixes are small (effort S) and several collapse into one shared helper (DESIGN-1).

### Top risks

1. **[SEC-1](#sec-1-is_r-validates-code-by-eval-ing-it-so-user-scripts-and-model-output-run-in-the-r-session)** (critical). Model output and whole user scripts are executed during "validation" (`is_r()` calls `eval()`); a refactor of `cleanup.R` runs `unlink()` before any API call.
2. **[SEC-3](#sec-3-chat-passes-model-replies-to-clicli_text-as-a-glue-template-so-expr-in-a-reply-is-executed)** (high). Every `chat()` reply is rendered as a cli/glue template, so `{expr}` in a reply runs as R code on the default chat path (reproduced: a mocked reply created a file).
3. **[SEC-2](#sec-2-is_python-runs-model-generated-python-under-each-interpreter-found-with-the-api-key-in-its-environment)** (high). `is_python()` runs generated Python (twice when both interpreters exist) with `OPENAI_API_KEY` in its environment; reproduced writing the key to disk.
4. **[CORE-1](#core-1-chat_completion-swallows-http-and-network-errors-invisible-null-blank-status-code-api-error-body-discarded)** (high). Every HTTP or network failure becomes an invisible NULL with a blank status code; users see "Expected list object" instead of "quota exceeded" or "context too long".
5. **[CORE-2](#core-2-regenerate-deletes-the-last-message-before-the-request-every-failure-destroys-more-history)** (high). `regenerate()` deletes the last message before calling the API; each failed retry erases more of the conversation.
6. **[HELP-3](#help-3-refactor-overwrites-the-source-file-and-appends-the-old-code-uncommented-so-the-old-version-stays-live)** (high). File helpers corrupt or overwrite user files: `refactor()` leaves the old code live (sourcing gave `counter = 1`, not 100), `write_code()` empties an existing file, and extensionless inputs are overwritten in place ([HELP-4](#help-4-write_code-truncates-an-existing-file-before-anything-else-outside-rstudio-it-then-errors-leaving-the-file-empty), [TEXT-2](#text-2-replace_file_extension-returns-the-input-path-when-there-is-no-extension-and-cuts-at-dots-in-parent-directories), [HELP-8](#help-8-file-writing-helpers-overwrite-existing-files-without-a-check-and-write-output-that-already-failed-validation)).
7. **[TEXT-1](#text-1-clean_output-keeps-the-fence-language-tag-and-deletes-every-word-brace-group-corrupting-converted-code-and-bibtex)** (high). `clean_output()` leaks the fence language tag and deletes `{word}` groups, so converted R code starts with a stray `r` line and BibTeX loses `journal={Econometrica}`.
8. **[HELP-1](#help-1-python_to_r-sends-the-r-to-python-template-so-the-model-is-asked-to-translate-in-the-wrong-direction)** (high). `python_to_r()` sends the R-to-Python template, and every template helper fails when called as `TheOpenAIR::fn()` without `library()` ([HELP-2](#help-2-prompt-templates-shipped-as-lazydata-are-not-found-via--and-can-be-shadowed-by-user-objects)).
9. **[PKG-1](#pkg-1-runtime-dependencies-dplyr-readr-jsonlite-and-lubridate-are-only-in-suggests-chat-read_text-and-every-helper-fail-on-a-default-install)** (high). dplyr, readr, jsonlite and lubridate are runtime dependencies listed only in Suggests; the depends-only check fails in `read_text()`, and `chat()` needs dplyr.
10. **[TEST-1](#test-1-no-offline-mocked-tests-for-chat_completion-chat-state-or-any-template-helper-38-of-48-exports-never-run-offline)** (high). There is no offline test of `chat_completion()`, the chat state or any template helper; a one-line mock catches HELP-1 at once.
11. **[PKG-2](#pkg-2-claudemd-is-not-build-ignored-r-cmd-check-note-and-pkgdown-would-publish-it-as-claudehtml)** (medium). `CLAUDE.md` is not build-ignored and would be published as `openair-lib.org/CLAUDE.html` on the next push (commit 5a5d685 is not yet pushed).

### Health snapshot

| Check | Result |
|---|---|
| `rcmdcheck --as-cran --no-manual` (R 4.3.3) | 0 errors, 0 warnings, 3 NOTEs: moved API reference URL (PKG-10); "unable to verify current time" (environmental, no time server reachable from the sandbox); non-standard top-level file `CLAUDE.md` (PKG-2). Examples all pass; slowest is read_text at 0.59 s. |
| Same check with `_R_CHECK_DEPENDS_ONLY_=true` | **ERROR** in examples: `read_text("Hello, how are you?")` -> `there is no package called 'readr'` (PKG-1). Also a NOTE: 1 marked UTF-8 string in data (PKG-17). |
| Offline test run (`testthat::test_local()`, testthat 3.3.2, no key) | 51 pass, 17 skip, 2 warnings, 0 fail. Skips: 15 API-key gates (11 of them top-level `skip()` calls), 1 wrong "Python not installed" skip (TEST-3), 1 empty test (TEST-11). Both warnings come from `test-df_to_csv.R:20` (TEST-10). |
| Offline function coverage | 10 of 48 exported functions executed (about 21%); covr is not installed, so line coverage was not computed. The reviewer measured this by tracing; the verifier's own trace recorded nothing inside `test_dir`, so it confirmed the count from the skip list and file contents instead. |
| roxygen2 8.1.1 on a copy | NAMESPACE and `man/` in sync apart from formatting and the package Rd's cph line; no stale Rd files. |
| pkgdown 2.2.1 | `check_pkgdown()` errors (PKG-11); `build_site()` succeeds but publishes `CLAUDE.html` (PKG-2). |

### Strengths

The package already has the seams a fix needs. All network traffic goes through one function, `chat_completion()`, which `local_mocked_bindings()` replaces without any change to the code; chat state lives in a private environment rather than the global one; and the helpers share one recognisable pipeline that can be pulled into a single internal function. The prompt templates are safe against format-string injection (user text is always a `sprintf` argument, never the format), the API key is never printed or logged and the git history holds no keys, and the pure-function tests that do run assert exact values and clean up after themselves. R CMD check is clean apart from three NOTEs, roxygen output is in sync, and every exported function has a `\value` section.

## Unique issues by severity and area

| Area | Critical | High | Medium | Low | Nit | Total |
|---|---:|---:|---:|---:|---:|---:|
| Security & code execution (`SEC`) | 1 | 2 | 0 | 2 | 0 | 5 |
| Core API & chat state (`CORE`) | 0 | 2 | 6 | 7 | 2 | 17 |
| High-level helpers & prompt data (`HELP`) | 0 | 6 | 10 | 3 | 3 | 22 |
| Text & parsing utilities (`TEXT`) | 0 | 2 | 7 | 5 | 1 | 15 |
| Packaging, CRAN, docs & CI (`PKG`) | 0 | 1 | 3 | 14 | 3 | 21 |
| Tests (`TEST`) | 0 | 1 | 3 | 7 | 1 | 12 |
| Modernization (API surface) (`MOD`) | 0 | 0 | 2 | 3 | 1 | 6 |
| Cross-cutting design (`DESIGN`) | 0 | 0 | 1 | 2 | 1 | 4 |
| **Total** | **1** | **14** | **32** | **43** | **12** | **102** |

Severities are the verifiers' re-rated values. Where merged sources disagreed, the issue keeps the highest severity the evidence supports; in three cases the merged issue sits below its highest source rating, for the reasons given in the Method section (CORE-9, HELP-7, TEXT-5).

## Findings by area

One section per area, issues ordered by severity within each. Every issue gives severity, effort (S/M/L as estimated by the reviewers), locations, a short evidence quote, what happens (with what the verifier reproduced), the suggested fix, and the source finding ids. Statements marked as inferred or not run were not reproduced offline.

## Security & code execution

### SEC-1: is_r() validates code by eval()-ing it, so user scripts and model output run in the R session

- **Severity:** critical | **Effort:** S
- **Location:** `R/is_r.R:28`. Called on user input at `R/refactor.R:38` and `R/nested_to_pipe.R:47`; on model output at `R/python_to_r.R:60`, `R/java_to_r.R:67`, `R/refactor.R:62`, `R/nested_to_pipe.R:76`, `R/write_code.R:104`, `R/edit_code.R:107,110,118`. Tests that encode the behaviour: `tests/testthat/test-is_r.R:8`, `tests/testthat/test-nested_to_pipe.R:25`.
- **Evidence:**
  ```r
  return(!inherits(try(eval(parse(text = code)), silent = TRUE), "try-error"))
  ```
  The roxygen (lines 3-6) says the function only "attempts to parse" the string.
- **What happens:** Every "is this valid R?" check executes the code. Reproduced offline: `is_r(sprintf("file.create('%s')", f))` returned TRUE and created the file; `is_r("assign('injected', 42, envir = globalenv())")` set a global; `is_r('cat("SIDE EFFECT EXECUTED\n"); TRUE')` printed. A mocked `refactor()` on a script containing `writeLines('ran', marker)` created the marker before `chat_completion` was reached, and a mocked `python_to_r()` whose reply was `cat("MODEL CODE RAN")` printed it. So `refactor("analysis.R")` runs the whole user script (including `unlink()`, long model fits, `system()`) just to check it, and every converter runs the model's code before the user has seen it. `read_text()` accepts URLs, so `nested_to_pipe(url)` runs remote code. The write_code/edit_code calls evaluate the model's prose (`text`), not just the code block, up to three times. A prompt-injected input or a compromised `OPENAI_BASE_URL` provider gets code execution with the user's privileges, including access to `Sys.getenv("OPENAI_API_KEY")`.
  It also gives wrong answers: syntactically valid code that fails at run time counts as invalid. `is_r("x <- 5 + 'a'")`, `is_r("library(notapkgxyz)")`, `is_r("stop('x')")` and `is_r("y <- x + 1")` are all FALSE; `nested_to_pipe("head(subset(mydf, a > 1))")` and `refactor("summary(my_data$income)")` stop with "does not contain valid R code". `test-is_r.R:8-9` asserts FALSE for the valid `"x <- 5 + 'a'"`, so a parse-only fix would fail the suite. `test-nested_to_pipe.R:25` expects the valid `"invalid_input <- x + y"` to error; with `x` and `y` defined in `.GlobalEnv` it passed validation and reached the (mocked) API call.
- **Fix:** Parse only: `is_r <- function(code) is.character(code) && length(code) >= 1 && !anyNA(code) && any(nzchar(trimws(code))) && !inherits(tryCatch(parse(text = code, keep.source = FALSE), error = identity), "error")`. Change `test-is_r.R:8-9` and `test-nested_to_pipe.R:25` to real syntax errors (`"x <- ("`), add `expect_true(is_r("stop('x')"))` and a test that `is_r("file.create(tempfile())")` leaves no file. Fix the "Invalid R code" example.

Sources: F001, F002, F003, F014, F020, F071, F120

### SEC-2: is_python() runs model-generated Python, under each interpreter found, with the API key in its environment

- **Severity:** high | **Effort:** S
- **Location:** `R/is_python.R:33-46`; called on model output at `R/r_to_python.R:55`.
- **Evidence:**
  ```r
  suppressWarnings(system2("python", temp_file, stdout = temp_stdout, stderr = temp_stderr))
  ...
  suppressWarnings(system2("python3", temp_file, ...))
  ```
- **What happens:** The "syntax check" runs the code as a script, under `python` and again under `python3` when both are on PATH, with stdin inherited and no timeout. Reproduced (python3 only on this machine): `is_python("open(f,'a').write('ran')")` wrote the file; with the key set the way `openai_api_key()` sets it (`Sys.setenv`), `is_python("import os; open(f,'w').write(os.environ['OPENAI_API_KEY'])")` wrote the key to disk. The result depends on runtime, not syntax: `"import numpy_not_installed_xyz"` is FALSE, `"import sys; sys.exit(0)\nthis is not python"` is TRUE, and with no interpreter on PATH `print(1)` is FALSE. `is_python("x = input()")` hung until the 120 s tool timeout when stdin was open (the normal interactive case); with stdin at EOF it returned FALSE. `is_python(123)` errors with "can only write character objects". Rated high rather than critical because only `r_to_python()` calls it; it is the same class of defect as the is_r() issue above (F001 covers both).
- **Fix:** Compile without executing, under one interpreter, with a timeout, no stdin and the key stripped: `py <- Sys.which(c("python3","python")); py <- py[nzchar(py)][1]; if (is.na(py)) return(NA); system2(py, c("-c", shQuote("import ast,sys; ast.parse(open(sys.argv[1]).read())"), shQuote(temp_file)), stdout = FALSE, stderr = FALSE, stdin = "", timeout = 10, env = "OPENAI_API_KEY=") == 0`. Return NA when no interpreter exists and FALSE for non-character input; clean up temp files with `on.exit()`.

Sources: F017, F025

### SEC-3: chat() passes model replies to cli::cli_text() as a glue template, so {expr} in a reply is executed

- **Severity:** high | **Effort:** S
- **Location:** `R/chat.R:82`; same pattern with file names at `R/add_roxygen.R:56`, `R/refactor.R:77`.
- **Evidence:**
  ```r
  if (part$type == "text") {
    cli::cli_text(part$content)
  ```
- **What happens:** `cli_text()` treats its argument as a glue template and evaluates every `{expr}` in the caller's environment. This is a separate execution path from is_r() and sits on the default `chat()` / `%c%` path. Reproduced with `chat_completion` mocked to return `"Wrap it as {file.create('<scratch>/PWNED')} please"`: `chat("hi")` printed "Wrap it as TRUE please" and the file existed afterwards. Ordinary answers about R break it too: `cli_text("... like {col} inside glue.")` errors with "cannot coerce type 'closure' to vector of type 'character'" (after the reply was already appended to the chatlog), `{{double}}` prints as `{double}`, and `{.emph x}` is rendered as markup. The helpers' `cli_alert_success(paste0("Added documentation to ", filename))` interpolates user file names the same way.
- **Fix:** Never pass untrusted text as a cli format string: `cli::cli_text("{part$content}")` or `cli::cli_verbatim(part$content)`; use `{.file {filename}}` in the helpers. Add an offline test with a mocked reply that contains braces.

Sources: F029

### SEC-4: OPENAI_BASE_URL / OPENAI_MODEL handling: empty values and full-endpoint URLs build broken requests; key required even for local servers

- **Severity:** low | **Effort:** S
- **Location:** `R/chat_completion.R:74-82`
- **Evidence:**
  ```r
  base_url <- sub("/+$", "", Sys.getenv("OPENAI_BASE_URL", "https://api.openai.com/v1"))
  API_ENDPOINT <- paste0(base_url, "/chat/completions")
  ```
- **What happens:** Trailing slashes are handled correctly, but `Sys.getenv(x, default)` returns `""` for a variable that is set but empty (common in `.Renviron` templates and CI). Mocked: `OPENAI_BASE_URL=''` POSTs to `/chat/completions`; `OPENAI_MODEL=''` sends `{"model":""}`; a pasted full endpoint `https://example.com/v1/chat/completions/` becomes `.../v1/chat/completions/chat/completions`. Each failure is then swallowed as NULL (CORE-1). Only a Bearer header can be sent, so Azure OpenAI (`api-key` header, `api-version` query) and OpenRouter attribution headers cannot be configured, and line 81 stops when no key is set, which blocks keyless local servers (Ollama, llama.cpp, vLLM). The key goes to whatever host is configured, including plain `http://`. Sending the key to the configured host is intended and matches the OpenAI SDK convention; only the missing warning for non-https URLs is a hardening point.
- **Fix:** Treat empty as unset for both variables, strip a trailing `/chat/completions`, add `base_url`, `api_key` and `headers = list()` arguments defaulting to options/env, allow an empty key when the host is not api.openai.com, and warn when the scheme is `http` and the host is not localhost.

Sources: F134, F145

### SEC-5: API key check and UX: error names a non-existent `api_key` argument; scripts are encouraged to hold literal keys

- **Severity:** low | **Effort:** S
- **Location:** `R/chat_completion.R:81-83`, `R/openai_api_key.R:19`
- **Evidence:**
  ```r
  if (is.null(api_key) | api_key == "") {
    stop(paste0("API key is missing. Provide it as the 'api_key' argument or ", ...
  ```
- **What happens:** `chat_completion()` has no `api_key` argument; following the message gives `unused argument (api_key = "sk")` (reproduced). `Sys.getenv()` never returns NULL, so `is.null()` is dead, and `|` should be `||`. `openai_api_key()` does no validation (`openai_api_key(NULL)` fails with "wrong length for argument"; keys with whitespace or quotes are accepted and fail later as a swallowed 401), and README plus every example use `openai_api_key("your_api_key_here")`, which puts the secret in scripts and `.Rhistory`. `Sys.setenv` also exports the key to every child process (see the is_python() issue). On the positive side, the key is never printed or logged and `git log --all -p` contains no `sk-` tokens.
- **Fix:** `if (!nzchar(api_key)) stop("API key is missing. Call openai_api_key() or set OPENAI_API_KEY (e.g. in ~/.Renviron).")`. Have `openai_api_key()` with no argument prompt via askpass / `rstudioapi::askForPassword` when interactive, trim and validate, and recommend `.Renviron` in the docs. Optionally add a real `api_key` argument.

Sources: F085, F135

## Core API & chat state

### CORE-1: chat_completion() swallows HTTP and network errors: invisible NULL, blank status code, API error body discarded

- **Severity:** high | **Effort:** S
- **Location:** `R/chat_completion.R:153-156` (transport errors), `R/chat_completion.R:173-176` (HTTP status); unchecked NULL consumed at `R/python_to_r.R:48`, `R/java_to_r.R:54`, `R/refactor.R:51`, `R/add_roxygen.R:36`, `R/write_test.R:42`, `R/nested_to_pipe.R:65`, `R/extract_entities.R:52`, `R/references_to_bibtex.R:46`, `R/r_to_python.R:42`, `R/chat.R:66`.
- **Evidence:**
  ```r
  error = function(e) { message("Error: ", e$message); NULL }
  ...
  } else {
    message("HTTP error ", httr::http_status(response)$status_code, ": ",
      httr::http_status(response)$reason)
  }
  ```
- **What happens:** `httr::http_status()` returns `category/reason/message` and has no `status_code`, so the code is always blank. The provider's JSON error (context length, quota, invalid model, unsupported parameter) is never read, and the function returns the invisible NULL from `message()`. Reproduced with `httr::POST` mocked to return 400 and body `{"error":{"message":"This model maximum context length is 4097 tokens"}}`: the console printed `HTTP error : Bad Request`, `withVisible()` gave `NULL`/`FALSE`, and `chat()` then failed with "Invalid parameter value. Expecting list or chatlog object." (`messages.R:27`), `python_to_r('x = 1')` with "Invalid response format. Expected list object." (raised by `usage.R:15`, because `usage(resp)` at `python_to_r.R:48` is the first consumer; `messages_content.R:16` has the same message). A mocked "Could not resolve host" also returned invisible NULL. No helper checks for NULL, so users never see the real cause (quota, typo in `OPENAI_MODEL`, context overflow).
- **Fix:** On non-2xx, parse the body and abort with a classed condition carrying `httr::status_code(response)` and `error$message`, e.g. `cli::cli_abort(c("OpenAI API request failed ({status})", x = body$error$message), class = c("openair_http_error", paste0("openair_http_", status)))`; let transport errors propagate with the original as parent. Callers can then rely on a non-NULL return. Document the return value as the parsed response list.

Sources: F004, F028, F046

### CORE-2: regenerate() deletes the last message before the request; every failure destroys more history

- **Severity:** high | **Effort:** S
- **Location:** `R/regenerate.R:52-56`
- **Evidence:**
  ```r
  cl@messages <- cl@messages[-nrow(cl@messages), ]
  assign(chatlog_id, cl, envir = OpenAIR_env)
  # regenerate
  resp <- chat_completion(cl, ...)
  ```
- **What happens:** The deletion is committed to `OpenAIR_env` before the API call, and nothing checks that the last row is an assistant message. Reproduced with log `[system, user 'q', assistant 'good answer']` and a failing mocked API: the first `regenerate()` left `[system, user 'q']`, the second `[system]`. A network blip loses the good answer permanently; retries progressively erase the question and then the system prompt. After a failed `chat()` (CORE-3) regenerate deletes the user's own question and answers the previous turn.
- **Fix:** Check `tail(role, 1) == "assistant"` (else stop with a clear message), trim a local copy, call the API, and assign trimmed log + new reply only after a successful response.

Sources: F005

### CORE-3: chat() commits the user turn before the request and never rolls back on failure

- **Severity:** medium | **Effort:** S
- **Location:** `R/chat.R:60-63`
- **Evidence:**
  ```r
  resp <-
    initialize_messages(initial_role = "user", initial_content = message) %>%
      add_to_chatlog(chatlog_id) %>%
      chat_completion(...)
  ```
- **What happens:** The user message is stored as a side effect of building the request. Because `chat_completion()` returns NULL instead of erroring (CORE-1), nothing rolls it back. Reproduced with a mocked 400 twice: the log held `system / user 'hello' / user 'hello again'` and no assistant turn. Each retry adds another user turn, so the next successful request replays every failed prompt as consecutive user messages and the answer is conditioned on a garbled history. Combined with CORE-2, `regenerate()` after a failure removes the question itself.
- **Fix:** Build the request from a local copy and assign user + assistant rows to `OpenAIR_env` only after a successful, validated response.

Sources: F030, F075

### CORE-4: chat() stores the raw response message frame: extra fields are replayed to the API and null content crashes rendering

- **Severity:** medium | **Effort:** M
- **Location:** `R/messages.R:41`, `R/add_to_chatlog.R:39`, `R/chat.R:66-77`
- **Evidence:**
  ```r
  message <- choices$message                              # messages.R:41
  current@messages <- dplyr::bind_rows(current@messages, msgs)   # add_to_chatlog.R:39
  ```
- **What happens:** `messages()` returns every column the provider sent, and `bind_rows` spreads each new column over all rows. Reproduced with a mocked reply carrying `refusal`, `annotations` and `reasoning_content`: the chatlog gained those columns and the next request body was `{"role":"system","content":"...","annotations":{}},{"role":"user","content":"hello","annotations":{}},{"role":"assistant",...,"reasoning_content":"thinking..."}`. DeepSeek documents a 400 when `reasoning_content` is echoed back; whether OpenAI rejects `annotations` on user/system rows was not verified, but the request is outside the documented role/content schema either way. With a function-call reply (`content: null` + `function_call`), `chat("hi")` crashed in `parse_response.R:60` ("missing value where TRUE/FALSE needed") after both rows were stored, `output = "message"` returned NA, and the next body carried `"function_call":{}` on every row. In practice the function-call path needs a provider that returns tool calls unprompted, since MOD-1 blocks `functions` for current models.
- **Fix:** Store only `role` and `content` (plus `tool_calls`/`tool_call_id` once tools are supported): `msgs[, intersect(names(msgs), c("role", "content")), drop = FALSE]` in `add_to_chatlog()`, and select the same columns in `chat_completion()` before serialising. Handle NA content before `parse_response()` (show the call or refusal instead).

Sources: F034, F035, F078

### CORE-5: Documented `logit_bias` and `stream` arguments are accepted but never sent

- **Severity:** medium | **Effort:** M
- **Location:** `R/chat_completion.R:69` (signature), `R/chat_completion.R:115-141` (payload builder)
- **Evidence:** The payload builder handles `max_tokens, n, stop, temperature, top_p, presence_penalty, frequency_penalty, best_of, user` and never references `logit_bias` or `stream`.
- **What happens:** Mocked `chat_completion(df, stream = TRUE, logit_bias = c('50256' = -100), best_of = 2, max_tokens = 5)` sent `{"model":"gpt-3.5-turbo","messages":[...],"max_tokens":5,"best_of":2}`. A user banning a token with `logit_bias` gets unbiased output and no warning. `stream = TRUE` is a harmless no-op (a normal response comes back), but wiring it naively would break because the response is parsed as one JSON document (lines 164-170), not SSE chunks.
- **Fix:** `if (!is.null(logit_bias)) payload$logit_bias <- as.list(logit_bias)` (a named list serialises as a JSON object). For `stream`, deprecate with a warning or `stop()` on TRUE until SSE parsing exists (httr2 `req_perform_connection()`). Add an offline payload test that mocks `httr::POST` and asserts every argument.

Sources: F032, F072

### CORE-6: n > 1 writes every choice into the log as consecutive assistant turns and crashes console rendering

- **Severity:** medium | **Effort:** S
- **Location:** `R/chat.R:77`
- **Evidence:**
  ```r
  resp_parts <-  parse_response(messages$content)
  ```
- **What happens:** `chat(..., n = 2)` passes through `...`, and chat() treats the choices frame as one reply. Reproduced with a mocked 2-choice response: the log became `[system, user, assistant 'A', assistant 'B']` and the console printed `AB`; with fenced code in both choices, `parse_response()` (scalar-only) errored with "the condition has length > 1". `output = "message"` returns a length-n vector, and `regenerate()` then removes only the last of the n rows.
- **Fix:** Either `stop()` when n > 1 in `chat()`/`regenerate()`, or store choice 1 only and return the alternatives separately; loop `parse_response()` over each content.

Sources: F036

### CORE-7: add_to_chatlog() chatlog branch errors without an id, and with an id duplicates the source log over the target

- **Severity:** medium | **Effort:** S
- **Location:** `R/add_to_chatlog.R:46-57` (assign at line 53); docs at line 3 and example lines 24-29.
- **Evidence:**
  ```r
  if (is_chatlog(msgs)){
    current <- get_chatlog(msgs@chatlog_id)
    current@messages <- dplyr::bind_rows(current@messages, msgs@messages)
    assign(chatlog_id, current, envir = OpenAIR_env)
  ```
- **What happens:** `current` is loaded from msgs' own id and msgs' own messages are appended to it, then written under the `chatlog_id` argument. Reproduced: `add_to_chatlog(set_chatlog(chatlog_id = "t2"))` errors with "invalid first argument" (chatlog_id defaults to NULL); `add_to_chatlog(cl_a5, "b5")` stored under `b5` an object whose slot says `a5`, holding two copies of a5's system message, and b5's content was gone. A data.frame with no `chatlog_id` matches neither branch and silently returns NULL. The roxygen says the log lives "in the global environment", which is false. The branch is not used internally (chat/regenerate use the data.frame branch), so the damage is limited to direct callers; no test covers either branch.
- **Fix:** Target id `chatlog_id %||% msgs@chatlog_id`; append only when the target differs from the source (or define the semantics explicitly); keep `current@chatlog_id == target`; stop on a data.frame without an id. Add a test-chatlog.R covering both branches.

Sources: F031, F123

### CORE-8: Auto-generated chatlog ids have 1-second resolution; logs created in the same second overwrite each other

- **Severity:** medium | **Effort:** S
- **Location:** `R/set_chatlog.R:26`
- **Evidence:**
  ```r
  chatlog_id <- paste0(".chatlog_", format(Sys.time(), "%Y%m%d%H%M%S"))
  ```
- **What happens:** Reproduced: two consecutive `set_chatlog()` calls both produced `.chatlog_20261203150858`, and `get_chatlog(a@chatlog_id)@messages` returned the second log's content. `lapply(prompts, function(p) start_chat(initial_content = p))` keeps only the last log per second, and an earlier object's id now points at another conversation.
- **Fix:** Collision-free ids (sub-second timestamp plus counter or random suffix), and refuse or warn when the id exists unless `overwrite = TRUE`.

Sources: F038

### CORE-9: Custom chatlog print method is dead code: registered on a non-exported S4 `print` generic instead of `show`

- **Severity:** low | **Effort:** S
- **Location:** `R/methods.R:4-12`
- **Evidence:**
  ```r
  print.chatlog <- function(x) { cat("Chatlog ID: ", x@chatlog_id, "\n"); print(x@messages) }
  setMethod(f = "print", signature = "chatlog", definition = print.chatlog)
  ```
- **What happens:** `setMethod("print")` creates an S4 generic inside the namespace, but NAMESPACE exports neither it nor an S3 method, and S4 autoprinting uses `show()`. On an installed build both `print(cl)` and autoprint gave the default `An object of class "chatlog" Slot "messages": ...` dump (also visible in the check's Ex.Rout for set_chatlog). Cosmetic only, hence low.
- **Fix:** `setMethod("show", "chatlog", function(object) {...})` with `@exportMethod show`; drop the S3-looking name.

Sources: F037, F157

### CORE-10: get_chatlog() gives a raw base error for unknown ids; clear_chatlog() fabricates an NA row on empty logs

- **Severity:** low | **Effort:** S
- **Location:** `R/get_chatlog.R:24`, `R/clear_chatlog.R:21`
- **Evidence:**
  ```r
  clog <- get(chatlog_id, envir = OpenAIR_env)      # get_chatlog.R
  current@messages <- current@messages[1, ]         # clear_chatlog.R:21
  ```
- **What happens:** `get_chatlog("nope")` -> "object 'nope' not found", and there is no way to list ids (auto ids start with `.`, hidden by `ls()`). `clear_chatlog()` keeps row 1 unconditionally: on a 0-row log (e.g. after CORE-2 emptied it) it produced a single `NA/NA` row, which the next chat() would send; a non-system first row is kept as if it were the system prompt.
- **Fix:** Check `exists(id, envir = OpenAIR_env, inherits = FALSE)` and name the existing ids in the error; add `list_chatlogs()`/`delete_chatlog()`; keep only `role == "system"` rows in `clear_chatlog()`.

Sources: F091

### CORE-11: Numeric parameters are rounded to 4 significant digits on the wire

- **Severity:** low | **Effort:** S
- **Location:** `R/chat_completion.R:150`
- **Evidence:** `body = jsonlite::toJSON(payload, auto_unbox = TRUE)`
- **What happens:** `toJSON` defaults to `digits = 4`. The mocked payload sent `temperature = 0.123456` as `0.1235`; `toJSON(list(top_p = 0.99999), auto_unbox = TRUE)` gives `{"top_p":1}`.
- **Fix:** `jsonlite::toJSON(payload, auto_unbox = TRUE, digits = NA)`.

Sources: F092

### CORE-12: chat_completion() sends `msgs` without validating its structure

- **Severity:** low | **Effort:** S
- **Location:** `R/chat_completion.R:95-98`
- **Evidence:**
  ```r
  payload <- list(model = model, messages = msgs)
  ```
- **What happens:** A bare string, list, or data.frame without role/content (as in add_to_chatlog's own example) is sent as-is: `toJSON(list(model='m', messages='hello'), auto_unbox=TRUE)` -> `{"model":"m","messages":"hello"}`. The resulting 400 surfaces only as `HTTP error : Bad Request` (CORE-1).
- **Fix:** Require a data.frame with `role` and `content` columns and a helpful message; coerce a bare string to `initialize_messages("user", msgs)`.

Sources: F093

### CORE-13: created() needs lubridate (Suggests only) and rejects non-integer timestamps

- **Severity:** low | **Effort:** S
- **Location:** `R/created.R:23-27`
- **Evidence:**
  ```r
  if (!is.integer(datetime)) stop("Invalid response format. created must be an integer.")
  datetime <- lubridate::as_datetime(datetime)
  ```
- **What happens:** jsonlite parses values above `.Machine$integer.max` (after 2038-01-19) and float encodings as double. Reproduced: `created(list(created = 3e9))` stops; `fromJSON('{"created":1700000000.0}')` yields a double, so a provider that encodes `created` as a float is rejected. On installs without lubridate the accessor fails (see PKG-1).
- **Fix:** `if (!is.numeric(datetime)) stop(...); as.POSIXct(datetime, origin = "1970-01-01", tz = "UTC")`.

Sources: F090

### CORE-14: Error messages that mis-describe the check or the valid options

- **Severity:** low | **Effort:** S
- **Location:** `R/usage.R:22-23`, `R/regenerate.R:40-41`, `R/chat.R:43-44`
- **Evidence:**
  ```r
  if (!is.list(u)) stop("Invalid response format. usage must be a character string.")
  ```
- **What happens:** `usage(list(usage = 'a'))` says usage "must be a character string" although the check is `is.list`. `regenerate('z1', output = 'x')` lists the option as `'sponse_object`; chat()'s message lacks the closing quote on `'response_object`.
- **Fix:** Use `match.arg(output)` in `chat()`/`regenerate()`; change the usage() text to "usage must be a list".

Sources: F089

### CORE-15: regenerate() prints the reply through message(), unlike chat(), and returns NULL

- **Severity:** low | **Effort:** S
- **Location:** `R/regenerate.R:70`
- **Evidence:** `return(message(messages$content))`
- **What happens:** With the default output, regenerate() writes the raw Markdown reply (fences included) to stderr. It is not rendered like chat()'s output (`R/chat.R:77-88`), disappears under `suppressMessages()` or `message=FALSE` in R Markdown, and with n > 1 the vector is pasted together without separators. Both functions document the same output modes but behave differently.
- **Fix:** Factor chat()'s console rendering (with the SEC-3 fix) into an internal `render_reply()` and call it from both.

Sources: F142

### CORE-16: `%c%` docs claim a default output; the operator cannot pass chatlog_id or chat_completion options

- **Severity:** nit | **Effort:** S
- **Location:** `R/grapes_c_grapes.R:9-10`, `R/grapes_c_grapes.R:36`
- **Evidence:**
  ```r
  `%c%` <- function(message, output) { chat(message = message, output = output) }
  ```
- **What happens:** A binary operator has no default for its right-hand side, so "Default is message_to_console" is false; `"hi" %c% NULL` errors with "argument is of length zero". The operator is hard-wired to the `.__CURRENTCHAT__` log and default model settings, which the docs do not say.
- **Fix:** Drop the default claim (or treat NULL as `"message_to_console"`) and document that it always uses the current chat.

Sources: F146

### CORE-17: is_chatlog() compares the class name and rejects subclasses

- **Severity:** nit | **Effort:** S
- **Location:** `R/is_chaglog.R:18`
- **Evidence:** `return(class(object)[1] == "chatlog")`
- **What happens:** `setClass('sub', contains = 'chatlog'); is_chatlog(new('sub'))` returned FALSE, so a subclass passed to `chat_completion()` is not unwrapped to its messages.
- **Fix:** `methods::is(object, "chatlog")`. (The misspelled file name is covered in DESIGN-4.)

Sources: F147

## High-level helpers & prompt data

### HELP-1: python_to_r() sends the R-to-Python template, so the model is asked to translate in the wrong direction

- **Severity:** high | **Effort:** S
- **Location:** `R/python_to_r.R:41-47`, `R/python_to_r.R:57`; the unused `python_to_r_prompt` is documented at `R/data.R:77-86`.
- **Evidence:**
  ```r
  n_msgs <- nrow(r_to_python_prompt)
  r_to_python_prompt$content[n_msgs] <- sprintf(fmt = r_to_python_prompt$content[n_msgs], text)
  ...
  resp <- chat_completion(r_to_python_prompt, ...)
  ```
- **What happens:** With `chat_completion` mocked, `python_to_r("x = 5")` sent "Here is character string containing R code: x = 5 Translate this code into well-documented Python code...". The shipped `python_to_r_prompt` ("...Python code: %s Translate this code into well-documented R code") is referenced nowhere in `R/`. The model returns Python, is_r() warns, and for file input the Python text is written to `<name>.R`. Line 57 strips a leading `python` tag, which only makes sense because the output is Python. The function is fully broken but destroys nothing, hence high rather than critical.
- **Fix:** Use `python_to_r_prompt` at lines 41-47; drop the line-57 workaround once TEXT-1 is fixed; add a mocked test asserting the captured prompt says "into well-documented R code" (see TEST-1).

Sources: F006, F022

### HELP-2: Prompt templates shipped as LazyData are not found via `::` and can be shadowed by user objects

- **Severity:** high | **Effort:** M
- **Location:** `DESCRIPTION:10` (`LazyData: true`); template lookups at `R/python_to_r.R:41`, `R/r_to_python.R:35`, `R/add_roxygen.R:29`, `R/java_to_r.R:47`, `R/nested_to_pipe.R:58`, `R/refactor.R:43`, `R/references_to_bibtex.R:39`, `R/write_test.R:35`, `R/extract_entities.R:46`.
- **Evidence:**
  ```r
  n_msgs <- nrow(r_to_python_prompt)   # free variable, resolved via the search path
  ```
- **What happens:** Lazy-loaded datasets live in the attached `package:TheOpenAIR` environment, not the namespace, so package functions find them only when the package is attached, and a global object of the same name wins. Reproduced with an installed build and the package not attached: `TheOpenAIR::python_to_r("x = 1")` -> "object 'r_to_python_prompt' not found", `TheOpenAIR::refactor("y <- 2")` -> "object 'refactor_prompt' not found". After `library(TheOpenAIR)` and a global `refactor_prompt <- data.frame(role = "user", content = "USER GLOBAL OBJECT %s")`, the mocked API received `SENT: USER GLOBAL OBJECT y <- 2`. Any script or package that calls the helpers via `::` fails; a user variable named like a template is sent to the API as the prompt.
- **Fix:** Move the templates to `R/sysdata.rda` built by a new `data-raw/prompts.R` (keep `data/` only if they must stay user-visible, and read the namespace copy through an internal `get_prompt()`). Add a callr test that calls `TheOpenAIR::refactor()` unattached with `chat_completion` mocked.

Sources: F019

### HELP-3: refactor() overwrites the source file and appends the old code uncommented, so the old version stays live

- **Severity:** high | **Effort:** S
- **Location:** `R/refactor.R:32-35`, `R/refactor.R:62-65`, `R/refactor.R:73-76`
- **Evidence:**
  ```r
  text_commented_out <- r_code$text %>% paste0("# ") %>% paste0(collapse = "\n")
  ...
  cat(output, "\n\n # OLD VERSION ---\n\n", text_commented_out, file = filename)
  ```
- **What happens:** `paste0(text, "# ")` appends `# ` to the end of each line instead of commenting it out. The input file is overwritten in place, with no backup and even after the is_r() warning at lines 62-65 fires. Reproduced: original `counter <- 0; counter <- counter + 1`, mocked reply `counter <- 100`; the file became `counter <- 100 ... counter <- 0# \ncounter <- counter + 1# ` and `sys.source()` gave `counter = 1`, not 100. With a ```` ```r ```` fence the file also starts with a stray `r` line (TEXT-1) and fails to source with "object 'r' not found". In a package, `refactor("R/utils.R")` defines every function twice and the old definitions win at load time. The original code survives in the file, so this is high rather than critical.
- **Fix:** `paste0("# ", r_code$text)`; write to a sibling `<name>-refactored.R` or require `overwrite = TRUE` after `file.copy(filename, paste0(filename, ".bak"))`; refuse to write output that fails to parse; end the file with a newline.

Sources: F007, F026

### HELP-4: write_code() truncates an existing file before anything else; outside RStudio it then errors, leaving the file empty

- **Severity:** high | **Effort:** S
- **Location:** `R/write_code.R:47-48`, `R/write_code.R:103-109`
- **Evidence:**
  ```r
  file.create(filename)
  rstudioapi::navigateToFile(filename)
  ```
- **What happens:** `file.create()` truncates an existing file unconditionally, before the user is prompted and before any API call. Reproduced: `writeLines('important <- 42', f); write_code(f)` -> "RStudio not running", and `file.size(f)` was 0. Inside RStudio the same loss happens if the API call fails or the reply has no code block (lines 103-109 then write nothing). The function is meant for new files, so the loss needs an existing path, but then it is certain outside RStudio.
- **Fix:** Stop if `file.exists(filename)` unless `overwrite = TRUE`; create the file only right before writing a successful response, via a temp file and `file.rename()`; guard rstudioapi calls (HELP-7).

Sources: F008, F027

### HELP-5: write_test() writes the raw reply including its code fences, so the generated test file does not parse

- **Severity:** high | **Effort:** S
- **Location:** `R/write_test.R:47-49`, `R/write_test.R:58-61`
- **Evidence:**
  ```r
  output <- resp %>% messages_content()
  ...
  writeLines(output, filename)
  ```
- **What happens:** write_test is the only code helper that skips `clean_output()`, and it never checks the result with is_r(); `write_test_prompt` does not ask the model to avoid fences. A mocked fenced reply produced `foo-test.R` = ```` ```r ````, `test_that(...)`, ```` ``` ````, and `parse()` failed with "attempt to use zero-length variable name". Chat models fence code by default, so the output is normally not valid R.
- **Fix:** Pipe through `clean_output()` (after TEXT-1), check `is_r()` and warn like the other helpers.

Sources: F011

### HELP-6: extract_entities(batch_size =) sends batch 1 with every request; later batches are never processed

- **Severity:** high | **Effort:** S
- **Location:** `R/extract_entities.R:37-38`, `R/extract_entities.R:46-47`
- **Evidence:**
  ```r
  lapply(text, FUN = function(tbatch) {
    ...
    extract_entities_prompt$content[2] <- sprintf(fmt =
      extract_entities_prompt$content[2], entity_types, text)
  ```
- **What happens:** The closure ignores `tbatch` and formats the outer list `text`; sprintf vectorises over it and the length-1 assignment keeps only the first prompt. Reproduced on a 4-line file with `batch_size = 2`: two API calls, both prompts contained "Line one mentions Zurichline two mentions Geneva", two "number of items to replace" warnings, and duplicate rows in the result. Line 38 joins lines with `collapse = ""`, fusing words across lines ("Zurichline"). `extract_entities("book.txt", batch_size = 100)` pays for every batch and returns entities from the first 100 lines, repeated. Literal text with `batch_size` errors before any call (TEXT-5).
- **Fix:** Use `tbatch` in the sprintf, collapse with `"\n"`, route literal strings through `read_text()` before batching, and add a mocked test that each captured prompt contains its own batch.

Sources: F012

### HELP-7: write_code()/edit_code() hard-require RStudio, which the docs never mention

- **Severity:** medium | **Effort:** S
- **Location:** `R/edit_code.R:49`, `R/edit_code.R:116`, `R/write_code.R:48`, `R/write_code.R:113`; readline loops at `R/write_code.R:57-63`, `R/edit_code.R:58-64`.
- **Evidence:**
  ```r
  rstudioapi::navigateToFile(filename)
  ...
  while (TRUE) {
    input_line <- readline("Instruction:")
    if (tolower(input_line) == "go!") break
  ```
- **What happens:** Both exported functions error immediately with "RStudio not running" in terminal R, Positron, VS Code, ESS or Jupyter (reproduced); for write_code this happens after the file was truncated (HELP-4). Under Rscript `readline()` returns `""` at once, so with navigateToFile mocked the `while (TRUE)` loop printed "Instruction:" forever until killed. Neither the roxygen text nor the man pages mention RStudio; the only references are the `rstudioapi` calls themselves.
- **Fix:** `if (rstudioapi::isAvailable()) rstudioapi::navigateToFile(filename) else if (interactive()) utils::file.edit(filename)`; abort early when `!interactive()`, or accept an `instructions =` argument so the functions can be scripted and tested.

Sources: F013, F131

### HELP-8: File-writing helpers overwrite existing files without a check and write output that already failed validation

- **Severity:** medium | **Effort:** M
- **Location:** `R/python_to_r.R:89-90`, `R/java_to_r.R:80-81`, `R/r_to_python.R:67-68`, `R/nested_to_pipe.R:87-89`, `R/references_to_bibtex.R:62-63`, `R/write_test.R:58-61`; in-place rewrites at `R/add_roxygen.R:52-55`, `R/refactor.R:73`.
- **Evidence:**
  ```r
  output_file <- replace_file_extension(filename, new_extension = ".R")
  writeLines(output, output_file)
  ```
- **What happens:** No `file.exists()` check, no `overwrite` argument, no backup. `python_to_r("analysis.py")` replaces a hand-maintained `analysis.R`; `references_to_bibtex("paper.txt")` replaces `paper.bib`. Files are written even after the helper has warned that the output is invalid (`python_to_r.R:60-64` only warns). Extensionless inputs are overwritten in place (reproduced: `references_to_bibtex("/.../refs")` returned the same path and `refs` now held the BibTeX; root cause in TEXT-2). `read_text()` accepts URLs, but writing to the derived URL path fails with "cannot open the connection" after the paid call (reasoned from `read_text` + `writeLines`, not executed).
- **Fix:** Give every file-writing helper `output_file = NULL, overwrite = FALSE`; abort when the target exists or equals the input; use the working directory for URL inputs; refuse to write output that fails `is_r()`/`is_python()` unless `force = TRUE`.

Sources: F047, F074

### HELP-9: finish_reason is never checked: truncated or filtered replies are written to disk as finished results

- **Severity:** medium | **Effort:** S
- **Location:** `R/references_to_bibtex.R:51-63` (and every helper and `chat()`); `grep -rn finish_reason R/` finds nothing.
- **Evidence:**
  ```r
  output <- resp %>% messages_content() %>% clean_output()
  ...
  writeLines(output, output_file)
  ```
- **What happens:** A reply cut off by `max_tokens` ("length") or blocked ("content_filter") is handled as complete. Reproduced: mocked content ```` "```\n@article{a,\n  title={Foo},\n  author={Bar, B" ```` with `finish_reason = "length"` made `references_to_bibtex(f)` write a `refs.bib` holding the unterminated entry and the opening fence, with no warning. With content NA and `finish_reason = "content_filter"`, `nested_to_pipe(...)` failed in clean_output's `if()` with "missing value where TRUE/FALSE needed" after the token count was printed. references_to_bibtex, extract_entities and add_roxygen have no syntax validation at all.
- **Fix:** In one shared response-extraction helper (DESIGN-1), warn or raise a classed error on `length` and `content_filter`, error clearly on null content or refusal, and do not write files in those cases.

Sources: F080

### HELP-10: write_code()/edit_code() share one default session across all files, so earlier files are re-sent with every later edit

- **Severity:** medium | **Effort:** S
- **Location:** `R/edit_code.R:25`, `R/write_code.R:32`, `R/edit_code.R:52-53`, `R/edit_code.R:74-77`
- **Evidence:**
  ```r
  edit_code <- function(filename, chatlog_id = ".__CURRENTCODEFILE__", ...)
  ```
- **What happens:** The default id is a constant, and nothing resets or deletes logs (there is no `rm()`/`ls()` on `OpenAIR_env`; `clear_chatlog()` keeps row 1). Each call appends a user turn with the full current file. Reproduced with mocks: after `edit_code(a.R)` then `edit_code(b.R)`, the second request had roles `system, user, user` and contained a.R's marker `SECRET_FROM_FILE_A`. Ten edits in a session send ten scripts, cost grows each call, the context can overflow (then CORE-1), and code from other files leaks into the answer.
- **Fix:** Derive the default id from `normalizePath(filename)` or start a fresh log per call unless the caller passes one; add `delete_chatlog()`/`list_chatlogs()` (CORE-10).

Sources: F081

### HELP-11: edit_code()'s unfenced-reply fallback can write a mangled subset of lines over the user's file

- **Severity:** medium | **Effort:** S
- **Location:** `R/edit_code.R:102-118`
- **Evidence:**
  ```r
  if (nchar(code) == 0) { code <- extract_r_code(text) }
  if (nchar(code) == 0 && !is_r(text)) { ... } else {
    if (is_r(text)) writeLines(text, filename) else writeLines(code, filename)
  ```
- **What happens:** When the model answers without a fence, edit_code keeps only the lines `extract_r_code()`'s heuristic accepts (TEXT-7), which drops `}` and lines starting with a lowercase `s` (`set.seed`, `summary`, `sapply`). Reproduced with readline and navigateToFile mocked: a reply whose fallback extracted one line overwrote a 3-line file with `result <- sapply(1:3, function(i) {`; a prose-only reply errored with "missing value where TRUE/FALSE needed"; a 2+ line extraction errored at line 107 ("length = 2" in coercion) on R 4.3.3 and wrote nothing. It is a fallback path, reached only when the model ignores the one-code-block instruction.
- **Fix:** Drop the `extract_r_code()` fallback; write only when a fenced block exists or `is_r(text)` passes on the full text; back up before overwriting; use length-safe checks.

Sources: F040

### HELP-12: write_test() names and places the file where testthat never finds it, and inside R/ where it becomes package code

- **Severity:** medium | **Effort:** S
- **Location:** `R/write_test.R:58-61`
- **Evidence:**
  ```r
  filename <- paste0(replace_file_extension(filename, new_extension = ""), "-test.R")
  writeLines(output, filename)
  file.edit(filename)
  ```
- **What happens:** testthat discovers only `^test.*\.[rR]$` in `tests/testthat` (`testthat:::find_test_scripts`), so `write_test("R/foo.R")` produces `R/foo-test.R`, which never runs as a test and is collated as package code (loading then errors on `test_that` unless testthat is attached). Existing files are overwritten silently, and `file.edit()` is called unconditionally, which opens `$EDITOR` or blocks in non-interactive sessions.
- **Fix:** Write `tests/testthat/test-<name>.R` when a DESCRIPTION is found, otherwise `test-<name>.R` next to the input; refuse to overwrite without `overwrite = TRUE`; call `file.edit()` only if `interactive()`.

Sources: F041

### HELP-13: extract_entities() parses the raw reply with read_csv: fenced replies give garbage, one-line replies are read as a file path or URL

- **Severity:** medium | **Effort:** S
- **Location:** `R/extract_entities.R:57-58`
- **Evidence:**
  ```r
  msg_resp <- messages(resp)
  entities <- readr::read_csv(msg_resp$content)
  ```
- **What happens:** No `clean_output()`, no `I()`, no column check. Reproduced: a ```` ```csv ```` fenced reply gave a 1-column tibble named ```` ```csv ```` with 3 rows; a single-line reply `"Bern","locations","Swiss capital"` errored as a non-existent path; `readr::read_csv(<local csv path>)` returns that file's contents. A prompt-injected source (inputs often come from URLs via read_text) could make the model answer with a path and have a local file read into the result; that exfiltration route is plausible but was not demonstrated end to end (`~/.Renviron` is not CSV-shaped). With batches, `bind_rows` silently mixes shapes.
- **Fix:** `readr::read_csv(I(clean_output(content)), col_types = "ccc", show_col_types = FALSE)`, validate the three expected columns and warn on mismatch; better, request JSON via `response_format` (MOD-4).

Sources: F042, F133

### HELP-14: write_code()/edit_code() never store the assistant reply, so the session history has only user turns

- **Severity:** medium | **Effort:** S
- **Location:** `R/write_code.R:85`, `R/edit_code.R:85`
- **Evidence:** `add_to_chatlog(messages)` with no `chatlog_id`, so the data.frame branch is skipped and the call returns NULL.
- **What happens:** After a mocked `write_code` plus two `edit_code` calls with `chatlog_id = 'cl_test'`, stored roles were `system, user, user, user` and no request contained an assistant turn. edit_code re-sends the current file each time (`edit_code.R:52-53`), so the model still sees the code; what is lost is the conversational context ("same function but vectorised").
- **Fix:** `add_to_chatlog(messages[, c("role", "content")], chatlog_id)` in both files (selecting columns also avoids CORE-4).

Sources: F043

### HELP-15: Converters validate their input only after the paid API call; an empty input file crashes afterwards

- **Severity:** medium | **Effort:** S
- **Location:** `R/r_to_python.R:62`, `R/java_to_r.R:74-75`, `R/references_to_bibtex.R:57-58`, `R/python_to_r.R:66-79`
- **Evidence:**
  ```r
  filename <- unique(r$file)
  if (filename == "character string") {      # character(0) for an empty file
  ```
- **What happens:** `read_text()` returns a 0-row tibble for an empty file, so `unique(r$file)` is `character(0)`. Reproduced: `r_to_python("empty.R")` and `references_to_bibtex("refs.txt")` on empty files each made one (mocked) API call and then errored "argument is of length zero". `python_to_r("")` made one call and then returned `""`; its `=` heuristic warns on valid Python (`python_to_r("print('hi')")` -> "does not appear to be valid Python code"), also after the call. `r_to_python(c("x <- 1", "y <- 2"))` errors in read_text with "length = 2" before any call. r_to_python, java_to_r and references_to_bibtex do no input validation at all.
- **Fix:** Determine the input kind and stop on empty input before `chat_completion()`; collapse character vectors with `paste(collapse = "\n")`; drop the `=` heuristic or replace it with an ast-based parse.

Sources: F045, F094

### HELP-16: add_roxygen() prepends all docs above the first function, duplicates existing docs, and reports success when nothing was extracted

- **Severity:** medium | **Effort:** M
- **Location:** `R/add_roxygen.R:44-56`
- **Evidence:**
  ```r
  rfunc <- readLines(filename)
  rfunc_documented <- c(output, rfunc)
  ...
  cli::cli_alert_success(paste0("Added documentation to ", filename))
  ```
- **What happens:** Reproduced: on an already-documented file the result was `#' Add one`, `#' @param x a number`, `#' @export`, `#' Old doc`, `#' @export`, `foo <- ...` (two @export blocks on one object). With an indented `  #' Add one` reply, `extract_roxygen2()` returned `""`, the file got a blank first line, and the success message still printed. For a file with three functions all docs land in one block above the first. `cat()` writes no trailing newline (`readLines` then warns "incomplete final line").
- **Fix:** Insert each block above its matching definition (via `getParseData`), skip functions that already have `#'` lines, stop or warn when extraction is empty, and write with `writeLines`.

Sources: F048

### HELP-17: Helpers abort after the paid call when the response has no usage block, only to print a token count

- **Severity:** low | **Effort:** S
- **Location:** `R/java_to_r.R:54` (same line in 9 helpers), `R/usage.R:22-23`
- **Evidence:** `total_tokens_used <- usage(resp)$total_tokens`
- **What happens:** `usage` is optional for OpenAI-compatible servers, which the package supports through `OPENAI_BASE_URL`. A mocked response without `usage` made `java_to_r("int x = 1;")` fail with "usage must be a character string." after the model had answered, discarding the reply.
- **Fix:** Read `resp$usage$total_tokens` defensively in the shared helper and print the count only when present.

Sources: F139

### HELP-18: Only nested_to_pipe() has an input-size guard, and it counts regex words rather than model tokens

- **Severity:** low | **Effort:** S
- **Location:** `R/nested_to_pipe.R:52-55`, `R/count_tokens.R:56`
- **Evidence:**
  ```r
  n_tokens <- count_tokens(text)
  if (n_tokens_limit < n_tokens) { stop("Text input contains too many tokens!") }
  ```
- **What happens:** All other helpers send whole files of any size. The one guard counts whitespace/punctuation splits: `count_tokens("very_long_snake_case_identifier_name <- another_long_name")` returns 4, far fewer than BPE tokens, so it neither protects the bill nor predicts context overflow (which then surfaces as CORE-1). The 2,000-reference overflow scenario is plausible, not reproduced.
- **Fix:** One pre-flight size check in the shared helper, stated as an approximation (e.g. `nchar/4`), optionally exact via the existing `num_tokens()` (tiktoken; PKG-6); offer batching or refuse with a clear message.

Sources: F140

### HELP-19: R/data.R documents refactor_prompt under the wrong name; write_test_prompt is a data.table; the %s contract is undocumented

- **Severity:** low | **Effort:** S
- **Location:** `R/data.R:116-121`, `R/data.R:57-59`, `data/write_test_prompt.rda`
- **Evidence:**
  ```r
  #' @format ## `nested_to_pipe_prompt`
  ...
  "refactor_prompt"
  ```
- **What happens:** `?refactor_prompt` shows the heading `nested_to_pipe_prompt`. `write_test_prompt` loads as `data.table data.frame` while the other 8 templates are plain data.frames (`$<-` worked fine in a mocked write_test, so no functional impact). The Rd pages never mention the role/content columns or that the last row holds one `%s` (two for extract_entities_prompt). CLAUDE.md does explain the contract, and a template without `%s` makes sprintf warn rather than drop the input silently.
- **Fix:** Fix the heading, re-save `write_test_prompt` as a data.frame, document the columns and `%s` contract with `\describe{}`, and build all templates from a `data-raw/` script with a test on the `%s` count.

Sources: F112, F150

### HELP-20: nested_to_pipe_prompt few-shot turn contains the HTML-escaped pipe `%&gt;%`

- **Severity:** nit | **Effort:** S
- **Location:** `data/nested_to_pipe_prompt.rda` (row 3)
- **Evidence:** `"... uses the pipe operator (%&gt;%). The tidyverse emphasizes ..."`
- **What happens:** The assistant example was pasted from HTML and shows the model a non-existent operator. It is not passed through sprintf, so formatting is unaffected; whether the model echoes it is speculative.
- **Fix:** Replace with `%>%` and re-save (ideally from a `data-raw/` script).

Sources: F149

### HELP-21: Stale comments and doc claims in helpers

- **Severity:** nit | **Effort:** S
- **Location:** `R/java_to_r.R:4`, `R/nested_to_pipe.R:81`, `R/r_to_python.R:61`, `R/refactor.R:18-22`
- **Evidence:** `"It uses GPT-4 powered chat to perform the code conversion."`; `# Return the processed r as BibTeX entries`
- **What happens:** The default model is `OPENAI_MODEL` or gpt-3.5-turbo, not GPT-4; two converters carry a BibTeX comment copied from references_to_bibtex; the refactor example calls `refactor(file = ...)` twice claiming one returns the output and one writes the file, a mode that does not exist.
- **Fix:** Correct the comments and examples.

Sources: F151

### HELP-22: df_to_csv() round-trips through a temp file that leaks on error

- **Severity:** nit | **Effort:** S
- **Location:** `R/df_to_csv.R:35-39`
- **Evidence:**
  ```r
  output <- tempfile(fileext = ".csv")
  utils::write.csv(df, file = output, row.names = FALSE)
  ```
- **What happens:** `df_to_csv(tibble(x = list(1)))` errored "unimplemented type 'list' in 'EncodeElement'" and left a `file*.csv` in `tempdir()`. `requireNamespace("utils")` is a no-op, and nothing in `R/` calls the function.
- **Fix:** `paste(utils::capture.output(utils::write.csv(df, stdout(), row.names = FALSE)), collapse = "\n")`, or `on.exit(unlink(output))`.

Sources: F152

## Text & parsing utilities

### TEXT-1: clean_output() keeps the fence language tag and deletes every {word} brace group, corrupting converted code and BibTeX

- **Severity:** high | **Effort:** S
- **Location:** `R/clean_output.R:33-35`; per-helper workarounds at `R/java_to_r.R:64`, `R/python_to_r.R:57`, `R/r_to_python.R:52`; callers python_to_r, r_to_python, java_to_r, refactor, nested_to_pipe, references_to_bibtex. Tests: `tests/testthat/test-clean_output.R:1-24` cover only untagged fences.
- **Evidence:**
  ```r
  cleaned_content <- gsub("^[a-zA-Z]*(```)", "", content)
  cleaned_content <- gsub("(```)", "", cleaned_content)
  cleaned_content <- gsub("\\{[a-zA-Z]*\\}", "", cleaned_content)
  ```
- **What happens:** Line 33 is anchored before the backticks and matches the empty prefix, so the tag after the opening fence survives: `clean_output("```r\nx <- 1\n```")` -> `"r\nx <- 1\n"`. Line 35 deletes any brace group of letters: R bodies (`{x}`, `{}`, `{NULL}`), glue strings, empty JSON objects (`"```json\n{\"a\": {}}\n```"` -> `"json\n{\"a\": }\n"`) and single-word BibTeX values. Reproduced end to end with mocks: python_to_r returned `"r\nx <- c(1, 2)\nf <- function(y) \n"` and warned the code may be invalid; references_to_bibtex wrote `bibtex\n@article{smith2020,\n title = ,`; `journal={Econometrica}`/`publisher={Springer}` became `journal=,`/`publisher=,`; java_to_r returned `"r\nx <- 5\n"` with the invalid-R warning; a refactored file failed `sys.source` with "object 'r' not found"; `nested_to_pipe("script.R")` writes a `-pipe.R` file that starts with `r`. The helpers patch the tag ad hoc and inconsistently: java_to_r strips `java` from R output, python_to_r strips `python` (wrong tag for R output; correct only in r_to_python), refactor, nested_to_pipe and references_to_bibtex strip nothing. Multi-word values such as `{Journal of Finance}` and numbers survive, which is why this is high rather than critical.
- **Fix:** Extract the fence body with one regex that consumes the optional info string and drop the brace gsub, e.g. `regmatches(text, regexec("(?s)```[ \t]*(\\{[^}\\n]*\\}|[A-Za-z0-9_+.#-]*)[^\\n]*\\r?\\n(.*?)```", text, perl = TRUE))[[1]][3]`; strip an Rmd `{r ...}` header only directly after the opening fence. Delete the per-helper `gsub("^python")`/`gsub("^[Jj]ava")` lines. Add tests for ```` ```r ````, ```` ```{r} ````, ```` ```json ```` with `{}`, and BibTeX braces.

Sources: F009, F010, F015, F024

### TEXT-2: replace_file_extension() returns the input path when there is no extension and cuts at dots in parent directories

- **Severity:** high | **Effort:** S
- **Location:** `R/replace_file_extension.R:32`; callers `R/python_to_r.R:89`, `R/java_to_r.R:80`, `R/r_to_python.R:67`, `R/references_to_bibtex.R:62`, `R/nested_to_pipe.R:87`, `R/write_test.R:58`.
- **Evidence:**
  ```r
  new_filename <- sub("\\.[^.]+$", new_extension, filename)
  ```
- **What happens:** `[^.]+$` can match across `/`, and with no dot nothing is replaced. Reproduced: `"noext"` -> `"noext"`; `"dir.v2/noext"` -> `"dir.bib"`; `"/home/u/.config/x"` -> `"/home/u/.R"`; `".Rprofile"` -> `".bak"`; `"a.b/"` -> `"a.R"`. Mocked `references_to_bibtex()` on an extensionless file returned the same path and the user's references were replaced by model output; mocked `python_to_r("<dir>/convert_me")` overwrote the Python source; `python_to_r("/.../proj.v2/convert_me")` wrote `/.../proj.R` outside the directory. Both failures need an extensionless file name (a dotted directory with `foo.py` is fine). nested_to_pipe and write_test paste a suffix afterwards, so they get the misplacement but cannot overwrite the input. No test covers the function.
- **Fix:** Work on the basename: `file.path(dirname(f), paste0(tools::file_path_sans_ext(basename(f)), new_extension))`, treat leading-dot files as extensionless, and have callers stop when the output path normalises to the input. Add tests for `a/b.py`, `a.b/c`, `a.tar.gz`, `.hidden`, `noext`.

Sources: F016, F068, F073

### TEXT-3: clean_output() returns a character vector when a reply has several fenced blocks; is_r() then errors after the paid call

- **Severity:** medium | **Effort:** S
- **Location:** `R/clean_output.R:30`; crash at `R/is_r.R:25` via `R/python_to_r.R:60`, `R/java_to_r.R:67`, `R/refactor.R:62`, `R/nested_to_pipe.R:76`.
- **Evidence:**
  ```r
  content <- regmatches(text, matches)[[1]]   # all matches
  ```
- **What happens:** `clean_output("Here:\n```r\nx <- 1\n```\nand\n```r\ny <- 2\n```")` -> `chr [1:2] "r\nx <- 1\n" "r\ny <- 2\n"`, although `@return` promises "A character string". Mocked python_to_r and java_to_r with such a reply (common when the model adds a usage example) failed with "'length = 2' in coercion to 'logical(1)'" in is_r(), after tokens were spent. r_to_python and references_to_bibtex return the vector to the user. `clean_output(c("```a```", "```b```"))` silently processes only the first element.
- **Fix:** Return `paste(blocks, collapse = "\n\n")` (or the first block, documented), validate `length(text) == 1`, and make is_r() vector-safe.

Sources: F044, F052

### TEXT-4: contains_r_func(): the regex rejects common definitions and the parse check is dead code

- **Severity:** medium | **Effort:** S
- **Location:** `R/contains_r_func.R:41` (pattern), `R/contains_r_func.R:55` (two-line window), `R/contains_r_func.R:60-65` (handler); guards at `R/add_roxygen.R:24`, `R/write_test.R:30`.
- **Evidence:**
  ```r
  pattern <- "^\\s*\\w+\\s*<-\\s*function\\s*\\("
  ...
  tryCatch({ parse(file = temp_file) }, error = function(e) {
    error_occurred <- TRUE          # assigns in the handler's own frame
  })
  ```
- **What happens:** `\w` excludes `.`, and only `<-` is allowed, so valid definitions fail: `contains_r_func("print.foo <- function(x) {...}")`, `"my.fun <- function(x) x"`, `"f = function(x) x"`, `` "`my fun` <- function(x) x" `` and `"f <- \\(x) x + 1"` are all FALSE; mocked `add_roxygen("read.data <- function(path) read.csv(path)")` and `write_test("print.foo <- function(x, ...) {...}")` stop with "does not contain a valid R function". Conversely the error flag never leaves the handler, so any regex hit returns TRUE: `contains_r_func("f <- function(x {")`, `"f <- function( ))) {{"` and `"my_f <- function(x"` are TRUE, and add_roxygen/write_test send broken code to the paid API (add_roxygen then rewrites the file). Fixing only the scoping would expose the next bug: `lines[i:(i + 1)]` parses a two-line window, so multi-line functions would fail, and a match on the last line includes an NA line. No test covers the function.
- **Fix:** Parse the whole input once and inspect expressions: `exprs <- tryCatch(parse(text = lines, keep.source = FALSE), error = function(e) NULL); any(vapply(exprs, function(e) is.call(e) && as.character(e[[1]]) %in% c("<-", "=", "<<-") && is.call(e[[3]]) && identical(e[[3]][[1]], as.name("function")), logical(1)))`. Add tests for valid, broken, dotted, `=` and lambda definitions.

Sources: F049, F050, F051, F069, F132

### TEXT-5: read_text_batches() errors on single-line literal text, and its batch_index/line columns are wrong

- **Severity:** medium | **Effort:** S
- **Location:** `R/read_text_batches.R:22-45`; caller `R/extract_entities.R:37`.
- **Evidence:**
  ```r
  all_batches <- readr::read_lines_chunked(text,
    callback = readr::ListCallback$new(text_batch), chunk_size = batch_size)
  ...
  line = seq_along(lines), batch_index = index)
  ```
- **What happens:** The `@param` says `text` may be the text itself, but readr treats a string as data only if it contains a newline or is wrapped in `I()`. Reproduced: `read_text_batches("Hello world")` and `read_text_batches("")` -> "does not exist in current working directory", and mocked `extract_entities("Barack Obama visited Paris", batch_size = 10)` fails the same way before any API call. On a 5-line file with `batch_size = 2`, `batch_index` is `1,1 | 3,3 | 5` (readr passes the starting line, not a batch counter) and `line` restarts at 1 in each batch, so results cannot be mapped back to lines. The `@return` claims "a numeric value indicating the total number of tokens"; it returns a list of data.frames. The `\dontrun` example uses `package = "OpenAIR"`.
- **Fix:** Decide the input type once (as read_text does) and pass `I(text)` for literals; `batch_index = (index - 1) %/% batch_size + 1`, `line = index + seq_along(lines) - 1`; fix `@return` and the package name.

Sources: F018

### TEXT-6: extract_roxygen2() keeps only the first element of a vector; its own documented example returns 1 of 3 lines

- **Severity:** medium | **Effort:** S
- **Location:** `R/extract_roxygen2.R:26`; tests `tests/testthat/test-extract_roxygen2.R:5-20`, `:32-42`.
- **Evidence:**
  ```r
  func_def <- strsplit(func_def, split = "\\n")[[1]]
  ```
- **What happens:** The `@param` describes "a character vector containing the lines of a function definition", but `[[1]]` drops every element after the first. Reproduced: the documented vector example returns only `"#' Extracts object from a response list"`; `extract_roxygen2(c("add <- function(x, y) {", "#' doc line", "}"))` -> `""`; indented `  #'` lines are dropped; CRLF input keeps a trailing `\r`. The first test collapses its input with `paste0` and the "no documentation" test passes vacuously because element 1 has no roxygen, so neither exercises the vector path. add_roxygen passes a single string, so it is affected only by the indented and CRLF cases.
- **Fix:** `lines <- unlist(strsplit(func_def, "\\r?\\n")); paste(grep("^\\s*#'", lines, value = TRUE), collapse = "\n")`; add a vector-input test using the man-page example.

Sources: F053, F128

### TEXT-7: extract_r_code() keeps prose lines containing '(' or '=' and drops continuation lines of real code

- **Severity:** medium | **Effort:** M
- **Location:** `R/extract_r_code.R:33`; used as a fallback at `R/edit_code.R:103` (HELP-11).
- **Evidence:**
  ```r
  r_code_pattern <- "^\\s*[^#\\s].*(<-|=|\\().*$"
  ```
- **What happens:** Reproduced: `"Here is the code (see below):\nx <- 1\nThe result = 2 in theory."` keeps all three lines; `"f <- function(x) {\n  x + 1\n}"` -> only `"f <- function(x) {"`; a piped chain loses `"  head"`; a vector input returns only its first element. Because of the bracket expression `[^#\\s]` (inside brackets `\\s` is a literal `s`), lines starting with a lowercase `s` are dropped. CRLF input leaves `\r` on every line, and the `@examples` string has a typo (`x <- 5\` then `ny = 10`).
- **Fix:** Return the longest run of consecutive lines that `parse()` accepts (or `character(0)` and let the caller report "no code block"); split on `"\\r?\\n"`; fix the example.

Sources: F054

### TEXT-8: read_text(): a one-word literal that names a file is silently read as that file, a directory name errors, and a mistyped path is sent as text

- **Severity:** medium | **Effort:** S
- **Location:** `R/read_text.R:24`; same test at `R/contains_r_func.R:34`, `R/contains_roxygen.R:16`, `R/count_tokens.R:38`.
- **Evidence:**
  ```r
  if(text == "" || (!file.exists(text) & !R.utils::isUrl(text))) {
  ```
- **What happens:** `file.exists()` is TRUE for directories. Reproduced from the package root: `read_text("R")` and `count_tokens("R")` -> "cannot open the connection"; `read_text("DESCRIPTION")` returns the 44-line file; `read_text("non_existent_file.txt")` returns a 1-row tibble whose text is the path and file is "character string". So `python_to_r("scrpit.py")` converts the string `scrpit.py` and bills for it, and `refactor("tests")` errors. `test-read_text.R:30-36` has no expectation (TEST-11).
- **Fix:** Use `utils::file_test("-f", text)`; warn when a single-token input looks like a path (extension or `/`) but does not exist; consider an explicit `is_file =` argument.

Sources: F055

### TEXT-9: Vectors of length > 1 and NA crash the text utilities or are silently truncated to the first element

- **Severity:** medium | **Effort:** S
- **Location:** `R/is_json.R:27`, `R/is_xml.R:27`, `R/is_r.R:25`, `R/read_text.R:24`, `R/count_tokens.R:38`, `R/contains_r_func.R:37`, `R/contains_roxygen.R:19`, `R/split_text.R:25`
- **Evidence:**
  ```r
  if (nchar(input_string) == 0) {      # is_json.R:27
  ```
- **What happens:** No entry point checks `length(x) == 1` or `!is.na(x)`. Reproduced: `is_json(c('{"a":1}','{"b":2}'))` and `is_xml(...)` -> "the condition has length > 1"; `is_r`, `read_text`, `count_tokens` on vectors -> "'length = 2' in coercion to 'logical(1)'"; `read_text(character(0))` and NA input to `is_json`, `is_xml`, `is_r`, `parse_response` -> "missing value where TRUE/FALSE needed"; `split_text(c("a b c","d e f"), 2)` uses only the first element. `messages_content()` returns a vector when n > 1 (`messages_content.R:26`), so `chat_completion(..., n = 2) %>% messages_content() %>% clean_output() %>% is_r()` aborts.
- **Fix:** One internal `check_string(x, arg)` guard called by every entry point; the `is_*` predicates return FALSE for anything that is not a single non-NA string.

Sources: F056

### TEXT-10: is_json()/is_xml() treat file paths and URLs as content, and is_xml's documented example result is wrong

- **Severity:** low | **Effort:** S
- **Location:** `R/is_json.R:33`, `R/is_xml.R:33`, `R/is_xml.R:14-15`
- **Evidence:**
  ```r
  jsonlite::fromJSON(input_string, simplifyVector = FALSE)   # is_json.R:33
  xml2::read_xml(input_string)                               # is_xml.R:33
  ```
- **What happens:** Both parsers accept a path or URL. Reproduced: with the files present, `is_json("f.json")` and `is_xml("f.xml")` return TRUE for the file name. The URL/network behaviour follows from the jsonlite/xml2 docs but was not run (offline review). The documented `is_xml('<root><element>value</element></root>')  # FALSE` actually returns TRUE (correctly). No internal caller uses either function, so impact is limited to direct users.
- **Fix:** `jsonlite::validate(input_string)`; `xml2::read_xml(charToRaw(enc2utf8(input_string)))`; fix the example comment.

Sources: F100

### TEXT-11: split_text() returns a list (doc says character vector) and emits empty chunks for leading/trailing whitespace

- **Severity:** low | **Effort:** S
- **Location:** `R/split_text.R:9`, `R/split_text.R:25`, `R/split_text.R:34`
- **Evidence:**
  ```r
  tokens <- stringr::str_split(text, "\\s+")[[1]]
  chunks <- vector("list", num_chunks)
  ```
- **What happens:** Reproduced: `class(split_text("a b c d", 2))` is `"list"`; `split_text("  leading and trailing  ", 2)` -> `list(" leading", "and trailing", "")`; a length-2 `N` errors with "'length = 2' in coercion". Text ending in a newline always gets a bogus empty last chunk. Nothing in `R/` calls split_text, hence low.
- **Fix:** Trim and drop empty tokens before chunking, return `unlist(chunks)`, validate `length(N) == 1`.

Sources: F101

### TEXT-12: count_tokens() counts a URL's error page, has no timeout, and counts NA as one token

- **Severity:** low | **Effort:** S
- **Location:** `R/count_tokens.R:42-44`, `R/count_tokens.R:63-64`
- **Evidence:**
  ```r
  response <- GET(text)
  text_string <- content(response, "text")
  ```
- **What happens:** `count_tokens(NA_character_)` returns 1 (reproduced). There is no `stop_for_status()` or timeout, so a 404/500 page's HTML would be counted as the document and fed to nested_to_pipe's size guard (inferred from the code; the URL cases were not run). The data.table call at line 64 is just `length(tokens)`, and the `\dontrun` example uses testthat's `expect_equal`.
- **Fix:** `httr::GET(text, httr::timeout(30)); httr::stop_for_status(response)`; reject NA; replace the data.table count with `length(tokens)` (PKG-15).

Sources: F103

### TEXT-13: Fence parsing in parse_response()/clean_output() breaks on backticks inside code, 4-backtick fences and Rmd chunk headers

- **Severity:** low | **Effort:** M
- **Location:** `R/parse_response.R:56`, `R/clean_output.R:23`
- **Evidence:**
  ```r
  regex_pattern <- "`{3}([\\s\\S]*?)`{3}"
  ```
- **What happens:** Fences are matched lazily anywhere, not as line-anchored open/close pairs of equal length. Reproduced: `clean_output("```r\ncat('```')\n```")` -> `"r\ncat('"`; a 4-backtick fence leaves a stray backtick; `parse_response("```{r}\nx<-1\n```")` labels the language `{r}`; inline triple backticks are treated as a fence. Asking chat() for R code that prints a Markdown block renders a truncated block followed by fragments. The roxygen example output omits the trailing `\n` the function returns.
- **Fix:** Parse line by line: an opening fence `` ^(`{3,}|~{3,})\\s*\\{?([A-Za-z0-9_+.#-]*) `` closed by the same character and at least the same length on its own line; normalise `{r ...}` to `r`; share one implementation between parse_response and clean_output.

Sources: F104

### TEXT-14: The validation predicates have inconsistent contracts for empty, whitespace, CRLF and non-character input

- **Severity:** low | **Effort:** S
- **Location:** `R/contains_r_func.R:44`, `R/is_r.R:25`, `R/contains_roxygen.R`, `R/is_python.R:26`, `R/is_json.R:22-28`, `R/is_xml.R:22-28`
- **Evidence:**
  ```r
  match_indices <- which(sapply(lines, function(line) grepl(pattern, line, perl = TRUE)))
  ```
- **What happens:** Reproduced: `contains_r_func("")` -> "argument to 'which' is not logical" (sapply over `character(0)` returns `list()`), and mocked `add_roxygen("")` shows that error instead of its own message because the check runs first; `is_r("   ")` and `is_r("# just a comment")` are TRUE while `is_r("")` is FALSE; `is_r("x <- 1\r\ny <- 2\r\n")` is FALSE (the parser rejects `\r`, which clean_output keeps); `contains_roxygen("  #' indented")` is FALSE. For non-character input `is_python(123)` errors, `is_json(123)`/`is_xml(123)` warn and return FALSE, `is_r(123)` returns FALSE silently; for `""`, `is_python` is TRUE, `is_r` FALSE, `is_json` messages and returns FALSE.
- **Fix:** One contract for all predicates (non-string, NA or length != 1 -> FALSE without warning; `""` -> FALSE); use vectorised `grepl()`; normalise `\r\n` before parsing; use `^\\s*#'` for roxygen.

Sources: F105, F154

### TEXT-15: extract_blocks() errors on blocks without `$type` and on a vector block_type

- **Severity:** nit | **Effort:** S
- **Location:** `R/extract_blocks.R:45`
- **Evidence:** `if (x$type == block_type) {`
- **What happens:** `extract_blocks(list(list(content = "no type")), "code")` -> "argument is of length zero"; `block_type = c("code","text")` -> "the condition has length > 1". parse_response output always has a scalar type, so only hand-built lists trigger it.
- **Fix:** `Filter(function(x) isTRUE(x$type %in% block_type), block_list)`.

Sources: F153

## Packaging, CRAN, docs & CI

### PKG-1: Runtime dependencies dplyr, readr, jsonlite and lubridate are only in Suggests; chat(), read_text() and every helper fail on a default install

- **Severity:** high | **Effort:** S
- **Location:** `DESCRIPTION:12-20`; unconditional calls at `R/add_to_chatlog.R:39,51` (dplyr), `R/read_text.R:27,31` (readr), `R/chat_completion.R:150,164` (jsonlite), `R/created.R:27` (lubridate), `R/extract_entities.R:58,64` (readr, dplyr); ignored `requireNamespace()` at `R/extract_entities.R:28`, `R/read_text_batches.R:22`, `R/num_tokens_file.R:23`.
- **Evidence:**
  ```r
  requireNamespace("dplyr", quietly = TRUE)   # return value discarded
  ...
  entities_df <- dplyr::bind_rows(results_list)
  ```
- **What happens:** `install.packages("TheOpenAIR")` does not install Suggests. Every chat goes through `add_to_chatlog()` (dplyr) and every template helper through `read_text()` (readr); jsonlite only arrives because httr imports it. R CMD check with `_R_CHECK_DEPENDS_ONLY_=true` fails: `checking examples ... ERROR ... read_text("Hello, how are you?") Error in loadNamespace(x) : there is no package called 'readr'`. The ordinary check passes only because the check machine has the Suggests installed. `extract_entities(big_file, batch_size = 50)` without dplyr bills every batch and then fails at `bind_rows` (readr fails earlier, before billing).
- **Fix:** Move dplyr, readr, jsonlite and lubridate to Imports, or preferably replace them with base R (`rbind`, `readLines`/`strsplit`, `as.POSIXct(x, origin = "1970-01-01", tz = "UTC")`); delete the dead `requireNamespace()` calls. Add a CI job with `_R_CHECK_DEPENDS_ONLY_: true` and `_R_CHECK_FORCE_SUGGESTS_: false`.

Sources: F021, F059, F097

### PKG-2: CLAUDE.md is not build-ignored (R CMD check NOTE) and pkgdown would publish it as CLAUDE.html

- **Severity:** medium | **Effort:** S
- **Location:** `.Rbuildignore`, top-level `CLAUDE.md` (commit 5a5d685, not yet pushed)
- **Evidence:** `checking top-level files ... NOTE  Non-standard file/directory found at top level: 'CLAUDE.md'`
- **What happens:** A local `pkgdown::build_site()` on a scratch copy wrote `docs/CLAUDE.html` and added `<loc>https://openair-lib.org/CLAUDE.html</loc>` to the sitemap. pkgdown scans every top-level `*.md`, so adding `^CLAUDE\.md$` to `.Rbuildignore` does not stop it (rebuilt: still "Writing CLAUDE.html"); moving the file to `.claude/CLAUDE.md` does. The repo is one commit ahead of origin, and `pkgdown.yaml` deploys on push to main, so the next push publishes the internal developer notes; a CRAN submission gets the top-level-file NOTE.
- **Fix:** Before pushing 5a5d685, move the file to `.claude/CLAUDE.md` and add `^\.claude$` to `.Rbuildignore` (alternatively build-ignore it and delete `docs/CLAUDE.html` in the workflow).

Sources: F060

### PKG-3: @return sections disagree with what the functions return

- **Severity:** medium | **Effort:** S
- **Location:** `R/chat_completion.R:42`, `R/start_chat.R:17`, `R/read_text_batches.R:10`, `R/object.R:8`, `R/split_text.R:9`, `R/created.R:8`, `R/clear_chatlog.R:9`, `R/add_roxygen.R:8-9`
- **Evidence:**
  ```r
  #' @return A character vector containing the generated text(s).   # chat_completion.R:42
  ```
- **What happens:** Checked offline: chat_completion returns the parsed JSON list (or NULL after an HTTP error, CORE-1); `start_chat()` returns a chatlog S4 object, not "the name of the log environment"; `read_text_batches()` returns a list of data.frames, not "a numeric value indicating the total number of tokens"; `object()` returns a character, not "a data frame with the usage statistics"; `split_text()` returns a list; `created()` returns POSIXct, not a Date; `clear_chatlog()` invisibly returns the chatlog; `add_roxygen()` on a literal string returns only the `#'` block (mocked: `"#' Add one\n#' @param x a number\n#' @export"`), not the documented function. A user who writes `txt <- chat_completion(msgs); nchar(txt)` gets per-element counts of a list. CRAN expects `\value` to describe the output class.
- **Fix:** Correct each `@return` (document chat_completion's list structure and, after CORE-1, its error behaviour); for add_roxygen either return `paste(c(output, text), collapse = "\n")` or fix the text; re-run `roxygen2::roxygenise()`.

Sources: F063, F088, F096

### PKG-4: Runnable examples pass the message text as `initial_role`

- **Severity:** medium | **Effort:** S
- **Location:** `R/set_chatlog.R:14`, `R/start_chat.R:25`, `R/initialize_messages.R:21`, `R/initialize_messages.R:7-8`
- **Evidence:**
  ```r
  #' chat <- set_chatlog("Welcome to our chat!")
  ```
- **What happens:** The first formal of all three functions is `initial_role`. These examples are outside `\dontrun` and run on CRAN; the check's Ex.Rout and a direct run show `role = 'Welcome to our chat!'`, `content = 'You are a helpful assistant.'` (likewise "How can I assist you today?" and "Hello!"). Users who copy them build requests with an invalid role, which the API rejects with 400. `initialize_messages.R:7-8` documents a non-existent `initial_system_content` parameter.
- **Fix:** Use named arguments (`initial_content = "..."`), fix the description, and consider validating `role %in% c("system", "user", "assistant", "developer", "tool")`.

Sources: F062, F086

### PKG-5: `\dontrun` examples call functions and arguments that do not exist

- **Severity:** low | **Effort:** S
- **Location:** `R/add_to_chatlog.R:18-29`, `R/r_to_python.R:23`, `R/read_text_batches.R:15`, `R/regenerate.R:22-25`, `R/messages.R:19-20`, `R/count_tokens.R:17`
- **Evidence:**
  ```r
  #' chatlog_id <- chat("Hello, how are you?")
  #' regenerate(chatlog_id)
  ```
- **What happens:** `\dontrun` hides these from R CMD check and they have rotted. chat() with the default output returns NULL, and `regenerate(NULL)` / `get_chatlog(NULL)` error with "invalid first argument" (reproduced). add_to_chatlog's example calls `create_chatlog()` and `add_message()`, which do not exist, and uses `user`/`message` columns. `r_to_python("example.R", output_file = "example.py")` errors with "unused argument (output_file = ...)" because `...` goes to chat_completion (reproduced); its `@param r` also says the input "should be a file path". `system.file(..., package = "OpenAIR")` returns `""` (the package is TheOpenAIR). count_tokens' example uses testthat's `expect_equal`.
- **Fix:** Rewrite each example against the real API (`chat("...", chatlog_id = "demo"); regenerate("demo")`, `initialize_messages("user", "...")`, `package = "TheOpenAIR"`, `print()` instead of `expect_equal`), drop `output_file` or add it as a real argument (HELP-8), then unwrap the offline ones (PKG-13).

Sources: F087, F095, F107

### PKG-6: tiktoken token counters are unexported dead code, yet reticulate is a hard, whole-namespace import with Config/reticulate

- **Severity:** low | **Effort:** S
- **Location:** `R/num_tokens.R:14-15`, `R/num_tokens_file.R:15-28`, `R/install_tiktoken.R:6-13`, `NAMESPACE:54`, `DESCRIPTION:22-29`
- **Evidence:**
  ```r
  #' @import reticulate
  num_tokens <- function(text, encoding = "cl100k_base") {
  ```
- **What happens:** num_tokens, num_tokens_file and install_tiktoken have no `@export` and no internal caller: `TheOpenAIR::num_tokens("a")` -> "'num_tokens' is not an exported object". Their Rd pages are still in man/ and the auto-generated pkgdown reference index. Every install pulls in reticulate, `import(reticulate)` brings its whole namespace (names such as `import`, `tuple`, `dict`), and `Config/reticulate` declares a tiktoken requirement for unreachable code (the Miniconda prompt would come only on first use). install_tiktoken documents methods `"pip"` and `"windows"`, but `reticulate::py_install` accepts `auto/virtualenv/conda`. `num_tokens_file.R:28` joins lines with a space, and `cl100k_base` is the wrong encoding for gpt-4o and later (o200k_base). Not executed, to avoid a Python install.
- **Fix:** Either export them (with `@importFrom reticulate import py_install`, a length-1 check, `collapse = "\n"`, encoding chosen from the model, correct method list, `@return`), or delete them and drop reticulate and Config/reticulate. If kept, move reticulate to Suggests and call `reticulate::py_require("tiktoken")` at call time.

Sources: F102, F106, F137

### PKG-7: Roxygen comments use Markdown but Markdown is not enabled, so help pages show literal `##`, `*` and backticks

- **Severity:** low | **Effort:** S
- **Location:** `DESCRIPTION` (only `RoxygenNote: 7.2.3`); `R/data.R:8` and all 10 dataset entries; `man/chat.Rd`; `man/chat_completion.Rd:81`
- **Evidence:**
  ```
  man/trump.Rd: \format{
  ## `trump`
  ```
- **What happens:** roxygen2 copies the Markdown verbatim into Rd. `?chat` shows its output modes as a run-on paragraph with literal `* ` bullets, every dataset page shows ``## `name` ``, and the `OPENAI_BASE_URL` paragraph (the only place provider configuration is documented) shows raw backticks.
- **Fix:** Add `Roxygen: list(markdown = TRUE)` and re-run `roxygen2::roxygenise()`, then review the regenerated Rd (existing `\code{}`, `\url{}` and `%` will be interpreted differently).

Sources: F138

### PKG-8: README and index.md are out of date and have drifted apart; model configuration is undocumented

- **Severity:** low | **Effort:** S
- **Location:** `README.md:15-20`, `README.md:35`, `index.md:17`, `index.md:37`
- **Evidence:** README shows only `devtools::install_github("umatter/OpenAIR")`.
- **What happens:** TheOpenAIR 0.1.0 is on CRAN (2023-04-27) but no `install.packages()` line is given. Neither file mentions `OPENAI_BASE_URL` or `OPENAI_MODEL` (added in 63f049c), so a user who wants gpt-4o or another provider finds nothing short of `?chat_completion`. Both link the legacy chat.openai.com/chat; index.md says "OpenAIR" where README says "TheOpenAIR" and has "with with". java_to_r's doc claims "GPT-4 powered" while the default is gpt-3.5-turbo.
- **Fix:** Delete index.md (pkgdown falls back to README.md) or generate both from README.Rmd; add a CRAN install line and a Configuration section for `OPENAI_API_KEY`/`OPENAI_BASE_URL`/`OPENAI_MODEL`.

Sources: F115

### PKG-9: CI runs one identical check twice, on ubuntu-latest/release only

- **Severity:** low | **Effort:** S
- **Location:** `.github/workflows/R-CMD-check.yaml:13`, `.github/workflows/check-release.yaml:9`
- **Evidence:** `diff R-CMD-check.yaml check-release.yaml && echo IDENTICAL` -> `IDENTICAL`; both are named `R-CMD-check`, trigger on push/PR to main and use `runs-on: ubuntu-latest` with no matrix.
- **What happens:** Every push and PR runs the same check twice with two identically named statuses. Nothing tests macOS, Windows, R-devel or oldrel, which CRAN checks, although the code shells out to `python`/`python3` and does path and CRLF handling that differs by platform (the platform risk is plausible, not demonstrated).
- **Fix:** Delete check-release.yaml; adopt the r-lib/actions v2 `check-standard` matrix (macOS, Windows, Ubuntu devel/release/oldrel-1) plus a depends-only job (PKG-1). Keep live-API tests off there.

Sources: F111, F144

### PKG-10: CRAN incoming NOTE: the API reference URL in DESCRIPTION has moved

- **Severity:** low | **Effort:** S
- **Location:** `DESCRIPTION:7`, `man/TheOpenAIR-package.Rd`
- **Evidence:** `URL: https://platform.openai.com/docs/api-reference (moved to https://developers.openai.com/api/reference/overview)`
- **What happens:** `rcmdcheck --as-cran` reports this NOTE; CRAN asks for moved URLs to be updated. The Description still frames the package as a "ChatGPT" endpoint wrapper although it now supports any OpenAI-compatible provider.
- **Fix:** Point at the new URL and mention OpenAI-compatible providers.

Sources: F110

### PKG-11: DESCRIPTION URL uses http, lacks the GitHub repo and BugReports, and check_pkgdown() fails

- **Severity:** low | **Effort:** S
- **Location:** `DESCRIPTION:42`, `README.md:2`
- **Evidence:** `URL: http://openair-lib.org/`; `pkgdown::check_pkgdown()` -> `! In DESCRIPTION, URL is missing package url (https://openair-lib.org).`
- **What happens:** pkgdown cannot cross-link the site, CRAN's page has no issue-tracker link, and the scheme differs from `_pkgdown.yml`. CI does not run check_pkgdown() today, so it fails only if that step is added.
- **Fix:** `URL: https://openair-lib.org, https://github.com/umatter/OpenAIR` and `BugReports: https://github.com/umatter/OpenAIR/issues`; use https in README.

Sources: F109

### PKG-12: The website's Code of Conduct link 404s and the `menu:` key in _pkgdown.yml is ignored

- **Severity:** low | **Effort:** S
- **Location:** `_pkgdown.yml:16-18`, `index.md:86`, `README.md:83`, `inst/code_of_conduct.md:14`, `.Rbuildignore:10`
- **Evidence:** `menu:\n- text: Code of Conduct\n  href: CODE_OF_CONDUCT.md`
- **What happens:** `menu` is not a pkgdown key and `CODE_OF_CONDUCT.md` does not exist, so no navbar entry renders. index.md links `inst/code_of_conduct.md`, rendered as `inst/code_of_conduct.html`; `curl -I` on the live site returned 404 for that and for `/CODE_OF_CONDUCT.html`. The CoC file links `(http:contributor-covenant.org)` (malformed), and `.Rbuildignore:10` `^code-of-conduct\.md$` matches no file.
- **Fix:** `usethis::use_code_of_conduct(contact = ...)` (creates `.github/CODE_OF_CONDUCT.md`, linked automatically), delete `inst/code_of_conduct.md` and the stale ignore line, drop or replace `menu:` with a `navbar:` block, and fix the README/index links.

Sources: F108

### PKG-13: `\dontrun` wraps examples that are offline and fast; install_tiktoken has no `\value`

- **Severity:** low | **Effort:** S
- **Location:** `R/parse_response.R:13`, `R/extract_blocks.R:12`, `R/replace_file_extension.R:16`, `R/count_tokens.R:13`, `R/read_text_batches.R:14`, `R/messages.R:12`, `R/install_tiktoken.R`
- **Evidence:** `#' \dontrun{` around pure-R examples of exported functions.
- **What happens:** CRAN policy reserves `\dontrun` for examples that cannot run, and reviewers routinely return submissions over it; it is also why the examples in PKG-5 rotted unnoticed. install_tiktoken lacks `@return` (matters less while it stays unexported).
- **Fix:** Unwrap offline examples; for API examples use `@examplesIf nzchar(Sys.getenv("OPENAI_API_KEY"))`; add `@return` or make install_tiktoken `@noRd`.

Sources: F114

### PKG-14: Expected-output comments and descriptions in runnable examples are wrong

- **Severity:** low | **Effort:** S
- **Location:** `R/is_xml.R:14-15`, `R/extract_r_code.R:22-23`, `R/read_text.R:16`, `R/r_to_python.R:7-8`
- **Evidence:**
  ```r
  #' is_xml('<root><element>value</element></root>')
  #' # FALSE
  ```
- **What happens:** Ex.Rout shows `[1] TRUE` for the is_xml example; extract_r_code's escaped newline turns `y = 10` into `ny = 10`; `read_text("path/to/text/file.txt")` returns the literal path as text with file "character string", demonstrating the opposite of reading a file; r_to_python's `@param` says the input "should be a file path".
- **Fix:** Correct the comments to the actual output, fix the typo, and use a `tempfile()` in the read_text example.

Sources: F113

### PKG-15: Unused Suggests and heavy hard Imports for one-line uses

- **Severity:** low | **Effort:** S
- **Location:** `DESCRIPTION:15-20`, `R/count_tokens.R:42`, `R/count_tokens.R:63-64`, `R/read_text.R:24`, `NAMESPACE:55`
- **Evidence:**
  ```r
  tokens_dt <- data.table(tokens); num_tokens <- tokens_dt[, .N, by = NULL][[1]]
  ```
- **What happens:** tidyr, knitr and rmarkdown are never used (no vignettes, no `tidyr::`). R.utils (which pulls R.oo and R.methodsS3) is imported only for `isUrl`; data.table only to count a vector; `import(stringr)` brings the whole namespace for `str_replace`. A failed install of any of these makes the package uninstallable for no benefit.
- **Fix:** Drop tidyr/knitr/rmarkdown; replace `isUrl` with `grepl("^(https?|ftp)://", x)` and the data.table count with `length(tokens)`, removing R.utils and data.table; use `@importFrom stringr str_replace`.

Sources: F116

### PKG-16: No NEWS.md although the version moved past the CRAN release with user-visible changes

- **Severity:** low | **Effort:** S
- **Location:** `DESCRIPTION:4`
- **Evidence:** `Version: 0.1.1`; CRAN has 0.1.0 (2023-04-27); no NEWS.md.
- **What happens:** Commits since 0.1.0 include e3bdb46 (function calls) and 63f049c (configurable base URL and default model), with no changelog for users or CRAN, and the dev version lacks a `.9000` suffix.
- **Fix:** `usethis::use_news_md()`, summarise changes since 0.1.0, use 0.1.1.9000 between releases.

Sources: F117

### PKG-17: Shipped data contains a marked UTF-8 string

- **Severity:** low | **Effort:** S
- **Location:** `data/references_to_bibtex_prompt.rda` (`content[2]`)
- **Evidence:** `checking data for non-ASCII characters ... NOTE  Note: found 1 marked UTF-8 string` (depends-only run, without the `--as-cran` suppression)
- **What happens:** The template contains curly quotes and an en dash; several CRAN flavours show this NOTE on the results page.
- **Fix:** Replace them with ASCII when rebuilding the template (ideally from a `data-raw/` script).

Sources: F118

### PKG-18: inst/text ships ~385 KB of fixtures that nothing uses; .gitignore lists a tracked file

- **Severity:** low | **Effort:** S
- **Location:** `inst/text/` (lorem.txt 381,928 bytes, ref.txt, persons.json, func.R), `.gitignore:8`, `.Rbuildignore:10`, `R/read_text_batches.R:15`
- **Evidence:** `.gitignore:8 inst/text/func.R` while `git ls-files` lists `inst/text/func.R`.
- **What happens:** No code or test references the files; the only reference is read_text_batches' `\dontrun` example with the wrong package name, which returns `""`. lorem.txt is about 98.9% of the inst payload; ref.txt holds scraped ACM references with "Google ScholarCross RefOpenURL" residue; func.R is a copy of `object()`. The ignore rule has no effect on the tracked file, and the CoC ignore rule matches nothing.
- **Fix:** Move useful fixtures to `tests/testthat/fixtures` and use them in offline tests (ref.txt for references_to_bibtex, persons.json for is_json), shrink or delete lorem.txt, remove the stale rules.

Sources: F141, F158

### PKG-19: Outdated GitHub Actions and a personal token for the pkgdown deploy

- **Severity:** nit | **Effort:** S
- **Location:** `.github/workflows/pkgdown.yaml:23`, `:42`, `:47`; check workflows `:18`
- **Evidence:** `uses: actions/checkout@v3`; `uses: JamesIves/github-pages-deploy-action@v4.4.1`; `token: ${{ secrets.GH_PAGES_TOKEN }}`; no `permissions:` block.
- **What happens:** The workflows date from 2023-03. checkout@v3 still runs (forced onto Node 20) with a deprecation warning; an expired PAT would turn the deploy job red.
- **Fix:** Regenerate with `usethis::use_pkgdown_github_pages()`: `actions/checkout@v4`, deploy action `@v4` with `permissions: contents: write` and the default `GITHUB_TOKEN`.

Sources: F155

### PKG-20: `Depends: R (>= 2.10)` understates the real minimum R version

- **Severity:** nit | **Effort:** S
- **Location:** `DESCRIPTION:44`
- **Evidence:** `R (>= 2.10)`; stringr 1.6.0 requires `R (>= 4.1.0)`, readr/dplyr `R (>= 4.1)`.
- **What happens:** The declared floor is untested and unreachable; a user on R 3.5 sees the package as installable and then dependency resolution fails.
- **Fix:** `Depends: R (>= 4.1.0)`, or whatever floor an oldrel CI job verifies.

Sources: F156

### PKG-21: An LLM-written political essay is exported as package data, used only by one assertion-free live test

- **Severity:** nit | **Effort:** S
- **Location:** `R/data.R:1-12`, `data/trump.rda`, `tests/testthat/test-extract_entities.R:4`, `tests/testthat/test-chat.R:5`
- **Evidence:** `#' Essay on How Donald Trump Became President ... @source This essay was written by a language model trained by OpenAI.`
- **What happens:** The dataset is lazily loaded and listed in the reference index next to the prompt templates; its only consumer is the key-gated `extract_entities(trump)` test, which asserts nothing. (test-chat.R:5 asks for a Trump-style speech about ChatGPT, a style pastiche rather than political content.) The reputational point is subjective; the objective one is an exported dataset with a single test-only use.
- **Fix:** Replace it with a short neutral fixture under `tests/testthat/fixtures`, not exported data.

Sources: F162

## Tests

### TEST-1: No offline (mocked) tests for chat_completion, chat state or any template helper; 38 of 48 exports never run offline

- **Severity:** high | **Effort:** M
- **Location:** `tests/testthat/` (every API-backed file, e.g. the gates at `test-python_to_r.R:2` and `test-chat_completion.R:1`; the assertion-free accessor calls at `test-chat_completion.R:14-29`); `NAMESPACE:3`
- **Evidence:**
  ```r
  if (!nchar(Sys.getenv("OPENAI_API_KEY")) == 0) {
    ...
  } else { skip("API key not set, skipping test.") }
  ```
- **What happens:** Every test of python_to_r, r_to_python, refactor, add_roxygen, write_test, nested_to_pipe, extract_entities, references_to_bibtex, chat, `%c%`, regenerate and messages is gated on a live key, and none mocks `chat_completion()`; java_to_r, edit_code and write_code have no test file. `.github/workflows/R-CMD-check.yaml` sets no key, so CI runs none of them. Function-level tracing of an offline run executed 10 of 48 exported functions (clean_output, count_tokens, df_to_csv, extract_r_code, extract_roxygen2, is_json, is_r, is_xml, read_text, split_text). The stateful core (add_to_chatlog, set_chatlog, start_chat, get_chatlog, clear_chatlog), the response accessors, chat_completion's offline branches (missing key, `functions` gate, payload construction, HTTP-error path), replace_file_extension and contains_r_func are untested even with a key. Mocking is easy and catches bugs at once: a `local_mocked_bindings(chat_completion = ...)` test failed immediately on the python_to_r template bug (HELP-1) and exposed the clean_output tag leak (TEXT-1). Fixtures must come from `jsonlite::fromJSON(<canned JSON>, simplifyVector = TRUE)` so `choices$message` is a nested data.frame; a hand-built `I()` fixture produced a misleading chatlog. covr is not installed, so line coverage was not computed.
- **Fix:** Add `tests/testthat/helper-mock.R` with `fake_response(content, ...)` built from canned JSON, and per helper a test that captures the messages and asserts the template used, the sprintf filling, the literal-input return and the written file (via `withr::local_tempfile`). Add test-accessors.R, test-chatlog.R (with `withr::defer(rm(..., envir = TheOpenAIR:::OpenAIR_env))`), test-replace_file_extension.R, test-contains.R and a chat_completion test that mocks `httr::POST` (success, 400 with error body, n = 2, function_call, refusal/annotations) and asserts payload and chatlog state. Add covr to Suggests and a coverage job.

Sources: F023, F039, F067

### TEST-2: Network-free tests are hidden behind the API-key gate

- **Severity:** medium | **Effort:** S
- **Location:** `tests/testthat/test-parse_response.R:2`, `tests/testthat/test-extract_blocks.R:2`; error-path blocks in `test-nested_to_pipe.R:24-33`, `test-add_roxygen.R:35-38`, `test-write_test.R:20-23`, `test-refactor.R:24-34`
- **Evidence:**
  ```r
  if (!nchar(Sys.getenv("OPENAI_API_KEY")) == 0) {
    test_that("parse_response function works", {
      ...
      test_that("Text only is parsed correctly", {
  ```
- **What happens:** parse_response() and extract_blocks() never touch the network, yet their tests run only with a key; offline the `if` body never runs, so the files silently register zero tests. With a dummy key and an unreachable base URL, parse_response passed 4/4 and extract_blocks 4/4. The input-validation error tests in four helpers also need no key (validation runs before `chat_completion()`); with `chat_completion` mocked to `stop("NETWORK CALL ATTEMPTED")` all 5 passed offline. parse_response renders every chat() reply, so a regression there ships unnoticed.
- **Fix:** Remove the gate and the nested `test_that` wrappers from both files; move the error-path blocks out of the gate with `chat_completion` mocked to `stop()`. Add cases for untagged fences, multiple blocks, ```` ```{r} ```` and CRLF.

Sources: F058, F065, F066

### TEST-3: test-is_python.R's skip condition is mis-parenthesised, so the file is skipped on python3-only systems

- **Severity:** medium | **Effort:** S
- **Location:** `tests/testthat/test-is_python.R:1`
- **Evidence:**
  ```r
  if (all(nchar(Sys.which(c("python", "python3")))) == 0) {
    skip("Python not installed, skipping test.")
  ```
- **What happens:** `all(c(0, 15))` is FALSE and `FALSE == 0` is TRUE, so the test skips whenever exactly one interpreter is present, the normal setup on modern Linux/macOS and on GitHub's ubuntu-latest. On this machine (`python=""`, `python3=/usr/bin/python3`) the run reported "Python not installed" from top-level code; with the guard bypassed all 6 expectations pass. is_python() has no other test, so its code-execution and hang behaviour (SEC-2) is never exercised.
- **Fix:** Inside each `test_that`: `skip_if(all(!nzchar(Sys.which(c("python", "python3")))), "Python not installed")`. Once SEC-2 is fixed, assert parse-only semantics.

Sources: F057, F064

### TEST-4: Live tests eval() model-generated R and run model-generated Python

- **Severity:** medium | **Effort:** M
- **Location:** `tests/testthat/test-python_to_r.R:10`, `:24`; `tests/testthat/test-r_to_python.R:16-27`
- **Evidence:**
  ```r
  r_code_string <- python_to_r(python_code_string)
  r_output <- eval(parse(text = r_code_string))
  ```
- **What happens:** With a key set, `test_local()` and R CMD check execute whatever the model (or any `OPENAI_BASE_URL` provider) returns, in the developer's or CI session with `OPENAI_API_KEY` in the environment, under `python` and again under `python3`. The assertions also depend on model style (the last expression must evaluate to 15; stdout must be one numeric line), and because of HELP-1 the live python_to_r test currently gets Python back and fails anyway. Live-only, which limits exposure.
- **Fix:** Assert on returned strings and written files with `chat_completion` mocked. If a live semantic check is wanted, put it behind an opt-in variable and run it in `callr::r()` with `env = c(OPENAI_API_KEY = "")` inside `withr::local_tempdir()`.

Sources: F070, F079

### TEST-5: Live-API tests contain no expectations at all

- **Severity:** low | **Effort:** M
- **Location:** `tests/testthat/test-chat_completion.R:2-31`, `test-chat.R:2-8`, `` test-%c%.R:2-9 ``, `test-extract_entities.R:2-6`, `test-regenerate.R:11`
- **Evidence:**
  ```r
  test_that("Entity extraction works", {
    extract_entities(trump)
  })
  ```
- **What happens:** These make billed calls (test-chat.R asks for two 200-word essays; test-extract_entities sends the 1,871-character `trump` dataset) and pass whenever nothing errors; testthat 3e reports them as empty tests. test-chat_completion.R calls the accessors and ends with `# Add any other tests as needed`; test-regenerate.R assigns `message1` and never checks it. A one-column garbage tibble from extract_entities (HELP-13) or the batch bug (HELP-6) passes. Low because they run only with a key; the offline gap is TEST-1.
- **Fix:** Replace with mocked tests asserting concrete values (`id(fixture) == "chatcmpl-1"`, chat() appends user and assistant rows, `%c%` with "message" returns the content, regenerate() replaces the last assistant row, extract_entities returns `name/entity_type/description`); drop the essay prompts.

Sources: F099, F119

### TEST-6: The API-key gate is inconsistent, uses top-level skip(), and bills any developer who has a key

- **Severity:** low | **Effort:** S
- **Location:** e.g. `tests/testthat/test-chat_completion.R:33`, `test-chat.R:10`, `test-python_to_r.R:42`, `test-nested_to_pipe.R:38`
- **Evidence:**
  ```r
  test_that("add_roxygen skips test if API key not set", {   # in test-nested_to_pipe.R:38
  ```
- **What happens:** Eleven files call `skip()` at top level (reported as "code run outside of test_that()"); four wrap it in a dummy `test_that`, one of them with a copy-pasted name. The gate checks only that a key exists, so a key in `~/.Renviron` makes `rcmdcheck::rcmdcheck()` issue about 20 billed, nondeterministic calls with no opt-in.
- **Fix:** `tests/testthat/helper-skip.R`: `skip_if_no_live_api <- function() { skip_on_cran(); skip_if_not(nzchar(Sys.getenv("OPENAIR_LIVE_TESTS")) && nzchar(Sys.getenv("OPENAI_API_KEY")), "live API tests disabled") }`, called first inside each live `test_that`; drop the file-level if/else.

Sources: F125

### TEST-7: Live chat tests share and leak global chatlog state across files

- **Severity:** low | **Effort:** S
- **Location:** `tests/testthat/test-regenerate.R:5-8`, `test-chat.R:5-7`, `test-messages.R:11-12`
- **Evidence:** `#clear_chatlog()` (commented out), then `chat("Tell me a joke.")` on the default `.__CURRENTCHAT__` log.
- **What happens:** regenerate() resends whatever earlier files left in the default log (including the two essays), and `testid` is never removed, so prompts and token cost depend on file order. Live-only.
- **Fix:** A unique `chatlog_id` per test with `withr::defer(rm(list = id, envir = TheOpenAIR:::OpenAIR_env))`, or a fresh `set_chatlog()` at the start.

Sources: F122

### TEST-8: test-python_to_r.R writes fixtures into tests/testthat and cleans up at top level

- **Severity:** low | **Effort:** S
- **Location:** `tests/testthat/test-python_to_r.R:16`, `:21`, `:46`
- **Evidence:**
  ```r
  python_file_path <- "test_python_code.py"
  ...
  file.remove("test_python_code.py", "test_python_code.R")   # line 46, top level
  ```
- **What happens:** Fixtures are written into the source tree rather than a temp dir. In keyless runs the top-level `skip()` at line 42 aborts the file, so line 46 never runs (see Appendix C); in keyed runs an interrupted test leaves `test_python_code.py/.R` behind, where they can be committed or built into the tarball.
- **Fix:** `withr::local_tempfile(fileext = ".py")` plus `withr::defer(unlink(...))` inside the test; delete line 46; add withr to Suggests.

Sources: F121

### TEST-9: test-r_to_python.R's exit-code logic and shared stdout file only work by accident; temp files leak

- **Severity:** low | **Effort:** S
- **Location:** `tests/testthat/test-r_to_python.R:16-35`
- **Evidence:**
  ```r
  if (!is.na(exit_code_python)) {
    python_output <- as.numeric(trimws(readLines(temp_stdout)))
  } else if (!is.na(exit_code_python3)) {
  ```
- **What happens:** A missing binary makes `system2` return 127, not NA (reproduced with a nonexistent interpreter), so the NA branches are dead. Both interpreters write the same stdout file and the failing second call truncates it: on a machine with `python` but no `python3`, readLines returns `character(0)` and the test fails. The generated code runs twice; temp files are never removed.
- **Fix:** Pick one interpreter (`py <- Sys.which(c("python3", "python")); py <- py[py != ""][1]; skip_if(is.na(py))`), run once, or replace with a mocked string assertion (TEST-4).

Sources: F124

### TEST-10: test-df_to_csv.R produces the run's only two warnings plus column-spec noise

- **Severity:** low | **Effort:** S
- **Location:** `tests/testthat/test-df_to_csv.R:20`
- **Evidence:** `expect_equal(readr::read_csv(result), readr::read_csv(expected_csv_string))`
- **What happens:** readr 2.2.0 warns twice that literal data should use `I()`, and prints "Rows: 3 Columns: 3" specs. When readr turns the deprecation into an error, the test fails although df_to_csv is correct.
- **Fix:** Assert the known string directly (`"\"Name\",\"Age\",\"Height\"\n\"Alice\",30,168\n\"Bob\",25,175\n\"Carol\",28,162"`, confirmed by the verifier), or `read_csv(I(result), show_col_types = FALSE)`.

Sources: F126

### TEST-11: test-read_text.R has an empty test for non-existent paths

- **Severity:** low | **Effort:** S
- **Location:** `tests/testthat/test-read_text.R:30-36`
- **Evidence:** `# expect_warning(read_text(non_existent_file))` with no live expectation; reported as skip "empty test".
- **What happens:** The intended fallback (a missing path is treated as literal text, TEXT-8) is stated but not asserted, and read_text's URL branch is untested.
- **Fix:** `r <- read_text("non_existent_file.txt"); expect_equal(r$file, "character string"); expect_equal(r$text, "non_existent_file.txt")` (verified correct), plus a `read_text("")` case.

Sources: F127

### TEST-12: Nested test_that blocks, noisy output and a misleading test name

- **Severity:** nit | **Effort:** S
- **Location:** `tests/testthat/test-add_roxygen.R:9`, nested wrappers in test-add_roxygen.R:7, test-df_to_csv.R:2, test-is_json.R:3, test-is_xml.R:3, test-extract_blocks.R:3, test-parse_response.R:3, test-refactor.R:5, test-nested_to_pipe.R:3, test-write_test.R:7; `test-references_to_bibtex.R:14`
- **Evidence:** `test_that("add_roxygen returns NULL for valid input", {` ... `expect_type(result, "character")`
- **What happens:** The name contradicts the assertion (add_roxygen returns the file path). Outer wrappers add 0-expectation rows; `expect_false(is_json(''))` leaks "Empty string provided." to the console; the bibtex regex `"^[@|\n@].+\\{.+,.+\\}"` has a literal `|` and a duplicate `@`.
- **Fix:** Flatten to top-level `test_that()`, rename and assert `expect_equal(result, test_file)`, wrap empty-string calls in `expect_message()`, simplify the regex to `"^\\s*@\\w+\\{"`.

Sources: F159

## Modernization (API surface)

### MOD-1: `functions` is restricted to two hard-coded -0613 snapshots; `function_call` is silently dropped; no `tools` support

- **Severity:** medium | **Effort:** M
- **Location:** `R/chat_completion.R:103-112`, `R/chat_completion.R:14` (`@param functions`), `R/chat_completion.R:67` (default model)
- **Evidence:**
  ```r
  supported_models <- c("gpt-3.5-turbo-0613", "gpt-4-0613")
  if (!any(model %in% supported_models)) {
    stop("The 'functions' argument is currently only supported for the ", ...)
  }
  payload$functions <- functions
  if (!is.null(function_call)) payload$function_call <- function_call
  ```
- **What happens:** `chat_completion(msgs, model = "gpt-4o-mini", functions = list(...))` stops with "The 'functions' argument is currently only supported for the gpt-3.5-turbo-0613, gpt-4-0613 models." (reproduced). The gate rejects the default gpt-3.5-turbo, every current model and every `OPENAI_BASE_URL` provider; gpt-3.5-turbo-0613 has been shut down (retirement of gpt-4-0613 was not verified). The restriction is not documented. `function_call` sits inside the `if (!is.null(functions))` branch, so on its own it was dropped from the payload without a message. OpenAI replaced `functions`/`function_call` with `tools`/`tool_choice`, which are not exposed, and tool-call replies (content null) are not handled (CORE-4). The user gets a clear stop(), so this is a feature gap rated medium.
- **Fix:** Remove the allow-list and let the API validate; add `tools` and `tool_choice` (pass-through lists) and map `functions`/`function_call` onto them with a deprecation warning; warn when `function_call` is given without `functions`; add a `tool_calls()` accessor and keep `tool_calls` rows in the log.

Sources: F033, F061, F077

### MOD-2: No request timeout and no retry or backoff on 429/5xx

- **Severity:** medium | **Effort:** M
- **Location:** `R/chat_completion.R:146-151`, `R/count_tokens.R:43`
- **Evidence:**
  ```r
  httr::POST(url = API_ENDPOINT,
    httr::add_headers(`Authorization` = paste0("Bearer ", api_key)),
    httr::content_type_json(),
    body = jsonlite::toJSON(payload, auto_unbox = TRUE))
  ```
- **What happens:** The mocked POST received only `add_headers` and `content_type_json`, no `httr::timeout()`, and there is no retry anywhere. With no timeout libcurl applies no overall limit, so a stalled transfer can block the session (plausible, not reproduced). 429 and transient 5xx responses, which OpenAI documents as retryable, become an immediate NULL and then the misleading downstream error (CORE-1); in a loop over requests the first 429 ends the run. `count_tokens(url)` has no timeout or status check either. The two source reviews rated this medium and low; medium is kept because rate-limit failures are routine for this API.
- **Fix:** With httr2: `request(endpoint) |> req_auth_bearer_token(key) |> req_body_json(payload, auto_unbox = TRUE, digits = NA) |> req_timeout(getOption("openair.timeout", 120)) |> req_retry(max_tries = 4, is_transient = \(r) resp_status(r) %in% c(429, 500, 502, 503, 504))` (honours Retry-After) `|> req_error(body = \(r) resp_body_json(r)$error$message)`. With httr: `httr::RETRY("POST", ..., terminate_on = c(400, 401, 403, 404, 422))` plus `httr::timeout()`.

Sources: F076, F084

### MOD-3: `best_of` is sent to the chat endpoint, which does not accept it

- **Severity:** low | **Effort:** S
- **Location:** `R/chat_completion.R:136-138`, `R/chat_completion.R:31-32`
- **Evidence:**
  ```r
  if (!is.null(best_of)) { payload$best_of <- best_of }
  ```
- **What happens:** The mocked payload contained `"best_of":2`. `best_of` belongs to the legacy `/v1/completions` endpoint; chat completions rejects it as an unrecognised argument (documented API behaviour, not run live). Because of CORE-1 the user sees "HTTP error : Bad Request" and then "Invalid response format. Expected list object." Only users who pass the parameter are affected.
- **Fix:** Deprecate: warn "best_of is not supported by chat completions; use n" and do not send it; remove in the next minor version.

Sources: F083, F129

### MOD-4: Closed parameter list: no response_format, seed, max_completion_tokens or reasoning controls, and no passthrough

- **Severity:** low | **Effort:** M
- **Location:** `R/chat_completion.R:66-70`
- **Evidence:**
  ```r
  chat_completion <- function(msgs, functions = NULL, function_call = NULL, model = ..., temperature = NULL,
    max_tokens = NULL, n = NULL, stop = NULL, presence_penalty = NULL, frequency_penalty = NULL,
    best_of = NULL, logit_bias = NULL, stream = FALSE, top_p = NULL, user = NULL) {
  ```
- **What happens:** Users cannot request JSON mode or a JSON Schema, a seed, or reasoning controls without editing the package. extract_entities and references_to_bibtex parse free-text CSV/BibTeX that structured outputs would make reliable. Reasoning models reject `max_tokens` in favour of `max_completion_tokens` (documented, not run live), so `OPENAI_MODEL = "o4-mini"` plus `max_tokens` fails, shown only as "Bad Request". Mostly a missing feature.
- **Fix:** Add `response_format`, `seed`, `max_completion_tokens`, `tools`/`tool_choice` and an `extra_body = list()` (or `...`) merged with `utils::modifyList`; use structured outputs in extract_entities.

Sources: F130

### MOD-5: Default model is the legacy gpt-3.5-turbo

- **Severity:** low | **Effort:** S
- **Location:** `R/chat_completion.R:67`
- **Evidence:** `model = Sys.getenv("OPENAI_MODEL", "gpt-3.5-turbo")`
- **What happens:** Every helper defaults to a legacy model that newer small models beat on quality and cost, with a smaller context window. Not a bug today; when it is retired every default call fails, and with CORE-1 the user sees only "HTTP error : Not Found".
- **Fix:** `getOption("openair.model", Sys.getenv("OPENAI_MODEL", <current small model>))` in one internal constant; note it in NEWS.

Sources: F136

### MOD-6: The HTTP layer uses the superseded httr

- **Severity:** nit | **Effort:** M
- **Location:** `R/chat_completion.R:146`
- **Evidence:** `httr::POST(url = API_ENDPOINT, httr::add_headers(...), httr::content_type_json(), body = jsonlite::toJSON(payload, auto_unbox = TRUE))`
- **What happens:** Not a failure in itself. httr2 (installed here) provides `req_timeout`, `req_retry` with Retry-After, `req_error` with body extraction, `req_auth_bearer_token` (redacts the key when a request is printed) and `req_perform_connection` for SSE, which is the route to fixing CORE-1, CORE-5, CORE-11 and MOD-2 without hand-rolling them.
- **Fix:** Rewrite the transport with httr2 (Imports: httr2 in place of httr; move count_tokens' GET too) using `req_body_json(payload, auto_unbox = TRUE, digits = NA)`.

Sources: F160

## Cross-cutting design

### DESIGN-1: The same ~30-line request pipeline is copy-pasted into nine helpers, and the copies have drifted

- **Severity:** medium | **Effort:** M
- **Location:** `R/add_roxygen.R`, `R/java_to_r.R:47-81`, `R/nested_to_pipe.R`, `R/python_to_r.R`, `R/refactor.R`, `R/references_to_bibtex.R`, `R/r_to_python.R`, `R/write_test.R`, `R/extract_entities.R`
- **Evidence:** Grep for the boilerplate lines ("Hold on tight", `usage(resp)$total_tokens`, `cli_inform(info_token)`, `sprintf(fmt =`, `== "character string"`) matches 5 times in each of eight helpers and 4 times in extract_entities.
- **What happens:** read input -> sprintf template -> announce -> chat_completion -> usage -> messages_content -> clean_output -> validate -> literal or file output is repeated inline. Many helper defects exist once per copy (no NULL check, CORE-1; tag leak, TEXT-1; silent overwrite, HELP-8; no finish_reason check, HELP-9; crash on empty input, HELP-15; usage abort, HELP-17), and the copies already differ: java_to_r strips `^[Jj]ava`, python_to_r strips `^python` and has an extra `is.null(py$file)` branch (lines 80-93), nested_to_pipe uses a `-pipe.R` suffix, and python_to_r fills the wrong template (HELP-1). Fixing nine copies one by one will keep them diverging; this is the structural root cause, not a separate bug.
- **Fix:** An internal `run_template(template_name, input, ..., validate = NULL, out_ext = NULL, out_suffix = "")` holding the shared steps (NULL and finish_reason checks, fence stripping, size check, no-overwrite writing), each helper reduced to one call, and one mocked test per helper.

Sources: F082

### DESIGN-2: Helpers disagree on return values and side effects for file input

- **Severity:** low | **Effort:** M
- **Location:** `R/java_to_r.R:76`, `R/refactor.R:73`, `R/add_roxygen.R:55`, `R/python_to_r.R:90`, `R/write_test.R:61`, `R/extract_entities.R:67`
- **Evidence:**
  ```r
  message(output); return(output)          # java_to_r.R:76, the only converter that prints
  cat(output, file = filename)             # add_roxygen.R:55, overwrites the input
  writeLines(output, output_file)          # python_to_r.R:90, sibling file
  file.edit(filename)                      # write_test.R:61, opens an editor
  ```
- **What happens:** The same call shape `fun(path)` modifies the input in place (refactor, add_roxygen), writes a sibling (converters, nested_to_pipe, write_test), opens an editor (write_test) or never writes (extract_entities). A user who learned that `nested_to_pipe("f.R")` writes `f-pipe.R` expects the same of `refactor("f.R")` and loses the original (HELP-3).
- **Fix:** One signature for all file-writing helpers (`output_file = <derived sibling>, overwrite = FALSE`), return the output path invisibly for file input, drop `message(output)`, gate editors behind `open = interactive()`.

Sources: F098

### DESIGN-3: Internal plumbing is exported, with duplicate and generically named entry points

- **Severity:** low | **Effort:** M
- **Location:** `NAMESPACE:3` onwards, `R/start_chat.R:32`
- **Evidence:** 48 exported functions include clean_output, replace_file_extension, extract_blocks, extract_blocks_content, extract_r_code, contains_r_func, contains_roxygen, df_to_csv, split_text, read_text_batches, initialize_messages.
- **What happens:** Helpers that exist to serve the converters are public API, so every fix in TEXT-1, TEXT-2 and TEXT-4 changes exported behaviour that users may rely on. df_to_csv, split_text and contains_roxygen have no caller in `R/`. `start_chat()` is `set_chatlog()` plus an optional `View()`. The accessors use generic names: `id` is also exported by plyr (checked), so with plyr attached later `id(resp)` dispatches to the wrong function; `object`, `model` and `usage` are common variable names.
- **Fix:** Before the next release mark the plumbing `@keywords internal` and stop exporting it (or soft-deprecate with lifecycle), merge start_chat/set_chatlog, and consider prefixed accessors (`response_id()`, ...) with the old names deprecated.

Sources: F143

### DESIGN-4: Inconsistent argument names, a misspelled file name, and dead locals

- **Severity:** nit | **Effort:** S
- **Location:** `R/is_chaglog.R`, `R/chat_completion.R:88-91`, `R/chat.R:51,55`, `R/edit_code.R:41,45`, `R/write_code.R:38,42`, `R/python_to_r.R:81-93`
- **Evidence:**
  ```r
  chatlog_id <- msgs@chatlog_id ... chatlog_id <- "No chat session id"   # chat_completion.R:88-91, never used
  cl <- start_chat(chatlog_id = chatlog_id)                              # chat.R:51, cl never used
  ```
- **What happens:** The nine helpers use six names for their input (`py`, `r`, `java`, `references`, `text`, `file`, plus `filename`), and `file` in add_roxygen/write_test also accepts a code string, so `add_roxygen(code = x)` gives "unused argument". `is_chatlog()` lives in `R/is_chaglog.R`. codetools reports dead `cl` locals in edit_code() and write_code() as well as chat(); `chatlog_id` in chat_completion() is computed and discarded. Twelve lines of python_to_r.R are padded with trailing spaces to 199 characters. There is no `.lintr` or styler configuration.
- **Fix:** Standardise on one input argument (e.g. `input`, old names deprecated); rename the file; drop only the `cl <-` assignments (keep the `start_chat()`/`get_chatlog()` calls, which register the log); remove the dead `chatlog_id` or attach it to the response; add lintr to CI.

Sources: F148, F161

## Strengths worth preserving

These came out of the reviewers' notes and should survive any rewrite.

- **One HTTP call site.** Every request goes through `chat_completion()`. The error contract (CORE-1), timeouts and retries (MOD-2) and parameter fixes (CORE-5, MOD-1, MOD-3) each need one change, and a mocked `httr::POST` covers the whole transport in tests.
- **Package-private chat state.** Chatlogs live in `OpenAIR_env`, not the global environment, which keeps the state API (set/get/add/clear) testable in isolation.
- **Mock-friendly accessors.** `local_mocked_bindings(chat_completion = ...)` worked with `pkgload::load_all` and no code changes; with a fixture from `jsonlite::fromJSON(<canned JSON>, simplifyVector = TRUE)`, `chat()` correctly appends system, user and assistant rows.
- **Consistent helper pipeline.** read_text -> template -> chat_completion -> clean -> validate has the same shape in every helper (the copies differ in details, DESIGN-1), so a shared `run_template()` is a mechanical extraction. The templates are local copies inside each call, so package data is never mutated.
- **Injection-safe templates.** All 9 templates contain only `%s` (one in the last row; two in `extract_entities_prompt`, matched by two arguments), and user text is always an argument: `sprintf("code: %s end", "x %>% f() 100%")` and a 20,000-character argument are fine.
- **Key hygiene.** The API key is never printed, logged or put in error text; `git log --all -p` shows no `sk-` tokens. Trailing slashes on `OPENAI_BASE_URL` are stripped correctly, and the payload includes only non-NULL parameters.
- **Text utilities that work.** `read_text()` handles CRLF, URLs and multi-line literals; `parse_response()` handles plain, mixed and adjacent fences and CRLF tags; the `count_tokens()` regex tokeniser behaves as its tests intend, including non-ASCII text; `df_to_csv()` is correct for ordinary data frames.
- **Tests that do run are good tests.** read_text, count_tokens, split_text, extract_r_code and clean_output assert exact values, and most use `tempfile()` and clean up. Without a key the suite finishes with no failures (how it skips needs work: TEST-3, TEST-6).
- **Packaging basics.** R CMD check is clean apart from the NOTEs; roxygen output is in sync; all exported functions have `\value`; network-dependent examples are wrapped; all 10 datasets are documented; the LICENSE/LICENSE.md layout matches the CRAN MIT template.

## Appendix A: Check and test details

### A.1 `rcmdcheck --as-cran --no-manual`, R 4.3.3 (verbatim NOTEs)

```
* checking CRAN incoming feasibility ... [10s/18s] NOTE
Maintainer: ‘Ulrich Matter <umatter@protonmail.com>’
Found the following (possibly) invalid URLs:
  URL: https://platform.openai.com/docs/api-reference (moved to https://developers.openai.com/api/reference/overview)
    From: DESCRIPTION
          man/TheOpenAIR-package.Rd
    Status: 200
    Message: OK

* checking for future file timestamps ... NOTE
unable to verify current time

* checking top-level files ... NOTE
Non-standard file/directory found at top level:
  ‘CLAUDE.md’

0 errors | 0 warnings | 3 notes
```

(Status symbols in the final summary line omitted.)

The timestamp NOTE is environmental (no time server reachable from the sandbox), not a package defect.

### A.2 Check with `_R_CHECK_DEPENDS_ONLY_=true` (verbatim)

```
* checking data for non-ASCII characters ... NOTE
  Note: found 1 marked UTF-8 string
...
* checking examples ... ERROR
Running examples in ‘TheOpenAIR-Ex.R’ failed
The error most likely occurred in:

> ### Name: read_text
> ### Title: Convert Text to Tidy-Text Format
> ### Aliases: read_text
>
> ### ** Examples
>
> read_text("Hello, how are you?")
Error in loadNamespace(x) : there is no package called ‘readr’
Calls: read_text ... loadNamespace -> withRestarts -> withOneRestart -> doWithOneRestart
Execution halted
```

### A.3 Offline test run

`testthat::test_local(reporter = "summary", stop_on_failure = FALSE)`, testthat 3.3.2, no key: **FAIL 0 | WARN 2 | SKIP 17 | PASS 51**. In testthat 3e a top-level `skip()` outside `test_that()` ends the file and is reported as "(code run outside of `test_that()`)".

Skips (verbatim from the reporter):

```
1. (code run outside of `test_that()`) ('test-%c%.R:11:3') - Reason: API key not set, skipping test.
2. add_roxygen skips test if API key not set ('test-add_roxygen.R:43:5') - Reason: API key not set, skipping test.
3. (code run outside of `test_that()`) ('test-chat_completion.R:33:3') - Reason: API key not set, skipping test.
4. (code run outside of `test_that()`) ('test-chat.R:10:3') - Reason: API key not set, skipping test.
5. (code run outside of `test_that()`) ('test-extract_blocks.R:48:3') - Reason: API key not set, skipping test.
6. (code run outside of `test_that()`) ('test-extract_entities.R:8:3') - Reason: API key not set, skipping test.
7. (code run outside of `test_that()`) ('test-is_python.R:2:3') - Reason: Python not installed, skipping test.
8. (code run outside of `test_that()`) ('test-messages.R:26:3') - Reason: API key not set, skipping test.
9. add_roxygen skips test if API key not set ('test-nested_to_pipe.R:39:5') - Reason: API key not set, skipping test.
10. (code run outside of `test_that()`) ('test-parse_response.R:42:3') - Reason: API key not set, skipping test.
11. (code run outside of `test_that()`) ('test-python_to_r.R:42:3') - Reason: API key not set, skipping test.
12. (code run outside of `test_that()`) ('test-r_to_python.R:39:3') - Reason: API key not set, skipping test.
13. read_text handles non-existent files correctly ('test-read_text.R:30:1') - Reason: empty test
14. refactor skips test if API key not set ('test-refactor.R:40:5') - Reason: API key not set, skipping test.
15. (code run outside of `test_that()`) ('test-references_to_bibtex.R:18:3') - Reason: API key not set, skipping test.
16. (code run outside of `test_that()`) ('test-regenerate.R:29:3') - Reason: API key not set, skipping test.
17. write_test skips test if API key not set ('test-write_test.R:28:5') - Reason: API key not set, skipping test.
```

Skip 7 is wrong: `/usr/bin/python3` exists; the guard is mis-parenthesised (TEST-3). Both warnings are `test-df_to_csv.R:20`: "The `file` argument of `read_csv()` should use `I()` for literal data as of readr 2.2.0" (TEST-10).

### A.4 Per-file test assessment

| Test file | Offline result | Assessment |
|---|---|---|
| test-clean_output.R | 4 pass | Exact values, but only untagged fences; misses TEXT-1 and TEXT-3. |
| test-count_tokens.R | 7 pass | Exact values, cleans up its temp file. |
| test-df_to_csv.R | 3 pass, 2 warnings | Readr literal-data deprecation and column-spec noise (TEST-10). |
| test-extract_r_code.R | 4 pass | Exact values; does not cover prose lines or dropped continuation lines (TEXT-7). |
| test-extract_roxygen2.R | 2 pass | Vector-input test passes vacuously (TEXT-6). |
| test-is_json.R | 4 pass | Leaks "Empty string provided." to the console (TEST-12). |
| test-is_r.R | 4 pass | Lines 8-9 assert that is_r() executes code (SEC-1). |
| test-is_xml.R | 4 pass | Same console leak as is_json. |
| test-read_text.R | 12 pass, 1 empty | Exact values; non-existent-path test has no expectation (TEST-11); URL branch untested. |
| test-split_text.R | 7 pass | Exact values. |
| test-is_python.R | skipped (wrong guard) | Would pass 6/6 with the guard fixed (TEST-3). |
| test-parse_response.R, test-extract_blocks.R | 0 tests registered | Pure functions behind the key gate; 4/4 and 4/4 pass when run (TEST-2). |
| test-add_roxygen.R, test-write_test.R, test-refactor.R, test-nested_to_pipe.R | skipped | Error-path blocks need no key; 5 expectations pass with `chat_completion` mocked to `stop()` (TEST-2). Misleading names and nesting (TEST-12). nested_to_pipe:25 depends on is_r() evaluating (SEC-1). |
| test-chat_completion.R, test-chat.R, test-%c%.R, test-extract_entities.R | skipped | No `expect_*` at all (TEST-5). |
| test-regenerate.R, test-messages.R | skipped | Live-only; leak chatlog state across files (TEST-7); regenerate asserts only on the response object. |
| test-python_to_r.R | skipped | Evals model output (TEST-4); writes fixtures into tests/testthat (TEST-8); fails live today because of HELP-1. |
| test-r_to_python.R | skipped | Runs model Python under two interpreters; dead NA branches (TEST-4, TEST-9). |
| test-references_to_bibtex.R | skipped | Regex assertion on nondeterministic model output; malformed character class (TEST-12). |
| (none) | - | No test file for java_to_r, edit_code, write_code, replace_file_extension, contains_r_func, contains_roxygen, the chatlog API or the accessors (TEST-1). |

Depending on nondeterministic model output: test-python_to_r.R, test-r_to_python.R, test-references_to_bibtex.R, test-regenerate.R, test-messages.R.

### A.5 Offline function coverage

10 of 48 exported functions executed (about 21%):

- **Executed:** clean_output, count_tokens, df_to_csv, extract_r_code, extract_roxygen2, is_json, is_r, is_xml, read_text, split_text.
- **Never executed offline:** `%c%`, add_roxygen, add_to_chatlog, chat, chat_completion, clear_chatlog, contains_r_func, contains_roxygen, created, edit_code, extract_blocks, extract_blocks_content, extract_entities, get_chatlog, id, initialize_messages, is_chatlog, is_python, java_to_r, messages, messages_content, model, nested_to_pipe, object, openai_api_key, parse_response, python_to_r, r_to_python, read_text_batches, refactor, references_to_bibtex, regenerate, replace_file_extension, set_chatlog, start_chat, usage, write_code, write_test.
- **Also untested (internal):** install_tiktoken, num_tokens, num_tokens_file, print.chatlog. `%>%` is a magrittr re-export.
- **No assertion on their own result anywhere, even with a key** (some run inside the live tests: `test-chat_completion.R` calls id, model, usage, created and object without any expectation, and `test-messages.R` calls get_chatlog only to feed `messages()`): java_to_r, edit_code, write_code, read_text_batches, extract_blocks_content, contains_r_func, contains_roxygen, replace_file_extension, set_chatlog, start_chat, get_chatlog, add_to_chatlog, clear_chatlog, is_chatlog, initialize_messages, id, model, created, object, usage, messages_content, openai_api_key.

### A.6 Not executed during the review

- `num_tokens()` and `num_tokens_file()`: running them would import tiktoken via reticulate and could trigger a Python or Miniconda install. PKG-6 rests on reading the code and the `py_install` signature (reticulate 1.47.0).
- Network behaviour of `is_json()`/`is_xml()`/`count_tokens()` on URLs, OpenAI's response to `best_of`, `annotations` and `max_tokens` on reasoning models: inferred from documentation, flagged as such in TEXT-10, TEXT-12, CORE-4, MOD-3 and MOD-4.

## Appendix B: Finding-to-issue mapping

Every verified finding F001-F162, the reviewer dimension that raised it, the severity after verification, and the issue it was merged into.

| Finding | Dimension | Verified severity | Verdict | Issue |
|---|---|---|---|---|
| F001 | helpers | critical | confirmed | [SEC-1](#sec-1-is_r-validates-code-by-eval-ing-it-so-user-scripts-and-model-output-run-in-the-r-session) |
| F002 | text-utils | critical | confirmed | [SEC-1](#sec-1-is_r-validates-code-by-eval-ing-it-so-user-scripts-and-model-output-run-in-the-r-session) |
| F003 | security-modern | critical | confirmed | [SEC-1](#sec-1-is_r-validates-code-by-eval-ing-it-so-user-scripts-and-model-output-run-in-the-r-session) |
| F004 | core-api | high | confirmed | [CORE-1](#core-1-chat_completion-swallows-http-and-network-errors-invisible-null-blank-status-code-api-error-body-discarded) |
| F005 | core-api | high | confirmed | [CORE-2](#core-2-regenerate-deletes-the-last-message-before-the-request-every-failure-destroys-more-history) |
| F006 | helpers | high | confirmed | [HELP-1](#help-1-python_to_r-sends-the-r-to-python-template-so-the-model-is-asked-to-translate-in-the-wrong-direction) |
| F007 | helpers | high | confirmed | [HELP-3](#help-3-refactor-overwrites-the-source-file-and-appends-the-old-code-uncommented-so-the-old-version-stays-live) |
| F008 | helpers | high | confirmed | [HELP-4](#help-4-write_code-truncates-an-existing-file-before-anything-else-outside-rstudio-it-then-errors-leaving-the-file-empty) |
| F009 | helpers | high | confirmed | [TEXT-1](#text-1-clean_output-keeps-the-fence-language-tag-and-deletes-every-word-brace-group-corrupting-converted-code-and-bibtex) |
| F010 | helpers | high | confirmed | [TEXT-1](#text-1-clean_output-keeps-the-fence-language-tag-and-deletes-every-word-brace-group-corrupting-converted-code-and-bibtex) |
| F011 | helpers | high | confirmed | [HELP-5](#help-5-write_test-writes-the-raw-reply-including-its-code-fences-so-the-generated-test-file-does-not-parse) |
| F012 | helpers | high | confirmed | [HELP-6](#help-6-extract_entitiesbatch_size--sends-batch-1-with-every-request-later-batches-are-never-processed) |
| F013 | helpers | high | confirmed | [HELP-7](#help-7-write_codeedit_code-hard-require-rstudio-which-the-docs-never-mention) |
| F014 | helpers | high | confirmed | [SEC-1](#sec-1-is_r-validates-code-by-eval-ing-it-so-user-scripts-and-model-output-run-in-the-r-session) |
| F015 | text-utils | high | confirmed | [TEXT-1](#text-1-clean_output-keeps-the-fence-language-tag-and-deletes-every-word-brace-group-corrupting-converted-code-and-bibtex) |
| F016 | text-utils | high | confirmed | [TEXT-2](#text-2-replace_file_extension-returns-the-input-path-when-there-is-no-extension-and-cuts-at-dots-in-parent-directories) |
| F017 | text-utils | high | confirmed | [SEC-2](#sec-2-is_python-runs-model-generated-python-under-each-interpreter-found-with-the-api-key-in-its-environment) |
| F018 | text-utils | high | confirmed | [TEXT-5](#text-5-read_text_batches-errors-on-single-line-literal-text-and-its-batch_indexline-columns-are-wrong) |
| F019 | packaging | high | confirmed | [HELP-2](#help-2-prompt-templates-shipped-as-lazydata-are-not-found-via--and-can-be-shadowed-by-user-objects) |
| F020 | packaging | high | confirmed | [SEC-1](#sec-1-is_r-validates-code-by-eval-ing-it-so-user-scripts-and-model-output-run-in-the-r-session) |
| F021 | packaging | high | confirmed | [PKG-1](#pkg-1-runtime-dependencies-dplyr-readr-jsonlite-and-lubridate-are-only-in-suggests-chat-read_text-and-every-helper-fail-on-a-default-install) |
| F022 | packaging | high | confirmed | [HELP-1](#help-1-python_to_r-sends-the-r-to-python-template-so-the-model-is-asked-to-translate-in-the-wrong-direction) |
| F023 | tests | high | confirmed | [TEST-1](#test-1-no-offline-mocked-tests-for-chat_completion-chat-state-or-any-template-helper-38-of-48-exports-never-run-offline) |
| F024 | tests | high | confirmed | [TEXT-1](#text-1-clean_output-keeps-the-fence-language-tag-and-deletes-every-word-brace-group-corrupting-converted-code-and-bibtex) |
| F025 | security-modern | high | confirmed | [SEC-2](#sec-2-is_python-runs-model-generated-python-under-each-interpreter-found-with-the-api-key-in-its-environment) |
| F026 | security-modern | high | confirmed | [HELP-3](#help-3-refactor-overwrites-the-source-file-and-appends-the-old-code-uncommented-so-the-old-version-stays-live) |
| F027 | security-modern | high | confirmed | [HELP-4](#help-4-write_code-truncates-an-existing-file-before-anything-else-outside-rstudio-it-then-errors-leaving-the-file-empty) |
| F028 | security-modern | high | confirmed | [CORE-1](#core-1-chat_completion-swallows-http-and-network-errors-invisible-null-blank-status-code-api-error-body-discarded) |
| F029 | critic | high | confirmed | [SEC-3](#sec-3-chat-passes-model-replies-to-clicli_text-as-a-glue-template-so-expr-in-a-reply-is-executed) |
| F030 | core-api | medium | confirmed | [CORE-3](#core-3-chat-commits-the-user-turn-before-the-request-and-never-rolls-back-on-failure) |
| F031 | core-api | medium | confirmed | [CORE-7](#core-7-add_to_chatlog-chatlog-branch-errors-without-an-id-and-with-an-id-duplicates-the-source-log-over-the-target) |
| F032 | core-api | medium | confirmed | [CORE-5](#core-5-documented-logit_bias-and-stream-arguments-are-accepted-but-never-sent) |
| F033 | core-api | medium | partially confirmed | [MOD-1](#mod-1-functions-is-restricted-to-two-hard-coded--0613-snapshots-function_call-is-silently-dropped-no-tools-support) |
| F034 | core-api | medium | confirmed | [CORE-4](#core-4-chat-stores-the-raw-response-message-frame-extra-fields-are-replayed-to-the-api-and-null-content-crashes-rendering) |
| F035 | core-api | medium | confirmed | [CORE-4](#core-4-chat-stores-the-raw-response-message-frame-extra-fields-are-replayed-to-the-api-and-null-content-crashes-rendering) |
| F036 | core-api | medium | confirmed | [CORE-6](#core-6-n--1-writes-every-choice-into-the-log-as-consecutive-assistant-turns-and-crashes-console-rendering) |
| F037 | core-api | medium | confirmed | [CORE-9](#core-9-custom-chatlog-print-method-is-dead-code-registered-on-a-non-exported-s4-print-generic-instead-of-show) |
| F038 | core-api | medium | confirmed | [CORE-8](#core-8-auto-generated-chatlog-ids-have-1-second-resolution-logs-created-in-the-same-second-overwrite-each-other) |
| F039 | core-api | medium | confirmed | [TEST-1](#test-1-no-offline-mocked-tests-for-chat_completion-chat-state-or-any-template-helper-38-of-48-exports-never-run-offline) |
| F040 | helpers | medium | partially confirmed | [HELP-11](#help-11-edit_codes-unfenced-reply-fallback-can-write-a-mangled-subset-of-lines-over-the-users-file) |
| F041 | helpers | medium | confirmed | [HELP-12](#help-12-write_test-names-and-places-the-file-where-testthat-never-finds-it-and-inside-r-where-it-becomes-package-code) |
| F042 | helpers | medium | confirmed | [HELP-13](#help-13-extract_entities-parses-the-raw-reply-with-read_csv-fenced-replies-give-garbage-one-line-replies-are-read-as-a-file-path-or-url) |
| F043 | helpers | medium | partially confirmed | [HELP-14](#help-14-write_codeedit_code-never-store-the-assistant-reply-so-the-session-history-has-only-user-turns) |
| F044 | helpers | medium | confirmed | [TEXT-3](#text-3-clean_output-returns-a-character-vector-when-a-reply-has-several-fenced-blocks-is_r-then-errors-after-the-paid-call) |
| F045 | helpers | medium | confirmed | [HELP-15](#help-15-converters-validate-their-input-only-after-the-paid-api-call-an-empty-input-file-crashes-afterwards) |
| F046 | helpers | medium | confirmed | [CORE-1](#core-1-chat_completion-swallows-http-and-network-errors-invisible-null-blank-status-code-api-error-body-discarded) |
| F047 | helpers | medium | confirmed | [HELP-8](#help-8-file-writing-helpers-overwrite-existing-files-without-a-check-and-write-output-that-already-failed-validation) |
| F048 | helpers | medium | confirmed | [HELP-16](#help-16-add_roxygen-prepends-all-docs-above-the-first-function-duplicates-existing-docs-and-reports-success-when-nothing-was-extracted) |
| F049 | helpers | medium | confirmed | [TEXT-4](#text-4-contains_r_func-the-regex-rejects-common-definitions-and-the-parse-check-is-dead-code) |
| F050 | text-utils | medium | confirmed | [TEXT-4](#text-4-contains_r_func-the-regex-rejects-common-definitions-and-the-parse-check-is-dead-code) |
| F051 | text-utils | medium | confirmed | [TEXT-4](#text-4-contains_r_func-the-regex-rejects-common-definitions-and-the-parse-check-is-dead-code) |
| F052 | text-utils | medium | confirmed | [TEXT-3](#text-3-clean_output-returns-a-character-vector-when-a-reply-has-several-fenced-blocks-is_r-then-errors-after-the-paid-call) |
| F053 | text-utils | medium | confirmed | [TEXT-6](#text-6-extract_roxygen2-keeps-only-the-first-element-of-a-vector-its-own-documented-example-returns-1-of-3-lines) |
| F054 | text-utils | medium | confirmed | [TEXT-7](#text-7-extract_r_code-keeps-prose-lines-containing--or--and-drops-continuation-lines-of-real-code) |
| F055 | text-utils | medium | confirmed | [TEXT-8](#text-8-read_text-a-one-word-literal-that-names-a-file-is-silently-read-as-that-file-a-directory-name-errors-and-a-mistyped-path-is-sent-as-text) |
| F056 | text-utils | medium | confirmed | [TEXT-9](#text-9-vectors-of-length--1-and-na-crash-the-text-utilities-or-are-silently-truncated-to-the-first-element) |
| F057 | text-utils | medium | confirmed | [TEST-3](#test-3-test-is_pythonrs-skip-condition-is-mis-parenthesised-so-the-file-is-skipped-on-python3-only-systems) |
| F058 | text-utils | medium | confirmed | [TEST-2](#test-2-network-free-tests-are-hidden-behind-the-api-key-gate) |
| F059 | text-utils | medium | confirmed | [PKG-1](#pkg-1-runtime-dependencies-dplyr-readr-jsonlite-and-lubridate-are-only-in-suggests-chat-read_text-and-every-helper-fail-on-a-default-install) |
| F060 | packaging | medium | confirmed | [PKG-2](#pkg-2-claudemd-is-not-build-ignored-r-cmd-check-note-and-pkgdown-would-publish-it-as-claudehtml) |
| F061 | packaging | medium | confirmed | [MOD-1](#mod-1-functions-is-restricted-to-two-hard-coded--0613-snapshots-function_call-is-silently-dropped-no-tools-support) |
| F062 | packaging | medium | confirmed | [PKG-4](#pkg-4-runnable-examples-pass-the-message-text-as-initial_role) |
| F063 | packaging | medium | confirmed | [PKG-3](#pkg-3-return-sections-disagree-with-what-the-functions-return) |
| F064 | tests | medium | confirmed | [TEST-3](#test-3-test-is_pythonrs-skip-condition-is-mis-parenthesised-so-the-file-is-skipped-on-python3-only-systems) |
| F065 | tests | medium | confirmed | [TEST-2](#test-2-network-free-tests-are-hidden-behind-the-api-key-gate) |
| F066 | tests | medium | confirmed | [TEST-2](#test-2-network-free-tests-are-hidden-behind-the-api-key-gate) |
| F067 | tests | medium | confirmed | [TEST-1](#test-1-no-offline-mocked-tests-for-chat_completion-chat-state-or-any-template-helper-38-of-48-exports-never-run-offline) |
| F068 | tests | medium | confirmed | [TEXT-2](#text-2-replace_file_extension-returns-the-input-path-when-there-is-no-extension-and-cuts-at-dots-in-parent-directories) |
| F069 | tests | medium | confirmed | [TEXT-4](#text-4-contains_r_func-the-regex-rejects-common-definitions-and-the-parse-check-is-dead-code) |
| F070 | tests | medium | confirmed | [TEST-4](#test-4-live-tests-eval-model-generated-r-and-run-model-generated-python) |
| F071 | tests | medium | confirmed | [SEC-1](#sec-1-is_r-validates-code-by-eval-ing-it-so-user-scripts-and-model-output-run-in-the-r-session) |
| F072 | security-modern | medium | confirmed | [CORE-5](#core-5-documented-logit_bias-and-stream-arguments-are-accepted-but-never-sent) |
| F073 | security-modern | medium | partially confirmed | [TEXT-2](#text-2-replace_file_extension-returns-the-input-path-when-there-is-no-extension-and-cuts-at-dots-in-parent-directories) |
| F074 | security-modern | medium | confirmed | [HELP-8](#help-8-file-writing-helpers-overwrite-existing-files-without-a-check-and-write-output-that-already-failed-validation) |
| F075 | security-modern | medium | confirmed | [CORE-3](#core-3-chat-commits-the-user-turn-before-the-request-and-never-rolls-back-on-failure) |
| F076 | security-modern | medium | partially confirmed | [MOD-2](#mod-2-no-request-timeout-and-no-retry-or-backoff-on-4295xx) |
| F077 | security-modern | medium | confirmed | [MOD-1](#mod-1-functions-is-restricted-to-two-hard-coded--0613-snapshots-function_call-is-silently-dropped-no-tools-support) |
| F078 | security-modern | medium | partially confirmed | [CORE-4](#core-4-chat-stores-the-raw-response-message-frame-extra-fields-are-replayed-to-the-api-and-null-content-crashes-rendering) |
| F079 | security-modern | medium | confirmed | [TEST-4](#test-4-live-tests-eval-model-generated-r-and-run-model-generated-python) |
| F080 | critic | medium | confirmed | [HELP-9](#help-9-finish_reason-is-never-checked-truncated-or-filtered-replies-are-written-to-disk-as-finished-results) |
| F081 | critic | medium | confirmed | [HELP-10](#help-10-write_codeedit_code-share-one-default-session-across-all-files-so-earlier-files-are-re-sent-with-every-later-edit) |
| F082 | critic | medium | confirmed | [DESIGN-1](#design-1-the-same-30-line-request-pipeline-is-copy-pasted-into-nine-helpers-and-the-copies-have-drifted) |
| F083 | core-api | low | partially confirmed | [MOD-3](#mod-3-best_of-is-sent-to-the-chat-endpoint-which-does-not-accept-it) |
| F084 | core-api | low | partially confirmed | [MOD-2](#mod-2-no-request-timeout-and-no-retry-or-backoff-on-4295xx) |
| F085 | core-api | low | confirmed | [SEC-5](#sec-5-api-key-check-and-ux-error-names-a-non-existent-api_key-argument-scripts-are-encouraged-to-hold-literal-keys) |
| F086 | core-api | low | confirmed | [PKG-4](#pkg-4-runnable-examples-pass-the-message-text-as-initial_role) |
| F087 | core-api | low | confirmed | [PKG-5](#pkg-5-dontrun-examples-call-functions-and-arguments-that-do-not-exist) |
| F088 | core-api | low | confirmed | [PKG-3](#pkg-3-return-sections-disagree-with-what-the-functions-return) |
| F089 | core-api | low | confirmed | [CORE-14](#core-14-error-messages-that-mis-describe-the-check-or-the-valid-options) |
| F090 | core-api | low | confirmed | [CORE-13](#core-13-created-needs-lubridate-suggests-only-and-rejects-non-integer-timestamps) |
| F091 | core-api | low | confirmed | [CORE-10](#core-10-get_chatlog-gives-a-raw-base-error-for-unknown-ids-clear_chatlog-fabricates-an-na-row-on-empty-logs) |
| F092 | core-api | low | confirmed | [CORE-11](#core-11-numeric-parameters-are-rounded-to-4-significant-digits-on-the-wire) |
| F093 | core-api | low | confirmed | [CORE-12](#core-12-chat_completion-sends-msgs-without-validating-its-structure) |
| F094 | helpers | low | confirmed | [HELP-15](#help-15-converters-validate-their-input-only-after-the-paid-api-call-an-empty-input-file-crashes-afterwards) |
| F095 | helpers | low | confirmed | [PKG-5](#pkg-5-dontrun-examples-call-functions-and-arguments-that-do-not-exist) |
| F096 | helpers | low | confirmed | [PKG-3](#pkg-3-return-sections-disagree-with-what-the-functions-return) |
| F097 | helpers | low | confirmed | [PKG-1](#pkg-1-runtime-dependencies-dplyr-readr-jsonlite-and-lubridate-are-only-in-suggests-chat-read_text-and-every-helper-fail-on-a-default-install) |
| F098 | helpers | low | confirmed | [DESIGN-2](#design-2-helpers-disagree-on-return-values-and-side-effects-for-file-input) |
| F099 | helpers | low | confirmed | [TEST-5](#test-5-live-api-tests-contain-no-expectations-at-all) |
| F100 | text-utils | low | partially confirmed | [TEXT-10](#text-10-is_jsonis_xml-treat-file-paths-and-urls-as-content-and-is_xmls-documented-example-result-is-wrong) |
| F101 | text-utils | low | confirmed | [TEXT-11](#text-11-split_text-returns-a-list-doc-says-character-vector-and-emits-empty-chunks-for-leadingtrailing-whitespace) |
| F102 | text-utils | low | confirmed | [PKG-6](#pkg-6-tiktoken-token-counters-are-unexported-dead-code-yet-reticulate-is-a-hard-whole-namespace-import-with-configreticulate) |
| F103 | text-utils | low | partially confirmed | [TEXT-12](#text-12-count_tokens-counts-a-urls-error-page-has-no-timeout-and-counts-na-as-one-token) |
| F104 | text-utils | low | confirmed | [TEXT-13](#text-13-fence-parsing-in-parse_responseclean_output-breaks-on-backticks-inside-code-4-backtick-fences-and-rmd-chunk-headers) |
| F105 | text-utils | low | confirmed | [TEXT-14](#text-14-the-validation-predicates-have-inconsistent-contracts-for-empty-whitespace-crlf-and-non-character-input) |
| F106 | packaging | low | partially confirmed | [PKG-6](#pkg-6-tiktoken-token-counters-are-unexported-dead-code-yet-reticulate-is-a-hard-whole-namespace-import-with-configreticulate) |
| F107 | packaging | low | confirmed | [PKG-5](#pkg-5-dontrun-examples-call-functions-and-arguments-that-do-not-exist) |
| F108 | packaging | low | confirmed | [PKG-12](#pkg-12-the-websites-code-of-conduct-link-404s-and-the-menu-key-in-_pkgdownyml-is-ignored) |
| F109 | packaging | low | confirmed | [PKG-11](#pkg-11-description-url-uses-http-lacks-the-github-repo-and-bugreports-and-check_pkgdown-fails) |
| F110 | packaging | low | confirmed | [PKG-10](#pkg-10-cran-incoming-note-the-api-reference-url-in-description-has-moved) |
| F111 | packaging | low | confirmed | [PKG-9](#pkg-9-ci-runs-one-identical-check-twice-on-ubuntu-latestrelease-only) |
| F112 | packaging | low | partially confirmed | [HELP-19](#help-19-rdatar-documents-refactor_prompt-under-the-wrong-name-write_test_prompt-is-a-datatable-the-s-contract-is-undocumented) |
| F113 | packaging | low | confirmed | [PKG-14](#pkg-14-expected-output-comments-and-descriptions-in-runnable-examples-are-wrong) |
| F114 | packaging | low | confirmed | [PKG-13](#pkg-13-dontrun-wraps-examples-that-are-offline-and-fast-install_tiktoken-has-no-value) |
| F115 | packaging | low | confirmed | [PKG-8](#pkg-8-readme-and-indexmd-are-out-of-date-and-have-drifted-apart-model-configuration-is-undocumented) |
| F116 | packaging | low | confirmed | [PKG-15](#pkg-15-unused-suggests-and-heavy-hard-imports-for-one-line-uses) |
| F117 | packaging | low | confirmed | [PKG-16](#pkg-16-no-newsmd-although-the-version-moved-past-the-cran-release-with-user-visible-changes) |
| F118 | packaging | low | confirmed | [PKG-17](#pkg-17-shipped-data-contains-a-marked-utf-8-string) |
| F119 | tests | low | confirmed | [TEST-5](#test-5-live-api-tests-contain-no-expectations-at-all) |
| F120 | tests | low | partially confirmed | [SEC-1](#sec-1-is_r-validates-code-by-eval-ing-it-so-user-scripts-and-model-output-run-in-the-r-session) |
| F121 | tests | low | partially confirmed | [TEST-8](#test-8-test-python_to_rr-writes-fixtures-into-teststestthat-and-cleans-up-at-top-level) |
| F122 | tests | low | confirmed | [TEST-7](#test-7-live-chat-tests-share-and-leak-global-chatlog-state-across-files) |
| F123 | tests | low | confirmed | [CORE-7](#core-7-add_to_chatlog-chatlog-branch-errors-without-an-id-and-with-an-id-duplicates-the-source-log-over-the-target) |
| F124 | tests | low | confirmed | [TEST-9](#test-9-test-r_to_pythonrs-exit-code-logic-and-shared-stdout-file-only-work-by-accident-temp-files-leak) |
| F125 | tests | low | partially confirmed | [TEST-6](#test-6-the-api-key-gate-is-inconsistent-uses-top-level-skip-and-bills-any-developer-who-has-a-key) |
| F126 | tests | low | confirmed | [TEST-10](#test-10-test-df_to_csvr-produces-the-runs-only-two-warnings-plus-column-spec-noise) |
| F127 | tests | low | confirmed | [TEST-11](#test-11-test-read_textr-has-an-empty-test-for-non-existent-paths) |
| F128 | tests | low | confirmed | [TEXT-6](#text-6-extract_roxygen2-keeps-only-the-first-element-of-a-vector-its-own-documented-example-returns-1-of-3-lines) |
| F129 | security-modern | low | confirmed | [MOD-3](#mod-3-best_of-is-sent-to-the-chat-endpoint-which-does-not-accept-it) |
| F130 | security-modern | low | partially confirmed | [MOD-4](#mod-4-closed-parameter-list-no-response_format-seed-max_completion_tokens-or-reasoning-controls-and-no-passthrough) |
| F131 | security-modern | low | partially confirmed | [HELP-7](#help-7-write_codeedit_code-hard-require-rstudio-which-the-docs-never-mention) |
| F132 | security-modern | low | confirmed | [TEXT-4](#text-4-contains_r_func-the-regex-rejects-common-definitions-and-the-parse-check-is-dead-code) |
| F133 | security-modern | low | partially confirmed | [HELP-13](#help-13-extract_entities-parses-the-raw-reply-with-read_csv-fenced-replies-give-garbage-one-line-replies-are-read-as-a-file-path-or-url) |
| F134 | security-modern | low | confirmed | [SEC-4](#sec-4-openai_base_url--openai_model-handling-empty-values-and-full-endpoint-urls-build-broken-requests-key-required-even-for-local-servers) |
| F135 | security-modern | low | confirmed | [SEC-5](#sec-5-api-key-check-and-ux-error-names-a-non-existent-api_key-argument-scripts-are-encouraged-to-hold-literal-keys) |
| F136 | security-modern | low | confirmed | [MOD-5](#mod-5-default-model-is-the-legacy-gpt-35-turbo) |
| F137 | security-modern | low | confirmed | [PKG-6](#pkg-6-tiktoken-token-counters-are-unexported-dead-code-yet-reticulate-is-a-hard-whole-namespace-import-with-configreticulate) |
| F138 | critic | low | confirmed | [PKG-7](#pkg-7-roxygen-comments-use-markdown-but-markdown-is-not-enabled-so-help-pages-show-literal---and-backticks) |
| F139 | critic | low | confirmed | [HELP-17](#help-17-helpers-abort-after-the-paid-call-when-the-response-has-no-usage-block-only-to-print-a-token-count) |
| F140 | critic | low | partially confirmed | [HELP-18](#help-18-only-nested_to_pipe-has-an-input-size-guard-and-it-counts-regex-words-rather-than-model-tokens) |
| F141 | critic | low | partially confirmed | [PKG-18](#pkg-18-insttext-ships-385-kb-of-fixtures-that-nothing-uses-gitignore-lists-a-tracked-file) |
| F142 | critic | low | confirmed | [CORE-15](#core-15-regenerate-prints-the-reply-through-message-unlike-chat-and-returns-null) |
| F143 | critic | low | confirmed | [DESIGN-3](#design-3-internal-plumbing-is-exported-with-duplicate-and-generically-named-entry-points) |
| F144 | critic | low | confirmed | [PKG-9](#pkg-9-ci-runs-one-identical-check-twice-on-ubuntu-latestrelease-only) |
| F145 | core-api | nit | partially confirmed | [SEC-4](#sec-4-openai_base_url--openai_model-handling-empty-values-and-full-endpoint-urls-build-broken-requests-key-required-even-for-local-servers) |
| F146 | core-api | nit | confirmed | [CORE-16](#core-16-c-docs-claim-a-default-output-the-operator-cannot-pass-chatlog_id-or-chat_completion-options) |
| F147 | core-api | nit | confirmed | [CORE-17](#core-17-is_chatlog-compares-the-class-name-and-rejects-subclasses) |
| F148 | core-api | nit | confirmed | [DESIGN-4](#design-4-inconsistent-argument-names-a-misspelled-file-name-and-dead-locals) |
| F149 | helpers | nit | confirmed | [HELP-20](#help-20-nested_to_pipe_prompt-few-shot-turn-contains-the-html-escaped-pipe-gt) |
| F150 | helpers | nit | confirmed | [HELP-19](#help-19-rdatar-documents-refactor_prompt-under-the-wrong-name-write_test_prompt-is-a-datatable-the-s-contract-is-undocumented) |
| F151 | helpers | nit | confirmed | [HELP-21](#help-21-stale-comments-and-doc-claims-in-helpers) |
| F152 | helpers | nit | confirmed | [HELP-22](#help-22-df_to_csv-round-trips-through-a-temp-file-that-leaks-on-error) |
| F153 | text-utils | nit | confirmed | [TEXT-15](#text-15-extract_blocks-errors-on-blocks-without-type-and-on-a-vector-block_type) |
| F154 | text-utils | nit | confirmed | [TEXT-14](#text-14-the-validation-predicates-have-inconsistent-contracts-for-empty-whitespace-crlf-and-non-character-input) |
| F155 | packaging | nit | partially confirmed | [PKG-19](#pkg-19-outdated-github-actions-and-a-personal-token-for-the-pkgdown-deploy) |
| F156 | packaging | nit | confirmed | [PKG-20](#pkg-20-depends-r--210-understates-the-real-minimum-r-version) |
| F157 | packaging | nit | partially confirmed | [CORE-9](#core-9-custom-chatlog-print-method-is-dead-code-registered-on-a-non-exported-s4-print-generic-instead-of-show) |
| F158 | packaging | nit | confirmed | [PKG-18](#pkg-18-insttext-ships-385-kb-of-fixtures-that-nothing-uses-gitignore-lists-a-tracked-file) |
| F159 | tests | nit | confirmed | [TEST-12](#test-12-nested-test_that-blocks-noisy-output-and-a-misleading-test-name) |
| F160 | security-modern | nit | confirmed | [MOD-6](#mod-6-the-http-layer-uses-the-superseded-httr) |
| F161 | critic | nit | confirmed | [DESIGN-4](#design-4-inconsistent-argument-names-a-misspelled-file-name-and-dead-locals) |
| F162 | critic | nit | partially confirmed | [PKG-21](#pkg-21-an-llm-written-political-essay-is-exported-as-package-data-used-only-by-one-assertion-free-live-test) |

## Appendix C: Refuted finding

**Claim:** "test-python_to_r.R removes files at top level and writes into the tests directory" (`tests/testthat/test-python_to_r.R`), i.e. the unconditional `file.remove("test_python_code.py", "test_python_code.R")` at line 46 runs on every offline test run and emits "cannot remove file" warnings.

**Why it was refuted:** The verifier ran a scratch copy with `testthat::test_file()` and no key. The top-level `skip()` at line 42 aborts the rest of the file, so the `file.remove()` at line 46 never runs offline and no warnings appear. With a key, a failing expectation inside `test_that()` does not abort the file, so the top-level cleanup still runs. The surviving part of the concern (fixtures written into the source tree, cleanup outside `test_that()`) is kept as TEST-8. F121's verifier made the same correction. F079 (TEST-4) also says line 46 warns on every offline run, and its verifier let that stand; the refutation and F121's correction show that part is wrong, so TEST-4 does not repeat it.
