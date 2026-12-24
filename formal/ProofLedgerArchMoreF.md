# Proof Ledger: StdlibArchMoreF

**File:** `formal/XDesign/StdlibArchMoreF.lean`
**Namespace:** `XDesign.Stdlib.ArchMoreF`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibArchMoreF.lean
```
**Check result:** exit 0, zero errors and zero warnings (empty compiler output on the command above).
**Checks:** 47 `theorem` declarations (all top-level and uniquely named): 44 bundled function-contract
theorems plus 3 support lemmas (`fUxW_lt`, `fRangeMap_get?`, `s390ParityLanes_laws`). No proof escapes,
custom assumptions, `List.set`, or `split_ifs`; condition splits use `by_cases` with
`ite_eq_left`/`ite_eq_right`, arithmetic uses `omega`, and `decide` is used only on closed concrete
facts. UTF-8 without BOM, LF line endings, trailing newline. `#print axioms` on nine representative
theorems reports only subsets of `[propext, Classical.choice, Quot.sound]`:
- `archAvg_laws`: `[propext, Classical.choice, Quot.sound]`
- `loongvCastPad_laws`: `[propext, Classical.choice, Quot.sound]`
- `x86IdxAt_laws`: `[propext, Classical.choice, Quot.sound]`
- `a64Vzip_laws`: `[propext, Classical.choice, Quot.sound]`
- `ppcPack_laws`: `[propext, Classical.choice, Quot.sound]`
- `s390VecPacks_laws`: `[propext, Classical.choice, Quot.sound]`
- `rv32KHalfSat_laws`: `[propext, Classical.choice, Quot.sound]`
- `hxVsxtZxt_laws`: `[propext, Classical.choice, Quot.sound]`
- `amdgpuPerm_laws`: no axioms

`formal/XDesign.lean`, `formal/README.md`, existing ledgers, and all existing Lean modules were left
unchanged (this file is standalone with `import Init`, 3446 lines, 47 theorems, 115 defs).

## Relation to existing StdlibExtMop / StdlibArchMore* ledgers

All earlier arch ledgers were checked before selecting families:

- `ProofLedgerExtMop.md`: Section 1 `arch.x` core lane/mask/shift/saturation/rotate/k-mask helpers;
  Section 4 `amdgpu.x` wave/ballot/reductions/permutation/memory wrappers; Section 7 `nvptx.x`
  F16x2 make/lo/hi, dims/indices/malloc/trap/assert; Section 8 `aarch64.x` ldx/CRC/shift-immediate;
  Section 9 `armv.x` ux/sx/crc32; Section 10 `hexagonv.x` hi/lo/combine/packhl/shift/accumulate/
  extract-bits; Sections 11–12 `riscv32/64.x` mask/lane/put/lanes-count/sat-shift; Section 13
  `powerpc(x/64).x` width/compare/mask/extract/pack-lane; Section 14 `s390x.x` FP-class/gen/range/
  test masks; Section 15 `x86half.x` half/bf16 overflow, rshift-round, fpclass, lane16, str helpers,
  keylock, tile-config validation; `loongv.x` has an explicit 0-theorem rationale there.
- `ProofLedgerArchMore.md`: `aarch64.x` while predicates, ptest/cntp/pand/por/pnot/pnand/pnor,
  extb/exth/extw, bdep/bext, xl/xbytes; `armv.x` create_i/dsp_usub8/dsp_usad8/dsp_ssat;
  `powerpc(x/64).x` bytes/from_bytes/all_cmp/any_cmp; `s390x.x` lane_w/to_bytes16/from_bytes16,
  128-bit add/sub/carry/borrow, cmp_idx.
- `ProofLedgerArchMoreB.md`: riscv clz/clrs, pkbt16/pktb16, sunpkd, pbsad, orc_b; hexagonv
  predicate-byte/popcount/HVX bitwise/pair/split/q_bin/mask_range; archmisc, loongarch32, mips.
- `ProofLedgerArchMoreC.md`: `arch.x` w_modshift, all/any_true, cmp_code, sign/bit/movemask,
  pdep/pext/bextr/bzhi; `loongv.x` scalar lanes, sat add/sub, i_bin/i_un/i_imm/i_shift,
  repeat_low/u16/u32, expand_u8, fp32/fp64/vldi encoders.
- `ProofLedgerArchMoreD.md`: `x86half.x` rc/f2h_tiny/f2h_ovf/rshift_round/list_i/fpclass_one/
  hsplat/word64_u16/parity8/absdiff_i/str_n/str_width/tile_byte/u16/u32/bit64; `hexagonv.x`
  bit_mod/cmp_r/half_equals_imm/p_equals_r/p_vcmp_any/p_tlbmatch/q_vand/q_vsetq/v_qmask/
  vadd_clb/vpopcount_v/p_lanes/p_pack.
