# Proof Ledger: StdlibExtMop

**File:** `formal/XDesign/StdlibExtMop.lean`
**Namespace:** `XDesign.Stdlib.ExtMop`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibExtMop.lean
```
**Check result:** exit 0, no errors (only standard `if_pos`/`if_neg` deprecation warnings).
**Checks:** 690 `theorem` declarations (all unique); no `sorry`, `admit`, custom `axiom`, or `native_decide`. A temporary copy with `#print axioms` for the earlier 624 theorems reported: 222 no axioms, 188 only `[propext]`, 79 `[propext, Classical.choice]`, 3 `[propext, Quot.sound]`, and 132 `[propext, Classical.choice, Quot.sound]`; no `sorryAx` or user axioms occurred. The 36 wave-3 additions in Section 46 and the 30 wave-6 additions (arch/riscv64/riscv32 lane/mask/saturation laws, memory-grow bounds, metrics/progress/profile/testx helpers, and summary witnesses) are ordinary kernel proofs in the same file; the file compiles exit 0 without `sorry`/`admit`/custom axioms/`native_decide`, but the `#print axioms` sweep was not recomputed for them.

## Model conventions

- `Str` is `List Nat` of ASCII/byte character codes (`< 256` where a byte domain is required); `Nat` represents unsigned bit patterns and `Int` signed values.
- `Option` models a success/failure result when the error payload is irrelevant; exact error contracts use `Except Str Unit`, `Except String Nat`, or small result records.
- Bit operations are low-bit `Nat` functions; width/shift/saturation domains are stated in each theorem and, where needed, restricted to nonnegative widths and lane counts.
- Loops in the models are structural/fueled counterparts of the source loops; models track source control flow and constants, not runtime FFI, allocation, memory mutation, threads or I/O.
- Overlap with `StdlibNet2`/`StdlibNetPath` is not duplicated; this file covers the remaining assigned `arch`, `debug`, `http` and `system` modules (48 modules: 47 have contracts below; `loongv.x` has the explicit rationale after the arch sections).

## Coverage and theorem list (by source module)

### Section 0: Foundation: shared string and character helpers (no direct source module) (1 theorems)

**Modeled declarations:** `Str`, `chSpace`, `chTab`, `chLF`, `chCR`, `chColon`, `chSemi`, `chEq`, `chPlus`, `chPercent`, `chAmp`, `chQuote`, `chBackslash`, `chOpenBracket`, `chCloseBracket`, `chAt`, `chDot`, `chMinus`, `chUnderscore`, `isWSChar`, `trimL`, `trimR`, `trimStr`, `lowerCharC`, `upperCharC`, `lowerStrC`, `upperStrC`, `isDigitC`, `digitsToNatAux`, `digitsToNat`, `decDigitsAux`, `decDigits`, `splitOnAux`, `splitOn`.

**Modeled functions/helpers:** shared ASCII/byte string support: character constants (`ch*`), `isWSChar`, `trimL`/`trimR`/`trimStr`, `lowerCharC`/`upperCharC`/`lowerStrC`/`upperStrC`, `isDigitC`, `digitsToNatAux`/`digitsToNat`, `decDigitsAux`/`decDigits`, `splitOnAux`/`splitOn`.

**Theorem names:** `splitOn_ne_nil`.

**Key laws:** `splitOn_ne_nil`: splitting any string on a separator always returns a non-empty list of fields, including the empty string. The other definitions are structural support for the module-specific models and are checked through closed examples below.

**Unmodeled gaps:** General trim/lower/upper/decimal-format/split laws are not proved separately here; `splitOn_ne_nil` is the only standalone theorem in this foundation section.

### Section 1: `stdlib/ext/arch/arch.x` (46 theorems)

**Modeled declarations:** `maskN`, `uxN`, `sxN`, `ushrN`, `ushlN`, `sarN`, `satSN`, `satUN`, `rotlN`, `rotrN`, `notbN`, `fmaskN`, `splatN`, `kmaskAux`, `kmaskI`, `kmaskzAux`, `kmaskz`.

**Modeled functions/helpers:** core bit-pattern helpers corresponding to the `arch` lane engine: `maskN`, `uxN`, `sxN`, `ushrN`, `ushlN`, `sarN`, `satSN`, `satUN`, `rotlN`, `rotrN`, `notbN`, `fmaskN`, `splatN`, `kmaskAux`, `kmaskI`, `kmaskzAux`, `kmaskz`.

**Theorem names:** `maskN_lt`, `maskN_zero`, `uxN_lt`, `uxN_idem`, `uxN_zero_width`, `uxN_of_lt`, `uxN_add_mul`, `sxN_bounds`, `sxN_small`, `sxN_uxN`, `sxN_add_mul`, `ushrN_zero`, `ushrN_ge`, `ushrN_lt`, `ushlN_zero`, `ushlN_ge`, `ushlN_lt`, `ushrN_ushlN_roundtrip`, `satSN_lt`, `satSN_in_range`, `satSN_high`, `satSN_low`, `satSN_examples`, `satUN_lt`, `satUN_in_range`, `satUN_high`, `satUN_negative`, `satUN_examples`, `rotlN_lt`, `rotrN_lt`, `rotlN_zero_shift`, `rotrN_zero_shift`, `rotlN_add_width`, `rotrN_add_width`, `rotlN_examples`, `notbN_involutive`, `fmaskN_true`, `fmaskN_false`, `splatN_length`, `splatN_mem`, `kmaskAux_length`, `kmaskI_length`, `kmaskI_zero`, `kmaskzAux_zero`, `kmaskz_zero`, `kmaskz_one_head`.

**Key laws:** Masks and `uxN` stay below `2^w`, with idempotence, zero-width and identity laws; `sxN` lies in the signed range, matches unsigned for small values, and is invariant under multiples of `2^w`; unsigned shifts have zero/out-of-range bounds and `ushrN (ushlN v s w) s w = uxN v w`; `satSN`/`satUN` satisfy range, saturation, negative and example laws; rotations stay bounded, respect zero shift and width periodicity; `notbN` is involutive; `fmaskN`, `splatN`, `kmaskAux`/`kmaskI`, `kmaskzAux`/`kmaskz` have length, membership, zero-mask and head laws.

**Unmodeled gaps:** Only the mask/shift/saturate/rotate/f-mask/splat/k-mask core is modeled. Unmodeled: `arch_uadd`/`usub`/`umul`/`umulhi`/`smulhi`/`ult`, element/vector arithmetic (`e_*`, `k_*`), float conversion/arithmetic/rounding (`f32`, `f_*`, `pmin`/`pmax`), and CPU detection.

### Section 2: `stdlib/ext/arch/archfeatures.x` (4 theorems)

**Modeled declarations:** `afCpu`, `afHas`, `afSupported`, `afAarch64`, `afArm`, `afLoongArch`, `afMips64`, `afMips`, `afPowerpc64`, `afPowerpc`, `afRiscv`, `afS390x`, `afX86`, `afAll`.

**Modeled functions/helpers:** runtime feature wrapper predicates `afCpu`, `afHas`, `afSupported`, `afAarch64`, `afArm`, `afLoongArch`, `afMips64`, `afMips`, `afPowerpc64`, `afPowerpc`, `afRiscv`, `afS390x`, `afX86`, and aggregate `afAll`.

**Theorem names:** `af_core_aliases`, `af_all_eq_replicate`, `af_all_wrapper_count`, `af_all_true_iff`.

**Key laws:** Architecture predicates alias the supplied detection predicates; `afAll` contains the full replicated wrapper list and is true iff every component predicate is true.

**Unmodeled gaps:** Actual runtime CPU feature discovery and feature-name tables are not modeled; detection is an abstract parameter `detect : Str -> Bool`.

### Section 3: `stdlib/ext/arch/mips.x` and `stdlib/ext/arch/mips64.x` (4 theorems)

**Modeled declarations:** `failMsg`, `mipsBreak`, `mips64Break`.

**Modeled functions/helpers:** break/trap panic contracts `mipsBreak`, `mips64Break` over `failMsg`.

**Theorem names:** `mipsBreak_always_error`, `mipsBreak_never_ok`, `mips64Break_always_error`, `mips64Break_never_ok`.

**Key laws:** Both break helpers always return an error and never return `ok`, matching the unconditional trap contract.

**Unmodeled gaps:** No other MIPS/MIPS64 instruction, register or memory helper is modeled.

### Section 4: `stdlib/ext/arch/amdgpu.x` (49 theorems)

**Modeled declarations:** `popcountAux`, `popcount32`, `mbcntLo`, `mbcntHi`, `ballotN`, `inverseBallotN`, `waveIdN`, `getWaveIdInWgN`, `sumWave`, `foldAndN`, `reduceAddN`, `reduceAndN`, `foldOrN`, `reduceOrN`, `foldXorN`, `reduceXorN`, `foldMaxN`, `reduceMaxN`, `foldMinN`, `reduceMinN`, `permSelectN`, `permN`, `swapPairN`, `readLaneU32N`, `writeLaneU32N`, `amdgpuWorkitemIdX`, `amdgpuWorkitemIdY`, `amdgpuWorkitemIdZ`, `amdgpuSBarrierSignalIsFirst`, `amdgpuSGetBarrierState`, `amdgpuSGetPc`, `amdgpuSGetMemRealtime`, `amdgpuSBarrier`.

**Modeled functions/helpers:** wave/ballot/permutation core and specification wrappers: `popcountAux`/`popcount32`, `mbcntLo`/`mbcntHi`, `ballotN`/`inverseBallotN`, `waveIdN`/`getWaveIdInWgN`, `sumWave`, reductions (`reduceAddN`/`reduceAndN`/`reduceOrN`/`reduceXorN`/`reduceMaxN`/`reduceMinN` and folds), `permSelectN`/`permN`, `swapPairN`, `readLaneU32N`/`writeLaneU32N`, and builtin wrappers `amdgpuWorkitemIdX/Y/Z`, barrier-state/program-counter/memory wrappers.

**Theorem names:** `popcountAux_le_pow`, `popcount32_le`, `popcountAux_two_pow_sub_one`, `mbcntLo_zero`, `mbcntHi_zero`, `mbcntLo_le`, `mbcntHi_le`, `mbcntLo_const_add`, `mbcntLo_all_ones`, `ballotN_false`, `ballotN_true_empty`, `ballotN_true_64`, `ballotN_true_small`, `ballotN_lt`, `inverseBallotN_ballot_true`, `inverseBallotN_ballot_true_outside`, `inverseBallotN_ballot_false`, `waveIdN_add`, `waveIdN_lt_of_lt`, `getWaveIdInWgN_lt`, `reduceAddN_empty`, `reduceAddN_single`, `reduceAddN_pair`, `reduceAndN_empty`, `reduceAndN_single`, `reduceAndN_pair`, `reduceOrN_empty`, `reduceOrN_single`, `reduceOrN_pair`, `reduceXorN_empty`, `reduceXorN_single`, `reduceXorN_pair`, `reduceXorN_self`, `reduceMaxN_empty`, `reduceMaxN_pair`, `reduceMinN_empty`, `reduceMinN_pair`, `permSelectN_lt`, `permN_lt`, `permN_lane0_sel0`, `permN_lane0_sel1`, `permN_lane0_sel2`, `permN_lane0_sel3`, `swapPairN_involutive`, `writeLaneU32N_zero`, `writeLaneU32N_nonzero`, `writeLaneU32N_lt`, `amdgpu_workitem_projection`, `amdgpu_barrier_specs`.

