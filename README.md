# aur-packages

Arch Linux PKGBUILDs I maintain on the [AUR](https://aur.archlinux.org/), built and checked in clean containers.

Each directory is one AUR package and mirrors its AUR git repo
(`ssh://aur@aur.archlinux.org/<pkg>.git`). The AUR stays the place users install from.

## mesh-llm and Skippy

Two sets that install the same files and conflict with each other:

- `mesh-llm`, `skippy`, `skippy-native-runtime-cuda`, `-rocm` build everything from source (the runtimes from
  Skippy's pinned llama.cpp and patches); the CUDA runtime takes hours.
- `*-bin` repackage upstream's release archives unchanged: `mesh-llm-bin` (the host binary), `skippy-bin`,
  `skippy-native-runtime-bin` (CPU) and `skippy-native-runtime-{vulkan,cuda,rocm}-bin`.

Runtimes go to `/usr/lib/skippy/native-runtimes`, where both binaries find them without configuration.
`mesh-llm` ships a sandboxed system service (`systemctl enable --now mesh-llm`, options in `/etc/conf.d/mesh-llm`);
`just service-test mesh-llm 9337 3131` starts it from the built packages in a booted Arch container.

## Build

Needs rootless podman and `just`.

```sh
just build <pkg>    # clean build in a throwaway archlinux:base-devel container, then namcap
just chroot <pkg>   # as an Arch package maintainer builds: pkgctl in a clean devtools chroot (root podman)
just srcinfo <pkg>  # regenerate .SRCINFO after editing a PKGBUILD
```

Packages land in `out/<pkg>/`. When `<pkg>` depends on a package from another directory here (`mesh-llm` on
`skippy`'s runtime), `just build` builds that one first and installs it in the container. On GitHub, `.github/workflows/build.yml` runs the same build for every
package directory a push or PR changes (or `gh workflow run build -f pkg=<pkg>`), checks that
`.SRCINFO` is current and uploads the packages as an artifact. Each build starts from a fresh container, so a missing
`makedepends` fails here instead of on a user's machine.

Every Wednesday, `.github/workflows/chroot.yml` builds all packages with `just chroot`.

Every night, `.github/workflows/canary.yml` builds `mesh-llm` and `skippy` from upstream's `main` and the Skippy commit
it pins instead of their releases (`scripts/canary.sh` rewrites the two PKGBUILDs), so an upstream change that breaks
the packaging shows up before the next release. Every Monday, `build.yml` builds all packages.

For running and testing the result, use an Arch distrobox (`os dx::create-arch` in
[nix-config](https://github.com/kleinbem/nix-config)).

## License

PKGBUILDs and helper files are under [0BSD](LICENSE), the AUR default.
The packaged software keeps its own license.
