# Proof Ledger: StdlibArchMoreC

**File:** `formal/XDesign/StdlibArchMoreC.lean`
**Namespace:** `XDesign.Stdlib.ArchMoreC`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibArchMoreC.lean
```
**Check result:** exit 0, zero errors, zero warnings (empty output on the command above).
**Checks:** 49 `theorem` declarations (all top-level, all unique); no `sorry`, `admit`,
custom `axiom`, or `native_decide`; no `List.set` and no `split_ifs` (condition splits use
`by_cases` with `ite_eq_left`/`ite_eq_right`; arithmetic uses `omega`; concrete closed
facts/examples use `decide`). UTF-8 without BOM, LF line endings, trailing newline.
A temporary copy with `#print axioms` on all 49 theorems reported only subsets of
`[propext, Classical.choice, Quot.sound]`:
7 no axioms, 7 `[propext]`, 6 `[propext, Classical.choice]`, 3 `[propext, Quot.sound]`,
1 `[Quot.sound]`, and 25 `[propext, Classical.choice, Quot.sound]`; no `sorryAx` or user
axioms occurred. Representative `#print axioms` results:
- `wmod_neg_one`: `[propext, Classical.choice, Quot.sound]`
- `cmpCode_le`: `[propext, Classical.choice, Quot.sound]`
- `pdep_lt`: `[propext, Classical.choice, Quot.sound]`
- `pext_lt`: `[propext, Classical.choice, Quot.sound]`
- `iBin_xor_self`: `[propext, Classical.choice, Quot.sound]`
- `loongvVldiLimb_lt`: `[propext, Classical.choice, Quot.sound]`
- `iShift_imm_ignores_b`: `[propext, Classical.choice]`
- `signMask_source_agreement`: no axioms

`formal/XDesign.lean`, `formal/README.md`, existing ledgers, and all existing Lean
modules were left unchanged (this file is standalone with `import Init`).

## Relation to existing arch proofs

`formal/ProofLedgerExtMop.md` covers `arch.x` Section 1 (core bit-pattern helpers:
`maskN`, `uxN`, `sxN`, `ushrN`, `ushlN`, `sarN`, `satSN`, `satUN`, `rotlN`, `rotrN`,
`notbN`, `fmaskN`, `splatN`, `kmask*`), plus small target modules (`archfeatures`, `mips`,
`amdgpu`, `archmisc`, `loongarch32`, `nvptx`, etc.). Its entry for `loongv.x` is an
explicit **0-theorem rationale**: the module was treated as an out-of-scope vector
engine. `formal/ProofLedgerArchMore.md` / `ArchMoreB.md` cover `aarch64.x`, `armv.x`,
`powerpc*.x`, `s390x.x`, `riscv*.x`, `hexagonv.x`, `archmisc.x`, `loongarch32.x`, and
`mips*.x`.

This file deliberately targets different `arch.x` families and the previously
unmodelled `loongv.x` scalar/dispatch/immediate surface:

- `arch.x`: `w_modshift`, `w_all_true_i`/`w_any_true_i`, the `cmp_code` predicate-code
  decode table, sign/bit mask scan (`r2_signmask_i`, `w_bitmask_i`, `k_movemask_epi8`,
  `x86_movemask_epi8`), and BMI-style bit deposit/extract/field helpers
  (`pdep_u64`, `pext_u64`, `bextr_u64`, `bzhi_u64`).
- `loongv.x`: scalar lane helpers (`notb`, `abs_s`, `clz_lane`, `clo_lane`, `pcnt_lane`),
  unsigned saturating add/sub paths, integer opcode dispatch engines (`i_bin`, `i_un`,
  `i_imm`, `i_shift`), fp32/fp64/vldi immediate encoders, and the `vldi` byte extractor.