**Key laws:** Popcount/mbcnt bounds and constants; ballot/inverse-ballot exactness, complement and range; wave-id addition and range; reduction empty/single/pair/self identities; permutation range and lane-zero selectors; swap-pair involution; lane read/write bounds and zero/nonzero examples; workitem projection and barrier specification contracts.

**Unmodeled gaps:** Actual GPU/LLVM builtins, device memory/cache access, floating-point wave operations and hardware barrier execution are unmodeled; wrappers are pure specification contracts.

### Section 5: `stdlib/ext/arch/archmisc.x` (25 theorems)

**Modeled declarations:** `sWasm`, `sWasm32`, `sWasm64`, `sAmdgpu`, `sNvptx`, `sS390x`, `sPowerpc64`, `sPowerpc`, `sLittle`, `sBig`, `targetIsWasi`, `targetIsGpu`, `targetLaneBits`, `hostIsLittleN`, `hostIsBigN`, `MemModel`, `memNew`, `memSize`, `memGrow`.

**Modeled functions/helpers:** target predicates and host/memory helpers: `targetIsWasi`, `targetIsGpu`, `targetLaneBits`, `hostIsLittleN`, `hostIsBigN`, `MemModel`, `memNew`, `memSize`, `memGrow`.

**Theorem names:** `targetIsWasi_iff`, `targetIsGpu_iff`, `targetIsWasi_not_gpu`, `targetIsGpu_wasi_disjoint`, `targetIsWasi_examples`, `targetLaneBits_s390x`, `targetLaneBits_powerpc64`, `targetLaneBits_powerpc`, `targetLaneBits_wasm32`, `targetLaneBits_wasm`, `targetLaneBits_amdgpu`, `targetLaneBits_nvptx`, `targetLaneBits_range`, `hostIsLittleN_iff`, `hostIsBigN_iff`, `host_endian_exclusive`, `archmisc_always_available`, `memNew_negative`, `memNew_zero`, `memGrow_negative`, `memGrow_unlimited`, `memGrow_within`, `memGrow_exceeds`, `memGrow_zero`, `memSize_grow_within`.

**Key laws:** WASI/GPU predicates exact and disjoint; target lane-bit defaults and range; host endian predicates are exact complements; memory new/grow negative/zero/unlimited/within/exceeds contracts and size invariants (`memSize_grow_within`).

**Unmodeled gaps:** Actual target dispatch, host FFI, allocator behavior and remaining archmisc helpers are unmodeled; memory is an abstract grow model.

### Section 6: `stdlib/ext/arch/loongarch32.x` (11 theorems)

**Modeled declarations:** `la32Cpucfg`, `la32Csrrd`, `la32Csrwr`, `la32Csrxchg`, `la32Movfcsr2gr`, `la32Syscall`, `la32Rdtimel`, `la32Rdtimeh`, `la32Cacop`, `la32IocsrwrB`, `la32Movgr2fcsr`.

**Modeled functions/helpers:** ILP32 wrapper helpers `la32Cpucfg`, `la32Csrrd`, `la32Csrwr`, `la32Csrxchg`, `la32Movfcsr2gr`, `la32Syscall`, `la32Rdtimel`, `la32Rdtimeh`, `la32Cacop`, `la32IocsrwrB`, `la32Movgr2fcsr`.

**Theorem names:** `la32Cpucfg_lt`, `la32Csrrd_lt`, `la32Csrwr_lt`, `la32Csrwr_mod_val`, `la32Csrxchg_lt`, `la32Csrxchg_mod_both`, `la32Syscall_zero`, `la32_rdtime_projections`, `la32_cacop_argument_order`, `la32_iocsrwr_argument_order`, `la32_movgr2fcsr_argument_order`.

**Key laws:** `cpucfg`/`csrrd`/`csrwr`/`csrxchg` results stay in 32 bits (write values modulo-masked); syscall returns zero error contract; `rdtime` low/high projections; explicit argument-order laws for `cacop`, `iocsrwr`, `movgr2fcsr`.

**Unmodeled gaps:** Full LoongArch32 instruction semantics, traps, CSRs and memory are unmodeled; wrappers are modeled as masking/argument-order contracts.

### Section 7: `stdlib/ext/arch/nvptx.x` (10 theorems)

**Modeled declarations:** `nvptxTwo16`, `nvptxTwo32`, `nvptxF16x2Make`, `nvptxF16x2Lo`, `nvptxF16x2Hi`, `nvptxBlockDimX`, `nvptxBlockDimY`, `nvptxBlockDimZ`, `nvptxBlockIdxX`, `nvptxBlockIdxY`, `nvptxBlockIdxZ`, `nvptxThreadIdxX`, `nvptxThreadIdxY`, `nvptxThreadIdxZ`, `nvptxMalloc`, `nvptxTrap`, `nvptxAssertFail`.

**Modeled functions/helpers:** `nvptxF16x2Make`/`nvptxF16x2Lo`/`nvptxF16x2Hi`, block/thread dimension and index defaults, `nvptxMalloc`, `nvptxTrap`, `nvptxAssertFail`.

**Theorem names:** `nvptxF16x2Make_lo`, `nvptxF16x2Make_hi`, `nvptxF16x2Make_lt`, `nvptxF16x2Make_roundtrip`, `nvptx_block_dims_default`, `nvptx_block_indices_default`, `nvptxMalloc_length`, `nvptxMalloc_all_zero`, `nvptxTrap_fails`, `nvptxAssertFail_msg`.

**Key laws:** f16x2 packing/decomposition lo/hi and roundtrip with bounds; default block dims and indices; malloc length and all-zero content; trap fails and assert-fail message contract.

**Unmodeled gaps:** CUDA device builtins, real device allocation/memory spaces, vector/float operations and launch wrappers are unmodeled.

### Section 8: `stdlib/ext/arch/aarch64.x` (15 theorems)

**Modeled declarations:** `a64LdxUx`, `a64LdxSx`, `a64CrcBit`, `a64CrcBits`, `a64CrcLoop`, `a64CrcStep`, `a64Crc32b`, `a64Crc32h`, `a64Crc32w`, `a64Crc32d`, `a64Crc32cb`, `a64Crc32ch`, `a64Crc32cw`, `a64Crc32cd`, `a64ShlImmS`, `a64ShrImmS`.

**Modeled functions/helpers:** `a64LdxUx`/`a64LdxSx`, CRC engine `a64CrcBit`/`a64CrcBits`/`a64CrcLoop`/`a64CrcStep` and CRC32 variants (`a64Crc32b/h/w/d`, `a64Crc32cb/ch/cw/cd`), shift-immediate helpers `a64ShlImmS`/`a64ShrImmS`.

**Theorem names:** `a64LdxUx_lt`, `a64LdxSx_bounds`, `a64CrcBit_lt`, `a64CrcBits_lt`, `a64CrcLoop_lt`, `a64CrcStep_lt`, `a64CrcStep_small_width`, `a64Crc32b_eq`, `a64Crc32cb_eq`, `a64Crc32_polys_distinct`, `a64Crc32b_lt`, `a64ShlImmS_eq`, `a64ShrImmS_unsigned`, `a64ShrImmS_signed`, `a64ShrImmS_zero_unsigned`.

**Key laws:** ldx unsigned/signed bounds; CRC bit/bits/loop/step range and small-width; concrete CRC32/CRC32C bit-reflected values, polynomial distinction and CRC32b bound; shift-immediate signed/unsigned/zero-width laws.

**Unmodeled gaps:** NEON/SVE SIMD, AES/crypto, memory/register wrappers and general FP operations are unmodeled; CRC is bit-loop modeled for selected widths.

### Section 9: `stdlib/ext/arch/armv.x` (6 theorems)

**Modeled declarations:** `armvUx`, `armvSx`, `armvCrc32`.

**Modeled functions/helpers:** `armvUx`, `armvSx`, `armvCrc32`.

**Theorem names:** `armvUx_eq_arch`, `armvSx_eq_arch`, `armvUx_lt`, `armvCrc32_ieee`, `armvCrc32_castagnoli`, `armvCrc32_lt`.

**Key laws:** Unsigned/signed conversions alias `arch` and stay bounded; CRC32 IEEE/Castagnoli concrete values; CRC output is 32-bit bounded.

**Unmodeled gaps:** NEON/SIMD vector operations, memory helpers and ARM instruction wrappers are unmodeled.

### Section 10: `stdlib/ext/arch/hexagonv.x` (22 theorems)

**Modeled declarations:** `hxLo`, `hxHi`, `hxCombineR`, `hxCombineW`, `hxPackHl`, `hxShiftRed`, `hxLsr`, `hxRol`, `hxAslNoSat`, `hxAccVal`, `hxExtractBits`.

**Modeled functions/helpers:** lo/hi extraction/join, combine R/W, pack-hl, shift-reduce/logical-shift/rotate/arithmetic-shift helpers, accumulate-value and bit-extraction helpers (`hxLo`, `hxHi`, `hxCombineR`, `hxCombineW`, `hxPackHl`, `hxShiftRed`, `hxLsr`, `hxRol`, `hxAslNoSat`, `hxAccVal`, `hxExtractBits`).

**Theorem names:** `hxLo_lt`, `hxHi_lt`, `hx_lo_hi_join`, `hxCombineR_lt`, `hxCombineR_lo_hi`, `hxCombineW_lt`, `hxCombineW_lo`, `hxCombineW_hi`, `hxPackHl_lo`, `hxPackHl_hi`, `hxPackHl_lt`, `hxShiftRed_eq_mod`, `hxLsr_eq`, `hxLsr_wrap`, `hxAsl_wrap`, `hxRol_zero`, `hxAccVal_lt`, `hxAccVal_op0`, `hxAccVal_op2`, `hxAccVal_op4`, `hxExtractBits_lt_len`, `hxExtractBits_example`.

**Key laws:** lo/hi bounds and join; combine R/W bounds and lo/hi fields; pack-hl lo/hi and range; shift-reduce equals modulo; logical-shift/rotate wrap and arithmetic-shift wrap; rotate-zero; accumulate-value range and op 0/2/4; extract-bits bounds and example.

