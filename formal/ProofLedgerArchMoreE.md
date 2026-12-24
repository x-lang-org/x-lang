# Proof Ledger: StdlibArchMoreE

**File:** `formal/XDesign/StdlibArchMoreE.lean`
**Namespace:** `XDesign.Stdlib.ArchMoreE`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibArchMoreE.lean
```
**Check result:** exit 0, zero errors and zero warnings (empty compiler output on the command above).
**Checks:** 45 `theorem` declarations (all top-level and uniquely named). No `sorry`, `admit`, custom `axiom`, or `native_decide`; no `List.set` and no `split_ifs` (condition splits use `by_cases` with `ite_eq_left`/`ite_eq_right`, structural recursion, and `omega`; `decide` is used only on closed concrete facts). UTF-8 without BOM, LF line endings, trailing newline. `#print axioms` on six representative theorems reports only subsets of `[propext, Classical.choice, Quot.sound]`:
- `archSatU64_bounds`: `[propext, Classical.choice, Quot.sound]`
- `loongvITern_shape`: `[propext, Classical.choice, Quot.sound]`
- `a64Vtbl_spec`: `[propext, Classical.choice]`
- `ppcMergeHalf_get`: `[propext, Classical.choice, Quot.sound]`
- `rvSwap16_involutive`: `[propext, Classical.choice, Quot.sound]`
- `x86AesRcon_spec`: `[propext, Classical.choice, Quot.sound]`

`formal/XDesign.lean`, `formal/README.md`, existing ledgers, and all existing Lean
modules were left unchanged (this file is standalone with `import Init`).

## Relation to existing StdlibExtMop / arch ledgers

Earlier arch ledgers already cover a large set of isolated helpers:

- `ProofLedgerExtMop.md`: Section 1 `arch.x` core lane/mask/shift/saturation/rotate
  and k-mask helpers; Section 8 `aarch64.x` `ldx_ux/sx`, CRC engines, shift-immediate;
  Section 9 `armv.x` `ux/sx/crc32`; Section 10 `hexagonv.x` lo/hi/combine/pack-hl,
  shifts, accumulate, extract-bits; Sections 11–12 `riscv32/64.x` mask/lane/put/
  lanes-count and saturating shift; Section 13 `powerpc(x/64).x` width/compare/mask/
  extr/pack; Section 14 `s390x.x` FP-class/gen/range/test masks.
- `ProofLedgerArchMore.md`: `aarch64.x` while-predicates, `ptest/cntp/pand/por/pnot/
  pnand/pnor`, `extb/exth/extw`, `bdep/bext`, little-endian lane packing; `armv.x`
  `create_i/dsp_usub8/dsp_usad8/dsp_ssat`; `powerpc(x/64).x` `bytes/from_bytes/all_cmp/
  any_cmp`; `s390x.x` `lane_w`, `to_bytes16/from_bytes16`, 128-bit add/sub/carry/borrow,
  `cmp_idx`.
- `ProofLedgerArchMoreB.md`: riscv32/64 `clz/clrs`, `pkbt16/pktb16`, `sunpkd`, `pbsad`,
  `orc_b`; hexagonv predicate/popcount/lane/splat/pair/q/`mask_range`; archmisc and
  small delegation wrappers.
- `ProofLedgerArchMoreC.md`: `arch.x` `w_modshift`, `w_all_true_i/w_any_true_i`,
  `cmp_code`, sign/bitmask/movemask scan, BMI/bitfield helpers; `loongv.x` scalar
  lanes, `i_bin/i_un/i_imm/i_shift`, `repeat_*`, `vldi`.
- `ProofLedgerArchMoreD.md`: `x86half.x` rounding control, f16 tiny/overflow,
  `rshift_round`, `fpclass_one`, `word64_u16`, `bit64`, `str_n/str_width`, `parity8`,
  `hsplat`, `absdiff_i`, AMX tile accessors; hexagonv `bit_mod`, compares, `q_vsetq`,
  `q_vand`, `v_qmask`, `vadd_clb`, `vpopcount_v`, `p_lanes/p_pack`, `p_tlbmatch`,
  `p_vcmp_any`; plus loongv compact/splice/immediate encoders.

This file selects different pure families (no theorem above restates an earlier one):

- `arch.x`: `arch_r2_rotl8` and unsigned 64-bit saturating add/sub.
- `loongv.x`: `loongv_i_tern` (explicitly listed as unmodelled in
  `ProofLedgerArchMoreC.md`) and `loongv_bitsel`.
