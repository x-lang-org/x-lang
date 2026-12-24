# Proof Ledger: StdlibArchMoreG

**File:** `formal/XDesign/StdlibArchMoreG.lean`
**Namespace:** `XDesign.Stdlib.ArchMoreG`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibArchMoreG.lean
```
**Check result:** exit 0, zero errors and zero warnings (empty compiler output on the command above).
**Checks:** 49 top-level `theorem` declarations (all uniquely named); no proof escapes or
restricted list/condition-split constructs (`List.set` / `split_ifs` are not used; condition
splits use `by_cases` with `ite_eq_left`/`ite_eq_right`, arithmetic uses `omega`, and
`decide` is used only on closed concrete facts). UTF-8 without BOM, LF line endings, trailing
newline. A temporary copy with `#print axioms` on all 49 theorems reported only subsets of
`[propext, Classical.choice, Quot.sound]`:
- 46 `[propext, Classical.choice, Quot.sound]`
- 1 `[propext]` (`loongvTestnz_range`)
- 2 no axioms (`uxW_lt`, `amdgpuLaneWrapper_laws`)
No `sorryAx` or user axioms occurred. Representative results:
- `archSatUnsigned_laws`: `[propext, Classical.choice, Quot.sound]`
- `loongvTestnz_spec`: `[propext, Classical.choice, Quot.sound]`
- `x86Bf16FromF32_laws`: `[propext, Classical.choice, Quot.sound]`
- `armvDspQadd_laws`: `[propext, Classical.choice, Quot.sound]`
- `s390VecCount_laws`: `[propext, Classical.choice, Quot.sound]`
- `rvClmul_laws`: `[propext, Classical.choice, Quot.sound]`
- `hxClipSigned_laws`: `[propext, Classical.choice, Quot.sound]`

`formal/XDesign.lean`, `formal/README.md`, existing ledgers, and all existing Lean modules
were left unchanged (this file is standalone with `import Init`).

## Relation to existing StdlibExtMop / StdlibArchMore* ledgers

All prior arch/ext ledgers were checked before choosing families:
`formal/ProofLedgerExtMop.md` (690 theorems; arch sections 1–15),
`formal/ProofLedgerArchMore.md` (49), `ProofLedgerArchMoreB.md` (47),
`ProofLedgerArchMoreC.md` (49), `ProofLedgerArchMoreD.md` (40),
`ProofLedgerArchMoreE.md` (45), and `ProofLedgerArchMoreF.md` (47).

- **arch.x:** ExtMop Section 1 covers the core `maskN`/`uxN`/`sxN`/shift/saturate/rotate/
  `notb`/`fmask`/`splat`/`kmask` primitives; ArchMoreC covers `w_modshift`, `w_all_true`,
  `w_any_true`, `cmp_code`, `signMask`, `pdep`/`pext`/`bextr`/`bzhi`; ArchMoreE covers
  `rotl8`/saturating 64-bit helpers; ArchMoreF covers average, merge/zero-mask and absolute
  difference. This file adds the unmodeled element/vector bitwise, min/max, saturating add/sub
  wrappers, all ten compare predicates and vector wrappers, `tst`/`vbic`/`vorn`/`bsl`,
  insert/extract, `concat`/`half` and `vext` families.
- **loongv.x:** ExtMop had an explicit zero-theorem rationale; ArchMoreC later modeled
  `notb`/`abs_s`/`clz`/`clo`/`pcnt`, the unsigned saturating bounds, `fp32_imm`/`fp64_imm`/
  `vldi`, and `i_bin`/`i_un`/`i_imm`/`i_shift`; E modeled `i_tern`/`bitsel`; F modeled
  `cast_pad`/`concat`/`extract_half`/`insert_half`/`pickve`/`insgr2vr`/`splat_lanes`/
  `mask_result`/`q_replve0`. This file deliberately does **not** re-add `repeat_low/u16/u32`
  or `expand_u8` (already modeled in ArchMoreC) and only extends `sat_add_lane`/`sat_sub_lane`
  on the signed branch (C modeled only the unsigned branch). New families: `testnz`,
  unsigned `divmod_lane`, `shuf_b`, `crc_step`, `repl_lane`, `shuf_lanes`, `mask_lanes`.
