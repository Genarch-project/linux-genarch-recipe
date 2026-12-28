# PKGBUILD Knobs

All build and Kconfig knobs are declared at the top of [`PKGBUILD`](../PKGBUILD) using `: "${_knob:=default}"` and can be overridden on the `makepkg` command line or via environment variables:

```bash
makepkg -s _use_llvm_lto=full _futex_affine=yes
```

Boolean (`yes`/`no`) knobs enable only on the exact string `yes`. Skip-when-unset knobs (`_zswap`, `_cpu_mitigations`, `_kstack_erase`, `_lsm_stack`, `_module_sig`, `_sanitizer`, `_lockdep`, `_kmemleak`, `_latency_tracers`) only write Kconfig when explicitly passed by the caller.

Tree-owned defaults (`CONFIG_SCHED_BORE=y`, `CONFIG_SCHED_POC_SELECTOR=y`, `CONFIG_CACHY=y`, `CONFIG_CC_OPTIMIZE_FOR_PERFORMANCE_O3=y`, `CONFIG_TCP_CONG_BBR3=m`) live in [`config`](../config) and have no PKGBUILD override.

## Toolchain, LTO & PGO

| Knob | Default | Description |
| --- | --- | --- |
| `_use_llvm_lto` | `thin` | LLVM LTO mode (`thin`, `thin-dist`, `full`, `none`). |
| `_autofdo` | `yes` | Enable AutoFDO support (`CONFIG_AUTOFDO_CLANG`). |
| `_autofdo_profile_name` | `""` | AutoFDO profile filename beside `PKGBUILD` (in `$startdir`). |
| `_propeller` | `yes` | Enable Propeller support (`CONFIG_PROPELLER_CLANG`). |
| `_propeller_profiles` | `no` | Consume `propeller_{cc,ld}_profile.txt` from `$startdir` (`auto`, `yes`, `no`). |
| `_profile_build` | `no` | Append `-profile` to `pkgbase` (`linux-genarch-profile`) for side-by-side PGO training kernels. |
| `_capture_chain` | `no` | Enable crash-capture chain (`PSTORE_CONSOLE`, `WQ_WATCHDOG`, `PANIC_ON_OOPS`, `PANIC_TIMEOUT=10`, lockup panics, SysRq). |
| `_processor_opt` | `""` | CPU µarch target (`GENERIC_V1..4`, `ZEN4`, `NATIVE`; empty defaults to `X86_NATIVE_CPU`). |
| `_kernel_cc_flags` | `-march=native -mtune=native -falign-functions=32 -falign-loops=32 -ffp-contract=fast -funroll-loops -mprefer-vector-width=256 -Wno-ignored-attributes` | Extra Clang `KCFLAGS` owned by the recipe (`makepkg.conf` never reaches kbuild). |

## Scheduler, Timing & VM

| Knob | Default | Description |
| --- | --- | --- |
| `_HZ_ticks` | `600` | Timer frequency in Hz (`100`, `250`, `300`, `500`, `600`, `750`, `1000`). |
| `_tickrate` | `full` | Tick mode (`periodic`, `idle`, `full`). |
| `_preempt` | `full` | Preemption model (`full`, `lazy`). |
| `_hugepage` | `always` | Transparent Huge Pages default (`always`, `madvise`). |
| `_futex_affine` | `no` | Enable `CONFIG_SCHED_FUTEX_AFFINE` (prefer waker's LLC on futex wakeup). |
| `_zswap` | `off` | Zswap policy (`off`, `on` [= `on:zstd`], or `on:<comp>` for `deflate`/`lzo`/`842`/`lz4`/`lz4hc`/`zstd`). Explicit value overrides `_host_tune`'s `ZSWAP=n`. |

## AMD & Host Tuning

| Knob | Default | Description |
| --- | --- | --- |
| `_host_tune` | `yes` | Disable `MAXSMP`, cap `NR_CPUS` to `_nr_cpus`, and disable `ZSWAP` unless `_zswap` is explicitly set. |
| `_nr_cpus` | `192` | `CONFIG_NR_CPUS` value (`2..512`; requires `_host_tune=yes`). |
| `_amd_pstate_mode` | `active` | Default `amd_pstate` driver mode (`active`, `passive`, `guided`, `disabled`). |
| `_amd_private_color` | `no` | Enable `CONFIG_AMD_PRIVATE_COLOR` in `amdgpu`. |
| `_per_gov` | `no` | Set CPUFreq default governor to `performance`. |
| `_tcp_bbr` | `yes` | Set `DEFAULT_TCP_CONG="bbr"` with `NET_SCH_FQ`, keeping `CUBIC` and `TCP_CONG_BBR3` as modules. |

## Security & Hardening

| Knob | Default | Description |
| --- | --- | --- |
| `_cpu_mitigations` | `off` | Build-time counterpart of `mitigations=` (`full`, `off`). |
| `_hardened` | `no` | Enable hardening preset (`IOMMU_DEFAULT_DMA_STRICT`, `INIT_ON_FREE_DEFAULT_ON`, `BUG_ON_DATA_CORRUPTION`). |
| `_use_kcfi` | `no` | Enable Clang Kernel Control Flow Integrity (`CONFIG_CFI`). |
| `_kstack_erase` | `off` | Erase kernel stack on syscall exit (`off`, `on`). |
| `_lsm_stack` | `default` | Linux Security Module stack order (`default`, `minimal`, `apparmor`, `selinux`, `tomoyo`). |
| `_module_sig` | `auto` | Kernel module signing policy (`auto`, `force`, `off`). |

## Diagnostics & Debugging

| Knob | Default | Description |
| --- | --- | --- |
| `_build_debug` | `yes` | Build `-dbg` package with unstripped `vmlinux` (required for PGO training). |
| `_sanitizer` | `none` | Kernel sanitizer (`none`, `kasan`, `kcsan`, `ubsan`). |
| `_lockdep` | `off` | Enable `LOCKDEP` (`off`, `on`). |
| `_kmemleak` | `off` | Enable `DEBUG_KMEMLEAK` (`off`, `on`, `bootonly`). |
| `_latency_tracers` | `off` | Enable `IRQSOFF_TRACER` and `PREEMPT_TRACER` (`off`, `on`). |

## Config Workflow

| Knob | Default | Description |
| --- | --- | --- |
| `_makenconfig` | `no` | Run `make nconfig` during `prepare()`. |
| `_makexconfig` | `no` | Run `make xconfig` during `prepare()`. |
| `_localmodcfg` | `no` | Run `localmodconfig` using `_localmodcfg_path`. |
| `_localmodcfg_path` | `${XDG_DATA_HOME:-$HOME/.local/share}/modprobed-db/modprobed.db` | Path to `modprobed.db` for `_localmodcfg=yes`. |
| `_use_current` | `no` | Base config on `/proc/config.gz` instead of repo `config`. |

## Out-of-Tree Modules

Changing any of these three knobs alters `source[]`; run `updpkgsums` before building.

| Knob | Default | Description |
| --- | --- | --- |
| `_build_zfs` | `no` | Build OpenZFS module package. |
| `_build_nvidia_open` | `no` | Build NVIDIA open kernel modules package (Turing+). |
| `_build_r8125` | `no` | Build Realtek r8125 module package. |
