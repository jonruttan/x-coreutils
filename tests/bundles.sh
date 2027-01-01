#!/bin/sh
# # x-coreutils -- POSIX coreutils on x-lang
#
# ## tests/bundles.sh -- clone the bundles bundle.xon requires, for CI
#
# @description Each (requires-bundle "NAME" "VERSION" "OWNER/REPO") row, cloned
#   at that version to DIR/NAME, where x, the harness and the linter look.
# @author [Jon Ruttan](jonruttan@gmail.com)
# @copyright 2026 Jon Ruttan
# @license MIT No Attribution (MIT-0)
#
# A tag's tree is that release's, so it gets the version stamp an install
# carries, which x compares the row against.
#
# Usage: bundles.sh DIR
set -e

BUNDLE="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$1"
[ -n "$DIR" ] || { echo "usage: bundles.sh DIR" >&2; exit 2; }

sed -n 's/^(requires-bundle "\([^"]*\)" "\([^"]*\)" "\([^"]*\)").*/\1 \2 \3/p' "$BUNDLE/bundle.xon" |
	while read -r name version repo; do
		echo "$repo $version"
		git clone --quiet --depth 1 --branch "$version" "https://github.com/$repo.git" "$DIR/$name"
		printf '%s\n' "$version" > "$DIR/$name/version"
	done