**Unmodeled gaps:** Most Hexagon HVX vector instructions, predicates, saturating/complex operations, memory and FP behavior are unmodeled.

### Section 11: `stdlib/ext/arch/riscv32.x` (12 theorems)

**Modeled declarations:** `rv32Mask`, `rv32Lane`, `rv32Put`, `rv32LanesCount`, `rvSatShiftGe`.

**Modeled functions/helpers:** `rv32Mask`, `rv32Lane`, fixed `rv32Put` (clears the shifted lane field with `field ^ -1` and masks the inserted lane), `rv32LanesCount`, fixed `rvSatShiftGe`.

**Theorem names:** `rv32Mask_lt`, `rv32Lane_lt`, `rv32Lane_zero`, `rv32Put_lt`, `rv32Put_lane0_example`, `rv32Put_lane1_example`, `rv32Put_lane_masked_example`, `rv32_lanes_count_examples`, `rv32_sat_shift_neg_min`, `rv32_sat_shift_pos_zero`, `rv32_sat_shift_unsigned_nonzero`, `rv32_sat_shift_unsigned_zero`.

**Key laws:** Mask/lane bounds and lane-zero; `rv32Put` results stay within 32 bits, lane 0/lane 1 examples preserve other lanes, and lane-width masking clips inserted values; lane-count examples; signed saturating shift-left negative overflow saturates to the two's-complement minimum `2^(w-1)`, with positive/unsigned boundary contracts.

**Unmodeled gaps:** Vector arithmetic, rounding/saturation combinations, FP, memory and CSR operations are unmodeled.

### Section 12: `stdlib/ext/arch/riscv64.x` (9 theorems)

**Modeled declarations:** `rv64XlenMask`, `rv64Mask`, `rv64Lane`, `rv64Put`, `rv64LanesCount`.

**Modeled functions/helpers:** fixed `rv64XlenMask` (`2^64 - 1` / `maskN 64`; source also exposes uppercase aliases `RISCV64_XLEN_MASK`), `rv64Mask`, `rv64Lane`, `rv64Put`, `rv64LanesCount`.

**Theorem names:** `rv64Mask_lt`, `rv64Lane_lt`, `rv64Lane_zero`, `rv64Put_bug_free_example`, `rv64Put_lane0_example`, `rv64_lanes_count_examples`, `rv64_xlen_mask_eq`, `rv64_xlen_mask_maskN`, `rv64_sat_shift_neg_min`.

**Key laws:** Mask/lane bounds and lane-zero; `riscv64_put` examples; lane-count examples; `rv64XlenMask = 2^64-1 = maskN 64`; signed saturating shift-left negative overflow returns the signed minimum bit pattern `2^(w-1)`.

**Unmodeled gaps:** Vector/FP/memory/CSR engine and remaining wrappers are unmodeled.

### Section 13: `stdlib/ext/arch/powerpc.x` and `stdlib/ext/arch/powerpc64.x` (21 theorems)

**Modeled declarations:** `ppcWidth`, `ppcCmpLane`, `ppcMaskCmp`, `ppcVecExtract`, `ppcPackLane`, `p64Width`, `p64CmpLane`, `p64MaskCmp`, `p64PackLane`, `p64VecExtract`.

**Modeled functions/helpers:** width selectors, compare-lane, mask-compare, vector-extract and pack-lane helpers for both `ppc*` and `p64*` (`ppcWidth`, `ppcCmpLane`, `ppcMaskCmp`, `ppcVecExtract`, `ppcPackLane`, `p64Width`, `p64CmpLane`, `p64MaskCmp`, `p64PackLane`, `p64VecExtract`).

**Theorem names:** `ppcWidth_examples`, `ppcWidth_le`, `ppcCmpLane_eq_symm`, `ppcCmpLane_ge_refl`, `ppcCmpLane_gt_irrefl`, `ppcCmpLane_lt_irrefl`, `ppcMaskCmp_length`, `ppcMaskCmp_mem`, `ppcMaskCmp_lt`, `ppcVecExtract_nil`, `ppcVecExtract_periodic`, `ppcVecExtract_example`, `ppcPackLane_mode0`, `ppcPackLane_mode1`, `ppcPackLane_mode2`, `ppcPackLane_lt`, `p64Width_examples`, `p64CmpLane_ge_refl`, `p64MaskCmp_length`, `p64PackLane_lt`, `p64VecExtract_periodic`.

**Key laws:** Width examples/bounds; compare-lane symmetry/reflexivity/irreflexivity; mask-compare length/membership/range; vector-extract nil/periodic/example; pack-lane modes 0/1/2 and bounds; powerpc64 width/cmp/mask/pack/extract laws.

**Unmodeled gaps:** VSX/AltiVec full vector/FP operations, byte-order memory semantics, saturation and rounding are unmodeled.

### Section 14: `stdlib/ext/arch/s390x.x` (18 theorems)

**Modeled declarations:** `s390FpClassMask`, `s390FpClassBits`, `s390GenMask`, `s390RangeMaskAux`, `s390RangeMask`, `s390GenMasks`, `s390TestMask`.

**Modeled functions/helpers:** FP-class mask/bits, generated masks and mask-list test helpers (`s390FpClassMask`, `s390FpClassBits`, `s390GenMask`, `s390RangeMaskAux`, `s390RangeMask`, `s390GenMasks`, `s390TestMask`).

**Theorem names:** `s390_fpclass_nan_mask`, `s390_fpclass_zero_mask`, `s390_fpclass_inf_mask`, `s390_fpclass_subnormal_mask`, `s390_fpclass_normal_mask`, `s390FpClassBits_mask`, `s390FpClassBits_zero`, `s390GenMask_length`, `s390GenMask_mem`, `s390GenMask_zero`, `s390GenMask_full`, `s390RangeMask_lt`, `s390GenMasks_length`, `s390GenMasks_mem_lt`, `s390TestMask_nil`, `s390TestMask_self_zero`, `s390TestMask_match`, `s390TestMask_bool`.

**Key laws:** FP-class masks and bits for NaN/zero/inf/subnormal/normal; generated mask length/membership/zero/full; range-mask bound; mask-list length/range; test-mask nil/self/match/bool behavior.

**Unmodeled gaps:** Actual s390x vector/FP/crypto instructions, flags and memory operations are unmodeled; model covers mask construction/classification only.

### Section 15: `stdlib/ext/arch/x86half.x` (39 theorems)

**Modeled declarations:** `x86F2hTiny`, `x86F2hOvfInf`, `x86F2hOvf`, `x86Bf16Ovf`, `x86RshiftRound`, `x86FpClassOne`, `x86Lane16`, `x86Unpack16`, `x86StrSval`, `x86StrPairEq`, `x86KeylockSumAux`, `x86KeylockChecksum`, `x86Byte`, `x86TileCfgMem`, `x86HwTileCfgValid`.

**Modeled functions/helpers:** half/bf16 conversion overflow/tiny helpers, rounding right-shift, FP class-one, lane16 pack/unpack, `str` signed-value parsing helpers, pair equality, keylock checksum, byte/tile-config memory validation (`x86F2hTiny`, `x86F2hOvf`, `x86Bf16Ovf`, `x86RshiftRound`, `x86FpClassOne`, `x86Lane16`, `x86Unpack16`, `x86StrSval`, `x86StrPairEq`, `x86KeylockSumAux`/`x86KeylockChecksum`, `x86Byte`, `x86TileCfgMem`, `x86HwTileCfgValid`).

**Theorem names:** `x86F2hTiny_neg_up`, `x86F2hTiny_pos_zero`, `x86F2hTiny_default`, `x86F2hTiny_lt`, `x86F2hOvf_examples`, `x86F2hOvf_lt`, `x86Bf16Ovf_examples`, `x86RshiftRound_zero`, `x86RshiftRound_trunc`, `x86RshiftRound_bound`, `x86RshiftRound_examples`, `x86FpClassOne_zero_imm`, `x86FpClassOne_qnan`, `x86FpClassOne_snan`, `x86FpClassOne_snan_not_qnan`, `x86FpClassOne_inf`, `x86FpClassOne_zero`, `x86FpClassOne_denorm`, `x86FpClassOne_negfinite`, `x86Lane16_lt`, `x86Lane16_packed_examples`, `x86Lane16_direct_example`, `x86Unpack16_length`, `x86Unpack16_examples`, `x86StrSval_unsigned`, `x86StrSval_signed`, `x86StrSval_imm_parity`, `x86StrPairEq_ok`, `x86StrPairEq_both_missing_mode2`, `x86StrPairEq_missing_mode3`, `x86KeylockChecksum_lt`, `x86KeylockChecksum_empty`, `x86HwTileCfgValid_empty`, `x86HwTileCfgValid_zero`, `x86HwTileCfgValid_palette2`, `x86HwTileCfgValid_reserved`, `x86HwTileCfgValid_valid_palette1`, `x86HwTileCfgValid_invalid_colsb`, `x86HwTileCfgValid_invalid_rv`.

**Key laws:** Half/bf16 overflow and tiny bounds/examples; rshift-round zero/truncation/bound/examples; fpclass one masks for zero/qNaN/sNaN/inf/denorm/negative finite and qNaN/sNaN distinction; lane16 pack/direct/unpack length/examples; `str` signed-value parity and parsing modes; pair-equal both-missing examples; keylock checksum bound/empty; tile-config validation empty/zero/palette/reserved/invalid colsb/rv contracts.

**Unmodeled gaps:** Most x86 SIMD/AVX/AMX intrinsics, exact hardware IEEE NaN payload/rounding behavior, float arithmetic and memory access are unmodeled.

### `stdlib/ext/arch/loongv.x` - explicit rationale (0 theorems)

`loongv.x` (7,224 lines) is the LoongArch LSX/LASX vector capability layer: opcode constant tables, integer/float lane engines, vector arithmetic/FP/memory/permute wrappers, and scalar helpers that alias `arch` (`loongv_sx`, `loongv_ux`, `loongv_ult`) or reimplement small bit-count/saturation operations over `arch`/`bits`/`math`. No dedicated Lean section is added. The shared scalar bit-pattern, truncation and saturation laws are already covered by Section 1 (the `arch.x` model), while the per-instruction vector engine is intentionally out of scope for this pure-helper formalization (dominant content is lane-list integer/float arithmetic, memory effects and target encodings). This is the explicit ledger rationale for the assigned module; no theorem count is claimed for `loongv.x`.

### Section 16: `stdlib/ext/debug/progressx.x` (9 theorems)

