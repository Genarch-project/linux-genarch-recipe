# PKGBUILD Knobs

All build and Kconfig knobs are declared at the top of [`PKGBUILD`](../PKGBUILD) using `: "${_knob:=default}"` and can be overridden on the `makepkg` command line or via environment variables:

```bash
makepkg -s _rt_patches=yes _rt_feature_drops=accept
```

Boolean (`yes`/`no`) knobs enable only on the exact string `yes`.

## Core & Preemption

| Knob | Default | Description |
| --- | --- | --- |
| `_cachy_config` | `yes` | Enable CachyOS kernel config (`CONFIG_CACHY`). |
| `_rt_patches` | `no` | Enable `PREEMPT_RT` (drops Rust, THP, ZFS, NUMA balancing, queued rwlocks). |
| `_rt_feature_drops` | `abort` | Behavior when `_rt_patches=yes` conflicts with requested features (`abort` / `accept`). |
| `_preempt` | `full` | Preemption model (`full`, `voluntary`, `none`). |
| `_HZ_ticks` | `600` | Timer frequency in Hz. |
| `_tickrate` | `full` | Tick mode (`full`, `idle`, `periodic`). |
| `_hugepage` | `always` | Transparent Huge Pages default (`always`, `madvise`). |
| `_per_gov` | `no` | Set CPUFreq default governor to `performance`. |
| `_tcp_bbr` | `yes` | Enable TCP BBR congestion control. |

## Toolchain, LTO & PGO

| Knob | Default | Description |
| --- | --- | --- |
| `_use_llvm_lto` | `thin` | LLVM LTO mode (`thin`, `full`, `none`). |
| `_kernel_cc_flags` | `-march=native -mtune=native -falign-functions=32 -falign-loops=32 -ffp-contract=fast -funroll-loops -mprefer-vector-width=256 -Wno-ignored-attributes` | Extra Clang flags owned by the recipe. |
| `_use_kcfi` | `no` | Enable Kernel Control Flow Integrity (kCFI). |
| `_autofdo` | `yes` | Enable AutoFDO support. |
| `_autofdo_profile_name` | `""` | Optional AutoFDO profile filename in `$startdir`. |
| `_propeller` | `yes` | Enable Propeller support. |
| `_propeller_profiles` | `no` | Use local Propeller CC/LD profiles in `$startdir`. |
| `_profile_build` | `no` | Build side-by-side `linux-genarch-profile` package with unstripped `vmlinux`. |
| `_build_debug` | `yes` | Build `-dbg` package with unstripped `vmlinux`. |

## Config & Host Tuning

| Knob | Default | Description |
| --- | --- | --- |
| `_makenconfig` | `no` | Run `make nconfig` during `prepare()`. |
| `_makexconfig` | `no` | Run `make xconfig` during `prepare()`. |
| `_localmodcfg` | `no` | Run `localmodconfig` using `_localmodcfg_path`. |
| `_localmodcfg_path` | `$HOME/.config/modprobed.db` | Path to `modprobed.db` for `_localmodcfg=yes`. |
| `_use_current` | `no` | Base config on `/proc/config.gz` instead of repo `config`. |
| `_host_tune` | `yes` | Apply host-oriented Kconfig tuning. |
| `_nr_cpus` | `192` | `CONFIG_NR_CPUS` value. |
| `_zswap` | `off` | Zswap state (`on` / `off`). |
| `_zram_comp` | `lz4` | Default ZRAM compressor. |
| `_amd_pstate_mode` | `active` | Default `amd_pstate` driver mode. |
| `_pcie_aspm` | `powersave` | Default PCIe ASPM policy. |

## Out-of-Tree Modules

Changing any of these three knobs alters `source[]`; run `updpkgsums` before building.

| Knob | Default | Description |
| --- | --- | --- |
| `_build_zfs` | `no` | Build OpenZFS module package (incompatible with `_rt_patches=yes`). |
| `_build_nvidia_open` | `no` | Build NVIDIA open kernel modules package. |
| `_build_r8125` | `no` | Build Realtek r8125 module package. |

## Security, Hardening & Debugging

| Knob | Default | Description |
| --- | --- | --- |
| `_hardened` | `no` | Enable kernel hardening preset. |
| `_cpu_mitigations` | `off` | CPU vulnerability mitigations (`on` / `off`). |
| `_io_uring` | `on` | `CONFIG_IO_URING` state (`on` / `off`). |
| `_kstack_erase` | `off` | Erase kernel stack on syscall exit (`on` / `off`). |
| `_lsm_stack` | `default` | Linux Security Module stack selection. |
| `_module_sig` | `auto` | Kernel module signing policy. |
| `_capture_chain` | `no` | Enable crash/capture chain diagnostics. |
| `_sanitizer` | `none` | Kernel sanitizer selection (`none`, etc.). |
| `_lockdep` | `off` | Enable `LOCKDEP` (`on` / `off`). |
| `_kmemleak` | `off` | Enable `DEBUG_KMEMLEAK` (`on` / `off`). |
| `_latency_tracers` | `off` | Enable kernel latency tracers (`on` / `off`). |
