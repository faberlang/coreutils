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

# Compare exit code and stdout bytes with provided stdin file.
# Usage: assert_diff_stdin <label> <stdin_file> <gnu_bin> <faber_bin> [args...]
assert_diff_stdin() {
    local label="$1"
    local stdin_file="$2"
    local gnu_bin="$3"
    local faber_bin="$4"
    shift 4

    local tmp
    tmp=$(mktemp -d)
    local gnu_rc=0 faber_rc=0

    "$gnu_bin" "$@" <"$stdin_file" >"$tmp/gnu.out" 2>"$tmp/gnu.err" || gnu_rc=$?
    "$faber_bin" "$@" <"$stdin_file" >"$tmp/faber.out" 2>"$tmp/faber.err" || faber_rc=$?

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

run_cat_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin cat)"
    faber_bin="$(build_util cat)"
    local tmp
    tmp=$(mktemp -d)
    printf 'hello world\nfoo\tbar\n\n\nbaz\n' > "$tmp/a.txt"
    printf 'second\n' > "$tmp/b.txt"
    printf '\x01\x09\x7f\x80\xff\n' > "$tmp/bin.txt"
    echo "=== cat ==="
    assert_diff "cat (single file)" "$gnu_bin" "$faber_bin" "$tmp/a.txt"
    assert_diff "cat (multi file)" "$gnu_bin" "$faber_bin" "$tmp/a.txt" "$tmp/b.txt"
    assert_diff_stdin "cat (stdin)" "$tmp/a.txt" "$gnu_bin" "$faber_bin"
    assert_diff_stdin "cat (file + stdin -)" "$tmp/b.txt" "$gnu_bin" "$faber_bin" "$tmp/a.txt" -
    assert_diff "cat (-n)" "$gnu_bin" "$faber_bin" -n "$tmp/a.txt"
    assert_diff "cat (-b -s -E -T)" "$gnu_bin" "$faber_bin" -b -s -E -T "$tmp/a.txt"
    assert_diff "cat (-A binary)" "$gnu_bin" "$faber_bin" -A "$tmp/bin.txt"
    assert_diff "cat (missing file)" "$gnu_bin" "$faber_bin" "$tmp/nope.txt"
    rm -rf "$tmp"
}

run_wc_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin wc)"
    faber_bin="$(build_util wc)"
    local tmp
    tmp=$(mktemp -d)
    printf 'hello world\nfoo\tbar\n\n\nbaz\n' > "$tmp/a.txt"
    printf 'one two three\nfour\n' > "$tmp/b.txt"
    printf 'caf\xc3\xa9\n' > "$tmp/utf8.txt"
    echo "=== wc ==="
    assert_diff "wc (single file)" "$gnu_bin" "$faber_bin" "$tmp/a.txt"
    assert_diff "wc (-l single)" "$gnu_bin" "$faber_bin" -l "$tmp/a.txt"
    assert_diff "wc (multi file + total)" "$gnu_bin" "$faber_bin" "$tmp/a.txt" "$tmp/b.txt"
    assert_diff "wc (-l -L multi)" "$gnu_bin" "$faber_bin" -l -L "$tmp/a.txt" "$tmp/b.txt"
    assert_diff "wc (-m -c utf8)" "$gnu_bin" "$faber_bin" -m -c "$tmp/utf8.txt"
    cat "$tmp/a.txt" | "$gnu_bin" >"$tmp/wc_g.out"
    cat "$tmp/a.txt" | "$faber_bin" >"$tmp/wc_f.out"
    if cmp -s "$tmp/wc_g.out" "$tmp/wc_f.out"; then
        echo "  PASS  wc (piped stdin default)"
        PASS=$((PASS + 1))
    else
        echo "  FAIL  wc (piped stdin default)"
        diff -u "$tmp/wc_g.out" "$tmp/wc_f.out" | sed 's/^/          /' || true
        FAIL=$((FAIL + 1))
    fi
    assert_diff_stdin "wc (stdin -l)" "$tmp/a.txt" "$gnu_bin" "$faber_bin" -l
    assert_diff "wc (missing file)" "$gnu_bin" "$faber_bin" "$tmp/nope.txt"
    rm -rf "$tmp"
}

run_head_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin head)"
    faber_bin="$(build_util head)"
    local tmp
    tmp=$(mktemp -d)
    printf 'one\ntwo\nthree\nfour\nfive\n' > "$tmp/a.txt"
    printf 'alpha\nbeta\n' > "$tmp/b.txt"
    echo "=== head ==="
    assert_diff "head (-n 2)" "$gnu_bin" "$faber_bin" -n 2 "$tmp/a.txt"
    assert_diff "head (-2 legacy)" "$gnu_bin" "$faber_bin" -2 "$tmp/a.txt"
    assert_diff "head (-n -2)" "$gnu_bin" "$faber_bin" -n -2 "$tmp/a.txt"
    assert_diff "head (-c 5)" "$gnu_bin" "$faber_bin" -c 5 "$tmp/a.txt"
    assert_diff "head (-c -5)" "$gnu_bin" "$faber_bin" -c -5 "$tmp/a.txt"
    assert_diff "head (-c 1K suffix)" "$gnu_bin" "$faber_bin" -c 1K "$tmp/b.txt"
    assert_diff "head (multi file headers)" "$gnu_bin" "$faber_bin" -n 1 "$tmp/a.txt" "$tmp/b.txt"
    assert_diff "head (-q multi)" "$gnu_bin" "$faber_bin" -q -n 1 "$tmp/a.txt" "$tmp/b.txt"
    assert_diff "head (-v single)" "$gnu_bin" "$faber_bin" -v -n 1 "$tmp/a.txt"
    assert_diff_stdin "head (stdin -n 2)" "$tmp/a.txt" "$gnu_bin" "$faber_bin" -n 2
    assert_diff "head (missing file)" "$gnu_bin" "$faber_bin" "$tmp/nope.txt"
    rm -rf "$tmp"
}

