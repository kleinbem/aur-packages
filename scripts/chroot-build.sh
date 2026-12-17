#!/usr/bin/env bash
# Runs in the container scripts/chroot.sh starts: builds /src with
# `pkgctl build` and copies the packages to /out. LOCAL_DEPS_FILES lists this
# repo's packages (under /deps) to install into the chroot first.
set -euo pipefail

pacman -Syu --noconfirm --needed devtools namcap >/dev/null
# systemd-nspawn reads the machine ID, which a container image lacks.
systemd-machine-id-setup
# devtools runs each build in a systemd slice, which needs systemd as PID 1.
# In this container nspawn keeps the container's own unit instead; the chroot,
# its packages and makepkg.conf stay devtools' own.
grep -q -- '--slice=' /usr/bin/arch-nspawn
sed -i 's/^\t--slice=.*/\t--keep-unit/' /usr/bin/arch-nspawn

useradd -m builder
echo 'builder ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/builder
mkdir -p /build
cp -r /src/. /build/
chown -R builder /build

installs=()
for f in ${LOCAL_DEPS_FILES:-}; do installs+=(-I "$f"); done

# pkgctl builds a package that isn't in an Arch repo against extra.
su builder -c "cd /build && pkgctl build ${installs[*]}"

for p in /build/*.pkg.tar.*; do
    [[ $p == *.sig ]] && continue
    cp "$p" /out/
done
echo "==> done: $(ls /out)"
