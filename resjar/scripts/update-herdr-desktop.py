#!/usr/bin/env python3
"""Update the pinned Herdr desktop app + core from the stable release manifests.

Rewrites the [herdr-desktop] section of stupidSuperUnstable.toml, prints a
diff, and (by default) verifies with `nix build .#herdr-desktop`. Rolls the
sources back if the build fails. Run from anywhere inside the nix-config repo.

Also runnable through the repo updater: nix run .#update -- --only herdr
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

APP_MANIFEST = "https://releases.herdr.dev/app/latest.json"
CORE_MANIFEST = "https://releases.herdr.dev/core/latest.json"
TARGET = "linux-x86_64"
SOURCES = Path("stupidSuperUnstable.toml")
SECTION = "herdr-desktop"
BUILD = ".#herdr-desktop"

EXIT_UP_TO_DATE = 0
EXIT_UPDATE_AVAILABLE = 1
EXIT_ERROR = 2


class UpdateError(Exception):
    pass


def fetch(url: str) -> dict:
    last_error = None
    for attempt in range(3):
        if attempt:
            time.sleep(2 * attempt)
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "update-herdr-desktop/1"})
            with urllib.request.urlopen(req, timeout=30) as resp:
                return json.load(resp)
        except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError) as exc:
            last_error = exc
    raise UpdateError(f"error: fetching {url} failed: {last_error}")


def manifest_target(manifest: dict, name: str) -> dict:
    entry = (manifest.get("targets") or {}).get(TARGET)
    if not entry or not entry.get("url") or not entry.get("sha256"):
        raise UpdateError(f"error: {name} manifest has no {TARGET} entry")
    return entry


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


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="exit 1 if an update is available; write nothing")
    parser.add_argument("--dry-run", action="store_true", help="print the diff; write nothing")
    parser.add_argument("--no-build", action="store_true", help="skip the verification build")
    args = parser.parse_args()

    repo = find_repo()

    app_manifest = fetch(APP_MANIFEST)
    core_manifest = fetch(CORE_MANIFEST)

    app = {
        "version": str(app_manifest.get("version", "")),
        **manifest_target(app_manifest, "app"),
        "core_min": str(app_manifest.get("core_min", "0")),
    }
    core = {
        "version": str(core_manifest.get("version", "")),
        **manifest_target(core_manifest, "core"),
    }
    if not app["version"] or not core["version"]:
        raise UpdateError("error: manifest is missing a version")

    if semver(core["version"]) < semver(app["core_min"]):
        raise UpdateError(
            f"error: core {core['version']} is older than app core_min {app['core_min']}; "
            "not writing an incompatible pin"
        )

    sources_path = repo / SOURCES
    if not sources_path.is_file():
        raise UpdateError(f"error: {sources_path} not found")

    old = sources_path.read_text()
    new_section = {
        "app": {
            "version": app["version"],
            "url": app["url"],
            "sha256": app["sha256"],
            "coreMin": app["core_min"],
        },
        "core": {
            "version": core["version"],
            "url": core["url"],
            "sha256": core["sha256"],
        },
    }
    data = tomlutil.load(sources_path)
    if data.get(SECTION) == new_section:
        print(f"up to date: app {app['version']}, core {core['version']}")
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

    if args.check:
        print(f"update available: app {app['version']}, core {core['version']}")
        return EXIT_UPDATE_AVAILABLE
    if args.dry_run:
        print("dry run: sources not written")
        return EXIT_UP_TO_DATE

    write_atomic(sources_path, new)
    print(f"wrote {SOURCES}: app {app['version']}, core {core['version']}")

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
