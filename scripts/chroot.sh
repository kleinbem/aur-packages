#!/usr/bin/env bash
# Builds <pkg> with `pkgctl build`, as an Arch package maintainer does: a clean
# devtools chroot with Arch's own makepkg.conf; pkgctl then runs namcap and
# installs the result. Packages of this repo that <pkg> depends on are built
# the same way first, unless out/chroot/ has their current version. Results
# and namcap logs go to out/chroot/<pkg>/.
set -euo pipefail
cd "$(dirname "$0")/.."
pkg=${1:?usage: chroot.sh <pkg>}
pkg=${pkg%/}
image=ghcr.io/archlinux/archlinux:base-devel
# Root podman: mkarchroot's mounts fail in a rootless container.
read -ra podman <<<"${PODMAN:-sudo podman}"

srcinfo() { sed -nE "s/^\s*$2 = //p" "$1/.SRCINFO"; }
# Prints the package file of <name> <ver> in out/chroot/<dir>/, if built.
built() {
  local files=(out/chroot/"$1/$2-$3"-*.pkg.tar.zst)
  [[ -e ${files[0]} ]] && echo "${files[0]}"
}

deps=()
mapfile -t dirs < <(scripts/local-deps.sh "$pkg")
for dir in "${dirs[@]}"; do
  ver=$(srcinfo "$dir" pkgver)-$(srcinfo "$dir" pkgrel)
  mapfile -t names < <(sed -nE 's/^pkgname = //p' "$dir/.SRCINFO")
  for name in "${names[@]}"; do
    built "$dir" "$name" "$ver" >/dev/null || { scripts/chroot.sh "$dir"; break; }
  done
  for name in "${names[@]}"; do
    f=$(built "$dir" "$name" "$ver") ||
      { echo "chroot.sh: no $name $ver in out/chroot/$dir" >&2; exit 1; }
    deps+=("/deps/${f#out/chroot/}")
  done
done

mkdir -p "out/chroot/$pkg"
rm -f "out/chroot/$pkg"/*.pkg.tar.*
# systemd-nspawn needs every capability, a writable cgroup tree, and /run on a
# tmpfs (it refuses to clean up on a disk filesystem).
"${podman[@]}" run --rm --privileged --cgroupns=host --tmpfs /run \
  -v "$PWD/$pkg":/src:ro,Z \
  -v "$PWD/out/chroot/$pkg":/out:z \
  -v "$PWD/out/chroot":/deps:ro,z \
  -v "$PWD/scripts":/scripts:ro,Z \
  "$image" bash /scripts/chroot-build.sh "${deps[@]}"
