# Maintainer: Peter Jung ptr1337 <admin@ptr1337.dev>
# Maintainer: Vasiliy Stelmachenok <ventureo@cachyos.org>
# Contributor: Piotr Gorski <piotrgorski@cachyos.org>
# Contributor: Jan Alexander Steffens (heftig) <jan.steffens@gmail.com>
# Contributor: Tobias Powalowski <tpowa@archlinux.org>
# Contributor: Thomas Baechler <thomas@archlinux.org>

### BUILD OPTIONS
# Set these variables to ANYTHING that is not null or choose proper variable to enable them

### Enable futex cache affinity (prefer waker's LLC on futex wakeup)
: "${_futex_affine:=no}"

### Enable AMD private color properties in amdgpu
: "${_amd_private_color:=no}"

### Explicitness tracking helper for opt-in/override knobs
# Runs before defaults below land; sets _<knob>_explicit for each knob name.
_capture_explicit() {
    local _k _knob_ref
    for _k in "$@"; do
        local -n _knob_ref="$_k"
        printf -v "${_k}_explicit" '%s' "${_knob_ref+set}"
        unset -n _knob_ref
    done
}
_capture_explicit _zswap _cpu_mitigations _kstack_erase _lsm_stack _module_sig \
    _sanitizer _lockdep _kmemleak _latency_tracers

### Profile build variant
# When enabled, appends -profile to pkgbase (e.g. linux-genarch-profile)
# for side-by-side AutoFDO / Propeller training kernels.
: "${_profile_build:=no}"

### Crash-capture chain (opt-in)
# Enables PSTORE_CONSOLE, WQ_WATCHDOG, PANIC_ON_OOPS, PANIC_TIMEOUT=10,
# BOOTPARAM_HARDLOCKUP_PANIC, BOOTPARAM_SOFTLOCKUP_PANIC=1, MAGIC_SYSRQ_DEFAULT_ENABLE=0x1.
: "${_capture_chain:=no}"

### Host-derived tuning
# Disables MAXSMP and sets NR_CPUS=_nr_cpus ([2, 512]). Also disables ZSWAP
# unless _zswap was explicitly set (explicit user override wins).
: "${_host_tune:=yes}"
_nr_cpus_explicit="${_nr_cpus+set}"
: "${_nr_cpus:=192}"

### Zswap policy
# Values: off | on (= on:zstd) | on:<compressor> (deflate, lzo, 842, lz4, lz4hc, zstd).
# Explicit value overrides _host_tune's ZSWAP=n default.
: "${_zswap:=off}"

### AMD pstate default mode
# Values: active (3) | passive (2) | guided (4) | disabled (1).
: "${_amd_pstate_mode:=active}"

### Select BBR as the default TCP congestion control
# Writes DEFAULT_TCP_CONG="bbr", DEFAULT_BBR, NET_SCH_FQ, and keeps CUBIC and
# BBR3 as modules (BBR3 must stay =m to avoid BTF_ID collisions with tcp_bbr.c).
if [ -n "${_tcp_bbr3+set}" ] && [ -z "${_tcp_bbr+set}" ]; then
    _tcp_bbr="$_tcp_bbr3"
    printf '>>> WARNING: _tcp_bbr3 is deprecated and no longer names a BBRv3; use _tcp_bbr (carrying over %s)\n' "$_tcp_bbr" >&2
fi
: "${_tcp_bbr:=yes}"

### CPU mitigation policy
# Build-time counterpart of `mitigations=`. Values: full | off.
: "${_cpu_mitigations:=off}"

### Opt-in hardening profile
# Enables IOMMU_DEFAULT_DMA_STRICT, INIT_ON_FREE_DEFAULT_ON, BUG_ON_DATA_CORRUPTION.
: "${_hardened:=no}"

### Kernel stack erasure
# Values: off | on.
: "${_kstack_erase:=off}"

### LSM stacking order
# Values: default | minimal | apparmor | selinux | tomoyo.
: "${_lsm_stack:=default}"

### Module signing policy
# Values: auto | force | off.
: "${_module_sig:=auto}"

### Sanitizer (mutually exclusive)
# Values: none | kasan | kcsan | ubsan.
: "${_sanitizer:=none}"

### Lockdep
# Values: off | on.
: "${_lockdep:=off}"

### Kmemleak
# Values: off | on | bootonly.
: "${_kmemleak:=off}"

### Latency tracers (IRQSOFF_TRACER + PREEMPT_TRACER)
# Values: off | on.
: "${_latency_tracers:=off}"

### Tweak kernel options prior to a build via nconfig
: "${_makenconfig:=no}"

### Tweak kernel options prior to a build via xconfig
: "${_makexconfig:=no}"

