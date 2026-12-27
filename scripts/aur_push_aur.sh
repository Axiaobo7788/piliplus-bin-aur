#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail

package_dir="${1:-.}"
branch="${2:-master}"
src_ref="${3:-HEAD}"

: "${AUR_REPO:?Set AUR_REPO, e.g. aur@aur.archlinux.org:piliplus-bin.git}"
: "${AUR_SSH_PRIVATE_KEY:?Set AUR_SSH_PRIVATE_KEY (private key contents)}"

ssh_dir="${HOME}/.ssh"
mkdir -p "$ssh_dir"
chmod 700 "$ssh_dir"

printf '%s\n' "$AUR_SSH_PRIVATE_KEY" > "${ssh_dir}/aur"
chmod 600 "${ssh_dir}/aur"

# Pin official aur.archlinux.org ED25519 host key (avoids flaky ssh-keyscan in containers).
printf '%s\n' \
  'aur.archlinux.org ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEuBKrPzbawxA/k2g6NcyV5jmqwJ2s+zpgZGZ7tpLIcN' \
  >> "${ssh_dir}/known_hosts"

export GIT_SSH_COMMAND="ssh -i ${ssh_dir}/aur -o UserKnownHostsFile=${ssh_dir}/known_hosts -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes"

package_dir_abs="$(cd "$package_dir" && pwd)"

pushd "$package_dir_abs" >/dev/null

if ! git remote get-url aur >/dev/null 2>&1; then
  git remote add aur "$AUR_REPO"
else
  git remote set-url aur "$AUR_REPO"
  git remote set-url --push aur "$AUR_REPO" || true
fi

# Sync only the minimal AUR files, without pushing CI/scripts to AUR.
tmp_worktree="$(mktemp -d)"
tmp_branch="aur-sync-$(date +%s)"

cleanup() {
  set +e
  git worktree remove -f "$tmp_worktree" >/dev/null 2>&1 || true
  git branch -D "$tmp_branch" >/dev/null 2>&1 || true
  rm -rf "$tmp_worktree" >/dev/null 2>&1 || true
}
trap cleanup EXIT

git fetch -q aur "$branch" || true

if git show-ref --verify --quiet "refs/remotes/aur/${branch}"; then
  git worktree add -f -b "$tmp_branch" "$tmp_worktree" "aur/${branch}"
else
  git worktree add --orphan -b "$tmp_branch" "$tmp_worktree"
fi

pushd "$tmp_worktree" >/dev/null

git rm -r --ignore-unmatch . >/dev/null 2>&1 || true

repo_root="$(git -C "$package_dir_abs" rev-parse --show-toplevel)"
rel_pkg="${package_dir_abs#"$repo_root"/}"

for f in PKGBUILD .SRCINFO .gitignore LICENSE; do
  # Prefer the current working tree content (what CI just generated).
  if [[ -f "$package_dir_abs/$f" ]]; then
    cp -f "$package_dir_abs/$f" "$f"
    continue
  fi

  # Fallback: read from the repository root; package files live in a
  # subdirectory. LICENSE is intentionally package-local: the AUR repo must
  # get the 0BSD copy from the package directory, never the GPL-3.0
  # repository license.
  if git -C "$repo_root" cat-file -e "${src_ref}:${rel_pkg}/${f}" 2>/dev/null; then
    git -C "$repo_root" show "${src_ref}:${rel_pkg}/${f}" > "$f"
  fi
done

git add PKGBUILD .SRCINFO .gitignore LICENSE || true

ver="$(grep -E '^pkgver=' PKGBUILD 2>/dev/null | cut -d= -f2 || true)"
if [[ -n "$ver" ]]; then
  msg="Update to ${ver}"
else
  msg="Update package"
fi

if git diff --cached --quiet; then
  echo "No AUR file changes to push."
else
  git commit -m "$msg"
  git push aur "HEAD:${branch}"
  echo "Pushed to AUR: $AUR_REPO ($branch)"
fi

popd >/dev/null

popd >/dev/null