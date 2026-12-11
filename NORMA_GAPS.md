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

_No confirmed gaps logged during initial scaffold. Phase 1C (streams, raw byte I/O, signals, and append modes) will populate this section._
