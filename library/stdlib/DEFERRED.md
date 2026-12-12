# Deferred Go API surface and the xllvm gaps behind it

Phase 1 implements the Go standard library 1:1 in X, verified against
**xllvm** only.  Every package either implements a Go symbol or records it
here.  Nothing is silently dropped: if a Go export is missing from a package
file, it appears in this document with the language/compiler gap that blocks
it, and the package header's `// deferred:` note names the same reason.

The gaps are all **xllvm/toolchain limitations**, not policy choices; each is
backed by a black-box probe recorded in `PROBE.md`.  None of them requires a
runtime (`library/runtime` / `libx` must not grow for Phase 1).

## Toolchain gaps (root causes)

| Gap | Probe evidence | What it blocks |
|---|---|---|
| No generics (`function f<T>(x: T)`) | "expected ':' after parameter name (found identifier 'T')" | `slices`, `maps`, `cmp`, generic `sort.Sort`/`sort.Slice`, `container/*`, generic `heap`, `maps`-based json decoding |
| No tuples / multi-return | "expected ')' (found ',' ',')" | every `(T, error)` and `(T, bool)` API becomes a result class; `fmt` multi-value verbs |
| No `any` / interfaces / traits | "unsupported cast", "argument type mismatch" | `errors.As`, `fmt` varargs, `encoding/json` on arbitrary values, `sort.Interface`, `io.Reader`/`io.Writer` as interfaces |
| No `float32` type or cast | "unsupported cast" | `math.Float32bits`/`Float32frombits`, `math` *32 limit helpers, native float32 throughout `math/rand` |
| No `[]byte` / slicing | `a[lo:hi]` → "expected ']' after index" | Go's in-place slice APIs (`bytes.Buffer`, `Append*`, `Encode(dst, src)` taking a subslice), stream copies |
| No `\x` hex escapes | `"\xd4"` parses as the four characters `xd4` | raw-byte string literals; tests use `[integer]` byte tables instead |
| No `character` cast from integer | `(1 as character as string)` → "unsupported cast" | building byte strings by cast; use `calloc` + `memset` |
| String ordering `<`/`<=`/`>`/`>=` lowers to `x_str_eq` | `"a" < "b"` and `"b" < "a"` both true | every ordering comparison in `sort`, `strings`, `path/filepath`, `strconv` uses a byte comparator |
| `boolean !=` fails LLVM verification | `icmp ne` on `i1` with an `i64` expectation | comparisons written as `if a { b } else { !b }` where needed |
| No lambdas / closures | parser rejects `(x) -> expr` in expression position | `strings.Map`, `TrimFunc`, `FieldsFunc`, `sort.Slice` comparator argument, `regexp.ReplaceAllFunc` |
| No integer-literal `match` patterns | "expected a match pattern (found integer literal '5')" | dispatch tables written as `if`/`else if` chains |
| No enum `==` | `Color.Red == Color.Red` prints `false` | enum comparison via `match`, never `==` |
| No panic | — | `int63n(0)`, bad Zipf parameters, `sort` on invalid input return 0/null instead of panicking |
| Shared global generator needs synchronisation | no runtime in Phase 1 | `math/rand` package-level `Int`, `Float64`, `Seed`, `Read`, … |

## Per package

### strings
- `Builder`, `Reader` (need a byte-slice/`io` story; the builder pattern is
  inlined as a local class in `strconv`/`encoding/hex` until `bytes` lands).
- func-valued API: `IndexFunc`, `LastIndexFunc`, `TrimFunc`, `TrimLeftFunc`,
  `TrimRightFunc`, `FieldsFunc`, `Map`, `Title`, `ContainsFunc`, `CutFunc`.
- `ReplaceAll`/`Replace` exist; empty-old replacement is per byte, not per
  rune (UTF-8 aware replacement needs the rune walker).
- Case mapping is ASCII/Latin-1/Greek/Cyrillic (see `unicode`).

### strconv
- `AppendInt`, `AppendUint`, `AppendFloat`, `AppendQuote`, `AppendQuoteRune`,
  `AppendQuoteToASCII`, `AppendQuoteRuneToASCII` (need `[]byte`).
