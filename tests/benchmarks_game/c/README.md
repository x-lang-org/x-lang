# C reference implementations

These are the performance baselines for the ten `tests/benchmarks_game`
workloads. They implement the same high-level algorithm as the corresponding
X benchmark and must produce byte-identical output (after CRLF normalization).

Fairness rules:

- Compiled with the same toolchain as the X runtime: `zig cc -O2` on Windows,
  `cc -O2` on Linux. No `-march=native`, no fast-math, no PGO.
- Parameters are injected with `-D` macros by
  `test_output/cross_bench/bench.py`; the defaults here match the repo-sized
  (smoke) workload in the TOML files.
- No hard-coded outputs and no benchmark-specific shortcuts.
- `pidigits.c` uses the same Rabinowitz–Wagon spigot as the X runtime helper so
  the digit sequence is identical without a big-integer library.

| file | macro | default |
|---|---|---|
| binary-trees.c | `MAX_DEPTH` | 10 |
| fannkuch-redux.c | `N` | 7 |
| fasta.c | `N_BASES` | 1000 |
| k-nucleotide.c | — | — |
| mandelbrot.c | `SIZE` | 40 |
| n-body.c | `STEPS` | 1000 |
| pidigits.c | `N_DIGITS` | 27 |
| regex-redux.c | — | — |
| reverse-complement.c | — | — |
| spectral-norm.c | `N` | 100 |

Build one manually:

```bash
zig cc -O2 -o binary-trees tests/benchmarks_game/c/binary-trees.c -lm
```
