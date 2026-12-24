# Proof Ledger: StdlibArchMoreD

**File:** `formal/XDesign/StdlibArchMoreD.lean`
**Namespace:** `XDesign.Stdlib.ArchMoreD`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibArchMoreD.lean
```
**Check result:** exit 0, empty compiler output (no errors, no warnings).
**Checks:** 40 `theorem` declarations (all top-level, all unique); no `sorry`, `admit`, custom `axiom`, or `native_decide`; no `List.set` and no `split_ifs` (condition splits use `by_cases` with `ite_eq_left`/`ite_eq_right`, definitional `match` reduction on `Bool`/`Nat` constructors, and `omega`/`decide` for arithmetic; `decide` is used only for concrete arithmetic facts/examples). UTF-8 without BOM, LF line endings, trailing newline. `#print axioms` on five representative theorems (`rcModel_spec`, `rshiftRound_rc0_ties_even`, `fpclassOne_upper_bits_ignored`, `hxBitMod_toggle_twice`, `vQmask_laws`) each reports `[propext, Classical.choice, Quot.sound]` — subsets of the allowed `[propext, Classical.choice, Quot.sound]`; no `sorryAx` or user axioms occur.

`formal/XDesign.lean`, `formal/README.md`, existing ledgers, and all existing Lean
modules were left unchanged (this file is standalone with `import Init`).

## Relationship to earlier arch proofs

`formal/XDesign/StdlibExtMop.lean` (`ProofLedgerExtMop.md`) models isolated
families from `hexagonv.x` (Section 10: `hi`, `lo`, `combine_r`, `combine_w`,
`part_hi/lo`, `packhl`, shift reduction, accumulator and bit-extract helpers)
and other arch targets.  `formal/XDesign/StdlibArchMore.lean`
(`ProofLedgerArchMore.md`) covers `aarch64.x`, `armv.x`, `powerpc.x`,
`powerpc64.x`, and `s390x.x`; `formal/XDesign/StdlibArchMoreB.lean`
(`ProofLedgerArchMoreB.md`) covers `riscv32.x`/`riscv64.x`,
`archmisc.x`, `loongarch32.x`, `mips.x`/`mips64.x`, and in `hexagonv.x` the
predicate-byte byte ops (`p_not/p_and/p_or/p_xor/p_all8/p_any8/p_tstbit/pbit`),
scalar popcount/parity, HVX `vand`/`vxor`/`vsplat`/`vzero`/`vnot`, pair
flatten/split, Q-list `q_bin`/`q_not`, and `mask_range`.

This file deliberately picks **different** families:

- `x86half.x` was not modelled in any earlier `Stdlib*.lean` file; the 16
  selected helpers (rounding-control, f16 tiny/overflow, `rshift_round`,
  `fpclass_one`, `word64_u16`, `bit64`, string width/`parity8`/`hsplat`/
  `absdiff_i`, AMX tile byte/u16/u32 accessors, and `list_i`) are new.
- `hexagonv.x` families added here are `bit_mod`, `cmp_r`,
  `half_equals_imm`/`p_equals_r`, `q_vsetq`, `q_vand`, `v_qmask`, `vadd_clb`,
  `vpopcount_v`, `p_lanes`/`p_pack`, `p_tlbmatch`, and `p_vcmp_any`; these are
  distinct from the ExtMop Section 10 and ArchMoreB families listed above.
- Supporting models (`maskW`, `uxW`, `hasBit`, `popAux`, `u32_split16`, etc.)
  are local to this file so it stays `Init`-only; they are not imported from
  the earlier modules.

## Source under proof

All source paths are relative to the repository root.  Counts are from
`grep -c '^function '`.

