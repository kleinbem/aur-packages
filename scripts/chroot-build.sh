#!/usr/bin/env bash
# Runs in the container scripts/chroot.sh starts: builds /src with
# `pkgctl build` and copies the packages and namcap logs to /out. The
# arguments are this repo's packages (under /deps) to install into the chroot
# first.
set -euo pipefail

pacman -Syu --noconfirm --needed devtools namcap >/dev/null
# systemd-nspawn reads the machine ID, which a container image lacks.
systemd-machine-id-setup
# devtools runs each build in a systemd slice, which needs systemd as PID 1.
# In this container nspawn keeps the container's own unit instead; the chroot,
# its packages and makepkg.conf stay devtools' own.
# no-link: devtools expects a systemd host; a container is our setup, not a bug.
grep -q -- '--slice=' /usr/bin/arch-nspawn
sed -i 's/^\t--slice=.*/\t--keep-unit/' /usr/bin/arch-nspawn

useradd -m builder
install -m 0440 /dev/stdin /etc/sudoers.d/builder <<<'builder ALL=(ALL) NOPASSWD: ALL'
mkdir -p /build
cp -r /src/. /build/
chown -R builder /build

installs=()
for f in "$@"; do installs+=(-I "$f"); done

# pkgctl builds a package that isn't in an Arch repo against extra.
cd /build
sudo -H -u builder pkgctl build "${installs[@]}"

shopt -s nullglob
pkgs=(/build/*.pkg.tar.zst)
logs=(/build/*-namcap.log)
((${#pkgs[@]})) || { echo "==> no packages in /build" >&2; exit 1; }
cp "${pkgs[@]}" "${logs[@]}" /out/
for log in "${logs[@]}"; do
  echo "==> ${log##*/}"
  cat "$log"
done
