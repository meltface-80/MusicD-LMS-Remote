#!/usr/bin/env bash
# THE REST FOLLOWS THE RELEASE MARKED LATEST (owner, 4 Dec; item 284): the website (pages.yml: its versions and
# Lyrion's plugin repository, from the Latest release's tag) and the Mallard app (mallard.yml "stable" on main, unless
# that version's mallard-v<version> is already out).
#   .github/follow-latest.sh <tag> <commit>
# <tag> is the release just marked Latest, <commit> the commit it was cut from (the app's version is read there).
# Run by release.yml (Run workflow with "latest" ticked) and by latest.yml (Latest set on GitHub's own release page:
# v1.6.69 was, and nothing followed — Lyrion was still offered 1.6.68 and the app 0.7.7). Needs GH_TOKEN, GH_REPO
# and a checkout with origin/main.
set -euo pipefail
TAG="$1"
COMMIT="$2"

# Read again for a few seconds: right after Release marks it, GitHub can still answer the one before.
for _ in 1 2 3 4 5; do
  LATEST=$(gh api "repos/$GH_REPO/releases/latest" --jq .tag_name)
  [ "$LATEST" = "$TAG" ] && break
  sleep "${FOLLOW_WAIT:-3}"
done
if [ "$LATEST" != "$TAG" ]; then
  echo "$TAG is not the release marked Latest ($LATEST): nothing follows."
  exit 0
fi
# Never back to an older one: an edit to an old release on GitHub's page can mark it Latest (v1.6.33, 3 Dec).
NEWEST=$(gh api "repos/$GH_REPO/releases?per_page=100" --jq '[.[] | select((.draft or .prerelease) | not)
  | .tag_name | select(test("^v[0-9]+\\.[0-9]+\\.[0-9]+$"))]
  | sort_by(ltrimstr("v") | split(".") | map(tonumber)) | last')
if [ "$TAG" != "$NEWEST" ]; then
  echo "::warning::$TAG is marked Latest but $NEWEST is newer: the website and the app stay as they are. Mark $NEWEST Latest (Release, Run workflow with \"latest\" ticked)."
  exit 0
fi

gh workflow run pages.yml --repo "$GH_REPO" --ref main
echo "Website: publishing, its versions now $TAG's."
# The app's version at this release, and at main's head (the stable build is main's).
VN=$(git show "$COMMIT:android/app/build.gradle.kts" | sed -n 's/.*versionName = "\([^"]*\)".*/\1/p' | head -1)
MAIN=$(git show origin/main:android/app/build.gradle.kts | sed -n 's/.*versionName = "\([^"]*\)".*/\1/p' | head -1)
if gh release view "mallard-v$VN" --repo "$GH_REPO" > /dev/null 2>&1; then
  echo "Mallard app v$VN is already released."
elif [ "$VN" != "$MAIN" ]; then
  echo "::warning::Mallard app v$VN is this release's, main is at v$MAIN: run mallard.yml (stable) by hand."
else
  gh workflow run mallard.yml --repo "$GH_REPO" --ref main -f stable=true
  echo "Mallard app: releasing v$VN."
fi