| Source file | Lines | Functions | Modelled source functions (start line) |
| --- | ---: | ---: | --- |
| `stdlib/ext/arch/x86half.x` | 7978 | 1453 | `x86half_rc` 113; `x86half_f2h_tiny` 146; `x86half_f2h_ovf` 156; `x86half_rshift_round` 171; `x86half_list_i` 389; `x86half_fpclass_one` 589; `x86half_hsplat` 705; `x86half_word64_u16` 843; `x86half_parity8` 1618; `x86half_absdiff_i` 1651; `x86half_str_n` 1697; `x86half_str_width` 1717; `x86half_tile_byte` 2523; `x86half_tile_u16` 2528; `x86half_tile_u32` 2532; `x86half_bit64` 3341 |
| `stdlib/ext/arch/hexagonv.x` | 3821 | 330 | `hexagonv_p_lanes` 1062; `hexagonv_p_pack` 1084; `hexagonv_vpopcount_v` 2051; `hexagonv_bit_mod` 2472; `hexagonv_cmp_r` 2494; `hexagonv_half_equals_imm` 2510; `hexagonv_p_equals_r` 2514; `hexagonv_p_vcmp_any` 2846; `hexagonv_p_tlbmatch` 2958; `hexagonv_q_vand` 3077; `hexagonv_q_vsetq` 3092; `hexagonv_v_qmask` 3124; `hexagonv_vadd_clb` 3175 |

Detailed source locations (definition start–end lines in the current source):

### `x86half.x` (16 source functions)

- Rounding-control selector: `x86half_rc` (`x86half.x:113-118`).
- Binary16 tiny/overflow encoders used by `x86half_f2h_bits` (`:194-238`,
  float conversion path itself not modelled): `x86half_f2h_tiny`
  (`:146-154`), `x86half_f2h_ovf` (`:156-169`), and the shifting/rounding
  helper `x86half_rshift_round` (`:171-190`).
- Class predicate: `x86half_fpclass_one` (`:589-612`).
- Packed lane/word helpers: `x86half_hsplat` (`:705-714`),
  `x86half_word64_u16` (`:843-847`), `x86half_bit64` (`:3341-3345`).
- String/byte/bit helpers: `x86half_str_n` (`:1697-1700`),
  `x86half_str_width` (`:1717-1720`), `x86half_parity8` (`:1618-1620`),
  `x86half_absdiff_i` (`:1651-1654`), `x86half_list_i` (`:389-392`, support
  for tile access).
- AMX tile byte accessors: `x86half_tile_byte` (`:2523-2526`),
  `x86half_tile_u16` (`:2528-2530`), `x86half_tile_u32` (`:2532-2537`).

### `hexagonv.x` (13 source functions)

- Predicate/bit helpers: `hexagonv_bit_mod` (`hexagonv.x:2472-2484`),
  `hexagonv_cmp_r` (`:2494-2503`), `hexagonv_half_equals_imm` (`:2510-2513`),
  `hexagonv_p_equals_r` (`:2514-2516`), `hexagonv_p_vcmp_any`
  (`:2846-2858`), `hexagonv_p_tlbmatch` (`:2958-2964`).
- Q predicate construction/filter: `hexagonv_q_vsetq` (`:3092-3104`),
  `hexagonv_q_vand` (`:3077-3091`), `hexagonv_v_qmask` (`:3124-3140`).
- Lane arithmetic/count/packing: `hexagonv_vadd_clb` (`:3175-3184`),
  `hexagonv_vpopcount_v` (`:2051-2066`), `hexagonv_p_lanes`
  (`:1062-1083`), `hexagonv_p_pack` (`:1084-1100`).

## Model conventions and assumptions

- Shared bit helpers: `maskW w := 2^w - 1` models `bits.mask(w)`;
  `uxW v w := v % 2^w` models `arch.ux(v, w)`; `bitAt v k := (v / 2^k) % 2`
  and `hasBit v k := decide (bitAt v k = 1)`.  All lane/register values are
  `Nat` bit patterns unless stated (`Int` for `bit64` positions and `sx32`).
- **`x86half_rc`:** source reads `_runtime_x86_get_mxcsr()` when `imm & 4 != 0`
  and otherwise returns `imm & 3`.  `rcModel mxcsr imm` abstracts the runtime
  read as an explicit `mxcsr : Nat` parameter: `(imm / 4) % 2 = 1` selects
  `(mxcsr / 2^13) % 4`, otherwise `imm % 4`.  The runtime side effect, shadow
  `X86HALF_MXCSR` write, and `_runtime_x86_*` calls are not modelled.
