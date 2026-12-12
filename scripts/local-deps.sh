#!/usr/bin/env bash
# Prints the package directories in this repo whose packages <pkg> depends on
# (depends, makedepends, checkdepends), read from the committed .SRCINFO files.
set -euo pipefail
cd "$(dirname "$0")/.."
pkg=${1:?usage: local-deps.sh <pkg>}

wanted=$(sed -nE 's/^\s*(check|make)?depends(_[a-z0-9_]+)? = ([^<>=: ]+).*/\3/p' "$pkg/.SRCINFO" | sort -u)
for srcinfo in */.SRCINFO; do
  dir=${srcinfo%/.SRCINFO}
  [[ $dir == "$pkg" ]] && continue
  if sed -nE 's/^pkgname = (.*)/\1/p' "$srcinfo" | grep -qxF -f <(echo "$wanted"); then
    echo "$dir"
  fi
done
