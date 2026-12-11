# faberlang/coreutils

Standalone GNU coreutils implementations written in [Faber](https://faberlang.org), targeting **POSIX.1-2024 + GNU coreutils 9.x** compatibility.

Each utility is an independent Faber package grouped under `gnu/` (for example `gnu/true`, `gnu/cat`), built either as a standalone native binary via Cranelift (`faber build gnu/true -t clif`) or run directly on the Cranelift JIT (`faber run gnu/true`), and cross-verified across compiler targets with `faber corpus`.

## Architecture

- **Pure Faber:** Utilities use only the embedded `norma:*` standard library and the small shared `common` package. Missing `norma` or compiler capabilities are logged in [`NORMA_GAPS.md`](NORMA_GAPS.md) and filed upstream against `faberlang/faber` rather than worked around with FFI shims.
- **Per-package layout:** Shared helpers live in `common/`; GNU utilities live in `gnu/<util>/` with:
  - `faber.toml` — standalone binary manifest (`library_home = "../.."` to resolve `common:*`).
  - `src/lib.fab` — `+++ toml`, `+++ latex explain` (exact compatibility spec & flag matrix), `+++ faber` (importable library), `+++ faber test` (inline unit tests), and `+++ text stdout` (deterministic corpus output).
  - `src/main.fab` — thin CLI entrypoint wiring OS `argv`, `stdin`/`stdout`/`stderr`, and exit codes into `lib`.
- **Dual verification:**
  1. `faber check`, `faber test`, and `faber corpus` verify library behavior and cross-target parity (Cranelift, Rust, C, etc.).
  2. `scripts/diff-test.sh` compares compiled standalone binaries directly against system GNU coreutils on stdout bytes, stderr, and exit codes.

## Quickstart

Requires `faber` (tested with `1.35.0`; see [faberlang.org/install.md](https://faberlang.org/install.md)).

```bash
# Check and test a package
faber check gnu/true
faber test gnu/true

# Run a package via Cranelift JIT
faber run gnu/true

# Build a standalone native binary
faber build gnu/true -t clif -o dist/true

# Verify deterministic corpus output (Cranelift JIT or another target)
faber corpus --library-home . gnu/true/src/lib.fab
faber corpus --library-home . --target rust gnu/true/src/lib.fab

# Run differential tests against GNU coreutils
./scripts/diff-test.sh true false
```

## Phase 1 Status

| Utility | Wave | Status | Notes |
| :--- | :--- | :--- | :--- |
| `common` | Foundation | Implemented | Shared CLI option helpers & error formatting |
| `gnu/true` | 1A | Implemented | `--help`, `--version`, exit `0` |
| `gnu/false` | 1A | Implemented | `--help`, `--version`, exit `1` |
| `gnu/echo` | 1A | Implemented | `-n`, `-e`, `-E`, escape sequences (`\c`, `\0NNN`, `\xHH`) |
| `gnu/basename` | 1B | Implemented | `-a`, `-s`, `-z`, POSIX path rules |
| `gnu/dirname` | 1B | Implemented | `-z`, multiple operands, POSIX path rules |
| `gnu/pwd` | 1B | Implemented | `-L`, `-P`, logical/physical cwd |
| `gnu/seq` | 1B | Implemented | `-s`, `-w`, `-f`, numeric ranges |
| `gnu/cat` | 1C | Implemented | Multi-file + stdin (`-`), `-n`, `-b`, `-s`, `-E`, `-T`, `-v`, `-A` |
| `gnu/wc` | 1C | Implemented | `-c`, `-m`, `-w`, `-l`, `-L`, totals |
| `gnu/head` | 1C | Implemented | `-n`, `-c`, negative counts, size suffixes, `-q`, `-v` |
| `gnu/tail` | 1C | Implemented | `-n`, `-c`, `+N` offsets (`-f` tracked in `NORMA_GAPS.md`) |
| `gnu/tee` | 1C | Implemented | `-a`, `-i`, multi-output fanout |
| `gnu/yes` | 1C | Implemented | Infinite output, `SIGPIPE`/`EPIPE` handling |

## License

Dual-licensed under MIT OR Apache-2.0, matching the rest of the Faber ecosystem.
