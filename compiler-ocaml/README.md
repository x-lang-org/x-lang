# X Compiler in OCaml (`compiler-ocaml/`)

A parallel, independent implementation of the X compiler following
**XCA2** — `docs/architecture/COMPILER_ARCHITECTURE_2026.md` — written in
OCaml. It sits next to the Rust compiler in `compiler/` and shares the
X sources in `examples/` and `spec/` with it (this directory must never
modify those examples; see the root `CLAUDE.md`).

**Constitution:** `DESIGN_GOALS.md` outranks XCA2, which outranks this
README. Where this implementation deviates from XCA2 §5, the deviation is
listed under [Status and limitations](#status-and-limitations).

## Build and run

Requires OCaml ≥ 5.0 and Dune ≥ 3.0 (e.g. via opam). No third-party
libraries are used — the standard library only, mirroring ADR-001/002/008.

```bash
opam switch create . ocaml-base-compiler.5.2.1 dune.3.17.2
eval $(opam env)
dune build            # build everything, including bin/x_cli
dune runtest          # test/tests.ml: ~90 checks over all layers
dune exec bin/x_cli.exe -- run ../examples/hello.x
dune exec bin/x_cli.exe -- check ../examples/add.x
dune exec bin/x_cli.exe -- compile ../examples/basics/03_functions.x --emit mir
dune exec bin/x_cli.exe -- run ../examples/functional/recursion.x   # prints 5050
python3 benchmarks/run_benchmarks.py   # Benchmarks Game via freestanding x86 ELF: 10/10
python3 benchmarks/run_backends.py     # all 12 registered backends: 10/10 each
```

The executable is the thin CLI of §5.10.1:

```text
x run <file.x>                          interpret FIR (semantic oracle)
x check <file.x> [--message-format=json]
x compile <file.x> [-o out] [--backend c|llvm|js|zig|x86|python|rust|ts|java|csharp|swift|erlang]
              [--emit tokens|cst|ast|hir|fir|mir|mir-opt|xir|xir-legal|c|llvm|js]
              [--target wasm32-wasi] [--no-link] [--no-verify]
x precompile <file.x> [--format=json|text]
x iface <file.x> [--json] [-o out.xif]
x format <file.x>
x explain E0308
```

`--emit` reads results from the same query cache and the same pass
options as a real compile (§5.10.2) — there is no second, divergent
pipeline.

## Architecture (XCA2 §5/§7.1 → OCaml libraries)

```text
source .x
  -> x_syntax   lossless CST (green tree, trivia kept) + error recovery
  -> x_semantic HIR facade -> HM inference (union-find, occurs check)
                  -> FIR (typed, decision trees, effect evidence)
  -> .xif       x_semantic binary interface (magic XIF1, round-trip)
  -> x_mir      SSA CFG (block-arg phi) -> Perceus 6 steps -> optimise
  -> x_xir      dialects x.core/x.mir/x.rc/x.effect/x.abi/x.target
  -> x_codegen  Backend contract: legalise + emit (12 registered backends)
  -> link       driver runs the backend link command

x_query   memoised queries over x_base (revision, changed_at, backdating,
          cycle detection, cancellation) — shared by CLI/tests/LSP-style
          embedding through x_driver's stable Session (ADR-014)
x_abi     single layout authority: XValue 16 B, heap header 32 B, target
          specs (incl. wasm32), generated C/Zig constants
x_interpreter  FIR interpreter = differential oracle (ADR-015)
x_package workspace/x.toml parsing, lockfile, content-addressed cache
x_conformance interpreter-vs-backend consistency cases (ADR-017)
x_driver  Session API + pipeline orchestration (the only module that
          knows every backend, §7.3 rule 4)
```

Dependency direction is acyclic, exactly §7.3:

```text
x_base <- x_query, x_abi, x_syntax
x_syntax + x_base <- x_semantic <- x_mir <- x_xir (+ x_abi)
x_xir + x_abi <- x_codegen ; x_semantic + x_abi <- x_interpreter
everything <- x_driver <- x_package, x_conformance
```

### What each layer guarantees

| Layer | XCA2 | Guarantee implemented here |
|---|---|---|
| `x_base` | §5.1 | Span/DefId/interner, FNV-1a, `Diagnostic` as data with stable codes + JSON |
| `x_query` | §5.2, ADR-001 | Input/derived queries, revision + `changed_at` invalidation with backdating, cycle errors, cancellation flag |
| `x_syntax` | §5.3, ADR-002 | Lossless token stream (concatenation == source), green CST, recovery at item/statement level, token-prefix incremental reuse, CST validator |
| `x_semantic` | §5.4, ADR-003/007/011 | HM inference once (union-find + occurs), `Dynamic` is *not* a wildcard (explicit `as` only), assignable ≠ semantically equal, effect rows + evidence-passing FIR, decision trees + exhaustiveness warnings, FIR verifier, `.xif` v1 binary round-trip |
| `x_mir` | §5.5, ADR-004/005 | SSA by renaming + block-arg phi joins, verifier (single-assignment, def-before-use), Perceus steps 1–6 (borrow modes, dup/drop from liveness, reuse, drop names, RC elision with verifier, atomicity flags), RC-balance verifier, const-fold/copy-prop/DCE/simplify-cfg pipeline with per-pass verification |
| `x_xir` | §5.6, ADR-008 | Six dialects, verifier (terminators, arg counts, `x.target` gating), pattern conversion (`x.mir`→`x.rc`, aggregates→`x.rc.alloc`, effect calls→`x.effect.perform`), illegal-op errors with location |
| `x_abi` | §5.8 | 16 B value / 32 B header single source, layout computation, target parsing incl. `wasm32-wasi`, C/Zig constant generation with static asserts |
| `x_codegen` | §5.7, ADR-009/013 | Capabilities + legalise + emit contract for 12 backends: `c`, `llvm`, `js`, `zig`, `x86`, `python`, `rust`, `ts`, `java`, `csharp`, `swift`, `erlang`; every backend passes `10/10` differential Benchmarks Game runs in `benchmarks/run_backends.py` |
| `x_interpreter` | §5.13, ADR-015 | Full-subset FIR evaluation: closures over cells, `?` propagation, match/when, loops, effects (`needs`/`given`), string interpolation |
| `x_driver` | §5.12, ADR-014 | Stable `Session` API (`set_source`, `check`, `compile_emit`, `run_interpreted`, `diagnostics`, `definition_at`, `cancel`); everything a query (`cst/fir/mir/mir-opt/xir`) |
| `x_package` | §5.14, ADR-016 | Minimal `x.toml` workspace/deps parsing, sorted lockfile round-trip, content-addressed cache keyed by (toolchain, target, profile, source hash, dep hashes, flags) |
| `x_conformance` | §5.15, ADR-017 | Cases run through the interpreter oracle and checked against Tier1 emission; type-rejection expectations via diagnostic codes |

## Status and limitations (honest inventory)

Migration milestones (§8): **M0** baseline docs ✔ (this directory),
**M1** query skeleton ✔ (`x_query` + `x_driver`), **M2** lossless CST ✔
(+ basic formatter; no LSP server yet), **M3** FIR + `.xif` ✔ (single
crate; cross-crate `.xif` consumption is the next step), **M4** SSA MIR +
Perceus ✔ for the lowering subset below, **M5** XIR + backend contract ✔
(12 backends registered and emitting; all 12 executed 10/10 — see below), **M6** package CAS
minimal ✔, LLVM `wasm32-wasi` target emission ✔ (linking via clang is
the driver's job), **M7** driver Session API ✔ (subprocess/Wasm/C-ABI
driver forms and registry client are future work).

Deliberate subset boundaries — each one *errors loudly* instead of
emitting wrong code (§5.5.7, §5.6.3):

- **MIR lowering subset:** literals, locals, calls, operators, field/
  index, lists/records/constructors, let/assign (SSA-renamed), blocks,
  `if` diamonds (multi-variable phi merges), `while`/`for` loops
  (loop-carried phis), ranges, `match`/`when` decision chains, list
  push/set/len, `return`, casts, effect ops. Lambdas/closures are
  lowered by the interpreter (full semantics) and recorded as MIR
  lowering errors; they are not silently compiled.
- **Backends (12 registered):** `c`, `llvm`, `js`, `zig`, `x86`,
  `python`, `rust`, `ts`, `java`, `csharp`, `swift`, `erlang`. The
  x86-64 native backend (`x_codegen/x86_backend.ml`) emits **freestanding
  machine code**: a static ELF executable with its own `_start`, syscall
  layer, bump allocator and hand-written string/format/print routines
  ("libx"), linked against nothing — no libc, no libm, no `cc`. The 12
  helper routines formerly named `xrt_*` are now in-object `x_*`
  routines resolved at emit time; any external symbol without an
  in-object implementation is a compile error. All ten Benchmarks Game
  programs pass byte-identically to the interpreter through it
  (`python3 benchmarks/run_benchmarks.py`), and all twelve backends pass
  the same ten programs through `python3 benchmarks/run_backends.py`
  (120/120 differential checks).
- **Decision trees** compile the first pattern column (literals,
  constructors, wildcard); nested patterns are matched by the
  interpreter arm-by-arm.
- **Queries are sequential** (deterministic; parallel execution per
  §5.2.2 is future work — OCaml domains would carry the same cache keys).
- **Effect rows** are closed sets (no row polymorphism yet); one-shot
  evidence is explicit in FIR (`F_effect_op` with `handler_<Effect>`).
- **Formatter** prints from the AST facade deterministically
  (fixed-point on the tested subset); trivia-preserving CST formatting
  is future work.

## Layout

```text
compiler-ocaml/
  x_base/ x_query/ x_abi/ x_syntax/ x_semantic/ x_mir/ x_xir/
  x_codegen/ x_interpreter/ x_driver/ x_package/ x_conformance/
  bin/x_cli.ml        thin CLI over X_driver
  test/tests.ml       layer-by-layer checks (dune runtest)
  README.md  CLAUDE.md
```
