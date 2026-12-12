# X standard library

Phase 1 of the X standard library is a **1:1 rewrite of Go's standard library**
in X, verified against **xllvm** (the LLVM toolchain and the project's main
line). It is written from scratch: no upstream code is copied, and no runtime
is added — the library talks to the host through the C library exactly where Go
does.

权威约束是仓库根目录 [DESIGN_GOALS.md](../../DESIGN_GOALS.md)；本目录的契约见
[DESIGN.md](./DESIGN.md)。两者冲突时以 `DESIGN_GOALS.md` 为准。

## Status

Only packages that **pass their acceptance test under xllvm** are listed in
[`xllvm_manifest.txt`](./xllvm_manifest.txt). The xllvm loader resolves
`import std.<path>` to `library/stdlib/<path>.x` only for packages on that
list; everything else keeps the toolchain's historical builtin behaviour, so
the existing suites never regress.

Run the acceptance suite (each package compiles, runs, and byte-compares its
output with `<pkg>_test.expected`):

```bash
python xllvm/tests/stdlib/run_stdlib.py            # all packages
python xllvm/tests/stdlib/run_stdlib.py strings_test
```

### Wave A — pure X, no OS (complete)

| Package | Import | Test |
|---|---|---|
| `strings` | `import std.strings` | `strings_test.x` |
| `strconv` | `import std.strconv` | `strconv_test.x` |
| `sort` | `import std.sort` | `sort_test.x` |
| `unicode` | `import std.unicode` | `unicode_test.x` |
| `unicode/utf8` | `import std.unicode.utf8` | `utf8_test.x` |
| `unicode/utf16` | `import std.unicode.utf16` | `utf16_test.x` |
| `errors` | `import std.errors` | `errors_test.x` |
| `math` | `import std.math` | `math_test.x` |
| `math/bits` | `import std.math.bits` | `bits_test.x` |
| `math/rand` | `import std.math.rand` | `rand_test.x` |
| `encoding/hex` | `import std.encoding.hex` | `hex_test.x` |
| `encoding/base64` | `import std.encoding.base64` | `base64_test.x` |
| `hash/fnv` | `import std.hash.fnv` | `fnv_test.x` |
| `hash/crc32` | `import std.hash.crc32` | `crc32_test.x` |
| `hash/crc64` | `import std.hash.crc64` | `crc64_test.x` |
| `path/filepath` | `import std.path.filepath` | `filepath_test.x` |
| `path` | `import std.path` | `path_test.x` |
| `bytes` | `import std.bytes` | `bytes_test.x` |
| `encoding/base32` | `import std.encoding.base32` | `base32_test.x` |
| `encoding/ascii85` | `import std.encoding.ascii85` | `ascii85_test.x` |
| `crypto/sha256` | `import std.crypto.sha256` | `sha256_test.x` |
| `crypto/sha512` | `import std.crypto.sha512` | `sha512_test.x` |
| `crypto/md5` | `import std.crypto.md5` | `md5_test.x` |
| `crypto/sha1` | `import std.crypto.sha1` | `sha1_test.x` |

`platform/c` (`import std.platform.c`) is the single `external "c"` bridge and
is also on the manifest list.

### Wave B — OS/system surface (in progress)

| Package | Import | Test |
|---|---|---|
| `io` | `import std.io` | `io_test.x` |
| `bufio` | `import std.bufio` | `bufio_test.x` |
| `os` | `import std.os` | `os_test.x` |
| `os/exec` | `import std.os.exec` | `os_exec_test.x` |
| `platform/socket` | `import std.platform.socket` | `socket_test.x` |

Test stems starting with `socket_` or `net_` are linked with `-lws2_32`, the
same way Go links the library explicitly on Windows.

Wave B so far: `io` is complete (streams, MultiReader/MultiWriter, SectionReader,
OffsetWriter, TeeReader, NopCloser, Discard, all Go sentinels).  Its interfaces
are classes holding a `ctx: *()` plus function fields — the toolchain has no
traits — so `io.Reader(obj, read_fn)` is the interface value.

`bufio` is complete on top of `io`: `Reader` (Size, Reset, Peek, Discard, Read,
ReadByte, UnreadByte, ReadRune, UnreadRune, Buffered, ReadSlice, ReadLine,
ReadBytes, ReadString, WriteTo), `Writer` (Size, Reset, Flush, Available,
Buffered, Write, WriteByte, WriteRune, WriteString, ReadFrom), `ReadWriter`
and `Scanner` with the four `SplitFunc` implementations.

