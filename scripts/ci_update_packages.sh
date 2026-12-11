#!/usr/bin/env bash
# Update both -bin packages and refresh checksums / .SRCINFO.
#
# Requires python3, makepkg, vercmp and updpkgsums. On Debian/Ubuntu,
# makepkg and vercmp come from the `makepkg` package, and updpkgsums is
# provided by the pacman-contrib package (the CI workflow installs it).
set -euo pipefail

require() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Missing required command: $1" >&2
    echo "See README / .github/workflows/aur-autoupdate.yml for setup." >&2
    exit 1
  }
}

require python3
require makepkg
require vercmp
require updpkgsums

cd "$(dirname "${BASH_SOURCE[0]}")/.."

update_pkg() {
  local dir="$1" repo="$2" asset="$3"
  local before after

  echo "::group::Update ${dir}"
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
  echo "::endgroup::"
}

update_pkg piliplus-bin bggRGjQaUbCoE/PiliPlus '^PiliPlus_linux_.*_amd64\.tar\.gz$'
update_pkg pilinara-bin Starfallan/PiliNara '^PiliNara_linux_.*_amd64\.tar\.gz$'
