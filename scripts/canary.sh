#!/usr/bin/env bash
# Points the mesh-llm and skippy PKGBUILDs at upstream commits instead of their
# releases: mesh-llm at <rev> (a branch or full commit, default main) and Skippy
# at the commit that mesh-llm pins. Edits this checkout in place, so run it in
# CI or a throwaway workspace, then `just srcinfo` both and `just build mesh-llm`.
set -euo pipefail
# Also stop on failures inside $(...), such as a tar that fails in repack.
shopt -s inherit_errexit
cd "$(dirname "$0")/.."
rev=${1:-main}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

commit_of() { # <url> <rev>
  if [[ $2 =~ ^[0-9a-f]{40}$ ]]; then echo "$2"; return; fi
  local c
  c=$(git ls-remote "$1" "refs/heads/$2" | cut -f1)
  [[ $c =~ ^[0-9a-f]{40}$ ]] || { echo "$1: no branch $2" >&2; return 1; }
  echo "$c"
}
unpack() { # <owner/repo> <commit> <dir>
  # A file, not a pipe: a retry after a partial transfer would corrupt the stream.
  curl -fsSL --retry 3 -o "$work/$2.tar.gz" "https://github.com/$1/archive/$2.tar.gz"
  mkdir -p "$3"
  tar -xzf "$work/$2.tar.gz" -C "$3" --strip-components=1
}
version_of() { # <Cargo.toml>: the workspace version, as a pkgver (no "-")
  python3 -c 'import sys, tomllib; print(tomllib.load(open(sys.argv[1], "rb"))["workspace"]["package"]["version"].replace("-", "_"))' "$1"
}

mesh=$(commit_of https://github.com/Mesh-LLM/mesh-llm "$rev")
unpack Mesh-LLM/mesh-llm "$mesh" "$work/mesh"
mesh_ver=$(version_of "$work/mesh/Cargo.toml")
pin=$(bash "$work/mesh/scripts/skippy-pin.sh")
read -r _ skippy skippy_pin_ver <<<"$pin"
skippy_pin_ver=${skippy_pin_ver//-/_}

unpack Mesh-LLM/skippy "$skippy" "$work/skippy"
skippy_ver=$(version_of "$work/skippy/Cargo.toml")
[[ $skippy_ver == "$skippy_pin_ver" ]] || {
  echo "mesh-llm pins Skippy $skippy_pin_ver, but its commit has $skippy_ver" >&2
  exit 1
}
llama=$(<"$work/skippy/llama_cpp/upstream.txt")
whisper=$(<"$work/skippy/llama_cpp/whisper-upstream.txt")

# makepkg takes a source file from the package directory before downloading.
repack() { # <name> <version> <unpacked dir> <package dir>: prints the sha256
  mv "$3" "$work/$1-$2"
  tar -czf "$4/$1-$2.tar.gz" -C "$work" "$1-$2"
  sha256sum "$4/$1-$2.tar.gz" | cut -d' ' -f1
}
mesh_sum=$(repack mesh-llm "$mesh_ver" "$work/mesh" mesh-llm)
skippy_sum=$(repack skippy "$skippy_ver" "$work/skippy" skippy)

python3 - "$mesh_ver" "$mesh_sum" "$skippy_ver" "$skippy_sum" "$llama" "$whisper" <<'PY'
import pathlib, re, sys
mesh_ver, mesh_sum, skippy_ver, skippy_sum, llama, whisper = sys.argv[1:]

def edit(path, subs, sums):
    p = pathlib.Path(path)
    s = p.read_text()
    for pattern, repl in subs:
        s, n = re.subn(pattern, lambda _: repl, s, flags=re.M)
        if n != 1:
            sys.exit(f"{path}: expected one match for {pattern!r}, found {n}")
    m = re.search(r"^sha256sums=\((.*?)\)", s, flags=re.M | re.S)
    if not m:
        sys.exit(f"{path}: no sha256sums")
    entries = re.findall(r"'([^']*)'", m.group(1))
    for i, value in sums.items():
        entries[i] = value
    block = "sha256sums=(" + "\n            ".join(f"'{e}'" for e in entries) + ")"
    p.write_text(s[: m.start()] + block + s[m.end():])

edit("mesh-llm/PKGBUILD",
     [(r"^pkgver=.*$", f"pkgver={mesh_ver}"), (r"^_skippy=.*$", f"_skippy={skippy_ver}")],
     {0: mesh_sum})
# The git sources move to the pinned commits; their checksums would change with them.
edit("skippy/PKGBUILD",
     [(r"^pkgver=.*$", f"pkgver={skippy_ver}"),
      (r"^_llamacpp=.*$", f"_llamacpp={llama}"),
      (r"#(?:tag|commit)=\$_llamacpp\"", "#commit=$_llamacpp\""),
      (r"^_whisper=.*$", f"_whisper={whisper}")],
     {0: skippy_sum, 1: "SKIP", 2: "SKIP"})
PY

summary="mesh-llm $mesh_ver at Mesh-LLM/mesh-llm@$mesh, Skippy $skippy_ver at Mesh-LLM/skippy@$skippy"
echo "$summary"
if [[ -n ${GITHUB_STEP_SUMMARY:-} ]]; then echo "$summary" >>"$GITHUB_STEP_SUMMARY"; fi
if [[ -n ${GITHUB_OUTPUT:-} ]]; then printf 'mesh=%s\nskippy=%s\n' "$mesh" "$skippy" >>"$GITHUB_OUTPUT"; fi
