# Proof Ledger: StdlibArchMoreB

**File:** `formal/XDesign/StdlibArchMoreB.lean`
**Namespace:** `XDesign.Stdlib.ArchMoreB`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibArchMoreB.lean
```
**Check result:** exit 0, no errors, no warnings.
**Checks:** 47 `theorem` declarations (all top-level, all unique); no forbidden proof escapes or `List.set`/`split_ifs` constructs; UTF-8 without BOM, LF line endings, trailing newline. `#print axioms` on six representative theorems (`clzW_le`, `rvPbsad_comm`, `hxPand_not_self`, `memLoad32_store32`, `hxPairSplit_pairFlat`, `notify_spec`) each reports `[propext, Classical.choice, Quot.sound]` — subsets of the allowed `[propext, Classical.choice, Quot.sound]`; no `sorryAx` or user axioms occur.

## Relationship to earlier arch proofs

`formal/XDesign/StdlibExtMop.lean` (`ProofLedgerExtMop.md`) already models
selected families from the same arch files: `arch.x` (Section 1),
`archfeatures.x` (2), `mips.x`/`mips64.x` break panic contracts (3),
`amdgpu.x` (4), `archmisc.x` target predicates / lanes / `memNew`/`memGrow`/`memSize`
(5), `loongarch32.x` masked wrappers (6), `nvptx.x` (7), `aarch64.x` (8),
`armv.x` (9), `hexagonv.x` hi/lo/combine/packhl/shift/drain/accumulator/extract
(10), `riscv32.x` mask/lane/put/lanes_count/sat_shift_left (11),
`riscv64.x` mask/lane/put/xlen/lanes_count/sat_shift (12), and other arch targets
(13–15).  This file deliberately picks **different** function families so the
new theorems do not restate those results: riscv clz/clrs, pkbt16/pktb16,
sunpkd, pbsad, orc_b; hexagonv predicate-byte ops, popcount, lane-list bitwise
ops, pair flatten/split, predicate-list ops and mask_range; archmisc byte
load/store/wait64/notify contracts; loongarch32 remaining delegation wrappers;
and two code-irrelevance laws extending the existing MIPS break contracts.

## Source under proof

All sources are under `stdlib/ext/arch/` in the current checkout.

### `riscv32.x` (183 functions, 1500 lines) and `riscv64.x` (185 functions, 1497 lines)

Both files are structurally parallel (32-bit vs 64-bit XLEN), with the same
helper families; line numbers are the definition start lines in the current
source.

- Width constants: `riscv32_XLEN = 32`, `riscv32_XLEN_MASK = 4294967295`
  (`riscv32.x:17-20`); `riscv64_XLEN = 64`,
  `riscv64_XLEN_MASK = 0xffffffffffffffff` (`riscv64.x:17-20`).
- Leading-zero / leading-sign-bit lane scans:
  `riscv32_clz16` (`riscv32.x:297-313`), `riscv32_clz32` (`:314-330`),
  `riscv32_clz8` (`:331-347`); `riscv32_clrs16` (`:240-258`),
  `riscv32_clrs32` (`:259-277`), `riscv32_clrs8` (`:278-296`).
  `riscv64_clz16` (`riscv64.x:307-323`), `riscv64_clz32` (`:324-340`),
  `riscv64_clz8` (`:341-357`); `riscv64_clrs16` (`:250-268`),
  `riscv64_clrs32` (`:269-287`), `riscv64_clrs8` (`:288-306`).
- Pack-to-byte/halfword pack instructions: `riscv32_pkbt16` (`riscv32.x:630-643`),
  `riscv32_pktb16` (`:644-657`); `riscv64_pkbt16` (`riscv64.x:653-666`),
  `riscv64_pktb16` (`:667-680`).
