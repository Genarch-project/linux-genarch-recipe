#!/usr/bin/env bash
#
# realworld-workload.sh — Comprehensive Synthetic Workstation Workload Runner
#
# Generates realistic, heterogeneous workstation load for genuine bare-metal
# AutoFDO and Propeller profile collection on Linux.
#
# Workload domains exercised:
#   - Heavy multi-core compilation (clang, gcc, rustc/cargo)
#   - VFS page cache, directory walking, metadata churn (find, rg, fd, stat)
#   - Git repository operations (commit, diff, log, status, gc)
#   - Storage I/O & sync (fio sync randrw, fsync)
#   - Process lifecycle & execution churn (fork/exec/exit, pipes)
#   - Cryptography & compression (openssl, zstd, 7-zip)
#   - Database & WAL journaling (SQLite3 via python)
#   - Media pipelines (ffmpeg)
#   - Graphics & Wayland compositor activity (glmark2, vulkaninfo, wtype)
#   - Memory stress & page faults (sysbench memory, python allocations)
#

set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
WORKLOAD_THREADS=$(( $(nproc) / 2 ))
[ "$WORKLOAD_THREADS" -lt 1 ] && WORKLOAD_THREADS=1
SCRATCH="${WORKLOAD_SCRATCH:-}"
LOG_FILE="${WORKLOAD_LOG:-}"
DURATION="${DURATION:-300}"

# Parse arguments
while [ $# -gt 0 ]; do
    case "$1" in
        -d|--duration)
            [ $# -ge 2 ] || { echo "Missing argument for $1" >&2; exit 1; }
            DURATION="$2"
            shift 2
            ;;
        -s|--scratch)
            [ $# -ge 2 ] || { echo "Missing argument for $1" >&2; exit 1; }
            SCRATCH="$2"
            shift 2
            ;;
        -h|--help)
            echo "Usage: $0 [--duration SECONDS] [--scratch DIR]"
            exit 0
            ;;
        *)
            if [[ "$1" =~ ^[0-9]+$ ]]; then
                DURATION="$1"
                shift
            else
                echo "Unknown argument: $1" >&2
                exit 1
            fi
            ;;
    esac
done

if ! [[ "$DURATION" =~ ^[1-9][0-9]*$ ]]; then
    echo "Invalid duration: '${DURATION}'. Must be a positive integer." >&2
    exit 1
fi

if [ -z "$SCRATCH" ]; then
    SCRATCH="$(mktemp -d /tmp/pgo-workload-scratch.XXXXXX)"
else
    mkdir -p "$SCRATCH"
fi
if [ -z "$LOG_FILE" ]; then
    LOG_FILE="$(mktemp /tmp/pgo-workload.XXXXXX.log)"
fi

ts() { date '+%Y-%m-%d %H:%M:%S'; }
log() { echo "[$(ts)] [WORKLOAD] $*" | tee -a "$LOG_FILE"; }

T0=$(date +%s)
time_left() {
    local now
    now=$(date +%s)
    [ "$(( now - T0 ))" -lt "$DURATION" ]
}

