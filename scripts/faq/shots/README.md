# FAQ screenshots

The pictures in Settings › FAQ are simulator screenshots with the control the answer talks about circled.
`shots.json` lists every one: its name (the asset `FAQ/<name>`), the screen, and what to circle.

1. Take the raw screenshots on a Mac, on an iPhone 17 Pro simulator in light mode and a 46mm Apple Watch
   simulator, with the sample data the debug launch arguments seed (`-seedSampleRuns`, `-seedCoachPlan`,
   `-seedDisplays`, `-settingsDemo PAGE`, `-runDetailDemo`, `-runScreenDemo`, `-readyChipsDemo`,
   `-runNoticeDemo`, `-answeredPrompts "(setup)"`):

       TEST_RUNNER_FAQ_SHOTS_DIR=/path/to/raw xcodebuild test -project WindRun.xcodeproj -scheme WindRun \
         -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
         -only-testing:WindRunSearchUITests/FAQShotsUITests

   `FAQShotsUITests` skips itself without `FAQ_SHOTS_DIR`, so CI never runs it. It writes `<name>.png` and
   `<name>.json` (the circled control's frame and the screen size, in points) for each shot, or only the
   shots named in `TEST_RUNNER_FAQ_SHOTS` (comma separated). Watch shots are taken with `simctl io
   screenshot`, with a `<name>.json` written by hand: launch the watch app with `-ageCheck adult` for the home
   screen, or `-watchScreenDemo goal`, `settings`, `controls` or `summary` for the others.
2. `python3 scripts/faq/shots/annotate.py /path/to/raw` circles each control, crops round it and saves it
   into `WindRun/Assets.xcassets/FAQ/`.
3. Stamp the answers you've checked: `python3 scripts/faq/faq_code.py stamp "Question?"`.