- `ParseComplex`, `FormatComplex`, `AppendComplex` (no complex type).
- `IsPrint` outside Latin-1 follows `std.unicode`, which has no full
  `RangeTable` tables yet: CJK and other non-ported scripts report
  non-printable.
- `Float32bits`/`Float32frombits` equivalents wait on `float32`.

### unicode / unicode/utf8
- The complete `RangeTable` data (`tables/*.go`) is not ported; coverage is
  ASCII, Latin-1, Greek, Cyrillic.  Missing: `Han`, `Hiragana`, `Katakana`,
  `Hangul`, `Arabic`, `Hebrew`, `Thai`, `Devanagari`, ….
- `SpecialCase`, `CaseRange`, `RangeTable`, `Is`, `In`, `Script`, table-valued
  exports (`Latin`, `Greek`, `Lu`, `Ll`, `Zs`, …).
- utf8 `[]byte` entry points: `DecodeRune`, `Valid`, `RuneCount`,
  `AppendRune` (the string forms are implemented; the decoders write the
  width through a `[integer]` out parameter because there are no tuples).

### unicode/utf16
Implemented in `unicode/utf16.x`; acceptance test
`xllvm/tests/stdlib/utf16_test.x` (all five tables of
`utf16_test.go`: TestRuneLen, encodeTests, decodeTests, decodeRuneTests,
surrogateTests).
- `[]rune` and `[]uint16` are `[integer]` arrays; UTF-16 units are masked to
  16 bits where Go converts implicitly.  `EncodeRune` returns
  `utf16_PairResult(r1, r2)` because X has no tuples.
- Nothing is deferred: the package is nine functions and they are all here.

### errors
- `As` (needs `any`).
- Custom error types with their own `Is`/`Unwrap` methods (no traits); only
  `errors_Error` chains are traversed.

### math
- `Float32bits`, `Float32frombits`, `MaxFloat32`, `SmallestNonzeroFloat32`,
  `float32` bit helpers.
- Bessel functions (`J0`, `J1`, `Jn`, `Y0`, `Y1`, `Yn`), `Gamma`'s sign
  variant, `Atanh`-style kernels Go ports itself where no libm symbol exists;
  the rest of the `math` surface maps onto libm through `std.platform.c`.

### math/bits
Implementation: `library/stdlib/math/bits.x` (`module std.math.bits`).
Acceptance test: `xllvm/tests/stdlib/bits_test.x` + `.expected` (255 lines).
- Nothing is deferred: all 43 Go exports are present — `UintSize`,
  `LeadingZeros{,8,16,32,64}`, `TrailingZeros{,8,16,32,64}`,
  `OnesCount{,8,16,32,64}`, `RotateLeft{,8,16,32,64}`, `Reverse{,8,16,32,64}`,
  `ReverseBytes{,16,32,64}`, `Len{,8,16,32,64}`, `Add{,32,64}`, `Sub{,32,64}`,
  `Mul{,32,64}`, `Div{,32,64}`, `Rem{,32,64}` — plus `DeBruijn32`/`DeBruijn64`.
- Shape changes forced by the toolchain, not omissions: Go's `(sum, carryOut)`,
  `(hi, lo)` and `(quo, rem)` tuples become `bits_AddResult` / `bits_DivResult`
  classes; `Div`'s panics (`y == 0`, `y <= hi`) become `ok == false`; `Rem`
  returns 0 for `y == 0` instead of panicking.
- The `uint`/`uint8`/`uint16`/`uint32`/`uint64` split is emulated on X's one
  64-bit signed integer: the narrow entry points mask to their width exactly
  where Go's implicit conversions truncate.
- `Div64` is Go's 128/64 division written as a restoring shift-and-subtract
  loop instead of the un32/un21 two-digit form (same quotient and remainder;
  verified against `TestMulDiv`, `TestMulDiv32`, `TestMulDiv64`, the
  `TestRem32`/`TestRem64` consistency loops and `TestRem64Overflow` including
  the 3968194946088682615 case).
- Go's generated byte tables (`pop8tab`, `ntz8tab`, `len8tab`, `rev8tab`) are
  computed by fixed loops (`bits_pop8`, `bits_ntz8`, `bits_len8`, `bits_rev8`)
  with the same values.

