# Linux genarch recipe

Arch `PKGBUILD` (`linux-genarch`) that builds a Clang/ld.lld ThinLTO kernel from the tracked `linux-genarch` 7.4-rc branch with the CachyOS config plus AutoFDO and Propeller enabled by default and profile inputs supplied separately.

## Build

```bash
makepkg -s          # normal build -> linux-genarch
makepkg -s _profile_build=yes   # profile variant -> linux-genarch-profile (unstripped vmlinux)
```

Knobs live at the top of `PKGBUILD` as `_name=value` variables and are documented in [`docs/knobs.md`](docs/knobs.md); `_profile_build=yes` selects the profile package used for training. `prepare()` writes the kernel config. Kconfig resolves dependencies before the final config is saved.

## Profile-guided builds

`tools/pgo/pgo-in-one-go.sh` runs one phase per invocation on bare metal:

```bash
./tools/pgo/pgo-in-one-go.sh --phase 1   # build profiling kernel
./tools/pgo/pgo-in-one-go.sh --phase 2   # collect AutoFDO profile, build AutoFDO kernel
./tools/pgo/pgo-in-one-go.sh --phase 3   # collect Propeller profiles, build production kernel
```

Each phase prints what to reboot into or install; it never reboots or installs for you. `tools/pgo/realworld-workload.sh` is the default workload driver.

## Verification

```bash
bash -n PKGBUILD
bash -n tools/pgo/pgo-in-one-go.sh
bash -n tools/pgo/realworld-workload.sh
makepkg --printsrcinfo
```

Automated-edit conventions are in `.github/copilot-instructions.md`; architectural notes and pitfalls are in `AGENTS.md`.
