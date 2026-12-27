#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Update a -bin PKGBUILD from an upstream GitHub release.

The pkgver/pkgrel editing is ported from lilac2/api.py:
get_pkgver_and_pkgrel(), _next_pkgrel(), update_pkgver_and_pkgrel() and
edit_file(). Version comparison uses Arch's vercmp (same libalpm semantics as
pyalpm.vercmp in lilac), and we intentionally do not use nvchecker or
lilac.yaml.

Usage: update_pkgbuild.py [--exclude-regex REGEX] <package_dir> <upstream_repo> <asset_regex>
"""

from __future__ import annotations

import argparse
import fileinput
import json
import os
import re
import subprocess
import sys
import time
import urllib.request

UA = "aur-autoupdate/1.0"
RELEASES_URL = "https://api.github.com/repos/{repo}/releases?per_page=20"
DEFAULT_EXCLUDE_REGEX = ""
PRERELEASE_HYPHEN_RE = re.compile(
    r"-(?=(?:pre|alpha|beta|rc)(?:\d|$))", re.IGNORECASE
)
INVALID_PKGVER_RE = re.compile(r"[:/\-\s]")


def _bash(command: str) -> str:
    return subprocess.run(
        ["/bin/bash", "-c", command], capture_output=True, text=True
    ).stdout


def get_pkgver_and_pkgrel() -> tuple[str | None, int | str | None]:
    """Ported from lilac2/api.py::get_pkgver_and_pkgrel."""
    output = _bash("source PKGBUILD && declare -p pkgver pkgrel || :")
    pattern = re.compile('declare -- pkg(ver|rel)="([^"]+)"')
    pkgver = None
    pkgrel: int | str | None = None
    for line in output.splitlines():
        m = pattern.fullmatch(line)
        if m:
            value = m.group(2)
            if m.group(1) == "rel":
                try:
                    pkgrel = int(value)
                except (ValueError, TypeError):
                    pkgrel = value
            else:
                pkgver = value
    return pkgver, pkgrel


def get_epoch() -> str | None:
    value = _bash('source PKGBUILD && printf "%s" "${epoch:-}" || :').strip()
    return value or None


def _next_pkgrel(rel: int | str) -> int:
    """Ported from lilac2/api.py::_next_pkgrel."""
    if isinstance(rel, int):
        return rel + 1
    return int(rel.split(".")[0]) + 1


def edit_file(filename: str):
    """Ported from lilac2/api.py::edit_file."""
    with fileinput.input(files=(filename,), inplace=True) as f:
        for line in f:
            yield line.rstrip("\n")


def update_pkgver_and_pkgrel(newver: str) -> None:
    """Ported from lilac2/api.py::update_pkgver_and_pkgrel.

    updpkgsums is deliberately not run here; the caller runs it after all
    textual edits are done.
    """
    pkgver, pkgrel = get_pkgver_and_pkgrel()
    assert pkgver is not None and pkgrel is not None
    for line in edit_file("PKGBUILD"):
        if line.startswith("pkgver=") and pkgver != newver:
            line = f"pkgver={newver}"
        elif line.startswith("pkgrel="):
            if pkgver != newver:
                line = "pkgrel=1"
            else:
                line = f"pkgrel={_next_pkgrel(pkgrel)}"
        print(line)


def update_pkgrel(rel: int | str | None = None) -> None:
    """Ported from lilac2/api.py::update_pkgrel."""
    text = open("PKGBUILD", encoding="utf-8", errors="replace").read()

    def replacer(m):
        nonlocal rel
        if rel is None:
            rel = _next_pkgrel(m.group(1))
        return str(rel)

    updated = re.sub(
        r"""(?<=^pkgrel=)['"]?([\d.]+)['"]?""",
        replacer,
        text,
        count=1,
        flags=re.MULTILINE,
    )
    open("PKGBUILD", "w", encoding="utf-8").write(updated)
    print(f"pkgrel updated to {rel}")


def tag_to_pkgver(tag: str) -> str:
    """Convert an upstream tag into an Arch-compatible pkgver.

    Strips a leading 'v' and removes the hyphen before pre-release tags
    (e.g. '2.2.2-pre2' -> '2.2.2pre2') so vercmp orders 2.2.2pre2 < 2.2.2
    without needing an epoch bump when the final release ships.
    """
    ver = tag[1:] if tag.startswith("v") else tag
    return PRERELEASE_HYPHEN_RE.sub("", ver)


def update_tag(tag: str) -> None:
    """Update _tag=... in PKGBUILD if present."""
    for line in edit_file("PKGBUILD"):
        if line.startswith("_tag="):
            line = f"_tag={tag}"
        print(line)


def update_source_url(asset_url: str) -> None:
    """Rewrite the upstream release tarball URL in source_x86_64."""
    for line in edit_file("PKGBUILD"):
        line = re.sub(
            r'"https://github\.com/[^/"]+/[^/"]+/releases/download/[^"]+"',
            f'"{asset_url}"',
            line,
        )
        print(line)


