#!/usr/bin/env bash
#
# tools/pgo/workload.sh
#
#   Representative workstation workload runner for AutoFDO & Propeller profile collection.
#   Designed to run inside virtme-ng / QEMU MicroVM guests or on bare metal.
#
#   Usage:
#     bash tools/pgo/workload.sh --loops 1 --idle 10
#     bash tools/pgo/workload.sh --quick
#     bash tools/pgo/workload.sh --self-test
#     bash tools/pgo/workload.sh --duration 300

set -u

SCRIPT=$(realpath "${BASH_SOURCE[0]}")
DIR=$(dirname "$SCRIPT")

DURATION=600
LOOPS=1
IDLE_S=15
SELF_TEST=0
INTENSITY=1
SCRATCH="${WORKLOAD_SCRATCH:-/tmp/pgo-workload-scratch}"
LOG="${WORKLOAD_LOG:-/tmp/pgo-workload.log}"

usage() {
    cat <<EOF
tools/pgo/workload.sh — real-world workload driver for AutoFDO/Propeller kernel profiling

USAGE
  bash tools/pgo/workload.sh [options]

OPTIONS
  -h, --help            Show this help
  -n, --loops N         Run exactly N complete loops of all segments (default: $LOOPS)
      --idle SECS       Idle interval between loops in seconds (default: $IDLE_S)
  -d, --duration SECS   Time-based mode: keep cycling until SECS elapse
  -s, --scratch DIR     Scratch dir for temporary files (default: $SCRATCH)
  -l, --log PATH        Workload log file (default: $LOG)
      --quick           Quick single-pass mode with reduced intensity for fast profiling
      --self-test       Run each segment once with minimal effort and exit
      --list            List available workload segment names

SEGMENTS
  graphics_mesa    glmark2, piglit, vulkaninfo (headless)
  media_encode     ffmpeg H.264 encode + decode
  source_walk      VFS & page-cache search over source trees
  cpu_sysbench     sysbench cpu/threads/memory
  compile          Kernel host-tool compilation (gcc/clang)
  git_ops          git clone/status/log/diff/gc
  storage_fio      fio sync randrw with periodic fsync
  network_fetch    HTTPS requests + loopback TCP
  image_pipeline   ImageMagick fractal rendering & filters
  archive_roundtrip tar + zstd compression and extraction
  crypto_bench     openssl sha256 + aes-256-gcm speed tests
  exec_churn       Heavy fork/exec/exit cycle churn
  sqlite_churn     SQLite WAL mode inserts, queries, VACUUM
  compress_bench   7-Zip CPU/memory compression benchmark
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        -n|--loops) LOOPS=$2; DURATION=0; shift 2 ;;
        --idle) IDLE_S=$2; shift 2 ;;
        -d|--duration) DURATION=$2; LOOPS=0; shift 2 ;;
        -s|--scratch) SCRATCH=$2; shift 2 ;;
        -l|--log) LOG=$2; shift 2 ;;
        --quick) INTENSITY=0; LOOPS=1; IDLE_S=5; DURATION=0; shift ;;
        --self-test) SELF_TEST=1; INTENSITY=0; LOOPS=1; IDLE_S=0; DURATION=0; shift ;;
        --list)
            printf '%s\n' graphics_mesa media_encode source_walk cpu_sysbench compile git_ops \
                          storage_fio network_fetch image_pipeline archive_roundtrip crypto_bench \
                          exec_churn sqlite_churn compress_bench
            exit 0
            ;;
        *) printf 'unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
done

mkdir -p "$SCRATCH" "$(dirname "$LOG")"

ts()  { date '+%Y-%m-%dT%H:%M:%S%z'; }
log() { printf '%s %s\n' "$(ts)" "$*" | tee -a "$LOG"; }

T0=$(date +%s)
elapsed() { printf '%s' "$(( $(date +%s) - T0 ))"; }
time_left() {
    if [ "$LOOPS" -gt 0 ]; then
        return 0
    fi
    [ "$(( $(date +%s) - T0 ))" -lt "$DURATION" ]
}

declare -A SEG_RC
declare -A SEG_RUNS

record_seg() {
    local name="$1" rc="$2"
    SEG_RUNS[$name]=$(( ${SEG_RUNS[$name]:-0} + 1 ))
    if [ "${SEG_RC[$name]:-0}" -lt "$rc" ]; then SEG_RC[$name]=$rc; fi
}

source_tree() {
    local cand
    for cand in "/lib/modules/$(uname -r)/build" /usr/src/linux*; do
        if [ -f "$cand/Makefile" ]; then readlink -f "$cand"; return 0; fi
    done
    return 1
}

