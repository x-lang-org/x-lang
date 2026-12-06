# Hand-written Zig reference implementations

These are hand-written Zig counterparts of the ten `tests/benchmarks_game`
workloads. They exist as a *reference lane* for the X compiler: `bench.py`
builds them and compares both their output and their running time against the
C baselines in `../c/` and against the X backends. Each file mirrors its
corresponding `.c` file line-for-line in algorithm and allocation behaviour,
and must produce byte-identical output (after CRLF normalization).

Fairness rules:

- Compiled with the same toolchain as the C reference and the X runtime:
  `zig build-exe -OReleaseFast -lc` (libc is linked because the references
  call `printf`/`putchar`/`fgets`/`sqrt`/`floor`). No `-march=native`, no
  fast-math, no PGO.
- Integer and floating-point work follows the same operation order as C, so
  results agree bit for bit. Floating-point output does **not** go through
  `std.fmt`; it reproduces C's `format_float_9`/`format_float_3`
  add-then-truncate formatters (see `spectral-norm.zig` and
  `k-nucleotide.zig`).
- Allocation strategy matches the C reference. Where C calls `malloc` per
  node, the Zig file uses the libc allocator (`std.heap.c_allocator`, linked
  with `-lc`) — not an arena — so the allocation cost that the benchmark is
  measuring stays comparable. Where C bump-allocates and never frees, the Zig
  file uses `std.heap.ArenaAllocator`.
- Parameters are injected by `bench.py` as **textual substitutions** on each
  file's top-level `const NAME: usize = <default>;` declaration, mirroring the
  `-D` macros applied to the C sources. The defaults here match the
  repo-sized (smoke) workload in the TOML files.
- No hard-coded outputs and no benchmark-specific shortcuts.

| file | constant | default |
|---|---|---|
| binary-trees.zig | `MAX_DEPTH` | 10 |
| fannkuch-redux.zig | `N` | 7 |
| fasta.zig | `N_BASES` | 1000 |
| k-nucleotide.zig | — (stdin) | — |
| mandelbrot.zig | `SIZE` | 40 |
| n-body.zig | `STEPS` | 1000 |
| pidigits.zig | `N_DIGITS` | 27 |
| regex-redux.zig | — (stdin) | — |
| reverse-complement.zig | — (stdin) | — |
| spectral-norm.zig | `N` | 100 |

The three stdin-driven references read standard input with C's `fgets`
semantics (a NUL-terminated line buffer, CR/LF stripped) and terminate like the
C references: at end of input, or — for the matcher/counter loops — wherever
the C loop stops (empty lines skipped, records split on `>` headers).

Build one manually:

```bash
zig build-exe -OReleaseFast -lc tests/benchmarks_game/zig/n-body.zig -femit-bin=n-body
```

or run the whole comparison lane (builds and times the C baseline, this Zig
reference, and each requested X backend, then checks that every lane's output
matches C):

```bash
python tests/benchmarks_game/bench.py --interleave --backends zig
```