- **x86half.x:** ExtMop Section 15 and ArchMoreD/E/F cover half/bf16 overflow/tiny, rounding
  shift, fpclass, lane16, string `sval`/`pair_eq`, `str_n`/`width`, keylock, tiles, resize,
  AES rotword/rcon, idx/permutex, cmerge/czero, vec_bytes/dwords. This file adds
  `f32_to_bf16_bits`/rounding-mode contracts (restating the small `bf16_ovf` helper locally),
  scalar merge/zero-mask structural dispatch, `str_elem`/`str_nullpos`/`str_null_flag`, and
  DBSAD. The `str_n`/`str_width`/`byte_at`/`lane16` helpers are local restatements for a
  standalone file, not new claims about those helper functions.
- **aarch64.x:** ExtMop Section 8 and ArchMoreA/E/F cover `ldx`, CRC, while predicates,
  `ptest`/`cntp`, extend/bdep/bext, `xbytes`, index/`peor`/pred-zero/`vtbl`, zip/uzp/trn,
  `clast`, `compact`, hist and bitreduce. New here: `icmp` dispatch/vector compare, saturating
  `qabs`/`qneg`, and `vcombine`.
- **armv.x:** ExtMop Section 9, ArchMoreA/E/F cover `ux`/`sx`, CRC, create/uskew/usad/ssat,
  `dsp_sel`/`qadd`, and `qadd16`/`qadd8`/`smuad`. New here: scalar `dsp_qadd`/`qsub`/`qdbl`
  and the `p128_add` wrapper.
- **powerpc.x / powerpc64.x:** ExtMop Section 13, ArchMoreA/E/F cover width, bytes/from_bytes,
  compare helpers, merge/pack/unpack/insert/`vec_xxpermdi`. New here: `vec_sel` and
  `vec_sum2s`, plus the duplicated `powerpc64_vec_sum2s` body.
- **s390x.x:** ExtMop Section 14, ArchMoreA/E/F cover FP-class/mask helpers, lane width,
  bytes16/u128/cmp_idx, splat/reve/extract/insert, parity lane, `vec_sel`/pack/packs/avg/popcnt.
  New here: integer-path `vec_cntlz`/`vec_cnttz` and `vec_sum2`/`vec_sum4`.
- **riscv32.x / riscv64.x:** ExtMop Sections 11–12, ArchMoreB/E/F cover masks/put/lanes_count,
  clz/clrs, pkbt/pktb, sunpkd, pbsad, orc_b, swap16/8, and halfword saturating add/sub. New
  here: the carry-less multiply family (`clmul`/`clmulh`/`clmulr`) for both XLEN files.
- **hexagonv.x:** ExtMop B/D/E/F cover predicates, popcount, lo/hi/combine/packhl/shift/rol,
  `bit_mod`, compare, Q-predicate/`qsetq`/`vand`/`vqmask`, `vadd_clb`, `vpopcount`,
  `p_lanes`/`p_pack`, TLB/any compare, `vdeale`/`vshuff`/`vsxt`/`vzxt`/`vmux`, `pbitsset`/clr.
  New here: `clz`/`clo`/`clb`/`ctz`/`cto`/`normamt` bit scans and `clip_signed`.
- **amdgpu.x:** ExtMop Section 4 (49 theorems) and ArchMoreF cover wave/ballot/reductions,
  perm/perlane, and U32 read/write lane helpers (`readLaneU32N`/`writeLaneU32N`). This file
  models the remaining unmodeled wrappers `wave_reduce_umax`/`umin`,
  `readfirstlane_u32`/`u64`, `readlane_u64`, `writelane_u64`, `dispatch_id`,
  `groupstaticsize`; `readlane_u32`/`writelane_u32` are deliberately left to ExtMop.
