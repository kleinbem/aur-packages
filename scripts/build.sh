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

# Packages of this repo that the PKGBUILD depends on, from the directories in
# LOCAL_DEPS (just build built them into /deps): the AUR has them, the Arch
# repos that makepkg --syncdeps uses don't. A package counts when its name or
# one of its provides is wanted.
wanted=$(sed -nE 's/^\s*(check|make)?depends(_[a-z0-9_]+)? = ([^<>=: ]+).*/\3/p' /src/.SRCINFO | sort -u)
local_deps=()
for dir in ${LOCAL_DEPS:-}; do
    for f in /deps/"$dir"/*.pkg.tar.*; do
        [[ -f $f ]] || continue
        names=$(pacman -Qip "$f" | sed -nE 's/^(Name|Provides) *: //p' | tr ' ' '\n' | sed -E 's/[<>=].*//')
        if grep -qxF -f <(echo "$wanted") <<<"$names"; then
            local_deps+=("$f")
        fi
    done
done
if (( ${#local_deps[@]} )); then
    echo "==> local dependencies: ${local_deps[*]##*/}"
    pacman -U --noconfirm "${local_deps[@]}" >/dev/null
fi

mkdir -p /cache/cargo /cache/pnpm /cache/sources /build
cp -r /src/. /build/
chown -R builder /build /cache

# namcap exits 0 either way: an error (" E: ") fails the build, warnings are
# listed. The -bin packages carry upstream's binaries and their warnings.
namcap_errors=0
namcap_check() {
    local out
    out=$(namcap "$1")
    [[ -z $out ]] && return
    echo "$out" | tee -a /out/namcap.txt
    if grep -q ' E: ' <<<"$out"; then namcap_errors=1; fi
}
: >/out/namcap.txt

echo '==> namcap PKGBUILD'
namcap_check /build/PKGBUILD

su builder -c '
    export CARGO_HOME=/cache/cargo
    export npm_config_store_dir=/cache/pnpm
    export SRCDEST=/cache/sources
    export PKGDEST=/build/pkgs
    cd /build && makepkg --syncdeps --cleanbuild --noconfirm
'

echo '==> namcap packages'
for p in /build/pkgs/*.pkg.tar.*; do
    namcap_check "$p"
    cp "$p" /out/
done
if (( namcap_errors )); then
    echo '==> namcap reported errors (E:), see above' >&2
    exit 1
fi
echo "==> done: $(ls /out)"
