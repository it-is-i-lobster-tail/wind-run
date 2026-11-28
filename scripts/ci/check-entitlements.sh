#!/usr/bin/env bash
# Fails when an .entitlements file asks for something that isn't listed in
# Config/AppIDCapabilities.txt, the list of capabilities turned on for the App
# IDs. Debug and Release builds don't check entitlements against the App ID,
# so only Xcode Cloud's App Store export would catch it, after merge.
#
# Runs in CI's "Version check" job and locally from the repo root.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
allowed=Config/AppIDCapabilities.txt
failed=0

while IFS= read -r file; do
  keys=$(python3 -I -c '
import plistlib, sys
with open(sys.argv[1], "rb") as f:
    for key in plistlib.load(f):
        print(key)
' "$file")
  while IFS= read -r key; do
    [[ -z "$key" ]] && continue
    if ! grep -qxF "$file $key" "$allowed"; then
      echo "::error file=$file::$file asks for $key, which isn't in $allowed. Turn on the matching capability for this target's App ID at developer.apple.com first (Xcode Cloud's App Store export fails without it), then add \"$file $key\" to $allowed."
      failed=1
    fi
  done <<< "$keys"
done < <(git ls-files '*.entitlements')

# Every project entitlements file must be one git tracks, so none is skipped above.
project=$(ls -d ./*.xcodeproj | head -n 1)/project.pbxproj
while IFS= read -r path; do
  if ! git ls-files --error-unmatch "$path" >/dev/null 2>&1; then
    echo "::error::The project signs with $path, but git doesn't track it."
    failed=1
  fi
done < <(sed -n 's/^[[:space:]]*CODE_SIGN_ENTITLEMENTS = "\{0,1\}\([^";]*\)"\{0,1\};$/\1/p' "$project" | sort -u)

if [[ $failed -eq 0 ]]; then
  echo "Every entitlement is on the App ID list."
fi
exit $failed