**Modeled declarations:** `ProgressNode`, `progressxNode`, `progressxStart`, `progressxEnd`, `progressxStartFmt`, `progressxCompleteOne`, `progressxSetName`, `progressxSetCompleted`, `progressxSetEstimated`, `progressxIncreaseEstimated`.

**Modeled functions/helpers:** `ProgressNode`, `progressxNode`, `progressxStart`, `progressxEnd`, `progressxStartFmt`, transitions `progressxCompleteOne`, setters and `progressxIncreaseEstimated`.

**Theorem names:** `progressxNode_fields`, `progressxStart_fields`, `progressxEnd_fields`, `progressxCompleteOne_increments`, `progressxIncrease_add`, `progressxSetName_readback`, `progressxSetCompleted_readback`, `progressxSetEstimated_readback`, `progressxStartFmt_eq`.

**Key laws:** Record field projections; `CompleteOne` increments; `IncreaseEstimated` adds; setters read back name/completed/estimated; start formatting equality.

**Unmodeled gaps:** Concurrent progress rendering, terminal output, timers and cancel/IO side effects are unmodeled.

### Section 17: `stdlib/ext/debug/profile.x` (6 theorems)

**Modeled declarations:** `profileDecode`, `profileCpuDelta`, `profileSampleSkip`.

**Modeled functions/helpers:** `profileDecode`, `profileCpuDelta`, `profileSampleSkip`.

**Theorem names:** `profileDecode_ok`, `profileDecode_error`, `profileCpuDelta_self`, `profileCpuDelta_zero`, `profileSampleSkip_pos`, `profileSampleSkip_strict`.

**Key laws:** `profileDecode` success/error bounds; `profileCpuDelta` self/zero; `profileSampleSkip` positivity and strict-skip behavior.

**Unmodeled gaps:** Full profile parsing/aggregation, stack/sample processing, symbolization and file IO are unmodeled.

### Section 18: `stdlib/ext/debug/testx.x` (13 theorems)

**Modeled declarations:** `startsWithStr`, `endsWithStr`, `testxExpectStart`, `testxExpectEnd`, `testxExpectErrorKind`.

**Modeled functions/helpers:** `startsWithStr`, `endsWithStr`, `testxExpectStart`, `testxExpectEnd`, `testxExpectErrorKind`.

**Theorem names:** `startsWithStr_empty`, `startsWithStr_self`, `startsWithStr_append`, `endsWithStr_empty`, `endsWithStr_self`, `endsWithStr_append`, `testxExpectStart_ok`, `testxExpectStart_fail`, `testxExpectEnd_ok`, `testxExpectEnd_fail`, `testxExpectErrorKind_ok`, `testxExpectErrorKind_ok_fail`, `testxExpectErrorKind_ok_result`.

**Key laws:** Prefix/suffix behavior on empty/self/append; expectation start/end success and failure; error-kind expectation success/failure/result contracts.

**Unmodeled gaps:** Test runner lifecycle, panic capture, reporting and test harness integration are unmodeled.

### Section 19: `stdlib/ext/debug/rdebug.x` (15 theorems)

**Modeled declarations:** `RBuildInfoModule`, `RDebugModule`, `rdebugEmptyModule`, `rdebugConvertModule`, `rdebugModuleReplace`, `rdebugGoVersionFallback`, `rdebugInsert`, `rdebugSort`, `RDebugConfig`, `rdebugDefaultConfig`, `rdebugConfigSetStack`, `rdebugConfigSetThreads`.

**Modeled functions/helpers:** debug module/build-info records and helpers: `RBuildInfoModule`, `RDebugModule`, `rdebugEmptyModule`, `rdebugConvertModule`, `rdebugModuleReplace`, `rdebugGoVersionFallback`, `rdebugInsert`, `rdebugSort`, `RDebugConfig`, `rdebugDefaultConfig`, `rdebugConfigSetStack`, `rdebugConfigSetThreads`.

**Theorem names:** `rdebugEmptyModule_fields`, `rdebugConvertModule_hasReplace_iff`, `rdebugModuleReplace_none`, `rdebugModuleReplace_some`, `rdebugModuleReplace_clears`, `rdebugGoVersionFallback_go`, `rdebugGoVersionFallback_non_go`, `rdebugGoVersionFallback_short_go`, `rdebugInsert_length`, `rdebugSort_length`, `rdebugSort_empty`, `rdebugSort_example`, `rdebugDefaultConfig_fields`, `rdebugConfigSetStack_value`, `rdebugConfigSetThreads_value`.

**Key laws:** Empty module fields; conversion/replace presence iff and replace none/some/clears; Go-version fallback for go/non-go/short-go; insertion/sort length, empty and example; default config fields and setter readbacks.

**Unmodeled gaps:** ELF/Mach-O/PE section parsing, DWARF debug-line decoding, symbol/line lookup and runtime debugger IO are unmodeled.

### Section 20: `stdlib/ext/debug/rmetrics.x` (11 theorems)

**Modeled declarations:** `RMetricsHist`, `RMetricsValue`, `rmetricsBadValue`, `rmetricsUintValue`, `rmetricsFloatValue`, `rmetricsHistogramValue`, `rmetricsGetUint`, `rmetricsGetHist`, `sGcCycles`, `sGcPauses`, `sGomax`, `sMemHeapObjects`, `sBogusName`, `rmetricsReadValue`.

**Modeled functions/helpers:** `RMetricsHist`, `RMetricsValue`, constructors/getters (`rmetricsBadValue`, `rmetricsUintValue`, `rmetricsFloatValue`, `rmetricsHistogramValue`, `rmetricsGetUint`, `rmetricsGetHist`) and `rmetricsReadValue` dispatch over named metric constants.

**Theorem names:** `rmetrics_constructors`, `rmetricsGetUint_uint`, `rmetricsGetUint_bad`, `rmetricsGetHist_hist`, `rmetricsGetHist_nonhist`, `rmetricsGetHist_missing`, `rmetricsReadValue_gc_cycles`, `rmetricsReadValue_pauses`, `rmetricsReadValue_gomax`, `rmetricsReadValue_mem_heap`, `rmetricsReadValue_unknown`.

**Key laws:** Constructors and typed getters (`uint`/`hist`) including bad/non-hist/missing cases; `read_value` dispatch for gc cycles, pauses, gomax, heap objects and unknown names.

**Unmodeled gaps:** Live runtime metric collection, histogram bucket computation, formatting/JSON export and remaining metric names are unmodeled.

### Section 21: `stdlib/ext/debug/rpprof.x` (25 theorems)

**Modeled declarations:** `PProfLabel`, `rpprofLabelsSingle`, `rpprofMergePreSort`, `rpprofLabelsEncode`, `rpprofParseLenAux`, `rpprofParseLen`, `rpprofParseLabel`, `rpprofLabelsDecodeAux`, `rpprofLabelsDecodeOpt`, `rpprofLabelsDecode`, `PProfValue`, `rpprofValuePrefix`, `pprofVarintAux`, `pprofVarint`, `sProfAllocs`, `sProfBlock`, `sProfGoroutine`, `sProfHeap`, `sProfMutex`, `sProfThreadcreate`, `rpprofBuiltins`.

**Modeled functions/helpers:** label set operations, strict label decoder (`rpprofParseLenAux`/`rpprofParseLen`/`rpprofParseLabel`/`rpprofLabelsDecodeAux`/`rpprofLabelsDecodeOpt`/`rpprofLabelsDecode`), `rpprofLabelsEncode`, value formatting `rpprofValuePrefix`, `pprofVarintAux`/`pprofVarint`, builtin profile name constants and `rpprofBuiltins`.

**Theorem names:** `rpprofLabelsSingle_length`, `rpprofLabelsSingle_head`, `rpprofMergePreSort_mem_right`, `rpprofMergePreSort_override_concrete`, `rpprofMergePreSort_disjoint_concrete`, `rpprofLabelsEncode_empty`, `rpprofLabelsEncode_single_empty`, `rpprofLabelsEncode_starts_count`, `rpprofParseLen_examples`, `rpprofLabelsDecode_empty`, `rpprofLabelsDecode_valid`, `rpprofLabelsDecode_rejects_nondigit_lengths`, `rpprofLabelsDecode_rejects_bad_bounds`, `rpprofValuePrefix_str`, `rpprofValuePrefix_int`, `rpprofValuePrefix_bool`, `rpprofValuePrefix_float`, `rpprofValuePrefix_other`, `pprofVarintAux_lt`, `pprofVarint_lt`, `pprofVarint_nonempty`, `pprofVarint_examples`, `rpprofBuiltins_length`, `rpprofBuiltins_heap_mem`, `rpprofBuiltins_allocs_mem`.

**Key laws:** Label single/merge precedence, concrete override and disjoint cases, encode empty/single and count prefix; strict length parser and decoder reject non-digit/empty/oversized/missing-colon lengths while decoding valid labels; value prefixes for str/int/bool/float/other; varint range/nonempty/examples; builtin profile list length and heap/allocs memory.

**Unmodeled gaps:** Full protobuf profile encode/decode, context labels, stack/sample profile construction, symbolization and HTTP serving are unmodeled; the decoder model covers strict length validation and selected examples rather than every malformed-recovery path.

### Section 22: `stdlib/ext/debug/rtrace.x` (26 theorems)

**Modeled declarations:** `RTraceEvent`, `RTraceRecorder`, `rtraceEventBytes`, `rtraceTotalBytes`, `rtraceTrimBytesAux`, `rtraceTrimAgeAux`, `rtraceDefaultMaxBytes`, `rtraceDefaultMinAge`, `rtraceRecorderStart`, `rtraceRecorderStop`, `rtraceWriteCheck`, `rtraceEscape`, `rtraceFormatGo`, `rtraceFormat`, `rtraceNextId`.

**Modeled functions/helpers:** event byte accounting, trim-by-bytes/age, recorder defaults/start/stop, write check, escape/format helpers, next-id: `RTraceEvent`, `RTraceRecorder`, `rtraceEventBytes`, `rtraceTotalBytes`, `rtraceTrimBytesAux`, `rtraceTrimAgeAux`, `rtraceDefaultMaxBytes`, `rtraceDefaultMinAge`, `rtraceRecorderStart`, `rtraceRecorderStop`, `rtraceWriteCheck`, `rtraceEscape`, `rtraceFormatGo`, `rtraceFormat`, `rtraceNextId`.

