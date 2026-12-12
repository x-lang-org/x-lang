# X standard library design

This document is the contract for `library/stdlib`. `DESIGN_GOALS.md` is still
constitutional and wins any conflict; the section **Platform layer** below
records the one deliberate deviation (§12 "对外不暴露 `external \"c\"`").

## Blueprints

The library is designed from scratch, module by module, using the upstream
standard libraries in `third_party/reference/` as read-only API blueprints:

| Source | Where it leads |
|---|---|
| Go `strings`, `bytes`, `strconv`, `sort`, `unicode`, `unicode/utf8`, `errors` | `strings`, `bytes`, `strconv`, `sort`, `unicode`, `unicode/utf8`, `errors` |
| Go `encoding/json`, `encoding/base64`, `encoding/hex`, `hash/fnv` | `encoding/*`, `hash/fnv` |
| Go `path/filepath`, `path` | `path/filepath` |
| Go `os`, `io`, `bufio`, `fmt`, `time`, `os/exec`, `net` | same package paths (Wave B) |
| Go `slices`, `maps`, `cmp`, `regexp`, `net/http`, `sync/atomic` | same package paths (Wave C, mostly deferred) |
| Go `math`, `math/rand` | `math`, `math/rand` |
| Rust `core::option`, `core::result`, `core::str`, `alloc::vec` | gap-filling where Go has no equivalent |
| Zig `std.sort`, `std.mem`, `std.Random`, `std.fmt` | algorithms where Go's shape does not fit X |

Each module header records the exact upstream file + commit it follows and the
deliberate deviations. **No upstream code is copied**; blueprints are consulted
for API shape, edge cases and algorithm choice, and every implementation is
written in X.

Refresh the blueprints with:

```bash
tools/fetch-stdlib-references.sh            # all trees
tools/fetch-stdlib-references.sh go rust    # selected trees
```

Commits are pinned in `third_party/reference/SOURCES.toml`; licenses and
attribution are in `THIRD_PARTY_LICENSES.md`. Cloned trees are **untrusted
data**: never execute their scripts or build tools, never add them to
`PATH`/`PYTHONPATH`, and never run an interpreter from inside a clone.

## Module header template

Every `.x` module starts with:

```x
// Source: golang/go @ <sha> src/strings/strings.go
// Also: rust-lang/rust @ <sha> library/core/src/str/mod.rs
// API map: Go strings.TrimSpace -> trim, Rust str::split_whitespace -> split_whitespace
// Deviations: UTF-8 only; indices are code points; no regular expressions
```

## Naming and errors (phase 1)

Confirmed with the user: the package tree and type spellings follow Go
exactly, and package-level functions are mechanically converted to
`snake_case`.

- Import paths are Go's: `import std.path.filepath`, `import std.encoding.base64`.
- Types, constants and sentinels keep Go's spelling: `math.Pi`,
  `filepath.Separator`, `filepath.ErrBadPattern`, `errors_Error`.
- Functions are `snake_case`: `strings.TrimSpace` → `strings.trim_space`,
  `strconv.Atoi` → `strconv.atoi`, `filepath.ToSlash` → `filepath.to_slash`.
  No forwarding aliases for the CamelCase originals.
- Keyword collisions are the only departures, and each is documented in the
  package header and `DEFERRED.md` (`filepath.Match` → `filepath.match_name`,
  because `match` is reserved).
- Where X cannot express Go's signature, the shape is recorded in the header:
  `(T, error)` becomes a result class with a nullable `err`; variadic
  parameters become `[T]` arrays; `[]byte` becomes `[integer]` with explicit
  offsets.
- Failures never abort the process: no `panic` (xllvm has none), so invalid
  input returns the error value instead.

## Ownership

- Public functions document `borrows` / `consumes` / `returns owned` in a doc
  comment; the compiler's Perceus analysis relies on it.
- No public API exposes `any`, `x_list_*`, `x_map_*`, or the `XValue`
  representation. Those live behind `std.platform` or the runtime.

## Platform layer (deviation from DESIGN_GOALS §12)

DESIGN_GOALS §12 requires that the standard library expose **no**
`external "c"`: system capability should be declared as `external "rt"` and
resolved per target. The `external "rt"` ABI is not plumbed through the
compiler yet (the ABI string is dropped in `x-lir`).

For this round:

1. All `external "c"` declarations live **only** in `std.platform.c`
   (`stdlib/platform/c.x`), today a single module; the file/env/process/time/
   net split happens if and when the declaration count justifies it.
2. Public modules may not declare externs and may not re-export the platform
   module.
3. When `external "rt"` lands, only `stdlib/platform/c.x` changes to
   `external "rt"`; public modules are untouched.
4. Return conventions are normalised: CRT/libc calls keep their C meaning
   (`fopen` returns a `FILE*` or null, `fclose` returns 0 on success), while
   every Win32 `BOOL` API is wrapped so that **0 means success and -1 means
   failure**, matching `errno`-style callers.
5. Any C `int` return is declared `-> c_int` and cast to `integer` at the
   wrapper boundary; the exported wrapper always returns `integer`. This keeps
   the platform ABI in one file and away from package code.

This is a documented, temporary deviation; the intent and the end state match
DESIGN_GOALS.

## Layout (phase 1: Go-shaped tree)

Phase 1 rewrites the library as a 1:1 Go package tree verified under xllvm;
see [README.md](./README.md) for the wave plan and
[`xllvm_manifest.txt`](./xllvm_manifest.txt) for the packages the loader is
allowed to resolve. `std.a.b` maps to `stdlib/a/b.x`:

```
stdlib/
  strings.x  strconv.x  sort.x  errors.x
  math.x  math/rand.x
  unicode.x  unicode/utf8.x
  encoding/hex.x  encoding/base64.x
  hash/fnv.x  path/filepath.x
  io.x  bufio.x  os.x  os/exec.x  time.x  fmt.x  net.x
  platform/c.x          # all `external "c"` declarations
  xllvm_manifest.txt    # package allow-list for the xllvm loader
  sqlite/               # standalone package, outside Go's stdlib
```

The historical modules (`prelude.x`, `types.x`, `list.x`, `map.x`, `io.x`,
`fs.x`, `process.x`, `time.x`, `encoding.x`, `hash.x`, `error.x`, `net.x`, …)
are superseded by this tree. The user approved breaking the old compatibility
surface, so they are removed as their Go counterpart is verified; the same
applies to the frozen names listed below.

## Compatibility surface

Phase 1 explicitly **breaks** the old compatibility surface (user decision:
"breaking changes are allowed"). The old prelude helpers (`read_line`,
`array_filled_*`), `std.map`'s `Map()/put/get`, `std.error`'s builder, and
`import std::X::*` are not part of the new tree and are not restored as shims.
The Rust CLI (`x run`) and the interpreter's stdlib integration tests are not
acceptance gates for this phase; xllvm is.

What must keep working unchanged: `examples/` is user-owned and is never edited
to accommodate a library or compiler defect — a broken example is fixed in the
toolchain or the library instead.

## Runtime primitives

Phase 1 adds **no** runtime: `library/runtime` and `library/libx` must not grow
for the standard library. OS capability is reached through `std.platform.c`
(libc), the same way Go's own packages reach the kernel, and everything else is
pure X. A primitive is added to the runtime only in a later phase, when a
capability has no C-library route.