seg_graphics_mesa() {
    local rc=0 note="" t=30 pt=40
    [ "$INTENSITY" -eq 0 ] && { t=5; pt=10; }
    if command -v glmark2-es2 >/dev/null 2>&1; then
        timeout "$t" glmark2-es2 --off-screen >/dev/null 2>&1 || true
        note="glmark2-es2 "
    fi
    if command -v glmark2 >/dev/null 2>&1; then
        timeout "$t" glmark2 --off-screen >/dev/null 2>&1 || true
        note="${note}glmark2 "
    fi
    if command -v piglit >/dev/null 2>&1; then
        rm -rf "$SCRATCH/piglit-out"
        PIGLIT_PLATFORM=surfaceless timeout "$pt" piglit run quick "$SCRATCH/piglit-out" >/dev/null 2>&1 || true
        note="${note}piglit "
    fi
    if command -v vulkaninfo >/dev/null 2>&1; then
        timeout 10 vulkaninfo --summary >/dev/null 2>&1 || true
        note="${note}vulkaninfo "
    fi
    [ -z "$note" ] && note="skipped: no mesa/vulkan test tools"
    log "seg=graphics_mesa note=\"$note\""
    return "$rc"
}

seg_media_encode() {
    local rc=0 note="" mp4="$SCRATCH/media-encode.mp4" t=6
    [ "$INTENSITY" -eq 0 ] && t=2
    if command -v ffmpeg >/dev/null 2>&1; then
        timeout 60 ffmpeg -nostdin -hide_banner -loglevel error -y \
            -f lavfi -i testsrc2=size=1280x720:rate=30 -t "$t" \
            -c:v libx264 -preset fast -threads 4 "$mp4" >/dev/null 2>&1 || rc=$?
        if [ -f "$mp4" ]; then
            timeout 30 ffmpeg -nostdin -hide_banner -loglevel error -i "$mp4" -f null - >/dev/null 2>&1 || true
            rm -f "$mp4"
        fi
        note="x264 ${t}s 720p encode+decode"
    else
        note="skipped: no ffmpeg"
    fi
    log "seg=media_encode note=\"$note\""
    return "$rc"
}

seg_source_walk() {
    local tree
    if ! tree=$(source_tree); then
        tree="/usr/include"
    fi
    local n=2; [ "$INTENSITY" -eq 0 ] && n=1
    local i rc=0
    for i in $(seq "$n"); do
        find "$tree" -maxdepth 4 -type f \( -name '*.c' -o -name '*.h' \) -printf '%s %p\n' >/dev/null 2>&1 || rc=$?
        grep -rl --include='*.h' 'struct' "$tree" 2>/dev/null | head -100 >/dev/null || true
    done
    log "seg=source_walk note=\"walked $tree\""
    return "$rc"
}

