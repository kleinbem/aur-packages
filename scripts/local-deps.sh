#!/usr/bin/env bash
# Prints the package directories in this repo whose packages <pkg> depends on
# (depends, makedepends, checkdepends), read from the committed .SRCINFO files.
# A dependency matches a pkgname or a provides entry. -bin packages take their
# dependencies from -bin directories, the others from source directories.
set -euo pipefail
cd "$(dirname "$0")/.."
pkg=${1:?usage: local-deps.sh <pkg>}
pkg=${pkg%/} # tab completion adds a slash

is_bin() { [[ $1 == *-bin ]]; }
wanted=$(sed -nE 's/^\s*(check|make)?depends(_[a-z0-9_]+)? = ([^<>=: ]+).*/\3/p' "$pkg/.SRCINFO" | sort -u)
for srcinfo in */.SRCINFO; do
  dir=${srcinfo%/.SRCINFO}
  [[ $dir == "$pkg" ]] && continue
  if is_bin "$pkg"; then is_bin "$dir" || continue; else ! is_bin "$dir" || continue; fi
  if sed -nE 's/^\s*(pkgname|provides) = ([^<>=: ]+).*/\2/p' "$srcinfo" | grep -qxF -f <(echo "$wanted"); then
    echo "$dir"
  fi
done