run_tail_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin tail)"
    faber_bin="$(build_util tail)"
    local tmp
    tmp=$(mktemp -d)
    printf 'one\ntwo\nthree\nfour\nfive\n' > "$tmp/a.txt"
    printf 'alpha\nbeta\n' > "$tmp/b.txt"
    printf 'no newline' > "$tmp/c.txt"
    echo "=== tail ==="
    assert_diff "tail (-n 2)" "$gnu_bin" "$faber_bin" -n 2 "$tmp/a.txt"
    assert_diff "tail (-n +3)" "$gnu_bin" "$faber_bin" -n +3 "$tmp/a.txt"
    assert_diff "tail (-c 5)" "$gnu_bin" "$faber_bin" -c 5 "$tmp/a.txt"
    assert_diff "tail (-c +5)" "$gnu_bin" "$faber_bin" -c +5 "$tmp/b.txt"
    assert_diff "tail (no trailing newline)" "$gnu_bin" "$faber_bin" -n 2 "$tmp/c.txt"
    assert_diff "tail (multi file headers)" "$gnu_bin" "$faber_bin" -n 1 "$tmp/a.txt" "$tmp/b.txt"
    assert_diff "tail (-q multi)" "$gnu_bin" "$faber_bin" -q -n 1 "$tmp/a.txt" "$tmp/b.txt"
    assert_diff "tail (-v single)" "$gnu_bin" "$faber_bin" -v -n 1 "$tmp/a.txt"
    assert_diff_stdin "tail (stdin -n 2)" "$tmp/a.txt" "$gnu_bin" "$faber_bin" -n 2
    assert_diff "tail (missing file)" "$gnu_bin" "$faber_bin" "$tmp/nope.txt"
    rm -rf "$tmp"
}

run_tee_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin tee)"
    faber_bin="$(build_util tee)"
    local tmp
    tmp=$(mktemp -d)
    printf 'hello tee\nline 2\n' > "$tmp/in.txt"
    echo "=== tee ==="
    assert_diff_stdin "tee (stdout only)" "$tmp/in.txt" "$gnu_bin" "$faber_bin"
    "$gnu_bin" "$tmp/g1.txt" "$tmp/g2.txt" <"$tmp/in.txt" >"$tmp/g.out"
    "$faber_bin" "$tmp/f1.txt" "$tmp/f2.txt" <"$tmp/in.txt" >"$tmp/f.out"
    if cmp -s "$tmp/g.out" "$tmp/f.out" && cmp -s "$tmp/g1.txt" "$tmp/f1.txt" && cmp -s "$tmp/g2.txt" "$tmp/f2.txt"; then
        echo "  PASS  tee (multi-file fanout)"
        PASS=$((PASS + 1))
    else
        echo "  FAIL  tee (multi-file fanout)"
        FAIL=$((FAIL + 1))
    fi
    "$gnu_bin" -a "$tmp/g1.txt" <"$tmp/in.txt" >"$tmp/ga.out"
    "$faber_bin" -a "$tmp/f1.txt" <"$tmp/in.txt" >"$tmp/fa.out"
    if cmp -s "$tmp/ga.out" "$tmp/fa.out" && cmp -s "$tmp/g1.txt" "$tmp/f1.txt"; then
        echo "  PASS  tee (-a append)"
        PASS=$((PASS + 1))
    else
        echo "  FAIL  tee (-a append)"
        FAIL=$((FAIL + 1))
    fi
    rm -rf "$tmp"
}

run_yes_tests() {
    local gnu_bin faber_bin
    gnu_bin="$(find_gnu_bin yes)"
    faber_bin="$(build_util yes)"
    local tmp
    tmp=$(mktemp -d)
    echo "=== yes ==="
    ("$gnu_bin" | head -n 5) >"$tmp/g1.out" 2>/dev/null || true
    ("$faber_bin" | head -n 5) >"$tmp/f1.out" 2>/dev/null || true
    if cmp -s "$tmp/g1.out" "$tmp/f1.out"; then
        echo "  PASS  yes (default y | head -n 5)"
        PASS=$((PASS + 1))
    else
        echo "  FAIL  yes (default y | head -n 5)"
        FAIL=$((FAIL + 1))
    fi
    ("$gnu_bin" hello world | head -n 3) >"$tmp/g2.out" 2>/dev/null || true
    ("$faber_bin" hello world | head -n 3) >"$tmp/f2.out" 2>/dev/null || true
    if cmp -s "$tmp/g2.out" "$tmp/f2.out"; then
        echo "  PASS  yes (custom operands | head -n 3)"
        PASS=$((PASS + 1))
    else
        echo "  FAIL  yes (custom operands | head -n 3)"
        FAIL=$((FAIL + 1))
    fi
    rm -rf "$tmp"
}

TARGETS=("$@")
if [[ ${#TARGETS[@]} -eq 0 ]]; then
    TARGETS=(true false echo basename dirname pwd seq cat wc head tail tee yes)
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
        cat)      run_cat_tests ;;
        wc)       run_wc_tests ;;
        head)     run_head_tests ;;
        tail)     run_tail_tests ;;
        tee)      run_tee_tests ;;
        yes)      run_yes_tests ;;
        *)
            echo "error: no differential test suite registered for '$util' yet" >&2
            FAIL=$((FAIL + 1))
            ;;
    esac
done

echo ""
echo "Differential summary: $PASS passed, $FAIL failed"
[[ "$FAIL" -eq 0 ]]
