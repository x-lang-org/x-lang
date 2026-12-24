# Proof Ledger: StdlibArchMore

**File:** `formal/XDesign/StdlibArchMore.lean`
**Namespace:** `XDesign.Stdlib.ArchMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibArchMore.lean
```
**Check result:** exit 0, zero errors and zero warnings (empty compiler output on the command above).
**Checks:** 49 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`;
no `List.set` and no `split_ifs` (condition splits use `by_cases` with
`ite_eq_left`/`ite_eq_right` and `omega`). A temporary copy with `#print axioms`
on all 49 theorems reported only subsets of `[propext, Classical.choice, Quot.sound]`:
29 `[propext, Classical.choice, Quot.sound]`, 10 `[propext, Classical.choice]`,
1 `[propext, Quot.sound]`, 5 `[propext]`, 4 no axioms; no `sorryAx` or user axioms.
Representative `#print axioms` results:
- `a64WhileGe_eq_map_not_lt`: `[propext, Classical.choice, Quot.sound]`
- `a64Bdep_bext_example`: no axioms
- `ppcFromBytes_bytes_roundtrip`: `[propext, Classical.choice]`
- `s390U128Add_contract`: `[propext, Classical.choice, Quot.sound]`
- `s390CmpIdx_bounds`: `[propext, Classical.choice, Quot.sound]`

`formal/XDesign.lean`, `formal/README.md`, existing ledgers, and all existing Lean
modules were left unchanged (this file is standalone with `import Init`).

## Relation to existing StdlibExtMop / arch ledgers

`formal/ProofLedgerExtMop.md` already covers earlier, isolated arch contracts:
Section 8 (`aarch64.x`: `ldx_ux/sx`, CRC bit engines/variants, shift-immediate helpers),
Section 9 (`armv.x`: `armvUx`/`armvSx`/`armvCrc32`), Section 13 (`powerpc.x` /
`powerpc64.x`: `width`, `cmp_lane`, `mask_cmp`, `vec_extract`, `pack_lane`), and
Section 14 (`s390x.x`: FP-class masks/bits, generated mask, range mask, test mask).
This file deliberately selects different pure families:

- `aarch64.x`: SVE predicate construction/algebra, `ptest`/`cntp`, `extb/exth/extw`,
  `bdep`/`bext`, little-endian `xlane_from_bytes`/`xbytes_i` (not CRC/ldx/shift-imm).
- `armv.x`: `create_i`, `dsp_usub8`, `dsp_usad8`, `dsp_ssat` (not `ux/sx/crc32`).
- `powerpc.x`: `bytes`/`from_bytes`, aggregate `all_cmp`/`any_cmp`; `powerpc_width` and
  `powerpc_cmp_lane` are restated as local supporting models for the aggregate compare,
  not as duplicate standalone laws.
- `powerpc64.x`: `bytes`/`from_bytes` roundtrip/bounds and `all_cmp`; `p64Width` /
  `p64CmpLane` are supporting aliases mirroring the duplicated source bodies.
- `s390x.x`: 128-bit byte-vector `u128_add/sub/carry/borrow`, `cmp_idx`, `lane_w`,
  `to_bytes16`/`from_bytes16` (not FP-class/genmask/range-mask/test-mask).
- Shared low-bit helpers (`maskN`, `uxN`, `sxN`, `satSN`, `satUN`) are defined locally to
  keep the file `Init`-only; they are not imported from `StdlibExtMop`.

## Source under proof

All five files are large capability layers; only the listed pure function families are
modelled here (full counts from `grep -c '^function '` are shown):

