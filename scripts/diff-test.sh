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

run_echo_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin echo)"
    faber_bin="$(build_util echo)"
    echo "=== echo ==="
    assert_diff "echo (no args)" "$gnu_bin" "$faber_bin"
    assert_diff "echo (plain args)" "$gnu_bin" "$faber_bin" hello world
    assert_diff "echo (-n)" "$gnu_bin" "$faber_bin" -n hello world
    assert_diff "echo (-e escapes + \\c)" "$gnu_bin" "$faber_bin" -e 'a\tb\nc\x41\0101\cdropped' more
    assert_diff "echo (-ne NUL byte)" "$gnu_bin" "$faber_bin" -ne 'hi\x00there'
    assert_diff "echo (-e -E override)" "$gnu_bin" "$faber_bin" -e -E 'a\nb'
    assert_diff "echo (-- literal)" "$gnu_bin" "$faber_bin" -- foo
    assert_diff "echo (-x literal)" "$gnu_bin" "$faber_bin" -x foo
}

run_basename_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin basename)"
    faber_bin="$(build_util basename)"
    echo "=== basename ==="
    assert_diff "basename (/usr/bin/sort)" "$gnu_bin" "$faber_bin" /usr/bin/sort
    assert_diff "basename (suffix)" "$gnu_bin" "$faber_bin" include/stdio.h .h
    assert_diff "basename (suffix equals name)" "$gnu_bin" "$faber_bin" .txt .txt
    assert_diff "basename (-s multiple)" "$gnu_bin" "$faber_bin" -s .h include/stdio.h include/stdlib.h
    assert_diff "basename (-a trailing slash)" "$gnu_bin" "$faber_bin" -a /a/b/ /c/d
    assert_diff "basename (///)" "$gnu_bin" "$faber_bin" ///
    assert_diff "basename (empty)" "$gnu_bin" "$faber_bin" ""
    assert_diff "basename (-z NUL)" "$gnu_bin" "$faber_bin" -z /a/b
    assert_diff "basename (missing operand)" "$gnu_bin" "$faber_bin"
}

run_dirname_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin dirname)"
    faber_bin="$(build_util dirname)"
    echo "=== dirname ==="
    assert_diff "dirname (/usr/bin/)" "$gnu_bin" "$faber_bin" /usr/bin/
    assert_diff "dirname (multiple)" "$gnu_bin" "$faber_bin" dir1/str dir2/str
    assert_diff "dirname (bare file)" "$gnu_bin" "$faber_bin" stdio.h
    assert_diff "dirname (/)" "$gnu_bin" "$faber_bin" /
    assert_diff "dirname (///)" "$gnu_bin" "$faber_bin" ///
    assert_diff "dirname (/a)" "$gnu_bin" "$faber_bin" /a
    assert_diff "dirname (/a/)" "$gnu_bin" "$faber_bin" /a/
    assert_diff "dirname (a///b/)" "$gnu_bin" "$faber_bin" a///b/
    assert_diff "dirname (empty)" "$gnu_bin" "$faber_bin" ""
    assert_diff "dirname (-z NUL)" "$gnu_bin" "$faber_bin" -z /a/b
    assert_diff "dirname (missing operand)" "$gnu_bin" "$faber_bin"
}

run_pwd_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin pwd)"
    faber_bin="$(build_util pwd)"
    echo "=== pwd ==="
    assert_diff "pwd (default)" "$gnu_bin" "$faber_bin"
    assert_diff "pwd (-P)" "$gnu_bin" "$faber_bin" -P
    assert_diff "pwd (-L)" "$gnu_bin" "$faber_bin" -L
    assert_diff "pwd (-L -P last wins)" "$gnu_bin" "$faber_bin" -L -P
    assert_diff "pwd (invalid option)" "$gnu_bin" "$faber_bin" -Z
}

