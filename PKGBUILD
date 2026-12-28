# Maintainer: Peter Jung ptr1337 <admin@ptr1337.dev>
# Maintainer: Piotr Gorski <piotrgorski@cachyos.org>
# Maintainer: Vasiliy Stelmachenok <ventureo@cachyos.org>
# Contributor: Jan Alexander Steffens (heftig) <jan.steffens@gmail.com>
# Contributor: Tobias Powalowski <tpowa@archlinux.org>
# Contributor: Thomas Baechler <thomas@archlinux.org>

### BUILD OPTIONS
# Yes/no knobs below enable only on the exact value "yes"; any other value
# (including "no" and non-empty junk) disables them. Enum knobs name their
# accepted values where they are declared and reject anything else in
# prepare().

### Selecting CachyOS config
: "${_cachy_config:=yes}"

### CPU scheduler
# BORE is compiled into the kernel tree this recipe tracks: init/Kconfig carries
# `config SCHED_BORE` (default y) and `config SCHED_POC_SELECTOR` (default y),
# so there is no scheduler patch to fetch and no variant to choose. The former
# _cpusched enum (cachyos, eevdf, bore, bmq, hardened, muqss, rt, rt-bore), the
# MuQSS patch-version pin and the BMQ/Hardened source cases are gone with it.
# prepare() asserts both symbols exist before writing them, so a tree that
# loses BORE fails with a named reason instead of a silent no-op.
#
# Piece-of-cake idle selector stays on: it short-circuits select_idle_cpu with a
# cached bitmap and does not affect scheduler fairness.

### Realtime preemption
# 'no'  - PREEMPT or PREEMPT_LAZY per _preempt (default)
# 'yes' - forces PREEMPT_RT. Consequences, all handled by this file:
#         THP unavailable (mm/Kconfig: depends on !PREEMPT_RT), ZFS dropped
#         (CDDL-only module vs GPL-only symbols), nvidia-open forced with
#         IGNORE_PREEMPT_RT_PRESENCE=1, NUMA balancing and queued rwlocks off,
#         Rust off (PREEMPT_RT turns spinlock_t into an rt_mutex carrier and
#         rust/kernel/block/mq/tag_set.rs does not build against it as of
#         7.4-rc1). The CachyOS patch sets ship no RT patches, so this selects
#         the preemption model only.
: "${_rt_patches:=no}"

### Tweak kernel options prior to a build via nconfig
: "${_makenconfig:=no}"

### Tweak kernel options prior to a build via xconfig
: "${_makexconfig:=no}"

# Compile ONLY used modules to VASTLYreduce the number of modules built
# and the build time.
#
# To keep track of which modules are needed for your specific system/hardware,
# give module_db script a try: https://aur.archlinux.org/packages/modprobed-db
# This PKGBUILD reads the database kept if it exists
#
# More at this wiki page ---> https://wiki.archlinux.org/index.php/Modprobed-db
: "${_localmodcfg:=no}"

# Path to the list of used modules
: "${_localmodcfg_path:="$HOME/.config/modprobed.db"}"

# Use the current kernel's .config file
# Enabling this option will use the .config of the RUNNING kernel rather than
# the ARCH defaults. Useful when the package gets updated and you already went
# through the trouble of customizing your config options.  NOT recommended when
# a new kernel is released, but again, convenient for package bumps.
: "${_use_current:=no}"

### Set performance governor as default
: "${_per_gov:=no}"

### Select BBR as the default TCP congestion control
# Writes DEFAULT_TCP_CONG="bbr", DEFAULT_BBR and NET_SCH_FQ (and keeps CUBIC
# around as a module). It does NOT select a "BBRv3": CONFIG_TCP_CONG_BBR3 still
# exists in 7.3 (net/ipv4/Kconfig) and is merely off - this block simply never
# wrote it, and the old name _tcp_bbr3 promised a variant it did not select.
# The old spelling still works, with a warning, because it appears in every
# downstream howto.
if [ -n "${_tcp_bbr3+set}" ] && [ -z "${_tcp_bbr+set}" ]; then
    _tcp_bbr="$_tcp_bbr3"
    printf '>>> WARNING: _tcp_bbr3 is deprecated and no longer names a BBRv3; use _tcp_bbr (carrying over %s)\n' "$_tcp_bbr" >&2
fi
: "${_tcp_bbr:=yes}"

### Running with a 1000HZ, 750Hz, 600 Hz, 500Hz, 300Hz, 250Hz and 100Hz tick rate
: "${_HZ_ticks:=600}"

## Choose between periodic, idle or full
### Full tickless can give higher performances in various cases but, depending on hardware, lower consistency.
: "${_tickrate:=full}"

## Choose between full or lazy
# Full: Makes all non-critical kernel code preemptible to reduce latency
# Lazy: Same as full but instead of preempting immediately it waits for signals from the scheduler
#       in an attempt to boost throughput.
#       In practice, this doesn't seem to perform well as both throughput and latency suffer
#       compared to full.
#
# IGNORED under _rt_patches=yes: PREEMPT_RT is forced, so a
# PREEMPT/PREEMPT_LAZY choice cannot apply. Because the default is applied here
# rather than by the caller, "the caller asked for this" has to be recorded
# *before* the default lands - otherwise prepare() cannot tell a deliberate
# _preempt=full under _rt_patches=yes (a contradiction worth stopping for) from
# this file's own default (not a contradiction at all).
_preempt_explicit="${_preempt+set}"
: "${_preempt:=full}"

### Transparent Hugepages
# ATTENTION - one of two predefined values should be selected!
# 'always' - always enable THP
# 'madvise' - madvise, prevent applications from allocating more memory resources than necessary
# More infos here:
# https://access.redhat.com/documentation/en-us/red_hat_enterprise_linux/7/html/performance_tuning_guide/sect-red_hat_enterprise_linux-performance_tuning_guide-configuring_transparent_huge_pages
#
# UNAVAILABLE under _rt_patches=yes: mm/Kconfig gates the entire THP menu
# (`menuconfig TRANSPARENT_HUGEPAGE`) on `!PREEMPT_RT`, so with PREEMPT_RT=y
# the symbols below do not exist in the tree at all. scripts/config writes them
# anyway and olddefconfig deletes them, with nothing reported. prepare() now
# reports the drop when THP was explicitly requested.
_hugepage_explicit="${_hugepage+set}"
: "${_hugepage:=always}"

### Clang LTO mode
# "thin" - Clang ThinLTO: parallel LTO using compact summaries; faster builds and lower RAM usage (default)
# "full" - Clang Full LTO: monolithic whole-program LTO; highest cross-TU optimization, single-threaded link
: "${_use_llvm_lto:=thin}"

# Baked compiler flags (2026-11-02 recipe rewrite): the recipe owns its flag
# set entirely - makepkg.conf CFLAGS/LDFLAGS never reach the kernel. -O3 comes
# from config (CC_OPTIMIZE_FOR_PERFORMANCE_O3); the extras below are
# cherry-picked onto it - aggressive but kernel-safe.
#
# Sensible candidates from makepkg.conf incorporated:
# - -march=native -mtune=native (expands to znver5 on Zen 5 chassis, but portable)
# - -falign-functions=32 -falign-loops=32 (Zen 5 32-byte cache / branch alignment)
# - -ffp-contract=fast (fused multiply-add contraction)
# - -funroll-loops (aggressive loop unrolling)
# - -mprefer-vector-width=256 (Zen 5 mobile 256-bit AVX-512 datapath; Agner Fog §25.1)
# - -Wno-ignored-attributes (suppresses benign Clang attribute noise)
#
# Handled via kernel infrastructure / Kconfig (not in KCFLAGS):
# - -O3: config CC_OPTIMIZE_FOR_PERFORMANCE_O3=y
# - -pipe: kbuild KBUILD_CFLAGS unconditionally appends -pipe
# - -fcf-protection=none: arch/x86/Makefile appends $(CONFIG_CC_OPT_CF_PROTECTION_NONE)
#   when CONFIG_X86_KERNEL_IBT=n
#
# Deliberately forbidden / excluded:
# - -fno-plt: link-fatal (forces GOT slots, tripping arch/x86/kernel/vmlinux.lds
#   ASSERT(SIZEOF(.got) == 0, "Unexpected GOT entries detected!"))
# - -fstrict-aliasing: fatal undefined behavior / memory corruption (the kernel
#   violates C99 strict aliasing by design and enforces -fno-strict-aliasing)
# - -fno-semantic-interposition: userspace ELF shared-object interposition only
# - -Ofast: sledgehammer fast-math deprecated in Clang 24, breaks -Werror contexts
# - Userspace flags from possible-CFLAG.md (-fvisibility=hidden, -Wl,-Bsymbolic,
#   --pack-dyn-relocs=relr, --icf=safe, --gc-sections, -DNDEBUG): inapplicable
#   or fatal to freestanding kernel binary and relocatable module links.
: "${_kernel_cc_flags:="-march=native -mtune=native -falign-functions=32 -falign-loops=32 -ffp-contract=fast -funroll-loops -mprefer-vector-width=256 -Wno-ignored-attributes"}"

# KCFI is a proposed forward-edge control-flow integrity scheme for
# Clang, which is more suitable for kernel use than the existing CFI
# scheme. kCFI doesn't require LTO, doesn't alter function references to
# point to a jump table, and won't break function address equality.
#
# NOTE: since 7.3 the user-selectable symbol is CONFIG_CFI; CONFIG_CFI_CLANG
# was demoted to a promptless `transitional` symbol that exists only to migrate
# an old .config, and ARCH_SUPPORTS_CFI_CLANG no longer exists. Writing the two
# old names was a silent no-op - measured: `-e ARCH_SUPPORTS_CFI_CLANG
# -e CFI_CLANG -e CFI_AUTO_DEFAULT` leaves CONFIG_CFI unset, while `-e CFI`
# selects it.
: "${_use_kcfi:=no}"

# Build the zfs module in to the kernel
# WARNING: The ZFS module doesn't build with selected RT sched due to licensing issues.
# If you use ZFS, refrain from building the RT kernel
: "${_build_zfs:=no}"

# Builds the open nvidia module and package it into a own base
# This does replace the requirement of nvidia-open-dkms
# Use this only if you have Turing+ GPU
# B11: under _rt_patches=yes this module is forced, not dropped: its own
# PREEMPT_RT build refusal is a vendor support gate, suppressed with
# IGNORE_PREEMPT_RT_PRESENCE=1 (contrast _build_zfs, which cannot link at all
# and is removed via _rt_drop). build() warns when the pairing happens.
: "${_build_nvidia_open:=no}"

