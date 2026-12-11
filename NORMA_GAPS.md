# Norma & Compiler Gaps Log

This document tracks missing `norma:*` standard-library primitives, runtime behaviors, or compiler/emitter limitations discovered while implementing `faberlang/coreutils` in pure Faber.

At the end of each implementation phase, entries here are reviewed and filed as standalone issues against `faberlang/faber`.

## Entry Template

```markdown
### [GAP-NNN] Short descriptive title
- **Phase:** Phase 1 (Wave 1C)
- **Area:** `norma:fs` / `norma:console` / `norma:process` / emitter (`rust`, `c`, `clif`)
- **Affected utilities:** `cat`, `wc`, ...
- **Observed behavior:** What currently fails or is unavailable in Faber `1.35.0`.
- **Needed capability:** Minimal API signature or runtime guarantee required.
- **Upstream issue:** _pending_
```

## Phase 1 Gaps

### [GAP-001] No binary append primitive (`norma:fs.append_bytes`) or streaming file handles
- **Phase:** Phase 1 (Wave 1C)
- **Area:** `norma:fs`
- **Affected utilities:** `tee` (`-a` / `--append`)
- **Observed behavior:** `norma:fs` exposes `append(path, string)` for UTF-8 text and `write_bytes(path, list<b8>)` for overwriting binary data, but has no `append_bytes(path, list<b8>)` or open streaming file writer. Currently `tee -a` must read existing file bytes, concatenate, and rewrite, which is non-atomic and cannot stream into FIFOs or non-seekable paths.
- **Needed capability:** `fs.append_bytes(string path, list<b8> data) → void ⇥ fault.IoFault` (and/or an open writable `File` stream handle with `O_APPEND`).
- **Upstream issue:** _pending_

### [GAP-002] No POSIX signal disposition control (`SIGINT` / `SIGPIPE`)
- **Phase:** Phase 1 (Wave 1C)
- **Area:** `norma:process`
- **Affected utilities:** `tee` (`-i` / `--ignore-interrupts`), `yes` (`SIGPIPE` / `EPIPE` handling)
- **Observed behavior:** `norma:process` provides no API to ignore `SIGINT` or configure `SIGPIPE` disposition. `tee -i` accepts the flag as a no-op, and `yes` relies on default OS `SIGPIPE` termination or `IoFault` recovery from `console.write_bytes`.
- **Needed capability:** Signal disposition control (e.g., `process.ignore_signal("SIGINT")`) and deterministic `IoFault` broken-pipe reporting on stdout writes.
- **Upstream issue:** _pending_

### [GAP-003] No streaming file descriptor or watch/poll primitive for `tail -f`
- **Phase:** Phase 1 (Wave 1C)
- **Area:** `norma:fs` / `norma:time`
- **Affected utilities:** `tail` (`-f`, `--follow`, `-F`)
- **Observed behavior:** `norma:fs` offers whole-file and range reads by path (`read_bytes`, `read_range`), but no persistent open file handle (`seek`/`read`) or filesystem watch/inotify primitive, so `tail -f` cannot hold an open descriptor across renames or stream appended bytes.
- **Needed capability:** Open `File` handle with `read`/`seek` plus a file-change watch or sleep/poll primitive.
- **Upstream issue:** _pending_

### [GAP-004] `console.write_bytes` raises `IoFault` on empty byte slices
- **Phase:** Phase 1 (Wave 1B / Wave 1C)
- **Area:** `norma:console`
- **Affected utilities:** `seq` (`-s ""`), `cat`, `head`, `tail`, `tee`
- **Observed behavior:** Calling `console.write_bytes` with a 0-length `list<b8>` raises `IoFault` instead of succeeding as a no-op. Utilities currently guard all stdout writes via `common:cli.write_bytes_safe`.
- **Needed capability:** `console.write_bytes([])` should succeed as a no-op matching POSIX `write(fd, buf, 0)`.
- **Upstream issue:** _pending_