Conceptual overlap exists with earlier clz/popcount/saturation helper laws for other
targets (e.g. `ArchMoreB`'s riscv `clzW` and hexagon popcount), but the functions,
source modules, models, and theorem names here are distinct. Local low-bit helpers
(`maskW`, `uxW`, `sxW`, `ushrW`, `ushlW`, `uaddW`, `usubW`, `umulW`, `ultW`) are defined
locally so the file stays `Init`-only and is not imported from `StdlibExtMop`.

## Source under proof

Both modules are very large generated/capability layers; only the families listed below
are modelled. Counts are from the current checkout (`grep -c '^function '`).

| Source file | Lines | Functions | Modelled function families (source start lines) |
| --- | ---: | ---: | --- |
| `stdlib/ext/arch/arch.x` | 26709 | 5682 | core helpers `arch_ux` 67, `arch_sx` 70, `arch_ushr` 81, `arch_ushl` 93, `arch_sar` 108, `arch_uadd` 123, `arch_usub` 138, `arch_umul` 153, `arch_ult` 184 (supporting semantics); `arch_w_modshift` 1995; `arch_w_all_true_i` 2071, `arch_w_any_true_i` 2081; `arch_cmp_code` 1577; `arch_r2_signmask_i` 3796, `arch_w_bitmask_i` 2060, `arch_k_movemask_epi8` 1982, `arch_x86_movemask_epi8` 11649; `arch_r2_pdep_u64` 3826, `arch_r2_pext_u64` 3841, `arch_r2_bextr_u64` 3856, `arch_r2_bzhi_u64` 3869 |
| `stdlib/ext/arch/loongv.x` | 7224 | 1635 | constants for `LOONGV_BIN_*` 32-58, `LOONGV_UN_*` 60-63, `LOONGV_IMM_*` 65-79, `LOONGV_SH_*` 81-86; `loongv_notb` 119, `loongv_abs_s` 152, `loongv_sx` 144 / `loongv_ux` 148 (delegating support), `loongv_clz_lane` 161, `loongv_clo_lane` 176, `loongv_pcnt_lane` 191; `loongv_sat_add_lane` 223, `loongv_sat_sub_lane` 248; `loongv_i_bin` 314, `loongv_i_un` 438, `loongv_i_imm` 459, `loongv_shift_round` 533, `loongv_i_shift` 549; `loongv_repeat_low` 1793, `loongv_repeat_u16` 1805, `loongv_repeat_u32` 1816, `loongv_expand_u8` 1827, `loongv_fp32_imm` 1836, `loongv_fp64_imm` 1845, `loongv_vldi_limb` 1855, `loongv_vldi` 1898 |

The source header of `arch.x` states that integer lanes are stored as unsigned bit
patterns `0..2^w-1` (with 64-bit lanes as two's-complement X integers); the model follows
this bit-pattern view.

## Model conventions and assumptions

- **Bit patterns:** Nat represents unsigned low-bit patterns (`maskW w = 2^w - 1`,
  `uxW v w = v % 2^w`). The source `bits.mask(w)` returns `-1` for `w >= 64` and the
  runtime uses two's-complement bitwise operations; the model assumes inputs/lane values
  are represented by their low-`w` bit patterns for the stated width. Signed views use
  Int via `sxW` (two's-complement sign extension of a low-`w` pattern) and `intBits v w`
  (reduction of an Int to a low-`w`-bit pattern). General X arbitrary-precision signed
  semantics, negative operands outside these views, and 64-bit sign-extension edge
  behaviour are only modelled where explicitly stated.
- **Lists and loops:** lane lists are `List Nat`. `zipMap`/`zipMap_length`/
  `zipMap_elem_lt` model the source `while i < a.length() and i < b.length()` binary
  loops (stop at `min` length); `zipMap_self_const` covers self-zipped opcode results.
  `mapUX_elem_lt` models per-lane list maps whose final result is wrapped in
  `arch.ux(r, w)`, giving every lane `< 2^w`. `maskAux` scans a list left-to-right with
  positional weight `2^i`, and `maskAux_lt` proves the weighted mask is `< 2^length`.
  `nthNat` is a recursive index accessor with a default (used for the immediate-shift
  fallback lane 0). Fixed source limits (64 bits, 8-bit control masks, vector block
  lengths) are kept in the models.
- **`arch_w_modshift`:** source is `((amt % w) + w) % w`. The model `wmod amt w` is the
  Euclidean remainder `(amt % w).toNat` on Int, i.e. the normal form in `0..w-1`;
  for positive `w` this is the observable result of the source wrapped remainder.
  `wmod_lt` (range), `wmod_of_range` (identity on nonnegative in-range amounts) and
  `wmod_neg_one` (`-1 ↦ w-1`) are proved. X's `%` sign convention on negative integers
  is not separately axiomatized beyond this Euclidean normal form.
- **Boolean lane predicates:** `wAllTrue` returns 1 iff every `uxW x w` is nonzero
  (empty list gives 1, matching the source initial `return 1`), `wAnyTrue` returns 1 iff
  some raw lane is nonzero (empty gives 0). The models preserve the source asymmetry that
  `w_all_true_i` masks lanes while `w_any_true_i` tests raw `a[i] != 0`.
- **`arch_cmp_code` table:** the source masks `imm & 31` then walks a 13-clause if-chain
  mapping codes to `0..13` with default `13`. Its 32-entry mapping repeats rows 16..31
  identically to 0..15, so the model uses the 16-entry table
  `[0,1,2,3,4,5,6,7,0,8,9,10,4,11,12,13]` indexed by `imm % 16` with default `13`.
  `cmpCode_le` bounds the output by 13; `cmpCode_period16` proves period 16; concrete
  `cmpCode_examples` pin entries 0, 8, 9, 12, 15, 31. The table was transcribed from the
  source clauses (not mechanically extracted from the X source); the finite if-chain is
  represented by the table, not unfolded.
- **Sign/bit masks:** `bitAt x k = (x / 2^k) % 2` models `(x >> k) & 1` for nonnegative
  bit patterns. `signMask a w` masks lane top bits (`(a[i] >> (w-1)) & 1`) with positional
  weights; `movemaskEpi8` is the `w = 8` case and `wBitmask` is the same scan. Source
  identity is modelled by `signMask_source_agreement` (`movemaskEpi8 = signMask _ 8` and
  `wBitmask a w = signMask a w` for `1 ≤ w`, where the `x86_movemask_epi8` wrapper
  delegates to `arch_k_movemask_epi8`). `signMask_singleton` gives the one-lane value.
  Negative X integer arithmetic-shift behaviour for raw negative lanes is not modelled.
- **BMI/bitfield helpers:** `pdep`/`pext` are structural recursions over the 64 source
  loop iterations (`i = 0..63`), using a `src`/`dst` bit cursor and low-bit tests
  `bitAt`; `pdep_lt`/`pext_lt` prove both results `< 2^64` via weighted sum bounds
  internal to their proofs, and zero-mask laws prove zero output. `bextr` models the
  source's low-byte `start & 255`, `length & 255`, early zero for `start >= 64` or
  `length = 0`, clamp `cnt = min length (64 - start)`, and result
  `(uxW a 64 / 2^start) % 2^cnt` (equivalent to `arch_ushr(a,start,64) & mask(cnt)` for
  `start < 64` and `cnt ≤ 64-start`). `bzhi` models `arch_ux(index, 8)` as `index % 256`,
  returns `a` unchanged when `>= 64`, otherwise `a &&& maskW i`; bounds/identities are
  proved. Only these field-extraction contracts are claimed; bit-level roundtrip
  `pdep`/`pext` inverses with arbitrary masks are not proved.
- **loongv scalar helpers:** `notbB` is the Boolean negation of `loongv_notb`; `absS` is
  the Int absolute value of `loongv_abs_s`. `clzAux x n` scans bit `n-1` down to 0 until
  a 1 (returns `0` when the top bit is 1, `n` for zero); `cloAux` counts leading ones;
  `pcntAux` sums low bits; `clzLane`/`cloLane`/`pcntLane` first apply `uxW v w`, matching
  the source `arch.ux(v, w)` before the loops. `loongvClz_mask` converts the top-bit
  property through `Nat.testBit_two_pow_sub_one` (locally proved via `Nat.testBit`);
  `loongvPcnt_zero` uses `bitAt 0 k = 0`.
- **Saturating add/sub:** only the source unsigned `sg = false`, `w < 64` paths are
  modelled: `satAddU` clamps `uxW a w + uxW b w` at `maskW w`; `satSubU` returns 0 when
  `uxW a w < uxW b w` else `usubW a b w`. The source signed paths, the `w >= 64` carry
  corrections, and `limits.INTEGER_*` results are not modelled; `loongvSatAddU_le_mask`
  and `loongvSatSubU_le_left` prove the unsigned bounds (the latter via modular
  subtraction reduction).
- **Opcode dispatch engines:** source numeric constants are mapped to explicit
  `BinOp` tags (`binOpOf`, values 1..27) or tested by the source constant values in
  `unLane`/`immLane`/`shiftLane`. `binLane` implements all 27 `LOONGV_BIN_*` branch
  formulas at lane level (unsigned/signed add/sub/mul/div/mod/min/max, avg/avgr, absd,
  adda, muh, signcov, saturating add/sub, seq/slt/sle masks, bit clear/set/rev, and/n/or,
  andn/orn/nor, default). The model's focus is the dispatch invariants (list length and
  lane-width bound) plus two opcode laws (XOR self ⇒ zeros; SEQ self ⇒ all mask bits) and
  the `i_un` CLZ branch; the other branch formulas (e.g. signed division/mod rounding,
  avg signed path, 64-bit signed high-multiply correction, saturating signed clamps,
  rotate/rounding exactness) are descriptive and are **not** individually proved equal to
  source. `i_imm` models the 5-bit signed/unsigned immediate scalar and all 15 `IMM_*`
  branches, with length/width invariants proved. `i_shift` models `is_imm`/vector-count
  selection (out-of-range vector index defaults to 0), `arch.ux(s,w) & (w-1)` count
  masking, and the six `SH_*` branches (`ushlW`, `ushrW`, arithmetic signed shift via
  `intBits (sxW / 2^cnt)`, `rotrW`, and rounded shifts); only length/lane bounds and
  independence from `b` in immediate mode are proved. `i_tern` is not modelled.
- **Immediate encoders (`vldi`):** `fp32Imm`/`fp64Imm` model the sign/exponent/fraction
  fields from the low byte using `maskBitVal` bit tests (`(imm & 128) >> ...`,
  `((-1 ^ imm) & 64) >> ...`, exponent bit, low 6 bits) summed as disjoint fields; the
  source builds them with bit masks/shifts/OR, and OR equals sum here because fields are
  disjoint (documented, not separately proven in Lean). Bounds `< 2^32` / `< 2^64` are
  proved. `repeatBase` models the repeated-digit loops `repeat_low/u16/u32` as base
  `256/65536/2^32` digit repetitions with a `< base^n` bound proved internally in the
  `vldiLimb` proof. `expandU8` is the closed form of the bit-spreading/multiply trick:
  each set bit `k` of the low byte becomes byte `0xff` at position `k` (no Lean proof of
  equivalence to the source mask constants; bound `< 2^64` proved inside the `vldiLimb`
  proof). `vldiLow`/`vldiHigh`/`vldiLimb` model the source kind/sel dispatch (bit 12,
  kind bits 10-11, selectors 8-11, branches 0..12 plus zero default). For kinds 1/2 the
  source passes `arch.sx(imm10,10)` to `repeat_u16/u32`, which masks low bits; the model
  passes the unsigned `imm10` (congruent modulo `2^16`/`2^32`). Kind 3 (`arch.sx` signed
  immediate) is represented as its 64-bit two's-complement `Nat` pattern `sext10`.
  `loongvVldiLimb_lt` proves every branch result `< 2^64`; `loongvVldi_invariants` proves
  `vldi` emits exactly `vecbits/8` bytes (positional `k % 8` shift from the limb) and
  every byte `< 256`.
- **Out of scope boundaries:** no runtime, memory, aliasing, loads/stores, mutable state,
  fences, FFI, target feature detection, panics/`_runtime_fail`, allocation, concurrency,
  or hardware/NaN/rounding payload semantics are modelled.

## Theorem list (49)

**Model support lemmas (5):** `zipMap_length`, `zipMap_elem_lt`,
`zipMap_self_const`, `mapUX_elem_lt`, `maskAux_lt`.

**arch.x — `arch_w_modshift` (3):** `wmod_lt`, `wmod_of_range`, `wmod_neg_one`.

**arch.x — `arch_w_all_true_i` / `arch_w_any_true_i` (4):**
`wAllTrue_eq_one_iff`, `wAllTrue_nil`, `wAnyTrue_eq_one_iff`, `wAnyTrue_nil`.

**arch.x — `arch_cmp_code` decode table (3):** `cmpCode_le`, `cmpCode_period16`,
`cmpCode_examples`.

**arch.x — sign/bitmask/movemask scan (3):** `signMask_lt`,
`signMask_source_agreement`, `signMask_singleton`.

**arch.x — BMI/bitfield helpers (10):** `pdep_lt`, `pdep_zero_mask`, `pext_lt`,
`pext_zero_mask`, `bextr_lt_pow`, `bextr_zero_len`, `bextr_start_zero_full`,
`bzhi_lt`, `bzhi_self_ge64`, `bzhi_zero`.

**loongv.x — scalar lane helpers (7):** `loongvNotb_involutive`,
`loongvAbs_s_idem`, `loongvClz_le`, `loongvClo_le`, `loongvClz_mask`,
`loongvPcnt_le`, `loongvPcnt_zero`.

**loongv.x — unsigned saturating add/sub (2):** `loongvSatAddU_le_mask`,
`loongvSatSubU_le_left`.

**loongv.x — vldi/immediate encoders (4):** `loongvFp32Imm_lt`,
`loongvFp64Imm_lt`, `loongvVldiLimb_lt`, `loongvVldi_invariants`.

**loongv.x — integer opcode dispatch engines (8):** `iBin_invariants`,
`iBin_xor_self`, `iBin_seq_self`, `iImm_invariants`, `iUn_invariants`,
`iUn_clz`, `iShift_invariants`, `iShift_imm_ignores_b`.

Counts: 5 support + (3+4+3+3+10 = 23 arch) + (7+2+4+8 = 21 loongv) = 49.

## Key laws

- **Modshift normalization:** `wmod_lt` — for `w > 0`, `wmod amt w < w`;
  `wmod_of_range` — nonnegative in-range amounts are fixed; `wmod_neg_one` — `-1`
  normalizes to `w - 1` for `w ≥ 1`.
- **Boolean lane predicates:** `wAllTrue_eq_one_iff` — `w_all_true_i` is 1 exactly when
  every lane's low-`w` value is nonzero; `wAllTrue_nil` — the empty vector is all-true;
  `wAnyTrue_eq_one_iff` — `w_any_true_i` is 1 exactly when some raw lane is nonzero;
  `wAnyTrue_nil` — the empty vector is not any-true.
- **Predicate-code decoder:** `cmpCode_le` bounds the decoded predicate class by 13;
  `cmpCode_period16` shows codes differing by multiples of 16 decode identically (the
  source's 32-entry table repeats); `cmpCode_examples` pins concrete mappings including
  unordered-equality (`8 ↦ 0`), ordered (`9 ↦ 8`), and default (`15, 31 ↦ 13`).
- **Sign/movemask scan:** `signMask_lt` bounds the compacted sign mask below `2^n`;
  `signMask_source_agreement` identifies `movemask_epi8` with `signMask _ 8` and
  `wBitmask` with `signMask` for all `w ≥ 1` (capturing wrapper delegation);
  `signMask_singleton` gives the single-lane bit value.
- **Bit deposit/extract/fields:** `pdep_lt`/`pext_lt` — deposit/extract results are
  `< 2^64`; zero-mask laws give zero for mask 0; `bextr_lt_pow` — extracted field is
  `< 2^(length % 256)`, `bextr_zero_len` — zero length yields 0, and
  `bextr_start_zero_full` — `start = 0, length = 64` recovers `uxW a 64`; `bzhi_lt` —
  when `index % 256 < 64`, the cleared value is `< 2^i`; `bzhi_self_ge64` — index
  `>= 64` (after low-byte masking) returns the operand unchanged; `bzhi_zero` — index 0
  produces 0.
- **Loongv scalar lanes:** `loongvNotb_involutive` — double negation; `loongvAbs_s_idem`
  — abs is idempotent on Int; `loongvClz_le`/`loongvClo_le` — leading-zero/one counts are
  at most the lane width; `loongvClz_mask` — the all-ones lane has 0 leading zeros;
  `loongvPcnt_le` — popcount at most the width; `loongvPcnt_zero` — zero lane has
  popcount 0.
- **Unsigned saturation:** `loongvSatAddU_le_mask` — clamped unsigned lane sum never
  exceeds `maskW w`; `loongvSatSubU_le_left` — unsigned saturating subtraction never
  exceeds the left operand's low-`w` value (returns 0 when `a < b`, else modular
  `ua - ub ≤ ua`).
- **Immediate encoding / vldi:** `loongvFp32Imm_lt` / `loongvFp64Imm_lt` bound the
  encoded IEEE immediate fields below 32/64 bits; `loongvVldiLimb_lt` proves every
  kind/sel branch of the vldi limb decoder (zero-extension kinds, repeats, byte
  expansion, fp32/fp64 forms, signed 10-bit pattern) is `< 2^64`;
  `loongvVldi_invariants` gives the output byte length `vecbits / 8` and each byte `< 256`.
- **Opcode dispatch invariants:** `iBin_invariants` — `loongv_i_bin` output length is
  `min a b` and every lane is `< 2^w`; `iImm_invariants` / `iUn_invariants` /
  `iShift_invariants` — output length equals the input lane count (or `a.length`) and
  every output lane is `< 2^w` (outer `arch.ux` mask). **Opcode laws:** `iBin_xor_self`
  — opcode 24 (XOR) on a lane vector with itself yields `a.length` zeros;
  `iBin_seq_self` — opcode 16 (SEQ) with itself yields `a.length` copies of `maskW w`;
  `iUn_clz` — `i_un` opcode 3 maps lanes to `uxW (clzLane av w) w`;
  `iShift_imm_ignores_b` — immediate shift count mode (`is_imm = true`) gives the same
  result for any vector-count operand `b`.

## Gaps / simplifications (honest)

- **Coverage is a tiny slice of two generated/capability modules.** `arch.x` has 5682
  functions and 26709 lines; this file proves contracts for roughly 20 named source
  functions plus their supporting bit helpers. Nearly all of `arch.x` is unmodelled:
  the x86 intrinsic wrappers (~2681 functions; only `arch_x86_movemask_epi8` delegation
  is covered), ARM/NEON/SVE wrappers (`arch_arm_*`, `arch_arm2_*`, `arch_r2_*` beyond
  the selected helpers), WASM SIMD (`arch_wasm_*`), crypto/AES/SHA/dot/matrix helpers,
  all memory load/store paths, float arithmetic/conversion/rounding, lane shuffles and
  permutes (`shuffle_epi32/epi8/ps/pd/lo/hi`, unpack, permutex, compress/expand/reduce,
  cmpmask/testmask, lzcnt, multishift, alignr, funnel, swizzle), saturating shifts, fence
  state mutation, and target dispatch.
- **`loongv.x` has 1635 functions and 7224 lines; only a small subset is modelled.**
  Covered: scalar lane helpers, unsigned sat<64 paths, immediate encoders, the shared
  integer dispatch engines (`i_bin`, `i_un`, `i_imm`, `i_shift`), and `vldi`. Unmodelled:
  all LSX/LASX instruction wrappers (`vadd/vsub/vmul/vdiv/vmod/vmin/vmax/vavg/...`,
  comparison, widening/narrowing, shuffles/permutes, pick/insert, q-lanes, float
  arithmetic/f16 conversion, loads/stores/gather/scatter, masks/testnz, concat/extract/
  insert, casts, CRC, and `i_tern`). The vector/lane engines in `loongv.x` remain outside
  the pure model except for the named dispatch invariants and opcode laws.
- **Dispatch branch formulas are partly descriptive.** `binOpOf`/`iBin_xor_self`/
  `iBin_seq_self` verify the table and two opcode outcomes, and `iUn_clz` verifies one
  unary branch; the remaining `binLane`/`immLane`/`shiftLane` branches are included so
  the model is a complete dispatch shape, but their signed rounding/carry/overflow
  details and exact per-source-expression equivalence are **not** proved. In particular,
  signed division/mod rounding, signed avg/avgR, 64-bit signed multiply-high correction
  terms, and saturating signed clamps have documented simplified formulas. `i_tern` is
  absent.
- **No theorem-level equivalence to imperative loops.** The source's `while` loops are
  represented by structural recursions/`List.range`-style models (`pdepAux`, `pextAux`,
  `maskAux`, `clzAux`, `pcntAux`, `repeatBase`, `vldi` map). Their stated contract
  properties are proved about the models, not proved via an operational semantics of X
  loops. The `cmpCodeTable` and opcode constant mappings were transcribed from source
  if-chains/tables, not mechanically extracted.
- **Encoding algebra is contract-level.** `fp32Imm`/`fp64Imm` use bit tests and sums;
  `repeatBase` repeats base digits; `expandU8` uses its closed-form bit-to-byte
  expansion. Disjointness of OR fields and equivalence of the source bit-spread/multiply
  trick to the closed form are documented observations, not separately formalized in
  Lean. Bounds and vldi length/byte laws are proved; exact bit-for-bit equality to the
  source formulas for every immediate is not proved.
- **Signed/64-bit semantics.** General negative X integers and two's-complement shift
  behavior are not modelled. `wmod` uses Euclidean Int remainder as the wrapped normal
  form; `satAddU`/`satSubU` cover only unsigned `w < 64` paths; `binLane` signed formulas
  use local `sxW`/`intBits`; `vldi` kind 3 sign-extends via a 64-bit Nat pattern rather
  than a signed X integer; `expandU8`/`repeat*`/`shiftRoundW` are Nat bit-pattern models.
- **Source quirks/quirk boundaries are modelled as written.** `w_any_true_i` tests raw
  lanes while `w_all_true_i` masks; `pdep`/`pext` stop at 64 positions; `bextr`/`bzhi`
  low-byte-mask their control operands; `loongv_i_shift` default count is 0 when the
  vector operand is shorter; vldi uses bit 12 / bits 10-11 / bits 8-11 selectors; these
  are contract facts about the current source, not claims of intended ISA semantics.
- **No concrete examples for loongv encoders.** Unlike some earlier ledgers, only
  bounds/invariants are proved for the fp/vldi encoders (the approach avoids huge
  numeral evaluations and keeps the proof sizes small); `cmpCode_examples` is the one
  closed concrete table witness. `decide` is used only for small closed arithmetic/table
  facts, never `native_decide`.
