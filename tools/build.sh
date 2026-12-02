#!/usr/bin/env bash
# NetPlayed toolchain (Linux). Needs bash, python3 and git.
#
#   tools/build.sh package            build dist/NetPlayed-<version>.zip
#   tools/build.sh install [DIR]      build and unpack into your AddOns folder
#                                     (DIR or $WOW_ADDONS, e.g. .../Interface/AddOns)
#   tools/build.sh release X.Y.Z      set TOC version, commit, push tag vX.Y.Z and
#                                     build the zip; GitHub Actions then creates
#                                     the GitHub release
#   tools/build.sh clean              remove dist/
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ADDON="NetPlayed"
cd "$ROOT"

usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

version() { sed -n 's/^## Version:[[:space:]]*\([^[:space:]]*\).*/\1/p' "$ADDON.toc"; }

cmd_package() {
  python3 tools/package.py "$@"
}

cmd_install() {
  local dir="${1:-${WOW_ADDONS:-}}"
  if [[ -z "$dir" ]]; then
    echo "error: give the AddOns folder as argument or set WOW_ADDONS" >&2
    exit 1
  fi
  if [[ ! -d "$dir" ]]; then
    echo "error: '$dir' does not exist" >&2
    exit 1
  fi
  cmd_package >/dev/null
  local zip="dist/$ADDON-$(version).zip"
  # Never delete the repository itself (e.g. if DIR is the repo's parent).
  if [[ -e "$dir/$ADDON/.git" || "$(cd "$dir/$ADDON" 2>/dev/null && pwd -P)" == "$(pwd -P)" ]]; then
    echo "error: '$dir/$ADDON' is a git checkout, not an installed copy - refusing to overwrite" >&2
    exit 1
  fi
  # Replace the old copy completely so deleted files do not linger.
  if [[ -d "$dir/$ADDON" ]]; then
    rm -rf -- "${dir:?}/$ADDON"
  fi
  python3 -m zipfile -e "$zip" "$dir"
  echo "installed $zip -> $dir/$ADDON  (in game: /reload)"
}

cmd_release() {
  local v="${1:-}"
  [[ -n "$v" ]] || { echo "error: release needs a version, e.g. 0.2.0" >&2; exit 1; }
  if [[ -n "$(git status --porcelain)" ]]; then
    echo "error: working tree not clean, commit or stash first" >&2
    exit 1
  fi
  if git rev-parse -q --verify "refs/tags/v$v" >/dev/null; then
    echo "error: tag v$v already exists" >&2
    exit 1
  fi
  python3 tools/package.py --changelog-release "$v" --set-version "$v"
  git add "$ADDON.toc" CHANGELOG.md
  git commit -q -m "Release $v" || true   # no-op if the version was already set
  git tag -a "v$v" -m "NetPlayed $v"
  git push -q
  git push -q origin "v$v"
  echo "pushed tag v$v - GitHub Actions now creates the release"
  python3 tools/package.py >/dev/null
  echo "zip for manual CurseForge upload: dist/$ADDON-$v.zip"
}

case "${1:-}" in
  package) shift; cmd_package "$@" ;;
  install) shift; cmd_install "$@" ;;
  release) shift; cmd_release "$@" ;;
  clean)   rm -rf dist; echo "removed dist/" ;;
  *)       usage ;;
esac