- **f16 tiny/overflow:** `f2hTiny sign rc` and `f2hOvf sign rc` use
  `sign * 32768 + low` for the source's `(sign << 15) | low`; this equals the
  OR when `sign < 2` and `low < 32768`, and the `sign < 2` hypothesis is
  explicit in the bound/sign theorems.  `rc` values 0/1/2/3 follow the source
  branch order (nearest-even/floor/ceil/truncate); other `rc` values fall into
  the default finite/truncate branch as in the source.  The sign bit in real
  calls is `(bits >> 15) & 1`.
- **`x86half_rshift_round`:** `rshiftQ sig shift := uxW sig 64 / 2^shift`,
  `rshiftRem sig shift := uxW sig 64 - rshiftQ sig shift * 2^shift`.  The
  source computes `q = arch.ushr(sig, shift, 64)` and `rem = sig - (q << shift)`
  on the original X integer; the two agree for the intended nonnegative
  sig<2^64 (significands are <2^53).  The model treats the low-64 pattern and
  only nonnegative `shift : Nat`; `shift = 0` corresponds to source
  `shift <= 0` (negative shifts are not modelled).  `rshiftInc` selects the
  five source branches; `rshiftRound` returns `sig` for `shift = 0`, otherwise
  `q` or `q + 1`.
- **`x86half_fpclass_one`:** a `Bool`-valued model over the 16-bit pattern
  `h % 65536` with fields `s = b/32768`, `e = (b/1024)%32`, `f = b%1024`;
  the eight class flags are tested against `hasBit imm 0..7`, matching the
  source's `(imm & 1/2/4/.../128)` tests.  Bits 8 and above of `imm` are
  ignored (`imm + 256*k` invariance).  Values outside 16 bits are reduced by
  `% 65536` as in the source.
- **`x86half_word64_u16`:** source ORs four disjoint 16-bit fields; the model
  uses the weighted sum
  `l0%65536 + (l1%65536)*65536 + (l2%65536)*2^32 + (l3%65536)*2^48`.
  Disjointness makes sum and OR equal; the lane theorems prove the sum's exact
  16-bit lane decomposition.
- **`x86half_bit64`:** `pos : Int`; `pos < 0` or `pos >= 64` returns `0`; else
  `(uxW lo 32 / 2^pos.toNat) % 2` for `pos < 32` and
  `(uxW hi 32 / 2^(pos - 32).toNat) % 2` otherwise.  `lo`/`hi` are `Nat`
  low-32 bit patterns; signed X integer shift behavior is not modelled.
- **`x86half_str_n` / `str_width`:** `strN imm = 8` when `imm % 2 = 1`, else
  16; `strWidth imm = 8` when `imm % 2 = 0`, else 16 (the source definitions
  are opposite tests on bit 0).  `x86half_str_sval`, `str_elem`, `str_mask`,
  etc. are not modelled here.
- **`x86half_parity8`:** source calls `bits.count_ones_width(x & 255, 8) & 1`.
  `popAux x n` is the structural LSB-first popcount of `n` bits; `parity8 x`
  is `popAux (uxW x 8) 8 % 2`.  The same `popAux` is reused for
  `vPopcount` below (model abstraction of the scalar/vector bit-count loops).
- **`x86half_hsplat`:** `List.replicate n (uxW bits 16)` models the push loop
  for `n : Nat`; negative `n` (not possible in the model) is not modelled.
- **`x86half_absdiff_i`:** `if a ≥ b then a - b else b - a` over `Nat`;
  source X integer comparison/division-like behavior on negative inputs is not
  modelled.
