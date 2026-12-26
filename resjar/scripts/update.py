#!/usr/bin/env python3
"""Run the nix-config package source updaters.

Usage:
  nix run .#update                 # update all targets
  nix run .#update vesktop         # update one target
  nix run .#update vesktop llama   # update several targets

Runs the registered updater for each selected target, verifies the package
builds, and (by default) builds the full system configuration for one host.
All writes are transactional: on any failure the target source files and
flake.lock are restored.

Exit codes: 0 up to date, 1 update available (--check only), 2 error.
"""

import argparse
import os
import subprocess
import sys
import tempfile
from pathlib import Path

EXIT_UP_TO_DATE = 0
EXIT_UPDATE_AVAILABLE = 1
EXIT_ERROR = 2

TARGETS = [
    {
        "name": "vesktop",
        "script": "update-vesktop.py",
        "env": "VESKTOP_UPDATE_SCRIPT",
        "sources": ["stupidSuperUnstable.toml"],
        "build": ".#vesktop-bin",
    },
    {
        "name": "herdr",
        "script": "update-herdr-desktop.py",
        "env": "HERDR_UPDATE_SCRIPT",
        "sources": ["stupidSuperUnstable.toml"],
        "build": ".#herdr-desktop",
    },
    {
        "name": "llama",
        "script": "update-llama.py",
        "env": "LLAMA_UPDATE_SCRIPT",
        "sources": ["stupidSuperUnstable.toml"],
        "build": ".#llama-pinned",
    },
]


class UpdateError(Exception):
    pass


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


def target_script(target: dict) -> Path:
    env_path = os.environ.get(target["env"])
    if env_path and Path(env_path).is_file():
        return Path(env_path)
    sibling = Path(__file__).resolve().parent / target["script"]
    if sibling.is_file():
        return sibling
    raise UpdateError(f"error: no updater script found for target {target['name']}")


def run_target(target: dict, flags: list) -> subprocess.CompletedProcess:
    print(f"== {target['name']}: update {' '.join(flags) if flags else ''}".strip())
    return subprocess.run([sys.executable, str(target_script(target)), *flags])


def snapshot(repo: Path, targets: list, flake_inputs: list) -> dict:
    files = {}
    for target in targets:
        for rel in target["sources"]:
            path = repo / rel
            if path.is_file():
                files[str(path)] = path.read_text()
    if flake_inputs:
        lock_path = repo / "flake.lock"
        if lock_path.is_file():
            files[str(lock_path)] = lock_path.read_text()
    return files


def restore(snapshots: dict) -> None:
    for path, content in snapshots.items():
        write_atomic(Path(path), content)
    print("restored previous sources")


def changed(target: dict, repo: Path, snapshots: dict) -> bool:
    for rel in target["sources"]:
        path = repo / rel
        current = path.read_text() if path.is_file() else None
        if snapshots.get(str(path)) != current:
            return True
    return False


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="exit 1 if an update is available; write nothing")
    parser.add_argument("--dry-run", action="store_true", help="show what would change; write nothing")
    parser.add_argument("--no-build", action="store_true", help="skip package and system builds")
    parser.add_argument(
        "names",
        nargs="*",
        metavar="NAME",
        help="only run these targets (default: all; known: herdr, llama, vesktop)",
    )
    parser.add_argument(
        "--system",
        default="calender",
        metavar="HOST",
        help="host whose full system configuration to build (default: calender)",
    )
    parser.add_argument("--no-system", action="store_true", help="skip the full system build")
    parser.add_argument("--flake-input", action="append", metavar="NAME", help="also run `nix flake update NAME` (repeatable)")
    args = parser.parse_args()

    if (args.check or args.dry_run) and args.flake_input:
        parser.error("--flake-input cannot be combined with --check/--dry-run")

    repo = find_repo()
    os.chdir(repo)

    known = {target["name"] for target in TARGETS}
    if args.names:
        unknown = [name for name in args.names if name not in known]
        if unknown:
            raise UpdateError(f"error: unknown target(s): {', '.join(unknown)} (known: {', '.join(sorted(known))})")
        selected = [target for target in TARGETS if target["name"] in set(args.names)]
    else:
        selected = list(TARGETS)

    snapshots = snapshot(repo, selected, args.flake_input)

    try:
        if args.check:
            status = EXIT_UP_TO_DATE
            for target in selected:
                result = run_target(target, ["--check"])
                if result.returncode == EXIT_UPDATE_AVAILABLE:
                    status = EXIT_UPDATE_AVAILABLE
                elif result.returncode not in (EXIT_UP_TO_DATE, EXIT_UPDATE_AVAILABLE):
                    raise UpdateError(f"error: {target['name']} check failed ({result.returncode})")
            return status

        if args.dry_run:
            for target in selected:
                result = run_target(target, ["--dry-run"])
                if result.returncode != EXIT_UP_TO_DATE:
                    raise UpdateError(f"error: {target['name']} dry run failed ({result.returncode})")
            return EXIT_UP_TO_DATE

        if args.flake_input:
            print(f"nix flake update {' '.join(args.flake_input)} ...")
            result = subprocess.run(["nix", "flake", "update", *args.flake_input], cwd=repo)
            if result.returncode != 0:
                raise UpdateError("error: nix flake update failed")

        for target in selected:
            result = run_target(target, ["--no-build"])
            if result.returncode != EXIT_UP_TO_DATE:
                raise UpdateError(f"error: {target['name']} update failed ({result.returncode})")

        if not args.no_build:
            for target in selected:
                if changed(target, repo, snapshots):
                    print(f"building {target['build']} ...")
                    result = subprocess.run(["nix", "build", "--no-link", target["build"]], cwd=repo)
                    if result.returncode != 0:
                        raise UpdateError(f"error: {target['build']} build failed")

            if not args.no_system:
                toplevel = f".#nixosConfigurations.{args.system}.config.system.build.toplevel"
                print(f"building {toplevel} ...")
                result = subprocess.run(["nix", "build", "--no-link", toplevel], cwd=repo)
                if result.returncode != 0:
                    raise UpdateError(f"error: {toplevel} build failed")

        print("ok")
        return EXIT_UP_TO_DATE
    except BaseException:
        restore(snapshots)
        raise


if __name__ == "__main__":
    try:
        sys.exit(main())
    except UpdateError as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(EXIT_ERROR)