- `ProofLedgerArchMoreE.md`: `arch.x` r2_rotl8 and sat add/sub u64; `loongv.x` i_tern/bitsel;
  `aarch64.x` index/peor/pred_zero/vtbl; `armv.x` dsp_sel/dsp_qadd; `powerpc(x/64).x`
  merge_half/vec_insert; `s390x.x` splat_s*/u*, reve, extract/insert; riscv swap16/swap8/swap64;
  hexagonv p_bitsset/p_bitsclr/p_tstbit; x86half resize_half/si_dwords/aes_rotword/aes_rcon.

This file deliberately picks different, previously unmodelled pure families (no earlier theorem is
restated):

- `arch.x`: unsigned rounding average (`e_avg_u`/`k_avg_u_i`), masked merge/zero-mask
  (`r2_merge_i`/`r2_zerom_i`), absolute difference (`e_abd`/`k_abd_i`).
- `loongv.x`: cast/pad, concat, half extract/insert, pickve, insgr2vr, splat_lanes, mask_result,
  q_replve0.
- `x86half.x`: idx_at, permutexvar/permutex2var, cmerge/czero, vec_bytes, bytes_dwords.
- `aarch64.x`: vzip1/2, vuzp1/2, vtrn1/2, clasta/clastb, compact, histcnt/histseg, bitreduce.
- `armv.x`: dsp_qadd16, dsp_qadd8, dsp_smuad.
- `powerpc.x` (and duplicated bodies in `powerpc64.x`): pack/unpack, merge_eo, vec_xxpermdi.
- `s390x.x`: vec_sel, vec_pack, vec_packs/vec_packsu, vec_avg, vec_popcnt.
- `riscv32.x`/`riscv64.x`: scalar saturating halfword add/sub (`kaddh`, `ksubh`, `ukaddh`, `uksubh`).
- `hexagonv.x`: vdeale, vshuff, vsxt/vzxt, vmux/vselect.
- `amdgpu.x`: perm selector, permlane XOR/var/64/swap + update_dpp/ds_permute/bpermute, wave ids.
- `nvptx.x`: no new theorem (explicit rationale in gaps; ExtMop Section 7 already covers the pure
  integer surface, remaining functions depend on binary16 floating-point conversions).

Shared low-bit helpers (`fUxW`, `fSxW`, `fLowBits`), the `List.range` map lookup lemma, and the
generic parity-lane scanner are defined locally so the file stays `Init`-only and does not import
earlier modules.

## Source under proof

All sources are under `stdlib/ext/arch/` in the current checkout.  Line/function counts are from
this checkout (`wc -l`, `grep -c '^function '`):

| Source file | Lines | Functions | Modelled functions (source start lines) |
| --- | ---: | ---: | --- |
| `stdlib/ext/arch/arch.x` | 26709 | 5682 | `arch_e_avg_u` 628, `arch_k_avg_u_i` 631; `arch_e_abd` 2475, `arch_k_abd_i` 2485; `arch_r2_merge_i` 3911, `arch_r2_zerom_i` 3941; support `arch_ux` 67, `arch_sx` 70, `arch_sat_s` 202, `arch_ushr` 81 |
| `stdlib/ext/arch/loongv.x` | 7224 | 1635 | `loongv_q_replve0` 1025; `loongv_pickve_i` 1318; `loongv_insgr2vr` 1348; `loongv_splat_lanes` 1370; `loongv_mask_result` 1386; `loongv_cast_pad_i` 2129; `loongv_concat_i` 2161; `loongv_extract_half_i` 2195; `loongv_insert_half_i` 2227; support `loongv_zeros_i` 124 |
| `stdlib/ext/arch/x86half.x` | 7978 | 1453 | `x86half_idx_at` 883; `x86half_permutexvar` 896; `x86half_permutex2var` 908; `x86half_cmerge` 1184; `x86half_czero` 1200; `x86half_vec_bytes` 1932; `x86half_bytes_dwords` 1953; support `x86half_lane16` 375 / `x86half_hget` 619, `x86half_list_i` 389 |
| `stdlib/ext/arch/aarch64.x` | 3291 | 342 | `aarch64_vzip1_i` 878, `vzip2_i` 889, `vuzp1_i` 922, `vuzp2_i` 932, `vtrn1_i` 962, `vtrn2_i` 972; `aarch64_histcnt` 1872, `histseg` 1888; `aarch64_clasta` 2062, `clastb` 2070, `compact` 2078; `aarch64_bitreduce` 3168 |
| `stdlib/ext/arch/armv.x` | 1070 | 167 | `armv_dsp_qadd16` 894; `armv_dsp_qadd8` 915; `armv_dsp_smuad` 1011; support `arch.sx`/`arch.sat_s` |
| `stdlib/ext/arch/powerpc.x` | 1118 | 144 | `powerpc_width` 251; `powerpc_merge_eo` 353; `powerpc_pack` 366; `powerpc_unpack` 392; `powerpc_vec_xxpermdi` 1104 |
| `stdlib/ext/arch/powerpc64.x` | 1072 | 144 | duplicated bodies not separately theoremized: `powerpc64_width` 199, `powerpc64_merge_eo` 301, `powerpc64_pack` 314, `powerpc64_unpack` 340, `powerpc64_vec_xxpermdi` 1058 (identical bodies to `powerpc.x`) |
| `stdlib/ext/arch/s390x.x` | 2063 | 231 | `s390x_vec_avg` 539; `s390x_vec_popcnt` 551; `s390x_vec_sel` 946; `s390x_vec_pack` 958; `s390x_vec_packs` 972; `s390x_vec_packsu` 997; support `s390x_lane_w` 73, `s390x_iop` 81 (op 16), `s390x_iunop` 130 (op 21), `s390x_bin` 221, `s390x_un` 234 |
| `stdlib/ext/arch/riscv32.x` | 1500 | 183 | `riscv32_kaddh` 480; `riscv32_ksubh` 584; `riscv32_ukaddh` 1249; `riscv32_uksubh` 1275 |
| `stdlib/ext/arch/riscv64.x` | 1497 | 185 | `riscv64_kaddh` 503; `riscv64_ksubh` 607; `riscv64_ukaddh` 1266; `riscv64_uksubh` 1292 (identical bodies to riscv32) |
| `stdlib/ext/arch/hexagonv.x` | 3821 | 330 | `hexagonv_vdeale` 1752; `hexagonv_vshuff` 1768; `hexagonv_vsxt` 1886; `hexagonv_vzxt` 1899; `hexagonv_vmux` 1983; `hexagonv_vselect` 2019 |
| `stdlib/ext/arch/nvptx.x` | 204 | 32 | none added (ExtMop Section 7 covers the pure integer surface; see gaps) |
| `stdlib/ext/arch/amdgpu.x` | 176 | 53 | `amdgpu_wavefrontsize` 25; `amdgpu_wave_id` 26; `amdgpu_s_get_waveid_in_workgroup` 27; `amdgpu_ds_permute` 140; `amdgpu_ds_bpermute` 144; `amdgpu_perm` 149; `amdgpu_permlane16_u32` 155; `amdgpu_permlanex16_u32` 158; `amdgpu_permlane16_var` 161; `amdgpu_permlanex16_var` 164; `amdgpu_permlane64_u32` 167; `amdgpu_permlane16_swap` 168; `amdgpu_permlane32_swap` 171; `amdgpu_update_dpp` 174 |