| Source file | Lines | Functions | Modelled functions (source start lines) |
| --- | ---: | ---: | --- |
| `stdlib/ext/arch/aarch64.x` | 3291 | 342 | `aarch64_while_lt` 1904, `while_le` 1913, `while_gt` 1922, `while_ge` 1931; `ptest` 1979; `cntp` 1987; `pand` 1996; `por` 2005; `pnot` 2025; `pnand` 3150; `pnor` 3159; `extb` 2127; `exth` 2136; `extw` 2145; `bdep` 2154; `bext` 2177; `xbytes_i` 2990; `xlane_from_bytes` 3022 |
| `stdlib/ext/arch/armv.x` | 1070 | 167 | `armv_create_i` 433; `armv_dsp_usub8` 1052; `armv_dsp_usad8` 1038; `armv_dsp_ssat` 1063 |
| `stdlib/ext/arch/powerpc.x` | 1118 | 144 | `powerpc_width` 251 (support); `powerpc_bytes` 260; `powerpc_from_bytes` 275; `powerpc_cmp_lane` 294 (support); `powerpc_all_cmp` 304; `powerpc_any_cmp` 315 |
| `stdlib/ext/arch/powerpc64.x` | 1072 | 144 | `powerpc64_width` 199 (support); `powerpc64_bytes` 208; `powerpc64_from_bytes` 223; `powerpc64_cmp_lane` 242 (support); `powerpc64_all_cmp` 252 |
| `stdlib/ext/arch/s390x.x` | 2063 | 231 | `s390x_lane_w` 73; `s390x_to_bytes16` 247; `s390x_from_bytes16` 266; `s390x_u128_add` 321; `s390x_u128_sub` 335; `s390x_u128_carry` 354; `s390x_u128_borrow` 364; `s390x_cmp_idx` 375 |

Supporting primitive semantics come from `stdlib/ext/arch/arch.x` (`arch_ux` 67,
`arch_sx` 70, `arch_sat_s` 202, `arch_sat_u` 216) and `stdlib/core/math/bits.x`
(`bits_mask` 784), restated as the local definitions `uxN`, `sxN`, `satSN`, `satUN`,
`maskN`.  `ushr64` models `arch.ushr(v, s, 64)` in the byte extraction paths.

## Model conventions and assumptions

- **Lane/bit patterns:** lane values are `Nat` low-bit patterns (`uxN v w = v % 2^w`);
  signed interpretations are `Int` via `sxN`; saturating conversions use `satSN`/`satUN`.
  X `integer` arithmetic is treated as mathematical integer arithmetic for index/compare
  helpers (no X 64-bit overflow model unless the source explicitly masks).
- **Vectors:** integer vectors are `List Nat`, predicates are `List Bool`. Binary lane
  operations stop at the shorter list (`List.zip` or structural recursion), matching the
  source `while i < a.length() and i < b.length()` loops. Fixed source limits are kept:
  `dsp_usub8` / `dsp_usad8` inspect at most four lanes (`take 4`), while `u128_*` always
  processes 16 byte positions.
- **Byte order:** big-endian helpers (`beByteAt`, `beLaneBytes`, `beBytesRaw`,
  `beLaneFromBytes`, `beLanesFromBytes`) model `powerpc_bytes` / `powerpc_from_bytes`,
  `powerpc64_*`, and `s390x_to_bytes16` / `from_bytes16`. Missing bytes read as 0 via
  `List.getD`; the source assumes in-range indexing on 16-byte vectors. `beBytesRaw` is
  padded with zeros to at least 16 bytes exactly like the source `while out.length() < 16`.
  Little-endian lane assembly (`a64XlaneFromBytes`) uses weighted addition; for the
  canonical byte count `nb ≤ 8` and bytes `< 256` this coincides with the source's
  non-overlapping `arch.ushl(...) | ...` shifts.
- **Source quirks captured honestly:** `aarch64_ptest`'s `want_any` parameter is never
  read by the source (it always tests whether any predicate lane is true); the model
  keeps the parameter and proves `a64Ptest p want = decide (a64Cntp p ≠ 0)` for either
  `want`. `aarch64_extw` ignores its `w` argument and masks to 32 bits; the model marks
  the binder `_w` and models that truncation. `s390x_lane_w` defaults to 32 for all
  lengths other than 16/8/4/2.
- **Loops and mutable state:** source `while` loops with mutable array updates are
  modelled by structural recursion or `List.range` maps returning new lists. In
  particular `s390x_u128_add/sub/carry/borrow` process bytes from index 15 upward in the
  source; the model recurses over a decreasing index and reverses the accumulated list so
  the result stays big-endian (MSB first), with carry/borrow threaded as a returned `Nat`.
- **Arithmetic model for 128-bit operations:** byte addition uses `beByteAt a j + beByteAt
  b j + c` with low byte `% 256` and carry `/ 256`; subtraction uses the exact `d = x - y
  - c` branch (`d ≥ 0` or `d + 256`) with borrow 0/1. Carry-in is restricted by the
  contract theorem (`c ≤ 1` for add carry bound); `s390x_u128_borrow` normalises to 0/1
  after its first step, so its bound holds for arbitrary `bin`.
