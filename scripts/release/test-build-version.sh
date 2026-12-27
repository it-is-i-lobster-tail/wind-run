#!/usr/bin/env bash
# Tests build-version.sh on small throwaway repositories: every merge into main
# adds exactly one, whatever the pull request's branch looked like, and a
# staging merge carries the version of the main commit it released.
set -euo pipefail

script=$(cd "$(dirname "$0")" && pwd)/build-version.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 TZ=UTC
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
failed=0

expect() {
  local got
  got=$("$script" "$2")
  if [ "$got" = "$1" ]; then
    echo "ok: $3 is $1"
  else
    echo "::error::$3 should be $1, got $got"
    failed=1
  fi
}

change() { echo "$1" > "$1.txt"; git add -A; git commit --quiet -m "$1"; }
merge() { git merge --quiet --no-ff --no-edit "$1"; }

git init --quiet -b main
# Staging has a history of its own, as in the real repository.
git commit --quiet --allow-empty -m "Staging root"
git branch staging
git switch --quiet --orphan start
mkdir Config
echo "MARKETING_VERSION = 1.1.5" > Config/Version.xcconfig
git add -A
git commit --quiet -m "Start"
git branch -f main start
git switch --quiet main
expect 1.1.5 main "the commit that sets the version"

git switch --quiet -c one
change a; change b; change c
git switch --quiet main; merge one
expect 1.1.6 main "an up-to-date pull request with three commits"

git switch --quiet -c two
change d
git switch --quiet main; merge two
expect 1.1.7 main "an up-to-date pull request with one commit"

git switch --quiet -c three
change e
git switch --quiet -c four main
change f; change g
git switch --quiet main; merge three
expect 1.1.8 main "the next pull request"
merge four
expect 1.1.9 main "a pull request that was behind main"

git switch --quiet -c five main~1
change h
git merge --quiet --no-edit main
git switch --quiet main; merge five
expect 1.1.10 main "a pull request that merged main into itself"

change i
expect 1.1.11 main "a squashed pull request"

git switch --quiet staging
git merge --quiet --no-ff --no-edit --allow-unrelated-histories main
expect 1.1.11 staging "the first staging merge"
git switch --quiet -c six main
change j; change k
git switch --quiet main; merge six
git switch --quiet staging; merge main
expect 1.1.12 main "main after staging moved"
expect 1.1.12 staging "the next staging merge"

git switch --quiet -c line main
echo "MARKETING_VERSION = 1.2.0" > Config/Version.xcconfig
git commit --quiet -am "Start 1.2.0"
change l
git switch --quiet main; merge line
expect 1.2.0 main "the merge that starts a new line"

git clone --quiet --depth 1 --branch staging "file://$work" shallow
cd shallow
expect 1.1.12 HEAD "a shallow clone of staging"

exit "$failed"