- Signed/unsigned byte unpack families: `riscv32_sunpkd810` (`.x:1092-1107`),
  `820` (`:1108-1123`), `830` (`:1124-1139`), `831` (`:1140-1155`),
  `832` (`:1156-1171`); `riscv64_sunpkd810` (`riscv64.x:1109-1124`),
  `820` (`:1125-1140`), `830` (`:1141-1156`), `831` (`:1157-1172`),
  `832` (`:1173-1188`).
- Byte absolute-difference sums: `riscv32_pbsad` (`riscv32.x:606-617`),
  `riscv32_pbsada` (`:618-629`); `riscv64_pbsad` (`riscv64.x:629-640`),
  `riscv64_pbsada` (`:641-652`).
- Low-byte broadcast: `riscv32_orc_b` (`riscv32.x:595-601`),
  `riscv64_orc_b` (`riscv64.x:618-624`).

### `hexagonv.x` (330 functions, 3821 lines)

- Scalar predicate-byte helpers: `hexagonv_p_not` (`:906-908`),
  `hexagonv_p_and` (`:909-913`), `hexagonv_p_or` (`:914-918`),
  `hexagonv_p_xor` (`:919-921`), `hexagonv_p_all8` (`:922-925`),
  `hexagonv_p_any8` (`:926-929`), scalar compare helpers
  `hexagonv_p_cmp_scalar` (`:851-870`), `hexagonv_p_tstbit` (`:957-966`),
  `hexagonv_pbit` (`:847-850`).
- Bit counts: `hexagonv_popcount` (`:475-484`), `hexagonv_parity` (`:485-487`).
- HVX lane-list operations: `hexagonv_vand` (`:1633-1646`),
  `hexagonv_vxor` (`:1656-1664`), `hexagonv_vsplat` (`:1550-1552`),
  `hexagonv_vzero` (`:1544-1546`), `hexagonv_vnot` (`:1665-1667`, delegating
  to `hexagonv_vun` `:1613-1632`).
- Pair flatten/split: `hexagonv_pair_flat` (`:2991-3003`),
  `hexagonv_split_pair` (`:3004-3019`), and float analogues
  `hexagonv_pair_flat_f` (`:3020-3032`), `hexagonv_split_pair_f` (`:3033-3048`).
- Predicate-list (Q register) ops: `hexagonv_q_bin` (`:3052-3067`),
  `hexagonv_q_not` (`:3068-3076`).
- Range mask: `hexagonv_mask_range` (`:512-520`).

### `archmisc.x` (23 functions, 374 lines)

- Wasm wait result constants (`:30-33`), `record ArchMemory` (`:35-38`),
  `archmisc_memory_new` (`:59-71`), `archmisc_memory_size` (`:74-76`),
  `archmisc_memory_grow` (`:81-98`) — the latter three already have partial
  models in `ProofLedgerExtMop.md` Section 5 and are not duplicated here.
- Byte memory: `archmisc_memory_load32` (`:101-113`),
  `archmisc_memory_load64` (`:115-132`), `archmisc_memory_store32`
  (`:134-142`), `archmisc_memory_store64` (`:144-152`).
- Atomic wait/notify: `archmisc_memory_atomic_wait32` (`:192-261`, used via
  wait64), `archmisc_memory_atomic_wait64` (`:263-269`),
  `archmisc_memory_atomic_notify` (`:273-302`), wait slot helpers
  `archmisc_wait_slot` (`:156-174`), `archmisc_wait_slot_exists` (`:176-185`).

### `loongarch32.x` (23 functions, 50 lines)

Remaining delegated wrappers: `loongarch32_brk` (`:15`), `loongarch32_dbar`
(`:27`), `loongarch32_ibar` (`:28`), `loongarch32_iocsrrd_b/h/w` (`:33-35`),
`loongarch32_iocsrwr_h/w` (`:37-38`), and float reciprocal wrappers
`loongarch32_frecipe_s/d` (`:29-30`), `loongarch32_frsqrte_s/d` (`:31-32`,
unmodelled).  The masked wrappers `cpucfg` (`:21`), `csrrd` (`:22`), `csrwr`
(`:23`), `csrxchg` (`:24-26`), `syscall` (`:16-19`), `cacop` (`:20`),
`movfcsr2gr` (`:39`), `movgr2fcsr` (`:40`), `iocsrwr_b` (`:36`) and
`rdtimeh_w`/`rdtimel_w` (`:41-49`) are already in `ProofLedgerExtMop.md`
Section 6.

