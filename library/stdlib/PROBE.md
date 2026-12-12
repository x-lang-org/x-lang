# xllvm capability probe (black-box)

Phase 1 of the standard library is verified against **xllvm** only.  The
compiler source is off limits for stdlib work, so every capability claim
below was established by compiling and running small `.x` programs with the
released `xllvm` binary, never by reading the frontend.

Probe sources live outside the repository (they are throwaways); this file
records the conclusions that decide each package's API shape.

## Supported (verified)

| Capability | Evidence |
|---|---|
| Classes with fields/methods, `new`, `public let mutable` fields | probe `n1`; recursive `[Node]` field, `Node.count()` = 3 |
| User enums with a payload, `match` with binding | probe `s1`/`p2`; `enum Shape { Circle(float) Square(float) }` matched |
| Arrays `[T]` as reference values; `push`, `length()`, index read/write | probe `g1`; `let ys = xs` shares storage |
| Typed empty literal `[] as [T]` | probe `g1`; `[] as [string]` works |
| `while` / `loop` / `break` / `continue` / `for i in 0..n` | probes `g1`, `u1` |
| `for i in 0..n` over integers (exclusive range) | same |
| String indexing `s[i]` yields a byte value comparable to a char and `as integer`-castable | probe `h4`: `s[0] == 97` true, `(s[0] as integer) + 1` = 98 |
| String `+` concatenation (string + string, string + integer) | probes `g1`, `h2` |
| `string_length(s)`, `s.substring(a, b)` | probes `h2`, `g1` |
| `to_string(int)`, `to_string(float)`, `format_float(value, digits)`, `atoi`, `atof` | verified in earlier probe matrix |
| Bit ops `& | ^ ~ << >>`, truncating `%` and `/` for negatives | earlier matrix (`-7 % 3` = -1, `-7 / 3` = -2) |
| Function-type parameters `f: (integer) -> integer` and passing a top-level function | probe `f1` prints 42 |
| `external "c" function calloc(...) -> *()` and casting the result to `string` | probe `h2`; allocating a zeroed buffer, `string_length` = 0 before writes |
| `external "c"` declarations with pointer/`c_int`/`string`/`float` params | libx itself uses them |
| `const` values and top-level globals | earlier matrix |
| `import std.X` is accepted and ignored by the current frontend (prelude/runtime builtins) | source comment in the import resolver; tests import `std.io` with no source file present |

## Not supported (deferred, with the xllvm gap)

