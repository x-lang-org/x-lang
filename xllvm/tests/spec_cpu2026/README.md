# SPEC CPU 2026 — blocked on licensing

The SPEC CPU 2026 suites (v1.0.1, announced 2026-05-05) are proprietary
benchmarks distributed by SPEC (https://www.spec.org/) under a paid
license. The benchmark sources, SPEC's inputs, the harness, the validator
and the expected answers are not publicly downloadable and may not be
redistributed; only some upstream components are separately open source.
See https://www.spec.org/cpu2026/Docs/licenses.html.

Licensing as published by SPEC (checked 2026-12-10):

| Customer | Price |
| --- | --- |
| New commercial | US$3000 |
| Existing SPEC CPU 2017 licensee (until 2026-11-03) | US$2000 |
| Qualified non-profit | US$750 |
| Accredited academic institution | free license, requested by a professor or full-time staff member of that institution |

No licensed copy is present on this machine, so **no SPEC CPU 2026 result
can be produced or claimed here**. This is a licensing limit, not a
compiler limitation: nothing in `xllvm` is known to be unable to build such
workloads, but the suite itself cannot be obtained.

## What "passing SPEC CPU 2026" would take

The product is 52 benchmarks in four suites. The suite naming is
`7nn.name_r` (rate, throughput) and `8nn.name_s` (speed, single task).

SPECrate 2026 Integer (14): 706.stockfish, 707.ntest, 708.sqlite,
710.omnetpp, 714.cpython, 721.gcc, 723.llvm, 727.cppcheck, 729.abc,
734.vpr, 735.gem5, 750.sealcrypto, 753.ns3, 777.zstd.

SPECspeed 2026 Integer (13): 801.xz, 807.ntest, 817.flac, 821.gcc,
823.llvm, 827.cppcheck, 829.abc, 834.vpr, 835.gem5, 838.diamond,
846.minizinc, 853.ns3, 854.graph500.

SPECrate 2026 Floating Point (12): 709.cactus, 722.palm, 731.astcenc,
736.ocio, 737.gmsh, 748.flightdm, 749.fotonik3d, 765.roms, 766.femflow,
767.nest, 772.marian, 782.lbm.

SPECspeed 2026 Floating Point (13): 800.pot3d, 803.sph_exa, 809.cactus,
811.tealeaf, 816.nab, 820.cloverleaf, 822.palm, 849.fotonik3d, 857.namd,
865.roms, 867.nest, 872.marian, 881.neutron.

Each benchmark is run by SPEC's own `runcpu` harness, which builds the
sources with a config file, runs the reference input and compares the
program's output with SPEC's validator (a per-benchmark expected answer).
"Passing" a benchmark means that validator accepts the output; the
timing/isolation/reporting rules of `runrules.html` apply on top of that.

A port under this directory would therefore need, per benchmark:

1. the licensed source tree (to read the algorithm and the input format),
2. SPEC's reference input and validator output (the expected answer),
3. an X implementation in `src/<benchmark>.x` producing the same
   validator-visible results on the same input,
4. a `run.py` in this directory, like `../npb/run.py`, compiling each
   source with `bazel-bin/xllvm` and checking the validator values.

### What to provide

When a licensed copy is available, it is enough to give the path of the
installed SPEC root (the directory containing `benchspec/CPU/` and
`bin/runcpu`) plus confirmation that an input set may be built from it.
For each benchmark the port then reads:

| Need | Where it lives in a licensed installation |
| --- | --- |
| benchmark sources | `benchspec/CPU/<nnn.name>/src/` |
| reference input | `benchspec/CPU/<nnn.name>/data/` (built by `runcpu --action=build --config=...`) |
| expected answer | `benchspec/CPU/<nnn.name>/data/.../output/` after a successful reference run, or the `*_val`/validator files SPEC ships |
| build hints | `benchspec/CPU/<nnn.name>/Spec/` (`object.pm`, `*.flags`) |

The NPB suite in `../npb/` is the model: official upstream sources
(NPB 3.3.1), a reference build with gfortran, per-kernel expected values
from the benchmark's own `verify` routine, and an X port verified against
them.

## Status

`run.py` is in place and mirrors `../npb/run.py`: it compiles every
`src/<benchmark>.x` with `bazel-bin/xllvm`, runs it, and checks the output
against `expected/<benchmark>.txt` (`line` regexes, `value`/`value_int`
comparisons with tolerances, `exit` code). With no licensed port present it
reports `0 benchmarks` and exits 0.

Other suites are green: LangArena 50/50, Benchmarks Game 10/10, NAS NPB
class S 8/8, Project Euler 1-20 20/20.