### `mips.x` (1 function) and `mips64.x` (1 function)

`mips_break_` (`mips.x:5-7`) and `mips64_break_` (`mips64.x:5-7`); both ignore
the optional `code` parameter and call `_runtime_fail` with a fixed message.
`ProofLedgerExtMop.md` Section 3 already proves always-error/never-ok for both;
this file adds only the distinct code-irrelevance law.

## Model conventions and assumptions

- Shared bit helpers: `maskW w := 2^w - 1` models `bits.mask(w)`, and
  `uxW v w := v % 2^w` models `arch.ux(v, w)`.  All bit patterns are `Nat`;
  signed interpretations/negative X integers, where not explicitly modelled,
  are outside the stated theorem hypotheses.
- **`clzW v w := clzAux (uxW v w) w`** scans from the most significant bit
  (structural recursion on `w`): `0` when the top bit is set, otherwise
  `1 +` scan of the remaining lower width, returning `w` for zero.
  `clrsW v w` forms `y = x ^^^ uxW (2*x) w` for `x = uxW v w` and returns
  `w - 1` when `y = 0` and `clzW y w` otherwise (the source inner loop scans
  the bits of `y` from bit `w-2` down; its result is this leading-zero count,
  or `w-1` for zero).  The models are parameterized by width and instantiate
  the 8/16/32 (and generic 64) lane forms of both files.
- **`pkbtChunk x y := (x % 65536) * 65536 + (y % 65536)`** models
  `(xh << 16) | yh` (disjoint fields).  `rv32Pkbt16 a b` is the source's
  low 32-bit chunk only because the source accumulates two 32-bit chunks and
  then truncates with `arch.ux(mut_r, 32)`; the upper 32-bit operand chunk is
  discarded.  `rv64Pkbt16` combines both chunks as in the source.
  `rv32Pktb16`/`rv64Pktb16` swap the operand roles (`pktb` puts `yh` high).
- **`sxByte16 b`** is the 16-bit pattern of sign-extending byte `b`: `b % 256`
  if `< 128`, else `b % 256 + 65280` (i.e. `ux(sx(byte, 8), 16)`).
  `sunpkdChunk a srcByte` packs `sxByte16 (byte 0)` in the low half and
  `sxByte16 (byte srcByte)` in the high half.  Source inspection shows
  `sunpkd810/820/830` all use `arch.ushr(x, 8 * 0, 64)` for `mut_lo` (so all
  three behave like `src = 0`), `831` uses byte 1 and `832` uses byte 2;
  `sunpkdChunk` exposes `src` in `{0,1,2}` and the 32/64-bit wrappers instantiate
  one or two 32-bit chunks.  This duplication is modelled as written, not
  corrected.
- **`byteAt v k := (v / 2^(8k)) % 256`**, `absDiff x y := if x ≥ y then x-y
  else y-x`, and `pbsadAux` sums 8 byte absolute differences.  The source
  `pbsad` loop reads 8 byte lanes from the X integer regardless of XLEN
  (`(a >> (8*k)) & 255`, `k < 8`), which is what the model captures.
  `pbsada`'s accumulator form is the immediate identity `t + pbsad` and is not
  given a separate definition/theorem here.
- **`orcB a := (uxW a 8) * 0x0101010101010101`** is the closed form of the
  four shift-or steps `b | b<<8`, then `| r<<16`, then `| r<<32` (each step
  replicates the low byte into additional bytes; `0x0101010101010101` is
  `1 + 2^8 + ... + 2^56`).  `orcB_low_byte` and `orcB_lt` prove the two
  observable contract properties.
