"""Tiny helpers for the shared pinned-sources file (stupidSuperUnstable.toml).

The updaters parse the whole file with tomllib, replace one section, and write
it back with dump(). dump() keeps the original comment header (everything
before the first `[section]`) and serializes sections in their current order.
Section values are flat string/bool dicts, or a dict of sub-table dicts
(herdr-desktop.app / herdr-desktop.core).
"""

import tomllib
from pathlib import Path


class TomlError(Exception):
    pass


def load(path: Path) -> dict:
    try:
        with open(path, "rb") as fh:
            return tomllib.load(fh)
    except (OSError, tomllib.TOMLDecodeError) as exc:
        raise TomlError(f"error: cannot read {path}: {exc}") from exc


def header(text: str) -> str:
    lines = []
    for line in text.splitlines():
        if line.startswith("["):
            break
        lines.append(line)
    while lines and not lines[-1].strip():
        lines.pop()
    return "\n".join(lines) + "\n" if lines else ""


def _kv(values: dict) -> list:
    lines = []
    for key, value in values.items():
        if isinstance(value, bool):
            lines.append(f"{key} = {'true' if value else 'false'}")
        elif isinstance(value, int):
            lines.append(f"{key} = {value}")
        else:
            escaped = str(value).replace("\\", "\\\\").replace('"', '\\"')
            lines.append(f'{key} = "{escaped}"')
    return lines


def dump(data: dict, original: str) -> str:
    out = [header(original).rstrip("\n")]
    for section, value in data.items():
        subs = {k: v for k, v in value.items() if isinstance(v, dict)}
        flat = {k: v for k, v in value.items() if not isinstance(v, dict)}
        if out and out[-1]:
            out.append("")
        if flat:
            out.append(f"[{section}]")
            out.extend(_kv(flat))
        for sub, subval in subs.items():
            out.append(f"[{section}.{sub}]")
            out.extend(_kv(subval))
    out.append("")
    return "\n".join(out)
