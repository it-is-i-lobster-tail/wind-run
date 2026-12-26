# Notes for agents working on Wind Run

## Keep the FAQ in step with the app

Settings › FAQ explains every button, option, setting and feature. Its questions are in
`WindRun/Features/Settings/FAQ/FAQ.swift` (the big picture) and `FAQ+Controls.swift` (screen by screen,
with screenshots in `WindRun/Assets.xcassets/FAQ/`).

`docs/faq/faq-code.json` ties each question to the code it explains. It's bookkeeping for developers only: the
FAQ the runner reads never mentions code.

- After changing code, run `python3 scripts/faq/faq_code.py check`. It lists the answers whose code changed
  ("stale"). CI's "FAQ answers match their code" check fails until they're dealt with.
- For each stale answer: read it, update it if the app now behaves or looks different (retake its screenshot
  with `scripts/faq/shots/README.md` if the screen changed), then stamp it:
  `python3 scripts/faq/faq_code.py stamp "The question?"`.
- A new feature, button or setting gets a new question, lower down in `FAQ+Controls.swift`, an entry in
  `docs/faq/faq-code.json`, and a stamp. Moved or renamed code: point its entry at the new place.
- `python3 scripts/faq/faq_code.py which PATH` lists the answers that explain a file.

## Keep local time out of the repo

This repo is public, and a local time zone hints at where people live. Write every timestamp in it in UTC.

- Commit and tag in UTC: `TZ=UTC git commit ...`, and the same for `git merge`, `git rebase`, `git cherry-pick`,
  `git revert` and `git tag`. `git log -1 --format='%ad | %cd'` must end both dates in `+0000`.
  If not, run `TZ=UTC git commit --amend --no-edit --date=now` before pushing.
- Merge pull requests through the API with a UTC header, because GitHub otherwise stamps the merge commit with the
  account's local time zone: `gh api -X PUT repos/OWNER/REPO/pulls/N/merge -H 'Time-Zone: Etc/UTC' -f merge_method=merge`.
  Don't use GitHub's merge button, `gh pr merge` or auto-merge.
- In docs, logs, JSON, file names, scripts, CI and PR text, use ISO 8601 with a `Z`, such as `2026-12-22T05:45:10Z`.
  Date-only values are the UTC date: `date -u`, or `datetime.now(datetime.UTC)` in Python.
- This is about the repo, not the app: times shown to the runner stay in local time.
- Tests may name a time zone when that is what they check. Never pick one because it's where someone lives.
