# X 标准库（stdlib）

本目录是 X 语言的标准库源码，使用 X 语言本身编写，由编译器在遇到对应 `import` 时载入并合并到当前程序编译：

```x
import regex
import bigint

function main() {
    let text = "abc"
    let count = regex.count("a|bc", text)
    let zero = bigint.from_integer(0)
    if count == 2 then {
        if bigint.is_zero(zero) then {
            write_string("ok\n")
        }
    }
}
```

编译器约定：

- 标准库按 C、Go、Zig、Rust 的领域层级组织为三层：`stdlib/core/{lang,math,text,data,encoding,algorithms}/`、`stdlib/platform/{io,fs,os,process,time,sync,net}/` 与 `stdlib/ext/{crypto,tls,http,compression,debug,image,arch,database,system,compat-c,compat-go,compat-zig,compat-rust}/`；每个模块文件的基础文件名唯一，仍兼容旧的平铺位置 `stdlib/<模块名>.x`、`stdlib/core/<模块名>.x`、`stdlib/platform/<模块名>.x`、`stdlib/ext/<模块名>.x`；模块文件可以包含 `module <模块名>`、函数、常量与记录/choice 声明；
- 导出符号使用 `<模块名>_` 前缀（例如 `regex_count`、`bigint_from_integer`），模块内部调用同一前缀的函数；
- 带模块限定的调用 `regex.count(pattern, text)`、`bigint.from_integer(1)` 会被降低为对 `regex_count`、`bigint_from_integer` 的调用；
- 模块常量支持 `module.CONSTANT` 限定访问（降低为 `<MODULE>_<CONSTANT>`，例如 `limits.INTEGER_MAX`）；
- 编译器按以下顺序查找标准库目录：环境变量 `X_STDLIB`、可执行文件所在目录的各级父目录下的 `stdlib/`、当前工作目录的各级父目录下的 `stdlib/`；在每个候选标准库目录下，先查找旧的平铺位置，再在 `core/`、`platform/`、`ext/` 下递归（最多 16 层）按唯一文件名 `<模块名>.x` 查找，也支持限定导入路径（如 `core.math`、`platform.io`、`ext.net.http` 或 `"ext/net/http"`）；同一基础文件名在多个目录重复出现、找不到被 `import` 的模块或出现循环导入时会报编译错误；模块自身的 `import` 会递归载入。

## 设计与覆盖

- [X 语言标准库设计](../doc/x-standard-library-design.md)：分层架构、目录组织（参考 C/Go/Zig/Rust）、模块命名与 API 约定、错误模型、各模块契约与实施路线。
- [能力覆盖矩阵](../doc/x-standard-library-coverage.md)：C23、Go 1.27、Zig 0.17、Rust 1.99 标准库能力与 X 模块的定性对应。
- [逐项 API 对应表](../doc/api-coverage/README.md)：每个语言一张完整表，逐项列出每个来源 API 并仅在 X 有对应时勾选（[C23](../doc/api-coverage/c23.md)、[Go 1.27](../doc/api-coverage/go.md)、[Zig 0.17](../doc/api-coverage/zig.md)、[Rust 1.99](../doc/api-coverage/rust.md)）。

本目录分层组织，共 **457 个标准库模块**（基础可移植层 92 个、平台基础层 54 个、扩展层 311 个），并在 `test/stdlib/` 提供 **434 个标准库测试文件**（`*_test.x`，通过 `python -I test/stdlib/run.py` 或 `X_BIN=... python -I test/stdlib/run.py` 运行）。全部模块为自包含标准库实现，零第三方依赖；编译器可以 `import` 下列任意模块。

