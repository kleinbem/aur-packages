"""Unit tests for scripts/rewrite_pkgbuild.py."""

from __future__ import annotations

import os
import pathlib
import stat
import sys
import tempfile
import unittest

_SCRIPTS = pathlib.Path(__file__).resolve().parent.parent / "scripts"
if str(_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS))

from rewrite_pkgbuild import edit_pkgbuild, main, rewrite_pkgbuild_text  # noqa: E402  # sys.path adjusted for sibling scripts/


class RewritePkgbuildTests(unittest.TestCase):
    def test_rewrites_versions_commit_pin_and_sha256sums(self) -> None:
        sample = (
            "pkgname=skippy\n"
            "pkgver=0.1.0\n"
            '_llamacpp="b1000"\n'
            '_whisper="v1.0"\n'
            'source=("skippy-$pkgver.tar.gz"\n'
            '        "git+https://example/llama#tag=$_llamacpp"\n'
            '        "git+https://example/whisper#tag=$_whisper")\n'
            "sha256sums=('old0'\n"
            "            'old1'\n"
            "            'old2')\n"
        )
        out = rewrite_pkgbuild_text(
            sample,
            [
                (r"^pkgver=.*$", "pkgver=0.2.0_rc1"),
                (r"^_llamacpp=.*$", "_llamacpp=deadbeef"),
                (r'#(?:tag|commit)=\$_llamacpp"', '#commit=$_llamacpp"'),
                (r"^_whisper=.*$", "_whisper=cafebabe"),
            ],
            {0: "newsum0", 1: "SKIP", 2: "SKIP"},
        )
        self.assertIn("pkgver=0.2.0_rc1\n", out)
        self.assertIn("_llamacpp=deadbeef\n", out)
        self.assertIn('#commit=$_llamacpp"', out)
        self.assertIn("sha256sums=('newsum0'\n            'SKIP'\n            'SKIP')", out)

    def test_rejects_missing_pattern_or_sha256sums(self) -> None:
        with self.assertRaisesRegex(ValueError, "expected one match"):
            rewrite_pkgbuild_text("pkgver=1\n", [(r"^_missing=.*$", "_missing=2")], {})

        with self.assertRaisesRegex(ValueError, "no sha256sums"):
            rewrite_pkgbuild_text("pkgver=1\n", [(r"^pkgver=.*$", "pkgver=2")], {0: "abc"})

        with self.assertRaisesRegex(ValueError, "out of range"):
            rewrite_pkgbuild_text("pkgver=1\nsha256sums=('a')\n", [], {3: "b"})

    def test_main_rewrites_both_pkgbuilds_in_cwd(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            (root / "mesh-llm").mkdir()
            (root / "skippy").mkdir()
            (root / "mesh-llm" / "PKGBUILD").write_text(
                "pkgver=0.1\n_skippy=0.1\nsha256sums=('oldmesh')\n",
                encoding="utf-8",
            )
            (root / "skippy" / "PKGBUILD").write_text(
                'pkgver=0.1\n_llamacpp=old\n_whisper=old\nsrc="#tag=$_llamacpp"\n'
                "sha256sums=('s0' 's1' 's2')\n",
                encoding="utf-8",
            )
            prev = pathlib.Path.cwd()
            try:
                os.chdir(root)
                rc = main(["0.9.0", "msum", "0.8.0", "ssum", "lrev", "wrev"])
            finally:
                os.chdir(prev)
            self.assertEqual(rc, 0)
            self.assertIn("pkgver=0.9.0", (root / "mesh-llm" / "PKGBUILD").read_text(encoding="utf-8"))
            self.assertIn("msum", (root / "mesh-llm" / "PKGBUILD").read_text(encoding="utf-8"))
            skippy_text = (root / "skippy" / "PKGBUILD").read_text(encoding="utf-8")
            self.assertIn("_llamacpp=lrev", skippy_text)
            self.assertIn('#commit=$_llamacpp"', skippy_text)

    def test_edit_pkgbuild_preserves_mode(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            pkg = pathlib.Path(td) / "PKGBUILD"
            pkg.write_text("pkgver=0.1\nsha256sums=('old')\n", encoding="utf-8")
            os.chmod(pkg, 0o644)
            edit_pkgbuild(pkg, [(r"^pkgver=.*$", "pkgver=0.2")], {0: "new"})
            self.assertEqual(stat.S_IMODE(pkg.stat().st_mode), 0o644)


if __name__ == "__main__":
    unittest.main()