def current_source_url() -> str:
    text = open("PKGBUILD", encoding="utf-8", errors="replace").read()
    m = re.search(
        r'"https://github\.com/[^/"]+/[^/"]+/releases/download/[^"]+"', text
    )
    return m.group(0).strip('"') if m else ""


def vercmp(a: str, b: str) -> int:
    """Compare versions with Arch's vercmp (libalpm), the same semantics as
    pyalpm.vercmp used by lilac. Falls back to a plain comparison only when
    vercmp is unavailable, which should not happen in the Arch container.
    """
    try:
        out = subprocess.run(
            ["vercmp", a, b], capture_output=True, text=True, check=True
        )
        return int(out.stdout.strip())
    except (FileNotFoundError, subprocess.CalledProcessError, ValueError):
        print(
            "WARNING: vercmp unavailable, falling back to string comparison",
            file=sys.stderr,
        )
        return (a > b) - (a < b)


def fetch_releases(repo: str) -> list[dict]:
    request = urllib.request.Request(
        RELEASES_URL.format(repo=repo),
        headers={"User-Agent": UA, "Accept": "application/vnd.github+json"},
    )
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if token:
        request.add_header("Authorization", f"Bearer {token}")
    last_error: Exception | None = None
    for _ in range(3):
        try:
            with urllib.request.urlopen(request, timeout=30) as resp:
                data = json.load(resp)
                if not isinstance(data, list):
                    raise ValueError(f"Unexpected releases payload: {type(data).__name__}")
                return data
        except Exception as exc:  # noqa: BLE001
            last_error = exc
            time.sleep(3)
    raise SystemExit(f"Failed to query GitHub Releases for {repo}: {last_error}")


def select_release(
    releases: list[dict],
    asset_regex: str,
    exclude_regex: str,
    allow_prerelease: bool,
) -> tuple[str, str]:
    exclude_re = re.compile(exclude_regex) if exclude_regex else None
    asset_re = re.compile(asset_regex)

    for release in releases:
        tag = release.get("tag_name") or ""
        if not tag:
            continue
        if release.get("draft"):
            print(f"Skip draft release: {tag}")
            continue
        if not allow_prerelease and release.get("prerelease"):
            print(f"Skip prerelease: {tag}")
            continue
        if exclude_re and exclude_re.search(tag):
            print(f"Skip excluded tag: {tag}")
            continue

        asset_url = ""
        for asset in release.get("assets") or []:
            if asset_re.search(asset.get("name") or ""):
                asset_url = asset.get("browser_download_url") or ""
                break
        if not asset_url:
            print(f"Skip release without matching asset ({asset_regex}): {tag}")
            continue

        return tag, asset_url

    raise SystemExit(
        f"ERROR: no eligible release with asset matching {asset_regex!r}"
    )


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Update a -bin PKGBUILD from an upstream GitHub release."
    )
    parser.add_argument(
        "--exclude-regex",
        default=DEFAULT_EXCLUDE_REGEX,
        help="Regex of release tags to ignore (empty string disables filtering).",
    )
    parser.add_argument(
        "--allow-prerelease",
        action="store_true",
        help="Include GitHub releases marked as prerelease.",
    )
    parser.add_argument("package_dir")
    parser.add_argument("upstream_repo")
    parser.add_argument("asset_regex")
    return parser.parse_args(argv)


def main() -> int:
    args = parse_args(sys.argv[1:])
    os.chdir(args.package_dir)

    releases = fetch_releases(args.upstream_repo)
    tag, asset_url = select_release(
        releases,
        asset_regex=args.asset_regex,
        exclude_regex=args.exclude_regex,
        allow_prerelease=args.allow_prerelease,
    )
    newver = tag_to_pkgver(tag)
    if INVALID_PKGVER_RE.search(newver):
        print(
            f"ERROR: derived pkgver {newver!r} (from tag {tag!r}) contains characters forbidden by makepkg",
            file=sys.stderr,
        )
        return 1

    oldver, _pkgrel = get_pkgver_and_pkgrel()
    if not oldver:
        print("ERROR: cannot read pkgver from PKGBUILD", file=sys.stderr)
        return 1

    epoch = get_epoch()
    # Keep the local epoch for comparison; upstream releases never set epoch.
    if epoch:
        cmp_new, cmp_old = f"{epoch}:{newver}", f"{epoch}:{oldver}"
    else:
        cmp_new, cmp_old = newver, oldver

    print(f"Upstream repo: {args.upstream_repo}")
    print(f"Selected release tag: {tag}")
    print(f"Current pkgver: {oldver} (epoch: {epoch or 'none'})")
    print(f"Using asset: {asset_url}")

    rc = vercmp(cmp_new, cmp_old)
    if rc < 0:
        print(f"SKIP: upstream {newver} is older than local {oldver}")
        return 0
    if rc == 0:
        if current_source_url() != asset_url:
            print("Same version, but source URL changed; refreshing source and bumping pkgrel")
            update_tag(tag)
            update_source_url(asset_url)
            update_pkgrel()
        else:
            print("No upstream update.")
        return 0

    update_tag(tag)
    update_pkgver_and_pkgrel(newver)
    update_source_url(asset_url)
    print(f"Updated pkgver: {oldver} -> {newver} (tag: {tag})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