### math/rand
- Package-level generator and functions (`Seed`, `Int`, `Int63`, `Intn`,
  `Float64`, `Float32`, `ExpFloat64`, `NormFloat64`, `Perm`, `Shuffle`,
  `Read`, `Uint32`, `Uint64`) — need a synchronised shared generator.
- `New(src)` with a user-supplied `Source` (no traits).
- `Float32`, `ExpFloat64`, `NormFloat64` emulate float32 in software.

### sort
- `Interface`, `Sort`, `Stable`, `Reverse`, `IsSorted`, `Slice`,
  `SliceStable`, `SliceIsSorted`, `IntSlice`, `Float64Slice`, `StringSlice`
  (traits / generics / `any`).
- `Strings`/`Ints`/`Float64s` are heapsort implementations of the same
  contract (unstability is allowed by the contract; only the order of equal
  elements, never fixed by Go, could differ).
- `Find` returns `sort_FindResult` instead of `(int, bool)`.

### encoding/hex
- `NewEncoder`, `NewDecoder` (`io.Writer`/`io.Reader`), `Dumper`
  (`io.WriteCloser`).
- `Encode(dst, src)` / `Decode(dst, src)` take a destination offset instead
  of Go's `dst[0:]` subslice; the `Append*` forms return `[integer]`.

### encoding/base64
Written in `encoding/base64.x`; its acceptance test is
`xllvm/tests/stdlib/base64_test.x` (Go's pairs, encodingTests,
TestDecodeCorrupt, TestEncodedLen/DecodedLen, TestNewLineCharacters,
TestDecoderIssue7733/15656, TestDecoderRaw, TestBig).
- `NewEncoder` / `NewDecoder` (stream forms) need `io.Reader` / `io.Writer`;
  the buffered three-byte/four-byte state machine is deferred with them.
- `NewEncoding` / `WithPadding` do not panic on a malformed alphabet or a
  padding character that is inside the alphabet or above 0xFF: xllvm has no
  `panic`, so `base64_new_encoding` keeps the first occurrence of a duplicate
  byte and zero-pads a short alphabet.  `EncodedLen`'s overflow panic is
  likewise unreported.
- `CorruptInputError` is exposed as the integer `offset` field of the result
  classes (an `errors_Error` carries the text); Go's `errors.As` /
  `CorruptInputError(8)` type assertion has no counterpart without `any`.
- The `assemble32`/`assemble64` fast paths are omitted (pure optimization).

### hash/fnv
- `hash.Hash` / `hash.Hash32` / `hash.Hash64` interfaces (no traits).
- The six variants (`New32`, `New32a`, `New64`, `New64a`, `New128`,
  `New128a`) are implemented as the `fnv_Hash` class (`write`, `sum32`,
  `sum64`, `sum`, `append_binary`, `marshal_binary`, `unmarshal_binary`,
  `clone`).  The 128-bit variants carry two 64-bit limbs and serialize
  big-endian, matching Go's `sum128` byte layout.

### hash/crc64
- `hash.Hash64` interface, `Digest.MarshalBinary`/`AppendBinary`/
  `UnmarshalBinary`/`Clone` (Go 1.19+ serialization of the hash state;
  needs the `encoding.BinaryMarshaler` machinery).
- Implemented 1:1: `Size`, `ISO`, `ECMA`, `MakeTable`, `Update`, `Checksum`,
  `New` (`crc64.new_digest`), and the digest's `Write`/`Sum64`/`Sum`/
  `Reset`/`Size`/`BlockSize`.
- Checksums are unsigned 64-bit values carried in a signed `integer`;
  `crc64.u_lt` / `crc64.u_ge` compare them as unsigned, and printing goes
  through `strconv.format_uint`. The slicing-by-8 tables are not ported
  (the byte-at-a-time definition gives identical results).
- Test: `xllvm/tests/stdlib/crc64_test.x` — all 32 `TestGolden` rows for both
  polynomials, the published ISO/ECMA `"123456789"` check values, two
  table spot values per polynomial, incremental-vs-one-shot equality,
  big-endian `Sum`, and `Reset`/`Size`/`BlockSize`.