seg_compile() {
    local kbuild="/lib/modules/$(uname -r)/build"
    local rc=0 note="" cnt=0
    if [ -d "$kbuild/scripts" ]; then
        for f in "$kbuild"/scripts/basic/*.c "$kbuild"/scripts/mod/*.c; do
            [ -f "$f" ] || break
            if command -v clang >/dev/null 2>&1; then
                clang -O2 -I"$kbuild/scripts/include" -c -o "$SCRATCH/cc-out.o" "$f" >/dev/null 2>&1 || true
                cnt=$((cnt + 1))
            elif command -v gcc >/dev/null 2>&1; then
                gcc -O2 -I"$kbuild/scripts/include" -c -o "$SCRATCH/cc-out.o" "$f" >/dev/null 2>&1 || true
                cnt=$((cnt + 1))
            fi
        done
        note="compiled ${cnt} host-tool sources"
    else
        # Self-contained small C snippet compile
        if command -v clang >/dev/null 2>&1 || command -v gcc >/dev/null 2>&1; then
            local cc="gcc"
            command -v clang >/dev/null 2>&1 && cc="clang"
            cat <<'CSRC' > "$SCRATCH/test.c"
#include <stdio.h>
int main() { printf("ok\n"); return 0; }
CSRC
            $cc -O2 -o "$SCRATCH/test-bin" "$SCRATCH/test.c" >/dev/null 2>&1 || true
            rm -f "$SCRATCH/test.c" "$SCRATCH/test-bin"
            note="compiled synthetic C test"
        else
            note="skipped: no compiler"
        fi
    fi
    rm -f "$SCRATCH/cc-out.o"
    log "seg=compile note=\"$note\""
    return "$rc"
}

seg_git_ops() {
    local repo="$SCRATCH/git-repo" rc=0
    mkdir -p "$repo"
    if [ ! -d "$repo/.git" ]; then
        git -C "$repo" init -q >/dev/null 2>&1 || return 0
    fi
    local n=5; [ "$INTENSITY" -eq 0 ] && n=2
    for i in $(seq "$n"); do
        echo "commit $i $(date)" > "$repo/file-$i.txt"
        git -C "$repo" add . >/dev/null 2>&1 || true
        git -C "$repo" -c user.name="PGO" -c user.email="pgo@local" commit -q -m "commit $i" >/dev/null 2>&1 || true
        git -C "$repo" status --porcelain >/dev/null 2>&1 || true
        git -C "$repo" log -n 5 >/dev/null 2>&1 || true
    done
    log "seg=git_ops note=\"$n git commits & log churn\""
    return "$rc"
}

seg_storage_fio() {
    local rc=0 note="" dir="$SCRATCH/fio" t=6
    [ "$INTENSITY" -eq 0 ] && t=2
    if command -v fio >/dev/null 2>&1; then
        mkdir -p "$dir"
        timeout 30 fio --name=pgo-rw --directory="$dir" --size=32M --rw=randrw --bs=4k \
            --ioengine=sync --fsync=32 --runtime="$t" --time_based --group_reporting \
            >/dev/null 2>&1 || rc=$?
        rm -rf "$dir"
        note="fio sync randrw 4k ${t}s"
    else
        # Fallback dd sync writes
        local i
        for i in $(seq 10); do
            dd if=/dev/urandom of="$SCRATCH/dd-test" bs=64k count=16 conv=fsync >/dev/null 2>&1 || true
        done
        rm -f "$SCRATCH/dd-test"
        note="dd sync writes (no fio)"
    fi
    log "seg=storage_fio note=\"$note\""
    return "$rc"
}

seg_network_fetch() {
    local rc=0 note=""
    # Local loopback test
    if command -v iperf3 >/dev/null 2>&1; then
        timeout 10 iperf3 -s -1 -p 5220 >/dev/null 2>&1 &
        sleep 0.2
        timeout 10 iperf3 -c 127.0.0.1 -p 5220 -t 2 >/dev/null 2>&1 || true
        note="iperf3 loopback "
    fi
    # HTTP requests if online
    if command -v curl >/dev/null 2>&1; then
        curl -sS --max-time 3 -o /dev/null "https://archlinux.org/" >/dev/null 2>&1 || true
        note="${note}curl"
    fi
    [ -z "$note" ] && note="skipped: no network tools"
    log "seg=network_fetch note=\"$note\""
    return "$rc"
}

seg_image_pipeline() {
    local rc=0 note="" size=1024
    [ "$INTENSITY" -eq 0 ] && size=256
    if command -v magick >/dev/null 2>&1; then
        timeout 30 magick -size ${size}x${size} plasma:fractal \
            -blur 0x2 -resize 50% -quality 80 "$SCRATCH/img.jpg" >/dev/null 2>&1 || rc=$?
        rm -f "$SCRATCH/img.jpg"
        note="magick plasma fractal ${size}px"
    else
        note="skipped: no imagemagick"
    fi
    log "seg=image_pipeline note=\"$note\""
    return "$rc"
}

seg_archive_roundtrip() {
    local tarball="$SCRATCH/roundtrip.tar.zst" rc=0
    local src="/usr/include"
    [ -d "/lib/modules/$(uname -r)/build/include" ] && src="/lib/modules/$(uname -r)/build/include"
    tar -C "$src" -cf - . 2>/dev/null \
        | zstd -q -T4 -3 -o "$tarball" - 2>/dev/null || rc=$?
    if [ -f "$tarball" ]; then
        zstd -q -d -c "$tarball" 2>/dev/null | tar -tf - >/dev/null 2>&1 || rc=$?
        rm -f "$tarball"
    fi
    log "seg=archive_roundtrip note=\"tar+zstd roundtrip on $src\""
    return "$rc"
}

seg_exec_churn() {
    local n=50; [ "$INTENSITY" -eq 0 ] && n=10
    local i rc=0
    for i in $(seq "$n"); do
        bash -c 'true' || rc=$?
        python3 -c 'sum(range(500))' >/dev/null 2>&1 || true
        stat -c '%s %n' /usr/lib /etc >/dev/null 2>&1 || true
        ls /proc/self >/dev/null 2>&1 || true
    done
    log "seg=exec_churn note=\"$n short-lived process iterations\""
    return "$rc"
}

seg_sqlite_churn() {
    local db="$SCRATCH/churn.db" rc=0
    local rows=5000; [ "$INTENSITY" -eq 0 ] && rows=500
    if command -v python3 >/dev/null 2>&1; then
        python3 - "$db" "$rows" >/dev/null 2>&1 <<'PY' || rc=$?
import sqlite3, sys
db, rows = sys.argv[1], int(sys.argv[2])
c = sqlite3.connect(db)
c.execute("PRAGMA journal_mode=WAL")
c.execute("CREATE TABLE IF NOT EXISTS t (id INTEGER PRIMARY KEY, v TEXT, n INTEGER)")
c.executemany("INSERT OR REPLACE INTO t (v, n) VALUES (?, ?)",
              ((f"value-{i}", i * 7) for i in range(rows)))
c.commit()
c.execute("CREATE INDEX IF NOT EXISTS t_n ON t(n)")
for i in range(10):
    c.execute("SELECT count(*) FROM t WHERE n > ?", (i * 37,)).fetchone()
c.commit()
c.execute("VACUUM")
c.close()
PY
        rm -f "$db"*
        log "seg=sqlite_churn note=\"$rows rows WAL + index + vacuum\""
    else
        log "seg=sqlite_churn note=\"skipped: no python3\""
    fi
    return "$rc"
}

seg_cpu_sysbench() {
    local rc=0 note="" t=4
    [ "$INTENSITY" -eq 0 ] && t=1
    if command -v sysbench >/dev/null 2>&1; then
        timeout 20 sysbench cpu --cpu-max-prime=15000 --threads=4 --time=$t run >/dev/null 2>&1 || rc=$?
        timeout 20 sysbench memory --memory-block-size=1M --threads=4 --time=$t run >/dev/null 2>&1 || rc=$?
        note="sysbench cpu/memory ${t}s"
    else
        # Fallback python cpu loop
        python3 -c 'sum(i*i for i in range(500000))' >/dev/null 2>&1 || true
        note="python cpu fallback (no sysbench)"
    fi
    log "seg=cpu_sysbench note=\"$note\""
    return "$rc"
}

seg_crypto_bench() {
    local rc=0 note="" s=2
    [ "$INTENSITY" -eq 0 ] && s=1
    if command -v openssl >/dev/null 2>&1; then
        timeout 20 openssl speed -seconds "$s" sha256 >/dev/null 2>&1 || rc=$?
        timeout 20 openssl speed -seconds "$s" -evp aes-256-gcm >/dev/null 2>&1 || rc=$?
        note="openssl sha256 + aes-256-gcm ${s}s"
    else
        note="skipped: no openssl"
    fi
    log "seg=crypto_bench note=\"$note\""
    return "$rc"
}

seg_compress_bench() {
    local rc=0 note=""
    if command -v 7z >/dev/null 2>&1; then
        timeout 20 7z b -mmt=4 -md=16m >/dev/null 2>&1 || rc=$?
        note="7z benchmark 4T"
    else
        note="skipped: no 7z"
    fi
    log "seg=compress_bench note=\"$note\""
    return "$rc"
}

run_all_segments() {
    local segs=(
        graphics_mesa
        media_encode
        source_walk
        cpu_sysbench
        compile
        git_ops
        storage_fio
        network_fetch
        image_pipeline
        archive_roundtrip
        crypto_bench
        exec_churn
        sqlite_churn
        compress_bench
    )
    for s in "${segs[@]}"; do
        "seg_$s"
        record_seg "$s" $?
    done
}

# ─────────────────────────────────────────────────────────────────────────────
# Main Loop Execution
# ─────────────────────────────────────────────────────────────────────────────

log "=== Workload starting: loops=$LOOPS, duration=${DURATION}s, intensity=$INTENSITY, scratch=$SCRATCH ==="

current_loop=0
while true; do
    current_loop=$((current_loop + 1))
    log "--- Loop $current_loop begin (elapsed $(elapsed)s) ---"
    run_all_segments

    if [ "$SELF_TEST" -eq 1 ]; then
        log "Self-test complete."
        break
    fi

    if [ "$LOOPS" -gt 0 ] && [ "$current_loop" -ge "$LOOPS" ]; then
        log "Completed requested $LOOPS loop(s)."
        break
    fi

    if ! time_left; then
        log "Duration ${DURATION}s reached."
        break
    fi

    if [ "$IDLE_S" -gt 0 ]; then
        log "Idle pause ${IDLE_S}s before next loop..."
        sleep "$IDLE_S"
    fi
done

# Cleanup scratch
rm -rf "$SCRATCH"

log "=== Workload finished in $(elapsed)s ==="
exit 0