- **Concrete witnesses:** the `_example` / `_roundtrip` theorems are proved with Lean's
  kernel `decide` on closed terms (not `native_decide`), exercising actual model
  computation of masks, byte packing, endianness, and 128-bit propagation.
- **Out of scope boundaries:** no runtime, memory, aliasing, hardware state, flags,
  exceptions/panics, FFI, target dispatch, concurrency, or allocation is modelled.

## Theorem list (49)

**Shared low-bit/saturation helper laws (5):** `maskN_lt`, `uxN_lt`, `uxN_of_lt`,
`satSN_lt`, `satUN_lt`.

**aarch64.x (19):**
- Predicate construction (3): `a64WhileLt_length`, `a64WhileGe_eq_map_not_lt`,
  `a64WhileLe_eq_map_not_gt`.
- Predicate algebra / `ptest` / `cntp` (5): `a64Ptest_eq_cntp_ne_zero`,
  `a64Cntp_le_length`, `a64Pnot_pnot`, `a64Pnot_por`, `a64Pnand_pnor_eq`.
- Element truncation (1): `a64Ext_bounds`.
- Bitfield helpers (7): `a64CountBitsBelow_le`, `a64BdepOne_lt`,
  `a64BextOne_lt_count`, `a64BextOne_lt_pow`, `a64Bdep_lt`, `a64Bext_lt`,
  `a64Bdep_bext_example`.
- Byte-lane packing (3): `a64XlaneFromBytes_lt`, `a64XlaneFromBytes_example`,
  `a64XbytesI_length`.

**armv.x (8):** `armvCreateI_length`, `armvCreateI_lt`, `armvDspUsub8_lt`,
`armvZipSame_fst_eq_snd`, `armvDspUsub8_self_zero`, `armvDspUsad8_lt`,
`armvDspUsad8_self_zero`, `armvDspSsat_lt`.

**powerpc.x (7):** `ppcBytes_length`, `ppcBytes_mem_lt`, `ppcFromBytes_length`,
`ppcFromBytes_lt`, `ppcFromBytes_bytes_roundtrip`, `ppcAllCmp_true_iff`,
`ppcAnyCmp_true_iff`.

**powerpc64.x (4):** `p64FromBytes_length`, `p64FromBytes_lt`,
`p64FromBytes_bytes_roundtrip`, `p64AllCmp_true_iff`.

**s390x.x (6):** `s390U128Add_contract`, `s390U128Sub_contract`, `s390U128_example`,
`s390CmpIdx_bounds`, `s390LaneW_range_examples`, `s390Bytes16_roundtrip_example`.

## Key laws

- **Shared bit/saturation helpers:** `maskN w < 2^w`; `uxN v w < 2^w`;
  `uxN v w = v` when `v < 2^w`; `satSN v w < 2^w` for `1 ≤ w`; `satUN v w < 2^w` for
  all `w`.
- **aarch64 predicate construction:** `while_lt` produces exactly `lanes` booleans;
  `while_ge` is the pointwise negation of `while_lt` and `while_le` is the pointwise
  negation of `while_gt` (lane index `i` compared as `lo + i` in `Int`).
- **aarch64 predicate algebra:** `ptest` does not depend on `want_any` and is true exactly
  when `cntp` is nonzero; the active count is at most the predicate length; `pnot` is an
  involution; `pnot (por a b) = pand (pnot a) (pnot b)`; `pnand`/`pnor` are
  `pnot ∘ (pand/por)`. All binary predicate operations truncate at the shorter list.
- **aarch64 truncation:** `extb` lanes are `< 256`, `exth` lanes `< 65536`, and `extw`
  lanes `< 2^32` (the latter masked at 32 bits regardless of `w`).
- **aarch64 bitfields:** the set-bit counter below a position is `≤` the position; a
  deposited bit-lane stays `< 2^w`; extracted bits fit in `2^(popcount mask)` and hence in
  `2^w`; list-level `bdep`/`bext` preserve those bounds. Concrete roundtrip:
  `a64Bext (a64Bdep [9, 6] [5, 10] 4) [5, 10] 4 = [1, 2]`, i.e. extract all deposited
  bits recovers the low `popcount` bits of the source lanes.
- **aarch64 byte lanes:** little-endian assembly of `nb` bytes (with missing bytes 0) is
  `< 2^(8*nb)`; concrete `a64XlaneFromBytes [0x78, 0x56, 0x34, 0x12] 0 4 = 0x12345678`;
  `xbytes_i` emits `a.length * (w/8)` bytes.