### bytes
Implemented in `bytes.x`; acceptance test `xllvm/tests/stdlib/bytes_test.x`
transcribes Go's `bytes_test.go`, `buffer_test.go` and `reader_test.go` tables
(Equal, Compare, Count, Contains*, Index*, LastIndex*, Split*, Fields(*),
Join, Repeat, Map, ToUpper/ToLower/ToTitle/Title, ToValidUTF8, Trim*, Runes,
Replace*, EqualFold, Cut*, Clone; Buffer write/read/peek/read-string/grow/
truncate/reset/read-from/write-to; Reader read/read-at/read-byte/read-rune/
unread/seek/write-to/reset).
- Go's `[]byte` is an `[integer]` array, one element per byte, and there are no
  slice headers: every function returns a fresh array, so Go's "shares the
  underlying array" clauses for `Split`/`Trim`/`Cut`/`Buffer.Bytes` are not
  observable.  `bytes.slice(b, from, to)` replaces `b[from:to]`;
  `bytes.from_string`/`bytes.to_string` replace the conversions.
- Multi-value returns are result classes: `bytes_CutResult` (`Cut`,
  `CutLast`, `CutPrefix`, `CutSuffix`), `bytes_RuneResult` (`ReadRune`),
  `bytes_StringResult` (`ReadString`); `(n, err)` pairs reuse `io_Result`,
  `io_ByteResult`, `io_BytesResult`, `io_CopyResult`, `io_SeekResult`.
  `io.ReaderAt` / `io.ByteReader` adapters are `bytes_reader_as_reader_at`
  and `bytes_reader_as_byte_reader`.
- No panics: `Buffer.Truncate` clamps an out-of-range `n`, `Buffer.Grow`
  clamps a negative `n`, `Repeat` returns empty for a non-positive count, and
  `Reader.Seek`/`ReadAt` return errors.  Go's panic messages are not
  reproduced.
- `ToUpperSpecial` / `ToLowerSpecial` / `ToTitleSpecial` need
  `unicode.SpecialCase` tables and are deferred.  `Append*` and `Copy` need
  in-place slice growth (deferred, as in Go's `bytes.Append*` family).
  `Buffer.AvailableBuffer` needs unsafe access to the buffer internals, and
  `iter.go` sequences need language-level iterators.
- `Trim`/`TrimLeft`/`TrimRight` take a `string` cutset exactly like Go and
  decode it to runes; the process-global foreign-function table is not
  involved.
- Unicode folding is limited by `unicode.to_upper`/`to_lower`, which cover
  ASCII, Latin-1, Latin Extended-A and the Greek/Cyrillic blocks; a fold pair
  outside those ranges compares unequal, as the test records for the Kelvin
  sign (`U+212A` vs `k`).
- A local variable may not be named after any std package (`bytes`, `time`,
  `io`, …): after the flattening merge the sema reads `name.field` as a
  package qualifier.  The tests therefore use `b`/`buf`/`src`.

### path/filepath
Implemented in `path/filepath.x`; acceptance test
`xllvm/tests/stdlib/filepath_test.x` transcribes Go's `filepath_path_test.go`
and `filepath_match_test.go` tables (Clean incl. the Windows table, IsLocal,
Localize, slashes, SplitList, Split, Join, Ext, Base, Dir, IsAbs, Rel,
VolumeName, Match, HasPrefix).
- `Abs`, `EvalSymlinks`, `Glob`, `Walk`, `WalkDir`, `SkipDir`, `SkipAll`,
  `WalkFunc` (they need `os.Getwd` / `os.Lstat` / `os.ReadDir` from Wave B and
  symlink resolution).
- `Match` is exported as **`match_name`** because `match` is a reserved word
  in xllvm, so `filepath.match(...)` does not parse.
- OS variant selection is at run time (`OS` environment variable through
  `std.platform.c.getenv_string`) instead of Go's build tags;
  `Separator`/`ListSeparator` are therefore globals, not constants.
- `is_local`'s Windows reserved-name check answers "reserved" for
  `NUL.txt`-style names with an extension without consulting
  `RtlIsDosDeviceName_U` (unreachable through the C bridge).  Go's Windows 11
  table does not cover that case, so this is a documented conservative
  answer, not a verified match.
- Multi-value returns are result classes (`filepath_StringResult`,
  `filepath_SplitResult`, `filepath_MatchResult`); `err` is null on success.
  `Join`/`SplitList` take `[string]` because X has no variadics.
- A NUL byte cannot exist in an X string, so Localize's NUL rejection cannot
  be exercised.

### io
Implemented in `io.x`; acceptance test `xllvm/tests/stdlib/io_test.x`
transcribes Go's `io_test.go` and `multi_test.go` tables (TestCopy,
TestCopyNegative, TestCopyBuffer(+Nil), TestCopyReadFrom, TestCopyWriteTo,
TestCopyPriority, TestCopyReadErrWriteErr, TestCopyN, TestCopyNEOF,
TestCopyNFromEndpoint, TestReadAtLeast (+data+EOF, +data+error), TestTeeReader,
TestSectionReader_ReadAt/Seek/Size/Max, TestCopyLargeWriter,
TestNopCloserWriterToForwarding, TestOffsetWriter_Seek/WriteAt/Write,
TestWriteAt_PositionPriorToBase, TestMultiReader, TestMultiReaderAsWriterTo,
TestMultiReaderCopy, TestMultiWriter(+_String, _StringCheckCall, Error, Copy),
plus Discard).
- **Interfaces without traits.** Every Go interface is an exported class
  holding `ctx: *()` plus function-typed fields (`io_Reader(ctx, read_fn)`,
  `io_Writer(ctx, write_fn)`, …).  Optional methods (`WriterTo`, `ReaderFrom`,
  `StringWriter`) are a boolean + function field that a concrete type sets
  after construction.  A Go method set (`ReadWriter`, `ReadCloser`, …) becomes
  a class composing the parts (`io_ReadWriter(reader, writer)`), or is absent
  where composition is meaningless without embedding.
