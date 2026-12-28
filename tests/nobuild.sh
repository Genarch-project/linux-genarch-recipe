#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

fail=0
pass() { printf '  [PASS] %s\n' "$1"; }
err()  { printf '  [FAIL] %s\n' "$1" >&2; fail=1; }

log="$(mktemp /tmp/genarch-nobuild.XXXXXX.log)"
trap 'rm -f "$log"' EXIT

echo "==> [nobuild] Running non-interactive makepkg --nobuild </dev/null"
if makepkg --nobuild </dev/null >"$log" 2>&1; then
    pass "makepkg --nobuild exited 0"
else
    err "makepkg --nobuild failed (see tail below)"
    tail -n 30 "$log" >&2
    exit 1
fi

if grep -q '(NEW)' "$log"; then
    err "Undefined (NEW) kconfig symbols detected:"
    grep '(NEW)' "$log" >&2
else
    pass "Zero (NEW) kconfig prompts"
fi

# Locate the resolved config snapshot written by prepare()
cfg="$(ls -t config-*-genarch 2>/dev/null | head -n 1 || true)"
if [[ -z "$cfg" || ! -f "$cfg" ]]; then
    err "Could not find resolved config-*-genarch snapshot"
    exit 1
fi
echo "==> [nobuild] Checking invariants in $cfg"

assert_line() {
    local expected="$1"
    if grep -qxF "$expected" "$cfg"; then
        pass "$expected"
    else
        err "Missing exact line: $expected"
    fi
}

# Tree-owned features
assert_line "CONFIG_SCHED_BORE=y"
assert_line "CONFIG_SCHED_POC_SELECTOR=y"
assert_line "CONFIG_CACHY=y"
assert_line "CONFIG_CC_OPTIMIZE_FOR_PERFORMANCE_O3=y"
assert_line "CONFIG_LTO_CLANG_THIN=y"
assert_line "CONFIG_IP_QUIC=m"

# Default knob invariants
assert_line "# CONFIG_SCHED_FUTEX_AFFINE is not set"
assert_line "# CONFIG_CPU_MITIGATIONS is not set"
assert_line "CONFIG_NR_CPUS=192"
assert_line "# CONFIG_PREEMPT_RT is not set"

exit "$fail"
