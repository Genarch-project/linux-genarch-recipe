#!/usr/bin/env bash
set -euo pipefail

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
    cat <<EOF
Usage: $(basename "$0") [--static] [--nobuild] [--knobs] [--all]

Default (no flags): runs --static and --nobuild.
For QEMU boot testing, invoke $TESTS_DIR/qemu-boot.sh directly.
EOF
}

run_static=0
run_nobuild=0
run_knobs=0

if [[ $# -eq 0 ]]; then
    run_static=1
    run_nobuild=1
else
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --static)  run_static=1; shift ;;
            --nobuild) run_nobuild=1; shift ;;
            --knobs)   run_knobs=1; shift ;;
            --all)     run_static=1; run_nobuild=1; run_knobs=1; shift ;;
            -h|--help) usage; exit 0 ;;
            *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
        esac
    done
fi

[[ "$run_static"  -eq 1 ]] && "$TESTS_DIR/static.sh"
[[ "$run_nobuild" -eq 1 ]] && "$TESTS_DIR/nobuild.sh"
[[ "$run_knobs"   -eq 1 ]] && "$TESTS_DIR/knobs.sh"

echo "==> All requested checks passed."
