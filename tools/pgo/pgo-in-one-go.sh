#!/usr/bin/env bash
#
# pgo-in-one-go.sh — Discrete Bare-Metal Profile-Guided Optimization (AutoFDO + Propeller)
#
# Orchestrates 3-phase bare-metal profile collection and compilation:
#   Phase 1: Compile baseline AutoFDO profiling kernel (`linux-genarch-profile`)
#   Phase 2: Collect live host PMU AutoFDO branch trace & convert to `afdo.prof`,
#            then immediately build Propeller instrumentation profiling kernel (`linux-genarch-profile`)
#   Phase 3: Collect live host PMU Propeller branch trace & convert to Propeller profiles,
#            then immediately produce final Full LTO production kernel (`linux-genarch`)
#
# Design Rules:
#   - Strictly single-phase execution (--phase 1|2|3); hands reboot/installation to user.
#   - No virtual machines (no QEMU, no virtme-ng, no perf kvm).
#   - Phase 2 & 3 sample real PMU hardware branches (cycles:k -j any,k) on the live host.
#   - Anti-dumb guards: prevents running Phase 3 without genuine profiles; validates
#     BuildID in Phase 2 & 3 and .llvm_bb_addr_map in Phase 3.
#   - Phase 1 & 2 produce `linux-genarch-profile` packages (non-conflicting with production kernel).
#   - Phase 3 produces production `linux-genarch` packages and prompts to clean up profile packages.
#

set -euo pipefail

PGO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_DIR="$(cd "${PGO_DIR}/../.." && pwd)"
LOG_DIR="${SCRIPT_DIR}/.logs"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
LOG_FILE="${LOG_DIR}/pgo-pipeline-${TIMESTAMP}.log"
TEMP_FILES=()

cleanup_temp_files() {
    [ "$DRY_RUN" -eq 1 ] && return 0
    local f
    for f in "${TEMP_FILES[@]}"; do
        [ -n "$f" ] && rm -f "$f"
    done
}
trap cleanup_temp_files EXIT

# Profile file locations
AUTOFDO_PROFILE="${SCRIPT_DIR}/afdo.prof"
PROPELLER_CC="${SCRIPT_DIR}/propeller_cc_profile.txt"
PROPELLER_LD="${SCRIPT_DIR}/propeller_ld_profile.txt"

# Host PMU parameters
PERF_EVENT="cycles:k"
PERF_BRANCH="any,k"
PERF_PERIOD="250007"
DEFAULT_DURATION=300 # 5 minutes default sampling

# CLI & Environment parameters
TARGET_PHASE=0
DURATION="${PGO_DURATION:-${DURATION:-${DEFAULT_DURATION}}}"
WORKLOAD_SCRIPT="${PGO_WORKLOAD:-${WORKLOAD_SCRIPT:-}}"
DRY_RUN=0
CLI_JOBS_SPECIFIED=0
JOBS="${PGO_JOBS:-$(nproc)}"
PGO_BUILDDIR="${PGO_BUILDDIR:-${BUILDDIR:-}}"
INSTALL_PACKAGES="${PGO_INSTALL:-0}"

# ─────────────────────────────────────────────────────────────────────────────
# Output & Logging Helpers
# ─────────────────────────────────────────────────────────────────────────────

log() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] [PGO] $*"
    echo "$msg"
    if [ "$DRY_RUN" -eq 0 ] && [ -d "${LOG_DIR}" ]; then
        echo "$msg" >> "${LOG_FILE}"
    fi
}

warn() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] [WARN] $*"
    echo -e "\033[1;33m$msg\033[0m" >&2
    if [ "$DRY_RUN" -eq 0 ] && [ -d "${LOG_DIR}" ]; then
        echo "$msg" >> "${LOG_FILE}"
    fi
}

die() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] [ERROR] $*"
    echo -e "\033[1;31m$msg\033[0m" >&2
    if [ "$DRY_RUN" -eq 0 ] && [ -d "${LOG_DIR}" ]; then
        echo "$msg" >> "${LOG_FILE}"
    fi
    exit 1
}

banner() {
    local title="$1"
    local bar="================================================================================"
    echo ""
    echo "$bar"
    echo "  $title"
    echo "$bar"
    echo ""
    if [ "$DRY_RUN" -eq 0 ] && [ -d "${LOG_DIR}" ]; then
        {
            echo ""
            echo "$bar"
            echo "  $title"
            echo "$bar"
            echo ""
        } >> "${LOG_FILE}"
    fi
}

run_cmd() {
    log "+ $*"
    if [ "$DRY_RUN" -eq 0 ]; then
        "$@" 2>&1 | tee -a "${LOG_FILE}"
    fi
}