- **nvptx.x:** ExtMop Section 7 already proves 10 axioms/contracts (f16x2 packing, defaults,
  malloc/trap/assert). No new nvptx theorem is added here; its float f16x2 arithmetic remains
  unmodeled (honest gap).

## Source under proof

All sources are under `stdlib/ext/arch/` in the current checkout; start lines are in the
current source files.

| File | Lines | Functions | Modelled functions (source start lines) |
| --- | ---: | ---: | --- |
| `arch.x` | 26709 | 5682 | `arch_e_and` 469, `arch_e_or` 481, `arch_e_xor` 493, `arch_e_andnot` 505, `arch_k_and_i` 472, `arch_k_or_i` 484, `arch_k_xor_i` 496, `arch_k_andnot_i` 508; `arch_e_min_s` 517, `arch_e_max_s` 532, `arch_e_min_u` 547, `arch_e_max_u` 562, `arch_k_min/max_*` 523/538/553/568; `arch_e_adds_s` 577, `arch_e_subs_s` 589, `arch_e_adds_u` 601, `arch_e_subs_u` 613 (via `arch_sat_s` 202, `arch_sat_u` 216); `arch_e_cmpeq` 677, `arch_e_cmpne` 831, `arch_e_cmpgt_s` 692, `arch_e_cmplt_s` 707, `arch_e_cmpgt_u` 722, `arch_e_cmplt_u` 737, `arch_e_cmple_s` 771, `arch_e_cmpge_s` 786, `arch_e_cmple_u` 801, `arch_e_cmpge_u` 816 and all ten `arch_k_cmp*_i` 683–837; `arch_e_tst` 2494, `arch_e_vbic` 2509, `arch_e_vorn` 2512, `arch_k_tst_i` 2500, `arch_k_bsl_i` 2533; `arch_k_extract_i` 1942, `arch_k_insert_i` 1945; `arch_w_concat_i` 2864, `arch_w_half_i` 2892, `arch_w_vext_i` 2831. Support: `arch_ux` 67, `arch_sx` 70. |
| `loongv.x` | 7224 | 1635 | `loongv_testnz` 2100; `loongv_divmod_lane` 287 (unsigned `w < 64` branch); `loongv_sat_add_lane` 223, `loongv_sat_sub_lane` 248 (signed branch); `loongv_shuf_b` 1104; `loongv_crc_step` 2535; `loongv_repl_lane` 1277; `loongv_shuf_lanes` 1928; `loongv_mask_lanes` 2061. |
| `x86half.x` | 7978 | 1453 | `x86half_bf16_ovf` 252, `x86half_f32_to_bf16_bits` 267 (bit-pattern model; `bf16_to_f32` 248 only as bits); `x86half_scalar_merge_bin` 1216, `x86half_scalar_zerom_bin` 1233, `x86half_scalar_unary_merge` 1248, `x86half_scalar_unary_zerom` 1263 (via `x86half_hget` 619 / `lane16` 375); `x86half_str_elem` 1702, `x86half_str_nullpos` 1722, `x86half_str_null_flag` 1915 (via `str_n` 1697 / `str_width` 1717 / `byte_at` 1613); `x86half_absdiff_i` 1651, `x86half_dbsad_vec` 1656. |
| `aarch64.x` | 3291 | 342 | `aarch64_icmp` 680 (dispatch over the `arch.x` compare wrappers); `aarch64_qabs` 1416, `aarch64_qneg` 1432; `aarch64_vcombine_i` 832 (delegating to `arch_w_concat_i`). |
| `armv.x` | 1070 | 167 | `armv_dsp_qadd` 885, `armv_dsp_qsub` 888, `armv_dsp_qdbl` 891; `armv_p128_add` 798. |
| `powerpc.x` | 1118 | 144 | `powerpc_vec_sel` 948; `powerpc_vec_sum2s` 1053. |
| `powerpc64.x` | 1072 | 144 | `powerpc64_vec_sum2s` 1001 (same body as `powerpc_vec_sum2s`). |
| `s390x.x` | 2063 | 231 | `s390x_vec_cntlz` 554 and `s390x_vec_cnttz` 557 via `s390x_iunop` 130 (ops 22/23); `s390x_vec_sum2` 2041, `s390x_vec_sum4` 2052. |
| `riscv32.x` | 1500 | 183 | `riscv32_clmul` 207, `riscv32_clmulh` 218, `riscv32_clmulr` 229. |
| `riscv64.x` | 1497 | 185 | `riscv64_clmul` 217, `riscv64_clmulh` 228, `riscv64_clmulr` 239. |
| `hexagonv.x` | 3821 | 330 | `hexagonv_clz` 415, `hexagonv_clo` 426, `hexagonv_clb` 437, `hexagonv_ctz` 453, `hexagonv_cto` 464, `hexagonv_normamt` 450; `hexagonv_clip_signed` 521. |
| `amdgpu.x` | 176 | 53 | `amdgpu_wave_reduce_umax` 121, `amdgpu_wave_reduce_umin` 122, `amdgpu_readfirstlane_u32` 125, `amdgpu_readfirstlane_u64` 126, `amdgpu_readlane_u64` 128, `amdgpu_writelane_u64` 134, `amdgpu_dispatch_id` 23, `amdgpu_groupstaticsize` 24. |