- **`[]byte` windows.** Go's `p []byte` becomes `(buf: [integer], off, n)`;
  a caller that would pass `p[k:]` passes `off = k` instead.  Go's `make([]byte,
  n)` is `zeroes` in the test; the library never allocates a subslice.
- **Multi-value returns are result classes**: `io_Result(n, err)`,
  `io_SeekResult(pos, err)`, `io_CopyResult(written, err)`,
  `io_BytesResult(value, err)`, `io_ByteResult(value, err)`,
  `io_OuterResult(reader, off, n)`.  `err` is null on success.
- **Sentinels are values, not `errors.New` at each site**: `io.EOF`,
  `io.ErrShortWrite`, `io.ErrInvalidWrite`, `io.ErrShortBuffer`,
  `io.ErrUnexpectedEOF`, `io.ErrNoProgress`, `io.ErrWhence`, `io.ErrOffset`.
  Compare with `==` (identity); Go's `errors.Is` chains are not needed because
  `io` never wraps.
- **Deferred API.** `Pipe`/`PipeReader`/`PipeWriter`/`ErrClosedPipe` (needs
  goroutines, so `TestTeeReader`'s closed-pipe half is skipped); the
  `ByteScanner`/`RuneReader`/`RuneScanner` interfaces and `ReadRune`/`UnreadRune`
  (no rune scanners yet); `ReaderFrom`/`WriterTo` as *types* (they exist only as
  the optional-method fields); `Seeker`-composed types beyond `SectionReader`
  (Go's embedding rules have no counterpart).
- **`CopyBuffer` with a zero-length buffer** allocates Go's default 32768
  bytes rather than panicking (`buf` is `[]byte{}`; Go's nil case is the same
  code path).  `CopyN`'s negative count and `LimitedReader`'s negative N are
  honoured as Go's tests require (0 bytes, nil error).
- **`SectionReader.ReadAt`/`Seek`/`Size`/`Outer`** keep Go's exact arithmetic,
  including the `maxint64` overflow clamp in `new_section_reader`, so
  `TestSectionReader_Max` reproduces Go's result.
- **`OffsetWriter.Seek`** rejects `SeekEnd` with `ErrWhence`, exactly as Go's
  switch does (Go has no `SeekEnd` case), and `WriteAt` rejects a negative
  position with `ErrOffset`.
- `io_Discard` is a package global of type `io_Writer` (with `StringWriter`
  and `ReaderFrom` fields pre-set); Go's `Discard` is a `var`.
- The `-race`/allocation-observation tests (`TestMultiWriter_WriteStringSingleAlloc`,
  `TestMultiWriterSingleChainFlatten`) are not transcribed: they assert
  allocation counts and stack depth, which X has no way to observe.

### bufio
Implemented in `bufio.x`; acceptance test `xllvm/tests/stdlib/bufio_test.x`
transcribes Go's `bufio_test.go` and `scan_test.go` tables (TestReaderSimple,
TestReader, TestZeroReader, TestReadRune, TestUnreadRune, the six
NoUnread*After{Peek,Discard,WriteTo}, TestUnreadByte(+Multiple/Others),
TestUnreadRuneError/AfterEmptyRead/AtEOF, TestReadWriteRune,
TestWriteInvalidRune, TestWriter, TestWriteErrors, both idempotent-size
tests, TestWriteString(+StringWriter), TestBufferFull, TestPeek,
TestPeekThenUnreadRune, TestReadLine(+Newlines), TestLineTooLong,
TestReadAfterLines, TestReadEmptyBuffer, TestLinesAfterRead,
TestReadLineUnreadByte, TestReadLineNonNilLineOrError, TestReaderWriteTo
(+Errors), TestWriterReadFrom(+Errors/Counts/WhileFull/UntilEOF/ErrNoProgress/
WithBufferedData/MustSet- and -ReturnUnderlyingError), TestNegativeRead,
TestReaderClearError, TestReadZero, TestReaderReset, TestWriterReset,
TestReaderDiscard, TestReaderSize, TestWriterSize, TestPartialReadEOF;
TestSpace, TestScanByte, TestScanRune, TestScanWords, TestScanLongLines,
TestScanAfterError, TestScanLineTooLong, the four no-newline line cases,
TestSplitError, TestErrAtEOF, TestNonEOFWithEmptyRead, TestBadReader,
TestScanWordsExcessiveWhiteSpace, TestEmptyTokens, TestWithNoEmptyTokens,
TestDontLoopForever, TestBlankLines, TestEmptyLinesOK, TestHugeBuffer,
TestNegativeEOFReader, TestLargeReader).
- **`[]byte` is `[integer]` with an explicit window.** No slicing in xllvm, so
  every method that Go writes as `p[k:]` takes `(buf, off, n)` instead, and
  Peek/ReadSlice/ReadLine/ReadBytes/Scanner.Bytes return a *copy* rather than
  a slice aliasing the internal buffer.  Go's "valid until the next read"
  lifetime rule therefore does not apply here; the data stays valid.
- **Interface values are `(ctx, fn)` classes.** `io.Reader` / `io.Writer` are
  classes with a `ctx: *()` and function fields; `WriterTo` / `ReaderFrom` /
  `StringWriter` are `has_*` flags plus a function field set after
  construction.  bufio's `rd.(*Reader)` self-detection (NewReaderSize, Reset,
  WriteTo, ReadFrom) becomes "same ctx and same method function" equality,
  reproduced by `bufio.new_reader_size(bufio.new_reader(r), n)` returning the
  same object.
- **Panics become errors.** xllvm has no `panic`, so the four panic sites
  return package-private sentinel errors (`bufio_ErrNegativeRead`, `bufio_ErrNegativeWrite`,
  `bufio_ErrFillFullBuffer`, `bufio_ErrTooManyEmptyTokens`).  They are deliberately not exported — Go has
  no public names for them either — so a caller can only observe the message
  text; the tests check it with `check_err_text`.  "Buffer/Split after Scan"
  (Go's `errors.New`-wrapped panic) is silently ignored, as the stdlib does.
- **`SplitFunc` ABI.** It receives `(data, start, end, at_eof)` and returns a
  `bufio_SplitResult(advance, token, err)` with a copied token; `null` token
  means "none" and an empty array means "empty token", mirroring Go's
  nil-versus-empty `[]byte`.  Because there are no closures, the splitter
  state Go keeps in local variables lives in package globals in the test
  (`g_split_calls`, `g_num_splits`, `g_countdown`).
- **Deferred API:** `AvailableBuffer` (needs array capacity and `append`);
  `TestWriterAppend` and the benchmarks that use it.  `TestReadStringAllocs`
  asserts an allocation count.  The `-race` and allocation-observation
  benchmarks are not transcribed.
- **`TestZeroReader` and the 100-empty-read limits** use the same
  `maxConsecutiveEmptyReads = 100` counter as Go, so an endless `(0, nil)`
  reader terminates with `io.ErrNoProgress` rather than looping.
- **`TestSpace`** sweeps every code point 0..0x10FFFF exactly as Go does, but
  since `bufio.is_space` delegates to `unicode.is_space` (as Go's `IsSpace`
  delegates to `unicode.IsSpace`), the test compares the library against a
  literal copy of Go's `unicode.White_Space` range table (25 code points, held
  in the test file) rather than against the library's own table.

### os/exec
Implemented in `os/exec.x`; acceptance test
`xllvm/tests/stdlib/os_exec_test.x` (syscall's TestEscapeArg/makeCmdLine
tables, TestOutput/CombinedOutput/Run/ExitStatus/String/NoPath, lp_windows
lookPath cases).
- **Synchronous children only, by scope not by host limit.** Children start
  through the C runtime with `c.spawn` (`_spawnvp`, `_P_WAIT`), which is the
  right Phase 1 call: exit statuses come back directly, and `Start` returns
  only after the child exited.  Real stdin/stdout/stderr pipes **are
  possible** through Win32 `CreateProcessA` + `CreatePipe`, which link on the
  default line: a `SECURITY_ATTRIBUTES` class with `nLength=24` at offset 0,
  `lpSecurityDescriptor=null` at 8 and `bInheritHandle=1` at 16; then a
  `STARTUPINFOA` class of 8-byte fields where byte 7 (offset 56) carries
  `dwFlags` in its high half (`1099511627776` = `0x100 << 32`) and bytes 10/11/12
  (offsets 80/88/96) carry `hStdInput`/`hStdOutput`/`hStdError` (verified
  probe: `pipe=1 create=1 code=7 out=[kid-stdout]`).  They are not implemented
  now because the CRT path already covers the current API and the pipe API is
  out of scope; this is not a host limitation.  Other Win32 symbols that link
  on the default line and are usable later: `ReadFile`, `WriteFile`,
  `PeekNamedPipe`, `CreateHardLinkA`, `SetEnvironmentVariableA`,
  `GetEnvironmentVariableA`, `GetCurrentProcessId`, `CreateToolhelp32Snapshot`,
  `Process32First/Next`, `CloseHandle`.
- **Deferred API (scope, not blocked by the host):** `Stdin`;
  `StdinPipe`/`StdoutPipe`/`StderrPipe`; `ExtraFiles`/`SysProcAttr`;
  `Process.Kill`/`Signal`/`Release`/`Wait`; `CommandContext`/`Cancel`/
  `WaitDelay`; `Output` with a caller-supplied `Stdout` (no `panic`, so it
  returns `exec: Stdout already set`).
- `exec.command` does not call `look_path` (documented deviation); the
  `look_path` search order is current directory then PATH with PATHEXT, and
  Go's ErrDot / `NoDefaultCurrentDirectoryInExePath` logic is not reproduced.
- Capture uses 64 KiB CRT pipes drained after the synchronous wait, so a child
  writing more than 64 KiB to one stream blocks; callers keep child output
  small.
- Errors are classes (`exec_Error`, `exec_ExitError`) and
  `exec.is_exit_error` recognises the ExitError message shape
  (`"exit status "` + digits) because `errors_Error` cannot carry a class.

### os (partial, os agent)
- `Getppid` has no host call: `_getppid` does **not** link on Windows.
  Parent pid is obtainable via `CreateToolhelp32Snapshot` +
  `ProcessEntry32.th32ParentProcessID` at offset 32 of the 304-byte
  `TH32CS_SNAPPROCESS` entry (probe: `me=15752 parent=38472 name=[bash.exe]`).
- `Hostname`, `Executable`, `Truncate(path)`, `Readlink` need
  `c.hostname` / `c.executable` / `c.truncate` / `c.readlink`, which
  `platform/c.x` does not export (`GetComputerNameA`, `GetModuleFileNameA`
  and `_chsize_s` exist in the CRT/Win32 but are not wrapped).
- `SameFile` needs the volume serial and file index from
  `BY_HANDLE_FILE_INFORMATION`; `stat_windows.go` reads them there.
- `Chown`, `Getuid`, `Geteuid`, `Getgroups`, `Getpagesize` have no Windows
  equivalent in this runtime.
- `Link` (hard link) has no `CreateHardLinkA` wrapper; `Symlink` exists in
  `c.x`, but Go's link semantics and `Readlink` do not.
- `Clearenv` would have to walk and blank `environ`, which `c.x` does not
  expose; `Expand`/`ExpandEnv` need a `func(string) string` callback.
- `Process`, `StartProcess`, `FindProcess`, `Wait`, `Signal`, `Pipe`,
  `File.Stat`, `File.Truncate`, `File.Chown` and file deadlines need
  process handles, a poller or handle-based stat that this runtime lacks.

### path (dotted package `std.path`)
- Complete for Go's nine exports (`Base`, `Clean`, `Dir`, `Ext`, `IsAbs`,
  `Join`, `Match`, `Split`, `ErrBadPattern`); `Match` is exported as
  `path.match_name` (`match` is reserved in X).
- `Match`/`Split` return result classes (`path_MatchResult`,
  `path_SplitResult`); variadic `Join` takes `[string]`.
- `IsLocal` is a documented extension (Go's `src/path` has none; the Unix
  `filepathlite` rule is used because the package is slash-only).

### encoding/base32 and encoding/ascii85
- `NewEncoder`/`NewDecoder` and base32's `TestingDecoder` need `io.Reader`/
  `io.Writer` streams and are deferred until the io surface is used from
  encoding; the pure encode/decode surface is complete.
- Go's panic paths (bad alphabet, out-of-range padding, short destination)
  have no X equivalent; the headers document the precondition instead.
- No SWAR/vector fast paths: behavior identical, performance differs.

### crypto/sha256 and crypto/sha512
- All digest variants are implemented (`sha256`, `sha224`; `sha512`,
  `sha384`, `sha512_224`, `sha512_256`) with one-shots and streaming
  `Digest` classes.
- `MarshalBinary`/`AppendBinary`/`UnmarshalBinary`/`Clone` deferred: there
  is no binary-marshalling surface in the stdlib yet.
- Go's `hash.Hash` interface becomes a class, per the interface convention.

### crypto/md5 and crypto/sha1
- `md5` (`Size` 16, `BlockSize` 64, `New`, `Sum`, digest `Write`/`Sum`/`Reset`/
  `Size`/`BlockSize`) and `sha1` (20/64, same surface) are complete, including
  the 1,000,000-'a' vector.
- `Digest.Clone`, `MarshalBinary`/`AppendBinary`/`UnmarshalBinary` deferred for
  both: no binary-marshalling surface.  `sha1`'s `ConstantTimeSum` is
  implemented but is not a timing guarantee in X.
- `crypto.RegisterHash` and FIPS-mode enforcement have no X equivalent.

### Not yet started (later waves)
- `time`, `fmt` (Wave B, remaining; `io`, `bufio`, `os`, `os/exec` and `net`
  are in progress or done).
- `encoding/binary`, `hash/adler32`, `container/*`, `encoding/csv`,
  `encoding/base32`, `encoding/ascii85`, `path` and `crypto/*` are landed;
  the remaining pure-X items are `encoding/pem`, `mime`, `text/scanner`.
- `slices`, `maps`, `cmp`, `encoding/json` (Wave C; blocked on generics /
  `any`).
- `hash/crc32`, `hash/crc64`, `platform/socket`, `net`, `bytes` are done;
  `sync/atomic`, `regexp`, `net/http` remain.

## Packages whose old files are superseded

`library/stdlib/` still contains the historical modules (`encoding.x`,
`bytes.x`, `prelude.x`, …).  Per the plan they are deleted once their Go
counterpart is verified and listed in `xllvm_manifest.txt`; until then they
are untouched and the manifest keeps the loader away from them.