**Theorem names:** `rtraceEventBytes_ge64`, `rtraceTrimBytesAux_length_le`, `rtraceTrimBytesAux_bound`, `rtraceTrimAgeAux_length_le`, `rtraceDefaultMaxBytes_zero`, `rtraceDefaultMaxBytes_pos`, `rtraceDefaultMinAge_zero`, `rtraceDefaultMinAge_pos`, `rtraceRecorderStart_enabled_error`, `rtraceRecorderStart_disabled_ok`, `rtraceRecorderStop_enabled`, `rtraceRecorderStop_disabled_noop`, `rtraceWriteCheck_disabled`, `rtraceWriteCheck_enabled`, `rtraceEscape_append`, `rtraceEscape_newline`, `rtraceEscape_carriage`, `rtraceEscape_tab`, `rtraceEscape_backslash`, `rtraceFormat_empty`, `rtraceFormat_percent`, `rtraceFormat_value`, `rtraceFormat_missing_arg`, `rtraceFormat_unknown_spec`, `rtraceFormat_trailing_percent`, `rtraceNextId_returns`.

**Key laws:** Event bytes minimum; trim-by-bytes/age length and bound; default max-bytes/min-age zero/positive; recorder start enabled error/disabled ok; stop enabled/disabled; write-check disabled/enabled; escape/format append, newline/CR/tab/backslash escapes, percent/format empty/value/missing/unknown/trailing examples; next-id return.

**Unmodeled gaps:** Binary trace record construction, ring-buffer/capacity management, Go-runtime trace emission, writer IO and full sprintf formatting are unmodeled.

### Section 23: `stdlib/ext/debug/zigdebug.x` (27 theorems)

**Modeled declarations:** `zdAppendU8`, `zdAppendU16`, `zdAppendU32`, `zdUleb`, `zdSlebAux`, `zdSleb`, `zdWriteLiteral`, `zdWriteReg`, `zdWriteBreg`, `zdAddrBytes`, `zdWriteAddr`, `zdWriteCall`, `zdWriteCallRef`, `zdStripAuth`, `zdPdbByte`, `zdPdbI32`, `zdPanicPrefix`, `zdPanic`, `zdAssertAligned`.

**Modeled functions/helpers:** event byte appenders and debug format encoders: `zdAppendU8`/`zdAppendU16`/`zdAppendU32`, `zdUleb`, `zdSlebAux`/`zdSleb`, `zdWriteLiteral`, `zdWriteReg`, `zdWriteBreg`, `zdAddrBytes`, `zdWriteAddr`, `zdWriteCall`, `zdWriteCallRef`, `zdStripAuth`, `zdPdbByte`, `zdPdbI32`, `zdPanicPrefix`, `zdPanic`, `zdAssertAligned`.

**Theorem names:** `zdAppendU8_length`, `zdAppendU16_length`, `zdAppendU32_length`, `zdAppendU16_example`, `zdAppendU32_example`, `zdUleb_lt`, `zdUleb_examples`, `zdUleb_nonempty`, `zdSleb_examples`, `zdWriteLiteral_small`, `zdWriteLiteral_large`, `zdWriteReg_small`, `zdWriteReg_large`, `zdWriteBreg_small`, `zdAddrBytes_length`, `zdWriteAddr_length`, `zdWriteAddr_head`, `zdWriteCall_length`, `zdWriteCallRef_length`, `zdStripAuth_eq_mod`, `zdStripAuth_lt`, `zdPdbI32_examples`, `zdPanic_error`, `zdPanic_not_ok`, `zdAssertAligned_zero_false`, `zdAssertAligned_true`, `zdAssertReadable_true`.

**Key laws:** Append U8/U16/U32 lengths and examples; ULEB bounds/examples/nonempty; SLEB examples; literal/register/BREG small/large encodings; address bytes/write length/head; call/call-ref lengths; auth strip modulo/range; PDB i32 examples; panic error/not-ok; aligned/readable assert constants.

**Unmodeled gaps:** Panic/debug runtime, memory write effects, DWARF/ELF/PDB parsing and actual debugger state are unmodeled; encoders are pure byte-list functions.

### Section 24: `stdlib/ext/debug/zigdebug2.x` (46 theorems)

**Modeled declarations:** `zd2FnvStep`, `zd2Fnv1a`, `ZD2LineEntry`, `zd2LineInvalid`, `zd2LineIsInvalid`, `zd2NextAfter`, `zd2FindSource`, `zd2DieGetAttr`, `ZD2Stack`, `zd2ReadOperand`, `zd2UpdateLast`, `zd2AddTopTwo`, `zd2Step`, `zd2StackAsIntegral`, `zd2CacheFind`, `zd2CachePopulate`, `ZD2UnwinderState`, `zd2SelfUnwinderNext`, `sX8664`, `sAarch64`, `sSp`, `sIp`, `sFp`, `zd2DwarfRegNum`, `zd2RangeContains`, `zd2EhParse`, `ZD2CpuContext`, `zd2CpuGetPc`, `zd2CpuGetFp`.

**Modeled functions/helpers:** FNV-1a, line-source lookup, DIE attribute selection, stack operations, cache entries, pure state-transition self-unwinder (`ZD2UnwinderState`, `zd2SelfUnwinderNext`), DWARF register map, range containment, EH parsing, CPU context PC/FP/register bytes with fixed threshold order (`zd2FnvStep`/`zd2Fnv1a`, `ZD2LineEntry`, `zd2LineInvalid`, `zd2LineIsInvalid`, `zd2NextAfter`, `zd2FindSource`, `zd2DieGetAttr`, `ZD2Stack` and stack ops, `zd2CacheFind`/`zd2CachePopulate`, `zd2SelfUnwinderNext`, `zd2DwarfRegNum`, `zd2RangeContains`, `zd2EhParse`, `ZD2CpuContext`, `zd2CpuGetPc`, `zd2CpuGetFp`, `zd2CpuDwarfRegisterBytes`).

**Theorem names:** `zd2FnvFold_lt`, `zd2Fnv1a_lt`, `zd2Fnv1a_nil`, `zd2Fnv1a_cons`, `zd2LineIsInvalid_invalid`, `zd2LineIsInvalid_valid`, `zd2FindSource_empty`, `zd2FindSource_single`, `zd2FindSource_single_future`, `zd2DieGetAttr_empty`, `zd2DieGetAttr_first`, `zd2DieGetAttr_skip`, `zd2ReadOperand_empty`, `zd2ReadOperand_in_range`, `zd2Step_push`, `zd2Step_17_empty`, `zd2Step_13_short`, `zd2Step_unknown`, `zd2StackAsIntegral_empty`, `zd2StackAsIntegral_last`, `zd2CacheFind_empty`, `zd2CacheFind_head`, `zd2CachePopulate_length`, `zd2CachePopulate_find`, `zd2SelfUnwinderNext_empty`, `zd2SelfUnwinderNext_cons`, `zd2DwarfRegNum_x86_64_fp`, `zd2DwarfRegNum_x86_64_sp`, `zd2DwarfRegNum_x86_64_ip`, `zd2DwarfRegNum_aarch64_fp`, `zd2DwarfRegNum_aarch64_sp`, `zd2DwarfRegNum_aarch64_ip`, `zd2DwarfRegNum_unknown`, `zd2RangeContains_true`, `zd2RangeContains_end_false`, `zd2AnnotationRangeContains_true`, `zd2EhParse_truncated`, `zd2EhParse_empty`, `zd2EhParse_version_zero`, `zd2EhParse_valid`, `zd2CpuGetPc_long`, `zd2CpuGetPc_mid`, `zd2CpuGetFp_long`, `zd2CpuGetFp_mid`, `zd2CpuGetFp_short`, `zd2CpuDwarfRegisterBytes`.

**Key laws:** FNV-1a folding/bounds/nil/cons; line validity and source lookup; DIE lookup empty/first/skip; stack operand/read/step/push/17/13/unknown; stack-as-integral; cache find/populate; self-unwinder empty returns `none` unchanged and nonempty returns head while advancing frames; DWARF register map x86_64/aarch64; range contains end/annotation; EH parse truncated/empty/version/valid; CPU context FP picks register 29 for long contexts, register 6 for mid contexts, and 0 for tiny contexts; register bytes.

**Unmodeled gaps:** Full DWARF CFI/unwind VM, complete exception-header decoding, PDB/ELF loading, OS signal context extraction and debugger IO are unmodeled.

### Section 25: `stdlib/ext/http/cgi.x` (6 theorems)

**Modeled declarations:** `findCharAux`, `findChar`, `lastCharAux`, `lastChar`, `cgiUpperUnderscore`, `cgiEnvAdd`, `cgiTrailingPort`, `cgiHostWithoutPort`, `cgiHost1`, `cgiHost2`, `cgiHost3`, `cgiHost4`.

**Modeled functions/helpers:** header-to-env canonicalization and host/port helpers: `findCharAux`/`findChar`, `lastCharAux`/`lastChar`, `cgiUpperUnderscore`, `cgiEnvAdd`, `cgiTrailingPort`, `cgiHostWithoutPort`, concrete host constants.

**Theorem names:** `cgiUpperUnderscore_length`, `cgiUpperUnderscore_hello`, `cgiUpperUnderscore_equals`, `cgiEnvAdd_length`, `cgiTrailingPort_examples`, `cgiHostWithoutPort_examples`.

**Key laws:** Upper-underscore length/example/equal; env-add length; trailing-port and host-without-port concrete examples including bracket/port cases.

**Unmodeled gaps:** Full CGI request/environment parsing, header/body reading, response writing and server lifecycle are unmodeled.

### Section 26: `stdlib/ext/http/fcgi.x` (13 theorems)

**Modeled declarations:** `FCgiHeader`, `fcgiEncodeHeader`, `fcgiDecodeHeader`, `fcgiEncodeSize`, `fcgiDecodeSize`, `fcgiPadLen`, `fcgiExcludedKey`.

**Modeled functions/helpers:** FastCGI header/size framing and header filtering: `FCgiHeader`, `fcgiEncodeHeader`, `fcgiDecodeHeader`, `fcgiEncodeSize`, `fcgiDecodeSize`, `fcgiPadLen`, `fcgiExcludedKey`.

**Theorem names:** `fcgiDecodeHeader_short`, `fcgiDecodeHeader_empty`, `fcgiDecodeHeader_roundtrip_concrete`, `fcgiEncodeSize_small`, `fcgiEncodeSize_small_length`, `fcgiEncodeSize_large_length`, `fcgiEncodeSize_examples`, `fcgiDecodeSize_examples`, `fcgiPadLen_lt`, `fcgiPadLen_add_multiple`, `fcgiExcludedKey_http`, `fcgiExcludedKey_path_info`, `fcgiExcludedKey_allowed`.

**Key laws:** Header decode short/empty and concrete encode/decode roundtrip; size encoding small/large lengths and exact examples; padding length `<8` and multiple-of-8 addition; excluded headers `HTTP_*`/`PATH_INFO` and allowed-header cases.

**Unmodeled gaps:** Full FastCGI record framing, request acceptance, streams/IO, multiplexing and server loop are unmodeled.

### Section 27: `stdlib/ext/http/httppprof.x` (7 theorems)