Supporting primitive semantics come from `arch.x` (`arch_ux` 67, `arch_sx` 70,
`arch_sat_s` 202, `arch_sat_u` 216), `bits.mask`, and the `arch` shift helpers, restated
locally as `uxW`, `maskW`, `sxW`/`sxVal`, `satUW`, `satSW`, `ushl64M`/`ushr64M` and the
bit-scan recursion helpers.

## Model conventions and assumptions

- **Lane/bit patterns:** lanes are `Nat` low-bit values (`uxW v w = v % 2^w`); signed views
  use `sxW` into `Int`, matching the `w < 64` branch of `arch.sx`. `sxW_eq_iff` proves that
  two signed views agree iff the low-`w`-bit patterns agree. `satUW`/`satSW` model the
  unsigned and signed `arch_sat_*` branches for `w < 64`; wider `w` behaviour (source returns
  an input integer, or X 64-bit overflow semantics) is not modelled.
- **Vectors:** `List Nat`; binary helpers stop at the shorter list (`List.zipWith`) or use
  `List.range` maps matching source `while i < a.length() and i < b.length()` guards. Indexed
  read-backs use `getElem?` with explicit length bounds. Out-of-range source array accesses
  are replaced by `getD _ 0` (a convention inherited from earlier files); source panics are
  not modelled.
- **arch.x:** the `w < 64` masked unsigned compare branch of `arch_ult` is modelled by direct
  masked comparison; the `w >= 64` signed-64 compare branch is not. `eAndnot` models
  `(x ^ mask) & y` in the source order. `archSatUnsigned_laws` models the `w < 64` paths;
  `archSatSigned_laws` models the signed `w`-bit clamp via `satSW` with explicit
  high/low branch laws. `arch_k_insert_i`/`extract_i` treat out-of-range lane indices as no-op
  / zero (source indexes unchecked). `arch_w_vext_i` takes a nonnegative `n` index.
