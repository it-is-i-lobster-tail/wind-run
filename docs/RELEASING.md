# Releasing Wind Run

Xcode Cloud makes every build. It pulls `main` for alpha and `staging` for beta by itself; GitHub sends it nothing. App Store releases are submitted by hand in App Store Connect. Every merge into `main` has a version of its own, such as **1.1.4**, which names that code from alpha to release.

| Branch | Channel | What happens on a push |
| --- | --- | --- |
| `main` | Alpha: internal TestFlight group | Xcode Cloud archives, stamps the next build number, uploads, and sends the build to the internal group |
| `staging` | Beta: external TestFlight group | Xcode Cloud archives, stamps the version of the merged `main` commit and the next build number, uploads, and sends the build to the external group |

## Version and build number

Apple reads two numbers from every build, and rejects an upload whose pair it has seen before:

| Info.plist key | Build setting | Where it comes from |
| --- | --- | --- |
| `CFBundleShortVersionString`, the version people see | `MARKETING_VERSION` | `Config/Version.xcconfig` holds where the line starts (1.1.101); Xcode Cloud stamps the patch at build time |
| `CFBundleVersion`, the build number | `CURRENT_PROJECT_VERSION` | Xcode Cloud's counter, stamped at build time; the file keeps a placeholder `1` |

- Every target (app, watch app, Live Activity, tests) reads both from `Config/Version.xcconfig`, the base configuration of the project. No target sets them, because Apple requires the watch app and extensions to match the app.
- The version is `MAJOR.MINOR.PATCH`, digits only. Apple allows no letters, so "alpha" and "beta" are TestFlight groups, not part of the version.
- Build numbers come from one counter and only go up, across every version.
- `scripts/release/check-version.sh` checks all of this. CI runs it on every pull request as the **Version check** job.

### The patch counts every merge

The patch number moves by itself. Before archiving, `ci_scripts/ci_pre_xcodebuild.sh` runs `scripts/release/build-version.sh`, which adds one to the committed patch for every commit on `main`'s own line (merges, not the commits inside a pull request) since `MARKETING_VERSION` last changed, and stamps the result into the build:

| Commit on `main` | Version |
| --- | --- |
| The merge that set `MARKETING_VERSION = 1.1.101` | 1.1.101 |
| The next merge | 1.1.102 |
| The one after | 1.1.103 |

A merge into `staging` counts as the `main` commit it merged, so a beta carries the same version as the alpha build of that commit.

So the version says which code someone has, and the build number says which build of it: alpha and beta builds of the same code share a version. `scripts/release/build-version.sh <commit>` prints the version of any commit's build. The committed file keeps the line's starting version, and a local Xcode build shows that starting version.

### Which number to raise by hand

- **Minor** (1.1.x → 1.2.0) after a release, or for a release with new features.
- **Major** (1.x → 2.0.0) for a redesign, a one-way data change or a dropped OS version.
- **Patch**: never by hand; it counts merges. (The line starts at 1.1.101 because an earlier counting bug had already used numbers up to 1.1.100.)

`scripts/release/bump-version.sh minor|major|X.Y.Z` makes the change; open a pull request into `main` with it. The count starts again from the new number. `scripts/release/test-build-version.sh` tests the count, and CI runs it in the **Version check** job.

## Day to day

**Alpha.** Merge to `main`. Internal testers get the build when Xcode Cloud finishes. The notes they see list the latest commits (`ci_scripts/ci_post_xcodebuild.sh`).

**Beta.** Open a pull request from `main` into `staging` and merge it. External testers get the build when Xcode Cloud finishes, with the latest commits as its notes, as for alpha. No GitHub workflow is involved. Every beta is a new version, so each goes through Beta App Review (usually quick after the first) before external testers get it.

**Release.** In App Store Connect, fill in the version's details (What's New for every update; screenshots, description and privacy answers the first time), pick the build beta testers have, and submit it for review.

**Next version.** Once Apple approves a version, App Store Connect takes no new builds of it or anything lower. Later merges already get a higher patch, so nothing has to change; start a new minor line when you want one (see above).

## Setting it up

Once, in App Store Connect:

1. **Xcode Cloud workflow** for the `WindRun` scheme: start condition *Branch changes* on `main`; action *Archive*, iOS, deployment preparation *TestFlight and App Store* (an *Internal Testing Only* build can't go to external testers or the App Store); post-action *TestFlight Internal Testing* to the internal group. Its tests can stay off: GitHub runs them. Beta needs the same for *Branch changes* on `staging`, with *TestFlight External Testing* to the external group as its post-action.
2. **Build numbers:** if App Store Connect already holds builds that Xcode Cloud didn't make, set Xcode Cloud's next build number above the highest one (App Store Connect → Xcode Cloud → Settings → Build Number).
3. **TestFlight groups:** an internal group for alpha and an external group for beta. Fill in TestFlight → Test Information, which Beta App Review needs.

**Merge rules.** The ruleset in `.github/rulesets/` requires a pull request into `staging`, merge commits only, and the `Build and test`, `Version check` and `Source branch` checks. Import it in GitHub under Settings → Rules → Rulesets → New ruleset → Import a ruleset. Once Xcode Cloud has reported on a commit, add its check too (the name shows on the commit), so a commit whose build failed can't be promoted.

**Never merge `staging` back into `main`.** The version count tells a staging merge from a pull request by `staging`'s own commits not being on `main`.

## Using this in another app

The pieces are app-agnostic apart from a few names:

- `Config/Version.xcconfig`, set as the project's base configuration for every build configuration, with no `MARKETING_VERSION` or `CURRENT_PROJECT_VERSION` left on any target.
- `scripts/release/` as is. `check-version.sh` uses the first `.xcodeproj` it finds.
- `ci_scripts/ci_pre_xcodebuild.sh` as is, for the per-merge patch number.
- `ci_scripts/ci_post_xcodebuild.sh`: change the app name in the first line of the notes.
- `.github/workflows/promotion-guard.yml` and the Version check job in `ci.yml`.
