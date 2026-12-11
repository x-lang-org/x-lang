# xllvm — X compiler with a C23 frontend, MLIR middle layer and a single LLVM backend

`xllvm/` is a parallel implementation of the X language toolchain, built from
scratch alongside the Rust `compiler/` workspace. It targets exactly one
machine-language backend: **LLVM IR**. The frontend and middle layer are C23;
the only C++23 in the project is a small optional glue file that can drive a
real `mlir-opt` binary.

```
.x source (+ imported xlib modules)
  → C23 lexer / parser            (src/lexer.c, src/parser.c)
  → typed AST + resolved slots    (src/sema.c)
  → MLIR op tree                  (src/mlir_gen.c, include/xllvm/mlir.h)
  → .mlir text                    (src/mlir_print.c)
  → LLVM IR (.ll)                 (src/mlir_lower.c, or real mlir-opt via glue)
  → executable                    (clang / zig cc + libx)
```

The emitted IR uses the `func`, `arith`, `memref`, `vector`, `cf` and `llvm`
dialect concepts. `--emit-mlir`/`--emit-llvm` write the intermediate text for
inspection. When `--mlir-opt <path>` is given and the binary is runnable, the
module is lowered through the standard MLIR conversion pipeline instead of the
built-in textual lowerer; otherwise the built-in lowerer (same semantics for
the supported op set) is used, so no MLIR installation is required.

## Build

Bazel (tested with Bazel 9.3.3) and a C23-capable compiler:

* Windows: MSVC 2022 Build Tools (`/std:clatest`, `/std:c++latest`)
* POSIX: gcc/clang (`-std=c23`, `-std=c++23`)

```bash
cd xllvm
bazel build //:xllvm
# binary: bazel-bin/xllvm[.exe]
```

Linking an executable needs an LLVM-based C driver on `PATH`: `clang`, `zig cc`
(Zig 0.16+, tested 0.17.1) or `gcc`. `cc` can be overridden with `--cc <cmd>` or
`$XLLVM_CC`. Zig ships LLVM, so a separate LLVM installation is not needed.

## Usage

```bash
xllvm compile prog.x -o prog            # MLIR -> LLVM IR -> executable
xllvm compile prog.x -o prog --no-link  # stop after writing prog.ll
xllvm compile prog.x --emit-mlir out.mlir
xllvm compile prog.x --emit-llvm out.ll
xllvm compile lib.x --emit-library -o lib  # emit lib.mlir and lib.ll
```

`import xlib.hash` / `module xlib.hash` resolve relative to the main source
file (`xlib/hash.x`); `import std.*` names are provided by compiler builtins.

## Supported X subset

Modules/imports/exports, `const`, `let`/`let mut`/`let mutable`, hex and
character literals, bitwise `& | ^ ~ << >>` (logical `>>` on the 64-bit
pattern), `and`/`or`/`not`, `as` casts (including `[] as [T]`), classes with
fields and methods, `new` constructors and positional constructors for classes
without `new`, `this`, `unsafe { }`, `external "c" function`, pointer types,
function types, dynamic arrays `[T]` (`push`, `length()`), fixed arrays
`[T; N]`, array literals, string indexing/substring/length/concatenation/
equality, `if` statements and expressions (including trailing if-expressions
as function values), `while`, `loop`, `for x in a..b`, `break`/`continue`,
`return`, top-level `let` globals.

## Runtime ABI (libx)

The driver compiles the X runtime modules imported by `library/libx/libx.x`
into LLVM IR and includes them in the link. Set `XLLVM_LIBX_DIR` to the
directory containing that entry file when running outside the source tree.

Dynamic arrays are `XArr { i64 len; i64 cap; i64 esize; u8 *data }` with
8-byte elements. Helpers include `x_array_new`, `x_array_filled_{i64,f64,ptr}`,
`x_array_push_*`, `x_array_len`, `x_list_get/set_{int,double}_unchecked`,
`x_fabs`, `x_now_ns` (QPC / `CLOCK_MONOTONIC`), `x_substring`,
`x_str_eq`, `x_string_length`, and the deterministic inline task pool
(`x_task_pool_create/parallel_for/destroy`).

Entry order: LLVM `@main(argc, argv)` → `x_runtime_init` → `x_top_level_init`
(top-level statements/globals) → `x_user_main` → truncate the i64 status to
i32. A `main` without an integer return type exits 0.

Classes are heap structs (`%struct.Name`); fields are 8 bytes except `boolean`
(1 byte) and fixed arrays `[N x T]` (`N*8` bytes), with natural alignment so
the malloc size matches the LLVM struct size.

## Tests

```bash
# Frontend regressions, Benchmarks Game, voxel TOML, NPB, LangArena, Euler
python xllvm/tests/run_tests.py

# Benchmarks Game only (independent Python oracles)
python xllvm/tests/run_benchmarks.py

# Full Benchmarks Game TOML suite: all 10 programs, expected stdout
python xllvm/tests/run_benchmarks_game.py

# Voxel TOML smoke tests only
python xllvm/tests/run_voxel_toml.py

# NAS NPB 3.3 (serial, class S): EP, IS, CG, MG, FT, BT, SP, LU
python xllvm/tests/npb/run.py

# LangArena (50 configurations) and Project Euler (problems 1-20)
python xllvm/tests/langarena/run.py
python xllvm/tests/euler/run.py

# SPEC CPU 2026 driver (needs a licensed SPEC tree; see the README there)
python xllvm/tests/spec_cpu2026/run.py

# Full voxel suite: all 28 kernels, checksums compared with C, Zig and Rust
python tests/benchmarks_voxel/bench.py --xllvm-only --scale smoke
```

Current status:

* Benchmarks Game: all 10 programs in `tests/benchmarks_game/*.toml`
  (binary-trees, fannkuch-redux, fasta, k-nucleotide, mandelbrot, n-body,
  pidigits, regex-redux, reverse-complement, spectral-norm) compile, run with
  their stdin fixtures and satisfy every `output_contains` check; the four
  float/recursion kernels are additionally validated against independent
  Python oracles by `run_benchmarks.py`.
* Voxel: all 28 kernels in `tests/benchmarks_voxel/x/` produce checksums
  bit-identical to the C reference (and to the Zig/Rust reference lanes), at
  both the `smoke` and `scaled` scales, and all 11
  `tests/benchmarks_voxel/*.toml` smoke tests match their expected exit codes
  and stdout exactly.
* `bench.py --xllvm-only` reports `all lanes produce identical checksums` for
  all 28 kernels (28/28 match).
* NAS NPB 3.3 class S: all 8 serial kernels (EP, IS, CG, MG, FT, BT, SP, LU)
  pass — each prints `Verification = SUCCESSFUL` and matches the official
  reference values (residual/error norms, FT checksums, CG zeta, MG L2 norm,
  LU surface integral) within the verification epsilon.
* LangArena: 50/50 configurations match the reference checksums.
* Project Euler: problems 1-20 all match the official answers.
* SPEC CPU: the SPEC CPU 2026 suites are proprietary and distributed only
  under a paid license from SPEC (https://www.spec.org/) to member
  organizations; their sources, inputs and expected answers are not publicly
  obtainable, so no SPEC CPU result can be produced or claimed here without
  such a license (see `tests/spec_cpu2026/README.md`).

The `core` lowering is deliberately textual and self-contained: `.mlir` is a
first-class intermediate artifact, but no MLIR library is linked into the
compiler or runtime.
