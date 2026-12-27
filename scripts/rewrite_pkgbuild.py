#!/usr/bin/env python3
"""Pure PKGBUILD rewriter used by scripts/canary.sh to pin upstream commits."""

from __future__ import annotations

import os
import pathlib
import re
import stat
import sys
import tempfile
from collections.abc import Mapping, Sequence


def rewrite_pkgbuild_text(
    text: str,
    subs: Sequence[tuple[str, str]],
    sums: Mapping[int, str],
    *,
    label: str = "<pkgbuild>",
) -> str:
    """Apply exact single-match regex substitutions and update sha256sums indices."""
    updated = text
    for pattern, repl in subs:
        updated, count = re.subn(pattern, lambda _m, r=repl: r, updated, flags=re.M)
        if count != 1:
            raise ValueError(f"{label}: expected one match for {pattern!r}, found {count}")

    match = re.search(r"^sha256sums=\((.*?)\)", updated, flags=re.M | re.S)
    if not match:
        raise ValueError(f"{label}: no sha256sums")

    entries = re.findall(r"'([^']*)'", match.group(1))
    for idx, value in sums.items():
        if idx < 0 or idx >= len(entries):
            raise ValueError(f"{label}: sha256sums index {idx} out of range (len={len(entries)})")
        entries[idx] = value

    block = "sha256sums=(" + "\n            ".join(f"'{e}'" for e in entries) + ")"
    return updated[: match.start()] + block + updated[match.end() :]


def edit_pkgbuild(
    path: pathlib.Path,
    subs: Sequence[tuple[str, str]],
    sums: Mapping[int, str],
) -> None:
    """Read, rewrite, and atomically replace a PKGBUILD file."""
    original = path.read_text(encoding="utf-8")
    rewritten = rewrite_pkgbuild_text(original, subs, sums, label=str(path))
    mode = stat.S_IMODE(path.stat().st_mode)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    tmp_path = pathlib.Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            os.fchmod(fh.fileno(), mode)
            fh.write(rewritten)
        os.replace(tmp_path, path)
    finally:
        tmp_path.unlink(missing_ok=True)


def main(argv: Sequence[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    if len(args) != 6:
        sys.stderr.write(
            "Usage: rewrite_pkgbuild.py <mesh_ver> <mesh_sum> <skippy_ver> <skippy_sum> <llama> <whisper>\n"
        )
        return 2

    mesh_ver, mesh_sum, skippy_ver, skippy_sum, llama, whisper = args
    try:
        edit_pkgbuild(
            pathlib.Path("mesh-llm/PKGBUILD"),
            [
                (r"^pkgver=.*$", f"pkgver={mesh_ver}"),
                (r"^_skippy=.*$", f"_skippy={skippy_ver}"),
            ],
            {0: mesh_sum},
        )
        # The git sources move to the pinned commits; their checksums would change with them.
        edit_pkgbuild(
            pathlib.Path("skippy/PKGBUILD"),
            [
                (r"^pkgver=.*$", f"pkgver={skippy_ver}"),
                (r"^_llamacpp=.*$", f"_llamacpp={llama}"),
                (r'#(?:tag|commit)=\$_llamacpp"', '#commit=$_llamacpp"'),
                (r"^_whisper=.*$", f"_whisper={whisper}"),
            ],
            {0: skippy_sum, 1: "SKIP", 2: "SKIP"},
        )
    except (OSError, ValueError) as exc:
        sys.stderr.write(f"error: {exc}\n")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
