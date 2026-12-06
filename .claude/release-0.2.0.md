# Release checklist: TheOpenAIR 0.2.0

Repo-only notes (`.claude/` is build-ignored). The branch `release/0.2.0`
holds the documentation fixes from the CRAN audit and `cran-comments.md`.
Done: 0.2.0 was accepted and published on CRAN on 2026-12-05 (win-builder R-devel and R-release OK; CRAN pretest: Debian OK, Windows only a transient ctan.org URL failure). Tagged v0.2.0 on df45cd7, the commit the submitted tarball was built from; GitHub release https://github.com/umatter/OpenAIR/releases/tag/v0.2.0 with that tarball attached; main bumped to 0.2.0.9000. The steps below are kept as the template for the next release.

Still to do for 0.2.0, once, after `fix/pkgdown-dev-mode` is merged: the v0.2.0 release run (2026-12-06 10:14 UTC) used the old workflow (`clean: false`, no /dev/), and the 0.2.0.9000 push run a minute later deployed the development site over the root. So https://openair-lib.org/ shows 0.2.0.9000 and still serves pages of removed objects (`reference/num_tokens.html` returns 200), although the release run succeeded. The merge push builds 0.2.0.9000 into /dev/ only; then rebuild the root from the tag with `gh workflow run pkgdown.yaml --ref main -f ref=v0.2.0`, and check as in step 7. This is not the step-7 fallback: it is needed even though the release run succeeded.

Done on the branch (offline, R 4.3.3): tests `[ FAIL 0 | WARN 0 | SKIP 25 |
PASS 1621 ]`, `roxygen2::roxygenise()` leaves no diff, and `R CMD check
--as-cran` with `_R_CHECK_CRAN_INCOMING_REMOTE_=true` on the built tarball
gives 0 errors, 0 warnings and 2 local NOTEs (time server unreachable, no
`tidy`), as in the audit.

## 1. Merge the release branch

1. Open a PR from `release/0.2.0` to `main`, review, merge.
2. Wait for R-CMD-check on the merge commit (5 jobs). The pkgdown workflow
   also deploys the site on every push to `main`, so openair-lib.org shows
   0.2.0 from here on.
3. In `cran-comments.md`, update the GitHub Actions versions if they changed.

## 2. Build the tarball from a clean clone

Build from a normal clone, not from a `git worktree`: in a worktree `.git` is
a file, `R CMD build` does not exclude it, and the check reports a
hidden-files NOTE.

```bash
rm -rf /tmp/openair-release && git clone --branch main \
  https://github.com/umatter/OpenAIR /tmp/openair-release
cd /tmp/openair-release
R CMD build .            # writes TheOpenAIR_0.2.0.tar.gz
tar tzf TheOpenAIR_0.2.0.tar.gz | grep -E '/\.|cran-comments|\.claude' \
  && echo "UNEXPECTED FILES"
env -u OPENAI_API_KEY _R_CHECK_CRAN_INCOMING_REMOTE_=true \
  R CMD check --as-cran TheOpenAIR_0.2.0.tar.gz
```

Expect 0 errors, 0 warnings, and at most the two local NOTEs.

## 3. win-builder (R-devel and R-release)

```bash
curl -T TheOpenAIR_0.2.0.tar.gz ftp://win-builder.r-project.org/R-devel/
curl -T TheOpenAIR_0.2.0.tar.gz ftp://win-builder.r-project.org/R-release/
```

(Or the web form: https://win-builder.r-project.org/upload.aspx.) The results
go by email to the maintainer, umatter@protonmail.com, usually within an
hour. Read `00check.log` from each link: anything beyond the Maintainer line
and possibly a spelling list needs a fix or a sentence in `cran-comments.md`.

## 4. Optional: macOS builder

Upload the same tarball at https://mac.r-project.org/macbuilder/submit.html.

## 5. Finalize cran-comments.md

Replace the TODO line in "Test environments" with the win-builder R-devel and
R-release versions and results (and mac builder, if run). Commit on `main`
(or a small PR); `cran-comments.md` is build-ignored, so the tarball from
step 2 stays valid.

## 6. Submit to CRAN

1. https://cran.r-project.org/submit.html: name, maintainer email
   (umatter@protonmail.com), upload `TheOpenAIR_0.2.0.tar.gz`; paste the
   body of `cran-comments.md` into the comment field.
2. Confirm the submission from the link CRAN emails to the maintainer
   address. The submission is not queued until it is confirmed.
3. Answer reviewer requests (typical ones: `\dontrun` vs `\donttest`,
   writing to the user's filespace, `cat()`; the branch already addresses
   these) by fixing, bumping to 0.2.1 only if CRAN asks for a new version
   number, and resubmitting with a short reply at the top of
   `cran-comments.md`.

## 7. After acceptance

```bash
cd /path/to/OpenAIR && git switch main && git pull
git tag -a v0.2.0 -m "TheOpenAIR 0.2.0"
git push origin v0.2.0
# release notes: the 0.2.0 section of NEWS.md without its heading
awk 'NR>1 && /^# /{exit} NR>1' NEWS.md > /tmp/openair-0.2.0-notes.md
gh release create v0.2.0 --title "TheOpenAIR 0.2.0" \
  --notes-file /tmp/openair-0.2.0-notes.md
```

Publishing the release triggers the pkgdown workflow (`release: published`),
which builds the tag's site and deploys it to the root of openair-lib.org with
`clean: true` (stale pages of removed objects are deleted, the development site
under /dev/ is kept). Watch that run (`gh run list --workflow pkgdown.yaml
--event release`) until it has completed with `success`. All non-PR pkgdown
runs share one concurrency group, and GitHub cancels a run that is still
waiting in it when a newer one is queued: a push to `main` (such as the
`.9000` bump in step 8) queued while the release run waits behind an earlier
run cancels the release run, and the root is never rebuilt. If the release run
failed, was cancelled or did not run, rebuild the release site from the tag by
hand:

```bash
gh workflow run pkgdown.yaml --ref main -f ref=v0.2.0
```

Then check that https://openair-lib.org/ shows the release version (grey
badge) and that a page removed in this release returns 404.

## 8. Start the development version

On a branch, then PR:

```bash
sed -i 's/^Version: 0.2.0$/Version: 0.2.0.9000/' DESCRIPTION
printf '# TheOpenAIR (development version)\n\n' | cat - NEWS.md > NEWS.tmp \
  && mv NEWS.tmp NEWS.md
git commit -am "Start development version 0.2.0.9000"
```

Once this is merged, pushes to `main` deploy the development site to
https://openair-lib.org/dev/ (red `.9000` badge) and leave the root alone.
Merge it only after the release run of step 7 has completed, so its push run
cannot cancel the waiting release run. (A waiting push run cancelled the same
way by a later run only delays /dev/ until the next push to `main`.)

## Left for later (judged acceptable for this release)

- An explicit `output_file` argument for the file-writing helpers (they write
  next to the user's input file, or `write_test()` into the package's
  `tests/testthat/`, never by default, and never replace a file without
  `overwrite = TRUE`; `edit_code()` rewrites its file in place by design).
- PDF manual overflow: long inline code in `chat_completion()` (`tools`,
  `tool_choice`, `response_format`) and a few other pages runs past the right
  margin. Cosmetic; the check does not flag it.
- `inst/WORDLIST` and a spelling test; British spellings ("favour",
  "honoured") in NEWS.md and README.md.
- `skip_on_cran()` for the real-Python tests (they skip without a working
  interpreter and pass on all CI platforms).