- `aarch64.x`: `aarch64_index`, `aarch64_peor`, `aarch64_pred_zero`, `aarch64_vtbl`.
- `armv.x`: `armv_dsp_sel` and `armv_dsp_qadd`.
- `powerpc.x` / `powerpc64.x`: `powerpc_merge_half`, `powerpc_vec_insert`,
  and the duplicated `powerpc64_merge_half` body.
- `s390x.x`: immediate splats `vec_splat_s*/u*`, `vec_reve`, `vec_extract`,
  `vec_insert`.
- `riscv32.x` / `riscv64.x`: `swap16`, `swap8`, and the 64-bit halfword swap loop.
- `hexagonv.x`: predicate bit tests `p_bitsset`, `p_bitsclr`, `p_tstbit`.
- `x86half.x`: `resize_half`, `si_dwords`, `aes_rotword`, `aes_rcon`.

## Source under proof

All sources are under `stdlib/ext/arch/` in the current checkout.  Line counts and
function counts are from this checkout (`wc -l`, `grep -c '^function '`):

| Source file | Lines | Functions | Modelled functions (source start lines) |
| --- | ---: | ---: | --- |
| `stdlib/ext/arch/arch.x` | 26709 | 5682 | `arch_r2_rotl8` 6598; `arch_sat_add_u64` 2401; `arch_sat_sub_u64` 2408; supporting `arch_ux` 67, `arch_ushr` 81, `arch_ushl` 93, `arch_rotl` 232, `arch_rotr` 242, `arch_uadd` 123, `arch_usub` 138 |
| `stdlib/ext/arch/loongv.x` | 7224 | 1635 | `loongv_i_tern` 580; `loongv_bitsel` 1977; `LOONGV_BIN_ADD` 32 |
| `stdlib/ext/arch/aarch64.x` | 3291 | 342 | `aarch64_index` 1940; `aarch64_peor` 2014; `aarch64_pred_zero` 2047; `aarch64_vtbl` 1002 (supporting wrapper `aarch64_sve_tbl` 2056 calls `vtbl(..., 1)`) |
| `stdlib/ext/arch/armv.x` | 1070 | 167 | `armv_dsp_sel` 970; `armv_dsp_qadd` 885; supporting `arch_sx` 70, `arch_sat_s` 202 |
| `stdlib/ext/arch/powerpc.x` | 1118 | 144 | `powerpc_merge_half` 340; `powerpc_vec_insert` 714; supporting `powerpc_width` 251 |
| `stdlib/ext/arch/powerpc64.x` | 1072 | 144 | `powerpc64_merge_half` 288 (duplicated body); supporting `powerpc64_width` 199 |
| `stdlib/ext/arch/s390x.x` | 2063 | 231 | `s390x_vec_splat_s8` 1162, `_s16` 1165, `_s32` 1168, `_s64` 1171, `_u8` 1174, `_u16` 1177, `_u32` 1180, `_u64` 1183; `s390x_vec_reve` 1974; `s390x_vec_extract` 1203; `s390x_vec_insert` 1207 |
| `stdlib/ext/arch/riscv32.x` | 1500 | 183 | `riscv32_swap16` 1172; `riscv32_swap8` 1184; support `bits.swap_bytes` (`stdlib/core/math/bits.x` 632) and `bits_internal_reverse_bytes64` (`stdlib/core/math/bits.x` 145) |
| `stdlib/ext/arch/riscv64.x` | 1497 | 185 | `riscv64_swap16` 1189 |
| `stdlib/ext/arch/hexagonv.x` | 3821 | 330 | `hexagonv_p_bitsset` 944; `hexagonv_p_bitsclr` 951; `hexagonv_p_tstbit` 957 |
| `stdlib/ext/arch/x86half.x` | 7978 | 1453 | `x86half_resize_half` 800; `x86half_si_dwords` 3311; `x86half_aes_rotword` 1984; `x86half_aes_rcon` 2002; support `x86half_bytes_to_u32` 1968, `x86half_list_i` 389, `x86half_hget`/`lane16` 375/619, `arch.rotr` 242 |

## Model conventions and assumptions

- **Lane/bit patterns:** unsigned lane helpers are `Nat` low-bit patterns via
  `uxW v w = v % 2^w`; all bitwise lane operations stay in `Nat`.  Signed 32-bit
  `armv_dsp_qadd` is modelled in `Int` (`armvSx32`, `armvSatS32`) with the input
  treated as an unsigned low-32 pattern and the result as a signed 32-bit value.