prompt_and_install_packages() {
    local phase_label="$1"
    shift
    local pkgs=("$@")

    if [ "${#pkgs[@]}" -eq 0 ]; then
        warn "No packages provided for installation."
        return 0
    fi

    local do_install=0
    if [ "$INSTALL_PACKAGES" -eq 1 ]; then
        do_install=1
    elif [ -t 0 ] && [ "$DRY_RUN" -eq 0 ]; then
        echo ""
        read -rp "Install produced ${phase_label} packages now via 'sudo pacman -U'? [Y/n]: " confirm || confirm="n"
        if [[ ! "$confirm" =~ ^[Nn]$ ]]; then
            do_install=1
        fi
    fi

    if [ "$do_install" -eq 1 ]; then
        log "Preparing pacman transaction for ${phase_label} packages:"
        for p in "${pkgs[@]}"; do
            log "  -> $p"
        done

        if [ "$DRY_RUN" -eq 1 ]; then
            log "+ sudo pacman -U ${pkgs[*]}"
        else
            echo ""
            log "Executing: sudo pacman -U ${pkgs[*]}"
            if ! sudo pacman -U "${pkgs[@]}"; then
                warn "Pacman installation was cancelled or encountered an error."
                return 0
            fi
            log "${phase_label} packages installed successfully."

            if [ "$phase_label" = "Phase 3" ]; then
                local profile_pkgs=()
                for p in linux-genarch-profile linux-genarch-profile-headers linux-genarch-profile-dbg; do
                    if pacman -Qq "$p" >/dev/null 2>&1; then
                        profile_pkgs+=("$p")
                    fi
                done
                if [ "${#profile_pkgs[@]}" -gt 0 ] && [ -t 0 ]; then
                    echo ""
                    read -rp "Remove obsolete profiling kernel packages (${profile_pkgs[*]}) now? [Y/n]: " rm_confirm || rm_confirm="n"
                    if [[ ! "$rm_confirm" =~ ^[Nn]$ ]]; then
                        log "Removing temporary profiling packages: ${profile_pkgs[*]}"
                        sudo pacman -R "${profile_pkgs[@]}" || warn "Failed to remove some profiling packages."
                    fi
                fi
            fi

            if [ -t 0 ]; then
                echo ""
                read -rp "Reboot system now? [y/N]: " reboot_confirm || reboot_confirm="n"
                if [[ "$reboot_confirm" =~ ^[Yy]$ ]]; then
                    log "Rebooting system..."
                    sudo reboot
                fi
            fi
        fi
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# Usage & CLI Parsing
# ─────────────────────────────────────────────────────────────────────────────

usage() {
    cat <<EOF
Usage: $0 --phase <1|2|3> [options]

Discrete Bare-Metal Profile-Guided Optimization (AutoFDO + Propeller) Helper.
Hands kernel installation and rebooting to the user to capture genuine hardware PMU profiles.

REQUIRED:
  -p, --phase N           Execute ONLY phase N (1, 2, or 3).
                          Sequential multi-phase execution across reboots is handled by the user.

PHASES:
  Phase 1: Compile baseline AutoFDO profiling kernel (produces linux-genarch-profile packages)
  Phase 2: Collect live bare-metal host PMU branch trace -> generate afdo.prof
           AND immediately compile Propeller instrumentation kernel (produces linux-genarch-profile packages)
  Phase 3: Collect live bare-metal host PMU branch trace -> generate propeller profiles
           AND immediately compile final production kernel (produces linux-genarch packages; Full LTO default)

OPTIONS:
  -i, --install           Directly invoke pacman transaction (-U) after build (user still confirms [Y/n])
  -d, --duration SECS     Duration for live PMU recording in Phase 2 & 3 (default: ${DEFAULT_DURATION}s)
  -w, --workload SCRIPT   Workload script to execute during PMU recording (default: realworld-workload.sh)
  -j, --jobs N            Parallel make jobs for compilation (default: ${JOBS})
  -n, --dry-run           Print planned actions without running builds or perf commands
      --builddir PATH     makepkg BUILDDIR override (default: from makepkg.conf)
  -h, --help              Show this help message

ENVIRONMENT OVERRIDES HONORED:
  BUILDDIR                makepkg build directory (overrides makepkg.conf)
  MAKEFLAGS               Custom make flags, e.g. "-j4" (overrides -j${JOBS})
  PGO_INSTALL             Automatically trigger pacman installation (0 | 1; default: 0)
  _use_llvm_lto           Phase 3 final kernel LTO mode (thin | full; default: full)
  _build_debug            Phase 3 debug package generation (yes | no; default: no)
  _build_zfs              Out-of-tree ZFS module build override (yes | no)
  _build_nvidia_open      Out-of-tree NVIDIA module build override (yes | no)
  _build_r8125            Out-of-tree Realtek module build override (yes | no)
  PROFILING_CC_FLAGS      Phase 1 & Phase 2 profiling compiler flags override
  PGO_JOBS                Default parallel make jobs (default: nproc)
  PGO_DURATION            PMU recording duration in seconds (default: ${DEFAULT_DURATION})

WORKFLOW GUIDE:
  1. Build profiling kernel   : $0 --phase 1
     -> Install packages      : sudo pacman -U linux-genarch-profile-[0-9]*.pkg.tar.zst \\
                                             linux-genarch-profile-headers-*.pkg.tar.zst \\
                                             linux-genarch-profile-dbg-*.pkg.tar.zst
     -> Reboot into profile   : sudo reboot
  2. Collect AutoFDO & build  : $0 --phase 2
     -> (Generates afdo.prof and immediately builds Propeller instrumentation kernel)
     -> Install packages      : sudo pacman -U linux-genarch-profile-[0-9]*.pkg.tar.zst \\
                                             linux-genarch-profile-headers-*.pkg.tar.zst \\
                                             linux-genarch-profile-dbg-*.pkg.tar.zst
     -> Reboot into profile   : sudo reboot
  3. Collect Propeller & build: $0 --phase 3
     -> (Generates propeller profiles and immediately builds final production kernel)
     -> Install production    : sudo pacman -U linux-genarch-[0-9]*.pkg.tar.zst linux-genarch-headers-[0-9]*.pkg.tar.zst
     -> Remove profile kernel : sudo pacman -R linux-genarch-profile linux-genarch-profile-headers linux-genarch-profile-dbg
     -> Reboot into final     : sudo reboot
EOF
}

parse_args() {
    if [ "$#" -eq 0 ]; then
        usage
        exit 1
    fi

    while [ "$#" -gt 0 ]; do
        case "$1" in
            -p|--phase)
                TARGET_PHASE="${2:-}"
                shift 2 || die "Missing argument for --phase"
                ;;
            -i|--install)
                INSTALL_PACKAGES=1
                shift
                ;;
            -d|--duration)
                DURATION="${2:-}"
                shift 2 || die "Missing argument for --duration"
                ;;
            -w|--workload)
                WORKLOAD_SCRIPT="${2:-}"
                shift 2 || die "Missing argument for --workload"
                ;;
            -j|--jobs)
                JOBS="${2:-}"
                CLI_JOBS_SPECIFIED=1
                shift 2 || die "Missing argument for --jobs"
                ;;
            --builddir)
                PGO_BUILDDIR="${2:-}"
                shift 2 || die "Missing argument for --builddir"
                ;;
            -n|--dry-run)
                DRY_RUN=1
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                die "Unknown argument: $1 (run $0 --help for usage)"
                ;;
        esac
    done

    case "${TARGET_PHASE}" in
        1|2|3) ;;
        *)
            die "Invalid phase: '${TARGET_PHASE}'. You must specify --phase <1|2|3>."
            ;;
    esac

    if ! [[ "${DURATION}" =~ ^[1-9][0-9]*$ ]]; then
        die "Invalid duration: '${DURATION}'. Must be a positive integer."
    fi
    if ! [[ "${JOBS}" =~ ^[1-9][0-9]*$ ]]; then
        die "Invalid jobs count: '${JOBS}'. Must be a positive integer."
    fi
    case "${INSTALL_PACKAGES}" in
        0|1) ;;
        *) die "Invalid PGO_INSTALL: '${INSTALL_PACKAGES}'. Accepted: 0, 1." ;;
    esac
    if [ -n "${WORKLOAD_SCRIPT}" ] && [ ! -f "${WORKLOAD_SCRIPT}" ]; then
        die "Specified workload script not found: ${WORKLOAD_SCRIPT}"
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# Environment & Host Preflight Checks
# ─────────────────────────────────────────────────────────────────────────────

