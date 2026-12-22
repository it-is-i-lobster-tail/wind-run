# Notes for agents working on Wind Run

`CLAUDE.md` holds the full notes, including how to keep the FAQ in step with the app. Read it before changing code.
Keep the section below the same in both files.

## Timestamps are in UTC

A local time zone says roughly where someone lives, and this repo is public. So every timestamp that leaves a
device is in UTC:

- **Commits, merges and tags:** run git with `TZ=UTC`, such as `TZ=UTC git commit`, so the date ends in `+0000`.
  The same goes for amends, rebases and merges. Check with `git log -1 --format='%ad %cd'`.
- **Files, scripts, logs and docs:** write UTC, as `2026-12-22T05:45:10Z`, or the UTC date alone. In code, ask for
  UTC by name rather than taking the machine's zone. The same goes for pull requests, issues and release notes.
- **App exports and trace logs:** UTC or seconds from the start, never the device's zone.

What the runner sees in the app stays in their own time zone, such as a run's start time. Tests may name a zone
when that zone is what they test.
