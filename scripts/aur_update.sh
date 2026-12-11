#!/usr/bin/env bash
set -euo pipefail

# Local helper: update one package directory from upstream GitHub Releases,
# refresh checksums and regenerate .SRCINFO.
#
# Usage: aur_update.sh <package_dir> [repo] [asset_regex]
#   repo         upstream GitHub repo, default bggRGjQaUbCoE/PiliPlus
#   asset_regex  regex for the amd64 tar.gz asset name,
#                default '^PiliPlus_linux_.*_amd64\.tar\.gz$'

package_dir="${1:-.}"
repo="${2:-bggRGjQaUbCoE/PiliPlus}"
asset_regex="${3:-^PiliPlus_linux_.*_amd64\\.tar\\.gz$}"

require() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Missing required command: $1" >&2
    exit 1
  }
}

require makepkg
require updpkgsums
require python3

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
python3 "${script_dir}/update_pkgbuild.py" "$package_dir" "$repo" "$asset_regex"

pushd "$package_dir" >/dev/null
updpkgsums
makepkg --printsrcinfo > .SRCINFO
popd >/dev/null

echo "Done. PKGBUILD, checksums, and .SRCINFO updated."