# Builds the r8125 module and package it into its own package
# Replaces requirement for r8125-dkms
: "${_build_r8125:=no}"

# Build a debug package with non-stripped vmlinux. Essential for PGO training! make sure you disabled strip.
: "${_build_debug:=yes}"

# Enable AUTOFDO_CLANG for the first compilation to create a kernel, which can be used for profiling
# Workflow:
# https://cachyos.org/blog/2411-kernel-autofdo/
# 1. Compile Kernel with _autofdo=yes and _build_debug=yes
# 2. Boot the kernel on your system and run a representative workload under perf (AMD Zen3+/4/5:
#    perf record --pfm-events RETIRED_TAKEN_BRANCH_INSTRUCTIONS:k -a -N -b -c 500009 -o kernel.data -- <workload>)
# 3. Convert the profile, see "Generating the Profile for AutoFDO":
#    create_llvm_prof --binary=/usr/src/debug/${pkgbase}/vmlinux --profile=kernel.data --format=extbinary --out=autofdo.afdo
# 4. Put the profile into this directory (next to the PKGBUILD)
# 5. Run kernel build again with _autofdo=yes and _autofdo_profile_name set to the profile filename
# AutoFDO support is enabled by default. To consume a profile, place the
# matching file beside PKGBUILD and set _autofdo_profile_name.
: "${_autofdo:=yes}"

# Name for the AutoFDO profile (a file in this directory)
: "${_autofdo_profile_name:=}"

# Propeller should be applied, after the kernel is optimized with AutoFDO
# Workflow:
# 1. Proceed with above AutoFDO Optimization, but enable at the final compilation also _propeller
# 2. Boot into the AutoFDO Kernel and profile it again (same perf command)
# 3. Convert the profile into the propeller profile, example:
#    create_llvm_prof --binary=/usr/src/debug/${pkgbase}/vmlinux --profile=propeller.data --format=propeller --propeller_output_module_name --out=propeller_cc_profile.txt --propeller_symorder=propeller_ld_profile.txt
# 4. Place the propeller_cc_profile.txt and propeller_ld_profile.txt into this directory
# 5. Enable _propeller_profiles
# Propeller support is enabled by default. Set _propeller_profiles=yes
# to consume the two matching profile files.
: "${_propeller:=yes}"

# Enable this after the profiles have been generated
: "${_propeller_profiles:=no}"

### Crash-capture chain (opt-in)
# The shipped config argues against a usable crash-capture chain on every
# count: it leaves PSTORE_CONSOLE, WQ_WATCHDOG, PANIC_ON_OOPS,
# BOOTPARAM_HARDLOCKUP_PANIC and BOOTPARAM_SOFTLOCKUP_PANIC unset. Without
# them an oops limps on, the console trail is never captured, and the forensic
# record dies with the session.
#
# Pstore arming is configured in the base config.
#
# Turning this on makes the config carry the rest of the chain instead of
# relying on the operator's kernel command line and sysctl drop-in. It is also
# a behaviour change: PANIC_ON_OOPS plus PANIC_TIMEOUT makes the kernel reboot
# on an oops rather than limp on, and WQ_WATCHDOG makes a workqueue item that
# never runs announce itself - the failure mode where a deferred irq_work
# cannot run because the CPU is hard-locked with IRQs off.
#
# WQ_WATCHDOG and PSTORE_CONSOLE are config-only: no command line can set them,
# which is what makes this knob worth having.
#
# BOOTPARAM_SOFTLOCKUP_PANIC is an *int* (0/1), not a bool, so `-e` would be a
# silent no-op; it is written with --set-val.
: "${_capture_chain:=no}"

### Host-derived tuning
# The shipped config carries MAXSMP=y - "maximum number of SMP processors and
# NUMA nodes", a server profile - together with NR_CPUS=8192 and
# CPUMASK_OFFSTACK=y, and enables ZSWAP. None of that suits a desktop or laptop,
# so this knob corrects it: MAXSMP off, NR_CPUS=_nr_cpus, ZSWAP off (zram is
# the mechanism where a swap device is wanted). ZSWAP is skipped entirely when
# _zswap was set explicitly - that knob owns the symbol then (user override
# wins, matrix B6). With MAXSMP off the NR_CPUS range is [2, 512]; _nr_cpus is
# validated against that in prepare(). The X86_AMD_PSTATE_DEFAULT_MODE=3
# (Active/EPP) choice that used to be left here deliberately now lives in
# _amd_pstate_mode.
: "${_host_tune:=yes}"
# B16: _nr_cpus is only ever written by the _host_tune=yes block (it sets
# NR_CPUS); the explicitness has to be captured before this default lands so
# prepare() can tell "the caller asked for 32" from "the file defaulted to 64".
# An explicit _nr_cpus with _host_tune=no is a contradiction and dies there.
_nr_cpus_explicit="${_nr_cpus+set}"
: "${_nr_cpus:=192}"

### Opt-in hardening profile
# Not a default: the stock values are already reasonable
# (INIT_ON_ALLOC_DEFAULT_ON, SLAB_FREELIST_RANDOM/HARDENED, HARDENED_USERCOPY,
# FORTIFY_SOURCE, RANDOMIZE_KSTACK_OFFSET_DEFAULT and
# STRICT_KERNEL_RWX/STRICT_MODULE_RWX all on). This knob exists for a
# deliberate flip: init_on_free costs 3-8% and strict IOMMU DMA costs
# throughput on every unmap. CPU mitigation state is owned by
# _cpu_mitigations (its `off` value is the build-time strip; `mitigations=`
# on the kernel command line remains the runtime lever).
: "${_hardened:=no}"

### Policy for features that cannot exist under _rt_patches=yes
# Three knobs interact with the RT preemption model and until now each was
# dropped in silence: _hugepage (mm/Kconfig gates the THP menu on
# !PREEMPT_RT), _preempt (the RT model is forced) and _build_zfs (the CDDL-only
# ZFS module cannot be linked against a PREEMPT_RT kernel).
#
# 'abort' stops prepare() with a named reason when one of them was *explicitly*
# set to something that cannot happen. 'accept' downgrades that to a warning and
# the caller records the loss where the config can show it.
# A knob left at this file's own default is never fatal: otherwise a deliberate
# _rt_patches=yes together with _hugepage left at its default (always) would
# refuse to build.
: "${_rt_feature_drops:=abort}"

### Wave-C knobs: storage, power, CPU policy, hardening, debug
# AMD pstate and PCIe ASPM always apply the selected policy. The remaining
# knobs in this group write settings only when explicitly set.
#
# C0: one helper generalises the _preempt/_hugepage/_nr_cpus/_zswap
# hand-rolled explicitness capture. It runs before any default below lands;
# for every full knob name it is given (e.g. _zswap) it sets _<knob>_explicit
# (e.g. _zswap_explicit) by nameref-reading the caller's variable - no eval,
# no indirect expansion.
_capture_explicit() {
    local _k _knob_ref
    for _k in "$@"; do
        local -n _knob_ref="$_k"
        printf -v "${_k}_explicit" '%s' "${_knob_ref+set}"
        unset -n _knob_ref
    done
}
_capture_explicit _zswap _zram_comp \
    _cpu_mitigations _io_uring _kstack_erase _lsm_stack _module_sig \
    _sanitizer _lockdep _kmemleak _latency_tracers

### Zswap policy
# _host_tune has always taken this decision for the machine ("zram is the
# mechanism where a swap device is wanted") and nobody could disagree. Set
# explicitly, this knob owns ZSWAP - user override wins (matrix B6, PREC) -
# and _host_tune skips its ZSWAP write. Unset keeps today's behaviour in every
# combination (_host_tune=yes -> ZSWAP=n, _host_tune=no -> untouched).
# Values: off | on (= on:zstd) | on:<compressor>, <compressor> one of
# deflate, lzo, 842, lz4, lz4hc, zstd (mm/Kconfig ZSWAP_COMPRESSOR_DEFAULT_*
# choice; the derived ZSWAP_COMPRESSOR_DEFAULT string follows the member).
# Policy note shared with _zram_comp (ArchWiki): do not run zswap in front of
# zram - zram becomes mostly unused; zram-swap users want this off.
: "${_zswap:=off}"

### Zram default compressor
# Ratio-vs-speed storage tuning with public benchmarks (ArchWiki ZRAM); the
# shipped config already ships zstd, so the default changes nothing.
# Values: zstd | lzo-rle | lzo | lz4 | lz4hc | deflate | 842.
: "${_zram_comp:=lz4}"

### AMD pstate default mode
# Values: active (3) | passive (2) | guided (4) | disabled (1).
: "${_amd_pstate_mode:=active}"

### PCIe ASPM policy
# Latency-vs-link-power lever for NVMe/NIC tuning (performance disables
# L0s/L1, supersave does the reverse); a clean 4-way choice with no cross-knob
# interference.
# Values: default (BIOS) | powersave | supersave | performance.
: "${_pcie_aspm:=powersave}"

### CPU mitigation policy
# The build-time counterpart of the `mitigations=` kernel parameter: off strips
# the whole MITIGATION_* menu for a notable speedup at a security loss that
# CANNOT be recovered at runtime.
# Values: full | off. Matrix A8: under off, _use_kcfi keeps CFI but drops
# CFI_AUTO_DEFAULT (FINEIBT needs MITIGATION_RETPOLINE) - documented drop.
: "${_cpu_mitigations:=off}"

### io_uring
# Attack-surface opt-out; the strongest external demand signal in the audit
# (hardening checklists, Google, IPFire all single io_uring out).
# Values: on | off. Measured trap (wave-c-progress.md): on the shipped base
# (`# CONFIG_EXPERT is not set`) IO_URING's prompt is hidden (`if EXPERT`,
# init/Kconfig:1988) so the symbol is promptless at `default y` - a bare
# -d IO_URING is a silent no-op, reverted by olddefconfig - and BLK_DEV_UBLK
# (shipped =m) additionally `select`s IO_URING (drivers/block/Kconfig:330).
# Maintainer decision (2026-10-31): off auto-expands to the measured-working
# combo `-e EXPERT -d BLK_DEV_UBLK -d IO_URING` (IO_URING=n measured). EXPERT's
# own fallout on the shipped base is benign - measured: only materialised
# `# ... is not set` lines and ARCH_HAS_ZONE_DMA_SET=y, because RFKILL_INPUT
# and MEDIA_SUPPORT_FILTER keep their explicit values. ublk cannot exist
# without io_uring, so its removal is inherent to the opt-out.
: "${_io_uring:=on}"