## Model conventions and assumptions

- **Shared bit/range support:** `fUxW v w = v % 2^w` models `arch.ux` for nonnegative patterns;
  `fSxW` sign-extends a low-`w`-bit pattern into `Int` (`w = 0` returns 0); `fLowBits z bits` is
  `Int.toNat (z % 2^bits)`, the low-`bits` two's-complement pattern of an `Int` (`& bits.mask`).
  `fRangeMap_get?` gives the indexed `getElem?` result of `List.range n |>.map f` for any codomain.
  `fBit k i` is the boolean test `(k / 2^i) % 2 == 1`, matching `((k >> i) & 1) == 1` for
  nonnegative masks.
- **Vectors and loops:** lanes are `List Nat` (or `List Int` for signed saturating packs, `List Bool`
  for predicates). Source `while i < a.length() and ...` loops stop at the shortest list and are
  modelled by `List.zipWith`, structural recursion, or `List.range` maps. Fixed-count loops use
  recursive helpers. Out-of-range lane reads are totalized with `getD _ 0`; panics/traps and
  negative X indices are not modelled.
- **`arch.x`:** `arch_e_avg_u` returns `((ux x w + ux y w + 1) >> 1) & mask(w)`; the model
  `archAvgU` drops the final `& mask` because the average is already `< 2^w` (proved). `arch_k_avg_u_i`
  stops at `min a.length b.length`. `arch_r2_merge_i`/`zerom_i` use nonnegative mask `k`; each lane
  tests `fBit k i` and selects `v`/`src`/0 with `getD`. `arch_e_abd` models unsigned absolute
  difference of low-`w` residues and signed absolute difference via `fSxW` and `Int.natAbs` (the
  source masks the magnitude with `arch.ux(-d, w)`; for signed the magnitude is `< 2^w`).
- **`loongv.x`:** `loongv_cast_pad_i` is `(List.range total).map (getD · 0)`; `concat` is append;
  `extract_half` takes `a.length / 2` lanes from the low or high half (for odd length the high half
  takes `half` lanes after `drop half`, dropping the last extra lane as the source loop does);
  `insert_half` matches both branches; `loongvConcatHalf_laws` proves the insert/extract roundtrip
  only when `a.length % 2 = 0`. `pickve_i` guards `n = 0` (source computes `% n` only when `n > 0`);
  `insgr2vr` returns `[]` for empty input (source would compute `% 0`), otherwise masks every lane
  to `w` bits. `splat_lanes` is `List.replicate n (ux(value,w))`. `mask_result` models the source
  `arch.ushr(mask_bits, k*w, 64) & mask(w)` via `loongvUshr64`: `s = 0` -> low 64 bits; `s ≥ 64`
  -> 0; else `(v / 2^s) % 2^(64-s)`, then low `w` bits. `q_replve0` emits
  `[a[0], a[1]]` `floor(length/2)` times using `getD` defaults; an odd final lane is ignored.