- **armv:** `create_i` yields `n` lanes each `< 2^w`; `dsp_usub8` lanes are `< 256` and a
  lane subtracted from itself is 0 (using the `zip` same-list projection equality helper);
  `dsp_usad8` is reduced modulo `2^32` and returns 0 for identical byte inputs with
  `accumulate = false`; `dsp_ssat` saturates to `< 2^width` for both signed and unsigned
  modes (unsigned negative input clamps at 0).
- **powerpc:** `bytes` length is `max 16 (a.length * (w/8))` and every emitted/padded byte
  is `< 256`; `from_bytes` yields exactly `n` lanes, each `< 2^w`; concrete big-endian
  roundtrip: `from_bytes (bytes [0x11223344, 0x55667788] 32) 2 32` recovers both lanes.
  `all_cmp` is true iff every zipped lane pair satisfies `powerpc_cmp_lane` at
  `powerpc_width a.length`; `any_cmp` is true iff some zipped lane pair does.
- **powerpc64:** the corresponding `from_bytes` length/bound and concrete roundtrip, and
  `p64AllCmp_true_iff` for the 64-bit module's width/cmp-lane mirrors.
- **s390x 128-bit byte arithmetic:** `u128_add` always returns 16 bytes `< 256` and its
  carry output is `≤ 1`; `u128_sub` always returns 16 bytes `< 256` and its borrow output
  is `≤ 1` (for any `borrow_in`); concrete checks cover `250 + 10` producing
  `[..., 1, 4]` with final carry 0, `(2^128 - 1) + 1` producing 16 zero bytes with final
  carry 1, `5 - 10` producing `[255 × 15, 251]` with final borrow 1.
- **s390x `cmp_idx`:** returns either `-1` or a found lane index `r` with `0 ≤ r`, `r <
  a.length`, and `r < b.length`.
- **s390x lane width:** `lane_w` is always one of `8, 16, 32, 64`; concrete table:
  16→8, 8→16, 4→32, 2→64, defaults 0/3→32.
- **s390x byte-16:** `to_bytes16` on the two 32-bit lanes `[0x11223344, 0x55667788]`
  (length 2 → 64-bit lanes) emits 16 bytes, and decoding with `from_bytes16 ... 2 64`
  recovers the original two lanes.

## Gaps / simplifications (honest)

These files are large instruction/capability layers; this ledger models only the selected
pure helper families above. The following are **not modelled** (not exhaustive, representative
by family):

- **aarch64.x (342 functions):** f16 rounding/bit conversion; all float arithmetic,
  comparisons, reductions and conversion (`fadd/fsub/fmul/fdiv/fmin/fmax`, `fmla/fmadd`,
  `frint`, `f2i/i2f`, fixed-point conversions, `frecp/frsqrt/frecps`, `famax`, `svexpa`,
  `scale_pred`, `recpx_pred`); integer vector arithmetic/reduction/saturation/narrowing
  (`iadd/isub/imul`, `iqmovn`, `inarrow_high`, `iaddhn/isubhn`, `ireduce_i`, `ipadd`,
  `icmp`, `icmpz`, `icmp_f`, `qdmulh`, `qdmlal`, `clz/cls/cnt/qabs/qneg`, `uqadd`,
  `addc_i`, `adr_i`, `cmla_i`, `cnot_pred`, `bitreduce`, `svpmull`, `sudot_i`, `xar`);
  lane shuffles/lane access (`rev`, `zip/uzp/trn`, `tbl/tbx`, `vext`, `vdup`, `vcombine`,
  `vget/vset`, `vbsl/veor3/vmvn`, `sve_tbl`, `sve_tbx`); `clasta/clastb`, `compact`,
  `splice`, `bgrp`, `rev_bits`, `logb`, `ptrue/pfalse`, `peor`, `index`, `dup_bool`,
  `while_rw`; all memory loads/stores/deinterleave/interleave/prefetch and system stubs
  (`dmb/dsb/isb/nop/...`); CRC (already in ExtMop), SHA/AES/SM4 crypto, dot/matrix
  families (`dot_i`, `mmla_i`, `fmmla`, `histcnt/histseg`), `pmull`/`pmull128`; float lane
  byte packing (`xbytes_f`, `xfrom_bytes_f`, `reint_fi/if/ff`, p128 conversions) and
  `xfrom_bytes_i` roundtrip (only `xlane_from_bytes` and `xbytes_i` length are modelled).