**Modeled declarations:** `httppprofHex`, `httppprofHtmlEscape`, `httppprofParseSeconds`, `httppprofProfileDescription`.

**Modeled functions/helpers:** `httppprofHex`, `httppprofHtmlEscape`, `httppprofParseSeconds`, `httppprofProfileDescription`.

**Theorem names:** `httppprofHex_examples`, `httppprofHtmlEscape_empty`, `httppprofHtmlEscape_examples`, `httppprofHtmlEscape_append`, `httppprofParseSeconds_examples`, `httppprofProfileDescription_heap`, `httppprofProfileDescription_unknown`.

**Key laws:** Hex examples; HTML escape empty/append/concrete examples; parse-seconds examples; profile descriptions for heap and unknown names.

**Unmodeled gaps:** HTTP pprof query parsing/serving, profile generation/symbolization, templates and net/http handlers are unmodeled.

### Section 28: `stdlib/ext/http/httptest.x` (8 theorems)

**Modeled declarations:** `HTRecorder`, `httptestNewRecorder`, `httptestRecorderHeader`, `httptestRecorderWriteHeader`, `httptestRecorderWrite`, `httptestRecorderWriteString`, `httptestRecorderFlush`.

**Modeled functions/helpers:** `HTRecorder`, `httptestNewRecorder`, `httptestRecorderHeader`, `httptestRecorderWriteHeader`, `httptestRecorderWrite`, `httptestRecorderWriteString`, `httptestRecorderFlush`.

**Theorem names:** `httptestNewRecorder_fields`, `httptestRecorderWriteHeader_sets`, `httptestRecorderWriteHeader_first_wins`, `httptestRecorderWrite_auto_header`, `httptestRecorderWrite_appends`, `httptestRecorderWriteString_auto_header`, `httptestRecorderFlush_sets`, `httptestRecorderHeader_increments`.

**Key laws:** New recorder fields; write-header sets status/header and first-wins; write auto header/appends; write-string auto header; flush flag; header increment/map behavior.

**Unmodeled gaps:** Full ResponseRecorder API (result snapshots, trailers, custom status, concurrent access), request helpers and actual HTTP handler/server are unmodeled.

### Section 29: `stdlib/ext/http/httptrace.x` (8 theorems)

**Modeled declarations:** `HttptraceModel`, `httptraceNewModel`, `httptraceComposeCallback`, `httptracePutId`.

**Modeled functions/helpers:** `HttptraceModel`, `httptraceNewModel`, `httptraceComposeCallback`, `httptracePutId`.

**Theorem names:** `httptraceComposeCallback_both`, `httptraceComposeCallback_new_only`, `httptraceComposeCallback_old_only`, `httptraceComposeCallback_none`, `httptraceNewModel_length`, `httptraceNewModel_callbacks_none`, `httptracePutId_returns`, `httptraceRegistry_default_next`.

**Key laws:** Callback composition both/new-only/old-only/none; new model length/callbacks-none; put-id returns generated id; registry default next id.

**Unmodeled gaps:** Context propagation, timestamped client/server events, DNS/connect/TLS hooks and runtime networking are unmodeled.

### Section 30: `stdlib/ext/http/httputil.x` (4 theorems)

**Modeled declarations:** `httputilHostOnly`, `httputilHost1`, `httputilHost2`, `httputilHost3`, `httputilHost4`, `httputilHttpPrefix`, `httputilHttpsPrefix`, `httputilAbsRequestUri`, `httputilHopHeader`, `httputilHexNibble`.

**Modeled functions/helpers:** `httputilHostOnly` (with concrete host constants), `httputilAbsRequestUri`, `httputilHopHeader`, `httputilHexNibble`.

**Theorem names:** `httputilHostOnly_examples`, `httputilAbsRequestUri_examples`, `httputilHopHeader_examples`, `httputilHexNibble_examples`.

**Key laws:** Host-only examples including bracketed IPv6 and host:port; absolute request URI HTTP/HTTPS examples; hop-by-hop header examples; hex nibble examples.

**Unmodeled gaps:** Most of httputil is unmodeled: chunked reader/writer, reverse proxy, dump request/response, header cloning/canonicalization, full URL rewriting, trailers and streaming IO. Only four helper slices are proved.

### Section 31: `stdlib/ext/http/jsonrpc.x` (8 theorems)

**Modeled declarations:** `JRClientCodec`, `jsonrpcNewClientCodec`, `jsonrpcClientSetPending`, `jsonrpcClientReadBody`, `jsonrpcReadHeaderResult`, `JRServerCodec`, `jsonrpcNewServerCodec`, `jsonrpcServerReadBody`.

**Modeled functions/helpers:** client/server codec records and helpers: `JRClientCodec`, `jsonrpcNewClientCodec`, `jsonrpcClientSetPending`, `jsonrpcClientReadBody`, `jsonrpcReadHeaderResult`, `JRServerCodec`, `jsonrpcNewServerCodec`, `jsonrpcServerReadBody`.

**Theorem names:** `jsonrpcClientNew_pending`, `jsonrpcClientReadBody_new`, `jsonrpcClientReadBody_set`, `jsonrpcReadHeaderResult_none`, `jsonrpcReadHeaderResult_error`, `jsonrpcReadHeaderResult_some`, `jsonrpcServerNew_defaults`, `jsonrpcServerReadBody_new`.

**Key laws:** Client codec initial pending/read-body/set behavior; header result none/error/some; server codec defaults and read-body new.

**Unmodeled gaps:** JSON value parse/serialize, complete JSON-RPC request/response dispatch, batch/concurrency, ID correlation and stream IO are unmodeled.

### Section 32: `stdlib/ext/http/nethttptest.x` (3 theorems)

**Modeled declarations:** `nethttptestSocketText`.

**Modeled functions/helpers:** `nethttptestSocketText` (IPv4/IPv6 host:port formatting helper).

**Theorem names:** `nethttptestSocketText_ipv4`, `nethttptestSocketText_ipv6`, `nethttptestSocketText_examples`.

**Key laws:** Socket text for IPv4 and IPv6 addresses plus concrete examples.

**Unmodeled gaps:** Network listener/server lifecycle, port allocation, HTTP client/server wiring and general address parsing are unmodeled.

### Section 33: `stdlib/ext/http/rpc.x` (7 theorems)

**Modeled declarations:** `rpcMessageEndAux`, `rpcMessageEnd`, `rpcIsWs`, `rpcTrimWsAux`, `rpcTrimLeadingWs`, `rpcDropPrefix`, `rpcDefaultRpcPath`, `rpcDefaultDebugPath`, `rpcShutdownText`.

**Modeled functions/helpers:** fixed JSON-RPC message framing (objects/arrays, root strings including escapes, and scalar values terminated by whitespace or buffer end) and whitespace helpers/defaults: `rpcMessageEndAux`/`rpcMessageEnd`, `rpcIsWs`, `rpcTrimWsAux`/`rpcTrimLeadingWs`, `rpcDropPrefix`, `rpcDefaultRpcPath`, `rpcDefaultDebugPath`, `rpcShutdownText`.

**Theorem names:** `rpcMessageEnd_examples`, `rpcTrimLeadingWs_examples`, `rpcDropPrefix_zero`, `rpcDropPrefix_left`, `rpcDropPrefix_all`, `rpcDropPrefix_empty`, `rpc_default_paths_nonempty`.

**Key laws:** Message-end framing examples cover objects/arrays, scalar numbers/literals at buffer end and before whitespace, root strings and escaped strings, unterminated/empty inputs, and nonzero start offsets; trim leading whitespace examples; `dropPrefix` zero/left/all/empty behavior; default RPC/debug paths nonempty.

**Unmodeled gaps:** Full JSON-RPC request parse/dispatch, stream reader/writer buffering, HTTP endpoint routing, header handling and error propagation are unmodeled.

### Section 34: `stdlib/ext/http/smtp.x` (14 theorems)

**Modeled declarations:** `smtpIsLocalhost`, `SmtpAuthKind`, `SmtpAuthModel`, `smtpPlainAuth`, `smtpCramMd5Auth`, `smtpPlainName`, `smtpCramName`, `smtpAuthStartModel`, `smtpAuthNextOutcome`, `smtpParseCode`, `smtpStuffAux`, `smtpEnding`, `smtpDataWriteModel`.

**Modeled functions/helpers:** localhost check, auth surface records, auth-start/next outcome contracts, strict three-ASCII-digit reply-code parsing, dot-stuffing/write model (`smtpIsLocalhost`, `SmtpAuthKind`, `SmtpAuthModel`, `smtpPlainAuth`, `smtpCramMd5Auth`, `smtpAuthStartModel`, `smtpAuthNextOutcome`, `smtpParseCode`, `smtpStuffAux`, `smtpEnding`, `smtpDataWriteModel`).

**Theorem names:** `smtpIsLocalhost_examples`, `smtpPlainAuth_fields`, `smtpCramMd5Auth_fields`, `smtpAuthStart_unencrypted`, `smtpAuthStart_wrong_host`, `smtpAuthStart_plain_ok`, `smtpAuthStart_other_error`, `smtpAuthNext_plain_challenge`, `smtpAuthNext_plain_done`, `smtpAuthNext_other_error`, `smtpParseCode_short`, `smtpParseCode_examples`, `smtpParseCode_rejects_non_digits`, `smtpDataWriteModel_examples`.

**Key laws:** Localhost examples; plain/CRAM auth record fields and name constants; auth-start unencrypted/wrong-host/plain-ok/other-error; auth-next plain challenge/done/other-error; parse-code short/examples, strict three-digit acceptance, and rejection of signed/whitespace/non-digit codes; data-write dot-stuffing and ending examples.

**Unmodeled gaps:** Network SMTP client/server IO, multi-line response reading, CRAM-MD5/HMAC computation, TLS, auth side effects and data streaming are unmodeled.

### Section 35: `stdlib/ext/system/binmax.x` (7 theorems)

**Modeled declarations:** `binmaxNativeIsBig`, `binmaxOrderString`, `binmaxSize`, `binmaxEncode`, `binmaxDecode`.

**Modeled functions/helpers:** `binmaxNativeIsBig`, `binmaxOrderString`, `binmaxSize`, `binmaxEncode`, `binmaxDecode`.

**Theorem names:** `binmaxNativeIsBig_false`, `binmaxOrderString_values`, `binmaxSize_eq`, `binmaxEncode_length`, `binmaxEncode_examples`, `binmaxDecode_short`, `binmaxDecode_examples`.

**Key laws:** Native byte-order predicate and order strings; size identity; encode length and little/big/zero examples; decode short-buffer error and little/big/zero examples.

**Unmodeled gaps:** Multi-field encode/decode/write/read APIs, streaming writer/reader, signed/large-width overflow and error handling beyond short-buffer are unmodeled.