preflight_tools() {
    local required_tools=(makepkg clang lld readelf b2sum awk stat)
    if [ "$TARGET_PHASE" -ne 1 ]; then
        required_tools+=(perf sudo)
    fi
    if [ "$TARGET_PHASE" -eq 2 ]; then
        required_tools+=(llvm-profgen llvm-profdata)
    elif [ "$TARGET_PHASE" -eq 3 ]; then
        required_tools+=(create_llvm_prof llvm-profdata)
    fi

    for tool in "${required_tools[@]}"; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            die "Required tool '$tool' not found in PATH."
        fi
    done

    # Check passwordless sudo access when live perf/sysctl will run
    if [ "$DRY_RUN" -eq 0 ] && [ "$TARGET_PHASE" -ne 1 ]; then
        if ! sudo -n true 2>/dev/null; then
            die "Passwordless sudo required for perf recording and sysctl adjustments."
        fi
    fi
}

relax_perf_sysctls() {
    log "Ensuring perf restrictions are relaxed (kernel.kptr_restrict=0, kernel.perf_event_paranoid=-1)..."
    if [ "$DRY_RUN" -eq 0 ]; then
        sudo -n sysctl -w kernel.kptr_restrict=0 >/dev/null 2>&1 || warn "Could not set kernel.kptr_restrict=0"
        sudo -n sysctl -w kernel.perf_event_paranoid=-1 >/dev/null 2>&1 || warn "Could not set kernel.perf_event_paranoid=-1"
    fi
}

# Find matching vmlinux by BuildID for the running kernel
find_matching_vmlinux() {
    local running_buildid
    running_buildid=$(PAGER=cat sudo -n perf buildid-list -k 2>/dev/null | tr -d ' ' | head -1 || true)
    if [ -z "$running_buildid" ]; then
        die "Cannot determine running kernel BuildID via 'perf buildid-list -k'."
    fi

    log "Running kernel BuildID: ${running_buildid}" >&2

    local cands=(
        "/usr/src/debug/linux-genarch-profile/vmlinux"
        "/usr/src/debug/linux-genarch/vmlinux"
        "/usr/lib/debug/boot/vmlinux-$(uname -r)"
        "${SCRIPT_DIR}/src/linux-genarch/vmlinux"
    )

    local matched=""
    for cand in "${cands[@]}"; do
        if [ -f "$cand" ]; then
            local cand_buildid
            cand_buildid=$(readelf -n "$cand" 2>/dev/null | awk '/Build ID:/ {print $NF; exit}' || true)
            if [ "$cand_buildid" = "$running_buildid" ]; then
                matched="$cand"
                break
            fi
        fi
    done

    if [ -z "$matched" ]; then
        die "No vmlinux found matching running kernel BuildID (${running_buildid})!
  Please ensure the profiling kernel package (linux-genarch-profile-dbg) is installed and active."
    fi

    # Verify DWARF debug info presence
    if ! readelf -SW "$matched" 2>/dev/null | grep -F '.debug_info' >/dev/null; then
        warn "Matching vmlinux ($matched) lacks .debug_info section. Profile line attribution may degrade."
    fi

    echo "$matched"
}

