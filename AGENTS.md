# aur-packages

Arch Linux AUR `PKGBUILD` recipes and containerized build/canary harness for `mesh-llm` and `skippy`.

## Layout

| Path | Responsibility |
|---|---|
| `mesh-llm/`, `mesh-llm-bin/` | `PKGBUILD` and `.SRCINFO` for `mesh-llm` (source + prebuilt). |
| `skippy/`, `skippy-bin/`, `skippy-native-runtime-*/` | `PKGBUILD` and `.SRCINFO` for Skippy and its CUDA/ROCm/Vulkan runtimes. |
| `scripts/` | Containerized `makepkg` + `namcap` build harness (`build.sh`, `chroot.sh`, `canary.sh`, `rewrite_pkgbuild.py`, `srcinfo.sh`, `service-test.sh`). |
| `tests/` | Hermetic unit tests for PKGBUILD rewriting (`test_rewrite_pkgbuild.py`). |
| `justfile` | Local entry points (`just build <pkg>`, `just srcinfo <pkg>`, `just chroot <pkg>`). |

## Conventions

- Regenerate `.SRCINFO` via `just srcinfo <pkg>` after any `PKGBUILD` change.
- Run `python3 -m unittest discover -s tests -p 'test_*.py' -v` and `bash -n scripts/*.sh` after changing scripts.
- See `docs/architecture.md` for the dependency and canary pipeline.
