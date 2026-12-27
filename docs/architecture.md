# Architecture — aur-packages

```mermaid
flowchart LR
  Canary["scripts/canary.sh"] --> Rewrite["scripts/rewrite_pkgbuild.py"]
  Rewrite --> PKGBUILDs["mesh-llm/PKGBUILD + skippy/PKGBUILD"]
  PKGBUILDs --> Build["scripts/build.sh (Arch container + namcap)"]
  Build --> Chroot["scripts/chroot.sh (pkgctl clean chroot)"]
```

## Components

| Component | Purpose | Key Files |
|---|---|---|
| Package Definitions | Arch `PKGBUILD` and `.SRCINFO` pairs for `mesh-llm`, `skippy`, and GPU runtimes. | `mesh-llm/PKGBUILD`, `skippy/PKGBUILD`, `skippy-native-runtime-cuda/PKGBUILD` |
| Build & Validation Harness | Resolves local package dependency order, builds inside fresh Arch containers, runs `namcap`, and tests systemd units. | `justfile`, `scripts/build.sh`, `scripts/local-deps.sh`, `scripts/chroot.sh`, `scripts/service-test.sh` |
| Canary Pinning | Fetches upstream `mesh-llm` and pinned `skippy` commits, repacks tarballs, and updates `PKGBUILD` versions and checksums. | `scripts/canary.sh`, `scripts/rewrite_pkgbuild.py` |
| Automated Tests & CI | Unit tests for PKGBUILD rewriting plus GitHub Actions build/chroot/canary/lint workflows. | `tests/test_rewrite_pkgbuild.py`, `.github/workflows/scripts.yaml`, `.github/workflows/build.yml` |

## Invariants

1. **Exact PKGBUILD edits:** `scripts/rewrite_pkgbuild.py` fails loudly if any substitution matches 0 or >1 times or if `sha256sums` indices are out of range.
2. **Clean container builds:** All local and CI builds run inside fresh Arch containers and fail on any `namcap` `E:` error.