- **AMX tile accessors:** `row`, `col` are `Nat` coordinates; `tileByte` checks
  `row < 16 ∧ col < 64` and indexes `row * 64 + col` through `listI`
  (`v[i]?` with fallback 0) then masks `% 256`.  Source's negative-row/col
  guards are represented by the `Nat` domain (negative coordinates not
  modelled) and out-of-range `row >= 16` or `col >= 64` returns 0.
  `tileU16` is `b0 + b1*256` and `tileU32` is the weighted byte sum
  `b0 + b1*256 + b2*65536 + b3*16777216` modulo `2^32`; the source uses
  bitwise OR and `& 4294967295`, equal to the sum because each byte is
  `< 256` and fields disjoint.  `tile_set_byte`, `tile_set_u32`, and
  `tile_zero_data` are not modelled.
- **`hexagonv_bit_mod`:** `wOf is64 = if is64 then 64 else 32`;
  `idx = bit % wOf` models `bit & (31|63)`; `x = uxW a wOf`; the match on
  `kind` (`0` set `x ||| 2^idx`, `1` clear `x &&& (maskW wOf ^^^ 2^idx)`,
  otherwise toggle `x ^^^ 2^idx`) models the source's branches; the final
  `% 2^32` models the low 32 bits of `hexagonv_s32(r)` (the source returns a
  signed 32-bit integer).  The source's two's-complement `~` mask for clearing
  is represented by the `w`-bit `maskW` complement (equal on nonnegative
  `x < 2^w`).
- **`hexagonv_cmp_r`:** `sx32 v` is the signed 32-bit `Int` interpretation of
  `v % 2^32`; `hxCmpCond` selects equality on raw patterns for `kind = 0` and
  signed 32-bit `>` otherwise; `hxCmpR` selects `imm` or `b` via `isImm`,
  optionally complements via `notFlag`, and returns `1`/`0`.  Equality is on
  `Nat` bit patterns (matches X integer equality for nonnegative patterns).
- **`hexagonv_half_equals_imm`:** low branch is `imm % 65536`; high branch is
  the low-32 bit pattern of `s32((imm & 0xffff) << 16)`, i.e.
  `uxW ((imm % 65536) * 65536) 32`.
- **`hexagonv_p_equals_r`:** modelled as `rs % 256`; the `is_pair` and
  `imm_mode` parameters are unused in the source and in the model.
- **`hexagonv_q_vsetq`:** `base = uxW rt 32 % 128` models
  `arch.ux(rt, 32) & 0x7f`; `cnt = base * 2` when `doubled` else `base`;
  `lim = Nat.min cnt n`.  `qVsetq` is the length-`n` leading-`true` prefix
  `i < lim`, generated by a structurally recursive helper.
- **`hexagonv_q_vand`:** per-lane `p = decide ((uxW x laneW &&& uxW rt laneW)
  ≠ 0)`; `useAcc` ORs the corresponding `acc` entry when present (shorter
  `acc` falls back to `p`); when `useAcc = false` the wrapper passes an empty
  accumulator so `acc` is ignored.  Result length follows `v.length`.
- **`hexagonv_v_qmask`:** recursive over `v`; predicate defaults to `false`
  when `pred` is shorter, is complemented when `inv = true`; accumulator
  entries are masked with `maskW laneW` and ORed when `useAcc`; each output
  lane is reduced `uxW _ laneW`.  `v_qmask_r` is not separately modelled.
- **`hexagonv_vadd_clb`:** lane-wise modular addition on the shorter of the
  two lists: `uxW (uxW x w + uxW y w) w`; length is `min` of list lengths.
- **`hexagonv_vpopcount_v`:** `v.map (fun x => popAux (uxW x laneW) laneW %
  2^laneW)`; `popAux` counts the `laneW` low bits of the masked lane and the
  final `% 2^laneW` models `& bits.mask(lane_w)`.  The theorem about
  `popAux (2^k) w = 1` is the vector bit-count building block.
