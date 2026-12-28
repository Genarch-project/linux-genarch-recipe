#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

fail=0
pass() { printf '  [PASS] %s\n' "$1"; }
err()  { printf '  [FAIL] %s\n' "$1" >&2; fail=1; }

echo "==> [static] Syntax & shellcheck"
scripts=(PKGBUILD tools/pgo/pgo-in-one-go.sh tools/pgo/realworld-workload.sh tests/*.sh)
for f in "${scripts[@]}"; do
    [[ -f "$f" ]] || continue
    if bash -n "$f"; then
        pass "bash -n $f"
    else
        err "bash -n $f"
    fi
done

if command -v shellcheck >/dev/null 2>&1; then
    for f in tools/pgo/pgo-in-one-go.sh tools/pgo/realworld-workload.sh tests/*.sh; do
        [[ -f "$f" ]] || continue
        if shellcheck -x -S warning "$f"; then
            pass "shellcheck $f"
        else
            err "shellcheck $f"
        fi
    done
else
    echo "  [SKIP] shellcheck not installed"
fi

echo "==> [static] .SRCINFO freshness"
if diff -u .SRCINFO <(makepkg --printsrcinfo) >/dev/null; then
    pass ".SRCINFO matches PKGBUILD"
else
    err ".SRCINFO is stale (run: makepkg --printsrcinfo > .SRCINFO)"
fi

echo "==> [static] Local source b2sums"
mapfile -t sums < <(bash -c 'source PKGBUILD; printf "%s\n" "${b2sums[@]}"')
mapfile -t srcs < <(bash -c 'source PKGBUILD; printf "%s\n" "${source[@]}"')
if [[ "${#sums[@]}" -ne "${#srcs[@]}" ]]; then
    err "source[] (${#srcs[@]}) and b2sums[] (${#sums[@]}) length mismatch"
else
    for i in "${!srcs[@]}"; do
        s="${srcs[$i]}"
        h="${sums[$i]}"
        [[ "$h" == "SKIP" ]] && continue
        if [[ -f "$s" ]]; then
            actual="$(b2sum "$s" | awk '{print $1}')"
            if [[ "$actual" == "$h" ]]; then
                pass "b2sum $s"
            else
                err "b2sum mismatch for $s (expected $h, got $actual)"
            fi
        fi
    done
fi

echo "==> [static] Public-repo hygiene"
if grep -rnE '/home/[a-zA-Z0-9._-]+' config PKGBUILD .SRCINFO tools/ tests/ 2>/dev/null | grep -v 'tests/static.sh'; then
    err "Found host-specific /home/ path in tracked files"
else
    pass "No host-specific /home/ paths"
fi

exit "$fail"