- **`x86half.x`:** `x86HGet` models `x86half_lane16`/`hget` faithfully: direct low-16 lane when
  `nlanes ≤ v.length ∧ i < v.length`, else the packed branch on `v[i/2]` (even `i`: low 16; odd:
  `v[i/2] / 65536 % 65536`), else 0; the source quirk that the packed branch is also taken when
  `nlanes ≤ v.length` but `i ≥ v.length` is preserved. `x86IdxAt` uses the direct branch when
  `n ≤ idx.length`, else packed lanes with `i/2`, fallback 0. `permutexvar` masks the index with
  Nat bitwise-and `n - 1`; `permutex2var` with `2*n - 1` and selects `a` vs `b` by `k < n`.
  `cmerge`/`czero` iterate `n / 2` lane pairs, length `2*(n/2)`, pair indices `2d, 2d+1`.
  `vec_bytes`: if `nbytes ≤ v.length`, low byte (`% 256`) of `v[i]`; otherwise byte
  `(v[i/4] / 2^(8*(i%4))) % 256` with 0 fallback. `bytes_dwords` packs groups of four `%256` bytes
  little-endian by weighted sum modulo `2^32` (OR of disjoint bytes equals the sum; each byte < 256).
- **`aarch64.x`:** `vzip1_i` emits `min(a.length/2, b.length)` pairs from index 0; `vzip2_i` starts
  at `a.length/2` and stops at `min(a.length - a.length/2, b.length)` but reads **`b[i]`** (not
  `b[i-half]`), captured by the shared `a64ZipFrom` with `start = a.length/2` and `getD` fallback.
  `vuzp1_i`/`vtrn1_i` have identical even-lane bodies (`i = 0,2,...`) and `vuzp2_i`/`vtrn2_i`
  identical odd-lane bodies (`i = 1,3,...`); the model records `vtrn1 = vuzp1`, `vtrn2 = vuzp2`.
  `clasta` scans the common prefix for the first true predicate, returning `ux(a[i], w)` else the
  raw fallback; `clastb` is modelled as `clasta` over reversed predicate and lane lists, matching
  the source backward scan over `min(p.length, a.length)` (indices `>= a.length` are skipped).
  `compact` keeps `ux(a[i], w)` where `p[i]` is true; `histcnt` counts equal `ux(·, w)` lanes in `b`
  for each `a` lane; `histseg` compares low 8 bits and emits 255/0. `bitreduce` returns 0 for an
  empty vector even for AND (source quirk), op 1 AND, op 2 XOR, otherwise OR; `a64BitStep` splits
  the opcode.
- **`armv.x`:** `dsp_qadd16` reads `a[0],a[1],b[0],b[1]` unconditionally in source; modelled with
  `getD` defaults, signed 16-bit inputs via `fSxW`, `exchange` swaps the two `b` lanes before
  add/sub, and the source `halfword` parameter is unused (independence proved). `dsp_qadd8` stops
  at `min 4 (min len a) (len b)` and saturates signed 8-bit lanes. `dsp_smuad` sign-extends 16-bit
  lanes, swaps `b` halves only when `mode = 1`, and returns the low 32-bit two's-complement pattern
  `fLow32 z = (z % 2^32).toNat` (`& 4294967295`). Saturation helpers `fSat16`/`fSat8` match
  `arch.sat_s(_,16/8)`.
- **`powerpc.x`:** `ppcWidth` mirrors `powerpc_width` and the identical `powerpc64_width` (16→8,
  8→16, 4→32, ≥2→64, 1→64, else 32). `ppcSx` is source-faithful `arch.sx`: `w ≥ 64` returns the
  pattern unchanged, smaller `w` uses `fSxW`. `ppcPack` reads lanes of `a` then `b`; lane width
  `dw = w/2`; mode 1 clamps signed to `[-(2^(dw-1)), 2^(dw-1)-1]`, mode 2 clamps unsigned to
  `[0, 2^dw-1]`, mode 0 truncates; all lanes return low `dw` bits (`fLowBits`). `ppcUnpack`
  truncates input to `w` bits, optionally sign-extends, then keeps low `2*w` bits; high/low select
  `i` or `a.length/2 + i`; length `a.length/2`. `merge_eo` uses a `min` window, parity start 0/1,
  and at the last unmatched position pushes `b[p]` (source `if p+1<n then b[p+1] else b[p]`);
  iteration count is `(n - par + 1)/2`. `vec_xxpermdi` uses `half = 128 / ppcWidth a / 2` and
  `sel = dm % 4` (equal to `dm & 3` for nonnegative `dm`, via `Nat.and_two_pow_sub_one_eq_mod`);
  `sel < 2` picks low half of `a`, even `sel` picks low half of `b`. `powerpc64.x` duplicates
  these bodies byte-for-byte; contracts are stated once and the duplication is noted rather than
  restating theorems.