### Section 36: `stdlib/ext/system/buildinfo.x` (9 theorems)

**Modeled declarations:** `biMagic`, `biMatchAux`, `biFindAux`, `buildinfoFindMagic`, `buildinfoFilterCRLF`, `buildinfoSplitTabs`, `biUlebAux`, `buildinfoUleb128`, `biUvarintSizeAux`, `buildinfoUvarintSize`, `BIReplaceState`, `biReplaceAtAux`, `biReplaceAt`, `biStepReplaceState`, `biInitialReplaceState`.

**Modeled functions/helpers:** `biMagic`, `biMatchAux`, `biFindAux`/`buildinfoFindMagic`, `buildinfoFilterCRLF`, `buildinfoSplitTabs`, `biUlebAux`/`buildinfoUleb128`, `biUvarintSizeAux`/`buildinfoUvarintSize`, and the fixed module-replacement state machine (`BIReplaceState`, `biReplaceAtAux`/`biReplaceAt`, `biStepReplaceState`, `biInitialReplaceState`).

**Theorem names:** `biMagic_length`, `buildinfoFindMagic_empty`, `buildinfoFindMagic_examples`, `buildinfoSplitTabs_ne_nil`, `buildinfoSplitTabs_examples`, `buildinfoUleb_examples`, `buildinfoUvarintSize_examples`, `buildinfo_mod_resets_replacement_target`, `buildinfo_pending_replace_consumed`.

**Key laws:** Build-info magic length; magic scan empty/examples; split-tabs nonempty/examples; ULEB and uvarint-size examples; `mod` resets the dependency target and enables a main-module replacement, `=>` consumes the pending replacement and targets main or the last dep accordingly, and a second `=>` reuses no pending target.

**Unmodeled gaps:** Full `parse_modinfo` string/field scanning (outside the replacement state core), `parse_blob`/version scanning and build settings are unmodeled; `buildinfoFilterCRLF` is defined but has no standalone theorem.

### Section 37: `stdlib/ext/system/goplugin.x` (7 theorems)

**Modeled declarations:** `GoPlugin`, `GoPluginSymbol`, `gopluginOpenError`, `gopluginOpen`, `gopluginLookup`, `gopluginClose`.

**Modeled functions/helpers:** `GoPlugin`, `GoPluginSymbol`, `gopluginOpenError`, `gopluginOpen`, `gopluginLookup`, `gopluginClose`.

**Theorem names:** `gopluginOpen_zero`, `gopluginOpen_nonzero`, `gopluginLookup_closed`, `gopluginLookup_found`, `gopluginLookup_missing`, `gopluginClose_zero`, `goplugin_symbol_address_eq`.

**Key laws:** Open returns the error message on zero handle and ok record on nonzero handle; lookup closed/found/missing; close zero contract; symbol address equality.

**Unmodeled gaps:** Actual dynamic library loading (`dlopen`/`dlsym`/`dlclose`), symbol ABI/version checks, plugin init and process memory are unmodeled.

### Section 38: `stdlib/ext/system/goruntime.x` (10 theorems)

**Modeled declarations:** `goruntimeHexVal`, `goruntimeParseHexAux`, `goruntimeParseHexStr`, `goruntimeParseDecStr`, `goruntimeIsHexDigit`, `goruntimeIsRawAddress`, `goruntimePbVarint`, `goruntimeInternFind`, `goruntimeIntern`, `goruntimeFindLocation`.

**Modeled functions/helpers:** parse hex/dec strings, raw-address predicate, pprof varint alias, intern table and location lookup: `goruntimeHexVal`, `goruntimeParseHexAux`/`goruntimeParseHexStr`, `goruntimeParseDecStr`, `goruntimeIsHexDigit`, `goruntimeIsRawAddress`, `goruntimePbVarint`, `goruntimeInternFind`, `goruntimeIntern`, `goruntimeFindLocation`.

**Theorem names:** `goruntimeParseHexStr_examples`, `goruntimeParseDecStr_examples`, `goruntimeIsRawAddress_examples`, `goruntimePbVarint_lt`, `goruntimePbVarint_examples`, `goruntimeIntern_existing`, `goruntimeIntern_absent`, `goruntimeIntern_empty`, `goruntimeFindLocation_found`, `goruntimeFindLocation_absent`.

**Key laws:** Hex/decimal parse examples; raw-address examples; pb varint range/examples; intern existing/absent/empty; find-location found/absent.

**Unmodeled gaps:** Runtime symbolization/stack walking, full pprof profile encoding, goroutine/scheduler/runtime hooks and OS thread/GC integration are unmodeled.

### Section 39: `stdlib/ext/system/gosyswin.x` (3 theorems)

**Modeled declarations:** `gosyswinUtf16Units`, `gosyswinEnvBlockUnits`, `gosyswinEnvBlockSize`.

**Modeled functions/helpers:** `gosyswinUtf16Units`, `gosyswinEnvBlockUnits`, `gosyswinEnvBlockSize`.

**Theorem names:** `gosyswinEnvBlockSize_empty`, `gosyswinEnvBlockSize_example`, `gosyswinEnvBlockSize_formula`.

**Key laws:** Environment block size empty/example/formula (UTF-16 unit sum plus terminator, doubled).

**Unmodeled gaps:** Actual Windows environment string/UTF-16 conversion and process/OS APIs are unmodeled.

### Section 40: `stdlib/ext/system/gosyswin2.x` (3 theorems)

**Modeled declarations:** `gosyswin2DnsCompareModel`.

**Modeled functions/helpers:** `gosyswin2DnsCompareModel` (only the DNS comparison decision slice).

**Theorem names:** `gosyswin2DnsCompare_no_api`, `gosyswin2DnsCompare_api_ok_true`, `gosyswin2DnsCompare_api_ok_false`.

**Key laws:** DNS compare model: no API, API ok true, API ok false.

**Unmodeled gaps:** Nearly all of gosyswin2 is unmodeled: SID/token/account, profile directory, registry, certificate/CryptoAPI, NetAPI, DNS and all Win32 FFI calls.

### Section 41: `stdlib/ext/system/gowinffi.x` (5 theorems)

**Modeled declarations:** `gowinffiErrorKindNotFound`, `gowinffiErrorKindPermission`, `gowinffiErrorKindExists`, `gowinffiErrorKindInvalidInput`, `gowinffiErrorKindIO`, `gowinffiErrorKindInterrupted`, `gowinffiErrorKindWouldBlock`, `gowinffiErrorKindUnsupported`, `gowinffiErrorKindOther`, `gowinffiErrorKindForCode`, `gowinffiTrimErrorText`, `gowinffiReadBytes`.

**Modeled functions/helpers:** error-kind mapping, error-text trimming and read-bytes contract: error-kind constants and `gowinffiErrorKindForCode`, `gowinffiTrimErrorText`, `gowinffiReadBytes`.

**Theorem names:** `gowinffiErrorKind_examples`, `gowinffiTrimErrorText_examples`, `gowinffiReadBytes_zero_ptr`, `gowinffiReadBytes_zero_len`, `gowinffiReadBytes_nonempty`.

**Key laws:** Error-kind mapping examples; error-text trimming examples; read-bytes zero-pointer and zero-length contracts; nonempty read length/content.

**Unmodeled gaps:** Actual Win32 FFI calls, cross-process memory reads/writes, handle lifetime, UTF-16/ANSI conversion and full OS error formatting are unmodeled.

### Section 42: `stdlib/ext/system/gowinnet.x` (11 theorems)

**Modeled declarations:** `gowinnetU16Be`, `GowinSockRes`, `gowinnetTakeUntilZero`, `gowinnetUnixName`, `gowinnetParseSockaddr`, `GowinNetStateModel`, `gowinnetDefaultState`, `gowinnetAddRef`, `gowinnetSubRef`.

**Modeled functions/helpers:** `gowinnetU16Be`, `GowinSockRes`, `gowinnetTakeUntilZero`, `gowinnetUnixName`, `gowinnetParseSockaddr`, `GowinNetStateModel`, `gowinnetDefaultState`, `gowinnetAddRef`, `gowinnetSubRef`.

**Theorem names:** `gowinnetU16Be_oob`, `gowinnetU16Be_examples`, `gowinnetU16Be_lt`, `gowinnetParseSockaddr_short`, `gowinnetParseSockaddr_inet4_short`, `gowinnetParseSockaddr_inet4_example`, `gowinnetParseSockaddr_family_unknown`, `gowinnetParseSockaddr_unix_abstract`, `gowinnetParseSockaddr_unix_path`, `gowinnetAddRef_increases`, `gowinnetSubRef_after_add`.

**Key laws:** U16BE out-of-bounds/examples/range; sockaddr short, inet4-short/example, unknown family, unix abstract/path; state ref add increases; sub-ref after add restores.

**Unmodeled gaps:** Actual Winsock calls, DNS/address resolution, socket lifecycle/close, full sockaddr variants (IPv6, etc.), timeouts/error mapping and network IO are unmodeled.

### Section 43: `stdlib/ext/system/rcover.x` (2 theorems)

**Modeled declarations:** `rcoverNoDataMessage`, `rcoverError`.

**Modeled functions/helpers:** `rcoverNoDataMessage`, `rcoverError`, plus coverage operation result contracts.

**Theorem names:** `rcover_ops_all_equal_error`, `rcover_no_data_non_ok`.

**Key laws:** All coverage operations report the same unsupported error; no coverage data non-ok contract.

**Unmodeled gaps:** Coverage counter storage/format/IO are not modeled (the X stub always returns the unsupported error); only error-result contracts are proved.

### Section 44: `stdlib/ext/system/runtime_ext.x` (16 theorems)

**Modeled declarations:** `runtimeExtVersion`, `runtimeExtCompiler`, `RProfileState`, `runtimeExtDefaultProfileState`, `runtimeExtProfileRateSet`, `RSchedState`, `runtimeExtDefaultSched`, `runtimeExtGomaxprocs`, `RCleanupState`, `runtimeExtDefaultCleanup`, `runtimeExtAddCleanup`, `RCleanupItem`, `runtimeExtCleanupStop`, `RTLSState`, `runtimeExtDefaultTLS`, `runtimeExtLockState`, `runtimeExtMemInUseBytes`.

**Modeled functions/helpers:** runtime shim models: version/compiler/num-cgo-call, profile state/rate setter, scheduler `RSchedState`/`runtimeExtGomaxprocs`, cleanup state/item add/stop, TLS lock state and memory-in-use accounting (`RProfileState`, `runtimeExtDefaultProfileState`, `runtimeExtProfileRateSet`, `RSchedState`, `runtimeExtDefaultSched`, `runtimeExtGomaxprocs`, `RCleanupState`, `runtimeExtDefaultCleanup`, `runtimeExtAddCleanup`, `RCleanupItem`, `runtimeExtCleanupStop`, `RTLSState`, `runtimeExtDefaultTLS`, `runtimeExtLockState`, `runtimeExtMemInUseBytes`).

