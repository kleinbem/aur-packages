#!/usr/bin/env bash
# Builds <pkg> with `pkgctl build`, as an Arch package maintainer does: a clean
# devtools chroot with Arch's own makepkg.conf, then namcap and an install
# test. Packages of this repo that <pkg> depends on are built the same way
# first, unless out/chroot/ has them. Results go to out/chroot/<pkg>/.
set -euo pipefail
cd "$(dirname "$0")/.."
pkg=${1:?usage: chroot.sh <pkg>}
pkg=${pkg%/}
image=ghcr.io/archlinux/archlinux:base-devel
# Root podman: mkarchroot's mounts fail in a rootless container.
read -ra podman <<<"${PODMAN:-sudo podman}"

deps=()
for dir in $(scripts/local-deps.sh "$pkg"); do
  compgen -G "out/chroot/$dir/*.pkg.tar.*" >/dev/null || scripts/chroot.sh "$dir"
  for f in out/chroot/"$dir"/*.pkg.tar.*; do
    [[ $f != *-debug-* ]] && deps+=("/deps/${f#out/}")
  done
done

mkdir -p "out/chroot/$pkg"
rm -f "out/chroot/$pkg"/*.pkg.tar.*
# systemd-nspawn needs every capability, a writable cgroup tree, and /run on a
# tmpfs (it refuses to clean up on a disk filesystem).
"${podman[@]}" run --rm --privileged --cgroupns=host --tmpfs /run \
  -e LOCAL_DEPS_FILES="${deps[*]}" \
  -v "$PWD/$pkg":/src:ro,Z \
  -v "$PWD/out/chroot/$pkg":/out:Z \
  -v "$PWD/out":/deps:ro,z \
  -v "$PWD/scripts":/scripts:ro,Z \
  "$image" bash /scripts/chroot-build.sh