### Kernel stack erasure
# grsecurity/PaX-derived syscall stack poisoning at a documented ~1% cost;
# works under the default clang toolchain (CC_HAS_SANCOV_STACK_DEPTH_CALLBACK).
# Not GCC_PLUGIN_STACKLEAK - that is only its internal def_bool.
# Values: off | on.
: "${_kstack_erase:=off}"

### LSM stacking order
# The LSM string decides which LSMs actually run regardless of what is built;
# the shipped order could not be changed from the recipe at all.
# Values: default | minimal | apparmor | selinux | tomoyo. Non-default values
# also enable the named LSM's build symbol so the string cannot name an LSM
# the kernel was not built with. Not the LOCK_DOWN_* family.
# AWAITING MAINTAINER STRINGS (2026-10-31): the per-value strings are a
# conservative mapping, not maintainer-approved - minimal = linux-lqx
# precedent (drops integrity), apparmor|selinux|tomoyo = shipped string with
# the named LSM inserted before integrity. No strings were invented beyond
# this mapping; see docs/audit/wave-c-progress.md.
: "${_lsm_stack:=default}"

### Module signing policy
# Completes the signing story for Secure Boot users: auto signs everything
# (the shipped state), force additionally rejects unsigned modules - a
# foot-gun by design, since DKMS modules are a supported use of this kernel
# and force stops every unsigned out-of-tree module from loading.
# Values: auto | force | off.
: "${_module_sig:=auto}"

### Sanitizer
# One instrumentation per build; KASAN and KCSAN cannot coexist (KCSAN
# depends on !KASAN) and the value domain can only ever name one. Pairs with
# _build_debug for symbolized reports.
# Values: none | kasan | kcsan | ubsan.
: "${_sanitizer:=none}"

### Lockdep
# The standard "why did it hang" toolchain (prove locking, lock allocation,
# atomic-sleep checks); complements _capture_chain for hang diagnosis.
# Values: off | on.
: "${_lockdep:=off}"

### Kmemleak
# Per-allocation leak tracking for debugging sessions. The live symbol is
# DEBUG_KMEMLEAK - the old KMEMLEAK name is gone and writing it would be a
# silent no-op, so only DEBUG_KMEMLEAK is ever named.
# Values: off | on | bootonly (compiled in, off until `kmemleak=on`).
: "${_kmemleak:=off}"

### Latency tracers
# The shipped config keeps HWLAT/OSNOISE/TIMERLAT on but leaves exactly the
# IRQ-off / preempt-off pair off - the remaining gap for RT latency work.
# Both IRQSOFF_TRACER and PREEMPT_TRACER are written; with the
# MuQSS patch gone the plain PREEMPT choice is the only one in the tree.
# WAKEUP_TRACER does not exist in this tree and is never named (the A12
# dead-write class).
# Values: off | on.
: "${_latency_tracers:=off}"

# ATTENTION: Do not modify after this line
_is_ci_build() {
    [[ -n "$CI" || -n "$GITHUB_RUN_ID" ]]
    return $?
}

# The b2sums guard below runs at parse time, i.e. before makepkg's own helpers
# are necessarily in scope, so fall back to plain stderr when `error` is not
# defined yet.
_die() {
    if declare -F error >/dev/null; then error "$@"; else printf '==> ERROR: %s\n' "$*" >&2; fi
    exit 1
}

# A feature that cannot exist under the selected preemption model. Dies unless
# the caller has explicitly accepted the drop; the caller then performs it.
_rt_drop() {
    local what="$1" why="$2"
    if [ "$_rt_feature_drops" = "accept" ]; then
        warning "$what dropped: $why"
        warning "  accepted via _rt_feature_drops=accept"
    else
        _die "$what cannot be combined with _rt_patches=yes: $why
Set _rt_feature_drops=accept to build without it."
    fi
}

### Profile build variant
# When enabled, builds a side-by-side profile kernel package (e.g. linux-genarch-profile)
# with non-stripped vmlinux for hardware PMU AutoFDO / Propeller training.
: "${_profile_build:=no}"

# Package naming: normal builds produce linux-genarch; training builds produce linux-genarch-profile
pkgbase="linux-genarch"
if [ "$_profile_build" = "yes" ]; then
    pkgbase="linux-genarch-profile"
fi

pkgver=7.4.rc2
pkgrel=1
_srcname="linux-genarch"

pkgdesc='Linux Genarch kernel (Clang/ThinLTO + BORE + AutoFDO/Propeller)'
_kernver="$pkgver-$pkgrel"
arch=('x86_64')
url="https://github.com/Genarch-project/linux-genarch"
license=('GPL-2.0-only')
options=('!strip' '!debug' '!lto')

pkgver() {
    cd "$_srcname"
    local _ver
    _ver=$(make -s kernelversion 2>/dev/null || awk '/^VERSION =/{v=$3} /^PATCHLEVEL =/{p=$3} /^SUBLEVEL =/{s=$3} /^EXTRAVERSION =/{e=$3} END {print v"."p"."s e}' Makefile)

    # 7.4.0-rc1 -> 7.4.rc1 for standard Arch version ordering (ensuring 7.4.rcX < 7.4.0)
    if [[ "$_ver" =~ ^([0-9]+)\.([0-9]+)\.0(-rc[0-9]+.*) ]]; then
        _ver="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.${BASH_REMATCH[3]#-}"
    fi
    printf '%s' "${_ver//-/.}"
}
makedepends=(
  bc
  binutils
  cpio
  gettext
  git
  glibc
  libelf
  libgcc
  openssl
  pahole
  perl
  python
  rust
  rust-bindgen
  rust-src
  tar
  xxhash
  xz
  zlib
  zstd
)

# D1/F2: the kernel-patches repo is laid out per major version
# (master/7.3/...), so every URL below needs the two-component major.
# Extract the first two dot-separated components robustly (e.g. "7.4" from "7.4.rc1" or "7.4.0").
_minor="${pkgver#*.}"
_major="${pkgver%%.*}.${_minor%%.*}"
_patchsource="https://raw.githubusercontent.com/cachyos/kernel-patches/master/${_major}"
_nv_ver=615.71.09
_nv_pkg="NVIDIA-Linux-x86_64-${_nv_ver}"
_nv_open_pkg="NVIDIA-kernel-module-source-${_nv_ver}"
source=(
    "$_srcname::git+https://github.com/Genarch-project/linux-genarch"
    "config"
)
validpgpkeys=(
  E18447AC260021D31F3FF6C4C8A2A4774B8B63C4  # Eric Naim <dnaim@cachyos.org>
  E8B9AA39F054E30E8290D492C3C4820857F654FE  # Peter Jung <admin@ptr1337.dev>
)

# DKMS out-of-tree module fixes for clang-built kernels - always applied,
# regardless of the compiler/LTO selection. Uses local copy in recipe directory.
source+=("dkms-clang.patch")

# LLVM makedepends
makedepends+=(clang llvm lld)
BUILD_FLAGS=(
    CC=clang
    LD=ld.lld
    LLVM=1
    LLVM_IAS=1
)

# The ZFS module cannot be linked against a PREEMPT_RT kernel (CDDL-only module
# against GPL-only kernel symbols). This used to `unset _build_zfs` in silence,
# so a caller who asked for zfs got a kernel without it and no explanation.
if [ "$_rt_patches" = "yes" ]; then
    if [ "$_build_zfs" = "yes" ]; then
        _rt_drop "_build_zfs=yes" "the CDDL-only ZFS module cannot be linked against a PREEMPT_RT kernel"
    fi
    unset _build_zfs
fi

# ZFS support
if [ "$_build_zfs" = "yes" ]; then
    makedepends+=(git)
    source+=("git+https://github.com/cachyos/zfs.git#commit=71a9f9578616a90c3c14bb59629fb4d31bfd68d1")
fi


if [ "$_build_nvidia_open" = "yes" ]; then
    source+=("https://download.nvidia.com/XFree86/${_nv_open_pkg%"-$_nv_ver"}/${_nv_open_pkg}.tar.xz"
             "${_patchsource}/misc/nvidia/0001-fix-dsc-correct-RC-parameter-tables-to-match-VESA-DS.patch"
             "${_patchsource}/misc/nvidia/0002-fix-dp-add-Bigscreen-Beyond-VR-headset-to-WAR-databa.patch"
             "${_patchsource}/misc/nvidia/0003-Pass-dmem_cgroup_init-to-dmem_cgroup_register_region.patch")
fi

if [ "$_build_r8125" = "yes" ]; then
    source+=("git+https://github.com/aravance/r8125.git")
fi

# NOTE: AutoFDO/Propeller profiles are intentionally NOT in source[] - they
# are local training artifacts referenced from $startdir in prepare().
# Keeping them out of source[] means updpkgsums/makepkg -g never sees them
# and cannot mangle the checksums when a profile appears or disappears.

export KBUILD_BUILD_HOST=genarch
export KBUILD_BUILD_USER="$pkgbase"
export KBUILD_BUILD_TIMESTAMP="$(date -Ru${SOURCE_DATE_EPOCH:+d @$SOURCE_DATE_EPOCH})"