# Compile ONLY used modules to VASTLYreduce the number of modules built
# and the build time.
#
# To keep track of which modules are needed for your specific system/hardware,
# give module_db script a try: https://aur.archlinux.org/packages/modprobed-db
# This PKGBUILD read the database kept if it exists
#
# More at this wiki page ---> https://wiki.archlinux.org/index.php/Modprobed-db
: "${_localmodcfg:=no}"

# Path to the list of used modules
: "${_localmodcfg_path:="$XDG_DATA_HOME/modprobed-db/modprobed.db"}"


# Use the current kernel's .config file
# Enabling this option will use the .config of the RUNNING kernel rather than
# the ARCH defaults. Useful when the package gets updated and you already went
# through the trouble of customizing your config options.  NOT recommended when
# a new kernel is released, but again, convenient for package bumps.
: "${_use_current:=no}"

### Set performance governor as default
: "${_per_gov:=no}"

### Running with a 1000HZ, 750Hz, 600 Hz, 500Hz, 300Hz, 250Hz and 100Hz tick rate
: "${_HZ_ticks:=1000}"

## Choose between periodic, idle or full
### Full tickless can give higher performances in various cases but, depending on hardware, lower consistency.
: "${_tickrate:=full}"

## Choose between full, lazy or dynamic
# Full: Makes all non-critical kernel code preemptible to reduce latency
# Lazy: Same as full but instead of preempting immediately it waits for signals from the scheduler
#       in an attempt to boost throughput.
#       In practice, this doesn't seem to perform well as both throughput and latency suffer
#       compared to full.
: "${_preempt:=full}"

### Transparent Hugepages
# ATTENTION - one of two predefined values should be selected!
# 'always' - always enable THP
# 'madvise' - madvise, prevent applications from allocating more memory resources than necessary
# More infos here:
# https://access.redhat.com/documentation/en-us/red_hat_enterprise_linux/7/html/performance_tuning_guide/sect-red_hat_enterprise_linux-performance_tuning_guide-configuring_transparent_huge_pages
: "${_hugepage:=always}"

# CPU compiler optimizations - Defaults to native if left empty
# - "native" (use compiler autodetection)
# - "zen4" (Use znver4 compiler optimizations)
# - "generic" (kernel's default - to share the package between machines with different CPU µarch as long as they are x86-64)
: "${_processor_opt:=}"

# Clang LTO mode, only available with the "llvm" compiler - options are "none", "full" or "thin".
# ATTENTION - one of three predefined values should be selected!
# "full: uses 1 thread for Linking, slow and uses more memory, theoretically with the highest performance gains."
# "thin: uses multiple threads, faster and uses less memory, may have a lower runtime performance than Full."
# "thin-dist: Similar to thin, but uses a distributed model rather than in-process: https://discourse.llvm.org/t/rfc-distributed-thinlto-build-for-kernel/85934"
# "none: disable LTO
: "${_use_llvm_lto:=thin}"

# Baked compiler flags: recipe owns its flag set entirely (makepkg.conf flags
# never reach kbuild). -O3 comes from config (CC_OPTIMIZE_FOR_PERFORMANCE_O3).
: "${_kernel_cc_flags:="-march=native -mtune=native -falign-functions=32 -falign-loops=32 -ffp-contract=fast -funroll-loops -mprefer-vector-width=256 -Wno-ignored-attributes"}"

# Use suffix -lto only when requested by the user
# yes - enable -lto suffix
# no - disable -lto suffix
# https://github.com/CachyOS/linux-cachyos/issues/36
: "${_use_lto_suffix:=no}"

# Use suffix -gcc when requested by the user
# Enabled by default to show the difference between LTO kernels and GCC kernels
: "${_use_gcc_suffix:=yes}"

# KCFI is a proposed forward-edge control-flow integrity scheme for
# Clang, which is more suitable for kernel use than the existing CFI
# scheme used by CONFIG_CFI_CLANG. kCFI doesn't require LTO, doesn't
# alter function references to point to a jump table, and won't break
# function address equality.
: "${_use_kcfi:=no}"

# Build the zfs module in to the kernel
: "${_build_zfs:=no}"

# Builds the open nvidia module and package it into a own base
# This does replace the requirement of nvidia-open-dkms
# Use this only if you have Turing+ GPU
: "${_build_nvidia_open:=no}"

# Builds the closed nvidia module of the 580xx legacy driver and package it into a own base
# This does replace the requirement of nvidia-580xx-dkms
# Use this for Maxwell, Pascal and Volta GPUs
: "${_build_nvidia_580xx:=no}"

# Builds the r8125 module and package it into its own package
# Replaces requirement for r8125-dkms
: "${_build_r8125:=no}"

# Build a debug package with non-stripped vmlinux
: "${_build_debug:=no}"