- **Vectors:** `List Nat` / `List Bool`. Binary/triple lane operations stop at the
  shortest list (`List.zipWith`, or structural recursion with the same stop rule),
  matching the source `while i < a.length() and i < b.length() ...` loops.
  `zip3` is the triple-derived zip used by `loongv` (length is
  `min a.length (min b.length c.length)`).
- **Fixed-count loops:** modelled by structural recursion or `List.range` maps
  (`a64Index = (List.range lanes).map ...`, `x86ResizeAux`, `ppcMergeHalfAux`,
  `s390InsertGo`, `ppcInsertGo`).  No source loop execution or side effects are
  modelled.
- **Source quirks captured honestly:**
  - `armv_dsp_sel` declares an unused `let bit = k % 2` and never uses it; the
    per-bit loop sets the output bit iff the input bit of `x` or `y` is set, so
    the result is the bytewise OR of the low 8-bit lanes.  The model and
    `armvDspSel_laws` reflect this, not the name "sel".
  - `aarch64_pred_zero` loops over `min(p.length, a.length)` and drops trailing
    lanes of `a` when `p` is shorter; `a64PredZero_laws` records `min` (and the all-true identity).
  - `loongv_i_tern` treats opcode `LOONGV_BIN_ADD = 1` as add and every other
    opcode as subtract (`else r = arch.usub(...)`), as written.  For standard
    widths 8/16/32/64, replacing the source `arch.umul(ux(b,w), ux(c,w), 64)`
    with `uxW (b*c) w` is exact: `2^w` divides `2^64`, and the final `ux(_,w)`
    removes higher bits.
  - `riscv32_swap8` calls the 64-bit `bits.swap_bytes` and then `ux(...,32)`.
    Consequently it keeps the reversed bytes 4..7 (the reversed high 32 bits of
    the input) and discards the low 32 bits; applying it twice yields `0`
    (`rvSwap8_twice_zero`), not an involution.  `riscv32_swap16` masks to 32
    bits and swaps the two 16-bit halves, so its double application is
    `uxW x 32` (identity only when `x < 2^32`).
  - `aarch64_vtbl` computes `s = ux(idx, 8)`, tests `s < ntab*16` and
    `s < tables.length`, and returns `ux(tables[s], 8)`, else 0; `a64VtblLane`
    matches this with a safe `getD`.  `aarch64_sve_tbl` is the `ntab = 1` wrapper
    and is not separately theorem-ized.
  - `x86half_si_dwords` has three distinct branches: `length == 8` pairs two
    16-bit lanes per dword, `16 <= length` packs four bytes per little-endian
    dword, and all other lengths take the first four list lanes masked to 32
    bits.  `x86half_resize_half` masks source lanes to 16 bits and pads with 0.
  - `armv_dsp_qadd` is `sat_s32(sx32(a) + sx32(b))`; the source's trailing
    `arch.sx(..., 32)` is the identity on an in-range saturated value.
  - `s390x_vec_extract` falls back to lane 0 when `idx >= length` (negative
    indices are not modelled; empty lists use the model's `getD 0 0` default).
    The splat functions are represented by one generic `(v, w)` model; the
    eight source functions instantiate `w = 8, 16, 32, 64`.
  - `powerpc_vec_insert` uses `idx % length` for nonnegative `idx`; the source's
    signed normalization `((idx % n) + n) % n` is not modelled, and empty input
    returns `[]` as in the source loop.  `powerpc_merge_half` reads
    `a[i]`/`b[i]` or the high-half indices directly in source; missing `b` lanes
    are abstracted with `getD _ 0` so the element contract is total.
- **Packed signed/unsigned tables:** `a64Vtbl` indexes an abstract `List Nat`
  table; `x86half_aes_rcon` transcribes the 15-entry `tbl` literal of the source
  (`0,1,2,4,8,16,32,64,128,27,54,108,216,171,77`) and uses fallback 0 outside
  `[0, 15)`.
- **Concrete witnesses:** `rvSwap16_lt`, `rvSwap8_lt`, `rv64Swap16_lt`,
  `armvQadd_bounds`, `x86AesRotword_laws`, and `x86AesRcon_spec` include closed
  computations proved with Lean's kernel `decide` (not `native_decide`).
- **Out of scope:** runtime, memory/register effects, flags, traps/panics,
  FFI, target dispatch, aliasing, concurrency, allocation, IEEE NaN/rounding
  payloads, and negative X-integer shifts/overflow are not modelled.

## Theorem list (45)

**Shared low-bit / list model support (4):** `uxW_lt`, `zip3_length`,
`zip3_get?`, `zip3_mem_lt`.

**arch.x (3):** `archRotl8_laws` (endpoints `n=0,8` and bound for all `n`);
`archSatU64_bounds` (both saturating ops fit in 64 bits);
`archSatU64_identities` (`sat_add x 0 = ux x 64` and `sat_sub x x = 0`).

**loongv.x (5):** `loongvITern_shape` (min-length and `< 2^w` bounds);
`loongvITern_get?` (indexed lane formula); `loongvITern_lane_add_sub`
(opcode 1 add / other subtract lane equations); `loongvBitsel_shape` (min-length
and `< 2^8` bounds); `loongvBitselLane_extremes` (select lane for masks 0 and
255).

**aarch64.x (5):** `a64Index_spec` (length and indexed `start + i*step`);
`a64Peor_laws` (min length and commutativity); `a64PredZero_laws` (min length
and all-true predicate identity); `a64Vtbl_shape` (index length and byte
range); `a64Vtbl_spec` (in-range table byte, out-of-range 0).

**armv.x (3):** `armvDspSel_laws` (min length and commutativity of the bytewise
OR); `armvQadd_bounds` (signed 32-bit range); `armvQadd_sat_hi` (upper
saturation clamps to `2147483647`).

**powerpc.x / powerpc64.x (6):** `ppcMergeHalf_length`,
`ppcMergeHalfAux_spec` (even/odd lane read-back), `ppcMergeHalf_get`;
`ppcInsertGo_length`; `ppcVecInsert_laws` (length, target readback, untouched
outside lanes); `p64MergeHalf_length` (duplicated 64-bit body).

**s390x.x (4):** `s390Splat_shape` (signed/unsigned lengths, `< 2^w` bound and
equality of the duplicated bodies); `s390Reve_laws` (length and involution);
`s390Extract_spec` (in-range and out-of-range fallback); `s390Insert_laws`
(length, target readback, untouched outside lanes).

**riscv32.x / riscv64.x (6):** `rvSwap16_lt`, `rvSwap16_involutive`
(double application is `uxW x 32`), `rvSwap8_lt`, `rvSwap8_twice_zero`,
`rv64Swap16_lt`, `rv64Swap16_low_chunk` (`rv64Swap16 x % 2^32 = rvSwap16 x`).

**hexagonv.x (5):** `hexPBitsset_laws` (0/1 range and zero-mask => 1);
`hexPBitsclr_laws`; `hexPTstbit_lt2`; `hexPTstbit_neg` (true + false = 1);
`hexPTstbit_mod32` (bit index modulo 32 periodicity).

**x86half.x (4):** `x86ResizeHalf_shape` (length and `< 65536` lanes);
`x86SiDwords_shape` (always four lanes, each `< 2^32`); `x86AesRotword_laws`
(bound and concrete rotate example); `x86AesRcon_spec` (concrete table entries
and 0 fallback for `round >= 15`).

## Key laws

- **Bounds:** `uxW_lt`, `archRotl8_laws` (`< 2^8`), `archSatU64_bounds`
  (`< 2^64`), `loongvITern_shape` (`< 2^w`), `loongvBitsel_shape` (`< 2^8`),
  `a64Vtbl_shape` (`< 2^8`), `armvQadd_bounds` (signed 32-bit range),
  `rvSwap16_lt`/`rvSwap8_lt` (`< 2^32`), `rv64Swap16_lt` (`< 2^64`),
  `x86ResizeHalf_shape` (`< 65536`), `x86SiDwords_shape` (`< 2^32`).
- **Roundtrips / involutions:** `rvSwap16_involutive`
  (`rvSwap16 (rvSwap16 x) = uxW x 32`), `rvSwap8_twice_zero`
  (`rvSwap8 (rvSwap8 x) = 0`—the source's 64-bit-swap/32-bit-truncation quirk),
  `s390Reve_laws` (`reverse` is involutive), `ppcMergeHalf_get` and
  `s390Insert_laws`/`ppcVecInsert_laws` (target readback plus untouched other
  lanes), `rv64Swap16_low_chunk` (low 32-bit chunk projection).
- **Predicates / masks:** `a64Peor_laws` (length and commutativity),
  `a64PredZero_laws` (all-true predicate identity), `loongvBitselLane_extremes`
  (mask 0 selects `a`, mask 255 selects `b`), `hexPBitsset_laws` /
  `hexPBitsclr_laws` (0/1 and zero-mask), `hexPTstbit_neg` and
  `hexPTstbit_mod32` (negation identity and bit-index periodicity).
- **Immediate / arithmetic contracts:** `archRotl8_laws` (identity at 0/8),
  `archSatU64_identities` (zero add and self subtract), `loongvITern_lane_add_sub`
  (add vs subtract opcode split), `armvQadd_sat_hi` (upper clamp),
  `x86AesRotword_laws` (byte rotation bound and `0x11223344 -> 0x44112233`),
  `x86AesRcon_spec` (`rcon(0)=0, rcon(1)=1, rcon(8)=128, rcon(9)=27,
  rcon(14)=77`, and 0 for `round >= 15`).
- **Table / indexing:** `a64Index_spec` (linear index vector),
  `a64Vtbl_spec` (in-range low-byte lookup, out-of-range zero),
  `x86AesRcon_spec` (rcon table lookup with range fallback),
  `zip3_get?` / `loongvITern_get?` (indexed lane formulas).

## Gaps / simplifications (honest)

Coverage is deliberately partial: each source file contains hundreds to
thousands of functions, and only the listed pure helper families are modelled.

- **`arch.x` (5682 functions):** only `arch_r2_rotl8` and the unsigned 64-bit
  saturating add/sub are added.  The element/vector engines (`arch_e_*`, `arch_k_*`),
  most `arch_w_*`/`arch_r2_*` SIMD helpers, memory/GATHER/SCATTER, AES/GF, FP
  conversions and instruction wrappers remain unmodelled.
- **`loongv.x` (1635 functions):** only `i_tern` and `bitsel` are added; the
  float, q-lane, permutation, widening/narrowing, CRC and most LSX/LASX vector
  instruction wrappers remain unmodelled.  `loongv_i_tern` is modelled for
  standard lane widths 8/16/32/64 and nonnegative bit patterns.
- **`aarch64.x` (342 functions):** `ptrue/pfalse/dup_bool/dupq_bool/pred_select/
  pred_zero_f`, SVE loads/stores, FP, crypto, lane shuffles (`vzip/vuzp/vtrn`),
  `clz/cls/cnt`, and `sve_tbl` wrapper itself are not separately modelled.
- **`armv.x` (167 functions):** only `dsp_sel` and `dsp_qadd` are added; other
  DSP multiplies/add/sub/saturation pairs, vector arithmetic, AES/SHA, loads/
  stores and lane helpers remain unmodelled.  `armv_dsp_sel`'s source loop is
  summarized semantically as bytewise OR; the loop implementation is not traced
  step-by-step.
- **`powerpc.x` / `powerpc64.x`:** pack/unpack, byte/bit shifts, vector
  arithmetic/FP, VSX/AltiVec wrappers, and the remaining `vec_*` families are
  unmodelled.  For `powerpc64`, only the duplicated `merge_half` length law is
  added (the body is byte-for-byte equivalent to `powerpc`).
- **`s390x.x` (231 functions):** pack/unpack, shifts/rotates, string search,
  GF/checksum, FP class beyond earlier ledgers, and most vector instructions
  remain unmodelled.  Generic `<T>` functions are instantiated at `Nat`/lane
  values; F16/float payload behavior is not modelled.
- **`riscv32.x` / `riscv64.x`:** packed SIMD arithmetic, compare masks, saturating
  rounding, AES/SHA/SM3/SM4, xperm, memory/CSR wrappers and `riscv64_swap8` are
  unmodelled; only `swap16`/`swap8` and the 64-bit swap16 chunk loop are added.
  `rvSwap8` models the effect through the 64-bit `bits.swap_bytes` formula rather
  than proving `bits_internal_reverse_bytes64`'s loop refinement here.
- **`hexagonv.x` (330 functions):** only three predicate bit tests are added;
  vector arithmetic, multiplies, float, predicates/lanes, table lookups and
  memory operations remain unmodelled.
- **`x86half.x` (1453 functions):** only `resize_half`, `si_dwords`,
  `aes_rotword` and `aes_rcon` are added; SIMD/AVX/AMX/FP16/BF16/FP8 conversions,
  complex/fixup/keylock/tile operations and hardware system wrappers remain
  unmodelled.  The AES rcon table is a transcription of the source literal;
  only its concrete examples and out-of-range fallback are proved.
- **Loop/source semantics:** all source `while` loops with mutable arrays are
  represented by functional list operations; the shared low-bit helper `uxW`
  models `arch.ux` for nonnegative patterns.  Negative X integers, negative
  shifts, host integer overflow beyond the modelled widths, memory aliasing,
  panics/traps, hardware exceptions, and FFI are not modelled.  Several
  theorems bundle closely related clauses (length/range/equality or readback
  laws) into one named contract; the list above names every bundled contract.