**总纲（2026-12-31 确立）**：标准库采用 **C23、Go 1.27、Zig 0.17、Rust 1.99 四语言标准库并集**口径，完整保留全部 **457 个模块**（`core/` 92、`platform/` 54、`ext/` 311，含全部 `compat-*` 兼容族与 CLBG 所需模块），**绝不删除任何标准库模块**。并集内冲突与语义优先级严格为 **C 优先于 Go 优先于 Zig 优先于 Rust**（C23 > Go 1.27 > Zig 0.17 > Rust 1.99）：同一能力的规范名/别名/特殊值语义按该顺序裁决（例如 `math.fmax`/`math.fmin`/`math.fabs` 精确采用 C23 语义，`math.max`/`math.min` 对齐 C `fmax`/`fmin` 的单 NaN 忽略规则，`math.maximum`/`math.minimum` 保留 C23 `fmaximum`/`fminimum` NaN 传播语义）。完整仲裁对照表见[设计文档 §3.6](../doc/x-standard-library-design.md#36-四语言并集冲突与语义优先级-c--go--zig--rust)与[覆盖矩阵 §1.1](../doc/x-standard-library-coverage.md#11-四语言并集与优先级仲裁对照表)。

**运行时原语收敛（2026-12-31）**：全 457 模块代码级 `_runtime_*` 使用从基线 **378 种 / 691 调用点**降至 **323 种 / 438 调用点**（原始计数 385/723 → 335/471）；Stage 0 自举闭包（19 模块）为 **72 种 / 78 调用点**（≤76/82 预算）。FFI/内存原语仅保留极简集并集中在 `winffi.x`：`_runtime_mem_{alloc,free,read,write}` 4 种、`_runtime_ffi_{load,lookup,lookup_ordinal,close,call0..8,callback,callback_release}` 15 种、扩展元数 `_runtime_native_ffi_{call9,call10,call12,call15,call18,last_r2}` 6 种；UTF-8/UTF-16/C 字符串转换、类型化内存访问、动态库包装、io_uring 句柄表、IP 解析、UTC 日历转换、系统根证书枚举、安全随机源与原子复合操作均为纯 X 实现。`_runtime_math_*`/`_runtime_binary_*`/`_runtime_bits_*`/`_runtime_unicode_*`/`_runtime_format_*`/`_runtime_parse_float` 六族均为 0。

## 语言与运行时能力

标准库直接依赖并随编译器提供的 X 语言/运行时能力（均位于 `compiler/lib/` 与 `stdlib/`）：

- 类型与并发：`any` 类型、`threads` 的 spawn/join/detach、`sync` 的条件变量/栅栏/原子操作；
- 内联与裸汇编：语句/表达式 `asm("模板", outputs: [...], inputs: [...], clobbers: [...])`、模块级全局 `asm("...")`、`naked function` 与 `naked_asm("...")`；
- C ABI 互操作（最小原语集，统一封装在 `stdlib/platform/os/winffi.x`）：`_runtime_ffi_load/lookup/lookup_ordinal/close/call0..8/callback/callback_release`、扩展元数 `_runtime_native_ffi_call9/call10/call12/call15/call18/last_r2` 与 `_runtime_mem_alloc/free/read/write`；UTF-8/UTF-16/C 字符串与类型化内存辅助均为 `winffi.x` 纯 X 实现；
- 网络与平台：套接字/Unix 域套接字/地址与端口选项/`io_from_fd`/DNS 解析/网络接口枚举、文件系统与进程扩展、Windows 注册表/控制台/系统调用、POSIX 系统调用（io_uring 句柄表与包装为纯 X，经 `zigposixapi.raw_syscall`）；
- 调试与剖析：栈回溯捕获与符号化（Windows DbgHelp / POSIX `dladdr`）、CPU/线程计时与采样剖析、线程/进程/GC 查询；
- CPU 特性与 x86 硬件原语：`_runtime_cpu_feature_detected`（`archfeatures` 模块）以及 `cpuid`、`rdtsc/rdtscp`、`rdrand/rdseed`、`mxcsr`、`xgetbv/xsetbv`、缓存刷新、`fxsave/fxrstor`、`xsave/xrstor`、事务扩展、`cmpxchg16b`、AMX 瓦片指令等。

## 模块清单

### 基础可移植层（`stdlib/core/`，92 个模块）

#### core/algorithms — 排序、堆、后缀数组与 SIMD 辅助（5 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `heapx` | `stdlib/core/algorithms/heapx.x` | 12 | 1 | 0 | 0 | container/heap capability |
| `simdx` | `stdlib/core/algorithms/simdx.x` | 25 | 0 | 0 | 0 | lane-wise SIMD helper operations |
| `sort` | `stdlib/core/algorithms/sort.x` | 16 | 0 | 0 | 0 | stable merge sort and binary-search helpers |
| `sortx` | `stdlib/core/algorithms/sortx.x` | 5 | 0 | 0 | 0 | indexed sorting queries |
| `suffixarray` | `stdlib/core/algorithms/suffixarray.x` | 10 | 1 | 0 | 0 | suffix array |

#### core/data — 字节、JSON/XML/CSV、校验散列与集合（27 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `adler32` | `stdlib/core/data/adler32.x` | 2 | 0 | 0 | 1 | Adler-32 checksum helpers (Go hash/adler32). |
| `bytes` | `stdlib/core/data/bytes.x` | 70 | 0 | 0 | 0 | mutable byte sequences |
| `collections` | `stdlib/core/data/collections.x` | 129 | 7 | 0 | 0 | core container types |
| `crc32` | `stdlib/core/data/crc32.x` | 9 | 0 | 0 | 7 | CRC-32 helpers (Go hash/crc32 semantics): IEEE, Castagnoli (CRC-32C) and Koopman polynomials with incremental updates backed by hash.x. |
| `crc64` | `stdlib/core/data/crc64.x` | 10 | 0 | 0 | 5 | CRC-64 checksum helpers (Go hash/crc64): ISO (0xd800000000000000) and ECMA (0xc96c5795d7870f42) reflected polynomials, plus arbitrary reflected polynomial tables via Make |
| `csv` | `stdlib/core/data/csv.x` | 3 | 0 | 0 | 0 | CSV parsing and formatting |
| `csvio` | `stdlib/core/data/csvio.x` | 11 | 3 | 0 | 4 | Go-style CSV reader/writer objects |
| `fnv` | `stdlib/core/data/fnv.x` | 15 | 1 | 0 | 4 | FNV-1 and FNV-1a hash helpers (Go hash/fnv) for 32, 64 and 128 bit variants. 64-bit results are returned as signed two's-complement bit patterns; 128-bit variants return  |
| `hash` | `stdlib/core/data/hash.x` | 11 | 0 | 0 | 0 | non-cryptographic checksums and hashes |
| `hash2x` | `stdlib/core/data/hash2x.x` | 26 | 4 | 0 | 2 | Hasher/SipHasher/FNV-style hashing helpers |
| `hashif` | `stdlib/core/data/hashif.x` | 34 | 5 | 0 | 0 | Go hash interfaces |
| `hashx` | `stdlib/core/data/hashx.x` | 21 | 0 | 0 | 2 | Murmur non-cryptographic hashes |
| `json` | `stdlib/core/data/json.x` | 35 | 3 | 1 | 0 | strict RFC 8259 JSON parser and serializer |
| `jsoncompat` | `stdlib/core/data/jsoncompat.x` | 27 | 5 | 0 | 13 | Go encoding/json v1 compatibility options |
| `jsoncore` | `stdlib/core/data/jsoncore.x` | 25 | 8 | 0 | 0 | Go encoding/json error and option types |
| `jsonio` | `stdlib/core/data/jsonio.x` | 18 | 3 | 0 | 6 | Go encoding/json helper surface |
| `jsontext` | `stdlib/core/data/jsontext.x` | 121 | 9 | 1 | 38 | Go encoding/json/jsontext primitives (raw-preserving options, exact float32, streaming decoder stack) |
| `jsonv2` | `stdlib/core/data/jsonv2.x` | 30 | 4 | 0 | 7 | Go encoding/json/v2 options and helpers |
| `jsonx` | `stdlib/core/data/jsonx.x` | 2 | 0 | 0 | 0 | JSON lexical helpers |
| `list` | `stdlib/core/data/list.x` | 16 | 2 | 0 | 0 | Doubly-linked list helpers (container/list) backed by index arrays. |
| `lists` | `stdlib/core/data/lists.x` | 72 | 0 | 0 | 0 | dynamic list helpers. Unless a function name contains in_place or its parameter is mutable, operations return new lists and never modify their input. |
| `maphash` | `stdlib/core/data/maphash.x` | 29 | 4 | 0 | 0 | Seeded hash helpers in the spirit of Go hash/maphash: deterministic mixing of byte slices, strings and integer values with a per-hasher seed. |
| `maps` | `stdlib/core/data/maps.x` | 24 | 1 | 0 | 0 | map helpers. Maps are unordered; keys and values returned by helpers are snapshots. |
| `ring` | `stdlib/core/data/ring.x` | 11 | 1 | 0 | 0 | circular linked lists |
| `sha256` | `stdlib/core/data/sha256.x` | 24 | 1 | 0 | 3 | Pure X SHA-256 message digest (FIPS 180-4): one-shot digest/hex plus incremental init/update/final with 64-bit length encoding. |
| `xml` | `stdlib/core/data/xml.x` | 60 | 12 | 1 | 0 | restricted XML 1.0 parser, streaming decoder and serializer |
| `xmltok` | `stdlib/core/data/xmltok.x` | 22 | 11 | 0 | 1 | Go encoding/xml token model and escaping |

#### core/encoding — Base64/32/85、Hex、二进制、PEM 与序列化（8 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `ascii85` | `stdlib/core/encoding/ascii85.x` | 22 | 2 | 0 | 0 | Go encoding/ascii85 semantics: "z" zero-group shorthand, Go whitespace and CorruptInputError offsets, and streaming encoder/decoder records. |
| `base32` | `stdlib/core/encoding/base32.x` | 27 | 3 | 0 | 4 | Go encoding/base32 semantics: standard/hex/custom alphabets, Go padding and CorruptInputError offset rules, partial output, and streaming records. |
| `base64` | `stdlib/core/encoding/base64.x` | 9 | 0 | 1 | 0 | Base64 encoding and strict decoding |
| `base64x` | `stdlib/core/encoding/base64x.x` | 30 | 4 | 0 | 4 | Go encoding/base64 semantics: arbitrary 64-byte alphabets, padding and strict validation, "z"-free decoding with CR/LF skipping, CorruptInputError offsets, partial output |
| `binary` | `stdlib/core/encoding/binary.x` | 26 | 1 | 1 | 3 | binary encoding of integers, IEEE floats and varints |
| `encx` | `stdlib/core/encoding/encx.x` | 14 | 12 | 0 | 0 | Go encoding marshaler interfaces |
| `hex` | `stdlib/core/encoding/hex.x` | 8 | 0 | 0 | 0 | hexadecimal encoding and strict decoding |
| `pem` | `stdlib/core/encoding/pem.x` | 4 | 1 | 0 | 0 | Privacy-Enhanced Mail encoding |

#### core/lang — 语言核心语义、错误、内存、单元测试与文档模型（16 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `cmp` | `stdlib/core/lang/cmp.x` | 5 | 0 | 0 | 0 | ordered comparison helpers |
| `doccomment` | `stdlib/core/lang/doccomment.x` | 31 | 12 | 0 | 5 | Go doc comment parsing and printing |
| `doclink` | `stdlib/core/lang/doclink.x` | 4 | 5 | 0 | 0 | Markdown-style inline text helpers |
| `error3x` | `stdlib/core/lang/error3x.x` | 22 | 3 | 0 | 0 | Error/Source/Request/Report helpers |
| `errors` | `stdlib/core/lang/errors.x` | 21 | 1 | 3 | 0 | errors, Option and Result |
| `errorx` | `stdlib/core/lang/errorx.x` | 43 | 0 | 0 | 33 | error classification and joining helpers |
| `intr3x` | `stdlib/core/lang/intr3x.x` | 39 | 5 | 0 | 0 | compiler-intrinsic helpers and fallback interfaces |
| `intrinsics` | `stdlib/core/lang/intrinsics.x` | 25 | 0 | 0 | 0 | compiler-intrinsic capability helpers |
| `limits` | `stdlib/core/lang/limits.x` | 0 | 0 | 0 | 118 | platform-independent numeric limits |
| `memx` | `stdlib/core/lang/memx.x` | 18 | 0 | 0 | 0 | extra memory/slice helpers |
| `miscx` | `stdlib/core/lang/miscx.x` | 112 | 12 | 2 | 0 | miscellaneous core/std helpers |
| `panicx` | `stdlib/core/lang/panicx.x` | 56 | 4 | 2 | 1 | panic traps and backtrace helpers |
| `parse` | `stdlib/core/lang/parse.x` | 4 | 0 | 0 | 0 | strict, Result-returning text parsing |
| `ptrx` | `stdlib/core/lang/ptrx.x` | 111 | 2 | 0 | 0 | checked pointer abstraction |
| `testing` | `stdlib/core/lang/testing.x` | 8 | 0 | 0 | 0 | lightweight test assertions |
| `testing_ext` | `stdlib/core/lang/testing_ext.x` | 84 | 13 | 0 | 2 | test state, cleanup and benchmark helpers |

#### core/math — 整数/浮点、大数、十进制、位运算与随机（11 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `bigfloat` | `stdlib/core/math/bigfloat.x` | 79 | 1 | 0 | 13 | arbitrary-precision binary floating point |
| `bigint` | `stdlib/core/math/bigint.x` | 77 | 4 | 0 | 2 | arbitrary-precision integers |
| `bigintx` | `stdlib/core/math/bigintx.x` | 44 | 1 | 0 | 4 | extended arbitrary-precision integer operations |
| `bigrat` | `stdlib/core/math/bigrat.x` | 33 | 1 | 0 | 0 | arbitrary-precision rational numbers |
| `bigx` | `stdlib/core/math/bigx.x` | 4 | 0 | 0 | 0 | additional math/big compatibility helpers |
| `bits` | `stdlib/core/math/bits.x` | 165 | 0 | 0 | 0 | portable 64-bit bit operations |
| `cdecimal` | `stdlib/core/math/cdecimal.x` | 74 | 1 | 0 | 19 | C23 decimal floating-point arithmetic |
| `complex` | `stdlib/core/math/complex.x` | 63 | 1 | 0 | 0 | complex numbers |
| `crand` | `stdlib/core/math/crand.x` | 8 | 1 | 0 | 0 | cryptographically secure random utilities |
| `math` | `stdlib/core/math/math.x` | 237 | 0 | 0 | 41 | mathematical functions and integer arithmetic helpers |
| `random` | `stdlib/core/math/random.x` | 24 | 1 | 0 | 0 | deterministic pseudo-random numbers |

#### core/text — 字符串、Unicode、格式化、正则、文本模板（25 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `ascii_char` | `stdlib/core/text/ascii_char.x` | 17 | 0 | 0 | 130 | ASCII character values and helpers |
| `asctab` | `stdlib/core/text/asctab.x` | 1 | 0 | 0 | 4 | ASCII character class tables and hex escapes |
| `floattext` | `stdlib/core/text/floattext.x` | 16 | 0 | 0 | 0 | exact binary64 decimal conversion |
| `fmt2x` | `stdlib/core/text/fmt2x.x` | 14 | 2 | 1 | 0 | remaining fmt helpers |
| `fmtx` | `stdlib/core/text/fmtx.x` | 78 | 7 | 2 | 0 | formatting framework helpers |
| `format` | `stdlib/core/text/format.x` | 5 | 0 | 0 | 0 | locale-independent numeric formatting |
| `goutf16` | `stdlib/core/text/goutf16.x` | 7 | 1 | 0 | 6 | Go unicode/utf16 compatibility |
| `goutf8` | `stdlib/core/text/goutf8.x` | 20 | 1 | 0 | 4 | Go unicode/utf8 compatibility |
| `htmlentities` | `stdlib/core/text/htmlentities.x` | 9 | 1 | 0 | 4 | Complete HTML5 named character reference table (2,231 entries, lazy-loaded) |
| `htmlescape` | `stdlib/core/text/htmlescape.x` | 7 | 1 | 0 | 0 | HTML escaping helpers |
| `htmltmpl` | `stdlib/core/text/htmltmpl.x` | 13 | 1 | 0 | 13 | Go html/template compatibility helpers |
| `regex` | `stdlib/core/text/regex.x` | 64 | 15 | 1 | 13 | regular expressions |
| `regexcap` | `stdlib/core/text/regexcap.x` | 34 | 8 | 0 | 24 | capture-group capable regular expression matcher |
| `regexprog` | `stdlib/core/text/regexprog.x` | 53 | 8 | 0 | 3 | regexp/syntax parser and RE2 bytecode compiler |
| `regsyntax` | `stdlib/core/text/regsyntax.x` | 20 | 3 | 0 | 65 | regular expression syntax tree and program helpers |
| `rsub` | `stdlib/core/text/rsub.x` | 19 | 4 | 1 | 11 | capture-group regular expression matcher |
| `rsyn` | `stdlib/core/text/rsyn.x` | 35 | 4 | 0 | 0 | regexp/syntax parser and compiler |
| `strings` | `stdlib/core/text/strings.x` | 91 | 1 | 0 | 1 | Unicode scalar string operations |
| `tabwriter` | `stdlib/core/text/tabwriter.x` | 11 | 2 | 0 | 7 | elastic tabstops text alignment |
| `unicode` | `stdlib/core/text/unicode.x` | 49 | 0 | 1 | 4 | Unicode scalar properties and case mapping |
| `unicode_casetables` | `stdlib/core/text/unicode_casetables.x` | 16 | 1 | 0 | 5 | Unicode case tables and category/property metadata |
| `unicode_data16` | `stdlib/core/text/unicode_data16.x` | 11 | 1 | 0 | 9 | Unicode 16.0.0 property and case-mapping data |
| `unicode_tables` | `stdlib/core/text/unicode_tables.x` | 262 | 2 | 0 | 7 | Unicode RangeTable data |
| `unicodex` | `stdlib/core/text/unicodex.x` | 1 | 0 | 0 | 7 | Go unicode package compatibility helpers |
| `utf8` | `stdlib/core/text/utf8.x` | 30 | 1 | 0 | 2 | strict UTF-8 validation and scalar encoding |

### 平台基础层（`stdlib/platform/`，54 个模块）

#### platform/fs — 文件系统、路径与 fstest（6 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `filelock` | `stdlib/platform/fs/filelock.x` | 6 | 1 | 0 | 0 | advisory whole-file locks |
| `filesystem` | `stdlib/platform/fs/filesystem.x` | 51 | 3 | 0 | 0 | files, directories and filesystem metadata |
| `fstest` | `stdlib/platform/fs/fstest.x` | 36 | 4 | 0 | 3 | testing/fstest counterparts |
| `osstr` | `stdlib/platform/fs/osstr.x` | 17 | 0 | 0 | 0 | platform-native OS strings |
| `path` | `stdlib/platform/fs/path.x` | 49 | 0 | 0 | 0 | lexical path manipulation |
| `pathx` | `stdlib/platform/fs/pathx.x` | 17 | 0 | 0 | 0 | path mutation helpers |

#### platform/io — 字节流、缓冲、标准 I/O 与 I/O 测试（6 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `bufio` | `stdlib/platform/io/bufio.x` | 28 | 2 | 1 | 1 | buffered token scanning and combined read/writer helpers |
| `io` | `stdlib/platform/io/io.x` | 34 | 2 | 0 | 0 | byte streams, standard handles and buffering |
| `ioext` | `stdlib/platform/io/ioext.x` | 44 | 3 | 0 | 4 | extended I/O capability helpers |
| `iofs` | `stdlib/platform/io/iofs.x` | 39 | 3 | 0 | 0 | filesystem helper operations |
| `iopt` | `stdlib/platform/io/iopt.x` | 30 | 8 | 0 | 0 | additional byte-stream helpers |
| `iotest` | `stdlib/platform/io/iotest.x` | 14 | 2 | 2 | 0 | testing/iotest counterparts |

#### platform/net — TCP/UDP/Unix 套接字、DNS、地址与接口（13 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `net` | `stdlib/platform/net/net.x` | 151 | 26 | 0 | 8 | Go-style net package |
| `netconn` | `stdlib/platform/net/netconn.x` | 91 | 5 | 0 | 0 | raw-fd TCP and UDP connections with socket options |
| `netdns` | `stdlib/platform/net/netdns.x` | 26 | 1 | 0 | 0 | DNS record lookups and Resolver configuration |
| `netext` | `stdlib/platform/net/netext.x` | 40 | 3 | 0 | 0 | X standard library compatibility layer: extended networking |
| `netfile` | `stdlib/platform/net/netfile.x` | 8 | 0 | 3 | 0 | os.File to net connection conversions |
| `netfinal` | `stdlib/platform/net/netfinal.x` | 45 | 5 | 1 | 0 | final Go net API additions |
| `netif` | `stdlib/platform/net/netif.x` | 15 | 3 | 0 | 0 | network interface enumeration |
| `netip` | `stdlib/platform/net/netip.x` | 106 | 2 | 0 | 0 | Go-style IP address values |
| `netraw` | `stdlib/platform/net/netraw.x` | 32 | 2 | 0 | 0 | raw IP sockets |
| `netsock` | `stdlib/platform/net/netsock.x` | 47 | 1 | 0 | 0 | low-level socket helpers shared by the final net modules |
| `netunix` | `stdlib/platform/net/netunix.x` | 44 | 2 | 0 | 0 | Unix domain sockets |
| `neturl` | `stdlib/platform/net/neturl.x` | 76 | 1 | 0 | 0 | Go net/url compatibility model |
| `network` | `stdlib/platform/net/network.x` | 44 | 7 | 1 | 0 | TCP/UDP sockets, addresses and DNS resolution |

#### platform/os — 操作系统、参数/环境、标志、日志、系统调用与 FFI（12 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `command_line` | `stdlib/platform/os/command_line.x` | 31 | 4 | 0 | 0 | declarative command-line option parsing |
| `flagmore` | `stdlib/platform/os/flagmore.x` | 27 | 2 | 0 | 1 | flag set helpers |
| `flagx` | `stdlib/platform/os/flagx.x` | 24 | 4 | 1 | 4 | flag package state and value interfaces |
| `logging` | `stdlib/platform/os/logging.x` | 30 | 2 | 1 | 0 | lightweight structured logging |
| `logx` | `stdlib/platform/os/logx.x` | 1 | 0 | 0 | 8 | log package flag constants and panic helper |
| `os` | `stdlib/platform/os/os.x` | 21 | 1 | 0 | 0 | process-level environment information |
| `osx` | `stdlib/platform/os/osx.x` | 102 | 6 | 0 | 27 | additional operating-system helpers |
| `quick` | `stdlib/platform/os/quick.x` | 16 | 5 | 1 | 0 | testing/quick counterparts |
| `slog` | `stdlib/platform/os/slog.x` | 118 | 13 | 1 | 19 | structured logging with typed attributes |
| `syscall` | `stdlib/platform/os/syscall.x` | 55 | 75 | 0 | 667 | Windows/POSIX syscall constants, ABI records and helpers |
| `user` | `stdlib/platform/os/user.x` | 21 | 2 | 0 | 0 | operating-system user and group information |
| `winffi` | `stdlib/platform/os/winffi.x` | 46 | 0 | 0 | 0 | X standard library compatibility layer: dynamic library FFI |

#### platform/process — 进程执行、子进程句柄与信号（4 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `exec_ext` | `stdlib/platform/process/exec_ext.x` | 59 | 5 | 0 | 0 | asynchronous subprocess handles |
| `process` | `stdlib/platform/process/process.x` | 34 | 2 | 1 | 0 | subprocess execution without an implicit shell |
| `pty` | `stdlib/platform/process/pty.x` | 12 | 2 | 1 | 0 | pseudo-terminal helpers |
| `signal` | `stdlib/platform/process/signal.x` | 7 | 0 | 1 | 0 | operating system signal polling interface |

#### platform/sync — 互斥/原子/条件变量、线程、通道与上下文（8 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `atomic_ext` | `stdlib/platform/sync/atomic_ext.x` | 15 | 2 | 0 | 0 | lock-protected reference and value atomics |
| `channel` | `stdlib/platform/sync/channel.x` | 12 | 1 | 1 | 0 | typed buffered message channels |
| `context` | `stdlib/platform/sync/context.x` | 27 | 2 | 0 | 0 | cancellation, deadlines and request-scoped values |
| `sync` | `stdlib/platform/sync/sync.x` | 42 | 8 | 1 | 0 | synchronization and atomic primitives |
| `sync3x` | `stdlib/platform/sync/sync3x.x` | 104 | 22 | 3 | 0 | remaining std::sync APIs |
| `sync_ext` | `stdlib/platform/sync/sync_ext.x` | 30 | 6 | 0 | 0 | extended synchronization helpers |
| `thread` | `stdlib/platform/sync/thread.x` | 9 | 0 | 0 | 0 | execution threads and scheduling primitives |
| `threadx` | `stdlib/platform/sync/threadx.x` | 52 | 9 | 0 | 0 | library-level threads and locking helpers |

#### platform/time — 时钟、时长与历法/纪元时间（5 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `ctime` | `stdlib/platform/time/ctime.x` | 26 | 0 | 0 | 5 | C <time.h> calendar and formatting helpers |
| `time` | `stdlib/platform/time/time.x` | 97 | 3 | 0 | 43 | durations, monotonic instants and UTC/local civil time |
| `time_ext` | `stdlib/platform/time/time_ext.x` | 76 | 4 | 0 | 20 | timers, tickers, locations and time formatting helpers |
| `timeepoch` | `stdlib/platform/time/timeepoch.x` | 13 | 0 | 0 | 2 | civil-time epoch conversions |
| `timex` | `stdlib/platform/time/timex.x` | 53 | 0 | 0 | 3 | extended Duration/SystemTime helpers |

### 扩展层（`stdlib/ext/`，311 个模块）

#### ext/arch — CPU/GPU 架构后端与硬件原语（18 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `aarch64` | `stdlib/ext/arch/aarch64.x` | 342 | 0 | 0 | 35 | Rust core::arch::aarch64 capability layer |
| `amdgpu` | `stdlib/ext/arch/amdgpu.x` | 53 | 0 | 0 | 0 | Rust core::arch::amdgpu capability layer |
| `arch` | `stdlib/ext/arch/arch.x` | 5682 | 1 | 0 | 369 | — |
| `archfeatures` | `stdlib/ext/arch/archfeatures.x` | 0 | 0 | 0 | 0 | Runtime CPU feature detection helpers (CPUID / Linux auxv). Feature names are case-insensitive and ignore underscores/hyphens. |
| `archmisc` | `stdlib/ext/arch/archmisc.x` | 23 | 3 | 0 | 6 | architecture-independent helpers for core::arch families |
| `armv` | `stdlib/ext/arch/armv.x` | 167 | 0 | 0 | 0 | Rust core::arch::arm capability layer |
| `hexagonv` | `stdlib/ext/arch/hexagonv.x` | 330 | 0 | 0 | 0 | Rust core::arch::hexagon capability layer |
| `loongarch32` | `stdlib/ext/arch/loongarch32.x` | 23 | 0 | 0 | 0 | Rust core::arch::loongarch32 capability layer |
| `loongv` | `stdlib/ext/arch/loongv.x` | 1635 | 1 | 0 | 78 | Rust core::arch::loongarch64 / loongarch32 LoongArch vector extension (LSX 128-bit / LASX 256-bit) capability layer. |
| `mips` | `stdlib/ext/arch/mips.x` | 1 | 0 | 0 | 0 | Rust core::arch::mips capability layer |
| `mips64` | `stdlib/ext/arch/mips64.x` | 1 | 0 | 0 | 0 | Rust core::arch::mips64 capability layer |
| `nvptx` | `stdlib/ext/arch/nvptx.x` | 32 | 1 | 0 | 0 | Rust core::arch::nvptx capability layer |
| `powerpc` | `stdlib/ext/arch/powerpc.x` | 144 | 0 | 0 | 0 | Rust core::arch::powerpc capability layer |
| `powerpc64` | `stdlib/ext/arch/powerpc64.x` | 144 | 0 | 0 | 0 | Rust core::arch::powerpc64 capability layer |
| `riscv32` | `stdlib/ext/arch/riscv32.x` | 183 | 0 | 0 | 4 | Rust core::arch::riscv32 capability layer |
| `riscv64` | `stdlib/ext/arch/riscv64.x` | 185 | 0 | 0 | 4 | Rust core::arch::riscv64 capability layer |
| `s390x` | `stdlib/ext/arch/s390x.x` | 231 | 0 | 0 | 20 | Rust core::arch::s390x capability layer |
| `x86half` | `stdlib/ext/arch/x86half.x` | 1453 | 3 | 0 | 7 | Rust core::arch::x86/x86_64 remaining capability layer |

#### ext/compat-c — C23 头文件兼容模块（19 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `catomic` | `stdlib/ext/compat-c/catomic.x` | 4 | 0 | 0 | 0 | C23 <stdatomic.h> fence and dependency helpers |
| `cerrno` | `stdlib/ext/compat-c/cerrno.x` | 6 | 1 | 0 | 19 | C <errno.h> error codes and the errno accessor |
| `cfloat` | `stdlib/ext/compat-c/cfloat.x` | 7 | 0 | 0 | 7 | C <float.h> NaN sentinels |
| `cinttypes` | `stdlib/ext/compat-c/cinttypes.x` | 157 | 1 | 0 | 0 | inttypes.h format macro builders and imaxdiv |
| `ciso646` | `stdlib/ext/compat-c/ciso646.x` | 8 | 0 | 0 | 0 | C <iso646.h> alternative operator spellings |
| `clocale` | `stdlib/ext/compat-c/clocale.x` | 4 | 1 | 0 | 7 | C-style locale categories and localeconv |
| `cmath` | `stdlib/ext/compat-c/cmath.x` | 17 | 0 | 0 | 9 | C23 <math.h> helpers not covered by the core math module |
| `csetjmp` | `stdlib/ext/compat-c/csetjmp.x` | 3 | 2 | 1 | 1 | C23 <setjmp.h> non-local jumps |
| `csignal` | `stdlib/ext/compat-c/csignal.x` | 1 | 0 | 0 | 1 | C <signal.h> handler-registration sentinel |
| `cstddef` | `stdlib/ext/compat-c/cstddef.x` | 7 | 1 | 0 | 3 | C <stddef.h> byte layout and alignment helpers |
| `cstdio` | `stdlib/ext/compat-c/cstdio.x` | 63 | 2 | 1 | 16 | C-style formatted output and input |
| `cstdlib` | `stdlib/ext/compat-c/cstdlib.x` | 33 | 2 | 0 | 13 | C <stdlib.h> memory, exit, search and division helpers |
| `cstdver` | `stdlib/ext/compat-c/cstdver.x` | 16 | 0 | 0 | 18 | C23 feature-test and standard-version constants |
| `cstring` | `stdlib/ext/compat-c/cstring.x` | 16 | 0 | 0 | 0 | C <string.h> helpers not covered by core strings/bytes |
| `cthreads` | `stdlib/ext/compat-c/cthreads.x` | 27 | 6 | 1 | 12 | C23 <threads.h> threading and synchronization |
| `cwchar` | `stdlib/ext/compat-c/cwchar.x` | 56 | 4 | 0 | 20 | C wide-character and multibyte functions |
| `fenv` | `stdlib/ext/compat-c/fenv.x` | 25 | 2 | 0 | 16 | floating-point environment |
| `fenvx` | `stdlib/ext/compat-c/fenvx.x` | 2 | 0 | 0 | 5 | additional floating-point rounding directions |
| `stdint` | `stdlib/ext/compat-c/stdint.x` | 10 | 0 | 0 | 1 | fixed-width integer names and constants |

#### ext/compat-go — Go 标准包兼容模块（40 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `goast` | `stdlib/ext/compat-go/goast.x` | 93 | 65 | 1 | 12 | Go abstract syntax tree model |
| `gobuild` | `stdlib/ext/compat-go/gobuild.x` | 36 | 6 | 0 | 4 | Go build context and package metadata |
| `gobx` | `stdlib/ext/compat-go/gobx.x` | 21 | 8 | 1 | 1 | encoding/gob capability |
| `gobytesx` | `stdlib/ext/compat-go/gobytesx.x` | 43 | 2 | 0 | 2 | Go bytes package compatibility helpers |
| `goconstant` | `stdlib/ext/compat-go/goconstant.x` | 45 | 1 | 0 | 6 | untyped Go constant values |
| `goconstraint` | `stdlib/ext/compat-go/goconstraint.x` | 24 | 1 | 0 | 10 | build constraint expression parsing |
| `godoc` | `stdlib/ext/compat-go/godoc.x` | 31 | 7 | 0 | 3 | Go go/doc documentation extraction |
| `goembed` | `stdlib/ext/compat-go/goembed.x` | 13 | 3 | 0 | 0 | X standard library compatibility layer: Go embed |
| `goexpvar` | `stdlib/ext/compat-go/goexpvar.x` | 52 | 8 | 0 | 1 | X standard library compatibility layer: Go expvar |
| `goextra` | `stdlib/ext/compat-go/goextra.x` | 5 | 0 | 0 | 0 | remaining small Go standard library helpers |
| `gofmtsrc` | `stdlib/ext/compat-go/gofmtsrc.x` | 1 | 0 | 0 | 0 | go/format source formatting |
| `gofmtx` | `stdlib/ext/compat-go/gofmtx.x` | 47 | 7 | 0 | 0 | Go fmt package compatibility |
| `gofstest` | `stdlib/ext/compat-go/gofstest.x` | 35 | 4 | 0 | 3 | X standard library compatibility layer: Go testing/fstest |
| `goimporter` | `stdlib/ext/compat-go/goimporter.x` | 18 | 2 | 0 | 0 | Go package importer compatibility |
| `goiotest` | `stdlib/ext/compat-go/goiotest.x` | 19 | 3 | 0 | 0 | X standard library compatibility layer: Go testing/iotest |
| `goiter` | `stdlib/ext/compat-go/goiter.x` | 8 | 2 | 0 | 0 | X standard library compatibility layer: Go iter |
| `golog` | `stdlib/ext/compat-go/golog.x` | 43 | 1 | 0 | 9 | X standard library compatibility layer: Go log |
| `goparser` | `stdlib/ext/compat-go/goparser.x` | 28 | 3 | 0 | 8 | Go source parser |
| `goprinter` | `stdlib/ext/compat-go/goprinter.x` | 36 | 2 | 0 | 4 | Go source printer |
| `goquick` | `stdlib/ext/compat-go/goquick.x` | 17 | 5 | 0 | 0 | X standard library compatibility layer: Go testing/quick |
| `gorand` | `stdlib/ext/compat-go/gorand.x` | 44 | 4 | 0 | 1 | X standard library compatibility layer: Go math/rand |
| `gorand2` | `stdlib/ext/compat-go/gorand2.x` | 77 | 6 | 0 | 6 | X standard library compatibility layer: Go math/rand/v2 |
| `goreflect` | `stdlib/ext/compat-go/goreflect.x` | 207 | 24 | 0 | 36 | Go reflection model |
| `goregexp` | `stdlib/ext/compat-go/goregexp.x` | 23 | 1 | 0 | 0 | Go regexp wrapper helpers |
| `goscan` | `stdlib/ext/compat-go/goscan.x` | 17 | 2 | 0 | 22 | text scanner |
| `goscanner` | `stdlib/ext/compat-go/goscanner.x` | 30 | 3 | 0 | 1 | Go source scanner |
| `goslices` | `stdlib/ext/compat-go/goslices.x` | 41 | 0 | 0 | 0 | X standard library compatibility layer: Go slices |
| `goslogtest` | `stdlib/ext/compat-go/goslogtest.x` | 7 | 0 | 0 | 0 | X standard library compatibility layer: Go testing/slogtest |
| `gosort` | `stdlib/ext/compat-go/gosort.x` | 43 | 4 | 0 | 0 | X standard library compatibility layer: Go sort |
| `gostrconv` | `stdlib/ext/compat-go/gostrconv.x` | 45 | 3 | 0 | 3 | Go strconv package compatibility |
| `gostrings` | `stdlib/ext/compat-go/gostrings.x` | 29 | 2 | 0 | 0 | Go strings package compatibility helpers |
| `gostructs` | `stdlib/ext/compat-go/gostructs.x` | 1 | 1 | 0 | 0 | X standard library compatibility layer: Go structs |
| `gosym` | `stdlib/ext/compat-go/gosym.x` | 48 | 10 | 0 | 0 | Go-compatible debug/gosym interface in module gosym |
| `gotmpl` | `stdlib/ext/compat-go/gotmpl.x` | 68 | 11 | 0 | 46 | text template lexer, parser and evaluator |
| `gotoken` | `stdlib/ext/compat-go/gotoken.x` | 48 | 4 | 0 | 86 | Go lexical tokens and source positions |
| `gotparse` | `stdlib/ext/compat-go/gotparse.x` | 31 | 1 | 0 | 25 | Go text/template/parse compatibility helpers |
| `gotypes` | `stdlib/ext/compat-go/gotypes.x` | 275 | 39 | 0 | 59 | Go type system model |
| `gounique` | `stdlib/ext/compat-go/gounique.x` | 4 | 2 | 0 | 1 | X standard library compatibility layer: Go unique |
| `goversion` | `stdlib/ext/compat-go/goversion.x` | 8 | 1 | 0 | 0 | Go toolchain version comparison |
| `goweak` | `stdlib/ext/compat-go/goweak.x` | 3 | 1 | 0 | 0 | X standard library compatibility layer: Go weak |

#### ext/compat-rust — Rust core/std 兼容模块（35 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `asyncx` | `stdlib/ext/compat-rust/asyncx.x` | 5 | 2 | 0 | 0 | async iteration adapters |
| `bstr` | `stdlib/ext/compat-rust/bstr.x` | 60 | 1 | 0 | 0 | byte/text extra helpers |
| `cellx` | `stdlib/ext/compat-rust/cellx.x` | 71 | 8 | 0 | 0 | interior mutability cells, guards and pinning |
| `cmpx` | `stdlib/ext/compat-rust/cmpx.x` | 18 | 0 | 1 | 0 | ordered comparison helpers and Go cmp.Ordered constraint marker |
| `coll2x` | `stdlib/ext/compat-rust/coll2x.x` | 65 | 18 | 1 | 0 | collection capacity/iterator helpers |
| `collx` | `stdlib/ext/compat-rust/collx.x` | 14 | 0 | 0 | 0 | collection helpers |
| `cstr` | `stdlib/ext/compat-rust/cstr.x` | 28 | 0 | 1 | 0 | NUL-terminated C strings |
| `f128x` | `stdlib/ext/compat-rust/f128x.x` | 118 | 1 | 0 | 0 | software double-double 128-bit float helpers |
| `f16x` | `stdlib/ext/compat-rust/f16x.x` | 116 | 1 | 0 | 14 | software IEEE 754 binary16 (f16) arithmetic |
| `int128` | `stdlib/ext/compat-rust/int128.x` | 203 | 1 | 0 | 4 | software 128-bit integers |
| `intops` | `stdlib/ext/compat-rust/intops.x` | 127 | 0 | 0 | 3 | fixed-width integer arithmetic helpers |
| `iobuf` | `stdlib/ext/compat-rust/iobuf.x` | 7 | 0 | 0 | 0 | vectored I/O slice views |
| `iterators` | `stdlib/ext/compat-rust/iterators.x` | 47 | 4 | 0 | 0 | lazy iterator types and concrete adapters |
| `layoutx` | `stdlib/ext/compat-rust/layoutx.x` | 40 | 5 | 1 | 1 | memory layout arithmetic and allocator helpers |
| `mem3x` | `stdlib/ext/compat-rust/mem3x.x` | 28 | 4 | 0 | 0 | remaining core::mem helpers |
| `memaux` | `stdlib/ext/compat-rust/memaux.x` | 34 | 4 | 0 | 0 | memory initialization and alignment helpers |
| `mirx` | `stdlib/ext/compat-rust/mirx.x` | 37 | 2 | 2 | 0 | MIR builder helpers |
| `net3x` | `stdlib/ext/compat-rust/net3x.x` | 62 | 1 | 1 | 1 | std::net socket-option and helper wrappers |
| `netaddr` | `stdlib/ext/compat-rust/netaddr.x` | 62 | 0 | 1 | 7 | IP and socket address helpers |
| `numbers` | `stdlib/ext/compat-rust/numbers.x` | 37 | 0 | 0 | 11 | numeric wrapper helpers |
| `numx` | `stdlib/ext/compat-rust/numx.x` | 40 | 0 | 1 | 30 | primitive-type helpers and constants |
| `opsx` | `stdlib/ext/compat-rust/opsx.x` | 70 | 0 | 4 | 0 | operator trait operations and small operator types |
| `os3x` | `stdlib/ext/compat-rust/os3x.x` | 199 | 17 | 0 | 3 | std::os platform extension helpers |
| `plat3x` | `stdlib/ext/compat-rust/plat3x.x` | 157 | 35 | 4 | 5 | I/O adapters, FFI, process, env and path helpers |
| `rangex` | `stdlib/ext/compat-rust/rangex.x` | 23 | 9 | 0 | 0 | range types and iterators |
| `rc` | `stdlib/ext/compat-rust/rc.x` | 56 | 5 | 0 | 0 | reference-counted handles and boxes |
| `rc2x` | `stdlib/ext/compat-rust/rc2x.x` | 83 | 4 | 0 | 0 | Box/Rc/Arc/Weak/Unique* extension helpers |
| `simd` | `stdlib/ext/compat-rust/simd.x` | 153 | 0 | 0 | 0 | portable SIMD-style vector operations |
| `slicex` | `stdlib/ext/compat-rust/slicex.x` | 32 | 2 | 0 | 0 | slice and array helpers |
| `str2x` | `stdlib/ext/compat-rust/str2x.x` | 47 | 8 | 1 | 0 | string/str pattern and iterator helpers |
| `taskx` | `stdlib/ext/compat-rust/taskx.x` | 52 | 9 | 1 | 0 | task polling, wakers and ready/pending futures |
| `traitsx` | `stdlib/ext/compat-rust/traitsx.x` | 0 | 0 | 0 | 0 | standard trait interface declarations |
| `transmutex` | `stdlib/ext/compat-rust/transmutex.x` | 45 | 3 | 0 | 0 | bit-level scalar reinterpretation and numeric device helpers |
| `typeinfox` | `stdlib/ext/compat-rust/typeinfox.x` | 34 | 4 | 3 | 0 | runtime type metadata descriptors |
| `vecx` | `stdlib/ext/compat-rust/vecx.x` | 44 | 1 | 0 | 0 | capacity-tracking dynamic arrays |

#### ext/compat-zig — Zig 标准库兼容模块（105 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `zalgdecl` | `stdlib/ext/compat-zig/zalgdecl.x` | 0 | 90 | 0 | 0 | algorithm/container declaration records |
| `zalgwrap` | `stdlib/ext/compat-zig/zalgwrap.x` | 39 | 1 | 0 | 0 | algorithmic container wrappers |
| `zbigalg` | `stdlib/ext/compat-zig/zbigalg.x` | 14 | 1 | 0 | 0 | remaining std.math.big.int two's-complement helpers. BigInt values are core bigint.BigInt arbitrary-precision integers; operations here implement two's-complement transfo |
| `zbitset` | `stdlib/ext/compat-zig/zbitset.x` | 14 | 0 | 0 | 0 | bitset operations matching std.bit_set semantics |
| `zcryptoalg` | `stdlib/ext/compat-zig/zcryptoalg.x` | 7 | 1 | 0 | 0 | remaining std.crypto certificate/TLS helpers Certificate pools and chains are modeled with the existing X509 types from x509.x; TLS extension encoding follows RFC 8446 wi |
| `zenumsalg` | `stdlib/ext/compat-zig/zenumsalg.x` | 15 | 5 | 0 | 0 | remaining std.enums data-structure helpers X has no compile-time enum field reflection; these helpers model enum-keyed containers explicitly with integer enum tags and ar |
| `zflatealg` | `stdlib/ext/compat-zig/zflatealg.x` | 14 | 1 | 0 | 19 | deflate bit-writer and packed-header helpers from std.compress.flate.Compress internals. |
| `zfmtalg` | `stdlib/ext/compat-zig/zfmtalg.x` | 12 | 3 | 0 | 0 | streaming format-string parser and argument-state helpers matching std.fmt.Parser / std.fmt.ArgState. |
| `zfsalg` | `stdlib/ext/compat-zig/zfsalg.x` | 6 | 2 | 0 | 0 | remaining std.fs path component iterator and Windows path-type helpers. |
| `zhashalg` | `stdlib/ext/compat-zig/zhashalg.x` | 29 | 2 | 0 | 0 | remaining std.hash algorithms and helpers 64-bit hash values are returned as signed 64-bit bit patterns. |
| `zheapalg` | `stdlib/ext/compat-zig/zheapalg.x` | 3 | 0 | 0 | 0 | remaining std.heap ownership/formatting helpers |
| `zhttpalg` | `stdlib/ext/compat-zig/zhttpalg.x` | 9 | 2 | 0 | 0 | HTTP body-writer send-file framing and response body error accessors. |
| `zigast` | `stdlib/ext/compat-zig/zigast.x` | 237 | 17 | 0 | 0 | Zig tokenizer and AST/ZIR declaration support |
| `zigast2` | `stdlib/ext/compat-zig/zigast2.x` | 88 | 2 | 0 | 0 | Zod AST construct extraction helpers |
| `zigasttypes` | `stdlib/ext/compat-zig/zigasttypes.x` | 0 | 60 | 3 | 0 | Zig AST/ZIR type declarations |
| `zigatomicapi` | `stdlib/ext/compat-zig/zigatomicapi.x` | 5 | 0 | 0 | 0 | X standard library compatibility layer: Zig atomic helpers |
| `zigbitcode` | `stdlib/ext/compat-zig/zigbitcode.x` | 19 | 8 | 0 | 0 | LLVM bitstream/bitcode primitives |
| `zigbuild` | `stdlib/ext/compat-zig/zigbuild.x` | 297 | 19 | 2 | 0 | Zig-style build graph API |
| `zigc` | `stdlib/ext/compat-zig/zigc.x` | 0 | 0 | 0 | 156 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `zigcapi` | `stdlib/ext/compat-zig/zigcapi.x` | 6 | 1 | 0 | 0 | X standard library compatibility layer: Zig std.c helpers |
| `zigcoff` | `stdlib/ext/compat-zig/zigcoff.x` | 0 | 0 | 0 | 4 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `zigcoffdecl` | `stdlib/ext/compat-zig/zigcoffdecl.x` | 0 | 58 | 7 | 6 | X standard library compatibility layer: Zig 0.17 std.coff declarations |
| `zigcollapi` | `stdlib/ext/compat-zig/zigcollapi.x` | 74 | 0 | 0 | 0 | X standard library compatibility layer: Zig collection helpers |
| `zigcollsdecl` | `stdlib/ext/compat-zig/zigcollsdecl.x` | 0 | 189 | 2 | 172 | X standard library compatibility layer: Zig 0.17 collection/utility declarations |
| `zigcompressapi` | `stdlib/ext/compat-zig/zigcompressapi.x` | 16 | 0 | 0 | 0 | X standard library compatibility layer: Zig compression helpers |
| `zigcompressdecl` | `stdlib/ext/compat-zig/zigcompressdecl.x` | 0 | 74 | 10 | 71 | X standard library compatibility layer: Zig 0.17 compression/archive declarations (std.compress, std.tar, std.zip) |
| `zigcryptoapi` | `stdlib/ext/compat-zig/zigcryptoapi.x` | 42 | 0 | 0 | 0 | X standard library compatibility layer: Zig crypto helpers |
| `zigcryptodecl` | `stdlib/ext/compat-zig/zigcryptodecl.x` | 0 | 164 | 33 | 81 | X standard library compatibility layer: Zig 0.17 std.crypto declarations |
| `zigct` | `stdlib/ext/compat-zig/zigct.x` | 81 | 2 | 0 | 2 | Zig C-translation builtins and helpers |
| `zigctypes` | `stdlib/ext/compat-zig/zigctypes.x` | 0 | 277 | 23 | 1410 | X standard library compatibility layer: Zig 0.17 std.c declarations |
| `zigdwarf` | `stdlib/ext/compat-zig/zigdwarf.x` | 0 | 0 | 0 | 728 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `zigdwarfdecl` | `stdlib/ext/compat-zig/zigdwarfdecl.x` | 0 | 10 | 11 | 7 | X standard library compatibility layer: Zig 0.17 std.dwarf declarations |
| `zigelf` | `stdlib/ext/compat-zig/zigelf.x` | 0 | 0 | 0 | 392 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `zigelfdecl` | `stdlib/ext/compat-zig/zigelfdecl.x` | 0 | 92 | 19 | 112 | X standard library compatibility layer: Zig 0.17 std.elf declarations |
| `zigemscripten` | `stdlib/ext/compat-zig/zigemscripten.x` | 0 | 0 | 0 | 301 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `zigerr` | `stdlib/ext/compat-zig/zigerr.x` | 34 | 4 | 0 | 0 | Zig compiler error bundle rendering |
| `zigfmtapi` | `stdlib/ext/compat-zig/zigfmtapi.x` | 8 | 0 | 0 | 0 | X standard library compatibility layer: Zig format parser helpers |
| `zighashapi` | `stdlib/ext/compat-zig/zighashapi.x` | 7 | 0 | 0 | 0 | X standard library compatibility layer: Zig hash helpers |
| `zigheapapi` | `stdlib/ext/compat-zig/zigheapapi.x` | 34 | 3 | 0 | 0 | X standard library compatibility layer: Zig allocator helpers |
| `zighttpapi` | `stdlib/ext/compat-zig/zighttpapi.x` | 32 | 0 | 0 | 0 | X standard library compatibility layer: Zig HTTP helpers |
| `zighttpdecl` | `stdlib/ext/compat-zig/zighttpdecl.x` | 0 | 51 | 4 | 24 | X standard library compatibility layer: Zig 0.17 HTTP/URI declarations (std.http, std.Uri) |
| `zigio2` | `stdlib/ext/compat-zig/zigio2.x` | 125 | 35 | 1 | 0 | additional std.Io capability helpers |
| `zigio3` | `stdlib/ext/compat-zig/zigio3.x` | 201 | 21 | 0 | 0 | remaining std.Io capability helpers |
| `zigiodecl` | `stdlib/ext/compat-zig/zigiodecl.x` | 0 | 316 | 0 | 0 | std.Io declaration records |
| `zigiomore` | `stdlib/ext/compat-zig/zigiomore.x` | 81 | 3 | 0 | 0 | buffered std.Io Reader/Writer helpers |
| `zigiostub` | `stdlib/ext/compat-zig/zigiostub.x` | 114 | 0 | 0 | 0 | std.Io backend stubs and helpers |
| `zigjsonapi` | `stdlib/ext/compat-zig/zigjsonapi.x` | 9 | 0 | 0 | 0 | X standard library compatibility layer: Zig JSON diagnostics helpers |
| `ziglang` | `stdlib/ext/compat-zig/ziglang.x` | 16 | 26 | 16 | 0 | Zig language-level type and calling-convention descriptors |
| `ziglinux` | `stdlib/ext/compat-zig/ziglinux.x` | 0 | 0 | 0 | 2049 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `ziglinuxapi` | `stdlib/ext/compat-zig/ziglinuxapi.x` | 345 | 1 | 0 | 1 | X standard library compatibility layer: Zig Linux helpers |
| `ziglit` | `stdlib/ext/compat-zig/ziglit.x` | 9 | 4 | 2 | 0 | Zig string and number literal parsing |
| `zigllvm` | `stdlib/ext/compat-zig/zigllvm.x` | 606 | 41 | 15 | 62 | LLVM IR textual builder subset |
| `ziglogapi` | `stdlib/ext/compat-zig/ziglogapi.x` | 4 | 0 | 0 | 0 | X standard library compatibility layer: Zig log helpers |
| `zigmacho` | `stdlib/ext/compat-zig/zigmacho.x` | 0 | 0 | 0 | 262 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `zigmachoapi` | `stdlib/ext/compat-zig/zigmachoapi.x` | 1 | 1 | 0 | 0 | X standard library compatibility layer: Mach-O section helpers |
| `zigmachodecl` | `stdlib/ext/compat-zig/zigmachodecl.x` | 0 | 51 | 0 | 5 | X standard library compatibility layer: Zig 0.17 std.macho declarations |
| `zigmathapi` | `stdlib/ext/compat-zig/zigmathapi.x` | 58 | 0 | 0 | 0 | X standard library compatibility layer: Zig math helpers |
| `zigmathdecl` | `stdlib/ext/compat-zig/zigmathdecl.x` | 0 | 31 | 0 | 39 | X standard library compatibility layer: Zig 0.17 math declarations (std.math) |
| `zigmemapi` | `stdlib/ext/compat-zig/zigmemapi.x` | 47 | 0 | 0 | 0 | X standard library compatibility layer: Zig memory/list helpers |
| `zigmisc` | `stdlib/ext/compat-zig/zigmisc.x` | 83 | 7 | 0 | 0 | std.zig utilities |
| `zigmiscdecl` | `stdlib/ext/compat-zig/zigmiscdecl.x` | 0 | 100 | 0 | 0 | std.zig utility declaration records |
| `zigostypes` | `stdlib/ext/compat-zig/zigostypes.x` | 0 | 665 | 225 | 563 | X standard library compatibility layer: Zig OS/platform declarations |
| `zigotherdecl` | `stdlib/ext/compat-zig/zigotherdecl.x` | 0 | 91 | 4 | 56 | X standard library compatibility layer: Zig 0.17 misc declarations |
| `zigparse` | `stdlib/ext/compat-zig/zigparse.x` | 129 | 1 | 0 | 0 | Zig parser grammar production recognizers |
| `zigpdbdecl` | `stdlib/ext/compat-zig/zigpdbdecl.x` | 0 | 31 | 2 | 2 | X standard library compatibility layer: Zig 0.17 std.pdb declarations |
| `zigplan9` | `stdlib/ext/compat-zig/zigplan9.x` | 0 | 0 | 0 | 26 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `zigplan9api` | `stdlib/ext/compat-zig/zigplan9api.x` | 14 | 0 | 0 | 0 | X standard library compatibility layer: Plan 9 helpers |
| `zigplatapi` | `stdlib/ext/compat-zig/zigplatapi.x` | 159 | 0 | 0 | 0 | X standard library compatibility layer: Zig platform helpers |
| `zigposixapi` | `stdlib/ext/compat-zig/zigposixapi.x` | 56 | 0 | 0 | 0 | X standard library compatibility layer: Zig POSIX helpers |
| `zigposixtypes` | `stdlib/ext/compat-zig/zigposixtypes.x` | 0 | 93 | 1 | 72 | X standard library compatibility layer: Zig 0.17 std.posix declarations |
| `zigprocessapi` | `stdlib/ext/compat-zig/zigprocessapi.x` | 20 | 0 | 0 | 0 | X standard library compatibility layer: Zig process helpers |
| `zigprocessdecl` | `stdlib/ext/compat-zig/zigprocessdecl.x` | 0 | 33 | 4 | 38 | X standard library compatibility layer: Zig 0.17 process declarations (std.process) |
| `zigprogress` | `stdlib/ext/compat-zig/zigprogress.x` | 13 | 11 | 2 | 2 | Zig-style progress reporting primitives |
| `zigrender` | `stdlib/ext/compat-zig/zigrender.x` | 28 | 3 | 0 | 0 | Zig AST rendering writer |
| `zigspirv` | `stdlib/ext/compat-zig/zigspirv.x` | 27 | 3 | 1 | 0 | SPIR-V builtin declarations |
| `zigsrc` | `stdlib/ext/compat-zig/zigsrc.x` | 45 | 2 | 0 | 0 | Zig source helper primitives |
| `zigtarget` | `stdlib/ext/compat-zig/zigtarget.x` | 234 | 9 | 36 | 0 | Zig target architecture, OS, ABI and CPU model data |
| `zigtzapi` | `stdlib/ext/compat-zig/zigtzapi.x` | 4 | 0 | 0 | 0 | X standard library compatibility layer: Zig TZif time-type flag helpers |
| `ziguefi` | `stdlib/ext/compat-zig/ziguefi.x` | 0 | 0 | 0 | 13 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `ziguefiapi` | `stdlib/ext/compat-zig/ziguefiapi.x` | 19 | 2 | 0 | 0 | X standard library compatibility layer: Zig UEFI helpers |
| `ziguniapi` | `stdlib/ext/compat-zig/ziguniapi.x` | 15 | 0 | 0 | 0 | X standard library compatibility layer: Zig Unicode helpers |
| `zigvalgrind` | `stdlib/ext/compat-zig/zigvalgrind.x` | 58 | 4 | 1 | 2 | Valgrind client request surface |
| `zigwasi` | `stdlib/ext/compat-zig/zigwasi.x` | 0 | 0 | 0 | 6 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `zigwinapi` | `stdlib/ext/compat-zig/zigwinapi.x` | 65 | 4 | 0 | 1 | X standard library compatibility layer: Zig Windows helpers |
| `zigwindows` | `stdlib/ext/compat-zig/zigwindows.x` | 0 | 0 | 0 | 204 | Zig 0.17 platform constants Values are genuine constants evaluated from the Zig 0.17.1 stdlib for the target platform. |
| `zigzig3` | `stdlib/ext/compat-zig/zigzig3.x` | 56 | 15 | 0 | 0 | remaining std.zig compiler/build/helper APIs |
| `zigzir` | `stdlib/ext/compat-zig/zigzir.x` | 73 | 137 | 1 | 0 | Zig ZIR container and helper types |
| `zigzoir` | `stdlib/ext/compat-zig/zigzoir.x` | 7 | 3 | 0 | 0 | Zoir container helper types |
| `zigzonapi` | `stdlib/ext/compat-zig/zigzonapi.x` | 13 | 0 | 0 | 0 | X standard library compatibility layer: Zig ZON serializer helpers |
| `zjson2` | `stdlib/ext/compat-zig/zjson2.x` | 34 | 2 | 0 | 0 | std.json Scanner and Stringify helpers |
| `zlogalg` | `stdlib/ext/compat-zig/zlogalg.x` | 4 | 1 | 0 | 0 | remaining std.log terminal/scoped formatting helpers |
| `zlzma2alg` | `stdlib/ext/compat-zig/zlzma2alg.x` | 22 | 3 | 0 | 0 | LZMA2 accumulation buffer, uncompressed-chunk decoder, and XZ stream header/buffer ownership helpers. |
| `zlzmaalg` | `stdlib/ext/compat-zig/zlzmaalg.x` | 57 | 10 | 0 | 0 | LZMA decoder primitives and stream state helpers from std.compress.lzma. Implements the real LZMA range decoder, bit-tree/len decoders, circular dictionary, header parsin |
| `zmem2` | `stdlib/ext/compat-zig/zmem2.x` | 27 | 5 | 0 | 0 | remaining std.mem iterator/helper operations |
| `zmetaalg` | `stdlib/ext/compat-zig/zmetaalg.x` | 21 | 3 | 0 | 0 | runtime type-descriptor helpers equivalent in spirit to std.meta reflection queries. X performs reflection at runtime through explicit descriptors rather than Zig comptim |
| `zmiscalg` | `stdlib/ext/compat-zig/zmiscalg.x` | 14 | 4 | 0 | 0 | remaining miscellaneous Zig std helpers: singly-linked insert-after, bit stack capacity, map pointer-stability locks, URI resolution/default format config, wasm block typ |
| `zprocess2` | `stdlib/ext/compat-zig/zprocess2.x` | 46 | 5 | 0 | 0 | std.process args/environ/preopens helpers |
| `zrandomalg` | `stdlib/ext/compat-zig/zrandomalg.x` | 5 | 1 | 0 | 2 | remaining std.Random ziggurat/IoSource helpers |
| `zsimdalg` | `stdlib/ext/compat-zig/zsimdalg.x` | 3 | 1 | 0 | 0 | SIMD index/count integer-width helpers corresponding to std.simd.VectorIndex and std.simd.VectorCount. |
| `zstdalg` | `stdlib/ext/compat-zig/zstdalg.x` | 50 | 15 | 0 | 0 | Zstandard frame/header, Huffman, FSE table, literals and sequences primitives from std.compress.zstd.Decompress. Implements RFC 8878 header/table parsing and validation;  |
| `ztestalg` | `stdlib/ext/compat-zig/ztestalg.x` | 29 | 4 | 0 | 0 | std.testing allocator/Smith helpers |
| `ztimealg` | `stdlib/ext/compat-zig/ztimealg.x` | 3 | 3 | 1 | 23 | std.time.epoch declarations |
| `ztzalg` | `stdlib/ext/compat-zig/ztzalg.x` | 8 | 3 | 0 | 0 | TZif (v1/v2/v3) timezone file parser Implements the RFC 8536 header and transition/type/abbreviation records. |
| `zunicode2` | `stdlib/ext/compat-zig/zunicode2.x` | 31 | 3 | 0 | 0 | WTF-8 / WTF-16LE / UTF-16LE helpers |
| `zzonalg` | `stdlib/ext/compat-zig/zzonalg.x` | 25 | 2 | 0 | 0 | ZON dynamic parsing/formatting operations ZON values are represented dynamically as JsonValue; typed Zig comptime lowering is outside X's runtime model. ZOIR decoding rep |

#### ext/compression — DEFLATE/GZip/Zlib/BZip2/LZW 与 tar/zip 归档（8 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `bzip2` | `stdlib/ext/compression/bzip2.x` | 16 | 8 | 0 | 2 | BZip2 stream container and decompression helpers (compress/bzip2 compatibility): validates the "BZh" stream header and block size digit and decodes complete bzip2 streams |
| `compression` | `stdlib/ext/compression/compression.x` | 42 | 3 | 0 | 0 | DEFLATE, zlib and gzip compression |
| `flate` | `stdlib/ext/compression/flate.x` | 17 | 6 | 0 | 5 | DEFLATE stream helpers mirroring compress/flate: compression levels, stored/fixed Huffman reading and writing backed by compression.x. |
| `gzip` | `stdlib/ext/compression/gzip.x` | 23 | 3 | 0 | 5 | gzip stream helpers mirroring compress/gzip (RFC 1952) backed by compression.x. |
| `lzw` | `stdlib/ext/compression/lzw.x` | 15 | 2 | 0 | 2 | LZW compression/decompression (compress/lzw): variable-width LSB-first code packing compatible with TIFF/GIF style streams. |
| `tar` | `stdlib/ext/compression/tar.x` | 54 | 6 | 0 | 18 | — |
| `zip` | `stdlib/ext/compression/zip.x` | 58 | 7 | 0 | 1 | — |
| `zlib` | `stdlib/ext/compression/zlib.x` | 14 | 2 | 0 | 5 | zlib stream helpers mirroring compress/zlib (RFC 1950) backed by compression.x. |

#### ext/crypto — 散列、密码、密钥交换、签名、PKI 与 ASN.1（22 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `aes` | `stdlib/ext/crypto/aes.x` | 48 | 5 | 0 | 6 | AES block cipher, modes of operation, and GCM AEAD |
| `asn1` | `stdlib/ext/crypto/asn1.x` | 23 | 7 | 0 | 23 | ASN.1 DER encoder/decoder helpers (encoding/asn1): TLV parsing, universal tag constants, OID formatting, bit string alignment and DER marshaling of integers, octet string |
| `chacha` | `stdlib/ext/crypto/chacha.x` | 11 | 0 | 0 | 4 | ChaCha20 stream cipher, Poly1305 MAC, and the ChaCha20-Poly1305 AEAD construction (RFC 8439). |
| `cipherx` | `stdlib/ext/crypto/cipherx.x` | 9 | 4 | 0 | 0 | cipher BlockMode and stream wrappers |
| `crypto` | `stdlib/ext/crypto/crypto.x` | 59 | 0 | 0 | 20 | cryptographic primitives |
| `des` | `stdlib/ext/crypto/des.x` | 26 | 3 | 0 | 1 | DES and Triple DES block cipher |
| `dsa` | `stdlib/ext/crypto/dsa.x` | 9 | 3 | 0 | 4 | Digital Signature Algorithm |
| `ecdh` | `stdlib/ext/crypto/ecdh.x` | 23 | 3 | 0 | 0 | Elliptic Curve Diffie-Hellman |
| `ecdsa` | `stdlib/ext/crypto/ecdsa.x` | 39 | 3 | 0 | 1 | ECDSA over NIST curves P-256, P-384 and P-521 |
| `ed25519` | `stdlib/ext/crypto/ed25519.x` | 26 | 4 | 0 | 6 | Ed25519 signatures (RFC 8032) |
| `elliptic` | `stdlib/ext/crypto/elliptic.x` | 29 | 3 | 0 | 1 | short Weierstrass elliptic curve arithmetic for NIST P-256 (secp256r1) using bigint modular arithmetic |
| `fips140` | `stdlib/ext/crypto/fips140.x` | 4 | 0 | 0 | 0 | FIPS 140-3 mode status |
| `gocryptox` | `stdlib/ext/crypto/gocryptox.x` | 31 | 12 | 0 | 21 | Go crypto package common constants and interfaces |
| `hpke` | `stdlib/ext/crypto/hpke.x` | 89 | 8 | 0 | 0 | HPKE (RFC 9180) base mode, module hpke |
| `mldsa` | `stdlib/ext/crypto/mldsa.x` | 69 | 5 | 0 | 14 | ML-DSA post-quantum signatures (FIPS 204) |
| `mlkem` | `stdlib/ext/crypto/mlkem.x` | 54 | 6 | 0 | 6 | ML-KEM (FIPS 203) module mlkem |
| `mlkemtest` | `stdlib/ext/crypto/mlkemtest.x` | 3 | 0 | 0 | 0 | Go crypto/mlkem/mlkemtest deterministic encapsulation |
| `rc4` | `stdlib/ext/crypto/rc4.x` | 6 | 2 | 0 | 0 | RC4 stream cipher |
| `rsa` | `stdlib/ext/crypto/rsa.x` | 41 | 7 | 0 | 2 | RSA PKCS#1 v1.5 encryption and signatures using bigint modular exponentiation |
| `sha3` | `stdlib/ext/crypto/sha3.x` | 35 | 2 | 0 | 2 | SHAKE128/256 and cSHAKE128/256 extendable-output functions (FIPS 202, NIST SP 800-185) |
| `subtle` | `stdlib/ext/crypto/subtle.x` | 1 | 0 | 0 | 0 | constant-time helpers |
| `x25519` | `stdlib/ext/crypto/x25519.x` | 21 | 0 | 0 | 2 | X25519 Diffie-Hellman key agreement (RFC 7748) |

#### ext/database — SQL 核心与驱动接口（2 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `sql` | `stdlib/ext/database/sql.x` | 134 | 28 | 1 | 14 | database/sql style database access |
| `sqldriver` | `stdlib/ext/database/sqldriver.x` | 56 | 13 | 0 | 0 | database/sql/driver interfaces and in-memory driver implementation |

#### ext/debug — DWARF/栈回溯/剖析与可执行文件格式（17 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `dwarf` | `stdlib/ext/debug/dwarf.x` | 133 | 43 | 0 | 210 | Go-compatible debug/dwarf interface in module dwarf |
| `elf` | `stdlib/ext/debug/elf.x` | 108 | 33 | 0 | 1493 | Go-compatible debug/elf interface in module elf |
| `hexdump` | `stdlib/ext/debug/hexdump.x` | 13 | 4 | 0 | 0 | encoding/hex extras |
| `macho` | `stdlib/ext/debug/macho.x` | 70 | 33 | 1 | 85 | Go-compatible debug/macho interface in module macho |
| `objcx` | `stdlib/ext/debug/objcx.x` | 6 | 2 | 0 | 0 | Objective-C symbol handles |
| `pe` | `stdlib/ext/debug/pe.x` | 38 | 17 | 0 | 97 | Go-compatible debug/pe interface in module pe |
| `plan9obj` | `stdlib/ext/debug/plan9obj.x` | 14 | 6 | 0 | 4 | Go-compatible debug/plan9obj interface in module plan9obj |
| `profile` | `stdlib/ext/debug/profile.x` | 8 | 0 | 0 | 0 | X standard library compatibility layer: cooperative CPU profiling hooks |
| `progressx` | `stdlib/ext/debug/progressx.x` | 10 | 1 | 0 | 0 | lightweight progress tree nodes |
| `rdebug` | `stdlib/ext/debug/rdebug.x` | 27 | 6 | 0 | 1 | X standard library compatibility layer: Go runtime/debug |
| `rmetrics` | `stdlib/ext/debug/rmetrics.x` | 21 | 4 | 0 | 4 | X standard library compatibility layer: Go runtime/metrics |
| `rpprof` | `stdlib/ext/debug/rpprof.x` | 41 | 6 | 0 | 2 | X standard library compatibility layer: Go runtime/pprof |
| `rtrace` | `stdlib/ext/debug/rtrace.x` | 31 | 6 | 0 | 2 | X standard library compatibility layer: Go runtime/trace |
| `stacktrace` | `stdlib/ext/debug/stacktrace.x` | 4 | 0 | 0 | 0 | X standard library compatibility layer: stack backtraces |
| `testx` | `stdlib/ext/debug/testx.x` | 3 | 0 | 0 | 0 | extra testing assertions |
| `zigdebug` | `stdlib/ext/debug/zigdebug.x` | 160 | 100 | 0 | 0 | std.debug panic, trace and coverage helpers |
| `zigdebug2` | `stdlib/ext/debug/zigdebug2.x` | 128 | 23 | 0 | 0 | additional std.debug helpers |

#### ext/http — HTTP/1.1 客户端/服务端、URL、MIME、邮件、RPC、HTML 与 WebSocket（20 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `cgi` | `stdlib/ext/http/cgi.x` | 19 | 2 | 0 | 0 | Go net/http/cgi |
| `cookiejar` | `stdlib/ext/http/cookiejar.x` | 30 | 4 | 0 | 0 | HTTP cookie jar |
| `fcgi` | `stdlib/ext/http/fcgi.x` | 29 | 4 | 0 | 24 | Go net/http/fcgi |
| `html` | `stdlib/ext/http/html.x` | 8 | 1 | 0 | 0 | HTML escaping helpers (html package): escape/unescape text for HTML content. |
| `http` | `stdlib/ext/http/http.x` | 88 | 9 | 0 | 71 | HTTP/1.1 client/server subset and URL handling |
| `httppprof` | `stdlib/ext/http/httppprof.x` | 15 | 1 | 0 | 0 | Go net/http/pprof |
| `httptest` | `stdlib/ext/http/httptest.x` | 8 | 1 | 0 | 1 | HTTP test helpers |
| `httptrace` | `stdlib/ext/http/httptrace.x` | 23 | 6 | 0 | 2 | Go net/http/httptrace compatibility |
| `httputil` | `stdlib/ext/http/httputil.x` | 49 | 7 | 0 | 0 | Go net/http/httputil |
| `jsonrpc` | `stdlib/ext/http/jsonrpc.x` | 14 | 2 | 0 | 0 | Go-compatible net/rpc/jsonrpc codec (JSON-RPC 1.0) |
| `mail` | `stdlib/ext/http/mail.x` | 50 | 5 | 0 | 1 | Internet message and address parsing |
| `mime` | `stdlib/ext/http/mime.x` | 21 | 3 | 0 | 4 | MIME media type helpers (mime): parsing and formatting Content-Type values, extension registries and RFC 2047 word decoding. |
| `multipart` | `stdlib/ext/http/multipart.x` | 41 | 6 | 0 | 1 | MIME multipart reader/writer |
| `nethttp` | `stdlib/ext/http/nethttp.x` | 489 | 48 | 1 | 46 | Go net/http compatible HTTP/1.1 stack |
| `nethttptest` | `stdlib/ext/http/nethttptest.x` | 18 | 1 | 0 | 2 | Go net/http/httptest server support |
| `qprint` | `stdlib/ext/http/qprint.x` | 10 | 2 | 0 | 0 | Quoted-printable encoding and decoding (mime/quotedprintable). |
| `rpc` | `stdlib/ext/http/rpc.x` | 58 | 9 | 0 | 4 | Go-style net/rpc server/client over JSON-RPC 1.0 framing |
| `smtp` | `stdlib/ext/http/smtp.x` | 41 | 3 | 0 | 0 | SMTP client |
| `textproto` | `stdlib/ext/http/textproto.x` | 68 | 8 | 0 | 0 | text protocol support |
| `websocket` | `stdlib/ext/http/websocket.x` | 30 | 2 | 2 | 1 | RFC 6455 WebSocket client and server framing helpers |

#### ext/image — 图像、JPEG、GIF、调色板与绘制（6 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `draw` | `stdlib/ext/image/draw.x` | 13 | 3 | 1 | 2 | image/draw compositing |
| `gif` | `stdlib/ext/image/gif.x` | 21 | 3 | 0 | 3 | GIF89a encoder/decoder |
| `gifcodec` | `stdlib/ext/image/gifcodec.x` | 1 | 0 | 0 | 0 | GIF LZW helper |
| `image` | `stdlib/ext/image/image.x` | 280 | 37 | 0 | 28 | Image primitives and PNG codec (Go image / image/png capability): Point, Rectangle, RGBA color/alpha types, RGBA image buffers and a genuine non-interlaced 8-bit PNG deco |
| `jpeg` | `stdlib/ext/image/jpeg.x` | 44 | 7 | 0 | 1 | baseline JPEG decoder/encoder |
| `palette` | `stdlib/ext/image/palette.x` | 2 | 0 | 0 | 0 | Go image/color/palette presets |

#### ext/system — 运行时/操作系统集成、Windows 辅助与构建信息（13 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `binmax` | `stdlib/ext/system/binmax.x` | 17 | 4 | 0 | 1 | encoding/binary extras |
| `buildinfo` | `stdlib/ext/system/buildinfo.x` | 10 | 3 | 0 | 0 | Go-compatible debug/buildinfo interface in module buildinfo |
| `goplugin` | `stdlib/ext/system/goplugin.x` | 4 | 2 | 0 | 0 | X standard library compatibility layer: Go plugin |
| `goruntime` | `stdlib/ext/system/goruntime.x` | 37 | 7 | 0 | 1 | X standard library compatibility layer: Go runtime stack introspection and cooperative CPU profiling. |
| `gosyswin` | `stdlib/ext/system/gosyswin.x` | 50 | 6 | 0 | 0 | X standard library compatibility layer: Go syscall Windows core APIs |
| `gosyswin2` | `stdlib/ext/system/gosyswin2.x` | 49 | 11 | 0 | 0 | X standard library compatibility layer: Go syscall Windows security, registry, certificate, crypto, NetAPI and DNS helpers |
| `gowinffi` | `stdlib/ext/system/gowinffi.x` | 83 | 2 | 0 | 1 | X standard library compatibility layer: low-level Win32 FFI primitives |
| `gowinnet` | `stdlib/ext/system/gowinnet.x` | 54 | 11 | 1 | 1 | X standard library compatibility layer: Go syscall Windows networking APIs |
| `gurlx` | `stdlib/ext/system/gurlx.x` | 27 | 5 | 0 | 0 | Go net/url extensions |
| `guuid` | `stdlib/ext/system/guuid.x` | 20 | 1 | 0 | 0 | RFC 9562 / RFC 4122 UUID values |
| `rcover` | `stdlib/ext/system/rcover.x` | 6 | 0 | 0 | 0 | runtime/coverage counterparts |
| `runtime_ext` | `stdlib/ext/system/runtime_ext.x` | 71 | 12 | 0 | 6 | runtime introspection helpers |
| `synctest` | `stdlib/ext/system/synctest.x` | 3 | 0 | 0 | 0 | testing/synctest compatibility helpers |

#### ext/tls — TLS 1.3 与 X.509（6 个模块）

| 模块 | 文件 | 函数 | 记录 | choice | 常量 | 说明 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `pkix` | `stdlib/ext/tls/pkix.x` | 11 | 10 | 0 | 9 | ASN.1 structures shared with X.509 certificates (module pkix, after crypto/x509/pkix) |
| `tls` | `stdlib/ext/tls/tls.x` | 150 | 18 | 0 | 91 | TLS 1.3 client |
| `tls_ech` | `stdlib/ext/tls/tls_ech.x` | 38 | 10 | 0 | 1 | TLS Encrypted Client Hello |
| `tls_quic` | `stdlib/ext/tls/tls_quic.x` | 126 | 17 | 0 | 22 | TLS over QUIC handshake state machine |
| `tls_session` | `stdlib/ext/tls/tls_session.x` | 28 | 4 | 0 | 0 | TLS session state, resumption state and client cache |
| `x509` | `stdlib/ext/tls/x509.x` | 248 | 23 | 0 | 74 | ASN.1 DER, PEM, and X.509 certificates |

## 测试

标准库测试位于 `test/stdlib/*_test.x`，使用 `testing` 模块并对失败调用运行时错误路径（非零退出码）。语言特性测试位于 `test/language/`，使用 `python -I test/language/run.py` 运行。新增模块应同时添加覆盖其主要行为与错误路径的 `*_test.x`。

