#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# Update one -bin package from its upstream GitHub release.
#
# Usage: ci_update_package.sh [--force] <package_dir> <upstream_repo> <asset_regex>
#
# Requires python3, makepkg, vercmp and updpkgsums (native Arch toolchain).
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

force=false
if [[ "${1:-}" == "--force" ]]; then
  force=true
  shift
fi

if [[ $# -ne 3 ]]; then
  echo "Usage: $0 [--force] <package_dir> <upstream_repo> <asset_regex>" >&2
  exit 2
fi

dir="$1"
repo="$2"
asset="$3"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

before="$(sha256sum "$dir/PKGBUILD" | cut -d' ' -f1)"
python3 "${script_dir}/update_pkgbuild.py" "$dir" "$repo" "$asset"
after="$(sha256sum "$dir/PKGBUILD" | cut -d' ' -f1)"

if [[ "$before" != "$after" || "$force" == "true" ]]; then
  srcdest="$(mktemp -d)"
  trap 'rm -rf "$srcdest"' EXIT
  (
    cd "$dir"
    SRCDEST="$srcdest" updpkgsums
    makepkg --printsrcinfo > .SRCINFO
  )
  echo "${dir}: updated"
else
  echo "${dir}: unchanged"
fi