- **`s390x.x`:** `s390ParityLanes true/false` selects even/odd lanes; `vec_sel` chooses `a[i]` when
  `c[i] ≠ 0` else `b[i]` over `min (min len a) (len b) c.length`; `vec_pack` is even lanes of `a`
  then odd lanes of `b`; `vec_packs` saturates even-`a`/odd-`b` lanes to signed 16-bit range;
  `vec_packsu` is modelled as `vec_packs` mapped through `if z < 0 then 0 else z`, equivalent to
  the source's signed clamp followed by `if v < 0 then v = 0`. `vec_avg` dispatches through
  `s390x_iop` op 16 to per-lane `arch.e_avg_u` with width `s390LaneW a`; `vec_popcnt` dispatches
  through `s390x_iunop` op 21 to low-`w`-bit popcount. `s390LaneW` mirrors `s390x_lane_w`
  (16→8, 8→16, 4→32, 2→64, else 32). Generic `<T>` functions are instantiated at `Nat` or `Int`;
  float branches are not modelled. `s390PopBits` counts low `w` bits by repeated halving (proved
  `≤ w`, so the source's `& mask(w)` is the identity on the count).
- **`riscv32.x`/`riscv64.x`:** `kaddh`/`ksubh` take signed 16-bit patterns via `fSxW`, add/subtract
  in `Int`, clamp signed to `[-32768, 32767]`, then return low 16 bits (`fLowBits`), capturing the
  lower-saturation return `arch.ux(-32768,16) = 32768`. `ukaddh`/`uksubh` use the same signed
  `arch.sx(a & 65535, 16)` inputs then clamp to `[0, 65535]` (source quirk: an input with its sign
  bit set behaves as negative, e.g. `ukaddh(0xffff, 0) = 0`); modelled by `rvClampU16S` and low
  16 bits. `riscv64` has identical bodies; `rv64HalfSat_laws` proves equality with the riscv32
  contracts plus bounds.
- **`hexagonv.x`:** `vdeale` takes `a.take (len a/2)` then `b.take (min (len a/2) (len b/2))`.
  `vshuff` is identity when `merge = true`; otherwise it swaps adjacent pairs via `hxSwapPair`
  (`i ^ 1` for nonnegative indices: even `i+1`, odd `i-1`), keeping the last unpaired lane; the
  source `even` parameter is unused (independence proved). `vsxt`/`vzxt` split lanes into low/high
  halves (`take`/`drop` at `len/2`) and extend each lane to `dst_w` bits via `ppcSx`/`fUxW` then
  `fLowBits dst_w`; the returned pair is `[lo, hi]`. `vmux` selects `ux(a[i], lane_w)` where the
  predicate is true, else `ux(b[i], lane_w)`; missing predicate lanes default to false; stops at
  `min len a len b`; `vselect` is an alias (equality proved).
- **`amdgpu.x`:** `perm` computes `(selector / 2^(2*lane)) % 4` for nonnegative selector (source
  `(selector >> (2*lane)) & 3`), selects `src0` on even 2-bit selectors and `src1` on odd, and
  truncates to 32 bits. `permlane16_u32`/`permlanex16_u32` are the XOR combine
  `ux(src0 ^ src1 ^ old, 32)` (source ignores `src2`/`src3`); `permlane16_var`/`permlanex16_var`
  return `ux(old, 32)`; `permlane64_u32`, `update_dpp`, `ds_permute`, `ds_bpermute` are low-32
  truncations of their effective argument; `permlane16_swap`/`permlane32_swap` swap the pair.
  `wavefrontsize` is list length; `wave_id` is `workitem / wave_size` (Nat division, so
  `wave_size = 0` gives 0); `s_get_waveid_in_workgroup` is `(workitem / wave_size) % 16`.
  Source default arguments (e.g. `wave_size = 64`, `lane = 0`, boolean `bound_ctrl`) are supplied
  explicitly as model parameters rather than defaulted.
- **Bundling and concrete facts:** several `*_laws` theorems bundle closely related clauses
  (length/range/readback/identities) into one declaration, listed in the theorem list below.
  Concrete examples are closed computations proved with kernel `decide` (not `native_decide`).

## Theorem list (47)

**Shared support (3):** `fUxW_lt` (`uxW v w < 2^w`), `fRangeMap_get?` (`(List.range n).map f`
indexed `getElem?`), `s390ParityLanes_laws` (even/odd lane counts `(n+1)/2`, `n/2` and readback
`xs[2j]?` / `xs[2j+1]?` for any type `α`).

**arch.x (3):** `archAvg_laws` (scalar average bound, symmetry, idempotence; vector `min` length,
indexed readback, `< 2^w` bounds); `archMergeZero_laws` (`merge`/`zerom` lengths, indexed readback
with bit test, `merge v k v = v`, `merge [] = zerom`); `archAbd_laws` (unsigned signed-difference
bounds, symmetry, zero/zero-iff-equality; signed difference bound, symmetry, self-zero).

**loongv.x (7):** `loongvCastPad_laws` (length `total`, indexed `getD` readback, self-pad equals
`a`); `loongvConcatHalf_laws` (concat length and left/right readback, empty identities; extract
length half and low/high forms; insert length and both forms; even-length roundtrip for either
half flag); `loongvPickve_laws` (length preserved, lane 0 readback, other lanes zero, empty guard);
`loongvInsgr2vr_laws` (length, target lane value, other lanes masked, all lanes `< 2^w`, empty
guard); `loongvSplatLanes_laws` (length, indexed value, bound, zero-length); `loongvMaskResult_laws`
(length, indexed `loongvUshr64` lane, bound); `loongvQReplve0_laws` (length `2*(n/2)`, even/odd
pair readback, `< 2` gives `[]`).

**x86half.x (6):** `x86IdxAt_laws` (bound `< 65536`; direct readback/fallback and packed even/odd
readback/fallback); `x86Permutex_laws` (`permutexvar`/`permutex2var` lengths `n`, indexed mask
selection, all outputs `< 65536`); `x86Cmerge_laws` (length `2*(n/2)`, pair readback per mask bit,
all outputs `< 65536`); `x86Czero_laws` (length, pair readback with 0 vs `res`, bounds);
`x86VecBytes_laws` (length `nbytes`, indexed branch formula, bytes `< 256`); `x86BytesDwords_laws`
(length `nbytes/4`, indexed little-endian formula, dwords `< 2^32`).

**aarch64.x (6):** `a64Vzip_laws` (vzip1/vzip2 lengths and even/odd lane formulas, bounds);
`a64VuzpTrn_laws` (vuzp1/vuzp2 lengths/lanes, bounds, `vtrn1 = vuzp1`, `vtrn2 = vuzp2`);
`a64Clast_laws` (clasta/clastb empty and head laws, fallback-or-`ux`-lane soundness, bound under
`fb < 2^w`, trailing-true clastb law); `a64Compact_laws` (length equals true count, bound,
membership in mapped `a`); `a64Hist_laws` (histcnt length/index/bound `≤ b.length`, histseg
length/index/values 0 or 255, any-match iff exists matching lane); `a64Bitreduce_laws` (empty 0,
singleton `ux`, bound, concrete `[1,2,4]` OR/AND/XOR `7/0/7`).

**armv.x (3):** `armvDspQadd16_laws` (length 2, signed 16-bit bounds, `halfword` independence,
non-exchange add commutativity, lane readbacks); `armvDspQadd8_laws` (length `min 4 ...`, indexed
clamp formula, signed 8-bit bounds, add commutativity); `armvDspSmuad_laws` (low-32 bound, mode 1
formula, non-1 formula, mode 0/1 symmetry in `a`/`b`).

**powerpc.x / powerpc64.x (4):** `ppcPack_laws` (length `a+b`, indexed source selection and lane
formula, outputs `< 2^(ppcWidth a / 2)`); `ppcUnpack_laws` (length `a.length/2`, indexed high/low
lane formula, outputs `< 2^(2*ppcWidth a)`); `ppcMergeEo_laws` (length `2*((n-par+1)/2)`, pair
readback including last-pair `b[p]` duplication); `ppcXxpermdi_laws` (length `2*half`, indexed
`sel < 2` / even-`sel` lane selection, `dm % 4 < 4`).

**s390x.x (5):** `s390VecSel_laws` (length, indexed mask choice, membership in `a` or `b`);
`s390VecPack_laws` (length, first-part even-`a` and second-part odd-`b` readback);
`s390VecPacks_laws` (packs/packsu lengths, signed and unsigned range bounds); `s390VecAvg_laws`
(length, indexed average, bound, idempotence `vec_avg a a = map ux`); `s390VecPopcnt_laws` (length,
indexed popcount, count `≤ s390LaneW a`).

**riscv32.x / riscv64.x (3):** `rv32KHalfSat_laws` (bounds, upper/lower saturation values
`32767`/`32768` for add and subtract, concrete signed examples incl. `kaddh 32768 0 = 32768`,
`ksubh 0 1 = 65535`); `rv32UkHalfSat_laws` (bounds, low/high clamp values 0/65535 for both ops,
concrete quirks incl. `ukaddh 65535 0 = 0`, `ukaddh 32767 1 = 32768`, `uksubh 0 32768 = 32768`);
`rv64HalfSat_laws` (riscv64 equals riscv32 for all four ops plus bounds).

**hexagonv.x (4):** `hxVdeale_laws` (length, first/second part readback); `hxVshuff_laws` (length,
merge identity, `even` independence, membership in `a`, first-pair swap for length ≥ 2);
`hxVsxtZxt_laws` (lo/hi lengths, indexed signed/zero-extended readback, bounds for both, wrapper
length 2 and indexed lo/hi pair); `hxVmux_laws` (length, indexed predicate selection, bound,
`vselect = vmux`).

**amdgpu.x (3):** `amdgpuPerm_laws` (selector `< 4`, result `< 2^32`, even/odd selector selection,
self-selection, concrete selector examples); `amdgpuPerlane_laws` (bounds for XOR/var/64/update/
ds wrappers, XOR commutativity, XOR self-cancellation `ux(old)`, swap pair projections and double
swap); `amdgpuWave_laws` (size length, in-workgroup `< 16` and equals `wave_id % 16`, division by
larger wave size 0, multiple-of-wave-size identity, zero wave size gives 0).

## Key laws

- **Bounds:** every width-masking model returns `< 2^w` (`archAvgU`, `loongvSplatLanes`,
  `loongvMaskResult`, `x86HGet`-derived lanes `< 65536`, `x86VecBytes` `< 256`, `x86BytesDwords`
  `< 2^32`, `a64Vzip`/`Vuzp` `< 2^w`, `armvDspQadd16/8` signed ranges, `ppcPack`/`ppcUnpack`,
  `s390VecPacks` signed/unsigned ranges, `s390VecPopcnt ≤ laneW`, `rv32/64` `< 65536`,
  `hxVsxtZxt` `< 2^dst_w`, `amdgpu` low-32 `< 2^32`).
- **Indexed readback:** all list-returning models give exact `getElem?` formulas at valid indices
  (`archKAvgU`, `archMergeI`, `loongvCastPad`, `loongvPickve`, `loongvInsgr2vr`, `x86IdxAt`,
  `x86Permutex`, `x86Cmerge`/`Czero`, `a64Vzip`/`Vuzp`, `ppcPack`/`Unpack`/`MergeEo`/`Xxpermdi`,
  `s390VecSel`/`Pack`/`Avg`/`Popcnt`, `hxVdeale`/`Vsxt`/`Vmux`, `amdgpuPerm`).
- **Identities/roundtrips:** `archMergeI v k v = v` and `merge [] = zerom`; `loongvInsertHalf`
  roundtrips both halves for even length; `aarch64` `vtrn1 = vuzp1`, `vtrn2 = vuzp2`;
  `s390VecAvg` idempotence and `vec_packsu = map max0 ∘ vec_packs` (definitional model relation);
  `riscv64` equals `riscv32` halfword saturation; `hexagonv` `vselect = vmux`, `vshuff` merge
  identity / first-pair swap; `amdgpu` `perlane XOR` commutativity/self-cancel and swap involution;
  `amdgpu` division laws (`workitem < wave_size → 0`, `(workitem*wave_size)/wave_size = workitem`).
- **Saturation and quirks captured honestly:** `x86half` hget packed-branch fallthrough, `aarch64`
  `vzip2` reading `b[i]` and `bitreduce [] = 0` for AND, `loongv` high-half odd-length trim and
  `q_replve0` ignoring a trailing odd lane, `armv` `halfword` ignored, `powerpc` `merge_eo` last
  `b[p]` duplication and `arch.sx` `w ≥ 64` identity, `s390` signed-input unsigned clamps,
  `riscv` `ukaddh`/`uksubh` signed-input quirk, `hexagonv` `vshuff` `even` ignored, `amdgpu`
  permlane ignores extra arguments and swap/truncation bodies.
- **Predicates/soundness:** `a64Compact` length equals true count and outputs map back into `a`;
  `a64Clast` returns fallback or a masked `a` lane (bounded when fallback bounded); `a64Histseg`
  lanes are 0/255 and `a64AnyMatch` iff a matching lane exists; `hxVshuff` output membership in `a`.

## Gaps / simplifications (honest)

Coverage is deliberately partial; each source file contains hundreds to thousands of functions and
only the listed pure helper families are modelled:

- **`arch.x` (5682 functions, 26709 lines):** only 6 source functions (plus core `arch_ux`/`arch_sx`
  support) out of 5682 are added here. Unmodelled: most `arch_e_*`/`arch_k_*` element/vector
  arithmetic and compare families, float conversion/arithmetic (`f32`, `f_*`, `k_*_f`, `pmin/pmax`),
  memory/GATHER/SCATTER, x86 intrinsic wrappers (~2681), other `r2_*` conversions/merges, saturating
  64-bit signed variants, and CPU detection.
- **`loongv.x` (1635 functions, 7224 lines):** only 9 source functions (plus `zeros_i` support).
  Unmodelled: q-lane arithmetic (`q_add_pair`/`q_mul64`/`q_replve*` beyond q_replve0), float lane
  ops/f16 conversion, permutations (`perm_pair`, `shuf_b`, `shuf4i`, `extrins`, `perm_imm`,
  `ext2xv`, `repl_lane`, `pickve2gr`, `insve0`, `repli`), widening/narrowing engines, memory
  load/store, and most LSX/LASX instruction wrappers (earlier ledgers cover scalar lanes, i_bin/
  i_un/i_imm/i_shift, repeat_*, vldi, i_tern, bitsel).
- **`x86half.x` (1453 functions, 7978 lines):** only 8 source functions are added (plus support
  `lane16`/`hget`/`list_i`). Unmodelled: string compare families (`str_mask`, `str_index`,
  `str_maskvec`, `str_null_flag`, `str_elem/nullpos`), AES S-box/key expansion/encrypt/decrypt
  (external `arch.r2_aes_sbox`), fixup/vector keylock, binary16/bfloat16 conversion and arithmetic,
  AMX tile operations/config load/store, most SIMD/AVX/AMX wrappers, memory/system wrappers. The
  AES round-constant table in ExtMop is not duplicated.
- **`aarch64.x` (342 functions, 3291 lines):** only 12 source functions are added. Unmodelled:
  float/crypto/SHA/SM4, coprime/crc (earlier ledgers), memory/load-store lanes, SVE predicates
  beyond earlier, gather/scatter, saturating narrow/shift variants, `clz/cls/cnt`, table-multi,
  p128, etc.
- **`armv.x` (167 functions, 1070 lines):** only `dsp_qadd16`, `dsp_qadd8`, `dsp_smuad` are added;
  other DSP multiplies/add/sub/saturation pairs (`smul`, `smla`, `smusd`, `sadd16/8`, `qsub`,
  `qdbl`), vector arithmetic/shifts/widen/narrow, AES/SHA, loads/stores, float wrappers remain
  unmodelled (many are delegation wrappers whose targets are not modelled here).
- **`powerpc.x` / `powerpc64.x` (144 functions each):** 5 source functions each are covered by
  contracts on `powerpc.x`; the byte-identical `powerpc64.x` duplicates are not separately
  theoremized. Unmodelled: `vec_perm`, `vec_sel`, `vec_sld`/sld_bytes, shift_bytes/
  shift_var_byte, generic `i2`/`gbin`/`gun` dispatch, float conversions, FP/VSX/AltiVec wrappers,
  pack_cc/compare aggregates, splats, lane memory helpers.
- **`s390x.x` (231 functions, 2063 lines):** 6 generic functions plus `lane_w`/`iop`/`iunop`/
  `bin`/`un` dispatch support are modelled. Unmodelled: `vec_packs_cc`/`packsu_cc`, `vec_perm`,
  `vec_sld`/sldw/sldb, `vec_unpackh/l`, `vec_mergeh/l`, compare/aggregate families, `fop`/float
  select, string search/GF/checksum, many vector instruction wrappers; generic `<T>` functions
  are instantiated at `Nat`/`Int` only, and float/F16 payload behaviour is not modelled.
- **`riscv32.x` / `riscv64.x` (183/185 functions):** only 4 scalar saturating halfword helpers each
  are added; packed SIMD arithmetic/rounding/compares, carry-less multiply, AES/SHA/SM3/SM4,
  `xperm4/8`, `zip/unzip`, memory/CSR/hypervisor wrappers, and `swap8` in riscv64 remain
  unmodelled (earlier ledgers cover clz/clrs/pkbt/sunpkd/pbsad/orc_b, mask/lane/put/lanes_count,
  sat_shift, swap16/swap8/swap64-loops).
- **`hexagonv.x` (330 functions, 3821 lines):** only 6 list-level helpers (`vdeale`, `vshuff`,
  `vsxt`, `vzxt`, `vmux`, `vselect` alias) are added. Unmodelled: scalar bit scans (`clz`, `clo`,
  `clb`, `ctz`, `cto`, `swiz`, `revbits`), scalar arithmetic/multiply families, predicates and Q
  registers beyond earlier ledgers, `vbin`/`vun`/`vload`/`vsat`/`vpack`/`vunpack`/`vdeal`/`vprefixsum`/
  `vandp`/`vcond_add`, float ops, memory; earlier ledgers cover hi/lo/combine/packhl/shift/
  accumulate/extract, predicates, HVX bitwise, pairs, q_bin/not, p_lanes/p_pack, etc.
- **`nvptx.x` (204 lines, 32 functions):** no new theorems are claimed here. ExtMop Section 7
  already models `nvptx_f16x2_make/lo/hi`, block/grid/thread defaults, `nvptx_malloc`, trap and
  assertion. The remaining functions (`nvptx_f16_round`, `f16_from_bits`, `f16_to_bits`, and
  `f16x2_add/sub/mul/fma/neg/min/max/min_nan/max_nan`) depend on IEEE binary16 floating-point
  conversions/arithmetic (`math.pow`, `round_ties_even`, `math.NAN`/`inf`), which are outside a
  core-`Init` `Nat`/`Int` model; `syncthreads`/`free` are fence/event side-effect wrappers. This is
  the explicit reason for zero new nvptx families.
- **`amdgpu.x` (176 lines, 53 functions):** 14 functions are modelled. ExtMop Section 4 already
  covers ballot/inverse-ballot, mbcnt, wave reductions/folds, permute/writelane-u32, wave/barrier
  state; remaining unmodelled here: `wave_reduce_umax/umin`, `readlane_u64`/`writelane_u64`,
  barrier/sleep/sethalt/endpgm side-effect wrappers, `permlane*_var` selector semantics beyond
  identity, and float/math helpers. Generic/default/side-effect behaviors and barriers are not
  modelled.
- **Cross-cutting:** all values are nonnegative `Nat` low-bit patterns unless explicitly `Int`;
  negative X integers, two's-complement 64-bit host representations, negative shifts, X signed
  overflow, memory aliasing/GC, traps/panics (runtime `exit(1)`), hardware/FFI state, concurrency,
  and target dispatch are not modelled. Out-of-range lane reads use `getD _ 0` (or explicit guards);
  several source loops with unguarded indexing are only modelled on their totalized versions.
  Theorems bundle related clauses; no theorem claims completeness of any source file. `decide` is
  used for closed concrete arithmetic/examples only; no `native_decide`, `sorry`, `admit`, or custom
  axioms occur in the Lean file.
