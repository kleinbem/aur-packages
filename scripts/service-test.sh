#!/usr/bin/env bash
# Boots Arch with systemd in a container, installs the built <pkg> with its
# dependencies from out/ and checks that <pkg>.service starts and answers on
# each given port. Needs `just build <pkg>` first.
set -euo pipefail
cd "$(dirname "$0")/.."
pkg=${1:?usage: service-test.sh <pkg> <port>...}
shift
image=docker.io/library/archlinux:base-devel
name=aur-service-test-$pkg

deps=$(scripts/local-deps.sh "$pkg")
mapfile -t dirs <<<"$pkg${deps:+$'\n'$deps}"
pkgs=()
for dir in "${dirs[@]}"; do
  for f in out/"$dir"/*.pkg.tar.*; do
    [[ -f $f && $f != *-debug-* ]] && pkgs+=("/out/${f#out/}")
  done
done
(( ${#pkgs[@]} )) || { echo "no packages in out/$pkg: run just build $pkg" >&2; exit 1; }

podman rm -f "$name" >/dev/null 2>&1 || true
trap 'podman rm -f "$name" >/dev/null 2>&1 || true' EXIT
# --privileged: the unit's sandboxing sets up mount namespaces.
podman run -d --name "$name" --systemd=always --privileged \
  -v "$PWD/out":/out:ro,z "$image" /sbin/init >/dev/null
x() { podman exec "$name" bash -euo pipefail -c "$1"; }

booted=
for (( i = 0; i < 60; i++ )); do
  # A container boots "degraded" (some mounts fail), with a non-zero exit.
  # shellcheck disable=SC2016  # expands in the container
  if x '[[ $(systemctl is-system-running 2>/dev/null || true) == @(running|degraded) ]]'; then
    booted=1
    break
  fi
  sleep 1
done
[[ $booted ]] || { echo "systemd did not boot within 60 s" >&2; exit 1; }
x "pacman -Syu --noconfirm --needed curl >/dev/null && pacman -U --noconfirm ${pkgs[*]} >/dev/null"
x "systemd-analyze verify /usr/lib/systemd/system/$pkg.service"
x "systemctl start $pkg" ||
  { x "journalctl -u $pkg --no-pager -o cat | tail -40"; exit 1; }
for port in "$@"; do
  # Any HTTP answer counts: the API has no page at /.
  x "curl -s --max-time 10 --retry 30 --retry-connrefused --retry-delay 1 --retry-max-time 90 -o /dev/null http://127.0.0.1:$port/" ||
    { x "journalctl -u $pkg --no-pager -o cat | tail -40"; echo "$pkg.service: no answer on port $port" >&2; exit 1; }
done
# Up and not restarted since the start.
x "systemctl is-active $pkg >/dev/null && [[ \$(systemctl show $pkg -p NRestarts --value) == 0 ]]" ||
  { x "journalctl -u $pkg --no-pager -o cat | tail -40"; exit 1; }
echo "==> $pkg.service: active, ports $* answer, $(x "systemd-analyze security $pkg.service | tail -1")"