| Missing | Probe error | Consequence for the stdlib |
|---|---|---|
| Generic functions/classes (`function id<T>(x: T)`) | `expected ':' after parameter name (found identifier 'T')` | `slices`, `maps`, `cmp`, generic `sort.Sort`, `container/*` cannot be written generically |
| Tuple values `(a, b)` and destructuring | `expected ')' (found ',' ',')` | no multi-return; Go APIs that return `(T, error)` become either a named class or a pair of calls |
| Built-in `Some`/`None`/`Ok`/`Err` constructors | `unknown function 'Some'`, `undefined variable 'None'` | the stdlib defines its own `Maybe*`/`Result`-shaped enums per payload type |
| `any`-typed parameters | `unsupported cast`, `argument type mismatch` | no `fmt` varargs, no `encoding/json` on arbitrary values |
| String iteration `for c in "abc"` | prints garbage and does not terminate | all string loops are index loops `for i in 0..string_length(s)` |
| Integer literal `match` patterns | `expected a match pattern (found integer literal '5')` | dispatch tables use `if`/`else if` chains |
| Struct/record value types | only `class` | records are classes (pointer semantics, as X specifies for reference types) |
| `==` on enum values | `Color.Red == Color.Red` printed `false` | compare via `match`, not `==` |
| Mutation through `s[i] = value` on a `string` | crashed at run time (`exit 3`), even on a fresh `calloc` buffer | never mutate a string in place: build a new one with `calloc` + `memcpy` (probe `k2`), or concatenate. `x_sb_*` (string builder) is defined in `rust_builder.x` and is **not** part of `libx`, so it fails to link (probe `k1`) |
| String ordering `<`, `<=`, `>`, `>=` | all four lower to `call @x_str_eq` + negate, so any two unequal strings compare "less" (`"a" < "b"` and `"b" < "a"` are both true; `"a" <= "b"` true, `"b" <= "a"` true) | a byte-wise comparator is required: `sort.string_less` and the index loops in `strings`/`strconv` compare bytes with `<`/`>` on integers after masking with `& 0xFF`. `==` and `!=` on strings are correct |
| `boolean != boolean` | generated LLVM fails to verify (`'%t' defined with type 'i1' but expected 'i64'` on `icmp ne`) | compare booleans with `if a { b } else { !b }` (see `sort_test.x` `bool_same`), or `if !a` / `if a` directly |
| Float `!=` is an ordered comparison (`fcmp one`) | `math.nan() != math.nan()` prints `false` | `math.is_nan` tests the exponent/mantissa bits instead of `f != f`; any Go code relying on NaN != NaN must do the same |
| Lambda/closure syntax `(x) -> expr` | parser rejects it in expression position (`expected ')' ... found '->'`) | higher-order APIs take a named top-level function; "capturing" is done by reading/writing package-level globals (see `sort_test.x` `target`/`ge_target`) |
| `float32` as a type or cast target | `let b: float32 = x` → "initializer type mismatch"; `x as float32` → "unsupported cast" | float32 semantics (Go's Ziggurat tables and `Float32`) are emulated in software: `math/rand.x` rounds through `frexp`/`round_to_even`/`ldexp` (`rand_round32`), and tests print float32 values with `format_float(x, 'g', -1, 32)` |
| Cross-module class construction `pkg.Class(...)` | `pkg.rand_Rand(...)` → "unknown function 'rand_rand_Rand'" | the qualified form `pkg.Rand(...)` resolves to the flattened constructor, so classes are named without the package prefix (`class rand_Rand`, used as `rand.Rand(...)`); method calls on the value work normally |
| Cross-module method/field on a *returned* class from another module | probe: `helper.make().twice()` → "method call on a non-object value 'make'"; a bound local works | bind the result to a local first (`let x = helper.make()`), then call methods; this is what every stdlib test does |
| Trailing comma inside a multi-line array literal | `expected an expression (found ']' ']')` | table literals must not end with a comma before the closing `]` |
| `&` / `^` operands mixed with `==` without parentheses | `if n & (n - 1) == 0` emits `and i64 %x, %cmp_i1`, failing LLVM verification | parenthesise bitwise terms: `if (n & (n - 1)) == 0` |
| `\x` and `\u{...}` escapes in string literals | `"\xd4"` parses as the characters `xd4`; `"a\u{263A}b"` prints `au{263A}b` (length 9) — the backslash is dropped and the rest is literal | the only real escapes are `\n \t \r \" \\`; `\\` is a single backslash (probe dumped bytes `92 92 63 ...` for `"\\\\?\\C:\\a"`). Write non-ASCII text as literal UTF-8 in the source (see below), never as `\u{...}` |
| `as character as string` on an integer | `(1 as character as string)` → "unsupported cast" | write single bytes through a `calloc` buffer (`memset` + cast to `string`); `character` is not a castable scalar in xllvm |
| Slicing an array `a[lo:hi]` | `expected ']' after index (found ':' ':')` | array slices do not exist; pass an offset (`hex.encode(dst, off, src)`) or copy elements one by one |
| A local variable named like a stdlib package (e.g. `let c = ...`) | `c.value` → "unknown symbol in standard-library package 'value'" | the `pkg.Name` hook rewrites fields on *any* variable whose name is a loaded package; never name a local `c`, `hex`, `base64`, `strings`, … when it holds a class |
| `"text" + (a == b)` concatenation of a comparison | `println("eq=" + (1 == 1))` prints a ~10-digit garbage integer, not `true` | assign the comparison to a `boolean`-annotated local first (`let ok: boolean = 1 == 1`), then concatenate; `println(ok)` and `if ok` are fine unannotated. `sort_test.x`'s `bool_same` and the hex tests already follow this |
| `&&`/`||` see only 0/1 | `boolean != boolean` fails to verify (see above), and a chain like `a != null && b.value > 0` is fine | keep boolean subexpressions simple; store comparisons in locals before combining |
| `new` used as an identifier | `expected a parameter name (found 'new' 'new')` | `new` is a reserved word: never name a parameter/variable/function `new` (`filepath_replace_byte` uses `repl`) |
| `match` used as a member name | `expected a field name after '.' (found 'match' 'match')` | `match` is reserved, so a Go export named `Match` cannot be called as `pkg.match(...)`; it is exported as `filepath.match_name` |
| Booleans compared with `==` / `!=` | `if matched == negated` → LLVM verify error `'%tN' defined with type 'i1' but expected 'i64'` | a boolean comparison must be written as a branch: `if a { if !b { ... } } else { if b { ... } }`. Both package code and tests (`check_bool`, `check_localize`) spell it out; this is the same root cause as the `!=` row above, but it bites in tests too |
| Empty array literal as an element of a `[[T]]` literal | `initializer type mismatch`: `let a: [[string]] = [[], [""]]` and even `let x: [string] = []` inside the literal fail | build the table with `let x = [] as [[string]]` + `push`, or bind each empty element to a standalone typed local (`let e: [string] = []`) and reference it in the literal |
| Out-of-range writes to an array | `arr[i] = v` past `length()` reads/writes adjacent memory with no check (probe `arr.x`) | the lazybuf in `path/filepath` relies on index writes *within* a source-sized buffer; any growable buffer must `push` first and check `i < length()` |
| Top-level `let` initialised by an imported function | `let is_win: boolean = ...` at module scope, initialised from an imported call, compiles and runs | package-level host detection (`let filepath_host_os: string = c.getenv_string("OS", "")`) is fine; it is the only way to pick the OS variant without build tags |
| `\u{...}` in source vs literal UTF-8 | literal `"a☺b"` has length 5 and prints correctly; `"a\u{263A}b"` prints `au{263A}b` | write non-ASCII table data as literal UTF-8 characters; the filepath test's `com¹`-style rows were written that way |

## Wave B additions (io/streams)

These were probed while writing `io.x` (probes `wb1`–`wb4`, throwaway).

| Capability / limit | Evidence | Consequence |
|---|---|---|
| A class holding `ctx: *()` + a function-typed field can emulate an interface | `io.Reader(src as *(), src_read)`; `read` dispatches through the field | Go interfaces become classes with function fields; the concrete type is `ctx as T` inside its function |
| State written through `ctx as T` persists across calls | probe `g1`: `pos` advanced 4 bytes over two reads and was visible after | `*()` is an untyped pointer to the same object; no copy |
| A function-typed field can be assigned *after* construction | probe `h7`: `r.wf = src_seek` then `seek` worked | optional methods (`WriterTo`/`ReaderFrom`/`StringWriter`) are `has_x: boolean` + `x_fn` fields set post-`new` |
| Function-typed globals are not callable | `let f: ... ; f(...)` at module scope fails | every dispatch field lives in a class; `io_Discard` is a class-valued global, not a bare function |
| Two classes may reference each other regardless of declaration order | probes `h12`/`h13`; `io_Reader` warns about `io_Writer` before it exists | mutually recursive interface classes are fine in one file |
| `(*()) -> E` function type and returning `null` through it | probes `h8`/`h9`/`h14`: nested null returns compare correctly with `if e == null` | `io_Closer.close` is `(*()) -> errors_Error`; a null error round-trips |
| Arguments written in the parameter list of a member call are checked, but a *type* name is not usable in annotation position | `let list: [io.Reader] = ...` → `expected '{' (found '.' '.')`; `io.Reader(...)` in expression position works | spell stdlib class types by their flattened name (`io_Reader`) in annotations; the qualified form is call-only |
| A local named `c` collides with the `platform.c` package | `let c = ws_checker(); c.called` → "unknown symbol in standard-library package 'called'" | never name a local `c`; use `ck` (same rule as the Wave A row above, now confirmed for `platform.c` specifically) |
| `a == b` on arrays is pointer equality | probe `h3`: two equal-content arrays printed `57797508096` | compare byte arrays element-wise (`check_bytes`); never `==` |
| No array slicing (`a[1..3]`, `a[1:]`) | probe `h2` | Go's `p[o:]` becomes an explicit `(buf, off, n)` window or a `push` loop |
| Arrays are reference types across calls | probe `h4`: `fill(a,3)` then `a.push(5)` → length 4 | a test double that receives an array mutates the caller's — convenient for `(buf, off, n)` windows |
| No `character` cast for single-byte strings | `(sk.data[i] as character)` → "unsupported cast" | rebuild strings with `strings.from_bytes(bytes, 0, n)` |
| `println(bool expr)` prints an integer | probe `iot`: `res.err == null` printed `1030515713` | tests branch on booleans, or print via `bool_text`/`to_string` into a typed local |
| `import std.io` + builtin `read_line()` still work with the manifest `io` entry | `xllvm/tests/bg/*` and `run_tests.py` stay green after `io` is listed | the loader only reads the file for `std.io`; the builtin `read_line` survives |
| A result class member is accessed by its declared field names | `io_CopyResult.written` (not `.n`); `io_Result.n` | `Copy`/`CopyN` return `io_CopyResult(written, err)`, `Read` returns `io_Result(n, err)` |

## Wave B additions (bufio)

These were probed while writing `bufio.x` and `bufio_test.x` (probes `p3`,
`bufio_test` compile rounds).

| Capability / limit | Evidence | Consequence |
|---|---|---|
| Array literals and indexing of `[string]` work, and `strings.contains` on the result | probe `p3`: `[string]` literal, `words[0]` printed `def`, `strings.contains(...)` printed `true` | Go's `[]string` tables (segment lists, expected token lists) transcribe directly |
| Pointer identity of two class instances compares with `==` on the cast pointer | probe `p3`: `(a as *()) == (b as *())` printed `true` for the same object | bufio's Go-style `rd.(*Reader)` self-detection is `r.ctx == (this as *()) && r.read_fn == bufio_reader_read` |
| `bufio.new_reader_size(null, n)` and `bufio.new_writer(null)` work with a null interface | probe `p3`: sizes printed `1234` and `4096` | `TestReaderSize`/`TestWriterSize` pass `null` exactly as Go passes `nil` |
| A top-level `let mut g: bufio_Scanner = bufio.Scanner(null)` can be reassigned inside `main` | probe `p3`: reassigned, then `split(bufio.scan_lines)` and `scan()` worked | splitter state that Go keeps in closures lives in module globals in the tests |
| A method value can be taken into a local and called (`let g = this.fn; g(...)`) | probe set `h7`/`p3` | every interface dispatch goes through a local function value |
| A function value read out of an array index cannot be called directly | earlier probes (`arr[0](x)` rejected) | array-driven test tables dispatch through wrapper functions plus an integer `kind` |
| A `[C]` literal whose class has a multi-argument function field fails typecheck | earlier probe | interface-shaped doubles are built by `new` and then fields are assigned, not array literals |
| Booleans cannot be compared with `==`/`!=`; printing a bare boolean works | confirmed again in `p3`: `println(gs.err() == null)` printed `true` | every boolean assertion goes through `check_bool`/`check_flag`; `err == null` and `err == io.EOF` (object identity) are fine |
| String `==`/`!=` compare by content in xllvm | probe `se`: `("ab"+"c") == "abc"` → `true`, `let c = "abc"` vs `"abc"` → `true` | `check_text` may use `!=`; no byte-by-byte comparison needed for strings |
| A single-letter local `c` is parsed as the `platform.c` package qualifier | probe `p3`: `let c = bufio.new_reader_size(null, 1234)` → `unknown function 'c_size'`; renamed to `cr` fixed it | never name a local `c` in any file importing a std package |
| `strings.byte(s, i)` masks to 8 bits | `strings.x:73`: `(s[i] as integer) & 0xFF` | byte tables and `bytes_of` need no extra masking |
| `strings.fields` splits only on ASCII 32/9/10/11/12/13, not the Unicode space set | `strings.x` `fields` body | TestScanWords expectations are computed from `bufio.is_space`, not from `strings.fields` |
| Results classes expose their declared field names | `bufio_LineResult.line/is_prefix/err`, `bufio_RuneResult.rune/size/err`, `bufio_StringResult.value/err`, `bufio_SplitResult.advance/token/err` | tests read `res.line`, `res.rune`, `res.value`, `res.token` |
| Private (non-`export`) top-level sentinels are unreachable through `bufio.` | `bufio.x:115-118` have no `export` | negative-read/negative-write/fill/empty-token panics are checked by message text |

## Wave B additions (host ABI through `platform.c`)

These were probed while preparing `os`, `time`, `fmt`, `os/exec` and `net`
(probes `sym*`, `tab*`, `st*`, `tm*`, `io1`–`io4`; all throwaway).  Everything
here is a fact about the Windows host and the linkage, not about the frontend.

| Capability / limit | Evidence | Consequence |
|---|---|---|
| A C function returning `int` must be declared `-> c_int` | `_getpid()` declared `-> integer` returned `140732769593857`; the low 32 bits were the real pid. After `-> c_int`, `c.getpid()` returned `35216` | **every** libc function whose C prototype returns `int` is declared `-> c_int` in `platform/c.x` (24 declarations swept). Reading a 32-bit return through `integer` leaves the upper register bits undefined |
| The same is true for `int` parameters | `_fseeki64(stream, off, whence: c_int)` rejected an `integer` argument ("argument type mismatch"); passing a `c_int` to an `integer` parameter fails the same way | parameters and arguments must agree exactly: `c_int` at both ends, or `integer` at both ends and an `as c_int` cast at the call site |
| `_getpid`'s pid is a probe of that rule only | `strconv.itoa(c.getpid())` printed `40608`; `"pid ok=" + (c.getpid() > 0)` printed the garbage integer | the bad value was `string + boolean`, i.e. the known boolean-concat row above, not the pid |
| Every declared `external "c"` is emitted into the link even when unused | a probe declaring `WSAStartup`/`socket`/`connect` failed to link with undefined symbols although `main` never called them | adding a symbol to `platform/c.x` is a promise that it links on the default line; never declare a symbol "for later" |
| 64 libc/kernel32 symbols link on the default `zig cc` line | probes `sym1`–`sym4` built and ran: `fopen fdopen fclose fread fwrite fseek ftell fflush ferror feof fgets clearerr _stat64 fstat _fstat64 _access _chmod chmod _getcwd _chdir _mkdir _rmdir _unlink rename FindFirstFileA FindNextFileA FindClose GetTempPathA GetTempFileNameA time localtime gmtime mktime strftime gettimeofday clock_gettime timespec_get _time64 system _popen _pclose _spawnvp _pipe _dup2 open _open read write lseek _lseeki64 _putenv_s getenv GetCommandLineA GetEnvironmentStringsA GetCurrentProcessId _getpid GetLastError SetEnvironmentVariableA Sleep _close _umask _fullpath GetFullPathNameA _isatty _fileno _commit _chsize_s exit IsDebuggerPresent GetVersionExA _beginthreadex` | Wave B is implementable on the host C library exactly as Go does on Windows |
| `localtime_s`, `gmtime_s`, `localtime_r`, `gmtime_r`, `setenv`, `unsetenv` do not link | same probe run | `time`/`os` use `localtime`/`gmtime` (which return a pointer to a static `struct tm`, fine single-threaded) and `_putenv_s`; there is no thread-safe environment or broken-down-time call |
| Winsock links only when the driver is told to add the library | `--cc "zig cc -lws2_32"` builds and `WSAStartup` returns 0 at run time, but that is not the default build | `net` is addressing/parsing only; dial/listen return a documented "not implemented" error. This is recorded in `DEFERRED.md` |
| `_fseeki64`/`_ftelli64` are the 64-bit seek/tell pair | `c.fseek(f, 0, 2)` + `c.ftell(f)` returned a file length > 4 GiB-safe range and small offsets round-tripped | `os.File.Seek`/`bufio` use them; `fseek`/`ftell` return 32-bit `int` and are not wrapped |
| `struct _stat64` is 56 bytes: `st_dev`@0, `st_ino`@4, `st_mode`@6 (2 B), `st_nlink`@8, `st_uid`@10, `st_gid`@12, `st_rdev`@16, `st_size`@24, `st_atime`@32, `st_mtime`@40, `st_ctime`@48 | probe `st2`: `(f0 >> 48) & 0xFFFF` = `0x8000` for a regular file, `0x4000` for `.`; `f3` (low half) = size | `os.Stat` reads the mode with `(f0 >> 48) & 0xFFFF` and the size from the third 8-byte field; scratch space is a class of 7 `integer` fields |
| An instance of a class is a contiguous block of 8-byte fields usable as a C out-parameter | `_stat64(path, holder as *())` and `time(holder as *())` filled the fields; `memcpy(holder as *(), src, n)` works | every C `struct` out-parameter is a flat class; halves are read as `v & 0xFFFFFFFF` (low) and `(v >> 32) & 0xFFFFFFFF` (high) |
| `struct tm` is 36 bytes → 9 fields as above | probe `tm3`: `memcpy(Tm() as *(), c.gmtime(h as *()), 36)` then half reads printed `2026-12-12 04:56:44 wday=6 yday=345`; `c.mktime(l as *)` reproduced the epoch second exactly; `strftime(buf, 128, "%Y-%m-%dT%H:%M:%SZ", u as *)` printed `2026-12-12T04:56:44Z` | `time.Time` decodes via a 5-field class and re-encodes through `mktime` for `Parse` |
| A `*()` returned from C cannot be field-accessed or cast to a class | `let p = c.gmtime(h as *()); p.f0` → "field access on a non-class value 'f0'"; `p as Tm` is rejected too | copy the bytes into your own class first: `c.memcpy(u as *(), p, 36)`. This is the only route from a C struct pointer to typed fields |
| A class instance is accepted where a C function wants a `struct*` | `c.strftime(buf, n, fmt, u as *)` and `c.mktime(l as *)` both take the class directly | no extra conversion is needed once the bytes are in a class |
| `c.time(null)` returns the epoch second directly | probe `tm3`: `time=1797051404` | no holder is needed for `time`; `gmtime`/`localtime` do need a holder because their parameter is `*()` |
| `[integer]` arrays are **not** C buffers | probe: `fwrite(arr as *(), ...)` wrote field metadata, not elements | never memcpy a `[T]` array as `char*`; loops write bytes one at a time (`strings.from_bytes`) |
| Binary stdout is reachable | `_setmode(1, 0x8000)` + `fdopen(1, "wb")` + `fwrite` emitted a bare `\n`; ordinary `println` converts `\n` to CRLF on Windows (verified with `od -c`: `a \r \n b \r \n`) | `os.Stdout`/`fmt.Fprintf(os.Stdout)` keep the CRLF behaviour, as Go does on Windows. The test harness reads stdout and the `.expected` file in text mode, so both sides normalise `\r\n` to `\n`; expected files are stored LF-only |
| stdin is readable | `fdopen(0, "rb")` + `fread` read a piped line | `os.Stdin` is a `FILE*` over fd 0; tests run with `input=""` so it is at EOF |
| `GetCommandLineA()` is the raw command line and there is no argc/argv | `main(argc: integer, argv: *())` received `argc = 0` | `os.args()` parses `GetCommandLineA()` with Rust's `parse_lp_cmd_line` algorithm; that parser is exported as `os.parse_command_line` and table-tested |
| `LoadLibraryA`/`GetProcAddress` resolve but the result is not callable | `let f = p as (*(), integer) -> c_int` → "unsupported cast" | no runtime dynamic-call path; nothing in the stdlib may depend on one |
| `snprintf` cannot be called variadically | "wrong number of arguments in extern call 'snprintf'" even with extra arguments | there is no printf path into C; `fmt` builds output from `strconv` in X |
| `days_from_civil` reproduces the probe's times exactly | 1970-01-01→0, 2000-03-01→11017, 1900-01-01→-25567, 2026-12-12→20799, 1969-12-31→-1; `-1 / 400 = 0`, `-1 % 400 = -1` | `time`'s calendar arithmetic is pure X and host-independent; only the epoch reading and `Sleep` touch libc |
| A 2000-element `[Rep]` of class instances with `push` and field reads works | probe: sum printed `1999000` | large Go-style test tables are fine |
| `integer as string` is integer **formatting**, not a pointer reinterpretation | probe `l4`: `(buf as integer) as string` printed `1730262196768` (length 13); `((buf as integer) as *()) as string` printed `hi` | never write `addr as string`; always `(addr as *()) as string`. The same applies to `string as integer` -> use `as *()` on both ends |
| A class with one `integer` field is a usable `DWORD*` out-parameter | probe `l3`: `c.computer_name(buf, Holder(256) as *())` returned `1` and wrote `WIN`; an `integer`-sized `calloc` holder returned `1` with an empty string | Win32 `size` in/out parameters take a one-field class pointer |
| `GetEnvironmentStringsA` returns a double-NUL block of `NAME=VALUE` | probe `l3`: walking `off += strlen(chunk) + 1` printed `ACSetupSvcPort=23210` then `ANTHROPIC_BASE_URL=…` | `os.environ()` splits at the first `=`; the block must be freed with `c_free_environment_block` |
| `GetComputerNameA`/`GetUserNameA` return 1 on success, `GetModuleFileNameA` returns the path length | probe `l3`: `rc=1 name=WIN`; `rc=1 name=ixion`; `n=50 path=C:\…\l3.exe` | success tests are `rc == 1`; `os.hostname` reads the name only on success |
| `-Woverride-module` warnings on every build are normal | every successful compile prints two of them | not an error |
| `module` is a reserved word and cannot be a parameter name | `external "c" function GetModuleFileNameA(module: *(), …)` → `expected a parameter name (found 'module')` | it was renamed `hmod`; `match`/`new`/`module` are all reserved |
| A class instance cannot be cast straight to `integer`; go through `*()` | `d as integer` → "unsupported cast"; `(d as *()) as integer` works | pointer arithmetic on a class is `((d as *()) as integer) + off`, then `as *()` again |
| `FindFirstFileA`/`FindNextFileA` enumerate a directory | probe `dir`: handle non-null, then `.` (attr 16 = FILE_ATTRIBUTE_DIRECTORY), `..` (48), and the files (32); `FindNextFileA` returned 0 at the end and `FindClose` released it | `os.ReadDir` walks it; `cFileName` is at offset **44** of the find-data block, so a 40-`integer` scratch class covers the 320-byte structure |
| `FILE*` round trip: write, close, reopen, read, tell, eof | probe `f1`: `n=5 close=0`, `m=5 [hello]`, `tell=5`, `eof=1` | `os.File` can be a thin `FILE*` wrapper; `fclose` returns 0 on success |
| `_stat64` on a missing path returns -1; on a real file 0 | probe `f1`: `missing rc=-1`, `stat rc=0 mode=33206 size=5` | `os.Stat` tests `rc == 0`; 33206 is `0x81A6` = `S_IFREG | 0666` |
| `c.access(path, 0)` returns 0 when the file exists | probe `f1`: `access=0` | `os.Stat`/`exec.look_path` can use it as an existence test |
| `_pipe` + `_read`/`_write` + `_dup`/`_dup2` work for output capture | probe `pipe3` (`rc=0 rd=3 wr=4`, `write n=9`, `read m=9 [pipe-data]`) and `ex1` (`dup2(wr,1)` → `spawn` → `dup2(saved,1)` captured the child's `diverted`) | `os/exec` can implement `Output`/`CombinedOutput` by redirecting descriptor 1 around the spawn; restore before printing |
| `_spawnvp` needs a NULL-terminated array of **pointer values**, and a `*()` local cannot be the memcpy source | probe `sp13`: building the array from `(s as *())` copied the string bytes and crashed (exit 139); storing the pointer in a one-field `class Cell { p: *() }` and memcpying `k as *()` spawned correctly (`spawn rc=0`, output on stdout) | the argv builder must hold pointers in a class cell; this is a real trap and cost several probes |
| Comparing a `c_int` expression directly to `0` fails LLVM verification | `if CreateDirectoryA(p, null) != 0` → `'%t4' defined with type 'i32' but expected 'i64'`; `if (CreateDirectoryA(p, null) as integer) != 0` compiles | cast every `c_int` result to `integer` before comparing or concatenating. `(x == null) as integer` is also rejected ("unsupported cast") — boolean tests must be `if` branches |
| Win32 `BOOL` APIs return nonzero on success while CRT/libc APIs return 0 (`errno`-style) | probe `p6`: `CreateDirectoryA` → 1, `CopyFileA` → 1, `MoveFileExA` → 1, `DeleteFileA` → 1; `_unlink`/`_mkdir` → 0 | every Win32-backed wrapper in `platform/c.x` normalises to **0 = success, -1 = failure**, so callers never mix the two conventions |
| A file opened by the process cannot be deleted or its directory removed | probe `p6` second run: `c.delete_file` returned -1 and `c.remove_directory` failed while an unclosed `_open` descriptor still referenced the file; after closing it both succeeded | `os.RemoveAll`/`File.Close` must close every descriptor before deleting; a leaked handle looks like a permission error |
| A boolean value cannot be cast to an integer | `(cond) as integer` → "unsupported cast"; `let ok = raw != 0` then `if ok` works, but `strconv.itoa(ok)` is a type error | to turn a condition into a number, write the `if` out (`function bool_int(b: boolean) -> integer { if b { return 1 } return 0 }`), as the test files do |
| A `c_int` (C `int`) cannot be compared or concatenated without casting first | `if CreateDirectoryA(...) != 0` → LLVM verify error `'i32' vs 'i64'`; `strconv.itoa(c_int)` is "argument type mismatch" | always `X as integer` immediately at the call site when the result is a C `int` |
| `_get_osfhandle`, `_open`, `_lseeki64`, `_chsize_s`, `_commit`, `GetFileTime`, `_utime64`, `GetDriveTypeA`, `GetCurrentDirectoryA`, `SetCurrentDirectoryA`, `_fullpath`, `GetFileAttributesA`, `SetFileAttributesA`, `MoveFileExA`, `CopyFileA`, `CreateDirectoryA`, `RemoveDirectoryA`, `DeleteFileA`, `CreateSymbolicLinkA` all link | probe `l5` built and `p6` exercised them: mkdir/attr 16 (DIRECTORY), copy/move 0, `seek` to end = 3, `truncate`/`commit` 0, `filetime` ok, `drive` 3 (fixed) | `os` has the full Win32 file surface it needs without touching the compiler |

## Wave B additions (processes, Winsock, time zones)

These were probed while wiring `os`, `os/exec` and `net` (probes `sp*`, `cp*`,
`proc`, `env2`, `ppid5`, `tz7`, `ws2`, `tcp`; all throwaway).  Everything here
is a fact about the Windows host, not about the frontend.

| Capability / limit | Evidence | Consequence |
|---|---|---|
| A C `int` return must be declared `-> c_int`, and an `int` parameter must be `c_int` | repeated hit in `sp3`–`sp13` and `cp5`: `htons(port)` with an `integer` → "argument type mismatch in extern call 'htons'" | every `int`-shaped C signature uses `c_int` at both ends |
| A `c_int` value must be cast before comparing with an integer literal | `if prc == 0` → LLVM verify error `'%t35' defined with type 'i32' but expected 'i64'`; `if (prc as integer) == 0` compiles | write `(x as integer) == n` everywhere |
| `_getppid` does not link on Windows | `lld-link: undefined symbol: _getppid` | `os.Getppid` uses a toolhelp snapshot instead |
| Parent pid is readable through a toolhelp snapshot | probe `ppid5`: `CreateToolhelp32Snapshot(2, 0)` + `Process32First/Next` over a 304-byte entry, pid at offset 8, `th32ParentProcessID` at offset 32, exe name at offset 44 → `me=15752 parent=38472 name=[bash.exe]` | `os.Getppid`/`os.ParentName` are implementable; the three calls link on the default line |
| `_putenv_s` is the environment primitive that keeps every view in sync | probe `env2`: after `c.putenv(n, v)`, `getenv`, `GetEnvironmentVariableA` and the `GetEnvironmentStringsA` block all agree; `c.putenv(n, "")` removes the name from all three | `os.Setenv`/`os.Unsetenv` use `c.putenv` (`_putenv_s`), never Win32 `SetEnvironmentVariableA` |
| Win32 `SetEnvironmentVariableA` does **not** update the CRT environment | probe `env2`: `crt=[fromcrt]` after `SetEnvironmentVariableA(n, "fromwin")` while Win32 and the block both read `fromwin` | children started with `_spawnvp` would not inherit the change, so this API is not used for `os.Setenv` |
| `_spawnvp(mode 0 /* _P_WAIT */, program, argv)` works with a pointer array | probe `sp13`: `spawn rc=0` and the child's exit status is returned | `os/exec` starts children synchronously through `c.spawn` |
| The argv array must hold **pointer values**, and a `*()` local cannot be the `memcpy` source | probes `sp3`–`sp11` (exit 139): copying `(s as integer) as *()` copied the string *bytes*; the `Cell { p: *() }` pattern (`k.p = s as *(); c.memcpy(slot, k as *(), 8)`) fixed it | build the argv array from `Cell` instances, one per argument, NULL-terminated |
| `CreatePipe` gives anonymous pipe handles; `ReadFile`/`WriteFile` use them | probe `pip2`: `pipe ok=1 write ok=1 n=5 read=[win32]` | descriptor-level I/O is available through either the CRT or Win32 handles |
| `CreateProcessA` + `CreatePipe` **does** redirect a child's standard handles | probe `cp5`: `SECURITY_ATTRIBUTES` class (`nLength=24`@0, `lpSecurityDescriptor=null`@8, `bInheritHandle=1`@16); `STARTUPINFOA` class of 8-byte fields with `dwFlags=0x100` in offset 56's high half (`1099511627776`) and the write handle in offsets 80/88/96 → `pipe=1 create=1 code=7 out=[kid-stdout]` | asynchronous `StdoutPipe`-style capture is a scoping choice, not a host limit |
| The Win32 process/file set links on the default line | probe `proc`: `CreateProcessA`, `CreatePipe`, `ReadFile`, `WriteFile`, `PeekNamedPipe`, `CreateHardLinkA`, `SetEnvironmentVariableA`, `GetEnvironmentVariableA`, `GetCurrentProcessId`, `CreateToolhelp32Snapshot`, `Process32First/Next`, `CloseHandle` | all usable; reserved for later waves |
| `GetCurrentProcessId` equals `_getpid` | probe `proc`: `cpuid=13920 pid=13920` | either spelling is fine |
| `_tzset` links and `localtime` honours `TZ` at run time | probe `tz7`: epoch 1797051404 → default local `2026-12-12 12:56:44`, after `TZ=UTC` + `_tzset` → `04:56:44`, after `TZ=XXX-9` → `13:56:44` | `time.Local` is host-zone correct through `localtime`; `TZ` mutation is a test tool only, never done by the package |
| `GetTimeZoneInformation` links | probe `tz6`: `rc=0`, bias at offset 0 as signed 32-bit → `-480` (UTC+8), daylight bias at offset 168 → `4294967236` (−60) | a Windows-native offset is available but `localtime` is simpler |
| Winsock needs `-lws2_32`, and the driver's `--cc` replaces the whole link line | probe `ws2` without the flag: `lld-link: undefined symbol: WSACleanup`; with `--cc "zig cc -O2 -ffp-contract=off -lws2_32"` → `wsa=0 socket=… bind=0 listen=0` | `run_stdlib.py` appends `-lws2_32` for test stems starting with `net_` or `socket_`; manual builds must repeat the default driver verbatim |
| `--cc` takes one argument, so the whole command needs shell quoting | same probe | the harness passes `"--cc", "zig cc -O2 -ffp-contract=off -lws2_32"` as two argv items |
| Every declared `external "c"` is emitted into the link even when unused | the reason a sockets declaration cannot live in `platform/c.x`: any program importing it would demand `-lws2_32` | sockets live in `platform/socket.x`, imported only by `std.net` |
| Exports resolve under the **package** prefix, not the bare name | `socket.sock_startup()` → `unknown function 'socket_sock_startup'`; the module must export `socket_startup` for `socket.startup()` (same rule as `strings_trim_space` ← `strings.trim_space`) | every `platform/socket` wrapper is named `socket_<fn>` |
| Host-order `sockaddr_in` helpers need the port written network-order | probe `s1` first run: `connect=-1` because the port bytes were copied host-order; after `((port & 0xFF) << 8) \| ((port >> 8) & 0xFF)` → `connect=0`, full round trip | `set_addr`/`addr_port` do the 16-bit swap once, so callers stay host-order |
| The whole TCP lifecycle round-trips through `platform/socket` | probe `s1`, now `xllvm/tests/stdlib/socket_test.x`: `startup ok / bind ok / listen ok / bound-port yes / connect ok / accept yes / send 5 / recv 5 [hello] / shutdown ok / eof 0`, helpers `ip-string 127.0.0.1`, `parse-ip 3232235783`, `parse-bad -1`, `htons 513`, `cleanup ok` | the bridge is accepted; `net` builds transport on it instead of declaring its own externs |
| TCP loopback works end to end on one thread | probe `tcp`: `bind=0 listen=0 port=50373 connect=0 accept=… send=6 recv=6 [tcp-ok]`, client `recv=4 [pong]`, after `shutdown(cli,1)` the peer's `recv=0` | `net` listen/dial/read/write/close are testable sequentially |
| `LoadLibraryA`/`GetProcAddress` resolve but the result is not callable | probe `fp2`: cast to a function type → "unsupported cast", method on the holder → "unknown method" | no late binding; Winsock must be declared as real externs |
| A `[integer]` holder class works for 2- and 4-byte `memcpy` windows | probes `ws2`, `tz7`: `I64 { v: integer }` filled `sockaddr_in` fields and decoded `struct tm` halves | socket address and stat/tm decoding use the same class trick |

## Decisions driven by the probes

* Strings are byte strings, length is `string_length` (strlen), so `strings`
  and `strconv` are byte-oriented and UTF-8 aware only where the probe shows it
  is safe: `unicode/utf8` decodes with byte arithmetic.
* No generic package can compile; `sort` exposes `ints`/`float64s`/`strings`
  and their `search_*` helpers as monomorphic functions, and a generic
  `sort.sort` is listed in `DEFERRED.md`.
* `fmt` provides explicit-argument formatting (`sprintln_i64`, `sprintln_f64`,
  `sprintln_str`, ...) instead of Go's variadic `Println`/`Sprintf`.
* Error values are `error`-shaped classes plus an `errors` package; no
  `interface`/`error` dynamic type.
* A local variable may not be named after a std package (probe `p2`: a local
  `c` made `parts` unreadable as `unknown symbol in standard-library package
  'parts'`).  The sema treats `name.field` as a package qualifier, so
  `bytes.x`'s own locals are `ch`, `buf`, `src`, and package names are never
  shadowed.
* Function-typed parameters work, and both shapes `bytes` needs are verified
  (probe `p1`): `(integer) -> integer` (`apply_it(unicode.to_upper, 97)` →
  `65`) and `(integer) -> boolean` (a split predicate called in a loop).
  `bytes.map`, `bytes.fields_func`, `bytes.trim_func` and
  `bytes.index_func` pass the package function straight through rather than
  wrapping it.
* Methods may be named `len`, `cap`, `string`, `bytes`, `next`, `grow`,
  `truncate`, `read`, `write` (probe `p3`: `2 2 x 2 3 3 2`), so `Buffer` and
  `Reader` keep Go's method names.  `bytes` is a package name, so the
  Go-shaped `Buffer.Bytes` is spelled `bytes_()`.
* Print output is the source of truth for `[]byte`: a `string` cannot hold a
  NUL or an invalid UTF-8 byte from a literal (X has no `\x` escapes), so
  invalid input is built with `[integer]` arrays as Go's tables spell
  `[]byte{0xff, 0xfe}`.