prepare() {
    cd "$_srcname"

    echo "Setting version..."
    echo "-$pkgrel" > localversion.10-pkgrel
    echo "${pkgbase#linux}" > localversion.20-pkgname

    ### The scheduler is part of the tree
    # Both symbols are carried by the tracked kernel branch, not by a CachyOS
    # patch, so a tree that loses them would make every write further down a
    # silent no-op. Fail here, with the reason, instead.
    for _sched_sym in SCHED_BORE SCHED_POC_SELECTOR; do
        grep -q "^config ${_sched_sym}\$" init/Kconfig ||
            _die "init/Kconfig does not define ${_sched_sym}. This recipe expects the in-tree BORE scheduler (config SCHED_BORE) and its piece-of-cake idle selector (config SCHED_POC_SELECTOR) to be carried by the tracked kernel branch."
    done

    local src
    for patch in "${source[@]}"; do
        patch="${patch%%::*}"
        src="${patch##*/}"
        src="${src%.zst}"
        [[ $src = *.patch ]] || continue
        echo "Applying patch $src..."
        if [[ "$patch" == "${_patchsource}"/misc/nvidia/* ]]; then
            patch -Np1 < "../$src" -d "${srcdir}/${_nv_open_pkg}"
        else
            patch -Np1 < "../$src"
        fi
    done

    echo "Setting config..."
    cp ../config .config

    ### Optionally use running kernel's config
    # code originally by nous; http://aur.archlinux.org/packages.php?ID=40191
    # This replaces the entire base config, so it must run *before* the toggles
    # below rather than after them. At the end of the file it silently discarded
    # every knob the caller had set, which is why _use_current=yes produced a
    # kernel that ignored the whole option block. One exposure remains: an RT
    # /proc/config.gz carries PREEMPT_RT=y into a non-RT scheduler build until
    # the scheduler case below clears it (A5 - that is what its -d PREEMPT_RT
    # writes are for).
    if [ "$_use_current" = "yes" ]; then
        if [[ -s /proc/config.gz ]]; then
            echo "Extracting config from /proc/config.gz..."
            # modprobe configs
            zcat /proc/config.gz > ./.config
        else
            # The original code printed three warnings and then ran a bare
            # `exit`, which returns the status of the last command (0) and so
            # let prepare() "succeed" with no config at all.
            _die "This kernel was not built with CONFIG_IKCONFIG_PROC, so /proc/config.gz does not exist and _use_current=yes cannot be honoured."
        fi
    fi

    ### Optionally load needed modules for the make localmodconfig
    # See https://aur.archlinux.org/packages/modprobed-db
    # `make localmodconfig` rewrites .config against the loaded module list, so
    # like _use_current it has to precede the toggles.
    if [ "$_localmodcfg" = "yes" ]; then
        if [ -e "$_localmodcfg_path" ]; then
            echo "Running Steven Rostedt's make localmodconfig now"
            make "${BUILD_FLAGS[@]}" LSMOD="${_localmodcfg_path}" localmodconfig
        else
            _die "No modprobed.db data found at $_localmodcfg_path"
        fi
    fi

    ### Select CPU optimization
    # Retired 2026-11-02: the kernel config choice stays at its neutral
    # !X86_NATIVE_CPU and the ISA
    # is baked as -march=native -mtune=native in _kernel_cc_flags - the recipe
    # builds on any processor and each build tunes to its host.

    ### Selecting CachyOS config
    if [ "$_cachy_config" = "yes" ]; then
        echo "Enabling CachyOS config..."
        scripts/config -e CACHY
    fi

    ### Stable kernelrelease for packaging
    # The source is a git checkout that prepare() itself dirties (localversion.*,
    # .config), so LOCALVERSION_AUTO appends "-g<sha>-dirty" to every module
    # path: a different directory after every commit and a different string on
    # every rebuild. The package version already comes from pkgver(); pin the
    # kernelrelease to VERSION.PATCHLEVEL.SUBLEVEL + localversion.* instead.
    scripts/config -d LOCALVERSION_AUTO
    # Even with the config symbol off, setlocalversion appends "+" to a dirty
    # git tree unless LOCALVERSION is set; a set-but-empty value tells it the
    # packager owns the suffix.
    export LOCALVERSION=

    ### Select the CPU scheduler
    # BORE is in the tree (init/Kconfig, default y), so the only scheduler
    # writes are the pair below - there is no patch to apply and no variant to
    # select. The init/Kconfig assertion above is what turns a tree that loses
    # the symbols into a named failure.
    #
    # A5: the non-RT arm still clears PREEMPT_RT, because a base config loaded
    # via _use_current from an RT host would otherwise keep the RT preemption
    # model with no message. The RT arm records PREEMPT_RT=y as the winner.
    if [ "$_rt_patches" = "yes" ]; then
        # PREEMPT_RT makes spinlock_t embed an rt_mutex (bindgen: a 32-byte
        # opaque array) and rust/kernel/block/mq/tag_set.rs cannot zero
        # blk_mq_tag_set with it - measured: `make prepare` aborts at
        # RUSTC L rust/kernel.o. Rust is not needed for the RT configuration.
        scripts/config -e SCHED_BORE -e SCHED_POC_SELECTOR -e PREEMPT_RT -d RUST
        echo "Selecting BORE CPU scheduler (piece-of-cake idle selector on, PREEMPT_RT, Rust off)..."
    else
        scripts/config -e SCHED_BORE -e SCHED_POC_SELECTOR -d PREEMPT_RT
        echo "Selecting BORE CPU scheduler (piece-of-cake idle selector on)..."
    fi

    ### Enable KCFI
    if [ "$_use_kcfi" = "yes" ]; then
        # A9 retired with the GCC path (2026-11-02): the toolchain is pinned
        # to Clang, so the CFI collision can no longer occur.
        # A8: CFI_AUTO_DEFAULT depends on FINEIBT (def_bool y depends on
        # X86_KERNEL_IBT && CFI && MITIGATION_RETPOLINE, arch/x86/Kconfig), so
        # the write below is silently voided when the base config - e.g.
        # _use_current from a mitigations=off host - lacks either prerequisite.
        # Pre-flight them and die naming the missing dep instead of failing
        # later on a bare CFI_AUTO_DEFAULT mismatch. Under
        # _cpu_mitigations=off the recipe itself removes MITIGATION_RETPOLINE
        # (the whole if CPU_MITIGATIONS menu), so CFI_AUTO_DEFAULT cannot
        # resolve at all - that is the matrix A8 documented drop, and the knob
        # wins over the _use_kcfi write.
        if [ "$_cpu_mitigations" = "off" ]; then
            warning "kCFI: CFI_AUTO_DEFAULT dropped under _cpu_mitigations=off - FINEIBT needs MITIGATION_RETPOLINE, which the mitigations strip removes. kCFI itself (CFI) stays on."
            echo "Enabling kCFI (without CFI_AUTO_DEFAULT: _cpu_mitigations=off)"
            scripts/config -e CFI -d CFI_AUTO_DEFAULT
        else
            for _kcfi_dep in X86_KERNEL_IBT MITIGATION_RETPOLINE; do
                grep -q "^CONFIG_${_kcfi_dep}=y" .config ||
                    _die "kCFI (_use_kcfi=yes): CFI_AUTO_DEFAULT depends on FINEIBT (X86_KERNEL_IBT && CFI && MITIGATION_RETPOLINE), but the base config leaves ${_kcfi_dep} off - the CFI_AUTO_DEFAULT write would be silently voided. Fix the base config or set _use_kcfi=no."
            done
            echo "Enabling kCFI"
            # CONFIG_CFI is the user-selectable symbol since 7.3. ARCH_SUPPORTS_CFI_CLANG
            # no longer exists and CFI_CLANG is a promptless transitional symbol, so the
            # old three-name write was a silent no-op: CFI stayed unset.
            scripts/config -e CFI -e CFI_AUTO_DEFAULT
        fi
    fi

    ### Select CPU mitigation policy
    # Disabling CPU_MITIGATIONS removes the mitigation menu at build time.
    if [ -n "$_cpu_mitigations_explicit" ]; then
        case "$_cpu_mitigations" in
            full)
                scripts/config -e CPU_MITIGATIONS;;
            off)
                scripts/config -d CPU_MITIGATIONS;;
            *)
                _die "The value '$_cpu_mitigations' is invalid for _cpu_mitigations. Accepted: full, off.";;
        esac
    fi

    ### Clang LTO selection
    case "$_use_llvm_lto" in
        thin)
            scripts/config -e LTO_CLANG_THIN -d LTO_CLANG_FULL;;
        full)
            scripts/config -d LTO_CLANG_THIN -e LTO_CLANG_FULL;;
        *)
            _die "The value '$_use_llvm_lto' is invalid for _use_llvm_lto. Accepted: thin, full.";;
    esac

    ### Select tick rate
    # A11: HZ is a promptless int (`default N if HZ_N` per member, kernel/Kconfig.hz),
    # so syncconfig recomputes it from the HZ_* choice member and the old
    # `--set-val HZ` write was decorative - Kconfig overwrote it without a word.
    # Removed: the member write is the single recorded writer, and the
    # HZ=...=>HZ_...=y relation pins the value to its cause.
    case "$_HZ_ticks" in
        100|250|500|600|750|1000)
            scripts/config -d HZ_300 -e "HZ_${_HZ_ticks}";;
        300)
            scripts/config -e HZ_300;;
        *)
            _die "The value $_HZ_ticks is invalid. Choose the correct one again."
    esac

    echo "Setting tick rate to ${_HZ_ticks}Hz..."

    ### Select performance governor
    if [ "$_per_gov" = "yes" ]; then
        echo "Setting performance governor..."
        scripts/config -d CPU_FREQ_DEFAULT_GOV_SCHEDUTIL \
            -e CPU_FREQ_DEFAULT_GOV_PERFORMANCE
        # Same choice-member caveat as DEFAULT_CUBIC: the unselected member of
        # the governor choice can be absent rather than n.
    fi

    ### Select AMD pstate default mode
    # The mode controls how the amd-pstate driver starts. Passive pairs with
    # the SCHEDUTIL or PERFORMANCE governor; active and guided use EPP hints.
    case "$_amd_pstate_mode" in
        active)   scripts/config --set-val X86_AMD_PSTATE_DEFAULT_MODE 3;;
        passive)  scripts/config --set-val X86_AMD_PSTATE_DEFAULT_MODE 2;;
        guided)   scripts/config --set-val X86_AMD_PSTATE_DEFAULT_MODE 4;;
        disabled) scripts/config --set-val X86_AMD_PSTATE_DEFAULT_MODE 1;;
        *)
            _die "The value '$_amd_pstate_mode' is invalid for _amd_pstate_mode. Accepted: active, passive, guided, disabled.";;
    esac

    ### Select PCIe ASPM policy
    # Enable ASPM and clear the competing Kconfig choices so the selected
    # policy also takes effect with an imported config.
    case "$_pcie_aspm" in
        default) scripts/config -e PCIEASPM -e PCIEASPM_DEFAULT \
            -d PCIEASPM_POWERSAVE -d PCIEASPM_POWER_SUPERSAVE -d PCIEASPM_PERFORMANCE;;
        powersave) scripts/config -e PCIEASPM -e PCIEASPM_POWERSAVE \
            -d PCIEASPM_DEFAULT -d PCIEASPM_POWER_SUPERSAVE -d PCIEASPM_PERFORMANCE;;
        supersave) scripts/config -e PCIEASPM -e PCIEASPM_POWER_SUPERSAVE \
            -d PCIEASPM_DEFAULT -d PCIEASPM_POWERSAVE -d PCIEASPM_PERFORMANCE;;
        performance) scripts/config -e PCIEASPM -e PCIEASPM_PERFORMANCE \
            -d PCIEASPM_DEFAULT -d PCIEASPM_POWERSAVE -d PCIEASPM_POWER_SUPERSAVE;;
        *)
            _die "The value '$_pcie_aspm' is invalid for _pcie_aspm. Accepted: default, powersave, supersave, performance.";;
    esac

    ### Select tick type
    # A12: the shared full branch used to write -e NO_HZ_FULL_NODEF,
    # -d CONTEXT_TRACKING_FORCE and -e CONTEXT_TRACKING as well. All three were
    # silent no-ops: NO_HZ_FULL_NODEF existed only in the
    # MuQSS-patched tree, CONTEXT_TRACKING_FORCE is gone from the tree, and
    # CONTEXT_TRACKING is a hidden bool syncconfig recomputes from selects.
    # Dead writes, removed.
    case "$_tickrate" in
        periodic) scripts/config -d NO_HZ_IDLE -d NO_HZ_FULL -d NO_HZ -d NO_HZ_COMMON -e HZ_PERIODIC;;
        idle) scripts/config -d HZ_PERIODIC -d NO_HZ_FULL -e NO_HZ_IDLE  -e NO_HZ -e NO_HZ_COMMON;;
        full) scripts/config -d HZ_PERIODIC -d NO_HZ_IDLE -e NO_HZ_FULL -e NO_HZ -e NO_HZ_COMMON;;
        *) _die "The value '$_tickrate' is invalid. Choose the correct one again.";;
    esac

    echo "Selecting '$_tickrate' tick type..."

    ### Select preempt type

    # PREEMPT_RT is the RT preemption model, so PREEMPT/PREEMPT_LAZY cannot
    # apply. This used to be a silent skip; it now only stays silent when the
    # caller left _preempt at this file's default.
    if [ "$_rt_patches" != "yes" ]; then
        case "$_preempt" in
            full) scripts/config -e PREEMPT -d PREEMPT_LAZY;;
            lazy) scripts/config -d PREEMPT -e PREEMPT_LAZY;;
            *) _die "The value '$_preempt' is invalid. Choose the correct one again.";;
        esac

        echo "Selecting '$_preempt' preempt type..."
    elif [ -n "$_preempt_explicit" ]; then
        _rt_drop "_preempt=$_preempt" "_rt_patches=yes forces the RT preemption model, so PREEMPT/PREEMPT_LAZY cannot apply"
    else
        echo "Leaving the preemption model to PREEMPT_RT (_preempt was not set explicitly)..."
    fi

    ### CI-only stuff
    # CI prefers code size over the base config’s O3 setting.
    if _is_ci_build; then
        echo "Detected build inside CI"

        scripts/config \
            -d CC_OPTIMIZE_FOR_PERFORMANCE_O3 \
            -e CC_OPTIMIZE_FOR_SIZE
    fi

    ### Select BBR as the default congestion control
    if [ "$_tcp_bbr" = "yes" ]; then
        echo "Selecting BBR as the default TCP congestion control..."
        scripts/config -m TCP_CONG_CUBIC \
            -d DEFAULT_CUBIC \
            -e TCP_CONG_BBR \
            -m TCP_CONG_BBR3 \
            -e DEFAULT_BBR \
            --set-str DEFAULT_TCP_CONG bbr \
            -m NET_SCH_FQ_CODEL \
            -e NET_SCH_FQ \
            -d CONFIG_DEFAULT_FQ_CODEL \
            -e CONFIG_DEFAULT_FQ
        # DEFAULT_CUBIC is a member of the congestion-control choice whose
        # prompt is conditional; when another member is selected it is not
        # merely n, it is absent from the resolved config entirely (measured on
        # 7.3-rc3).
        # BBR3 is carried by the tracked branch (net/ipv4/tcp_bbr3.c) and is
        # built as a module here so the algorithm exists in the kernel the
        # README describes; the default stays plain BBR, because switching
        # every socket to an algorithm the packager did not measure is a
        # decision, not a build detail. Select it with
        # `sysctl net.ipv4.tcp_congestion_control=bbr3`.
        #
        # =m, never =y: tcp_bbr3.c is a copy of tcp_bbr.c and keeps its
        # `BTF_ID_FLAGS(func, bbr_*)` list, so with both built into vmlinux
        # there are two of every __BTF_ID__func__bbr_* symbol and
        # resolve_btfids fails ("Failed to generate BTF for vmlinux"). As a
        # module the ids resolve against the vmlinux base and do not collide.
    fi

    ### Select THP
    # mm/Kconfig gates the whole THP menu on !PREEMPT_RT, so with
    # _rt_patches=yes the symbols below do not exist and these writes are
    # discarded by olddefconfig.
    if [ "$_rt_patches" = "yes" ]; then
        if [ -n "$_hugepage_explicit" ]; then
            _rt_drop "_hugepage=$_hugepage" "mm/Kconfig gates TRANSPARENT_HUGEPAGE on !PREEMPT_RT, so the THP menu does not exist with _rt_patches=yes"
        else
            warning "TRANSPARENT_HUGEPAGE is unavailable with _rt_patches=yes (mm/Kconfig: depends on !PREEMPT_RT)."
            warning "  The default _hugepage=$_hugepage is therefore ignored."
            warning "  Set _rt_patches=no to get THP."
        fi
    else
        case "$_hugepage" in
            always) scripts/config -d TRANSPARENT_HUGEPAGE_MADVISE -e TRANSPARENT_HUGEPAGE_ALWAYS;;
            madvise) scripts/config -d TRANSPARENT_HUGEPAGE_ALWAYS -e TRANSPARENT_HUGEPAGE_MADVISE;;
            *) _die "The value '$_hugepage' is invalid. Choose the correct one again.";;
        esac

        echo "Selecting '$_hugepage' TRANSPARENT_HUGEPAGE config..."
    fi

    ### Clang AutoFDO
    if [ "$_autofdo" = "yes" ]; then
        # A9-era toolchain gate retired (2026-11-02): LLVM is pinned.
        echo "Enabling Clang AutoFDO..."
        scripts/config -e AUTOFDO_CLANG
    fi

    if [ "$_autofdo" = "yes" ] && [ -n "$_autofdo_profile_name" ]; then
        if [ ! -e "${startdir}/${_autofdo_profile_name}" ]; then
            _die "AutoFDO profile '${_autofdo_profile_name}' not found in the PKGBUILD directory."
        fi
        echo "AutoFDO profile has been found..."
        BUILD_FLAGS+=(CLANG_AUTOFDO_PROFILE="${startdir}/${_autofdo_profile_name}")
    fi

    ### Propeller Optimization
    if [ "$_propeller" = "yes" ]; then
        # A10-era toolchain gate retired (2026-11-02): LLVM is pinned.
        echo "Enabling Propeller..."
        scripts/config -e PROPELLER_CLANG
    fi

    if [ "$_propeller" = "yes" ] && [ "$_propeller_profiles" = "yes" ]; then
        if [ ! -e "${startdir}/propeller_cc_profile.txt" ] || [ ! -e "${startdir}/propeller_ld_profile.txt" ]; then
            _die "Propeller profiles not found in the PKGBUILD directory (propeller_cc_profile.txt / propeller_ld_profile.txt)."
        fi
        echo "Propeller profile has been found..."
        BUILD_FLAGS+=(CLANG_PROPELLER_PROFILE_PREFIX="${startdir}/propeller")
    fi

    ### Crash-capture chain (opt-in)
    # Pstore arming is configured in the base config.
    if [ "$_capture_chain" = "yes" ]; then
        echo "Wiring the crash-capture chain..."
        scripts/config -e PSTORE_CONSOLE -e WQ_WATCHDOG \
            -e PANIC_ON_OOPS --set-val PANIC_TIMEOUT 10 \
            -e BOOTPARAM_HARDLOCKUP_PANIC --set-val BOOTPARAM_SOFTLOCKUP_PANIC 1 \
            --set-val MAGIC_SYSRQ_DEFAULT_ENABLE 0x1
    else
        # These writes are a no-op against today's config. They exist so the
        # knob means the same thing in both directions: `_capture_chain=no` is
        # "the config must not carry the chain", whatever a future config sync
        # does to it.
        scripts/config -d PSTORE_CONSOLE -d WQ_WATCHDOG -d PANIC_ON_OOPS \
            --set-val PANIC_TIMEOUT 0 -d BOOTPARAM_HARDLOCKUP_PANIC \
            --set-val BOOTPARAM_SOFTLOCKUP_PANIC 0 \
            --set-val MAGIC_SYSRQ_DEFAULT_ENABLE 0x0
    fi

    ### Select zswap policy
    # Decision (a)/C1: when _zswap is set explicitly it is the single writer of
    # ZSWAP - the explicit value beats _host_tune's policy default (matrix B6,
    # PREC) and the host-tuning block below skips its ZSWAP write. Unset, this
    # block does nothing at all and _host_tune's ZSWAP=n is exactly today's
    # behaviour in every combination. The compressor is a Kconfig choice: the
    # member determines the derived string. ZSWAP_SHRINKER_DEFAULT_ON is pinned so an
    # `on` zswap cannot come up with a silently different reclaim behaviour.
    if [ -n "$_zswap_explicit" ]; then
        case "$_zswap" in
            off)
                scripts/config -d ZSWAP;;
            on|on:*)
                _zswap_comp="${_zswap#on:}"
                [ "$_zswap" = "on" ] && _zswap_comp=zstd
                case "$_zswap_comp" in
                    deflate) _zswap_member=DEFLATE;;
                    lzo)     _zswap_member=LZO;;
                    842)     _zswap_member=842;;
                    lz4)     _zswap_member=LZ4;;
                    lz4hc)   _zswap_member=LZ4HC;;
                    zstd)    _zswap_member=ZSTD;;
                    *) _die "The value '$_zswap' is invalid for _zswap: unknown compressor '$_zswap_comp'. Accepted: deflate, lzo, 842, lz4, lz4hc, zstd.";;
                esac
                scripts/config -e ZSWAP -e ZSWAP_DEFAULT_ON -e ZSWAP_SHRINKER_DEFAULT_ON \
                    -d ZSWAP_COMPRESSOR_DEFAULT_DEFLATE -d ZSWAP_COMPRESSOR_DEFAULT_LZO \
                    -d ZSWAP_COMPRESSOR_DEFAULT_842 -d ZSWAP_COMPRESSOR_DEFAULT_LZ4 \
                    -d ZSWAP_COMPRESSOR_DEFAULT_LZ4HC -d ZSWAP_COMPRESSOR_DEFAULT_ZSTD \
                    -e "ZSWAP_COMPRESSOR_DEFAULT_${_zswap_member}";;
            *)
                _die "The value '$_zswap' is invalid for _zswap. Accepted: off, on, or on:<compressor> with <compressor> one of deflate, lzo, 842, lz4, lz4hc, zstd.";;
        esac
        if [ "$_host_tune" = "yes" ]; then
            echo "_zswap=$_zswap overrides _host_tune's ZSWAP=n policy (explicit user override wins, matrix B6)."
        fi
    fi

    ### Select zram default compressor
    # The ZRAM_DEF_COMP_* members depend on their ZRAM_BACKEND_* backends
    # (drivers/block/zram/Kconfig), so the backend is pinned with the member -
    # a member write alone would be the silent-no-op class on a base without
    # that backend. The derived string ZRAM_DEF_COMP follows the member and is
    # enabled too. Companions (WRITEBACK, TRACK_ENTRY_ACTIME, MEMORY_TRACKING,
    # MULTI_COMP) are deliberately out of scope.
    if [ -n "$_zram_comp_explicit" ]; then
        case "$_zram_comp" in
            lzo-rle) _zram_member=LZORLE;  _zram_backend=LZO;;
            lzo)     _zram_member=LZO;     _zram_backend=LZO;;
            lz4)     _zram_member=LZ4;     _zram_backend=LZ4;;
            lz4hc)   _zram_member=LZ4HC;   _zram_backend=LZ4HC;;
            zstd)    _zram_member=ZSTD;    _zram_backend=ZSTD;;
            deflate) _zram_member=DEFLATE; _zram_backend=DEFLATE;;
            842)     _zram_member=842;     _zram_backend=842;;
            *)
                _die "The value '$_zram_comp' is invalid for _zram_comp. Accepted: zstd, lzo-rle, lzo, lz4, lz4hc, deflate, 842.";;
        esac
        scripts/config -e "ZRAM_BACKEND_${_zram_backend}" \
            -d ZRAM_DEF_COMP_LZORLE -d ZRAM_DEF_COMP_LZO -d ZRAM_DEF_COMP_LZ4 \
            -d ZRAM_DEF_COMP_LZ4HC -d ZRAM_DEF_COMP_ZSTD -d ZRAM_DEF_COMP_DEFLATE \
            -d ZRAM_DEF_COMP_842 -e "ZRAM_DEF_COMP_${_zram_member}"
    fi

    ### Host-derived tuning
    if [ "$_host_tune" = "yes" ]; then
        # MAXSMP off collapses NR_CPUS_RANGE_END to 512 (arch/x86/Kconfig:
        # CPUMASK_OFFSTACK selects 8192, otherwise 512), so an out-of-range
        # _nr_cpus would be silently clamped by Kconfig rather than rejected.
        if ! [[ "$_nr_cpus" =~ ^[0-9]+$ ]] || [ "$_nr_cpus" -lt 2 ] || [ "$_nr_cpus" -gt 512 ]; then
            _die "_nr_cpus must be an integer in [2, 512] (got '$_nr_cpus'); with MAXSMP disabled that is the range arch/x86/Kconfig accepts for NR_CPUS."
        fi
        echo "Applying host tuning (NR_CPUS=$_nr_cpus)..."
        # Decision (a)/B6: an explicit _zswap owns ZSWAP - the policy default
        # yields to the override and this block skips its ZSWAP write and
        # setting.
        if [ -n "$_zswap_explicit" ]; then
            scripts/config -d MAXSMP --set-val NR_CPUS "$_nr_cpus"
        else
            scripts/config -d ZSWAP -d MAXSMP --set-val NR_CPUS "$_nr_cpus"
            # CPUMASK_OFFSTACK is selected by MAXSMP and disappears with it; it is
            # disabled.
        fi
    elif [ -n "$_nr_cpus_explicit" ]; then
        # B16: _nr_cpus is only written by the host-tuning block above, so an
        # explicit value with _host_tune=no used to be ignored in silence.
        # Same explicit-vs-default distinction as _preempt: loud, named, no
        # silent half-application.
        _die "_nr_cpus=$_nr_cpus was set explicitly, but _host_tune=$_host_tune: _nr_cpus is only applied by the host-tuning block (MAXSMP off, NR_CPUS=$_nr_cpus). Set _host_tune=yes or drop _nr_cpus."
    fi

    ### Opt-in hardening profile
    if [ "$_hardened" = "yes" ]; then
        echo "Enabling the opt-in hardening profile..."
        scripts/config -d IOMMU_DEFAULT_DMA_LAZY -e IOMMU_DEFAULT_DMA_STRICT \
            -e INIT_ON_FREE_DEFAULT_ON -e BUG_ON_DATA_CORRUPTION
    fi

    ### Select io_uring
    # Skip-at-default. `off` auto-expands to the measured-working combo (see
    # the head comment): EXPERT unlocks the prompt-locked symbol and ublk goes
    # with it (it `select`s IO_URING). The negatives are robust `!` forms -
    # absent counts as unset, so gating cannot false-fail the opt-out.
    if [ -n "$_io_uring_explicit" ]; then
        case "$_io_uring" in
            on) scripts/config -e IO_URING;;
            off) scripts/config -e EXPERT -d BLK_DEV_UBLK -d IO_URING;;
            *)
                _die "The value '$_io_uring' is invalid for _io_uring. Accepted: on, off.";;
        esac
    fi

    ### Kernel stack erasure
    # The negative is `!` rather than =n: KSTACK_ERASE depends on GCC_PLUGINS ||
    # CC_HAS_SANCOV_STACK_DEPTH_CALLBACK (cc-option, security/Kconfig.hardening)
    # and a toolchain providing neither legitimately hides the symbol - that
    # must not false-fail the off state.
    if [ -n "$_kstack_erase_explicit" ]; then
        case "$_kstack_erase" in
            on) scripts/config -e KSTACK_ERASE;;
            off) scripts/config -d KSTACK_ERASE;;
            *)
                _die "The value '$_kstack_erase' is invalid for _kstack_erase. Accepted: off, on.";;
        esac
    fi

    ### Select LSM stacking order
    # Only the LSM string decides which LSMs actually run (built-but-unlisted
    # LSMs are ignored). AWAITING MAINTAINER STRINGS: the non-default strings
    # are the conservative mapping from the head comment, not maintainer
    # approved. A named LSM's build symbol is enabled with its string so the
    # order cannot name an LSM the kernel was not built with; nothing is ever
    # disabled - the shipped config builds SELINUX, TOMOYO and APPARMOR all
    # =y and lets the string gate activation.
    if [ -n "$_lsm_stack_explicit" ]; then
        case "$_lsm_stack" in
            default)  _lsm_value="landlock,lockdown,yama,integrity,bpf";;
            minimal)  _lsm_value="landlock,lockdown,yama,bpf";;
            apparmor) _lsm_value="landlock,lockdown,yama,apparmor,integrity,bpf"
                      scripts/config -e SECURITY_APPARMOR;;
            selinux)  _lsm_value="landlock,lockdown,yama,selinux,integrity,bpf"
                      scripts/config -e SECURITY_SELINUX;;
            tomoyo)   _lsm_value="landlock,lockdown,yama,tomoyo,integrity,bpf"
                      scripts/config -e SECURITY_TOMOYO;;
            *)
                _die "The value '$_lsm_stack' is invalid for _lsm_stack. Accepted: default, minimal, apparmor, selinux, tomoyo.";;
        esac
        scripts/config --set-str LSM "$_lsm_value"
    fi

    ### Select module signing policy
    # auto = the shipped state: sign everything at modules_install, unsigned
    # modules taint but load, DKMS stays usable. force is the deliberate
    # foot-gun (MODULE_SIG_FORCE rejects every unsigned module) - hence the
    # warning. The signing hash is pinned to SHA-512.
    if [ -n "$_module_sig_explicit" ]; then
        case "$_module_sig" in
            auto)
                scripts/config -e MODULE_SIG -e MODULE_SIG_ALL -d MODULE_SIG_FORCE \
                    -e MODULE_SIG_SHA512 -d MODULE_SIG_SHA256 -d MODULE_SIG_SHA384 \
                    -d MODULE_SIG_SHA3_256 -d MODULE_SIG_SHA3_384 -d MODULE_SIG_SHA3_512;;
            force)
                warning "_module_sig=force: MODULE_SIG_FORCE rejects every unsigned module - DKMS and any manually built out-of-tree module will not load unless signed with this build's key."
                scripts/config -e MODULE_SIG -e MODULE_SIG_ALL -e MODULE_SIG_FORCE \
                    -e MODULE_SIG_SHA512 -d MODULE_SIG_SHA256 -d MODULE_SIG_SHA384 \
                    -d MODULE_SIG_SHA3_256 -d MODULE_SIG_SHA3_384 -d MODULE_SIG_SHA3_512;;
            off)
                scripts/config -d MODULE_SIG -d MODULE_SIG_ALL -d MODULE_SIG_FORCE;;
            *)
                _die "The value '$_module_sig' is invalid for _module_sig. Accepted: auto, force, off.";;
        esac
    fi

    ### Select sanitizer
    # One instrumentation per build: the value domain enforces the KASAN x
    # KCSAN exclusivity (KCSAN depends on !KASAN, lib/Kconfig.kcsan) by only
    # ever naming one, and each arm is the single writer of all three symbols
    # so a _use_current base cannot carry a half-enabled pair. KASAN_GENERIC
    # is the x86 KASAN mode (the choice default) and rides with KASAN.
    if [ -n "$_sanitizer_explicit" ]; then
        case "$_sanitizer" in
            none) scripts/config -d KASAN -d KCSAN -d UBSAN;;
            kasan) scripts/config -d KCSAN -d UBSAN -e KASAN -e KASAN_GENERIC;;
            kcsan) scripts/config -d KASAN -d UBSAN -e KCSAN;;
            ubsan) scripts/config -d KASAN -d KCSAN -e UBSAN;;
            *)
                _die "The value '$_sanitizer' is invalid for _sanitizer. Accepted: none, kasan, kcsan, ubsan.";;
        esac
    fi

    ### Select lockdep
    # All three depend on DEBUG_KERNEL (shipped y); the `!` negatives are
    # dep-robust - a base without DEBUG_KERNEL hides the symbols and must not
    # false-fail the off state.
    if [ -n "$_lockdep_explicit" ]; then
        case "$_lockdep" in
            on) scripts/config -e PROVE_LOCKING -e DEBUG_LOCK_ALLOC -e DEBUG_ATOMIC_SLEEP;;
            off) scripts/config -d PROVE_LOCKING -d DEBUG_LOCK_ALLOC -d DEBUG_ATOMIC_SLEEP;;
            *)
                _die "The value '$_lockdep' is invalid for _lockdep. Accepted: off, on.";;
        esac
    fi

    ### Select kmemleak
    # DEBUG_KMEMLEAK is the only live spelling - the old KMEMLEAK name is gone
    # and writing it would be a silent no-op (the rename trap this knob
    # deliberately exercises). DEFAULT_OFF picks the boot state: on = active
    # at boot, bootonly = compiled in but off until `kmemleak=on`.
    if [ -n "$_kmemleak_explicit" ]; then
        case "$_kmemleak" in
            off) scripts/config -d DEBUG_KMEMLEAK -d DEBUG_KMEMLEAK_DEFAULT_OFF;;
            on) scripts/config -e DEBUG_KMEMLEAK -d DEBUG_KMEMLEAK_DEFAULT_OFF;;
            bootonly) scripts/config -e DEBUG_KMEMLEAK -e DEBUG_KMEMLEAK_DEFAULT_OFF;;
            *)
                _die "The value '$_kmemleak' is invalid for _kmemleak. Accepted: off, on, bootonly.";;
        esac
    fi

    ### Select latency tracers
    # IRQSOFF_TRACER and PREEMPT_TRACER are both written; with the
    # MuQSS patch gone there is no second PREEMPT choice to tolerate.
    # WAKEUP_TRACER is never named: it does not exist in this tree.
    if [ -n "$_latency_tracers_explicit" ]; then
        case "$_latency_tracers" in
            on) scripts/config -e IRQSOFF_TRACER -e PREEMPT_TRACER;;
            off) scripts/config -d IRQSOFF_TRACER -d PREEMPT_TRACER;;
            *)
                _die "The value '$_latency_tracers' is invalid for _latency_tracers. Accepted: off, on.";;
        esac
    fi

    ### Rewrite configuration
    # "yes ''" also feeds "make prepare": syncconfig blocks on stdin prompts
    # whenever the patches introduce Kconfig symbols with unanswered questions.
    # Without it prepare() hangs waiting for user input.
    echo "Rewrite configuration..."
    yes "" | make "${BUILD_FLAGS[@]}" prepare
    yes "" | make "${BUILD_FLAGS[@]}" config >/dev/null
    diff -u ../config .config || :

    ### Prepared version
    make -s kernelrelease > version
    echo "Prepared $pkgbase version $(<version)"

    ### Running make nconfig
    [ "$_makenconfig" = "yes" ] && make "${BUILD_FLAGS[@]}" nconfig

    ### Running make xconfig
    [ "$_makexconfig" = "yes" ] &&  make "${BUILD_FLAGS[@]}" xconfig

    ### Save configuration for later reuse
    echo "Save configuration for later reuse..."
    local basedir="$(dirname "$(readlink "${srcdir}/config")")"
    cat .config > "${basedir}/config-${pkgver}-${pkgrel}${pkgbase#linux}"
}

_sign_modules() {
    msg2 "Signing modules in $1"
    local sign_script="${srcdir}/${_srcname}/scripts/sign-file"
    local sign_key="$(grep -Po 'CONFIG_MODULE_SIG_KEY="\K[^"]*' "${srcdir}/${_srcname}/.config")"
    if [[ ! "$sign_key" =~ ^/ ]]; then
        sign_key="${srcdir}/${_srcname}/${sign_key}"
    fi
    local sign_cert="${srcdir}/${_srcname}/certs/signing_key.x509"
    local hash_algo="$(grep -Po 'CONFIG_MODULE_SIG_HASH="\K[^"]*' "${srcdir}/${_srcname}/.config")"

    local strip_bin="llvm-strip"

    find "$1" -type f -name '*.ko' -print \
        -exec "${strip_bin}" --strip-debug '{}' \; \
        -exec "${sign_script}" "${hash_algo}" "${sign_key}" "${sign_cert}" '{}' \;
}

_compute_pgo_stamp() {
    local _afdo_state="off"
    if [ "${_autofdo:-}" = "yes" ]; then
        if [ -n "${_autofdo_profile_name:-}" ]; then
            local _afdo_hash
            _afdo_hash=$(b2sum "${startdir}/${_autofdo_profile_name}")
            _afdo_state="use:${_afdo_hash%% *}"
        else
            _afdo_state="collect"
        fi
    fi

    local _prop_state="off"
    if [ "${_propeller:-}" = "yes" ]; then
        if [ "${_propeller_profiles:-}" = "yes" ]; then
            local _prop_cc_hash _prop_ld_hash
            _prop_cc_hash=$(b2sum "${startdir}/propeller_cc_profile.txt")
            _prop_ld_hash=$(b2sum "${startdir}/propeller_ld_profile.txt")
            _prop_state="use:${_prop_cc_hash%% *},${_prop_ld_hash%% *}"
        else
            _prop_state="collect"
        fi
    fi

    printf 'autofdo=%s;propeller=%s\n' "$_afdo_state" "$_prop_state"
}

# Kbuild's if_changed_dep tracks command strings and header deps, not the
# contents of -fprofile-sample-use=<file>. Reusing a dirty $srcdir across
# updated PGO profiles mixes objects with different ProfileSummary metadata
# and fails ThinLTO linking; wipe stale objects whenever the profile changes.
_ensure_clean_pgo_tree() {
    local _stamp_file=".pgo-profile.stamp"
    local _wanted_stamp
    _wanted_stamp=$(_compute_pgo_stamp)

    local _existing_obj
    _existing_obj=$(find . -path ./.git -prune -o -name '*.o' -print -quit)
    if [ -n "$_existing_obj" ]; then
        local _current_stamp=""
        if [ -f "$_stamp_file" ]; then
            _current_stamp=$(<"$_stamp_file")
        fi
        if [ "$_current_stamp" != "$_wanted_stamp" ]; then
            echo "WARNING: PGO profile state changed or un-stamped objects found (${_existing_obj}); running make clean to prevent ThinLTO ProfileSummary mismatch..."
            make "${BUILD_FLAGS[@]}" clean
        fi
    fi

    printf '%s\n' "$_wanted_stamp" > "$_stamp_file"
}

build() {
    cd "$_srcname"

    # kernelrelease as prepare() wrote it. Module paths, the zfs configure sed
    # and out-of-tree builds must all agree with what kbuild produced, so derive
    # the uname from that file instead of re-assembling it from pkgver.
    local _kernuname
    _kernuname=$(<version)

    # Baked flags (2026-11-02 rewrite): the recipe owns the kernel's flag set;
    # makepkg.conf never reaches kbuild. MAKEFLAGS (-jN) flows to make natively
    # via the exported env - no -j override.
    BUILD_FLAGS+=("KCFLAGS=${_kernel_cc_flags}")
    echo "Baked kbuild flags: ${BUILD_FLAGS[-1]}"

    _ensure_clean_pgo_tree

    make "${BUILD_FLAGS[@]}" all

    if ! _is_ci_build; then
        make -C tools/bpf/bpftool vmlinux.h feature-clang-bpf-co-re=1
    fi

    # B11: IGNORE_PREEMPT_RT_PRESENCE=1 suppresses the module vendors' own
    # PREEMPT_RT build refusals so an explicitly requested module is forced
    # through when _rt_patches=yes rather than dropped (contrast _build_zfs,
    # which _rt_drop() removes - the ZFS module cannot link at all). No kernel
    # config symbol is written here, so the recorded fact stays PREEMPT_RT=y;
    # build() warns when the pairing happens.
    local MODULE_FLAGS=(
       KERNEL_UNAME="${_kernuname}"
       IGNORE_PREEMPT_RT_PRESENCE=1
       SYSSRC="${srcdir}/${_srcname}"
       SYSOUT="${srcdir}/${_srcname}"
    )

    if [ "$_build_nvidia_open" = "yes" ]; then
        if [ "$_rt_patches" = "yes" ]; then
            warning "nvidia-open is built against a PREEMPT_RT kernel with IGNORE_PREEMPT_RT_PRESENCE=1: the module's own PREEMPT_RT refusal is suppressed (forced, not dropped - B11)."
        fi
        cd "${srcdir}/${_nv_open_pkg}"
        MODULE_FLAGS+=(IGNORE_CC_MISMATCH=yes)
                # nvidia's makefile honors the exported env flags for conftests and
        # tools; its module compile goes through kbuild, which takes only the
        # baked KCFLAGS in BUILD_FLAGS (2026-11-02 rewrite).
        make "${BUILD_FLAGS[@]}" "${MODULE_FLAGS[@]}" modules
    fi

    if [ "$_build_zfs" = "yes" ]; then
        cd ${srcdir}/"zfs"

        local CONFIGURE_FLAGS=()
        CONFIGURE_FLAGS+=("KERNEL_LLVM=1")

        ./autogen.sh
        sed -i "s|\$(uname -r)|${_kernuname}|g" configure
        ./configure "${CONFIGURE_FLAGS[@]}" --prefix=/usr --sysconfdir=/etc --sbindir=/usr/bin \
            --libdir=/usr/lib --datadir=/usr/share --includedir=/usr/include \
            --with-udevdir=/lib/udev --libexecdir=/usr/lib/zfs --with-config=kernel \
            --with-linux="${srcdir}/$_srcname"
        make "${BUILD_FLAGS[@]}"
    fi

    if [ "$_build_r8125" = "yes" ]; then
        cd "${srcdir}/r8125"
        make "${BUILD_FLAGS[@]}" KERNELDIR="$srcdir/$_srcname" modules
    fi

}

_package() {
    pkgdesc="The $pkgdesc kernel and modules"
    depends=('coreutils' 'kmod' 'initramfs')
    optdepends=('wireless-regdb: to set the correct wireless channels of your country'
                'linux-firmware: firmware images needed for some devices'
                'modprobed-db: Keeps track of EVERY kernel module that has ever been probed - useful for those of us who make localmodconfig'
                'scx-scheds: to use sched-ext schedulers')
    provides=(VIRTUALBOX-GUEST-MODULES WIREGUARD-MODULE KSMBD-MODULE V4L2LOOPBACK-MODULE NTSYNC-MODULE VHBA-MODULE ADIOS-MODULE)

    cd "$_srcname"

    local modulesdir="$pkgdir/usr/lib/modules/$(<version)"

    echo "Installing boot image..."
    # systemd expects to find the kernel here to allow hibernation
    # https://github.com/systemd/systemd/commit/edda44605f06a41fb86b7ab8128dcf99161d2344
    install -Dm644 "$(make -s image_name)" "$modulesdir/vmlinuz"

    # Used by mkinitcpio to name the kernel
    echo "$pkgbase" | install -Dm644 /dev/stdin "$modulesdir/pkgbase"

    echo "Installing modules..."
    ZSTD_CLEVEL=19 make "${BUILD_FLAGS[@]}" INSTALL_MOD_PATH="$pkgdir/usr" INSTALL_MOD_STRIP=1 \
        DEPMOD=/doesnt/exist  modules_install  # Suppress depmod

    # remove build links
    rm "$modulesdir"/build
}

_package-headers() {
    pkgdesc="Headers and scripts for building modules for the $pkgdesc kernel"
    depends=(binutils
      glibc
      libelf
      libgcc
      openssl
      pahole
      xxhash
      zlib
      zstd
     "${pkgbase}")
    provides=(LINUX-HEADERS)

    # the stripped vmlinux needs to be relinked when rebuilding out-of-tree modules
    depends+=(clang llvm lld)

    cd "${_srcname}"
    local builddir="$pkgdir/usr/lib/modules/$(<version)/build"

    echo "Installing build files..."
    install -Dt "$builddir" -m644 .config Makefile Module.symvers System.map \
        localversion.* version vmlinux

    if ! _is_ci_build; then
        install -Dt "$builddir" -m644 tools/bpf/bpftool/vmlinux.h
    fi

    install -Dt "$builddir/kernel" -m644 kernel/Makefile
    install -Dt "$builddir/arch/x86" -m644 arch/x86/Makefile
    cp -t "$builddir" -a scripts
    ln -srt "$builddir" "$builddir/scripts/gdb/vmlinux-gdb.py"

    # required when STACK_VALIDATION is enabled
    install -Dt "$builddir/tools/objtool" tools/objtool/objtool

    # required when DEBUG_INFO_BTF_MODULES is enabled
    if [ -f tools/bpf/resolve_btfids/resolve_btfids ]; then
        install -Dt "$builddir/tools/bpf/resolve_btfids" tools/bpf/resolve_btfids/resolve_btfids
    fi

    echo "Installing headers..."
    cp -t "$builddir" -a include
    cp -t "$builddir/arch/x86" -a arch/x86/include
    install -Dt "$builddir/arch/x86/kernel" -m644 arch/x86/kernel/asm-offsets.s

    install -Dt "$builddir/drivers/md" -m644 drivers/md/*.h
    install -Dt "$builddir/net/mac80211" -m644 net/mac80211/*.h

    # https://bugs.archlinux.org/task/13146
    install -Dt "$builddir/drivers/media/i2c" -m644 drivers/media/i2c/msp3400-driver.h

    # https://bugs.archlinux.org/task/20402
    install -Dt "$builddir/drivers/media/usb/dvb-usb" -m644 drivers/media/usb/dvb-usb/*.h
    install -Dt "$builddir/drivers/media/dvb-frontends" -m644 drivers/media/dvb-frontends/*.h
    install -Dt "$builddir/drivers/media/tuners" -m644 drivers/media/tuners/*.h

    # https://bugs.archlinux.org/task/71392
    install -Dt "$builddir/drivers/iio/common/hid-sensors" -m644 drivers/iio/common/hid-sensors/*.h

    echo "Installing KConfig files..."
    find . -name 'Kconfig*' -exec install -Dm644 {} "$builddir/{}" \;

    # Install .rmeta files if they exist
    if compgen -G "rust/*.rmeta" 1>/dev/null; then
        install -Dt "$builddir/rust" -m644 rust/*.rmeta
    fi

    # Install .so files if they exist
    if compgen -G "rust/*.so" 1>/dev/null; then
        install -Dt "$builddir/rust" rust/*.so
    fi

    echo "Installing unstripped VDSO..."
    make INSTALL_MOD_PATH="$pkgdir/usr" vdso_install \
      link=  # Suppress build-id symlinks

    echo "Removing unneeded architectures..."
    local arch
    for arch in "$builddir"/arch/*/; do
        [[ $arch = */x86/ ]] && continue
        echo "Removing $(basename "$arch")"
        rm -r "$arch"
    done

    echo "Removing documentation..."
    rm -r "$builddir/Documentation"

    echo "Removing broken symlinks..."
    find -L "$builddir" -type l -printf 'Removing %P\n' -delete

    echo "Removing loose objects..."
    find "$builddir" -type f -name '*.o' -printf 'Removing %P\n' -delete

    echo "Stripping build tools..."
    local file
    while read -rd '' file; do
        case "$(file -Sib "$file")" in
            application/x-sharedlib\;*)      # Libraries (.so)
                strip -v $STRIP_SHARED "$file" ;;
            application/x-archive\;*)        # Libraries (.a)
                strip -v $STRIP_STATIC "$file" ;;
            application/x-executable\;*)     # Binaries
                strip -v $STRIP_BINARIES "$file" ;;
            application/x-pie-executable\;*) # Relocatable binaries
                strip -v $STRIP_SHARED "$file" ;;
        esac
    done < <(find "$builddir" -type f -perm -u+x ! -name vmlinux -print0)

    echo "Stripping vmlinux..."
    strip -v $STRIP_STATIC "$builddir/vmlinux"

    echo "Adding symlink..."
    mkdir -p "$pkgdir/usr/src"
    ln -sr "$builddir" "$pkgdir/usr/src/$pkgbase"
}

