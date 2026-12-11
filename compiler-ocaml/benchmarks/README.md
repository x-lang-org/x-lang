# Benchmarks Game — OCaml backends

The ten benchmarks from the [Computer Language Benchmarks Game](https://benchmarksgame-team.pages.debian.net/benchmarksgame/index.html),
as measured by this repository's suite in `tests/benchmarks_game/*.toml`:
`binary-trees`, `fannkuch-redux`, `fasta`, `k-nucleotide`, `mandelbrot`,
`n-body`, `pidigits`, `regex-redux`, `reverse-complement`, `spectral-norm`.

Each `<name>.x` in this directory is a port of the corresponding
repository benchmark (same parameters, same algorithms, same printed
output) to the language subset supported end-to-end by the OCaml
compiler's native backend. Inputs (for the stdin-driven benchmarks) and
expected output substrings are read from the suite TOMLs — there is a
single source of truth.

## Run

```bash
# from compiler-ocaml/, after `dune build`
python3 benchmarks/run_benchmarks.py                 # all ten
python3 benchmarks/run_benchmarks.py --only n-body pidigits
python3 benchmarks/run_benchmarks.py --timeout 60   # per-command timeout
```

For each benchmark the harness:

1. runs the FIR interpreter (the semantic oracle, ADR-015),
2. compiles with the **x86-64 native backend** (`x_cli compile
   --backend x86`: XIR → x86-64 machine code → a **static ELF
   executable**; no C compiler, no linker, no libc — the backend emits
   its own `_start`, syscall layer, bump allocator and string/print
   routines, collectively the freestanding "libx" runtime),
3. runs the executable directly,
4. requires **byte-identical** interpreter/native outputs and the TOML
   suite's expected substrings in the native output.

The x86-64 backend targets System V / Linux; on Windows hosts the run
step happens inside WSL Ubuntu (the artifact is a Linux ELF either way).

For every registered backend, run:

```bash
python3 benchmarks/run_backends.py
python3 benchmarks/run_backends.py --backends c x86 llvm js ts zig rust python java csharp swift erlang
```

Each backend is checked against the same interpreter oracle and the same
suite TOML expectations. All twelve pass 10/10 on this host. Swift is
the only backend whose runner needs a fallback: when no native `swift`
is on `PATH`, `runner_swift` invokes a Swift 6.1 toolchain extracted
under WSL through `wsl.exe -d Ubuntu` (set up for this host with
`swiftlang`/`libswiftlang` 6.1.3 Ubuntu packages extracted to
`/tmp/swift-root`); install Swift on `PATH` to use the direct path.

## Result (2026-12-10, Windows x86_64 + WSL Ubuntu run, OCaml 5.2.1)

The native binary is a freestanding static ELF: `ldd` reports "not a
dynamic executable" and the artifact contains no libc symbol names.

```text
PASS binary-trees: interp 0.07s, compile 0.02s, native 2.59s, 213 bytes
PASS fannkuch-redux: interp 0.11s, compile 0.02s, native 0.11s, 24 bytes
PASS fasta: interp 0.02s, compile 0.02s, native 0.24s, 3128 bytes
PASS k-nucleotide: interp 0.02s, compile 0.02s, native 0.12s, 154 bytes
PASS mandelbrot: interp 0.06s, compile 0.02s, native 0.26s, 1640 bytes
PASS n-body: interp 0.10s, compile 0.02s, native 0.12s, 26 bytes
PASS pidigits: interp 0.02s, compile 0.02s, native 0.27s, 45 bytes
PASS regex-redux: interp 0.02s, compile 0.02s, native 0.11s, 254 bytes
PASS reverse-complement: interp 0.02s, compile 0.02s, native 0.24s, 20 bytes
PASS spectral-norm: interp 0.30s, compile 0.02s, native 0.12s, 12 bytes

10/10 benchmarks passed (interpreter == native, expected substrings present)
```

Parameters match the repository suite (e.g. n-body: 5 bodies, 1000 steps
of 0.01, sun momentum compensation, `%.9f`-style fixed-9 printing via
`print_fixed`; spectral-norm N=100, 10 power iterations; mandelbrot
40×40 ASCII; pidigits N=27 spigot; fannkuch n=7; binary-trees
min-depth 4 / max-depth 10). Expected values such as n-body
`-0.169075164` / `-0.169087605` and spectral-norm `1.274219991` are the
canonical ones from the suite TOMLs.

## Porting notes (subset adaptations, no benchmark-specific hacks)

- Bodies in n-body are parallel float lists instead of records; binary
  trees use a recursive `enum Tree { Leaf | Node(Tree, Tree) }` instead
  of classes. Both are ordinary X programs using the general features
  the native backend supports: SSA MIR with while/for/match lowering,
  list push/index/len, heap terms for constructors, strings with
  concat/len/index, casts, `sqrt`/`floor`, `read_line`, and `print`
  pieces without newline.
- Fixed-point printing (`print_fixed`) is written in X from
  `floor`/casts, so interpreter and native outputs match byte-for-byte.
- regex-redux implements the same fixed-length literal/character-class
  alternative semantics as the repository's C reference matcher
  (split on `|`, sum counts per alternative, sequential replacements),
  expressed with generic helpers (`split_alts`, `match_at`,
  `count_one`, `replace_all`) rather than per-pattern code.

## What this does not claim

The harness proves *correctness* (differential equality + canonical
expected output), not ranking performance against the website's
fastest implementations: the suite parameters here are the repository's
scaled-down ones (the full website measurement uses larger inputs).
Timing columns above are local wall-clock for orientation only.