- **`hexagonv_p_lanes` / `p_pack`:** `pLanesElem` mirrors the source branch
  structure: `laneW = 8`, `laneW = 16`, otherwise 32-bit lanes (with `is64`
  selecting `uxW a 32` for `i = 0` and `uxW (a/2^32) 32` otherwise), then the
  final source mask `uxW _ laneW`.  `pLanes` produces
  `nbytes * 8 / laneW` lanes (`nbytes = 8` if `is64` else `4`); `laneW = 0`
  is undefined/not used.  `pPack` sums `uxW x laneW * 2^(i*laneW)` for each
  lane in order (disjoint fields equal the source's bitwise OR) and reduces
  modulo `2^32` (not64) or `2^64` (is64).  The roundtrip law is proved for
  the 32-bit 16-lane case (plus explicit two-lane pair); 64-bit and 8/32-bit
  roundtrips are not separately proved.
- **`hexagonv_p_tlbmatch`:** `vpn64 a = (uxW a 64 / 2^12) % 2^20` and
  `vpn32 a = (uxW a 32 / 2^12) % 2^20` model the `& 0xfffff` page-number
  fields; `pTlbmatch` returns `1` iff equal, else `0`.
- **`hexagonv_p_vcmp_any`:** `byteAt8 v i = (uxW v 64 / 2^(8*i)) % 256`;
  `byteEqAny a b n` ORs equality over `n` bytes; the model returns `1`/`0`,
  complemented to `1 - m` when `notFlag = true` (matching `m = 1 - m`).

## Theorem list (40)

**x86half.x — rounding-control extraction (2):** `rcModel_lt4`, `rcModel_spec`.

**x86half.x — f16 tiny/overflow encoders (4):** `f2hTiny_lt`, `f2hTiny_spec`,
`f2hOvf_lt_sign`, `f2hOvf_inf_iff`.

**x86half.x — `rshift_round` (4):** `rshiftRound_nonpos`,
`rshiftRound_bounds`, `rshiftRound_rc3`, `rshiftRound_rc0_ties_even`.

**x86half.x — `fpclass_one` (4):** `fpclassOne_imm0`,
`fpclassOne_upper_bits_ignored`, `fpclassOne_zero_iff`,
`fpclassOne_examples`.

**x86half.x — word packing and `bit64` (4):** `word64U16_lt`,
`word64U16_lanes`, `bit64_lt2`, `bit64_spec`.

**x86half.x — string width, parity, splat, absdiff (4):** `strN_width_laws`,
`parity8_laws`, `hsplat_laws`, `absdiffI_laws`.

**x86half.x — AMX tile byte accessors (2):** `tileByte_laws`,
`tileU16_U32_laws`.

**hexagonv.x — `bit_mod` (4):** `hxBitMod_lt32`, `hxBitMod_spec`,
`hxBitMod_toggle_twice`, `hxBitMod_idempotent`.

**hexagonv.x — compare / immediate helpers (3):** `hxCmpR_laws`,
`hxHalfEqualsImm_laws`, `hxPEqualsR_laws`.

**hexagonv.x — Q predicate construction/filter (3):** `qVsetq_laws`,
`qVand_laws`, `vQmask_laws`.

**hexagonv.x — modular lane add (1):** `vaddClb_laws`.

**hexagonv.x — vector popcount (1):** `vPopcount_laws`.

**hexagonv.x — `p_lanes` / `p_pack` packing (2):** `u32_split16`,
`pLanes_pPack_laws`.

**hexagonv.x — TLB match / any-byte compare (2):** `pTlbmatch_laws`,
`pVcmpAny_laws`.

Counts by group: x86half 2+4+4+4+4+4+2 = 24; hexagonv
4+3+3+1+1+2+2 = 16; total 40.

## Key laws

- **Rounding control:** `rcModel_lt4` bounds the selected mode below 4;
  `rcModel_spec` proves the two branches: bit 2 clear returns `imm % 4`, bit 2
  set returns `(mxcsr / 2^13) % 4`.
- **f16 tiny/overflow:** `f2hTiny_lt` bounds tiny encodings by 65536 under
  `sign < 2`; `f2hTiny_spec` pins all branch values (`rc=1,sign=1 → 32769`,
  `rc=2,sign=0 → 1`, defaults `sign*32768`, including `rc=0/3`).  For overflow,
  `f2hOvf_lt_sign` proves the result is 16-bit and preserves the sign in bit
  15; `f2hOvf_inf_iff` characterises the infinity encoding (`low 15 bits =
  31744`) exactly by `rc = 0 ∨ (rc = 1 ∧ sign = 1) ∨ (rc = 2 ∧ sign = 0)` and
  shows `rc = 3` gives the max-finite residue `31743`.
- **`rshift_round`:** `rshiftRound_nonpos` gives identity for `shift = 0`
  (source `shift <= 0`); `rshiftRound_bounds` shows the result is exactly `q`
  or `q + 1` and lies in `[q, q + 1]`; `rshiftRound_rc3` proves truncation is
  `q`; `rshiftRound_rc0_ties_even` proves all three nearest-even cases:
  exact half-tie gives `q + q % 2` (odd quotient rounds up, even stays), below
  half gives `q`, above half gives `q + 1`.
- **`fpclass_one`:** `fpclassOne_imm0` is always false; `fpclassOne_upper_bits_ignored`
  proves the predicate depends only on `imm` bits 0..7 (`imm + 256*k`
  invariance, via `2^8 = 2^j * 2^(8-j)`); `fpclassOne_zero_iff` shows input
  `h = 0` reduces the predicate exactly to predicate bit 1 (positive zero);
  `fpclassOne_examples` checks qNaN (`0x7E00`, bit 0), sNaN (`0x7D00`, bit 7),
  ±0 (bits 1/2), ±∞ (`0x7C00` bit 3, `0xFC00` bit 4), denormal (`0x0001`, bit
  5), and negative finite (`0xBC00`, bit 6, vs `0x3C00` false).
- **Word/lane packing and `bit64`:** `word64U16_lt` bounds the packed value by
  `2^64`; `word64U16_lanes` recovers all four 16-bit lanes by `% 65536` and
  `/ 65536, / 2^32, / 2^48`.  `bit64_lt2` gives the Boolean bound;
  `bit64_spec` gives the negative/out-of-range zero branches and the exact
  low-word (`pos < 32`) / high-word (`32 ≤ pos < 64`) bit formulas.
- **String/byte helpers:** `strN_width_laws` proves `strN` is 8 iff bit 0 is
  set and `strWidth` is 8 iff bit 0 is clear, so they are complementary widths
  summing to 24.  `parity8_laws` proves parity < 2, invariance under adding
  multiples of 256 (upper bits ignored), and checks `0→0, 1→1, 3→0, 7→1,
  255→0`.  `hsplat_laws` gives replicate length `n`, all elements equal to
  `uxW bits 16`, and all `< 2^16`.  `absdiffI_laws` proves symmetry, zero iff
  equal, `absdiff a a = 0`, and `absdiff a b ≤ max a b`.
- **AMX tile accessors:** `tileByte_laws` bounds tile bytes by 256, gives the
  in-bounds indexing formula (`t[idx] % 256`), the out-of-bounds list fallback
  `0`, and coordinate out-of-range `0`; `tileU16_U32_laws` proves `tileU16 <
  65536`, its low-byte and high-byte extraction (`% 256` and `/ 256`), and
  `tileU32 < 2^32` with exact extraction of all four bytes at shifts
  0/8/16/24 — a client-visible decomposition matching the little-endian byte
  builder.
- **Hexagon `bit_mod`:** `hxBitMod_lt32` bounds the signed-32 result pattern;
  `hxBitMod_spec` gives exact set, clear, and toggle formulas for both 32- and
  64-bit widths; `hxBitMod_toggle_twice` proves toggling the same bit twice is
  the identity on the low 32 bits; `hxBitMod_idempotent` proves repeated set
  and repeated clear are idempotent.
- **Compare/immediate helpers:** `hxCmpR_laws` proves result ≤ 1, the
  `notFlag` complement law (`1 -` un-negated), the `kind = 0` equality
  characterisation `= 1 ↔ a = imm`, and that `isImm = true` makes the result
  independent of `b`.  `hxHalfEqualsImm_laws` gives the low-half branch and,
  for the high branch, `< 2^32`, low 16 bits zero, and `hi = imm % 65536`.
  `hxPEqualsR_laws` proves the result is `rs % 256` (< 256) and invariant
  under flipping `isPair`/`immMode`.
- **Q operations:** `qVsetq_laws` proves length `n`, the exact `get?` value
  `some (decide (i < lim))` for `i < n`, and that `rt = 0` yields all-false.
  `qVand_laws` proves both list lengths, that `useAcc = false` ignores `acc`,
  the exact head recurrences (including optional `acc` OR), and that `rt = 0`
  with no accumulator yields all-false.  `vQmask_laws` proves length,
  element-wise `< 2^laneW`, identity when all predicates true (or all false
  with `inv = true`) with no accumulator, and all-zero when all predicates are
  false (`inv = false`).
- **Lane add and vector popcount:** `vaddClb_laws` proves length =
  `min`, lane bound `< 2^w`, commutativity, `[maskW w] + [1] = [0]` (modular
  overflow for `w ≥ 1`), and the singleton formula.  `vPopcount_laws` proves
  vector length, lane bound, `popAux 0 w = 0`, `popAux (2^k) w = 1` for
  `k < w`, zero-vector to zero-vector, and a single bit lane yields `[1]`.
- **`p_lanes`/`p_pack`:** `u32_split16` proves the 16-bit decomposition
  `uxW a 16 + (a/2^16 % 2^16) * 2^16 = uxW a 32`.  `pLanes_pPack_laws` proves
  `pLanes` length `nbytes*8/laneW`, lane bound `< 2^laneW`, that
  `pLanes a false 16 = [uxW a 16, uxW (a/2^16) 16]`, the 32-bit 16-lane
  roundtrip `pPack (pLanes a false 16) false 16 = uxW a 32`, the explicit
  two-lane roundtrip, and `pPack [] = 0`.
- **TLB / byte compare:** `pTlbmatch_laws` gives the 0/1 bound, `= 1 ↔`
  VPN-field equality, self-match, and invariance under adding multiples of
  `2^32` to either operand.  `pVcmpAny_laws` gives the 0/1 bound, the
  `notFlag` complement law, `= 1 ↔ ∃ i < 8, byteAt8 a i = byteAt8 b i`,
  symmetry in the two operands, and `pVcmpAny a a false = 1`,
  `pVcmpAny a a true = 0`.

## Gaps / simplifications (honest)

- **Coverage is selective, not whole-module.** The two sources contain 1453
  and 330 functions (1783 total); this file models 16 (`x86half.x`) and 13
  (`hexagonv.x`) source functions (~1.6% by function count), plus supporting
  helpers (`listI`, `popAux`, `u32_split16`, `sx32`, `wOf`, `vpn64`/`vpn32`,
  `byteAt8`).  Large families are untouched.
- **x86half.x unmodelled areas:** binary16/bfloat16 float conversions and
  arithmetic (`h2f`, `f2h_bits`, `f32_to_bf16_bits`, `hmin_bits`, `hmax_bits`,
  `hbin`, `hun`, `hfma3`, `hscalef`, `cmp_f`, FP8 decoders), vector
  conversions/permutes/compares/reductions, complex helpers, memory
  load/store widths, `write16`/`write32`, AES/key-locker/encodekey, AMX tile
  configuration, data-parallel `tile_dp`, `tile_load/store`, `set_byte`/
  `set_u32`, and the thousands of generated `mm*`/masked intrinsic wrappers.
  `x86half_rc` is modelled against an explicit `mxcsr` parameter, not the
  runtime primitive; `f2h_bits` itself (which calls the modelled
  tiny/overflow/rshift helpers) is not proved.
- **hexagonv.x unmodelled areas:** scalar wrapping/saturating arithmetic and
  min/max, shifts/rotates and rounds, `v_rr_bin`, `p_reduce`, `p_vshift`,
  `p_vsplat`, `p_extend`, `p_xaddsub`, `vcmp`/`vmux`/`vselect`/`vcond_add`,
  `vprefixsum`, vector clz/cl1/clb/normamt, `vdelta`, `vsplice`/`valign`,
  `vdeal`/`vshuff`/`vpack`/`vunpack`, gather/scatter/vmem/vlut, multiply/dot
  engines, floating-point families, `q_vmask_r`, `vadd_carry`, and `p_*`
  families not listed (including `p_bitsplit`, `p_tlbmatch`'s caller-side
  behavior is modelled only as the standalone helper).
- **Semantic models vs loop operational semantics:** `rshiftRound`,
  `qVsetq`, `qVand`, `vQmask`, `vaddClb`, `vPopcount`, `pVcmpAny`,
  `pLanes`/`pPack` are structural/recursive or arithmetic models of the source
  loops.  Their laws are proved about these models, not mechanically against
  an imperative while-loop semantics or against the runtime bit helpers
  (`arch.ushr`, `bits.mask`, etc.); `uxW`/`maskW` are the shared abstractions.
- **Numeric domains:** `rshiftRound` uses `uxW sig 64` and `Nat` nonnegative
  shifts; source negative shifts (`shift <= 0`) and arbitrary-size X integer
  `sig`/`rem` behavior beyond the 64-bit low pattern are outside the theorem
  domain.  `bit64` positions are `Int`, but `lo`/`hi` are `Nat` patterns;
  signed X shifts on negative integers are not modelled.  `hexagonv_cmp_r`'s
  signed comparison is modelled with `sx32` but the lemmas do not prove
  ordering properties of signed `>` (only equality, result bound, complement,
  and independence from `b` under `isImm`); `x86half_absdiff_i` similarly is a
  nonnegative `Nat` model.  `x86half_f2h_tiny`/`f2h_ovf` require `sign < 2` for
  the bit-layout laws (source sign is one bit).  `p_lanes` divides by `laneW`;
  `laneW = 0` is undefined, and the source's non-8/16 `lane_w` fallback to
  32-bit lanes is mirrored but roundtrip laws are proved only for the 16-bit
  lane width (32-bit vector and explicit pair), not 8-, 32-, or 64-bit lanes
  or 64-bit vectors.  `tileByte`/tile accessors use `Nat` row/col; negative
  coordinates are not modelled.  All `List.replicate`/length models assume
  nonnegative counts (`Nat`), so negative X integer loop bounds are not
  modelled.
- **Source quirks / partial laws:** `hexagonv_p_equals_r` ignores `is_pair`
  and `imm_mode` (captured by invariance laws); `pLanes` always uses 32-bit
  lanes for widths other than 8/16 and then masks to `lane_w` (modelled as
  written); `hxBitMod` returns the low 32 bits of the 64-bit operation for
  `is64 = true`, but the specific "high-bit index leaves low 32 unchanged"
  contract is not separately proved; `p_tlbmatch` compares only the 20 VPN
  bits at positions 12..31; `x86half_fpclass_one` general laws are limited to
  the zero input and imm periodicity (the full class-disjointness table is
  only checked on examples); `qVand`/`vQmask` accumulator edge cases (shorter
  accumulator, `useAcc` with mixed predicates) are encoded in the model and
  covered only by the stated identity/zero/recurrence laws, not by a complete
  per-lane theorem.  `vPopcount_laws` does not prove the masked result equals
  the unsigned popcount for all `laneW ≥ 1` (only the bound, zero, and
  single-bit cases).
- **Tactics:** no `List.set` and no `split_ifs`; condition splits use
  `by_cases` with `ite_eq_left`/`ite_eq_right`, definitional `match` reduction
  for concrete-valued `Bool`/`Nat` branches, and arithmetic uses `omega`;
  `decide` is used only for closed concrete facts/examples (never
  `native_decide`); there are no `sorry`, `admit`, or custom axioms.
