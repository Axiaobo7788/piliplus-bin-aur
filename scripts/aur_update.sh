#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail

# Local helper: update one package directory from upstream GitHub Releases,
# refresh checksums and regenerate .SRCINFO.
#
# Usage: aur_update.sh [--force] <package_dir> [repo] [asset_regex]
#   repo         upstream GitHub repo, default bggRGjQaUbCoE/PiliPlus
#   asset_regex  regex for the amd64 tar.gz asset name,
#                default '^PiliPlus_linux_.*_amd64\.tar\.gz$'

force_flag=()
if [[ "${1:-}" == "--force" ]]; then
  force_flag=(--force)
  shift
fi

package_dir="${1:-.}"
repo="${2:-bggRGjQaUbCoE/PiliPlus}"
asset_regex="${3:-^PiliPlus_linux_.*_amd64\\.tar\\.gz$}"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec bash "${script_dir}/ci_update_package.sh" "${force_flag[@]}" "$package_dir" "$repo" "$asset_regex"
