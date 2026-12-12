#!/usr/bin/env bash
# Runs inside a fresh archlinux:base-devel container.
# /src = package dir (read-only), /out = results, /deps = all of out/ (read-only),
# /cache = cargo/pnpm/source cache volume.
set -euo pipefail

pacman -Syu --noconfirm --needed git namcap >/dev/null

# makepkg refuses to run as root; build as an unprivileged user with
# passwordless sudo so `makepkg -s` can install dependencies.
useradd -m builder
echo 'builder ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/builder

# Packages of this repo that the PKGBUILD depends on (just build put them in
# /deps): the AUR has them, the Arch repos that makepkg --syncdeps uses don't.
wanted=$(sed -nE 's/^\s*(check|make)?depends(_[a-z0-9_]+)? = ([^<>=: ]+).*/\3/p' /src/.SRCINFO | sort -u)
local_deps=()
for f in /deps/*/*.pkg.tar.*; do
    [[ -f $f ]] || continue
    if grep -qxF "$(pacman -Qqp "$f")" <<<"$wanted"; then
        local_deps+=("$f")
    fi
done
if (( ${#local_deps[@]} )); then
    echo "==> local dependencies: ${local_deps[*]##*/}"
    pacman -U --noconfirm "${local_deps[@]}" >/dev/null
fi

mkdir -p /cache/cargo /cache/pnpm /cache/sources /build
cp -r /src/. /build/
chown -R builder /build /cache

echo '==> namcap PKGBUILD'
namcap /build/PKGBUILD || true

su builder -c '
    export CARGO_HOME=/cache/cargo
    export npm_config_store_dir=/cache/pnpm
    export SRCDEST=/cache/sources
    export PKGDEST=/build/pkgs
    cd /build && makepkg --syncdeps --cleanbuild --noconfirm
'

echo '==> namcap packages'
for p in /build/pkgs/*.pkg.tar.*; do
    namcap "$p" || true
    cp "$p" /out/
done
echo "==> done: $(ls /out)"