_package-dbg(){
    pkgdesc="Non-stripped vmlinux file for the $pkgdesc kernel"
    depends=("${pkgbase}-headers")

    cd "${_srcname}"
    mkdir -p "$pkgdir/usr/src/debug/${pkgbase}"
    install -Dt "$pkgdir/usr/src/debug/${pkgbase}" -m644 vmlinux
}

_package-zfs(){
    pkgdesc="zfs module for the $pkgdesc kernel"
    depends=('pahole' "${pkgbase}=${_kernver}")
    provides=('ZFS-MODULE')
    license=('CDDL')

    cd "$_srcname"
    local modulesdir="$pkgdir/usr/lib/modules/$(<version)/extramodules"

    cd "${srcdir}/zfs"
    install -dm755 "${modulesdir}"
    install -m644 module/*.ko "${modulesdir}"

    _sign_modules "${modulesdir}"
    find "$pkgdir" -name '*.ko' -exec zstd --rm -19 -T0 {} +
    #  sed -i -e "s/EXTRAMODULES='.*'/EXTRAMODULES='${pkgver}-${pkgbase}'/" "$startdir/zfs.install"
}

_package-nvidia-open(){
    pkgdesc="nvidia open modules of ${_nv_ver} driver for the ${pkgbase} kernel"
    depends=("$pkgbase=$_kernver" "nvidia-utils=${_nv_ver}" "libglvnd")
    provides=('NVIDIA-MODULE')
    conflicts=("$pkgbase-nvidia")
    license=('MIT AND GPL-2.0-only')

    cd "$_srcname"
    local modulesdir="$pkgdir/usr/lib/modules/$(<version)/extramodules"

    cd "${srcdir}/${_nv_open_pkg}"
    install -dm755 "${modulesdir}"
    install -m644 kernel-open/*.ko "${modulesdir}"
    install -Dt "$pkgdir/usr/share/licenses/${pkgname}" -m644 COPYING

    _sign_modules "${modulesdir}"
    find "$pkgdir" -name '*.ko' -exec zstd --rm -19 -T0 {} +
}

_package-r8125() {
    pkgdesc="r8125 modules for the $pkgbase kernel"
    depends=("$pkgbase=$_kernver")
    license=('GPL-2.0-only')

    cd "$_srcname"
    local modulesdir="$pkgdir/usr/lib/modules/$(<version)/extramodules"

    cd "${srcdir}/r8125"
    install -dm755 "${modulesdir}"
    install -m644 src/*.ko "${modulesdir}"

    _sign_modules "${modulesdir}"
    find "$pkgdir" -name '*.ko' -exec zstd --rm -19 -T0 {} +

    # Blacklist r8169 so that r8125 is used instead
    install -dm755 "${pkgdir}/usr/lib/modprobe.d"
    echo "install r8169 /usr/bin/modprobe r8125 || /usr/bin/modprobe --ignore-install r8169" > "${pkgdir}/usr/lib/modprobe.d/${pkgname}.conf"
}

pkgname=("$pkgbase")
[ "$_build_debug" = "yes" ] && pkgname+=("$pkgbase-dbg")
pkgname+=("$pkgbase-headers")
[ "$_build_zfs" = "yes" ] && pkgname+=("$pkgbase-zfs")
[ "$_build_nvidia_open" = "yes" ] && pkgname+=("$pkgbase-nvidia-open")
[ "$_build_r8125" = "yes" ] && pkgname+=("$pkgbase-r8125")
for _p in "${pkgname[@]}"; do
    eval "package_$_p() {
    $(declare -f "_package${_p#$pkgbase}")
    _package${_p#$pkgbase}
    }"
done

# b2sums is a flat list with one entry per source, so it can only ever match one
# combination of the three knobs that change the source set: _build_zfs,
# _build_nvidia_open and _build_r8125. Measured: zfs adds one source, r8125
# adds one, nvidia-open adds four - and _build_debug, _autofdo, _propeller,
# _capture_chain, _hardened, _host_tune and _rt_patches change nothing (BORE is
# in the kernel tree, not a fetched patch). The literal below is
# the combination this file's defaults select, so any other combination needs
# `updpkgsums` once. Per-knob sums would not survive that: updpkgsums rewrites
# this assignment as a whole on every version bump, so a second array kept in
# sync by hand would drift at the first bump.
#
# This block used to be preceded by a `_sums_sched` array, described as being
# "expanded into b2sums below". Nothing ever read it - b2sums has always been
# the literal below - so it was dead weight that still carried a sum for
# misc/0001-rt-i915.patch, a patch the 7.3 set does not ship and this recipe no
# longer fetches. Deleted rather than kept in sync.

b2sums=('SKIP'
        '15f9bfd58ca432b1b2b0ec7d6667019a7b160d9243575dd5e26f9e5c169d1d430d87226ffd3bdbb4bcec3f211fc9d17e706e843fde4f371660c038ba149929cb'
        '13c9e03ee08e9a2022d477404129dd426aa2a314d57d2e597f5bf56f166a511d7fb09002ee8e16e91c0fca04fcc52078bb4213ed787a144bb154af02a5468196')

# The mismatch the comment above describes is fatal, but makepkg only notices it
# after "Retrieving sources", and reports it as "Integrity checks (b2) differ in
# size from the source array" - naming neither the knob nor the remedy. Check
# the pair here instead, at parse time, so the failure costs nothing and says
# what to run.
#
# `updpkgsums` runs `makepkg -g`, which has to source this file to do its job,
# and the whole point of running it is that the sums do not match yet. makepkg
# sets GENINTEG=1 for that mode and sources the PKGBUILD into its own shell, so
# the mode is visible here; without the exemption the guard would make its own
# remedy impossible to run.
if [ "${GENINTEG:-0}" -eq 0 ] && [ "${#b2sums[@]}" -ne "${#source[@]}" ]; then
    _die "b2sums has ${#b2sums[@]} entries but source[] has ${#source[@]} for this knob set.
b2sums is sized for this file's default combination, and these three knobs change
the source set: _build_zfs=${_build_zfs:-unset}, _build_nvidia_open=${_build_nvidia_open}, _build_r8125=${_build_r8125}.
Run 'updpkgsums' in ${startdir} to regenerate b2sums for the current set, then build again."
fi
