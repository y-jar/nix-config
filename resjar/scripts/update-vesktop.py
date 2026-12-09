#!/usr/bin/env python3
"""Update the pinned Vesktop binary sources from the GitHub release feed.

Rewrites the [vesktop] section of stupidSuperUnstable.toml, prints a diff, and
(by default) verifies with `nix build .#vesktop-bin`. Rolls the sources back
if the build fails. Run from anywhere inside the nix-config repo.

Also runnable through the repo updater: nix run .#update -- --only vesktop
"""

import argparse
import difflib
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

import tomlutil

RELEASES = "https://api.github.com/repos/Vencord/Vesktop/releases/latest"
SOURCES = Path("stupidSuperUnstable.toml")
SECTION = "vesktop"
BUILD = ".#vesktop-bin"

EXIT_UP_TO_DATE = 0
EXIT_UPDATE_AVAILABLE = 1
EXIT_ERROR = 2


class UpdateError(Exception):
    pass


def fetch(url: str) -> dict:
    headers = {"User-Agent": "update-vesktop/1", "Accept": "application/vnd.github+json"}
    token = os.environ.get("GITHUB_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    last_error = None
    for attempt in range(3):
        if attempt:
            time.sleep(2 * attempt)
        try:
            req = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(req, timeout=30) as resp:
                return json.load(resp)
        except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError) as exc:
            last_error = exc
    raise UpdateError(f"error: fetching {url} failed: {last_error}")


def latest_release() -> tuple:
    data = fetch(RELEASES)
    tag = str(data.get("tag_name") or "")
    version = tag.removeprefix("v")
    if not version or not version.replace(".", "").isdigit():
        raise UpdateError(f"error: unexpected release tag {tag!r}")
    asset_name = f"vesktop-{version}.tar.gz"
    url = next(
        (
            asset["browser_download_url"]
            for asset in (data.get("assets") or [])
            if asset.get("name") == asset_name
        ),
        None,
    )
    if not url:
        raise UpdateError(f"error: release {tag} has no {asset_name} asset")
    return version, url


def semver(value: str) -> tuple:
    try:
        return tuple(int(part) for part in str(value).split("."))
    except ValueError:
        raise UpdateError(f"error: cannot parse version {value!r}")


def find_repo() -> Path:
    start = Path.cwd().resolve()
    for path in (start, *start.parents):
        if (path / "flake.nix").is_file():
            return path
    raise UpdateError("error: run from inside the nix-config repo (no flake.nix found)")


def write_atomic(path: Path, content: str) -> None:
    fd, tmp = tempfile.mkstemp(prefix=path.name + ".", suffix=".tmp", dir=path.parent)
    try:
        with os.fdopen(fd, "w") as fh:
            fh.write(content)
        os.replace(tmp, path)
    except BaseException:
        os.unlink(tmp)
        raise


def current_version(repo: Path) -> str:
    result = subprocess.run(
        ["nix", "eval", "--raw", f"{BUILD}.version"],
        cwd=repo,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise UpdateError(f"error: nix eval failed: {result.stderr.strip()}")
    return result.stdout.strip()


def prefetch_hash(url: str) -> str:
    result = subprocess.run(
        ["nix", "store", "prefetch-file", "--json", "--hash-type", "sha256", url],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise UpdateError(f"error: prefetch failed: {result.stderr.strip()}")
    try:
        return json.loads(result.stdout)["hash"]
    except (json.JSONDecodeError, KeyError):
        raise UpdateError("error: prefetch returned no hash")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="exit 1 if an update is available; write nothing")
    parser.add_argument("--dry-run", action="store_true", help="print the diff; write nothing")
    parser.add_argument("--no-build", action="store_true", help="skip the verification build")
    args = parser.parse_args()

    repo = find_repo()

    version, url = latest_release()
    current = current_version(repo)

    if semver(version) < semver(current):
        print(f"newest release {version} is older than pinned {current}; nothing to do")
        return EXIT_UP_TO_DATE
    if semver(version) == semver(current):
        print(f"up to date: vesktop {current}")
        return EXIT_UP_TO_DATE

    if args.check:
        print(f"update available: vesktop {current} -> {version}")
        return EXIT_UPDATE_AVAILABLE

    hash_ = prefetch_hash(url)

    sources_path = repo / SOURCES
    if not sources_path.is_file():
        raise UpdateError(f"error: {sources_path} not found")
    old = sources_path.read_text()

    new_section = {"version": version, "url": url, "hash": hash_}
    data = tomlutil.load(sources_path)
    if data.get(SECTION) == new_section:
        print(f"up to date: vesktop {version}")
        return EXIT_UP_TO_DATE

    data[SECTION] = new_section
    new = tomlutil.dump(data, old)

    sys.stdout.write(
        "".join(
            difflib.unified_diff(
                old.splitlines(keepends=True),
                new.splitlines(keepends=True),
                fromfile=str(SOURCES),
                tofile=str(SOURCES),
            )
        )
    )

    if args.dry_run:
        print("dry run: sources not written")
        return EXIT_UP_TO_DATE

    write_atomic(sources_path, new)
    print(f"wrote {SOURCES}: vesktop {version}")

    if args.no_build:
        print(f"next: nix build {BUILD}")
        return EXIT_UP_TO_DATE

    print(f"building {BUILD} ...")
    result = subprocess.run(["nix", "build", "--no-link", BUILD], cwd=repo)
    if result.returncode != 0:
        write_atomic(sources_path, old)
        raise UpdateError(f"error: build failed; restored {SOURCES}")
    print("ok. next: nixos-rebuild test")
    return EXIT_UP_TO_DATE


if __name__ == "__main__":
    try:
        sys.exit(main())
    except UpdateError as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(EXIT_ERROR)
