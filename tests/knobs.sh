#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

fail=0
pass() { printf '  [PASS] %s\n' "$1"; }
err()  { printf '  [FAIL] %s\n' "$1" >&2; fail=1; }

log="$(mktemp /tmp/genarch-knobs.XXXXXX.log)"
trap 'rm -f "$log"' EXIT

check_knob() {
    local desc="$1"
    local env_kv="$2"
    local expected="$3"

    echo "==> [knobs] Testing $desc ($env_kv)"
    if env "$env_kv" makepkg --nobuild </dev/null >"$log" 2>&1; then
        local cfg
        cfg="$(ls -t config-*-genarch 2>/dev/null | head -n 1 || true)"
        if [[ -n "$cfg" ]] && grep -qxF "$expected" "$cfg"; then
            pass "$desc -> $expected"
        else
            err "$desc did not produce '$expected' in ${cfg:-<none>}"
        fi
    else
        err "$desc failed makepkg --nobuild"
        tail -n 20 "$log" >&2
    fi
}

check_knob "futex affine"      "_futex_affine=yes"       "CONFIG_SCHED_FUTEX_AFFINE=y"
check_knob "amd private color" "_amd_private_color=yes"  "CONFIG_AMD_PRIVATE_COLOR=y"
check_knob "cpu mitigations"   "_cpu_mitigations=full"   "CONFIG_CPU_MITIGATIONS=y"

# Restore default config snapshot
makepkg --nobuild </dev/null >/dev/null 2>&1 || true

exit "$fail"