# Validate AutoFDO profile structure and cross-check hot functions against perf capture
validate_autofdo_profile() {
    local profile_file="$1"
    local vmlinux="${2:-}"
    local perf_data="${3:-}"

    log "Validating AutoFDO profile with llvm-profdata..."
    local prof_out
    if ! prof_out=$(LC_ALL=C llvm-profdata show --sample --topn=50 "${profile_file}" 2>/dev/null); then
        die "ANTI-DUMB CHECK FAILED: llvm-profdata could not parse AutoFDO profile '${profile_file}'."
    fi

    local summary_tail
    summary_tail=$(printf '%s\n' "${prof_out}" | grep -E 'functions with profile|profile counts|Total sample \(%\)|^\s*[0-9]+\s+\([0-9.]+%\)' | head -n 13 || true)
    log "${summary_tail}"

    local stats
    stats=$(printf '%s\n' "${prof_out}" | awk '
        /functions with profile/ { hot_funcs = $1 + 0; total_funcs = $4 + 0 }
        /profile counts/         { hot_counts = $1 + 0; total_counts = $4 + 0 }
        END { printf "%d %d %d %d\n", hot_funcs + 0, total_funcs + 0, hot_counts + 0, total_counts + 0 }
    ')
    local hot_funcs total_funcs hot_counts total_counts
    read -r hot_funcs total_funcs hot_counts total_counts <<< "${stats}"

    if [ "${total_funcs}" -lt 50 ] || [ "${hot_funcs}" -eq 0 ] || [ "${total_counts}" -eq 0 ]; then
        die "PROFILE QUALITY GUARD FAILED: AutoFDO profile '${profile_file}' is empty or degenerate!
  Functions: ${hot_funcs} hot / ${total_funcs} total, Counts: ${hot_counts} hot / ${total_counts} total.
  Refusing to accept broken profile."
    fi

    if [ -n "${perf_data}" ] && [ -f "${perf_data}" ] && [ -n "${vmlinux}" ] && [ -f "${vmlinux}" ]; then
        local perf_top_syms
        perf_top_syms=$(LC_ALL=C perf report --vmlinux="${vmlinux}" --stdio --no-branch-stack \
            --sort=dso,symbol -n --percent-limit=0.1 -i "${perf_data}" 2>/dev/null | awk '
            /\[kernel\.kallsyms\]/ {
                for (i = 1; i < NF; i++) {
                    if ($i == "[kernel.kallsyms]" && ($(i+1) == "[k]" || $(i+1) == "[.]") && (i+2) <= NF) {
                        sym = $(i+2)
                        if (sym !~ /^0x/ && !(sym in seen)) {
                            seen[sym] = 1
                            print sym
                            count++
                            if (count >= 15) exit
                        }
                        break
                    }
                }
            }
        ' || true)

        local prof_top_syms
        prof_top_syms=$(printf '%s\n' "${prof_out}" | awk '
            /^[[:space:]]*[0-9]+[[:space:]]+\([0-9.]+%\)[[:space:]]+[0-9]+[[:space:]]+[0-9]+[[:space:]]+/ {
                print $5
            }
        ' || true)

        local perf_count=0 overlap_count=0
        local matched_syms=() perf_list=()
        while IFS= read -r sym; do
            [ -z "${sym}" ] && continue
            perf_count=$((perf_count + 1))
            perf_list+=("${sym}")
            if printf '%s\n' "${prof_top_syms}" | grep -Fxq "${sym}"; then
                overlap_count=$((overlap_count + 1))
                matched_syms+=("${sym}")
            fi
        done <<< "${perf_top_syms}"

        log "AutoFDO attribution check: ${overlap_count}/${perf_count} top perf kernel functions appear in top-50 profile functions."
        if [ "${perf_count}" -ge 5 ] && [ "${overlap_count}" -lt 3 ]; then
            die "PROFILE QUALITY GUARD FAILED: Suspected address/offset misattribution in AutoFDO profile!
  Only ${overlap_count}/${perf_count} top perf kernel functions matched the top-50 AutoFDO profile functions.
  Top perf symbols   : ${perf_list[*]}
  Matched in profile : ${matched_syms[*]:-<none>}
  Refusing to save corrupted profile."
        fi
    fi
}

resolve_flags() {
    # Extract defaults from PKGBUILD in an isolated subshell so conditional
    # source[] / b2sums guards (e.g. from injected _build_zfs) do not break metadata reading
    local cc_default
    cc_default=$(env -i PATH="$PATH" HOME="$HOME" bash -c '
        source "$1/PKGBUILD" 2>/dev/null || true
        printf "%s\n" "${_kernel_cc_flags}"
    ' _ "${SCRIPT_DIR}")
    KERNEL_CC_FLAGS="${_kernel_cc_flags:-${cc_default}}"

    # Clean profiling flags for Phase 1 & Phase 2 instrumentation build:
    # If not overridden in the environment, strip cosmetic / aggressive structural transforms
    # that distort branch sampling and basic block topology before profile capture
    if [ -z "${PROFILING_CC_FLAGS:-}" ]; then
        PROFILING_CC_FLAGS=$(echo "${KERNEL_CC_FLAGS}" | sed -E 's/-funroll-loops//g; s/-falign-functions=[0-9]+//g; s/-falign-loops=[0-9]+//g; s/-ffp-contract=[a-z]+//g' | tr -s ' ' | sed 's/^ //;s/ $//')
    fi

    # Resolve makepkg BUILDDIR (priority: CLI --builddir > env PGO_BUILDDIR > env BUILDDIR > makepkg.conf)
    local makepkg_builddir="${PGO_BUILDDIR:-${BUILDDIR:-}}"
    if [ -z "$makepkg_builddir" ] && [ -f "$HOME/.makepkg.conf" ]; then
        makepkg_builddir=$(bash -c 'source "$HOME/.makepkg.conf" 2>/dev/null; echo "${BUILDDIR:-}"')
    fi
    if [ -z "$makepkg_builddir" ] && [ -f "/etc/makepkg.conf" ]; then
        makepkg_builddir=$(bash -c 'source /etc/makepkg.conf 2>/dev/null; echo "${BUILDDIR:-}"')
    fi

    BUILDDIR_ENV=()
    if [ -n "$makepkg_builddir" ]; then
        [ "$DRY_RUN" -eq 0 ] && mkdir -p "${makepkg_builddir}"
        BUILDDIR_ENV+=("BUILDDIR=${makepkg_builddir}")
    fi

    # Resolve MAKEFLAGS (priority: CLI -j > env MAKEFLAGS > env PGO_JOBS > nproc)
    MAKEFLAGS_ENV=()
    if [ "$CLI_JOBS_SPECIFIED" -eq 1 ]; then
        MAKEFLAGS_ENV+=("MAKEFLAGS=-j${JOBS}")
    elif [ -n "${MAKEFLAGS:-}" ]; then
        MAKEFLAGS_ENV+=("MAKEFLAGS=${MAKEFLAGS}")
    else
        MAKEFLAGS_ENV+=("MAKEFLAGS=-j${JOBS}")
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# Phase 1: Compile Baseline AutoFDO Profiling Kernel
# ─────────────────────────────────────────────────────────────────────────────

run_phase1() {
    banner "Phase 1: Compile AutoFDO Profiling Kernel (linux-genarch-profile)"
    log "Goal: Build side-by-side profiling kernel with ThinLTO and clean profiling flags (no unrolling/alignments)."

    local phase1_env=(
        "${BUILDDIR_ENV[@]}"
        "${MAKEFLAGS_ENV[@]}"
        "_profile_build=yes"
        "_use_llvm_lto=thin"
        "_build_debug=yes"
        "_autofdo=yes"
        "_autofdo_profile_name="
        "_propeller=no"
        "_propeller_profiles=no"
        "_kernel_cc_flags=${PROFILING_CC_FLAGS}"
    )

    log "Clean profiling flags: ${PROFILING_CC_FLAGS}"
    log "Compiling packages via makepkg (${MAKEFLAGS_ENV[*]:-jobs: ${JOBS}})..."
    run_cmd env "${phase1_env[@]}" makepkg -C -f --nodeps --noconfirm --dir "${SCRIPT_DIR}"

    local produced_pkgs=()
    while IFS= read -r p; do
        [ -n "$p" ] && produced_pkgs+=("$p")
    done < <(env "${phase1_env[@]}" makepkg --packagelist --dir "${SCRIPT_DIR}")

    if [ "$DRY_RUN" -eq 0 ]; then
        log "Verifying produced Phase 1 profiling packages:"
        for p in "${produced_pkgs[@]}"; do
            if [ ! -f "$p" ]; then
                die "Phase 1 package missing: $p"
            fi
            log "  -> $p ($(stat -c%s "$p") bytes)"
        done
    fi

    prompt_and_install_packages "Phase 1" "${produced_pkgs[@]}"

    banner "Phase 1 Complete: AutoFDO Profiling Kernel Ready"
    cat <<EOF
NEXT STEPS FOR USER:
  1. Install the profiling packages:
     sudo pacman -U ${produced_pkgs[*]:-${SCRIPT_DIR}/linux-genarch-profile-[0-9]*.pkg.tar.zst ${SCRIPT_DIR}/linux-genarch-profile-headers-*.pkg.tar.zst ${SCRIPT_DIR}/linux-genarch-profile-dbg-*.pkg.tar.zst}

  2. Reboot into the profiling kernel:
     sudo reboot

  3. After reboot, confirm you are booted into linux-genarch-profile:
     uname -r   (must contain: -genarch-profile)

  4. Run Phase 2 to collect genuine AutoFDO branch data and immediately build Propeller kernel:
     $0 --phase 2
EOF
}

# ─────────────────────────────────────────────────────────────────────────────
# Phase 2: Live Host PMU AutoFDO Profile Collection & Propeller Kernel Build
# ─────────────────────────────────────────────────────────────────────────────

run_phase2() {
    banner "Phase 2: Live Host PMU AutoFDO Profile Collection & Propeller Kernel Build"

    # Anti-dumb check 1: Running kernel check
    local current_kernel
    current_kernel="$(uname -r)"
    log "Active running kernel: ${current_kernel}"
    if [[ "${current_kernel}" != *"profile"* ]] && [ "$DRY_RUN" -eq 0 ]; then
        warn "Running kernel '${current_kernel}' does NOT appear to be the Phase 1 profiling kernel ('*-profile')!"
        read -rp "Are you SURE you want to profile the currently running kernel? [y/N]: " confirm || confirm="n"
        if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
            die "Aborted by user. Please reboot into linux-genarch-profile before running Phase 2."
        fi
    fi

    # Anti-dumb check 2: Matching vmlinux check
    local vmlinux=""
    if [ "$DRY_RUN" -eq 0 ]; then
        vmlinux="$(find_matching_vmlinux)"
        log "Validated matching vmlinux: ${vmlinux}"
    else
        vmlinux="/usr/src/debug/linux-genarch-profile/vmlinux"
    fi

    relax_perf_sysctls

    local perf_data="${SCRIPT_DIR}/perf-autofdo.data"
    [ "$DRY_RUN" -eq 0 ] && rm -f "${perf_data}"

    log "Recording live host PMU branch trace (${DURATION}s, event: ${PERF_EVENT}, branch: ${PERF_BRANCH})..."
    log ">> Tip: Use your system normally (launch apps, browser, editor) to train your real workload!"

    local record_target=()
    local workload="${WORKLOAD_SCRIPT:-}"
    if [ -z "$workload" ] && [ -f "${PGO_DIR}/realworld-workload.sh" ]; then
        workload="${PGO_DIR}/realworld-workload.sh"
    fi

    if [ -n "$workload" ] && [ -f "$workload" ]; then
        log "Running workload: ${workload} (--duration ${DURATION}s)"
        record_target=(bash "${workload}" --duration "${DURATION}")
    else
        log "No workload script found, falling back to sleep ${DURATION}s"
        record_target=(sleep "${DURATION}")
    fi

    local run_user="${USER:-$(id -un)}"
    local workload_env=(env "PATH=${PATH}" "HOME=${HOME}")
    [ -n "${WAYLAND_DISPLAY:-}" ] && workload_env+=("WAYLAND_DISPLAY=${WAYLAND_DISPLAY}")
    [ -n "${XDG_RUNTIME_DIR:-}" ] && workload_env+=("XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR}")

    run_cmd sudo -n perf record -a \
        -e "${PERF_EVENT}" \
        -j "${PERF_BRANCH}" \
        -c "${PERF_PERIOD}" \
        -o "${perf_data}" \
        -- sudo -n -u "${run_user}" "${workload_env[@]}" "${record_target[@]}"

    if [ "$DRY_RUN" -eq 0 ]; then
        sudo -n chmod 0644 "${perf_data}"
        local capture_bytes
        capture_bytes=$(stat -c%s "${perf_data}" 2>/dev/null || echo 0)
        log "Captured perf trace size: $(( capture_bytes / 1048576 )) MB"
        if [ "$capture_bytes" -lt 100000 ]; then
            die "Perf capture file is suspiciously small (${capture_bytes} bytes). Did PMU sampling fail?"
        fi
    fi

    log "Converting PMU branch trace to AutoFDO profile (afdo.prof) via llvm-profgen..."
    local temp_profile="${AUTOFDO_PROFILE}.new"
    TEMP_FILES+=("${temp_profile}")
    [ "$DRY_RUN" -eq 0 ] && rm -f "${temp_profile}"

    local convert_ok=0
    if [ "$DRY_RUN" -eq 1 ]; then
        log "+ llvm-profgen --kernel --binary=${vmlinux} --perfdata=${perf_data} --format=extbinary --output=${temp_profile}"
        convert_ok=1
    else
        # Use llvm-profgen --kernel: autofdo's create_llvm_prof does not recognize
        # perf's inline MMAP2 "[kernel.kallsyms]_text" build-ID mapping and shifts
        # vmlinux addresses by -0x200000 (the first PT_LOAD file offset).
        if llvm-profgen --kernel --binary="${vmlinux}" --perfdata="${perf_data}" --format=extbinary --output="${temp_profile}" 2>&1 | tee -a "${LOG_FILE}"; then
            convert_ok=1
        else
            warn "llvm-profgen --perfdata failed; trying perf script fallback..."
            local perf_script="${SCRIPT_DIR}/perf-script.txt"
            TEMP_FILES+=("${perf_script}")
            if perf script -f --show-mmap-events -F ip,brstack -i "${perf_data}" > "${perf_script}" 2>/dev/null; then
                if llvm-profgen --kernel --binary="${vmlinux}" --perfscript="${perf_script}" --format=extbinary --output="${temp_profile}" 2>&1 | tee -a "${LOG_FILE}"; then
                    convert_ok=1
                fi
                rm -f "${perf_script}"
            fi
        fi
    fi

    if [ "$DRY_RUN" -eq 0 ]; then
        if [ "$convert_ok" -ne 1 ] || [ ! -s "${temp_profile}" ]; then
            die "Phase 2 failed: AutoFDO profile could not be generated."
        fi

        validate_autofdo_profile "${temp_profile}" "${vmlinux}" "${perf_data}"

        mv -f "${temp_profile}" "${AUTOFDO_PROFILE}"
        log "AutoFDO profile saved to ${AUTOFDO_PROFILE} ($(stat -c%s "${AUTOFDO_PROFILE}") bytes)."
    fi

    # ─────────────────────────────────────────────────────────────────────────
    # Step 2B: Immediately compile Propeller Instrumentation Kernel
    # ─────────────────────────────────────────────────────────────────────────
    banner "Phase 2 (Continued): Compiling Propeller Instrumentation Kernel (linux-genarch-profile)"

    if [ "$DRY_RUN" -eq 0 ] && [ ! -s "${AUTOFDO_PROFILE}" ]; then
        die "ANTI-DUMB GUARD: AutoFDO profile missing at ${AUTOFDO_PROFILE}!
  Cannot proceed to compile Propeller instrumentation kernel without afdo.prof."
    fi

    local phase2_build_env=(
        "${BUILDDIR_ENV[@]}"
        "${MAKEFLAGS_ENV[@]}"
        "_profile_build=yes"
        "_use_llvm_lto=thin"
        "_build_debug=yes"
        "_autofdo=yes"
        "_autofdo_profile_name=$(basename "${AUTOFDO_PROFILE}")"
        "_propeller=yes"
        "_propeller_profiles=no"
        "_kernel_cc_flags=${PROFILING_CC_FLAGS}"
    )

    log "Consuming AutoFDO profile: $(basename "${AUTOFDO_PROFILE}")"
    log "Compiling Propeller instrumentation packages via makepkg (${MAKEFLAGS_ENV[*]:-jobs: ${JOBS}})..."
    run_cmd env "${phase2_build_env[@]}" makepkg -C -f --nodeps --noconfirm --dir "${SCRIPT_DIR}"

    local produced_pkgs=()
    local pkglist_env=("${phase2_build_env[@]}")
    [ "$DRY_RUN" -eq 1 ] && pkglist_env+=("_autofdo_profile_name=")
    while IFS= read -r p; do
        [ -n "$p" ] && produced_pkgs+=("$p")
    done < <(env "${pkglist_env[@]}" makepkg --packagelist --dir "${SCRIPT_DIR}")

    if [ "$DRY_RUN" -eq 0 ]; then
        log "Verifying produced Propeller instrumentation packages:"
        for p in "${produced_pkgs[@]}"; do
            if [ ! -f "$p" ]; then
                die "Phase 2 package missing: $p"
            fi
            log "  -> $p ($(stat -c%s "$p") bytes)"
        done
    fi

    prompt_and_install_packages "Phase 2" "${produced_pkgs[@]}"

    banner "Phase 2 Complete: AutoFDO Profile Ready & Propeller Instrumentation Kernel Built"
    cat <<EOF
NEXT STEPS FOR USER:
  1. Install the newly built Propeller instrumentation packages:
     sudo pacman -U ${produced_pkgs[*]:-${SCRIPT_DIR}/linux-genarch-profile-[0-9]*.pkg.tar.zst ${SCRIPT_DIR}/linux-genarch-profile-headers-*.pkg.tar.zst ${SCRIPT_DIR}/linux-genarch-profile-dbg-*.pkg.tar.zst}

  2. Reboot into the updated kernel:
     sudo reboot

  3. After reboot, confirm you are booted into the Propeller instrumentation kernel:
     uname -r   (must contain: -genarch-profile)

  4. Run Phase 3 to collect Propeller branch data and produce final production kernel:
     $0 --phase 3
EOF
}

# ─────────────────────────────────────────────────────────────────────────────
# Phase 3: Live Host PMU Propeller Profile Collection & Final Production Build
# ─────────────────────────────────────────────────────────────────────────────

run_phase3() {
    banner "Phase 3: Live Host PMU Propeller Profile Collection & Final Production Build"

    # Anti-dumb check 0: AutoFDO profile existence and structural sanity
    if [ "$DRY_RUN" -eq 0 ]; then
        if [ ! -s "${AUTOFDO_PROFILE}" ]; then
            die "ANTI-DUMB GUARD: AutoFDO profile missing at ${AUTOFDO_PROFILE}!
  You cannot run Phase 3 without an AutoFDO profile. Please run Phase 1 & 2 first."
        fi
        validate_autofdo_profile "${AUTOFDO_PROFILE}"
    fi

    # Anti-dumb check 1: Running kernel check
    local current_kernel
    current_kernel="$(uname -r)"
    log "Active running kernel: ${current_kernel}"
    if [[ "${current_kernel}" != *"profile"* ]] && [ "$DRY_RUN" -eq 0 ]; then
        warn "Running kernel '${current_kernel}' does not match expected profile kernel ('*-profile')!"
        read -rp "Are you SURE you want to proceed with Phase 3 on this kernel? [y/N]: " confirm || confirm="n"
        if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
            die "Aborted by user. Please reboot into the Phase 2 linux-genarch-profile kernel."
        fi
    fi

    # Anti-dumb check 2: Matching vmlinux check & .llvm_bb_addr_map verification
    local vmlinux=""
    if [ "$DRY_RUN" -eq 0 ]; then
        vmlinux="$(find_matching_vmlinux)"
        log "Validated matching vmlinux: ${vmlinux}"

        # Verify .llvm_bb_addr_map section presence
        log "Verifying .llvm_bb_addr_map presence in ${vmlinux}..."
        if ! readelf -SW "${vmlinux}" 2>/dev/null | grep -F '.llvm_bb_addr_map' >/dev/null; then
            die "ANTI-DUMB GUARD: ${vmlinux} lacks the .llvm_bb_addr_map section!
  This indicates you are NOT running the Propeller instrumentation kernel from Phase 2.
  Please install Phase 2 packages and reboot before running Phase 3."
        fi
        log "Verification confirmed: .llvm_bb_addr_map section is present."
    else
        vmlinux="/usr/src/debug/linux-genarch-profile/vmlinux"
    fi

    relax_perf_sysctls

    local perf_data="${SCRIPT_DIR}/perf-propeller.data"
    [ "$DRY_RUN" -eq 0 ] && rm -f "${perf_data}"

    log "Recording live host PMU branch trace (${DURATION}s, event: ${PERF_EVENT}, branch: ${PERF_BRANCH})..."
    log ">> Tip: Use your system normally (launch apps, browser, editor) to train your real workload!"

    local record_target=()
    local workload="${WORKLOAD_SCRIPT:-}"
    if [ -z "$workload" ] && [ -f "${PGO_DIR}/realworld-workload.sh" ]; then
        workload="${PGO_DIR}/realworld-workload.sh"
    fi

    if [ -n "$workload" ] && [ -f "$workload" ]; then
        log "Running workload: ${workload} (--duration ${DURATION}s)"
        record_target=(bash "${workload}" --duration "${DURATION}")
    else
        log "No workload script found, falling back to sleep ${DURATION}s"
        record_target=(sleep "${DURATION}")
    fi

    local run_user="${USER:-$(id -un)}"
    local workload_env=(env "PATH=${PATH}" "HOME=${HOME}")
    [ -n "${WAYLAND_DISPLAY:-}" ] && workload_env+=("WAYLAND_DISPLAY=${WAYLAND_DISPLAY}")
    [ -n "${XDG_RUNTIME_DIR:-}" ] && workload_env+=("XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR}")

    run_cmd sudo -n perf record -a \
        -e "${PERF_EVENT}" \
        -j "${PERF_BRANCH}" \
        -c "${PERF_PERIOD}" \
        -o "${perf_data}" \
        -- sudo -n -u "${run_user}" "${workload_env[@]}" "${record_target[@]}"

    if [ "$DRY_RUN" -eq 0 ]; then
        sudo -n chmod 0644 "${perf_data}"
        local capture_bytes
        capture_bytes=$(stat -c%s "${perf_data}" 2>/dev/null || echo 0)
        log "Captured perf trace size: $(( capture_bytes / 1048576 )) MB"
        if [ "$capture_bytes" -lt 100000 ]; then
            die "Perf capture file is suspiciously small (${capture_bytes} bytes). Did PMU sampling fail?"
        fi
    fi

    log "Converting PMU trace to Propeller profiles via create_llvm_prof..."
    local temp_cc="${PROPELLER_CC}.new"
    local temp_ld="${PROPELLER_LD}.new"
    TEMP_FILES+=("${temp_cc}" "${temp_ld}")
    [ "$DRY_RUN" -eq 0 ] && rm -f "${temp_cc}" "${temp_ld}"

    local conv_rc=0
    if [ "$DRY_RUN" -eq 1 ]; then
        log "+ create_llvm_prof --binary=${vmlinux} --profile=${perf_data} --format=propeller --propeller_output_module_name --out=${temp_cc} --propeller_symorder=${temp_ld}"
    else
        create_llvm_prof \
            --binary="${vmlinux}" \
            --profile="${perf_data}" \
            --format=propeller \
            --propeller_output_module_name \
            --out="${temp_cc}" \
            --propeller_symorder="${temp_ld}" 2>&1 | tee -a "${LOG_FILE}" || conv_rc=$?
    fi

    if [ "$DRY_RUN" -eq 0 ]; then
        if [ "$conv_rc" -ne 0 ] || [ ! -s "${temp_cc}" ] || [ ! -s "${temp_ld}" ]; then
            die "Phase 3 conversion failed: create_llvm_prof did not produce valid Propeller profiles."
        fi

        local cc_lines ld_lines
        cc_lines=$(wc -l < "${temp_cc}")
        ld_lines=$(wc -l < "${temp_ld}")

        if [ "$cc_lines" -lt 50 ] || [ "$ld_lines" -lt 50 ]; then
            die "ANTI-DUMB CHECK FAILED: Converted Propeller profiles are too small (CC: ${cc_lines} lines, LD: ${ld_lines} lines)!
  Refusing to save deficient profiles."
        fi

        mv -f "${temp_cc}" "${PROPELLER_CC}"
        mv -f "${temp_ld}" "${PROPELLER_LD}"
        log "Propeller profiles saved:"
        log "  -> ${PROPELLER_CC} (${cc_lines} basic-block directives)"
        log "  -> ${PROPELLER_LD} (${ld_lines} symbol ordering lines)"
    fi

    # ─────────────────────────────────────────────────────────────────────────
    # Step 3B: Immediately compile Final Optimized Production Kernel
    # ─────────────────────────────────────────────────────────────────────────
    banner "Phase 3 (Continued): Compiling Final Optimized Production Kernel (linux-genarch)"

    # Anti-dumb guard: Check all required profiles
    if [ "$DRY_RUN" -eq 0 ]; then
        log "Checking profile prerequisites..."
        if [ ! -s "${AUTOFDO_PROFILE}" ]; then
            die "ANTI-DUMB GUARD: AutoFDO profile missing (${AUTOFDO_PROFILE})!
  You cannot build final kernel without training profiles."
        fi
        if [ ! -s "${PROPELLER_CC}" ] || [ ! -s "${PROPELLER_LD}" ]; then
            die "ANTI-DUMB GUARD: Propeller profiles missing (${PROPELLER_CC} or ${PROPELLER_LD})!
  You cannot build final kernel without training profiles."
        fi

        log "Profile sanity check passed:"
        log "  AutoFDO   : ${AUTOFDO_PROFILE} ($(stat -c%s "${AUTOFDO_PROFILE}" 2>/dev/null || echo 0) bytes)"
        log "  Propeller : ${PROPELLER_CC} ($(wc -l < "${PROPELLER_CC}" 2>/dev/null || echo 0) lines)"
        log "  Ordering  : ${PROPELLER_LD} ($(wc -l < "${PROPELLER_LD}" 2>/dev/null || echo 0) lines)"
    fi

    # Phase 3 defaults to Full LTO and no debug package, honoring explicit env overrides.
    local phase3_lto="${PGO_FINAL_LTO:-${PGO_PHASE3_LTO:-${_use_llvm_lto:-full}}}"
    local phase3_debug="${_build_debug:-no}"

    local phase3_build_env=(
        "${BUILDDIR_ENV[@]}"
        "${MAKEFLAGS_ENV[@]}"
        "_profile_build=no"
        "_use_llvm_lto=${phase3_lto}"
        "_build_debug=${phase3_debug}"
        "_autofdo=yes"
        "_autofdo_profile_name=$(basename "${AUTOFDO_PROFILE}")"
        "_propeller=yes"
        "_propeller_profiles=yes"
    )

    log "Executing production build via makepkg (${MAKEFLAGS_ENV[*]:-jobs: ${JOBS}})..."
    run_cmd env "${phase3_build_env[@]}" makepkg -C -f --nodeps --noconfirm --dir "${SCRIPT_DIR}"

    local produced_pkgs=()
    local pkglist_env=("${phase3_build_env[@]}")
    [ "$DRY_RUN" -eq 1 ] && pkglist_env+=("_autofdo_profile_name=" "_propeller_profiles=no")
    while IFS= read -r p; do
        [ -n "$p" ] && produced_pkgs+=("$p")
    done < <(env "${pkglist_env[@]}" makepkg --packagelist --dir "${SCRIPT_DIR}")

    if [ "$DRY_RUN" -eq 0 ]; then
        log "Verifying produced final production packages:"
        for p in "${produced_pkgs[@]}"; do
            if [ ! -f "$p" ]; then
                die "Phase 3 final package missing: $p"
            fi
            log "  -> $p ($(stat -c%s "$p") bytes)"
        done
    fi

    prompt_and_install_packages "Phase 3" "${produced_pkgs[@]}"

    banner "Phase 3 Complete: Final Optimized Production Kernel Built!"
    cat <<EOF
NEXT STEPS FOR USER:
  1. Install your final production kernel:
     sudo pacman -U ${produced_pkgs[*]:-${SCRIPT_DIR}/linux-genarch-[0-9]*.pkg.tar.zst ${SCRIPT_DIR}/linux-genarch-headers-[0-9]*.pkg.tar.zst}

  2. Uninstall the temporary profiling kernel and debug symbols:
     sudo pacman -R linux-genarch-profile linux-genarch-profile-headers linux-genarch-profile-dbg 2>/dev/null || true

  3. Reboot into your final AutoFDO + Propeller + Full LTO optimized kernel:
     sudo reboot
EOF
}

# ─────────────────────────────────────────────────────────────────────────────
# Main Dispatcher
# ─────────────────────────────────────────────────────────────────────────────

main() {
    parse_args "$@"
    [ "$DRY_RUN" -eq 0 ] && mkdir -p "${LOG_DIR}"
    preflight_tools
    resolve_flags

    case "${TARGET_PHASE}" in
        1) run_phase1 ;;
        2) run_phase2 ;;
        3) run_phase3 ;;
        *) die "Unknown phase: ${TARGET_PHASE}" ;;
    esac
}

main "$@"