- **Hexagon predicate bytes:** `hxPnot a = maskW 8 ^^^ uxW a 8` models
  `(~a) & 0xff`; `hxPand a b invB` computes `a &&&` (masked/complemented
  `b` low byte) matching `p_and`/`p_or` low-byte truncation semantics;
  `hxPxor a b = uxW (a ^^^ b) 8`; `hxPall8`/`hxPany8` return `255` or `0`;
  `hxPTstbit v bit neg` tests bit `bit % 32` of `uxW v 32` and complements the
  `0/1` result when `neg` is true (matching `p_tstbit`'s `pbit` return).
- **`hxPopcountAux x (w+1) := x % 2 + hxPopcountAux (x/2) w`** is the LSB-first
  sum of the `w` low bits, equivalent to the source loop
  `n += (x >> i) & 1` for `i < w`; `hxPopcount v w` starts from `uxW v w`.
  `hxParity` is defined in source as `popcount & 1` (not separately modelled).
- **HVX list models:** `hxVand`/`hxVxor` match the source's simultaneous
  `while i < a.length() and i < b.length()` with empty tail when either list
  runs out; `hxMaskFlag` chooses `maskW w ^^^ uxW x w` or `uxW x w` per `inv`
  flag.  `hxVsplat v n w = List.replicate n (uxW v w)` models
  `arch.splat_i(arch.ux(val, lane_w), n)`.  Result lanes are masked with
  `uxW _ w`.  `hxPairFlat` concatenates nested lists and `hxSplitPair` uses
  `List.take`/`List.drop` at `flat.length / 2`, matching the two source loops
  building `mut_lo` then `mut_hi`.  `hxQNot` negates elementwise; `hxQBin` uses
  `hxQBinOp` (`op 0` AND, `op 1` OR, otherwise boolean xor, with optional
  `invB` complement of the second operand) and truncates at the shorter list.
  `hxMaskRange` recursively ORs `2 ^ ((pos + n) % 32)` for `n < length`,
  matching `out |= 1 << ((pos + i) & 31)`, and the model returns the unsigned
  32-bit pattern corresponding to the source's `hexagonv_s32(out)`.
- **Archmisc memory:** a memory byte list is `List Nat`.  `getByte data i`
  returns `0` for `i < 0` or beyond the list end and `data[i] % 256` otherwise,
  matching the source's bounds checks and `& 255` masks; `putByte data i v`
  performs `setAtNat` at `i.toNat` when `0 ≤ i` (a no-op beyond the list end
  and for negative `i`), and `setAtNat` is a structural list replacement
  (not Lean's `List.set`).  `memLoad32` sums the four masked bytes weighted by
  `2^8, 2^16, 2^24` (source ORs the same disjoint shifted bytes, so OR equals
  sum); `memLoad64 data off := memLoad32 data off + memLoad32 data (off+4) * 2^32`
  factors the source's low/high halves.  `memStoreBytes` applies byte writes in
  ascending index order with `(val / 2^(8n)) % 256`, matching the source
  `store32` loop (callers pass values already masked to a byte).  All
  archmisc load/store theorems quantify over `val : Nat` (unsigned bit
  patterns); negative X integer two's-complement shift behavior is not modelled.
  `wait64Model` abstracts the shared wait32 call as a function parameter;
  `notifyModel` abstracts the wait-slot parked counter as `parked : Nat` and
  returns `0` for `count ≤ 0`, otherwise `min parked count.toNat`, matching
  the source's cap `if woke > count then woke = count` when the slot exists
  (absent slot corresponds to `parked = 0`).
- **Loongarch32 wrappers:** each remaining wrapper is modelled as delegation to
  an abstract `loongv` function (`f : Nat → Unit` or `f : Nat → Nat`); the
  `iocsrwr` models swap `(addr, val)` to `f val addr` as the source does.
  `iocsrrd_*` are modelled as direct return of `f addr` (the source does not
  add a `arch.ux` mask for these three).
- **MIPS:** `mipsBreak`/`mips64Break` return `Except.error` with the exact
  source messages; the `code` argument is ignored (`_code`).

## Theorem list (47)

**riscv32.x / riscv64.x — clz / clrs scans (6):** `clzW_le`, `clzW_zero`,
`clzW_mask`, `clzW_examples`, `clrsW_bounds`, `clrsW_zero`.

**riscv32.x / riscv64.x — pkbt16 / pktb16 packing (4):** `pkbtChunk_low`,
`pkbtChunk_high`, `rv32Pkbt16_high_ignored`, `pkbt_pktb_swap`.

**riscv32.x / riscv64.x — sunpkd byte unpack (3):** `sunpkdChunk_lt`,
`sunpkdChunk_low`, `sunpkdChunk_high`.

**riscv32.x / riscv64.x — pbsad byte sum (3):** `rvPbsad_le`, `rvPbsad_comm`,
`rvPbsad_eq_zero_iff`.

**riscv32.x / riscv64.x — orc_b broadcast (2):** `orcB_lt`, `orcB_low_byte`.

**hexagonv.x — predicate-byte helpers (6):** `hxPnot_involutive`, `hxPand_self`,
`hxPand_not_self`, `hxPxor_self`, `hxPall_any_iff`, `hxPTstbit_spec`.

**hexagonv.x — popcount (3):** `hxPopcount_le`, `hxPopcount_zero`,
`hxPopcount_mask`.

**hexagonv.x — lane-list / splat ops (4):** `hxVand_length`, `hxVand_elem_lt`,
`hxVsplat_spec`, `hxVxor_self`.

**hexagonv.x — pair flatten / split roundtrip (1):** `hxPairSplit_pairFlat`.

**hexagonv.x — predicate-list ops (1):** `hxQ_laws`.

**hexagonv.x — mask_range (2):** `hxMaskRange_lt`, `hxMaskRange_small`.

**archmisc.x — byte access and load/store contracts (5):** `getByte_putByte`,
`memLoad32_lt`, `memLoad64_lt`, `memStore32_length`, `memLoad32_store32`.

**archmisc.x — atomic wait/notify contracts (2):** `wait64_spec`, `notify_spec`.

**loongarch32.x — remaining delegation wrappers (3):**
`la32_brk_barrier_delegate`, `la32_iocsrrd_delegate`, `la32_iocsrwr_hw_order`.

**mips.x / mips64.x — trap-code irrelevance (2):**
`mipsBreak_code_irrelevant`, `mips64Break_code_irrelevant`.

Counts by group: 6+4+3+3+2 = 18; 6+3+4+1+1+2 = 17; 5+2 = 7; 3; 2; total 47.

## Key laws

- **Leading-zero / sign-bit scans:** `clzW_le` bounds the scan by the width;
  `clzW_zero` gives `w` for all-zero input; `clzW_mask` gives `0` for all-ones
  `maskW w`; `clzW_examples` pins concrete 8/32/64-bit values (e.g.
  `clzW 0x00F00000 32 = 8`).  `clrsW_bounds` shows `clrsW` is at most `w - 1`
  for `w ≥ 1` (using a local nonzero leading-zero strictness lemma);
  `clrsW_zero` gives `w - 1` for the all-zero register.
- **pkbt16 packing:** `pkbtChunk_low` and `pkbtChunk_high` extract the exact
  low and high halfwords (`y % 65536` and `x % 65536`); for the 32-bit source
  `rv32Pkbt16_high_ignored` proves adding any multiple of `2^32` to either
  operand leaves the result unchanged (the second 32-bit chunk is discarded by
  the final 32-bit truncation); `pkbt_pktb_swap` proves both 32- and 64-bit
  `pktb16` equal `pkbt16` with operands swapped.
- **sunpkd unpack:** `sunpkdChunk_lt` bounds a chunk by `2^32`;
  `sunpkdChunk_low` shows the low half is the sign-extended byte 0; and
  `sunpkdChunk_high` shows the high half is the sign-extended byte at
  `srcByte` (`src=0` for the source's 810/820/830 group, `1` for 831, `2` for
  832).
- **pbsad:** `rvPbsad_le` bounds the sum by `8 * 255 = 2040`;
  `rvPbsad_comm` proves symmetry in the two operands; and
  `rvPbsad_eq_zero_iff` shows the sum is zero iff all 8 byte lanes agree.
- **orc_b:** `orcB_lt` bounds the broadcast below `2^64` (using
  `255 * 0x0101010101010101 = 2^64 - 1`); `orcB_low_byte` proves the low byte
  is exactly `a % 256`.
- **Hexagon predicate bytes:** `hxPnot_involutive` (double complement returns
  the low byte); `hxPand_self` (idempotence to low byte); `hxPand_not_self`
  (AND with complemented self annihilates to 0, via
  `Nat.and_xor_distrib_left`); `hxPxor_self` (self-xor is 0);
  `hxPall_any_iff` characterises the `255` test outputs in terms of `uxW a 8`;
  `hxPTstbit_spec` shows the negated and unnegated tests sum to `1` and the
  unnegated result is at most `1`.
- **Hexagon popcount:** `hxPopcount_le` (at most width), `hxPopcount_zero`
  (all-zero is 0), and `hxPopcount_mask` (all-ones `maskW w` counts `w`,
  proved by halving `2^(w+1)-1` to `maskW w`).
- **Hexagon lane lists:** `hxVand_length` and `hxQ_laws` (second conjunct)
  show the operation length is the minimum operand length; `hxVand_elem_lt`
  shows every output lane stays below `2^w`; `hxVsplat_spec` gives both the
  length `n` and that every lane equals `uxW v w`; `hxVxor_self` shows
  self-xor yields a zero-filled list of the original length; `hxQ_laws`
  (first conjunct) shows predicate-list complement is involutive.
- **Hexagon pair / masks:** `hxPairSplit_pairFlat` proves
  `split_pair (pair_flat [lo, hi]) = [lo, hi]` whenever the two halves have
  equal length; `hxMaskRange_lt` bounds the range mask below `2^32`;
  `hxMaskRange_small` gives the zero-length result `0` and one-length result
  `2^(pos % 32)`.
- **Archmisc byte memory:** `getByte_putByte` gives both the overwrite/read-back
  law (`v % 256` at the written nonnegative in-bounds index, unchanged
  elsewhere including negative indices) and length preservation;
  `memLoad32_lt` / `memLoad64_lt` bound loads by `2^32` / `2^64`;
  `memStore32_length` preserves memory byte count; `memLoad32_store32` proves
  the roundtrip `load32 (store32 data off val) off = val % 2^32` when `0 ≤ off`
  and four bytes fit in the list (via 4-byte decomposition `bytesVal`).
- **Archmisc wait/notify contracts:** `wait64_spec` proves the two source
  branches of `memory_atomic_wait64` — return `1` (not-equal code) when
  `load64 ≠ expected`, otherwise delegate to `wait32` with `load32` as the
  expected word; `notify_spec` proves nonpositive counts return `0`, the wake
  result is at most both `parked` and `count.toNat` when `count > 0`, and zero
  parked waiters always yield `0`.
- **Loongarch32 / MIPS:** the three LoongArch theorems establish delegation
  identities, the shared barrier/brk argument pass-through, the identity of
  `iocsrrd_b/h/w`, and the `(addr, val) → (val, addr)` argument order for
  `iocsrwr_h/w`; the two MIPS theorems prove the optional trap code does not
  change the break result (`break code = break 0`).

## Gaps / simplifications (honest)

- **Coverage is selective, not whole-module.** The arch modules contain hundreds
  of functions; this file models the families listed above and leaves the rest
  unmodelled: RISC-V packed-SIMD arithmetic/saturating/shift/cross/straight
  helpers, AES/SHA/SM4 crypto helpers, hypervisor memory loads/stores and fence
  wrappers; Hexagon scalar arithmetic/multiply/DSP families, predicates beyond
  the selected byte/pbit ops (e.g. `p_lane_mask`, `p_bitset/clr` other than the
  tested helpers), HVX arithmetic/multiply/fp/memory/gather/scatter/vlut/vdeal
  engines; LoongArch SCALAR CSR/memory state in `loongv`, float reciprocal
  wrappers; archmisc wait32/notify synchronization, memory grow/e page
  initialization, host summary/predicate helpers (some already in
  `ProofLedgerExtMop.md`).
- **Semantic models vs line-by-line loop equivalence.** `clzW`, `clrsW`,
  `hxPopcount`, `hxPopcountAux`, `hxMaskRange`, and the list operations are
  structural/semantic models of the source loops; their properties are proved
  about the models.  They are not mechanically proved equal to an imperative
  while-loop operational semantics.  In particular `clrsW` models the source
  inner scan as `if y = 0 then w-1 else clzW y w` rather than replicating the
  descending-index loop.
- **`orcB` closed form.** The source's four shift-or steps are represented by
  the equivalent multiply-by-`0x0101010101010101` closed form; the algebra
  connecting the two expressions is not formalized in this file (only the
  contract properties of the closed form are proved).
- **Source quirks are modelled faithfully, not repaired.** The 32-bit
  `pkbt16`/`pktb16` final `arch.ux(..., 32)` discards the second 32-bit chunk
  (captured by `rv32Pkbt16_high_ignored`); the `sunpkd810/820/830` variants all
  read byte 0 for `mut_lo` (captured by the common `srcByte` parameter); and
  `pbsad` reads 8 bytes regardless of XLEN.  These observations are contract
  facts about the current source, not claims that they are intended semantics.
- **`pbsada`** is a trivial wrapper `t + pbsad`; no separate definition or
  theorem is given.  `memStore64` is present in source but not separately
  modelled (the load64 law and bounded store32 roundtrip are proved); the
  page-count/`ArchMemory.data` growth relationship is not modelled beyond
  `memStore32_length`.
- **Negative X integer semantics.** All load/store/pkbt/sunpkd/pbsad/orc
  models are over `Nat` bit patterns; X integer arithmetic-shift behavior on
  negative values (two's complement) is not modelled.  The memory store limit
  theorem restricts to unsigned values; source `>>` on negative integers is
  outside the theorem domain.
- **Atomics/liveness.** `wait64_spec` treats the wait32 call as an abstract
  function; `notify_spec` treats `parked` as an abstract count and does not
  model the global wait slot table, mutex/condvar lock errors, generation
  counters, wake-budget side effects, or thread scheduling.  Concurrency,
  linearizability and timeout timing are not modelled.
- **LoongArch delegating wrappers** are proved only as delegation/argument-order
  laws against an abstract `loongv` function; no CSR/file/IO register state,
  traps, or float reciprocal semantics are modelled.  `rdtimeh_w`/`rdtimel_w`
  projections are already covered by `ProofLedgerExtMop.md` Section 6.
- **MIPS** already has explicit `always_error`/`never_ok` contracts in
  `ProofLedgerExtMop.md` Section 3; this file only adds code-irrelevance and
  does not model `_runtime_fail` process termination, trap instruction effects,
  or error payloads beyond the fixed message.
- **Tactics:** no `List.set` and no `split_ifs` are used; conditional branches
  use `by_cases` with `ite_eq_left`/`ite_eq_right` and arithmetic uses `omega`.
  `decide` is used only for concrete arithmetic facts/examples (never
  `native_decide`); there are no `sorry`, `admit`, or custom axioms.