cleanup() {
    # Kill and reap background workload jobs before removing scratch
    jobs -p | xargs -r kill >/dev/null 2>&1 || true
    wait >/dev/null 2>&1 || true
    rm -rf "$SCRATCH"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ─────────────────────────────────────────────────────────────────────────────
# Workload Segments
# ─────────────────────────────────────────────────────────────────────────────

seg_compile_c() {
    local dir="$SCRATCH/cc"
    mkdir -p "$dir"
    local c_file="$dir/bench.c"
    cat <<'CSRC' > "$c_file"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int comp(const void *a, const void *b) {
    return (*(const int *)a - *(const int *)b);
}

int main(int argc, char **argv) {
    int n = 50000;
    int *arr = malloc(sizeof(int) * n);
    if (!arr) return 1;
    for (int i = 0; i < n; i++) arr[i] = (i * 1103515245 + 12345) & 0x7fffffff;
    qsort(arr, n, sizeof(int), comp);
    long long sum = 0;
    for (int i = 0; i < n; i++) sum += arr[i];
    free(arr);
    return (sum == 0) ? 1 : 0;
}
CSRC
    if command -v clang >/dev/null 2>&1; then
        clang -O3 -march=native "$c_file" -o "$dir/clang_bench" >/dev/null 2>&1 || true
        "$dir/clang_bench" >/dev/null 2>&1 || true
    fi
    if command -v gcc >/dev/null 2>&1; then
        gcc -O2 -march=native "$c_file" -o "$dir/gcc_bench" >/dev/null 2>&1 || true
        "$dir/gcc_bench" >/dev/null 2>&1 || true
    fi
    rm -rf "$dir"
}

seg_cargo_build() {
    if ! command -v cargo >/dev/null 2>&1; then return 0; fi
    local dir="$SCRATCH/rust-app"
    mkdir -p "$dir"
    cargo new --bin "$dir/testpkg" --quiet >/dev/null 2>&1 || return 0
    cat <<'RS' > "$dir/testpkg/src/main.rs"
fn main() {
    let mut v: Vec<u64> = (0..10_000).map(|x| x * 31 + 7).collect();
    v.sort_unstable();
    let s: u64 = v.iter().sum();
    std::hint::black_box(s);
}
RS
    cargo build --manifest-path "$dir/testpkg/Cargo.toml" --release --quiet >/dev/null 2>&1 || true
    rm -rf "$dir"
}

seg_vfs_search() {
    local target="/usr/include"
    [ -d "${REPO_DIR}/src" ] && target="${REPO_DIR}/src"

    if command -v rg >/dev/null 2>&1; then
        rg -c 'struct [a-zA-Z0-9_]+ \{' "$target" >/dev/null 2>&1 || true
    fi
    if command -v fd >/dev/null 2>&1; then
        fd -e h -e c -e rs . "$target" >/dev/null 2>&1 || true
    fi
    find "$target" -maxdepth 4 -type f -exec stat -c '%s %n' {} + >/dev/null 2>&1 || true
}

seg_git_operations() {
    local repo="$SCRATCH/git_test"
    rm -rf "$repo"
    mkdir -p "$repo"
    git -C "$repo" init -q >/dev/null 2>&1 || return 0
    git -C "$repo" config user.name "PGO Worker"
    git -C "$repo" config user.email "pgo@example.local"

    for i in {1..8}; do
        echo "Line $i data $(date +%N)" > "$repo/file$i.txt"
        git -C "$repo" add . >/dev/null 2>&1 || true
        git -C "$repo" commit -q -m "Commit $i" >/dev/null 2>&1 || true
    done

    git -C "$repo" checkout -q -b branch2 >/dev/null 2>&1 || true
    echo "branch2 change" >> "$repo/file1.txt"
    git -C "$repo" commit -q -am "Branch commit" >/dev/null 2>&1 || true
    git -C "$repo" log --stat -n 5 >/dev/null 2>&1 || true
    git -C "$repo" diff HEAD~2 HEAD >/dev/null 2>&1 || true
    git -C "$repo" gc --quiet >/dev/null 2>&1 || true
    rm -rf "$repo"
}

seg_fio_storage() {
    local dir="$SCRATCH/fio_data"
    mkdir -p "$dir"
    if command -v fio >/dev/null 2>&1; then
        timeout 10 fio --name=pgo-fio --directory="$dir" --size=16M --rw=randrw \
            --bs=4k --ioengine=sync --fsync=16 --runtime=4 --time_based \
            --group_reporting >/dev/null 2>&1 || true
    else
        for i in {1..8}; do
            dd if=/dev/urandom of="$dir/dd_$i" bs=64k count=16 conv=fsync >/dev/null 2>&1 || true
        done
    fi
    rm -rf "$dir"
}

seg_sqlite_wal() {
    local db="$SCRATCH/wal_churn.db"
    python3 - "$db" >/dev/null 2>&1 <<'PY' || true
import sqlite3, sys
db = sys.argv[1]
c = sqlite3.connect(db)
c.execute("PRAGMA journal_mode=WAL")
c.execute("CREATE TABLE t (id INTEGER PRIMARY KEY, v TEXT, n INTEGER)")
c.executemany("INSERT INTO t (v, n) VALUES (?, ?)", ((f"val-{i}", i * 17) for i in range(12000)))
c.commit()
c.execute("CREATE INDEX idx_n ON t(n)")
for _ in range(50):
    c.execute("SELECT count(*), avg(n) FROM t WHERE n > ?", (1000,)).fetchone()
c.execute("VACUUM")
c.close()
PY
    rm -f "$db"*
}

seg_compression() {
    local tarfile="$SCRATCH/sample.tar"
    local zstdfile="$SCRATCH/sample.tar.zst"
    tar -cf "$tarfile" -C /usr/include stdio.h stdlib.h string.h unistd.h 2>/dev/null || true
    if [ -f "$tarfile" ]; then
        zstd -3 -T0 -f "$tarfile" -o "$zstdfile" >/dev/null 2>&1 || true
        zstd -d -f "$zstdfile" -o "$SCRATCH/out.tar" >/dev/null 2>&1 || true
        rm -f "$tarfile" "$zstdfile" "$SCRATCH/out.tar"
    fi

    if command -v 7z >/dev/null 2>&1; then
        timeout 8 7z b -mmt="${WORKLOAD_THREADS}" -md=16m >/dev/null 2>&1 || true
    fi
}

seg_crypto_sysbench() {
    if command -v openssl >/dev/null 2>&1; then
        timeout 5 openssl speed -seconds 2 sha256 >/dev/null 2>&1 || true
        timeout 5 openssl speed -seconds 2 -evp aes-256-gcm >/dev/null 2>&1 || true
    fi

    if command -v sysbench >/dev/null 2>&1; then
        timeout 6 sysbench cpu --cpu-max-prime=10000 --threads="${WORKLOAD_THREADS}" --time=3 run >/dev/null 2>&1 || true
        timeout 6 sysbench memory --memory-block-size=1M --threads="${WORKLOAD_THREADS}" --time=3 run >/dev/null 2>&1 || true
    fi
}

seg_media_graphics() {
    local mp4="$SCRATCH/video.mp4"
    if command -v ffmpeg >/dev/null 2>&1; then
        timeout 10 ffmpeg -nostdin -hide_banner -loglevel error -y \
            -f lavfi -i testsrc=size=640x360:rate=30 -t 3 \
            -c:v libx264 -preset ultrafast "$mp4" >/dev/null 2>&1 || true
        if [ -f "$mp4" ]; then
            timeout 5 ffmpeg -nostdin -hide_banner -loglevel error -i "$mp4" -f null - >/dev/null 2>&1 || true
            rm -f "$mp4"
        fi
    fi

    if command -v glmark2 >/dev/null 2>&1; then
        timeout 5 glmark2 --off-screen >/dev/null 2>&1 || true
    elif command -v vulkaninfo >/dev/null 2>&1; then
        timeout 3 vulkaninfo --summary >/dev/null 2>&1 || true
    fi
}

seg_process_churn() {
    for _ in {1..30}; do
        ( ( echo "churn" | tr 'a-z' 'A-Z' | wc -c ) >/dev/null ) &
    done
    wait
}

seg_desktop_synthetic() {
    # Non-destructive synthetic input to exercise input subsystem / evdev / wayland seat
    if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wtype >/dev/null 2>&1; then
        timeout 2 wtype -k Shift_L >/dev/null 2>&1 || true
    fi
}

# ─────────────────────────────────────────────────────────────────────────────
# Main Loop Orchestrator
# ─────────────────────────────────────────────────────────────────────────────

log "Starting synthetic workstation workload for ${DURATION}s..."
loop_count=0

while time_left; do
    loop_count=$((loop_count + 1))
    local_elapsed=$(( $(date +%s) - T0 ))
    log "Iteration $loop_count [elapsed: ${local_elapsed}s / target: ${DURATION}s]"

    # Run primary workloads concurrently to exercise multi-core CPU topology
    seg_compile_c &
    seg_vfs_search &
    seg_sqlite_wal &
    seg_git_operations &
    seg_crypto_sysbench &
    wait

    if ! time_left; then break; fi

    seg_cargo_build &
    seg_fio_storage &
    seg_compression &
    seg_media_graphics &
    seg_process_churn &
    seg_desktop_synthetic &
    wait

    # Short dynamic pause (0.5s) to simulate user burstiness
    sleep 0.5
done

total_elapsed=$(( $(date +%s) - T0 ))
log "Completed $loop_count workload loops in ${total_elapsed}s."