# Enable AUTOFDO_CLANG for the first compilation to create a kernel, which can be used for profiling
# Workflow:
# https://cachyos.org/blog/2411-kernel-autofdo/
# 1. Compile Kernel with _autofdo=yes and _build_debug=yes
# 2. Boot the kernel in QEMU or on your system, see Workload
# 3. Profile the kernel and convert the profile, see Generating the Profile for AutoFDO
# 4. Put the profile beside the PKGBUILD and set _autofdo_profile_name to its filename.
# 5. Run updpkgsums with the same options as makepkg whenever profile inputs change.
: "${_autofdo:=no}"

# Name for the AutoFDO profile
: "${_autofdo_profile_name:=}"

# Propeller on top of AutoFDO
# 1. Keep the AutoFDO profile and _build_debug=yes. Enable _propeller=yes.
# 2. Boot the training kernel and record the workload again without perf record -z.
# 3. From the PKGBUILD directory, use the matching training kernel's vmlinux:
#    generate_propeller_profiles --binary=/usr/src/debug/linux-cachyos/vmlinux \
#        --profile=propeller.data --cc_profile=propeller_cc_profile.txt \
#        --ld_profile=propeller_ld_profile.txt
# 4. Set _propeller_profiles=yes to require both files, run updpkgsums and rebuild
#    with the same AutoFDO profile. Use makepkg without -e to stage new files.
: "${_propeller:=no}"

# auto uses a complete pair beside the PKGBUILD and trains if both are absent.
# Use no to retrain with old files present, or yes to require both files.
: "${_propeller_profiles:=auto}"

# ATTENTION: Do not modify after this line
_die() { error "$@" ; exit 1; }

_is_lto_kernel() {
    [[ "$_use_llvm_lto" = "thin" || "$_use_llvm_lto" = "full"  || "$_use_llvm_lto" = "thin-dist" ]]
    return $?
}

if _is_lto_kernel && [ "$_use_lto_suffix" = "yes"  ]; then
    _pkgsuffix=cachyos-lto
elif ! _is_lto_kernel && [ "$_use_gcc_suffix" = "yes" ]; then
    _pkgsuffix=cachyos-gcc
else
    _pkgsuffix=cachyos
fi

pkgbase="linux-$_pkgsuffix"
if [ "$_profile_build" = "yes" ]; then
    pkgbase+="-profile"
fi
_major=7.4
_minor=0
#_minorc=$((_minor+1))
#_rcver=rc8
pkgver=${_major}.${_minor}
_tagrel=5
pkgrel=6
_srcname=cachyos-${_major}.${_minor}-${_tagrel}
pkgdesc='Linux EEVDF + LTO + AutoFDO Cachy Sauce Kernel by CachyOS with other patches and improvements.'
_kernver="$pkgver-$pkgrel"
_kernuname="${pkgver}-${_pkgsuffix}"
arch=('x86_64')
url="https://github.com/CachyOS/linux-cachyos"
license=('GPL-2.0-only')
options=('!strip' '!debug' '!lto')
makedepends=(
  bc
  binutils
  cpio
  gettext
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

_patchsource="https://raw.githubusercontent.com/cachyos/kernel-patches/master/${_major}"
_nv_ver=620.85.02
_nv_pkg="NVIDIA-Linux-x86_64-${_nv_ver}"
_nv_open_pkg="NVIDIA-kernel-module-source-${_nv_ver}"
_nv_580xx_ver=580.196.11
_nv_580xx_pkg="NVIDIA-Linux-x86_64-${_nv_580xx_ver}"
source=(
    "https://github.com/CachyOS/linux/releases/download/${_srcname}/${_srcname}.tar.gz"{,.asc}
    "config"
)
validpgpkeys=(
  E18447AC260021D31F3FF6C4C8A2A4774B8B63C4  # Eric Naim <dnaim@cachyos.org>
  E8B9AA39F054E30E8290D492C3C4820857F654FE  # Peter Jung <admin@ptr1337.dev>
  FA8F4EED8E0A3C02E087A18E886DC30D41BCA90F  # Peter Jung <ptr1337@cachyos.org>
)

# LLVM makedepends
if _is_lto_kernel; then
    makedepends+=(clang llvm lld)
    source+=("${_patchsource}/misc/dkms-clang.patch")
    BUILD_FLAGS=(
        CC=clang
        LD=ld.lld
        LLVM=1
        LLVM_IAS=1
    )
fi

# ZFS support
if [ "$_build_zfs" = "yes" ]; then
    makedepends+=(git)
    source+=("git+https://github.com/cachyos/zfs.git#commit=ee9e4c47d2e1693b5c74ddceda8b528be3870b73")
fi


if [ "$_build_nvidia_open" = "yes" ]; then
    source+=("https://download.nvidia.com/XFree86/${_nv_open_pkg%"-$_nv_ver"}/${_nv_open_pkg}.tar.xz"
             "${_patchsource}/misc/nvidia/0001-fix-dsc-correct-RC-parameter-tables-to-match-VESA-DS.patch"
             "${_patchsource}/misc/nvidia/0002-fix-dp-add-Bigscreen-Beyond-VR-headset-to-WAR-databa.patch"
             "${_patchsource}/misc/nvidia/0006-fix-rmapi-insert-DMA-mapping-before-DevMemoryTable-e.patch")
fi

if [ "$_build_nvidia_580xx" = "yes" ]; then
    source+=("https://us.download.nvidia.com/XFree86/Linux-x86_64/${_nv_580xx_ver}/${_nv_580xx_pkg}.run"
             "${_patchsource}/misc/nvidia-580xx/0001-Enable-atomic-kernel-modesetting-by-default.patch"
             "${_patchsource}/misc/nvidia-580xx/0002-fix-hw-cursor-kde.patch"
             "${_patchsource}/misc/nvidia-580xx/0003-Fix-build-on-Linux-7.4.patch"
             "${_patchsource}/misc/nvidia-580xx/0005-uvm-Guard-bottom-half-queue-flush-on-suspend.patch")
fi

if [[ $_autofdo = yes || $_propeller = yes ]] && ! _is_lto_kernel; then
    warning "AutoFDO and Propeller require a Clang build. Disabling them for this GCC build."
    _autofdo=no
    _propeller=no
    _propeller_profiles=no
fi

# Keep the selected profiles in source so makepkg verifies their checksums.
_profile_files=()
if [[ $_autofdo = yes && -n $_autofdo_profile_name ]]; then
    _profile_files+=("$_autofdo_profile_name")
fi

if [[ $_propeller = yes ]]; then
    case "$_propeller_profiles" in
        auto)
            if [[ -e propeller_cc_profile.txt || -e propeller_ld_profile.txt ||
                  -L propeller_cc_profile.txt || -L propeller_ld_profile.txt ]]; then
                _propeller_profiles=yes
            else
                _propeller_profiles=no
            fi ;;
        yes|no) ;;
        *) _die "Set _propeller_profiles to auto, yes or no." ;;
    esac
    if [[ $_propeller_profiles = yes ]]; then
        _profile_files+=(propeller_cc_profile.txt propeller_ld_profile.txt)
    fi
