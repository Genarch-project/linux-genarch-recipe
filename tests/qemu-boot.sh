#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INITRAMFS="/tmp/genarch-test-initramfs.cpio.gz"
BUILD_DIR="/tmp/genarch-test-build"
TIMEOUT_SECS=60

usage() {
    cat <<EOF
Usage: $(basename "$0") [--build <kernel-src-dir>] [<bzImage-path>]

Headless QEMU boot smoke test for linux-genarch.
  --build <dir>   Compile bzImage out-of-tree in $BUILD_DIR using recipe config first.
  <bzImage-path>  Boot an existing bzImage/vmlinuz directly.
EOF
}

build_src=""
bzimage=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --build) build_src="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) bzimage="$1"; shift ;;
    esac
done

if [[ -n "$build_src" ]]; then
    echo "==> [qemu-boot] Building bzImage from $build_src into $BUILD_DIR"
    mkdir -p "$BUILD_DIR"
    cp "$REPO_ROOT/config" "$BUILD_DIR/.config"
    make -C "$build_src" O="$BUILD_DIR" LLVM=1 LLVM_IAS=1 olddefconfig
    make -C "$build_src" O="$BUILD_DIR" LLVM=1 LLVM_IAS=1 -j"$(nproc)" bzImage
    bzimage="$BUILD_DIR/arch/x86/boot/bzImage"
fi

if [[ -z "$bzimage" || ! -f "$bzimage" ]]; then
    echo "ERROR: bzImage not found: ${bzimage:-<unspecified>}" >&2
    usage >&2
    exit 1
fi

command -v qemu-system-x86_64 >/dev/null 2>&1 || { echo "ERROR: qemu-system-x86_64 not installed" >&2; exit 1; }
command -v busybox >/dev/null 2>&1 || { echo "ERROR: busybox not installed (needed for minimal initramfs)" >&2; exit 1; }

if [[ ! -f "$INITRAMFS" ]]; then
    echo "==> [qemu-boot] Creating minimal initramfs at $INITRAMFS"
    work="$(mktemp -d /tmp/genarch-initrd.XXXXXX)"
    trap 'rm -rf "$work"' EXIT
    mkdir -p "$work"/{bin,dev,proc,sys}
    cp "$(command -v busybox)" "$work/bin/busybox"
    cat >"$work/init" <<'INIT'
#!/bin/busybox sh
/bin/busybox mount -t proc proc /proc
/bin/busybox mount -t sysfs sysfs /sys
echo "GENARCH_UNAME=$(/bin/busybox uname -r)"
if [ -f /proc/sys/kernel/sched_bore ]; then
    echo "GENARCH_BORE=$(/bin/busybox cat /proc/sys/kernel/sched_bore)"
else
    echo "GENARCH_BORE=MISSING"
fi
/bin/busybox dmesg
echo "GENARCH_BOOT_OK"
/bin/busybox poweroff -f
INIT
    chmod +x "$work/init"
    (cd "$work" && find . | cpio -H newc -o --quiet | gzip -9 >"$INITRAMFS")
fi

kvm_args=(-cpu max)
if [[ -r /dev/kvm && -w /dev/kvm ]]; then
    kvm_args=(-enable-kvm -cpu host)
fi

log="$(mktemp /tmp/genarch-qemu.XXXXXX.log)"
trap 'rm -f "$log"' EXIT

echo "==> [qemu-boot] Booting $bzimage (timeout ${TIMEOUT_SECS}s)"
timeout "$TIMEOUT_SECS" qemu-system-x86_64 \
    -M q35 "${kvm_args[@]}" -m 2G -smp 2 \
    -kernel "$bzimage" \
    -initrd "$INITRAMFS" \
    -nographic -no-reboot \
    -append "console=ttyS0 panic=-1 quiet" \
    >"$log" 2>&1 || true

fail=0
if grep -q "GENARCH_BOOT_OK" "$log"; then
    echo "  [PASS] Kernel booted cleanly to init and powered off"
else
    echo "  [FAIL] Kernel did not reach GENARCH_BOOT_OK" >&2
    fail=1
fi

if grep -qE '^GENARCH_BORE=[01]' "$log"; then
    echo "  [PASS] $(grep -m1 '^GENARCH_BORE=' "$log")"
else
    echo "  [FAIL] /proc/sys/kernel/sched_bore missing" >&2
    fail=1
fi

if grep -qE 'Kernel panic|Oops:|BUG:|Call Trace:' "$log"; then
    echo "  [FAIL] Kernel error detected in dmesg:" >&2
    grep -nE 'Kernel panic|Oops:|BUG:|Call Trace:' "$log" | head -n 20 >&2
    fail=1
else
    echo "  [PASS] No panic/Oops/BUG/Call Trace in dmesg"
fi

if [[ "$fail" -ne 0 ]]; then
    echo "--- tail of QEMU log ---" >&2
    tail -n 40 "$log" >&2
fi
exit "$fail"
