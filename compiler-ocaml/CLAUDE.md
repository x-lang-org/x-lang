# CLAUDE.md — compiler-ocaml/

Guidance for working in this directory. The root `CLAUDE.md` and
`DESIGN_GOALS.md` (constitutional) still apply; `DESIGN_GOALS.md` wins
any conflict, then `docs/architecture/COMPILER_ARCHITECTURE_2026.md`
(XCA2), then this file.

## What this is

A parallel OCaml implementation of the X compiler following XCA2
(§5 architecture, §7.1 crate list, §8 milestones M0–M7), next to the
Rust compiler in `../compiler/`. It is an independent reference
implementation and differential-testing oracle partner — not a
replacement for the Rust compiler, and it must not change Rust code or
anything under `../examples/` (user-owned; root CLAUDE.md rules apply).

## Build & test

```bash
opam switch create . ocaml-base-compiler.5.2.1 dune.3.17.2   # once
eval $(opam env)
dune build
dune runtest                  # test/tests.ml
dune exec bin/x_cli.exe -- run ../examples/hello.x
dune exec bin/x_cli.exe -- check <file.x> [--message-format=json]
dune exec bin/x_cli.exe -- compile <file.x> --emit mir|c|llvm|js
python3 benchmarks/run_backends.py      # differential harness: interpreter vs each backend
```

Zero third-party dependencies: OCaml standard library only
(ADR-001/002/008). If a feature seems to need a library, implement the
small self-contained version instead and note it in README.md.

## Layout (XCA2 §7.1 → library)

| Library | XCA2 | Contents |
|---|---|---|
| `x_base` | §5.1 | Span, interner, FNV-1a, Diagnostic-as-data (+JSON) |
| `x_query` | §5.2 | Memoised queries: revision + changed_at, backdating, cycles, cancel |
| `x_abi` | §5.8 | 16 B XValue / 32 B header, targets (incl. wasm32), generated constants |
| `x_syntax` | §5.3 | Lossless lexer, green CST, recovery parser, formatter |
| `x_semantic` | §5.4 | HM inference (occurs check), effect rows, FIR, decision trees, `.xif` |
| `x_mir` | §5.5 | SSA MIR, Perceus 6 steps, RC-balance verifier, opt pipeline |
| `x_xir` | §5.6 | Dialect framework, verifier, conversion/legality |
| `x_codegen` | §5.7 | Backend contract for 12 backends: `c`, `llvm` (+wasm target), `js`, `zig`, `x86` (freestanding direct machine code → static ELF executable with its own syscalls + allocator; the Benchmarks Game "native" backend), `python`, `rust`, `ts`, `java`, `csharp`, `swift`, `erlang`. All 12 pass 10/10 in `benchmarks/run_backends.py`; Swift's runner falls back to a WSL-hosted toolchain when no native `swift` is on `PATH`. |
| `x_interpreter` | §5.13 | FIR interpreter — the differential oracle |
| `x_driver` | §5.12 | Stable Session API; every phase is a query |
| `x_package` | §5.14 | x.toml subset, lockfile, content-addressed cache |
| `x_conformance` | §5.15 | Interpreter-vs-backend consistency cases |

Dependency direction must stay acyclic (§7.3):
`x_base` is the only root; `x_driver` is the only library that knows
all backends; backends never depend on the driver.

## Invariants (do not break)

1. **Types are computed once** (in `x_semantic`). MIR/XIR consume FIR
   types; never re-infer types downstream.
2. **`Dynamic` is not a wildcard.** It unifies only with `Dynamic`
   (explicit `as` casts excepted). Assignable ≠ semantically equal.
3. **Unsupported ⇒ error, never silent wrong code.** Unknown ops,
   unsupported lowering constructs and illegal conversions produce
   diagnostics/verifier errors (XCA2 §5.5.7/§5.6.3). No placeholder `0`.
4. **CST is lossless:** concatenating token texts / CST replay equals
   the source byte-for-byte, including trivia.
5. **Every FIR node has a type and a span**; `verify_fir` must stay
   clean on well-typed programs. MIR/XIR verifiers run per pass in
   debug/CI (`verify_ir`), RC balance included.
6. **`--emit` uses the real pipeline** and the same query cache —
   no parallel divergent code path.
7. **Determinism:** sort by stable ids/strings; never let Hashtbl
   iteration order reach output.

## Adding a language feature

Follow root CLAUDE.md order: SPEC.md first, then lexer/parser
(`x_syntax`), semantic/FIR (`x_semantic`), interpreter (usually first —
it is the oracle), then MIR/XIR/backends with verifier coverage, plus a
conformance case in `test/tests.ml` (and `x_conformance` when it
crosses backends). Run `dune runtest` before finishing.
