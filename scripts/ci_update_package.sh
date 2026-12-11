#!/usr/bin/env bash
# Update one -bin package from its upstream GitHub release.
#
# Usage: ci_update_package.sh <package_dir> <upstream_repo> <asset_regex>
#
# Requires python3, makepkg, vercmp and updpkgsums. On Debian/Ubuntu,
# makepkg and vercmp come from the `makepkg` package, and updpkgsums is
# provided by the pacman-contrib package (the CI workflows install it).
set -euo pipefail

require() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Missing required command: $1" >&2
    exit 1
  }
}

require python3
require makepkg
require vercmp
require updpkgsums

if [[ $# -ne 3 ]]; then
  echo "Usage: $0 <package_dir> <upstream_repo> <asset_regex>" >&2
  exit 2
fi

dir="$1"
repo="$2"
asset="$3"

before="$(sha256sum "$dir/PKGBUILD" | cut -d' ' -f1)"
python3 scripts/update_pkgbuild.py "$dir" "$repo" "$asset"
after="$(sha256sum "$dir/PKGBUILD" | cut -d' ' -f1)"

if [[ "$before" != "$after" ]]; then
  (
    cd "$dir"
    updpkgsums
    makepkg --printsrcinfo > .SRCINFO
  )
  echo "${dir}: updated"
else
  echo "${dir}: unchanged"
fi
