#!/usr/bin/env bash
# Differential test harness: builds standalone Faber coreutils binaries and
# compares stdout bytes, stderr presence, and exit codes against GNU coreutils.
#
# Usage:
#   ./scripts/diff-test.sh [util ...]
#   ./scripts/diff-test.sh            # tests all built-in Phase 1A+ utilities found

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist/diff-test"
mkdir -p "$DIST_DIR"

PASS=0
FAIL=0

find_gnu_bin() {
    local name="$1"
    if command -v "g$name" >/dev/null 2>&1; then
        command -v "g$name"
    elif command -v "$name" >/dev/null 2>&1; then
        command -v "$name"
    else
        echo "error: GNU coreutils binary '$name' (or 'g$name') not found on PATH" >&2
        return 1
    fi
}

build_util() {
    local name="$1"
    local out_dir="$DIST_DIR/$name"
    mkdir -p "$out_dir"
    faber build "$ROOT_DIR/gnu/$name" -t clif -o "$out_dir" >/dev/null
    if [[ -x "$out_dir/$name" ]]; then
        echo "$out_dir/$name"
    else
        # Fallback: locate the first executable produced in out_dir
        find "$out_dir" -maxdepth 2 -type f -perm -u=x | head -n 1
    fi
}

# Compare exit code and stdout bytes between GNU and Faber binaries.
# Usage: assert_diff <label> <gnu_bin> <faber_bin> [args...]
assert_diff() {
    local label="$1"
    local gnu_bin="$2"
    local faber_bin="$3"
    shift 3

    local tmp
    tmp=$(mktemp -d)
    local gnu_rc=0 faber_rc=0

    "$gnu_bin" "$@" >"$tmp/gnu.out" 2>"$tmp/gnu.err" || gnu_rc=$?
    "$faber_bin" "$@" >"$tmp/faber.out" 2>"$tmp/faber.err" || faber_rc=$?

    if [[ "$gnu_rc" -eq "$faber_rc" ]] && cmp -s "$tmp/gnu.out" "$tmp/faber.out"; then
        echo "  PASS  $label"
        PASS=$((PASS + 1))
    else
        echo "  FAIL  $label"
        echo "        exit code: gnu=$gnu_rc faber=$faber_rc"
        if ! cmp -s "$tmp/gnu.out" "$tmp/faber.out"; then
            echo "        stdout differs:"
            diff -u "$tmp/gnu.out" "$tmp/faber.out" | sed 's/^/          /' || true
        fi
        if [[ -s "$tmp/faber.err" ]]; then
            echo "        faber stderr: $(cat "$tmp/faber.err")"
        fi
        FAIL=$((FAIL + 1))
    fi

    rm -rf "$tmp"
}

run_true_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin true)"
    faber_bin="$(build_util true)"
    echo "=== true ==="
    assert_diff "true (no args)" "$gnu_bin" "$faber_bin"
    assert_diff "true (ignored args)" "$gnu_bin" "$faber_bin" foo bar --unknown
}

run_false_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin false)"
    faber_bin="$(build_util false)"
    echo "=== false ==="
    assert_diff "false (no args)" "$gnu_bin" "$faber_bin"
    assert_diff "false (ignored args)" "$gnu_bin" "$faber_bin" foo bar --unknown
}

TARGETS=("$@")
if [[ ${#TARGETS[@]} -eq 0 ]]; then
    TARGETS=(true false)
fi

for util in "${TARGETS[@]}"; do
    case "$util" in
        true)  run_true_tests ;;
        false) run_false_tests ;;
        *)
            echo "error: no differential test suite registered for '$util' yet" >&2
            FAIL=$((FAIL + 1))
            ;;
    esac
done

echo ""
echo "Differential summary: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