- **loongv.x:** `testnz` is modelled with `List.any` accumulators; the exact four-way
  `is_zero`/`is_v` semantics are characterized by `testnzCond`. `divmod_lane` models the unsigned
  `w`-bit quotient/remainder branch (`ux(b,w) == 0` guard, quotient/remainder masked to `w`
  bits); this agrees with the source `w < 64` branch, while the signed branch and the 64-bit
  `udivmod64` loop are not modelled. The signed saturating lane
  theorem uses `sxW`/`satSW` on `w`-bit patterns (the unsigned bounds were already covered by
  ArchMoreC and are not re-proved). `shuf_b` copies source lanes without masking and decodes
  `c[_] & 31` as `% 32` for nonnegative lanes. `shuf_lanes` masks indices with
  `2*(n/halves)-1`; `halves = 0` returns `[]` in the model (source division/panic not
  modelled). `mask_lanes` preserves the source's unusual `shift = j*w < lanes_per_half`
  condition and 64-bit shift truncation; missing input lanes read as 0 and `w = 0` gives
  `lanes = 0`. `repl_lane` covers modes 0/1/2 and guards `halves_lanes = 0` (source unchecked
  modulo); it returns raw replicated lane values as the source does. `crc_step` models a
  64-bit byte pattern (`byteAt64`), eight bit-steps per byte, outer `nbytes` recursion and
  final 32-bit `ux` masking.
- **x86half.x:** float arguments are represented by their 32-bit patterns; `f32_to_bf16_bits`
  models sign/exp/frac extraction, NaN quieting (OR bit 6), infinity, rounding-increment
  selection (`bf16IncCheck` mirrors the four `rc` cases, including ties-to-even for `rc = 0`,
  directed modes 1/2 and truncation otherwise) and overflow via `x86Bf16Ovf`. Actual float
  NaN-payload propagation and hardware MXCSR/FP behaviour are out of scope.
  `scalar_merge`/`zerom`/`unary` helpers abstract the `hbin`/`hun` arithmetic result as
  parameter functions `f`/`g`; the theorem proves the 8-lane structural dispatch and lane
  read-back (lane 0 selected/merged, lanes 1..7 copied from `a`), not the numeric value of
  `hbin`/`hun`. String helpers assume nonnegative `i`/`la` (source negative-index/abs paths
  are not modelled); `str_nullpos` maps source `-1` to `Option.none` and simplifies the
  `elem & mask(width) == 0` test to `elem = 0` (justified by `elem < 2 ^ width`, proved in
  `x86StrElem_laws`). DBSAD flattens the temporary `t` list as a formula over `b`/`imm` and
  uses byte fallback 0; byte values are always `< 256`, so each four-byte SAD is `< 1024` and
  the `& 65535` mask is a no-op (proved).