**Theorem names:** `runtimeExtVersion_value`, `runtimeExtCompiler_value`, `runtimeExtNumCgoCall_zero`, `runtimeExtProfileRateSet_returns_prev`, `runtimeExtProfileRateSet_updates`, `runtimeExtDefaultProfileRate`, `runtimeExtGomaxprocs_set`, `runtimeExtGomaxprocs_keep`, `runtimeExtGomaxprocs_avail`, `runtimeExtAddCleanup_empty`, `runtimeExtAddCleanup_reset`, `runtimeExtCleanupStop_pending`, `runtimeExtCleanupStop_already`, `runtimeExtLockState_reentrant`, `runtimeExtLockState_new_thread`, `runtimeExtMemInUseBytes_add`.

**Key laws:** Version/compiler constants; num-cgo-call zero; profile rate setter returns previous/updates/default; gomaxprocs set/keep/available contracts; cleanup add empty/reset/stop pending/already; reentrant/new-thread lock state; mem-in-use add bounds.

**Unmodeled gaps:** Actual runtime profiling/tracing/GC/scheduler/TLS/lock side effects, cross-thread memory accounting and OS runtime calls are unmodeled.

### Section 45: `stdlib/ext/system/synctest.x` (3 theorems)

**Modeled declarations:** `synctestTest`.

**Modeled functions/helpers:** `synctestTest`.

**Theorem names:** `synctestTest_pass`, `synctestTest_fail`, `synctestTest_result`.

**Key laws:** Test result is the negation of body failure (`synctestTest body = true` iff body did not fail), with pass/fail examples.

**Unmodeled gaps:** Sleep/wait/thread-yield/time behavior and TestState/cleanup execution are unmodeled; only the final boolean mapping is specified.

### Section 46: wave-3 residual pure helpers (arch arithmetic, SMTP extension matching, binmax append, RPC JSON extraction) (36 theorems)

Extends the models for `stdlib/ext/arch/arch.x`, `stdlib/ext/http/smtp.x` and `rpc.x`, and `stdlib/ext/system/binmax.x` without changing the earlier section counts.

- Modeled definitions/types (12): `archUAddN`, `archUSubN`, `archUMulN`, `archUMulhiN`, `smtpClientExtensionMatch`, `smtpClientExtensionModel`, `binmaxAppend`, `RpcJsonValue`, `rpcJsonMessageName`, `rpcJsonErrorName`, `rpcJsonFindField`, `rpcJsonStringOrEmptyModel`.
- Theorem names (36): `archUAddN_lt`, `archUSubN_lt`, `archUMulN_lt`, `archUMulhiN_lt`, `archUAddN_comm`, `archUAddN_assoc`, `archUAddN_zero_right`, `archUSubN_self`, `archUMulN_comm`, `archUMulN_zero_left`, `arch_arith_examples`, `lowerCharC_lower`, `lowerStrC_append`, `lowerStrC_idempotent`, `smtpClientExtensionMatch_exact`, `smtpClientExtensionMatch_prefix_space`, `smtpClientExtensionMatch_false`, `smtpClientExtension_empty`, `smtpClientExtension_head_true`, `smtpClientExtension_none`, `smtpClientExtension_examples`, `binmaxAppend_length`, `binmaxAppend_prefix`, `binmaxAppend_drop`, `binmaxAppend_empty`, `binmaxEncode_mem_lt`, `binmaxAppend_mem_lt`, `binmaxDecode_little_width1`, `binmaxAppend_roundtrip_width1`, `rpcJsonFindField_skip`, `rpcJsonStringOrEmpty_str`, `rpcJsonStringOrEmpty_null`, `rpcJsonStringOrEmpty_other`, `rpcJsonStringOrEmpty_message`, `rpcJsonStringOrEmpty_error`, `rpcJsonStringOrEmpty_obj_empty`.
- Key laws: `archUAddN`/`archUSubN`/`archUMulN` are low-bit modular arithmetic (`< 2^w`), addition is commutative/associative with modular zero/identity laws, subtraction of self is 0, multiplication is commutative with zero-left, and `archUMulhiN` is bounded; concrete 8/32-bit examples. `lowerCharC` is idempotent, `lowerStrC` distributes over append and is idempotent; SMTP extension matching is case-insensitive exact or space/`=`-delimited prefix match (with none/false laws and examples). `binmaxAppend` preserves the destination prefix, has length `out.length + width`, appends `binmaxEncode`, emits bytes `< 256`, and decodes width-1 roundtrip at the offset. RPC `rpcJsonFindField` skips non-`message`/non-`error` fields; `rpcJsonStringOrEmptyModel` returns string text/null empty/other rendered, extracts direct `message` and `error` string fields, and renders empty objects.
- Gaps / simplifications: arch models use unbounded `Nat` low-bit patterns and do not model X signed 64-bit overflow or actual runtime `bits.mul*` implementation; `archUMulhiN` covers the standard width formula abstractly. SMTP folding is ASCII-only via `lowerCharC`/`lowerStrC` and line storage/network effects are abstracted. Binmax width is `Nat` (negative widths/overflow out of scope); only width-1 decode roundtrip is proved. RPC JSON uses an explicit `RpcJsonValue` tree with fuel and an abstract `render` callback for `json.stringify`, so full JSON parser/serializer and unbounded nesting are not modeled.

## Source fixes applied in follow-up

The previously reported defects were fixed in source (not just recorded as models), and `test/stdlib/ext_mop_regression_test.x` covers them:

- **`stdlib/ext/arch/riscv64.x:18`** - `XLEN_MASK` is now `0xffffffffffffffff` (`2^64-1`; additionally exposed via `RISCV64_XLEN_MASK`), mirrored by `rv64_xlen_mask_eq` / `rv64_xlen_mask_maskN`.
- **`stdlib/ext/arch/riscv32.x:34`** - `riscv32_put` now clears the target lane using a shifted field mask and masks the inserted lane; mirrored by `rv32Put_lt`, `rv32Put_lane0_example`, `rv32Put_lane1_example`, `rv32Put_lane_masked_example`.
- **`stdlib/ext/arch/riscv32.x:172` and `stdlib/ext/arch/riscv64.x:172`** - signed saturating left shift with negative `x` and shift `>= w` now returns the signed minimum bit pattern `arch.ux(1 << (w - 1), w)`; mirrored by `rv32_sat_shift_neg_min` and `rv64_sat_shift_neg_min`.
- **`stdlib/ext/debug/zigdebug2.x:834-837`** - `zigdebug2_cpu_context_get_fp` now checks `> 29` before `> 6`; mirrored by `zd2CpuGetFp_long`, `zd2CpuGetFp_mid`, `zd2CpuGetFp_short`.
- **`stdlib/ext/debug/zigdebug2.x:306-314`** - `zigdebug2_self_unwinder_next` now takes a mutable state, returns the head frame, and stores the remaining frames back into `state.frames`; mirrored by the pure state-transition model `ZD2UnwinderState` and `zd2SelfUnwinderNext_empty`/`zd2SelfUnwinderNext_cons`.
- **`stdlib/ext/http/rpc.x:274-333`** - `rpc_message_end` now frames scalar JSON values and root-level strings (including escapes) as well as objects/arrays, terminating scalars at whitespace or buffer end; mirrored by the updated `rpcMessageEnd_examples`.
- **`stdlib/ext/debug/rpprof.x:177-245`** - `rpprof_labels_decode` now validates digits and bounds for key/value length fields (including overflow-safe bounds checks); mirrored by the strict decoder model `rpprofLabelsDecode` and rejection laws.
- **`stdlib/ext/system/buildinfo.x:103-173`** - `buildinfo_parse_modinfo` resets `dep_index` on `mod`, sets/consults `pending_replace`, and consumes pending replacements after `=>`; mirrored by `biStepReplaceState` and `buildinfo_mod_resets_replacement_target`/`buildinfo_pending_replace_consumed`.
- **`stdlib/ext/http/smtp.x:139-150`** - `smtp_parse_code` now requires three ASCII digits instead of generic `parse.integer`; mirrored by `smtpParseCode_rejects_non_digits`.


## Wave-6 deepening additions (30 theorems)

Wave-6 added core-only models/laws for documented ExtMop gaps: `uxN_zero`,
`maskN_succ`, `rotlN_zero_value`, `rotrN_zero_value`, `fmaskN_lt`,
`fmaskN_values`, `rv32_mask_lane_round`, `rv32_lane_zero_of_lt`,
`rv32_lanes_count_pos`, `rv64_mask_lane_round`, `rv64XlenMask_pos`,
`rv64_lanes_count_pos`, `targetIsGpu_not_wasi`, `hostIsLittleN_big_exclusive`,
`memGrow_positive_ret_value`, `memGrow_unlimited_size`,
`rmetricsGetHist_bad_error`, `rmetricsGetUint_float_error`,
`rmetricsGetUint_hist_error`, `rmetricsReadValue_unmatched`,
`progressxSetName_fields`, `profileCpuDelta_mono`, `profileCpuDelta_antisym`,
`testxExpectStart_self`, `archUSubN_zero_right`, `archUMulhiN_zero_left`,
`archUMulhiN_lt_self_bits`, `extmop_wave6_summary_gomax`,
`extmop_wave6_summary_delta`, `extmop_wave6_summary_arith`.

Remaining gaps: actual hardware/SIMD vector execution, runtime memory allocation
and GC, OS/Win32 FFI, metrics/profile backends, and full protobuf/HTTP parsers
remain outside the pure model; `loongv.x` vector engine remains unmodeled as
documented above.

## Honest cross-cutting limitations

- Models are pure deterministic slices: they do not model threads, asynchronous callbacks, runtime memory mutation, OS/Win32 FFI, network sockets, files, DWARF/ELF/PDB loaders, full protobuf/JSON serializers, or hardware vector instructions.
- Where a source helper is only a no-op/panic/unsupported stub (for example `mips`/`mips64` break, `rcover`, selected `runtime_ext` hooks), the model is an exact result/specification contract rather than an implementation of unavailable runtime behavior.
- Restricted domains are stated on individual theorems (for example bytes `< 256`, widths/lane counts within bounds, concrete examples for string/header formatting helpers); these restrictions are intentional and listed per module above.
- Section 46 wave-3 helpers are pure abstractions: arch arithmetic is unbounded low-bit modulo arithmetic, SMTP matching uses ASCII case folding, binmax only links append to the existing `binmaxEncode`/`binmaxDecode` models, and RPC JSON extraction is fueled with an abstract `json.stringify` renderer.
