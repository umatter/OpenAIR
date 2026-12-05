## R CMD check results

0 errors | 0 warnings | 0 notes on win-builder (R-devel and R-release) and on
the GitHub Actions platforms below.

Locally (`R CMD check --as-cran` on the built tarball, with
`_R_CHECK_CRAN_INCOMING_REMOTE_=true`): 0 errors | 0 warnings | 2 notes. Both
come from the local machine, not from the package:

* `checking for future file timestamps ... NOTE: unable to verify current
  time`: the time server could not be reached from this machine.
* `checking HTML version of manual ... NOTE: Skipping checking HTML
  validation: no command 'tidy' found`: HTML Tidy is not installed locally.

The incoming feasibility check reports only the maintainer
(Ulrich Matter <umatter@protonmail.com>, unchanged since 0.1.0).

## Test environments

* local: Pop!_OS 24.04 LTS (Ubuntu 24.04 base, x86_64), R 4.3.3, `--as-cran`
* GitHub Actions (`--as-cran --no-manual`, main at 148f511), Status: OK on
  all five:
  * macOS Tahoe 26.7.2 (aarch64), R 4.6.2
  * Windows Server 2025 (runner image windows-2025-vs2026; R reports
    "Windows Server 2022 x64 (build 26100)"), x86_64, ucrt, R 4.6.2
  * Ubuntu 26.04 (x86_64), R-devel (2026-12-03 r91024)
  * Ubuntu 26.04 (x86_64), R 4.6.2
  * Ubuntu 26.04 (x86_64), R 4.5.3
  The same five jobs pass on the release commit (main at df45cd7).
* win-builder (`--as-cran`), Windows Server 2022 x64 (build 20348), x86_64,
  ucrt, Status: OK (0 errors | 0 warnings | 0 notes, incoming feasibility
  OK) on both:
  * R-devel (2026-11-17 r90926 ucrt)
  * R 4.6.2 (2026-10-29 ucrt)

## Reverse dependencies

There are no reverse dependencies on CRAN (checked with
`tools::package_dependencies("TheOpenAIR", reverse = TRUE, which = "all")`
against the current CRAN index, also recursively).

## Changes since 0.1.0

This is a major update, the first since 0.1.0 (2023-04-27). NEWS.md lists
every change; the breaking ones a reviewer may ask about:

* The `reticulate` import is dropped, together with the 'tiktoken'
  token-counting code that needed it (`num_tokens()`, `install_tiktoken()`;
  not exported in 0.1.0), so installing the package no longer pulls in
  Python tooling. `count_tokens()` remains as an offline approximation.
* The datasets are removed: the prompt templates are now internal objects in
  `R/sysdata.rda`, and the `trump` dataset is gone. The package has no `data/`
  directory any more.
* Eleven low-level helpers are no longer exported (they remain internal).
* The HTTP layer moved from `httr` to `httr2`, so the package now needs
  R >= 4.1.0 (was R >= 2.10) and `httr2` >= 1.2.0. The imports `stringr`,
  `data.table`, `R.utils` and `httr` are dropped; `jsonlite` and `httr2` are
  added.

Examples in `\dontrun{}` need an OpenAI API key (they make paid requests),
an interactive session (`write_code()`, `edit_code()` and the interactive
key entry in `openai_api_key()`) or, in one case (`count_tokens()` on a URL),
an internet connection. Examples that need neither run normally; the
`is_python()` example is in `\donttest{}` because it starts a local Python
interpreter (it returns `NA` with a warning where there is none).

Tests never call the API on CRAN: the tests that do are skipped unless
`OPENAI_API_KEY` is set and `OPENAI_LIVE_TESTS=true`, and they also call
`skip_on_cran()`. All other tests mock the HTTP layer. Tests write only to
`tempdir()`, and so do the examples that create files; the other file
examples, all in `\dontrun{}`, name placeholder paths such as
`"path/to/funs.R"`. The package's functions write a file only when the user
passes a file path. The conversion helpers write next to the input file
(`write_test()` instead writes `tests/testthat/test-<name>.R` when the file
is in a package's `R/` directory, creating that directory), `write_code()`
writes the file it is given, and none of them replaces an existing file
unless `overwrite = TRUE`. The exception is `edit_code()`, an
interactive-only function whose purpose is to rewrite the file the user
names; it stops at once in a non-interactive session.
