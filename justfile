# Arch publishes the same image here as on Docker Hub, without its pull limit.
image := "ghcr.io/archlinux/archlinux:base-devel"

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
    deps=$(scripts/local-deps.sh {{pkg}})
    for dep in $deps; do
        ver=$(sed -nE 's/^\s*pkgver = //p' "$dep/.SRCINFO")-$(sed -nE 's/^\s*pkgrel = //p' "$dep/.SRCINFO")
        # Every package of the pkgbase, so a half-copied out/ still rebuilds.
        for name in $(sed -nE 's/^pkgname = //p' "$dep/.SRCINFO"); do
            built=(out/"$dep/$name-$ver"-*.pkg.tar.*)
            if [[ ! -e ${built[0]} ]]; then
                just build "$dep"
                break
            fi
        done
    done
    mkdir -p out/{{pkg}}
    rm -f out/{{pkg}}/*.pkg.tar.*
    podman run --rm --pull=newer \
        -v "$PWD/{{pkg}}":/src:ro,Z \
        -v "$PWD/out/{{pkg}}":/out:Z \
        -v "$PWD/out":/deps:ro,z \
        -e LOCAL_DEPS="$(echo $deps)" \
        -v "$PWD/scripts":/scripts:ro,Z \
        -v aur-packages-cache:/cache \
        {{image}} bash /scripts/build.sh

# Build <pkg> as an Arch package maintainer does: `pkgctl build` in a clean
# devtools chroot (needs root podman, through sudo).
chroot pkg:
    scripts/chroot.sh {{pkg}}

# Regenerate .SRCINFO for <pkg>.
srcinfo pkg:
    test -f {{pkg}}/PKGBUILD
    podman run --rm \
        -v "$PWD/{{pkg}}":/src:Z \
        -v "$PWD/scripts":/scripts:ro,Z \
        {{image}} bash /scripts/srcinfo.sh

# Start <pkg>.service from the built packages in a booted Arch container and
# check that it answers on each port.
service-test pkg +ports:
    scripts/service-test.sh {{pkg}} {{ports}}