- **armv.x (167 functions):** almost all arithmetic/bitwise/shift/float/crypto/load-store
  wrappers that delegate to `arch`/`aarch64`; DSP families other than the selected ones
  (`dsp_sel`, `qadd/qsub/qdbl`, `qadd16/qadd8`, `sadd16/sadd8`, `smul/smla/smuad/smusd`,
  saturating 16-bit pair operations); lane get/set/dup/half/combine/reverse/zip/uzp/trn/
  tbl; compare (`cmp_i/cmpz/cmp_f/abscmp_f/tst`); conversions; p128 and dot/mmla/crypto.
  Only `create_i`, `dsp_usub8`, `dsp_usad8`, `dsp_ssat` are modelled.
- **powerpc.x (144 functions):** generic wrappers (`gbin/gun/i2/f2/conv/cast/is_float`,
  typed vector dispatch), `merge_half`/`merge_eo`, `pack`/`unpack`, `sld_bytes`,
  `shift_bytes`, `shift_var_byte`, `vec_abs/add/addc/adde/adds/sub/subs/neg/mul/div/
  min/max/avg/round/ceil/floor`, `vec_and/or/xor/andc/orc/nand/nor/orc`, comparison masks
  (already partly in ExtMop), `vec_cmpb`, `cntlz`, saturating/accumulating multiply
  (`madd/madds/msum/msums/mradds`), `sum2s/sum4s`, `splat/splats/splat_*`, `perm/sel`,
  `rl/sl/sr/sra/slo/sro/sll/srl/slv/srv`, `extract/insert`, memory `ld/lde/ldl/st/ste/stl/
  xl/xst/xxpermdi`, `mfvscr`, `trap`. Only `bytes`, `from_bytes`, aggregate compare, and
  the supporting width/cmp-lane are modelled.
- **powerpc64.x (144 functions):** same classes as `powerpc.x`; additionally
  `p64AnyCmp_true_iff`, `merge_half`/`merge_eo`, `xxpermdi`, pack/unpack/shifts/sld, all
  vector arithmetic/FP/memory/gf/sum families and splats are unmodelled. Only
  `p64FromBytes_*`, the concrete roundtrip, and `p64AllCmp_true_iff` are new; `p64Width`/
  `p64CmpLane` are supporting model aliases of the duplicated source bodies.
- **s390x.x (231 functions):** `is_float`/`to_float` generic casts, `iop`/`iunop`/`fop`
  vector dispatch, `s390x_f32_vec`/`f64_vec`, `cmp_mask`/`cmp_mask_float`/`agg_cmp`,
  `all_nan`/`all_numeric`/`any_numeric`, `test_mask`/`fp_test_data_class`, all `vec_*`
  arithmetic/logical/MIN/MAX/AVG/ABS/NEG/POPCNT/CLZ/CTZ/SQRT/ROUND/ADDS/SUBS/CMP/FIND/
  CMPrg/CMPnrg families, pack/packsu/unpack/merge/sld/splat/extract/insert/promote/gather,
  vector `load/store/gather/len` paths, lane shifts (`sl/sr/sra/rl/rli/sll/srl/sral/srab/
  slb/srb/srdb`), multiply-add/gfmsum families, `vec_add_u128`/`vec_sub_u128` wrappers,
  `checksum`/`bperm`/`sum`/`msum`/`gfmsum_128`, conversions (`double/float/extend/fp16/
  round/signed/unsigned`), `genmask` variants, `revb`/`reve`, `cp_until_zero`,
  `search_string_cc`, `splat_generic`, `push_float/int`, `sum2/sum4`. Existing ExtMop
  covers FP-class mask bits and genmask/range-mask/test-mask helpers; those are not
  re-proved here. The `T`-generic float conversion/casting of `to_bytes16` is unmodelled
  (only integer/Nat lanes are represented).
- **Cross-cutting:** X's signed 64-bit / arbitrary integer bit-width semantics beyond
  explicit `uxN`/`sxN` masks, runtime panics and out-of-bounds behaviour, mutable
  aliasing, memory/register/flag effects, target dispatch/feature detection, FFI, and
  hardware-specific exact IEEE NaN/tie/rounding payload behaviour are not modelled.
  Concrete `_example`/`_roundtrip` laws prove closed witnesses; they do not claim
  general roundtrip/inverse theorems beyond the listed bounds/lengths and the concrete
  cases.
