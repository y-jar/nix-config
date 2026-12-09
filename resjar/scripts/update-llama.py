#!/usr/bin/env python3
"""Update the pinned llama.cpp build in stupidSuperUnstable.toml.

Defaults to the latest ggml-org/llama.cpp master HEAD (use --rev <sha> to pin
a specific commit). Rewrites the [llama-cpp] section (rev, source SRI hash,
web-ui npm deps hash), prints a diff, and (by default) verifies with
`nix build .#llama-pinned`. Rolls the sources back if the build fails.

Also runnable through the repo updater: nix run .#update -- --only llama
"""

import argparse
import difflib
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

import tomlutil

COMMITS_API = "https://api.github.com/repos/ggml-org/llama.cpp/commits"
TARBALL = "https://github.com/ggml-org/llama.cpp/archive/{rev}.tar.gz"
SOURCES = Path("stupidSuperUnstable.toml")
SECTION = "llama-cpp"
BUILD = ".#llama-pinned"
NPM_ROOT = "ui/apps/chat"

EXIT_UP_TO_DATE = 0
EXIT_UPDATE_AVAILABLE = 1
EXIT_ERROR = 2


class UpdateError(Exception):
    pass


def fetch_head() -> str:
    last_error = None
    for attempt in range(3):
        if attempt:
            time.sleep(2 * attempt)
        try:
            req = urllib.request.Request(
                f"{COMMITS_API}/master",
                headers={"User-Agent": "update-llama/1", "Accept": "application/vnd.github+json"},
            )
            with urllib.request.urlopen(req, timeout=30) as resp:
                data = json.load(resp)
            sha = str(data.get("sha") or "")
            if re.fullmatch(r"[0-9a-f]{40}", sha):
                return sha
            raise UpdateError(f"error: unexpected commit sha {sha!r}")
        except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError) as exc:
            last_error = exc
    raise UpdateError(f"error: fetching {COMMITS_API} failed: {last_error}")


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


def prefetch_src(rev: str) -> tuple:
    """Return (SRI source hash, unpacked nix store path) for the tarball."""
    result = subprocess.run(
        ["nix", "store", "prefetch-file", "--json", "--unpack", TARBALL.format(rev=rev)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise UpdateError(f"error: nix store prefetch-file failed: {result.stderr.strip()}")
    try:
        data = json.loads(result.stdout)
        nar_hash = str(data["hash"])
        src_path = str(data["storePath"])
    except (json.JSONDecodeError, KeyError):
        raise UpdateError(f"error: unexpected prefetch output: {result.stdout[-400:]}")
    if not nar_hash.startswith("sha256-") or not src_path.startswith("/nix/store/"):
        raise UpdateError(f"error: unexpected prefetch output: {result.stdout[-400:]}")
    return nar_hash, src_path


def prefetch_npm(src_path: str) -> str:
    tool = subprocess.run(
        ["nix", "build", "nixpkgs#prefetch-npm-deps", "--no-link", "--print-out-paths"],
        capture_output=True,
        text=True,
    )
    if tool.returncode != 0:
        raise UpdateError(f"error: building prefetch-npm-deps failed: {tool.stderr.strip()}")
    tool_path = Path(tool.stdout.strip().splitlines()[-1]) / "bin" / "prefetch-npm-deps"
    lockfile = Path(src_path) / NPM_ROOT / "package-lock.json"
    result = subprocess.run([str(tool_path), str(lockfile)], capture_output=True, text=True)
    if result.returncode != 0:
        raise UpdateError(f"error: prefetch-npm-deps failed: {result.stderr.strip()}")
    match = re.search(r"sha256-[A-Za-z0-9+/=]+", result.stdout)
    if not match:
        raise UpdateError(f"error: unexpected prefetch-npm-deps output: {result.stdout[-400:]}")
    return match.group(0)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rev", metavar="SHA", help="pin a specific commit instead of master HEAD")
    parser.add_argument("--check", action="store_true", help="exit 1 if an update is available; write nothing")
    parser.add_argument("--dry-run", action="store_true", help="print the diff; write nothing")
    parser.add_argument("--no-build", action="store_true", help="skip the verification build")
    args = parser.parse_args()

    repo = find_repo()
    sources_path = repo / SOURCES
    if not sources_path.is_file():
        raise UpdateError(f"error: {sources_path} not found")

    rev = args.rev or fetch_head()
    pinned = tomlutil.load(sources_path).get(SECTION, {})
    current_rev = pinned.get("rev")

    if args.check:
        if current_rev == rev:
            print(f"up to date: llama.cpp {current_rev[:12]}")
            return EXIT_UP_TO_DATE
        print(f"update available: llama.cpp {str(current_rev)[:12]} -> {rev[:12]}")
        return EXIT_UPDATE_AVAILABLE

    src_hash, src_path = prefetch_src(rev)
    npm_hash = prefetch_npm(src_path)

    new_section = {
        "rev": rev,
        "srcHash": src_hash,
        "npmRoot": NPM_ROOT,
        "npmDepsHash": npm_hash,
        "doCheck": False,
    }
    if pinned == new_section:
        print(f"up to date: llama.cpp {rev[:12]}")
        return EXIT_UP_TO_DATE

    old = sources_path.read_text()
    data = tomlutil.load(sources_path)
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
    print(f"wrote {SOURCES}: llama.cpp {rev[:12]}")

    if args.no_build:
        print(f"next: nix build {BUILD}")
        return EXIT_UP_TO_DATE

    print(f"building {BUILD} ...")
    result = subprocess.run(["nix", "build", "--no-link", BUILD], cwd=repo)
    if result.returncode != 0:
        write_atomic(sources_path, old)
        raise UpdateError(f"error: build failed; restored {SOURCES}")
    print("ok. next: validate model loads, then nhs")
    return EXIT_UP_TO_DATE


if __name__ == "__main__":
    try:
        sys.exit(main())
    except UpdateError as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(EXIT_ERROR)
