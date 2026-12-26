# Notes for agents working on Wind Run

Read `CLAUDE.md` too: its rules, including keeping the FAQ in step with the app, apply to every agent.
Keep the section below the same in both files.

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