elif [[ $_propeller_profiles = yes ]]; then
    _die "Set _propeller=yes to use Propeller profiles."
fi

for _profile in "${_profile_files[@]}"; do
    [[ $_profile != */* ]] || _die "Use a profile filename beside the PKGBUILD: $_profile"
    [[ -f $_profile && -r $_profile && -s $_profile ]] ||
        _die "Missing, unreadable or empty profile beside the PKGBUILD: $_profile"
    source+=("$_profile")
done

if [ "$_build_r8125" = "yes" ]; then
    source+=("git+https://github.com/aravance/r8125.git")
fi

export KBUILD_BUILD_HOST=cachyos
export KBUILD_BUILD_USER="$pkgbase"
export KBUILD_BUILD_TIMESTAMP="$(date -Ru${SOURCE_DATE_EPOCH:+d @$SOURCE_DATE_EPOCH})"

prepare() {
    if [ "$_build_nvidia_580xx" = "yes" ]; then
        sh "${_nv_580xx_pkg}.run" --extract-only
    fi

    cd "$_srcname"

    echo "Setting version..."
    echo "-$pkgrel" > localversion.10-pkgrel
    echo "${pkgbase#linux}" > localversion.20-pkgname

    local src
    for patch in "${source[@]}"; do
        patch="${patch%%::*}"
        src="${patch##*/}"
        src="${src%.zst}"
        [[ $src = *.patch ]] || continue
        echo "Applying patch $src..."
        if [[ "$patch" == "${_patchsource}"/misc/nvidia/* ]]; then
            patch -Np1 < "../$src" -d "${srcdir}/${_nv_open_pkg}"
        elif [[ "$patch" == "${_patchsource}"/misc/nvidia-580xx/* ]]; then
            patch -Np1 < "../$src" -d "${srcdir}/${_nv_580xx_pkg}/kernel"
        else
            patch -Np1 < "../$src"
        fi
    done

    echo "Setting config..."
    cp ../config .config

    if [ -f kernel/configs/genarch-amd-trim.config ]; then
        echo "Applying in-tree AMD PC trim fragment..."
        scripts/kconfig/merge_config.sh -m .config kernel/configs/genarch-amd-trim.config
    fi

    ### Select CPU optimization
    if [ -n "$_processor_opt" ]; then
        MARCH="${_processor_opt^^}"

        case "$MARCH" in
            GENERIC_V[1-4]) scripts/config -e GENERIC_CPU -d MZEN4 -d X86_NATIVE_CPU \
                --set-val X86_64_VERSION "${MARCH//GENERIC_V}";;
            ZEN4) scripts/config -d GENERIC_CPU -e MZEN4 -d X86_NATIVE_CPU;;
            NATIVE) scripts/config -d GENERIC_CPU -d MZEN4 -e X86_NATIVE_CPU;;
        esac
    else
        scripts/config -d GENERIC_CPU -d MZEN4 -e X86_NATIVE_CPU
    fi

    ### Verify tree-owned scheduler symbols exist
    grep -q '^config SCHED_BORE$' init/Kconfig || _die "Missing config SCHED_BORE in init/Kconfig."
    grep -q '^config SCHED_POC_SELECTOR$' init/Kconfig || _die "Missing config SCHED_POC_SELECTOR in init/Kconfig."

    ### Enable KCFI
    if [ "$_use_kcfi" = "yes" ]; then
        if [ "$_cpu_mitigations" = "off" ]; then
            warning "kCFI: CFI_AUTO_DEFAULT dropped under _cpu_mitigations=off - FINEIBT needs MITIGATION_RETPOLINE, which the mitigations strip removes. kCFI itself (CFI) stays on."
            echo "Enabling kCFI (without CFI_AUTO_DEFAULT: _cpu_mitigations=off)"
            scripts/config -e CFI -d CFI_AUTO_DEFAULT
        else
            for _kcfi_dep in X86_KERNEL_IBT MITIGATION_RETPOLINE; do
                grep -q "^CONFIG_${_kcfi_dep}=y" .config ||
                    _die "kCFI (_use_kcfi=yes): CFI_AUTO_DEFAULT depends on FINEIBT (X86_KERNEL_IBT && CFI && MITIGATION_RETPOLINE), but the base config leaves ${_kcfi_dep} off."
            done
            echo "Enabling kCFI"
            scripts/config -e CFI -e CFI_AUTO_DEFAULT
        fi
    fi

    ### Select CPU mitigation policy
    if [ -n "$_cpu_mitigations_explicit" ]; then
        case "$_cpu_mitigations" in
            full) scripts/config -e CPU_MITIGATIONS;;
            off)  scripts/config -d CPU_MITIGATIONS;;
            *)    _die "The value '$_cpu_mitigations' is invalid for _cpu_mitigations. Accepted: full, off.";;
        esac
    fi

    ### Select LLVM level
    case "$_use_llvm_lto" in
        thin) scripts/config -e LTO_CLANG_THIN;;
        thin-dist) scripts/config -e LTO_CLANG_THIN_DIST;;
        full) scripts/config -e LTO_CLANG_FULL;;
        none) scripts/config -e LTO_NONE;;
        *) _die "The value '$_use_llvm_lto' is invalid. Choose the correct one again.";;
    esac

    echo "Selecting '$_use_llvm_lto' LLVM level..."

    ### Select tick rate
    case "$_HZ_ticks" in
        100|250|500|600|750|1000)
            scripts/config -d HZ_300 -e "HZ_${_HZ_ticks}" --set-val HZ "${_HZ_ticks}";;
        300)
            scripts/config -e HZ_300 --set-val HZ 300;;
        *)
            _die "The value $_HZ_ticks is invalid. Choose the correct one again."
    esac

    echo "Setting tick rate to ${_HZ_ticks}Hz..."

    ### Select performance governor
    if [ "$_per_gov" = "yes" ]; then
        echo "Setting performance governor..."
        scripts/config -d CPU_FREQ_DEFAULT_GOV_SCHEDUTIL \
            -e CPU_FREQ_DEFAULT_GOV_PERFORMANCE
    fi

    ### Select AMD pstate default mode
    case "$_amd_pstate_mode" in
        active)   scripts/config --set-val X86_AMD_PSTATE_DEFAULT_MODE 3;;
        passive)  scripts/config --set-val X86_AMD_PSTATE_DEFAULT_MODE 2;;
        guided)   scripts/config --set-val X86_AMD_PSTATE_DEFAULT_MODE 4;;
        disabled) scripts/config --set-val X86_AMD_PSTATE_DEFAULT_MODE 1;;
        *)
            _die "The value '$_amd_pstate_mode' is invalid for _amd_pstate_mode. Accepted: active, passive, guided, disabled.";;
    esac

    ### Select tick type
    case "$_tickrate" in
        periodic) scripts/config -d NO_HZ_IDLE -d NO_HZ_FULL -d NO_HZ -d NO_HZ_COMMON -e HZ_PERIODIC;;
        idle) scripts/config -d HZ_PERIODIC -d NO_HZ_FULL -e NO_HZ_IDLE  -e NO_HZ -e NO_HZ_COMMON;;
        full) scripts/config -d HZ_PERIODIC -d NO_HZ_IDLE -d CONTEXT_TRACKING_FORCE -e NO_HZ_FULL_NODEF -e NO_HZ_FULL -e NO_HZ -e NO_HZ_COMMON -e CONTEXT_TRACKING;;
        *) _die "The value '$_tickrate' is invalid. Choose the correct one again.";;
    esac

    echo "Selecting '$_tickrate' tick type..."

    ### Select preempt type
    case "$_preempt" in
        full) scripts/config -e PREEMPT -d PREEMPT_LAZY;;
        lazy) scripts/config -d PREEMPT -e PREEMPT_LAZY;;
        *) _die "The value '$_preempt' is invalid. Choose the correct one again.";;
    esac

    echo "Selecting '$_preempt' preempt type..."

    ### Enable futex cache affinity
    if [ "$_futex_affine" = "yes" ]; then
        echo "Enabling SCHED_FUTEX_AFFINE..."
        scripts/config -e SCHED_FUTEX_AFFINE
    fi

    ### Enable AMD private color
    if [ "$_amd_private_color" = "yes" ]; then
        echo "Enabling AMD_PRIVATE_COLOR..."
        scripts/config -e AMD_PRIVATE_COLOR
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
    fi

    ### Select THP
    case "$_hugepage" in
        always) scripts/config -d TRANSPARENT_HUGEPAGE_MADVISE -e TRANSPARENT_HUGEPAGE_ALWAYS;;
        madvise) scripts/config -d TRANSPARENT_HUGEPAGE_ALWAYS -e TRANSPARENT_HUGEPAGE_MADVISE;;
        *) _die "The value '$_hugepage' is invalid. Choose the correct one again.";;
    esac

    echo "Selecting '$_hugepage' TRANSPARENT_HUGEPAGE config..."

    ### Optionally use running kernel's config
    # code originally by nous; http://aur.archlinux.org/packages.php?ID=40191
    if [ "$_use_current" = "yes" ]; then
        if [[ -s /proc/config.gz ]]; then
            echo "Extracting config from /proc/config.gz..."
            # modprobe configs
            zcat /proc/config.gz > ./.config
        else
            warning "Your kernel was not compiled with IKPROC!"
            warning "You cannot read the current config!"
            warning "Aborting!"
            exit
        fi
    fi

    ### Optionally load needed modules for the make localmodconfig
    # See https://aur.archlinux.org/packages/modprobed-db
    if [ "$_localmodcfg" = "yes" ]; then
        if [ -e "$_localmodcfg_path" ]; then
            echo "Running Steven Rostedt's make localmodconfig now"
            make "${BUILD_FLAGS[@]}" LSMOD="${_localmodcfg_path}" localmodconfig
        else
            _die "No modprobed.db data found"
        fi
    fi

    # Apply requested profiling options after importing or pruning the config.
    if [ "$_autofdo" = "yes" ]; then
        scripts/config -e AUTOFDO_CLANG
    fi
    if [ "$_propeller" = "yes" ]; then
        scripts/config -e PROPELLER_CLANG
    fi

    ### Crash-capture chain (opt-in)
    if [ "$_capture_chain" = "yes" ]; then
        echo "Wiring the crash-capture chain..."
        scripts/config -e PSTORE_CONSOLE -e WQ_WATCHDOG \
            -e PANIC_ON_OOPS --set-val PANIC_TIMEOUT 10 \
            -e BOOTPARAM_HARDLOCKUP_PANIC --set-val BOOTPARAM_SOFTLOCKUP_PANIC 1 \
            --set-val MAGIC_SYSRQ_DEFAULT_ENABLE 0x1
    else
        scripts/config -d PSTORE_CONSOLE -d WQ_WATCHDOG -d PANIC_ON_OOPS \
            --set-val PANIC_TIMEOUT 0 -d BOOTPARAM_HARDLOCKUP_PANIC \
            --set-val BOOTPARAM_SOFTLOCKUP_PANIC 0 \
            --set-val MAGIC_SYSRQ_DEFAULT_ENABLE 0x0
    fi

    ### Select zswap policy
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
            echo "_zswap=$_zswap overrides _host_tune's ZSWAP=n policy."
        fi
    fi

    ### Host-derived tuning
    if [ "$_host_tune" = "yes" ]; then
        if ! [[ "$_nr_cpus" =~ ^[0-9]+$ ]] || [ "$_nr_cpus" -lt 2 ] || [ "$_nr_cpus" -gt 512 ]; then
            _die "_nr_cpus must be an integer in [2, 512] (got '$_nr_cpus'); with MAXSMP disabled that is the range arch/x86/Kconfig accepts for NR_CPUS."
        fi
        echo "Applying host tuning (NR_CPUS=$_nr_cpus)..."
        if [ -n "$_zswap_explicit" ]; then
            scripts/config -d MAXSMP --set-val NR_CPUS "$_nr_cpus"
        else
            scripts/config -d ZSWAP -d MAXSMP --set-val NR_CPUS "$_nr_cpus"
        fi
    elif [ -n "$_nr_cpus_explicit" ]; then
        _die "_nr_cpus=$_nr_cpus was set explicitly, but _host_tune=$_host_tune: _nr_cpus is only applied by the host-tuning block. Set _host_tune=yes or drop _nr_cpus."
    fi

    ### Opt-in hardening profile
    if [ "$_hardened" = "yes" ]; then
        echo "Enabling the opt-in hardening profile..."
        scripts/config -d IOMMU_DEFAULT_DMA_LAZY -e IOMMU_DEFAULT_DMA_STRICT \
            -e INIT_ON_FREE_DEFAULT_ON -e BUG_ON_DATA_CORRUPTION
    fi

    ### Kernel stack erasure
    if [ -n "$_kstack_erase_explicit" ]; then
        case "$_kstack_erase" in
            on)  scripts/config -e KSTACK_ERASE;;
            off) scripts/config -d KSTACK_ERASE;;
            *)   _die "The value '$_kstack_erase' is invalid for _kstack_erase. Accepted: off, on.";;
        esac
    fi

    ### Select LSM stacking order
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
    if [ -n "$_sanitizer_explicit" ]; then
        case "$_sanitizer" in
            none)  scripts/config -d KASAN -d KCSAN -d UBSAN;;
            kasan) scripts/config -d KCSAN -d UBSAN -e KASAN -e KASAN_GENERIC;;
            kcsan) scripts/config -d KASAN -d UBSAN -e KCSAN;;
            ubsan) scripts/config -d KASAN -d KCSAN -e UBSAN;;
            *)
                _die "The value '$_sanitizer' is invalid for _sanitizer. Accepted: none, kasan, kcsan, ubsan.";;
        esac
    fi

    ### Select lockdep
    if [ -n "$_lockdep_explicit" ]; then
        case "$_lockdep" in
            on)  scripts/config -e PROVE_LOCKING -e DEBUG_LOCK_ALLOC -e DEBUG_ATOMIC_SLEEP;;
            off) scripts/config -d PROVE_LOCKING -d DEBUG_LOCK_ALLOC -d DEBUG_ATOMIC_SLEEP;;
            *)
                _die "The value '$_lockdep' is invalid for _lockdep. Accepted: off, on.";;
        esac
    fi

    ### Select kmemleak
    if [ -n "$_kmemleak_explicit" ]; then
        case "$_kmemleak" in
            off)      scripts/config -d DEBUG_KMEMLEAK -d DEBUG_KMEMLEAK_DEFAULT_OFF;;
            on)       scripts/config -e DEBUG_KMEMLEAK -d DEBUG_KMEMLEAK_DEFAULT_OFF;;
            bootonly) scripts/config -e DEBUG_KMEMLEAK -e DEBUG_KMEMLEAK_DEFAULT_OFF;;
            *)
                _die "The value '$_kmemleak' is invalid for _kmemleak. Accepted: off, on, bootonly.";;
        esac
    fi

    ### Select latency tracers
    if [ -n "$_latency_tracers_explicit" ]; then
        case "$_latency_tracers" in
            on)  scripts/config -e IRQSOFF_TRACER -e PREEMPT_TRACER;;
            off) scripts/config -d IRQSOFF_TRACER -d PREEMPT_TRACER;;
            *)
                _die "The value '$_latency_tracers' is invalid for _latency_tracers. Accepted: off, on.";;
        esac
    fi

    ### Rewrite configuration
    echo "Rewrite configuration..."
    make "${BUILD_FLAGS[@]}" prepare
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

    if [ "$_use_llvm_lto" != "none" ]; then
        local strip_bin="llvm-strip"
    else
        local strip_bin="strip"
    fi

    find "$1" -type f -name '*.ko' -print \
        -exec "${strip_bin}" --strip-debug '{}' \; \
        -exec "${sign_script}" "${hash_algo}" "${sign_key}" "${sign_cert}" '{}' \;
}

build() {
    cd "$_srcname"

    # makepkg -e skips prepare() and source extraction.
    local profile
    for profile in "${_profile_files[@]}"; do
        [[ -f $srcdir/$profile && -r $srcdir/$profile && -s $srcdir/$profile ]] ||
            _die "Missing or invalid $profile in srcdir. Rerun makepkg without -e."
    done
    if [ "$_autofdo" = "yes" ]; then
        grep -qx 'CONFIG_AUTOFDO_CLANG=y' .config || _die "Prepare a kernel with CONFIG_AUTOFDO_CLANG=y."
        if [ -n "$_autofdo_profile_name" ]; then
            echo "Using AutoFDO profile $_autofdo_profile_name..."
            BUILD_FLAGS+=(CLANG_AUTOFDO_PROFILE="${srcdir}/${_autofdo_profile_name}")
        fi
    fi
    if [ "$_propeller" = "yes" ]; then
        grep -qx 'CONFIG_PROPELLER_CLANG=y' .config || _die "Prepare a kernel with CONFIG_PROPELLER_CLANG=y."
        if [ "$_propeller_profiles" = "yes" ]; then
            echo "Using Propeller compiler and linker profiles..."
            BUILD_FLAGS+=(CLANG_PROPELLER_PROFILE_PREFIX="${srcdir}/propeller")
        else
            echo "Building a Propeller training kernel..."
        fi
    fi

    BUILD_FLAGS+=("KCFLAGS=${_kernel_cc_flags}")
    echo "Baked kbuild flags: ${BUILD_FLAGS[-1]}"

    make "${BUILD_FLAGS[@]}" -j"$(nproc)" all
    make -C tools/bpf/bpftool vmlinux.h feature-clang-bpf-co-re=1

    local MODULE_FLAGS=(
       KERNEL_UNAME="${_kernuname}"
       SYSSRC="${srcdir}/${_srcname}"
       SYSOUT="${srcdir}/${_srcname}"
    )

    if [ "$_build_nvidia_open" = "yes" ]; then
        cd "${srcdir}/${_nv_open_pkg}"
        MODULE_FLAGS+=(IGNORE_CC_MISMATCH=yes)
        CFLAGS= CXXFLAGS= LDFLAGS= make "${BUILD_FLAGS[@]}" "${MODULE_FLAGS[@]}" -j"$(nproc)" modules
    fi

    if [ "$_build_nvidia_580xx" = "yes" ]; then
        cd "${srcdir}/${_nv_580xx_pkg}/kernel"
        CFLAGS= CXXFLAGS= LDFLAGS= make "${BUILD_FLAGS[@]}" "${MODULE_FLAGS[@]}" -j"$(nproc)" modules
    fi

    if [ "$_build_zfs" = "yes" ]; then
        cd ${srcdir}/"zfs"

        local CONFIGURE_FLAGS=()
        [ "$_use_llvm_lto" != "none" ] && CONFIGURE_FLAGS+=("KERNEL_LLVM=1")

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
    # Replace LTO kernel with the default kernel
    if _is_lto_kernel; then
        provides+=(linux-cachyos-lto=$_kernver)
        replaces=(linux-cachyos-lto)
    fi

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

    if _is_lto_kernel; then
        provides+=(linux-cachyos-lto-headers=$_kernver)
        replaces=(linux-cachyos-lto-headers)
        depends+=(clang llvm lld)
    fi

    cd "${_srcname}"
    local builddir="$pkgdir/usr/lib/modules/$(<version)/build"

    echo "Installing build files..."
    install -Dt "$builddir" -m644 .config Makefile Module.symvers System.map \
        localversion.* version vmlinux tools/bpf/bpftool/vmlinux.h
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

    # Install generated Rust files
    if [ -d rust/kernel ]; then
        while IFS= read -r -d "" _gen; do
            install -Dm644 "$_gen" "$builddir/$_gen"
        done < <(find rust -type f -name 'generated_*.rs' -print0)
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
    conflicts=("$pkgbase-nvidia" "$pkgbase-nvidia-580xx")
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

_package-nvidia-580xx(){
    pkgdesc="nvidia module of ${_nv_580xx_ver} driver for the ${pkgbase} kernel"
    depends=("$pkgbase=$_kernver" "nvidia-580xx-utils=${_nv_580xx_ver}" "libglvnd")
    provides=('NVIDIA-MODULE')
    conflicts=("$pkgbase-nvidia-open")
    license=('custom')

    cd "$_srcname"
    local modulesdir="$pkgdir/usr/lib/modules/$(<version)/extramodules"

    cd "${srcdir}/${_nv_580xx_pkg}"
    install -dm755 "${modulesdir}"
    install -m644 kernel/*.ko "${modulesdir}"
    install -Dt "$pkgdir/usr/share/licenses/${pkgname}" -m644 LICENSE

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
[ "$_build_nvidia_580xx" = "yes" ] && pkgname+=("$pkgbase-nvidia-580xx")
[ "$_build_r8125" = "yes" ] && pkgname+=("$pkgbase-r8125")
for _p in "${pkgname[@]}"; do
    eval "package_$_p() {
    $(declare -f "_package${_p#$pkgbase}")
    _package${_p#$pkgbase}
    }"
done

b2sums=('ecfed7f5cef61be6de6b21d0c19100f978a7e6350731ae4a28c02d0d0613f16ecbec3ed1bd0c5bb05c7d119cfc22687f6a9b00d11672150eb96ff8cb070e35f3'
        'SKIP'
        '8c3d46ba9f6b83ca27a796374841254f02bd4600f58a78a9a07b88719996c3e546569cebab39611fc438ddb844aa54aa8968aed471acfa3530ae7c5eee19eea5'
        'cb10d76ed978235db2f7db2de8a239331cf0b1bbf0482d32a5037e3602d6f9fb10a582a719ea49d53b7c15ff465e0f1a0594e61f3b235508336c67aa13f12bb4')
