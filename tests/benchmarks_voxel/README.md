# Voxel engine benchmark suite

Twenty-eight kernels from a voxel physics engine, written in C, Zig, Rust and
X (compiled through the Zig and Native backends), each producing a u64 checksum
that must match bit-for-bit in every language. The runner only reports when all
lanes agree; times are best-of-N wall clock in an interleaved schedule.

## Kernels

| kernel     | work |
|------------|------|
| dda        | 100k rays walked cell by cell through a 128^3 occupancy bitset |
| flood      | 6-connected breadth-first labelling of a 128^3 grid at 30% fill |
| surface    | exposed-face count of every solid voxel in a 128^3 grid at 75% fill |
| mips       | rebuild row bitsets and 4^3 mips for 512 chunks of 32^3, then popcount |
| mass       | mass, centre of mass and inertia tensor of 128 bodies of 32^3 voxels |
| sweep      | sort-and-sweep broadphase over 16384 boxes |
| bvh        | build a BVH over 16384 boxes, then trace 20k rays through it |
| islands    | union-find over 524288 contacts between 65536 bodies, label by lowest slot |
| colour     | greedy graph colouring of 524288 contacts so each colour solves in parallel |
| solve      | 8 frames of substepped sequential impulses, 4096 bodies, 16384 contacts |
| integrate  | 32 steps of position, velocity and quaternion integration over 65536 bodies |
| transform  | 8 frames of scene-graph propagation over 65536 nodes |
| unproject  | look-at, perspective, cofactor inverse and four unprojected points for 131072 cameras |
| decompose  | basis from rotation and scale, then scale, rotation, inverse and rotate back |
| raycast    | closest hit of 1024 rays against 1024 oriented boxes with the slab test |
| boxbox     | 8 frames of box-box SAT and warm starting over 8192 pairs |
| wide       | 4 steps of the 8-lane contact solver: 8192 stacked bodies, 12k coloured contacts |
| broadphase | 16 frames of 4096 tumbling boxes through a proxy hash grid |
| gas        | 4 substeps of the particle gas solver over 8192 particles and 4 stirring boxes |
| world      | 64 steps of the engine's whole fixed step on one thread |
| world4     | the same 64 steps on the task pool with 4 threads |
| particles  | the particle emitter step: 12 emitters of 2048 particles, 6 substeps |
| json       | build a deterministic JSON document, parse it back and walk the DOM |
| anim       | 1024 players sampling 3 clips of 8 tracks / 48 keys |
| ui         | layout and draw-list generation for 20k widgets of 6 kinds |
| slotmap    | 4M insert/remove/lookup operations on a 65536-slot generational slot map |
| chunkmap   | open-addressing hash map: 200k inserts, 2M lookups at 50% hit rate |
| sort       | deterministic introsort over 2^19 u64 keys |

## Protocol

Each executable takes `[reps] [warmup] [kernel...]`, runs every named kernel
`warmup + reps` times, checks that the checksum is stable, and prints one line
per kernel:

```
name min_ns median_ns checksum_hex
```

- **Checksums** use the splitmix64 finaliser `mix64` and `hash_add(h, v) =
  mix64(h ^ v)` in every language. Floating-point results are folded by their
  IEEE-754 bit pattern, so the comparison is bit-exact.
- **Randomness** is a splitmix64 counter (`s += 0x9e3779b97f4a7c15;
  mix64(s)`) with a per-kernel fixed seed.
- **Floats** only use `+ - * / sqrt`; kernels never call transcendental
  functions (their last bits are library-specific).
- **Determinism**: a kernel whose first repetition differs from later ones
  exits non-zero; the harness then reports the lane as broken.
- **Scale substitutions** are textual, applied per language: `x` (source text),
  `c` (`-D` macros), `zig` and `rust` (source text). The default scale leaves
  every reference at its built-in constant.

## Fairness rules

- C is compiled with `zig cc -O2` (or `cc -O2`) and **`-ffp-contract=off`**:
  floating-point contraction (FMA) changes the last bits of a sum, which would
  break cross-language checksums. No `-march=native`, no fast-math, no PGO.
- Zig references are built with `zig build-exe -OReleaseFast` and link the
  shared runtime (`library/runtime/xrt.c`) for allocation and timing, so they
  do not depend on Zig std APIs that move between releases.
- Rust references are built with `opt-level = 3`, no fat LTO, no
  `target-cpu=native`.
- X lanes use `x compile` defaults (Zig `ReleaseFast`, Native direct machine
  code).
- The X lanes are **not** a 1:1 performance comparison: X has no fixed-size
  arrays and no SIMD, so SIMD-shaped kernels (`wide`, `broadphase`, `world`)
  only use scalar code. The suite reports ratios; it does not gate on them.

## Differences from the reference suite

This suite follows the protocol of the public
[`JoakimCarlsson/bench`](https://github.com/JoakimCarlsson/bench) repository
(same output line, same splitmix64 folds, same setup/run/teardown shape,
round-robin interleaving) but is written independently: the reference repository
has no license, so no source is copied and none of its checksum values are used
as a gold standard. Our seeds and driving details differ, so the cross-language
agreement — not any particular number — is the contract.

- **No C++ lane.** The reference suite compares C, C++, Zig and Rust; this suite
  is C, Zig, Rust plus the two X lanes.
- **Sorting is unified.** The reference suite compares each language's
  standard-library sort (`qsort` vs `sort_unstable` vs pdsort), whose orders
  differ; a cross-language checksum needs one algorithm, so every lane uses the
  same introsort (insertion sort below 16 elements, median-of-three pivot,
  heapsort fallback). Keys are masked to the signed-positive range so signed
  and unsigned languages order identically.
- **Float association order** is fixed per kernel (e.g. the position sum folds
  each body's `x+y+z` first); the C reference documents this in its header
  comments.
- **`world4`** shares `world`'s checksum by construction: the parallel phases
  write disjoint state (coloured contacts touch disjoint body sets; per-body
  integration/sleep use disjoint ranges). The single-threaded `world` stays the
  reference.

## Running

```bash
python tests/benchmarks_voxel/bench.py --scale smoke --interleave
python tests/benchmarks_voxel/bench.py --scale scaled --repeat 5 --json out.json
python tests/run_tests.py --category benchmarks_voxel   # interpreter smoke
```

`bench.py` builds one executable per language per kernel, then interleaves
C / Zig reference / Rust / X-Zig / X-Native in round-robin best-of-N. A lane
with no reference for a kernel (the Rust binary serves the implemented subset)
is dropped from the comparison instead of counting as a mismatch.

## Layout

```
bench.py                 build + interleave + checksum verification
*.toml                   interpreter-sized smoke versions (run_tests.py)
c/                       C references and the shared headers/harness
zig/                     Zig references and the shared zig/vecmath.zig
rust/                    one voxel_bench binary serving every implemented kernel
x/                       X sources (authoritative) and x/xlib/*.x
```

## Threading

`world4` uses the runtime task pool in `library/runtime/xrt.c`:
`x_task_pool_create(threads)`, `x_task_pool_parallel_for(pool, count, grain,
fn, data)` and `x_task_pool_destroy(pool)`. The callback signature is
`void fn(long long begin, long long end, void *data)`; the caller thread
participates, and the pool is generic (no kernel names appear in the runtime).
The bump arena is guarded by a platform mutex so concurrent allocation is
safe. The interpreter runs `parallel_for` inline on the calling thread, which
keeps its results deterministic; the Zig and Native lanes run real threads.
