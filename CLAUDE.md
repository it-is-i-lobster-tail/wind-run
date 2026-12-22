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
