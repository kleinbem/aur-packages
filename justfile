image := "docker.io/library/archlinux:base-devel"

# List recipes.
default:
    @just --list

# Clean build of <pkg> in a throwaway Arch container, then namcap.
# Packages of this repo that <pkg> depends on are built first unless out/ has
# them at their current version.
build pkg:
    #!/usr/bin/env bash
    set -euo pipefail
    test -f {{pkg}}/PKGBUILD
    for dep in $(scripts/local-deps.sh {{pkg}}); do
        ver=$(sed -nE 's/^\s*pkgver = //p' "$dep/.SRCINFO")-$(sed -nE 's/^\s*pkgrel = //p' "$dep/.SRCINFO")
        compgen -G "out/$dep/*-$ver-*.pkg.tar.*" >/dev/null || just build "$dep"
    done
    mkdir -p out/{{pkg}}
    rm -f out/{{pkg}}/*.pkg.tar.*
    podman run --rm --pull=newer \
        -v "$PWD/{{pkg}}":/src:ro,Z \
        -v "$PWD/out/{{pkg}}":/out:Z \
        -v "$PWD/out":/deps:ro,z \
        -v "$PWD/scripts":/scripts:ro,Z \
        -v aur-packages-cache:/cache \
        {{image}} bash /scripts/build.sh

# Regenerate .SRCINFO for <pkg>.
srcinfo pkg:
    test -f {{pkg}}/PKGBUILD
    podman run --rm \
        -v "$PWD/{{pkg}}":/src:Z \
        -v "$PWD/scripts":/scripts:ro,Z \
        {{image}} bash /scripts/srcinfo.sh