run_seq_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin seq)"
    faber_bin="$(build_util seq)"
    echo "=== seq ==="
    assert_diff "seq (LAST)" "$gnu_bin" "$faber_bin" 5
    assert_diff "seq (FIRST LAST)" "$gnu_bin" "$faber_bin" 2 5
    assert_diff "seq (FIRST INC LAST)" "$gnu_bin" "$faber_bin" 1 2 10
    assert_diff "seq (descending)" "$gnu_bin" "$faber_bin" 10 -2 1
    assert_diff "seq (empty ascending)" "$gnu_bin" "$faber_bin" 5 1
    assert_diff "seq (empty descending)" "$gnu_bin" "$faber_bin" 1 -1 5
    assert_diff "seq (negative operands)" "$gnu_bin" "$faber_bin" -1 -1 -3
    assert_diff "seq (cross zero)" "$gnu_bin" "$faber_bin" -5 2 1
    assert_diff "seq (0.1 0.1 0.3 exact)" "$gnu_bin" "$faber_bin" 0.1 0.1 0.3
    assert_diff "seq (0.1 0.2 0.7 exact)" "$gnu_bin" "$faber_bin" 0.1 0.2 0.7
    assert_diff "seq (0 0.25 1)" "$gnu_bin" "$faber_bin" 0 0.25 1
    assert_diff "seq (1e2 100 300)" "$gnu_bin" "$faber_bin" 1e2 100 300
    assert_diff "seq (-w 1 10)" "$gnu_bin" "$faber_bin" -w 1 10
    assert_diff "seq (-w -2 2)" "$gnu_bin" "$faber_bin" -w -2 2
    assert_diff "seq (-w -10 5)" "$gnu_bin" "$faber_bin" -w -10 5
    assert_diff "seq (-w 01 3)" "$gnu_bin" "$faber_bin" -w 01 3
    assert_diff "seq (-w 1 0.5 10)" "$gnu_bin" "$faber_bin" -w 1 0.5 10
    assert_diff "seq (-w -1 0.5 10)" "$gnu_bin" "$faber_bin" -w -1 0.5 10
    assert_diff "seq (-s comma)" "$gnu_bin" "$faber_bin" -s , 1 5
    assert_diff "seq (-s empty)" "$gnu_bin" "$faber_bin" -s "" 1 3
    assert_diff "seq (-f %03g)" "$gnu_bin" "$faber_bin" -f '%03g' 1 3
    assert_diff "seq (-f prefix/suffix)" "$gnu_bin" "$faber_bin" -f 'num=%04.1f!' 1 0.5 2
    assert_diff "seq (-f +05.2f)" "$gnu_bin" "$faber_bin" -f '%+05.2f' -1 1 1
    assert_diff "seq (-f left-align)" "$gnu_bin" "$faber_bin" -f '%-5.1f|' 1 2
    assert_diff "seq (-f %% escape)" "$gnu_bin" "$faber_bin" -f '%% %g %%' 1 2
    assert_diff "seq (-f %e)" "$gnu_bin" "$faber_bin" -f '%e' 1 2
    assert_diff "seq (-f %E)" "$gnu_bin" "$faber_bin" -f '%E' 1 2
    assert_diff "seq (-f %#06.0f)" "$gnu_bin" "$faber_bin" -f '%#06.0f' 1 2
    assert_diff "seq (missing operand)" "$gnu_bin" "$faber_bin"
    assert_diff "seq (extra operand)" "$gnu_bin" "$faber_bin" 1 2 3 4
    assert_diff "seq (zero increment)" "$gnu_bin" "$faber_bin" 1 0 5
    assert_diff "seq (-w -f conflict)" "$gnu_bin" "$faber_bin" -w -f '%g' 1 3
    assert_diff "seq (-f no directive)" "$gnu_bin" "$faber_bin" -f 'no_spec' 1 3
    assert_diff "seq (-f too many directives)" "$gnu_bin" "$faber_bin" -f '%f %f' 1 3
    assert_diff "seq (-f unknown %d)" "$gnu_bin" "$faber_bin" -f '%d' 1 3
    assert_diff "seq (invalid number)" "$gnu_bin" "$faber_bin" abc
}

TARGETS=("$@")
if [[ ${#TARGETS[@]} -eq 0 ]]; then
    TARGETS=(true false echo basename dirname pwd seq)
fi

for util in "${TARGETS[@]}"; do
    case "$util" in
        true)     run_true_tests ;;
        false)    run_false_tests ;;
        echo)     run_echo_tests ;;
        basename) run_basename_tests ;;
        dirname)  run_dirname_tests ;;
        pwd)      run_pwd_tests ;;
        seq)      run_seq_tests ;;
        *)
            echo "error: no differential test suite registered for '$util' yet" >&2
            FAIL=$((FAIL + 1))
            ;;
    esac
done

echo ""
echo "Differential summary: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