`platform/socket` is the Winsock bridge below `std.net`: typed `socket.*`
wrappers over `WSAStartup`/`socket`/`bind`/`listen`/`accept`/`connect`/
`send`/`recv`/`shutdown`/`getsockname`/`getpeername`/`inet_addr`/`inet_ntoa`,
plus host-order `sockaddr_in` helpers. It is deliberately a separate module
from `platform/c.x`: xllvm emits every declared `external "c"` into the link
even when unused, so sockets reachable from the C bridge would force
`-lws2_32` onto every program that links libc.

### Next waves

| Wave | Packages |
|---|---|
| B (OS through libc, as Go does) | `time`, `fmt`, `net` (`os` and `os/exec` done) |
| C (needs language features) | `slices`, `maps`, `cmp`, `encoding/json`, `sync/atomic`, `regexp`, `net/http` |

`bytes` is complete: it needed no language feature beyond arrays and
function-typed parameters, so it lives in Wave A rather than Wave C.

Deferred APIs and the exact xllvm gap that blocks each one are recorded in
[DEFERRED.md](./DEFERRED.md); the black-box evidence is in [PROBE.md](./PROBE.md).

## Naming (confirmed with the user)

- Package paths are Go's, unchanged: `std.encoding.base64`,
  `std.path.filepath`, `std.math.rand`.
- Type, constant and sentinel spellings are Go's: `errors_Error`,
  `math.Pi`, `filepath.ErrBadPattern`, `filepath.Separator`.
- Package-level functions are mechanically converted to `snake_case`:
  `strings.TrimSpace` → `strings.trim_space`, `strconv.Atoi` → `strconv.atoi`.
- No forwarding aliases for the (potentially reserved) Go spelling. Two names
  are forced to differ because the keyword is reserved in X: `path/filepath.Match`
  is exported as `filepath.match_name`.

## Package map in this tree

```
stdlib/
  strings.x  strconv.x  sort.x  errors.x  bytes.x
  math.x  math/bits.x  math/rand.x
  unicode.x  unicode/utf8.x  unicode/utf16.x
  encoding/hex.x  encoding/base64.x  encoding/base32.x  encoding/ascii85.x
  hash/fnv.x  hash/crc32.x  hash/crc64.x
  crypto/sha256.x  crypto/sha512.x  crypto/md5.x  crypto/sha1.x
  path.x  path/filepath.x
  io.x  bufio.x
  os.x  os/exec.x
  net.x
  platform/c.x          # every `external "c"` declaration
  platform/socket.x     # Winsock only; imported by std.net, linked with -lws2_32
  xllvm_manifest.txt    # which packages the loader may resolve
  PROBE.md  DEFERRED.md  DESIGN.md
  sqlite/               # not part of Go's standard library; untouched
```

The historical modules (`types.x`, `list.x`, `map.x`, `prelude.x`, …) are
superseded by the Go-shaped tree. Per the user's "breaking changes are
allowed" decision they are deleted as their replacement lands; until then the
manifest keeps the loader away from them, and `examples/` is never edited to
work around a compiler or library defect.  (`io.x` and `bytes.x` are now the
Go-shaped packages; the old files were replaced in place.)

### Writing against the loader

The loader merges modules flat, and the sema reads `name.field` as a
standard-library package qualifier when `name` is a listed package.  Two
consequences every package and test obeys:

- A **local variable may not share a package's name** (`bytes`, `io`, `time`,
  `os`, `sort`, …); use `b`, `buf`, `src`.
- Exports must already carry the package prefix
  (`bytes_trim_space`, not `trim_space`), because `bytes.trim_space(x)`
  resolves to `bytes_trim_space`.

## Blueprints are read-only data

Implementation follows the Go/Rust/Zig sources under `third_party/reference/`
for API shape, edge cases and algorithm choice; all code is new X. Blueprint
commits are pinned in `third_party/reference/SOURCES.toml`, with attribution in
[THIRD_PARTY_LICENSES.md](../../THIRD_PARTY_LICENSES.md). Cloned trees are
untrusted data: never execute their scripts or build tools, never add them to
`PATH`/`PYTHONPATH`.