- **aarch64.x:** `aarch64_icmp` dispatch kind 0..4 (0 eq, 1 ge, 2 gt, 3 le, 4 lt, otherwise
  ne), signed flag choosing signed vs unsigned `arch.x` compare wrappers; the model's
  `cmpVecSpec` is the shape/readback contract of the selected vector. `vcombine` is the
  shared `arch_w_concat_i` model (`kConcat`). `qabs`/`qneg` use closed forms over `w`-bit
  patterns (`u < 2^(w-1)`, `u = 2^(w-1)`, otherwise `2^w - u`; two's complement for qneg),
  matching the source for `w < 64`; the source `w >= 64` `INT64_MAX`/`MIN` branch is not
  modelled.
- **armv.x:** `dsp_qadd`/`qsub`/`qdbl` clamp signed 32-bit sums to `[-2^31, 2^31 - 1]`;
  `p128_add` is the 64-bit lane XOR (`aarch64.veor_i`).
- **powerpc*.x:** `vec_sel` models per-lane `(x & ~mask) | (y & mask)` with
  `mask = c & bits.mask(w)` (source does not pre-mask `a`/`b`, but the mask clears high bits);
  `vec_sum2s` gathers `a[0]/a[2]` and `a[1]/a[3]` with length checks, adds `b[0]`/`b[1]` when
  present, saturates each to 32 bits and appends two zeros. The powerpc64 duplicate is proved
  equal by definition.
- **s390x.x:** `vec_cntlz`/`vec_cnttz` model the integer branch of `s390x_iunop` ops 22/23
  through recursive low-`w`-bit scans; outputs are masked `% 2^w` matching the source `& m`;
  the generic float/T dispatch path of `s390x_un` is not modelled. `vec_sum2` preserves the
  source's overlapping-window loop (`min len - 1` outputs); `vec_sum4` groups of four with
  stride 4 (`min len / 4` outputs); sums are mathematical `Nat` arithmetic (no X integer
  overflow bound).
- **riscv32/64:** `clmulLoop` is a recursive 64-step loop with a shift selector; `clmul`
  uses `ushl(a,i,64)`, `clmulh` uses `ushr(a,64-i,64)`, `clmulr` uses `ushr(a,63-i,64)`,
  exactly mirroring the source shifts (including the `i = 0 -> shift 64 -> 0` quirk for
  `clmulh`). `ushl64M`/`ushr64M` match `arch.ushl`/`arch.ushr` on 64-bit patterns.
  `riscv32_*` and `riscv64_*` have identical source bodies and are modelled by the same
  functions, with wrapper equality proved.
- **hexagonv.x:** leading/trailing scans are recursive over the low `w` bits; `clb` selects
  leading-ones when the sign/top bit is 1 and leading-zeros otherwise, `normamt = clb`.
  `clip_signed` models `n = 0 -> 0`, `n >= 32 -> sxW a 32`, and `0 < n < 32` returning the
  nonnegative `n`-bit saturated pattern reinterpreted as a 32-bit signed value (as the source
  `s32(sat_s(...))` does), with range bounds proved.
- **amdgpu.x:** wrappers are pure projections/masks: `wave_reduce_umax`/`umin`,
  `readfirstlane_u32` use `uxW _ 32`; `readfirstlane_u64`/`readlane_u64` are identity;
  `writelane_u64` returns `value` at lane 0 else `default`; `dispatch_id` and
  `groupstaticsize` are 0.
- **Concrete facts:** the `_example`/concrete equalities are closed kernel `decide` facts
  (no `native_decide`), used for bf16 encodings, SAD/CRC/string/repl/shuffle examples, DSP
  saturation, clmul small products, and hex bit-scan patterns.

## Theorem list (49)

**Shared support (4):** `maskW_lt`, `uxW_lt`, `rangeMap_get?`, `sxW_eq_iff`.

**arch.x (15):**
- Bitwise/min/max scalar+vector (4): `archBitwiseScalar_laws`, `archBitwiseVec_laws`,
  `archMinMaxScalar_laws`, `archMinMaxVec_laws`.
- Saturating (4): `satSW_lt`, `satSW_zero`, `archSatUnsigned_laws`, `archSatSigned_laws`.
- Comparisons (2): `archCompareScalar_laws`, `archCompareVec_laws`.
- Test/select (2): `archTstSelectScalar_laws`, `archTstSelectVec_laws`.
- Lane helpers (3): `archInsertExtract_laws`, `archConcatHalf_laws`, `archVext_laws`.

**loongv.x (9):** `loongvTestnz_range`, `loongvTestnz_spec`, `loongvDivmodUnsigned_laws`,
`loongvSatSigned_laws`, `loongvShufB_laws`, `loongvCrcStep_laws`, `loongvReplLane_laws`,
`loongvShufLanes_laws`, `loongvMaskLanes_laws`.

**x86half.x (7):** `x86Bf16FromF32_laws`, `x86Bf16Round_laws`, `x86ScalarMerge_laws`,
`x86StrElem_laws`, `x86StrNullpos_laws`, `x86StrNullFlag_laws`, `x86Dbsad_laws`.

**aarch64.x (3):** `aarch64Icmp_laws`, `aarch64QabsQneg_laws`, `aarch64Vcombine_laws`.

**armv.x (2):** `armvDspQadd_laws`, `armvP128Add_laws`.

**powerpc.x / powerpc64.x (2):** `ppcVecSel_laws`, `ppcSum2S_laws`.

**s390x.x (2):** `s390VecCount_laws`, `s390VecSum_laws`.

**riscv32.x / riscv64.x (2):** `rvClmul_laws`, `rv32rv64Clmul_laws`.

**hexagonv.x (2):** `hxBitScan_laws`, `hxClipSigned_laws`.

**amdgpu.x (1):** `amdgpuLaneWrapper_laws`.

**Count check:** 4 + 15 + 9 + 7 + 3 + 2 + 2 + 2 + 2 + 2 + 1 = 49.

## Key laws

- **Bitwise/min-max:** scalar `eAnd`/`eOr`/`eXor`/`eAndnot` bounds, commutativity,
  idempotence and complements; vector `kAnd`/`kOr`/`kXor`/`kAndnot` length `min`, indexed
  read-back and `< 2^w`; `eMinU`/`eMaxU` and signed `eMinS`/`eMaxS` bounds, order laws,
  commutativity, idempotence, signed-order selection; vector versions have shape/read-back
  and bounds.
- **Saturating:** `satUW`/`satSW` bounds; unsigned `eAddsU`/`eSubsU` bounds, zero/self laws,
  zero-saturation characterization and `maskW` clipping; signed `eAddsS`/`eSubsS` bounds,
  commutativity, zero/self zero and explicit high/low clamping to `2^(w-1)-1` / `2^(w-1)`.
- **Comparisons:** all ten scalar comparisons satisfy their iff-style branch implications
  (mask when predicate holds, 0 otherwise), self laws and symmetry/duality
  (`cmpltS x y = cmpgtS y x`, `cmpleS x y = cmpgeS y x`, similarly unsigned); vector
  `cmpVecSpec` gives min length and indexed read-back for all ten wrappers.
- **Test/select and lane helpers:** `eTst` is 0/mask with zero/nonzero split and commutative;
  `eVbic`/`eVorn` bounds and identities; `bslLane 0 b c = c`, `bslLane mask b c = b`;
  `kTst`/`kBsl` shape, read-back and bounds; `kInsert` preserves length, overwrites the
  selected lane, leaves others, and is a no-op out of range; `kExtract` bound; `kConcat` length
  sum, left/right read-back and bounds; `kHalf` low/high lengths and indexed read-back;
  `kVext` length `a.length`, carry-over from `b` or 0, and bounds.
- **loongv:** `testnz` returns 0/1 and exactly characterizes the four `is_zero`/`is_v`
  quantifiers; unsigned `divmod` result is `< 2^w`, zero on zero divisor, and exact
  quotient/remainder; signed saturating lane add/sub bounds, commutativity, zero/self and
  high/low clamps; `shuf_b` length `16*halves` and indexed source selection; `crc_step`
  `< 2^32`, zero `nbytes` identity, zero-input/zero-CRC zero and `byteAt64 value 8 = 0`;
  `repl_lane` lengths (`a.length`, `2*(a.length/2)`), mode 0/1/2 read-back and concrete mode
  examples; `shuf_lanes` empty for `halves = 0`, length `halves*(len/halves)`, indexed lane
  read-back and bounds; `mask_lanes` length `halves*(128/w)`, indexed read-back, bounds and
  the concrete `[1,2,3,4]`/`w=32`/`kind=2` output `[15,0,0,0]`.
- **x86half:** bf16 conversion bound `< 65536`, NaN-quieting/infinity branch equalities and signed
  concrete encodings, rounding-increment mode laws (`rc=0` ties-to-even, `rc=1` negative, `rc=2` positive,
  `rc>=3` truncating) and concrete encodings; scalar merge structural lengths (8) and lane
  read-back for all four merge/zero-mask functions; string element bounds by width, out-of-range
  zero, byte/word mode read-back, `nullpos` soundness/completeness (`some r` first zero, `none`
  all nonzero), `null_flag` parity 0/1 and explicit/implicit characterizations; DBSAD length
  `nbytes/2`, indexed read-back, `< 65536` range and empty case.
- **aarch64/armv/powerpc/s390:** icmp dispatch shape/read-back; qabs/qneg bounds, idempotence,
  two's-complement involution and concrete lanes; vcombine concat read-back; ARM scalar
  saturating qadd/qsub/qdbl bounds, commutativity, zero/self and concrete saturation; p128 XOR
  shape/bounds/self-zero; `vec_sel` mask endpoints (all-zero mask picks `a`, all-one mask
  picks `b`) and bounds; `vec_sum2s` length 4, indexed outputs, empty zero vector and p64
  duplicate equality; s390 count bounds/zero=w/concrete and sum2/sum4 lengths/read-back/
  overlapping-window concrete values.
- **riscv/hex/amdgpu:** clmul/clmulh/clmulr bounds `< 2^64`, zero identities for either
  operand, concrete small products (`3*3 -> 5`, `2*3 -> 6`), and riscv32/64 wrapper equality;
  hex bit scans bounded by `w`, zero edge values and concrete patterns; clip_signed zero/wide/
  narrow laws, `0 <= result < 2^n` for narrow lanes, global signed-32 range and concrete
  saturation; amdgpu wrapper projections, bounds, zero-lane write behavior and zero dispatch/
  group-size contracts.

## Honest gaps

- **Coverage is partial:** the source modules contain thousands of pure helpers (arch.x 5682,
  loongv.x 1635, x86half.x 1453 functions); this file proves contracts for 49 theorems over a
  small selected subset. Most instructions, float/vector arithmetic, crypto/AES/SHA/SM4,
  AMX tiles, memory/load/store and target dispatch are untouched.
- **Width branches:** signed `w >= 64` behaviour (`arch_sx`, `arch_sat_s`, `aarch64 qabs/qneg`
  INT64 branch, loongv 64-bit udivmod) and X 64-bit integer overflow semantics are not
  modelled; several theorems use the `w < 64` masked/signed conventions stated above.
- **Signed/negative domains:** source negative indices, negative shifts, negative `la` in
  `str_null_flag`, `imm` sign extension and out-of-range array panics are not modelled.
  `str_nullpos` maps `-1` to `none`; OOB reads use `getD 0`.
- **x86half gaps:** float-level IEEE rounding/NaN payloads beyond bit-level branch selection,
  `hbin`/`hun` numeric arithmetic (abstracted as parameters in the merge contract), AMX tile
  state, AES/keylock, FP8 and the remainder of the SIMD/string families are unmodeled.
- **loongv gaps:** `fclass`, `frstp`, `perm_pair`, `shuf4i`, `extrins`, `logb_val`, float
  conversions and memory helpers are unmodeled; `mask_lanes` keeps the source's unusual shift
  condition and only proves shape/bounds, not semantic bit-mask correctness beyond concrete
  examples; `crc_step` is bit-loop modeled without a reference CRC polynomial cross-check.
- **Other modules:** aarch64 `vrbit`/`vrev`/`vext`/`uadd`/clz/cls and remaining NEON/SVE ops;
  armv `dsp_sadd16`/`sadd8`/`smul`/`smla`/`smusd` and float wrappers; powerpc `vec_perm`,
  `vec_sld`, shifts, saturating ops and `powerpc64` duplicates beyond `sum2s`; s390x `un`
  float/generic path, `vec_revb`, `vec_sld`, `vec_perm`, unpack/merge/cp/search and string ops;
  riscv AES/SHA/SM and vector instructions; hexagonv vector (HVX) operations and predicates
  beyond the scalar scans/clips; amdgpu wave/ballot/reduction/barrier/device builtins already
  partially in ExtMop; **nvptx.x** gets no new theorems here (ExtMop Section 7 remains its
  coverage; its f16x2 float arithmetic remains unmodeled).
- **Axioms:** every theorem is an ordinary kernel proof; the `#print axioms` sweep found only
  subsets of `[propext, Classical.choice, Quot.sound]`, with no `sorryAx` or user axioms.
