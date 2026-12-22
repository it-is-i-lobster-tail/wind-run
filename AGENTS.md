# Notes for agents working on Wind Run

Read `CLAUDE.md` too: its rules, including keeping the FAQ in step with the app, apply to every agent.
Keep the UTC section below the same in both files.

## Use UTC for every timestamp

This repo is public, and a local time zone hints at where people live. Write every timestamp in UTC.

- Commit and tag in UTC: `TZ=UTC git commit ...`, and the same for `git merge`, `git rebase`, `git cherry-pick`,
  `git revert` and `git tag`. `git log -1 --format='%ad | %cd'` must end both dates in `+0000`.
  If not, run `TZ=UTC git commit --amend --no-edit --date=now` before pushing.
- In docs, logs, JSON, file names, scripts, CI and PR text, use ISO 8601 with a `Z`, such as `2026-12-22T05:45:10Z`.
  Date-only values are the UTC date: `date -u`, or `datetime.now(datetime.UTC)` in Python.
- In the app, store and export instants in UTC. Times shown to the runner stay in local time, and a run keeps
  the time zone it started in, because its start time and calendar day depend on it.
- Tests may name a time zone when that is what they check. Never pick one because it's where someone lives.
