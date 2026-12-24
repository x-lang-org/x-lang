# Proof Ledger: StdlibInt128More

**File:** `formal/XDesign/StdlibInt128More.lean`
**Namespace:** `XDesign.Stdlib.Int128More`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibInt128More.lean
```
**Check result:** exit 0, no errors or warnings.
**Checks:** 49 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`. `#print axioms` on representative theorems (`fromParts_of_wellFormed`, `toNat_shl`, `leadingZeros_le_add_bitWidth`, `swapBytes_concrete`, `carryingAdd_eq_overflowingAdd`) reports only subsets of `[propext, Classical.choice, Quot.sound]` (`swapBytes_concrete` and `carryingAdd_eq_overflowingAdd` report `[propext, Classical.choice]`; the others report all three). File is UTF-8 without BOM, LF line endings, trailing newline. Only this ledger and `StdlibInt128More.lean` were created in the repository; scratch files under `C:/Users/ixion/workspace/tmp/int128more/` were removed. No existing files were edited.

## Source under proof

`stdlib/ext/compat-rust/int128.x` (module `int128`, 1492 lines), the
software 128-bit integer module built from four 32-bit limbs.  The existing
model `XDesign.Stdlib.CompatRust2.Int128X` (`formal/XDesign/StdlibCompatRust2.lean`,
147 theorems, `ProofLedgerCompatRust2.md` §`int128.x`) already exports
Nat-modulo-`2^128` contracts for `mod128`, `add128`, `neg128`, `sub128`,
`mul128`, `shl128`, `shr128`, fits predicates, `fromU64`/`toU64Raw`,
`negBit`, unsigned/signed comparison basics, truncating/floor/checked signed
division, checked/saturating add/sub/mul/neg/abs, and the next-power-of-two
width formula.  `StdlibBigint.lean` / `StdlibBigintMore.lean` cover the
sign-magnitude bigint module; `StdlibBits.lean` covers the `bits` module.
This file supplies the **limb-level** `Int128` record model and contracts for
helpers not covered there, and does not restate the `Int128X` laws.

Source line mapping for functions modelled here (line numbers in `int128.x`):

- Constants, record and constructors (19-93): `LIMB_BASE`/`LIMB_MASK`/
  `SIGN_BIT`/`M128` (19-22), `Int128` (24-29), `make` (31-37), `zero`/
  `one`/`maxValue`/`minValue`/`maxSigned` (39-57), `fromParts` (59-65),
  `hi`/`lo` (67-73), `fromU64`/`fromI64` (75-85), `toU64Raw`/`toI64Raw`/
  `toU64`/`toI64`/`widenU64`/`widenU64ToInt128`/`widenI64ToInt128` (87-93,
  696-706, 1285-1290).
- Predicates, equality and comparison (95-142): `isZero`, `isNegative`,
  `isPositive`, `equal`, `cmp`, `cmpSigned`.
- Bitwise and arithmetic limbs (144-198): `neg`, `add`, `addCarry`, `sub`,
  `subBorrow`, `bitNot`, `bitAnd`, `bitOr`, `bitXor`.
- u16 limbs and multiply (200-273): `u16Limbs`, `fromU16Limbs`, `mul`
  (value-level; source 16-bit convolution at 217-245); `mul_small` omitted.
- Shifts and bits (275-349): `shl`, `shr`, `shrSigned`, `testBit`, `setBit`.
  `shl`/`shr` use the value-level effect of the 32-bit word/bit limb loop.
- Division and parsing/formatting (351-478): only a pure `Option`-valued
  `divrem`/`div`/`rem` value-level abstraction (none on zero divisor) is
  provided; the restoring long-division loop (351-371), `divrem_small`,
  digits, `to_str_radix`/parse functions are not modelled.
- Power and bit-count helpers (480-549): `pow` (value-level exponentiation by
  squaring), `leadingZeros`, `trailingZeros`, `countOnes`, `countZeros`,
  `leadingOnes`, `trailingOnes`, `bitWidth`, `isPowerOfTwo`,
  `nextPowerOfTwo`, `ilog2`, `checkedIlog2`; `ilog10` and `isqrt` omitted.
- Rotations and byte swap (585-602): `rotateLeft`, `rotateRight`,
  `swapBytes32`, `swapBytes` (direct limb reversal of the source's
  `to_le_bytes` + `from_be_bytes` composition); `reverse_bits` omitted.
- fits/checked conversion and width helpers (676-706, 1235-1304):
  `fitsU64`, `fitsI64`, `checkedToU64`, `checkedToI64`, `normalize`,
  `truncate`, `castSigned`, `castUnsigned`, `extractBits`, `depositBits`,
  `swapBytes16`/`swapBytes64`/`swapBytesWidth`.  Byte-buffer serialization
  (`to_le_bytes`, `from_le_bytes`, `to_be_bytes`, `from_be_bytes`, 616-674)
  is omitted.
- Magnitude/signum helpers (708-726): `absValue`, `unsignedAbs`, `signum`,
  `absDiff`; `midpoint`, `div_ceil`, `next_multiple_of`, all signed division
  helpers (728-793) are omitted here (signed trunc/floor/Euclid contracts are
  in `Int128X`).
- Checked / wrapping / saturating / overflowing wrappers (795-1199):
  `checkedAdd`, `checkedSub`, `checkedMul`, `checkedNeg`, `checkedAbs`,
  `checkedPowNat`, `checkedPow`, `checkedShl`, `checkedShr`,
  `checkedNextPowerOfTwo`; `wrappingAdd`/`Sub`/`Mul`/`Neg`/`Not`/`Shl`/`Shr`/
  `Abs`/`NextPowerOfTwo`; `saturatingNeg`/`saturatingAbs`;
  `overflowingAdd`/`Sub`/`Mul`/`Neg`/`Abs`/`Shl`/`Shr`/`Pow`;
  `carryingAdd`, `borrowingSub`.  `strict_*`, `unchecked_*`, checked
  `div`/`rem`/`ilog`/`isqrt`/`next_multiple_of` wrappers are not modelled.
- Funnel/unbounded shifts, highest/lowest one (1201-1233): `funnelShl`,
  `funnelShr`; `unbounded_shl/shr`, `highest_one`, `lowest_one` and their
  isolate aliases are omitted.  `carrying_mul` (1456-1492), `carryless_mul`,
  `is_multiple_of`, `ilog`, `shl_exact`/`shr_exact`, `to_u64_saturating`/
  `to_i64_saturating`, `clamp_magnitude`, `wrapping_next_power_of_two`,
  checked/wrapping casts and `div_exact` (1319-1454) are omitted.

## Model conventions and assumptions

- `Int128` is a structure of four `Nat` limbs `l0..l3`; `WellFormed v` means
  each limb is `< LIMB_BASE = 2^32`.  `LIMB_MASK = 2^32 - 1`,
  `SIGN_BIT = 2^31`, `M128 = 2^128`.  `maskLimb x := x &&& LIMB_MASK` mirrors
  the source `& INT128_LIMB_MASK`; `maskLimb_eq_mod` proves it equals
  `x % 2^32` on `Nat`, and `maskLimb_lt`/`maskLimb_of_lt` give its bound and
  fixed-point laws.  `make` masks all four limbs like `int128_make`.
- `toNat v = l0 + l1*2^32 + l2*2^64 + l3*2^96` is the unsigned 128-bit value
  of the limbs.  `fromNat x` splits `x` into the four 32-bit limbs using
  `/ 2^32`, `/ 2^64`, `/ 2^96`.  `toNat_fromNat` proves
  `toNat (fromNat x) = x % 2^128` for all `x`, `toNat_fromNat_of_lt` simplifies
  it for `x < 2^128`, `toNat_lt_M128` bounds well-formed values, and
  `fromNat_toNat` recovers any well-formed value.  `mul`/`pow`/`shl`/`shr`
  are defined by this value-level effect modulo `2^128`; they do not replay
  the source's 16-bit schoolbook multiply loop or its 32-bit word/bit limb
  shift loop, so the equivalence between those loops and the value-level
  result is a modelling assumption, not a kernel theorem (see Gaps).
  `add` and `sub` do mirror the source limbs: `add` carries via `s >>> 32`
  and masks each sum; `sub` tracks borrows as `Bool` flags and computes
  `maskLimb (a_i + 2^32 - b_i - borrow)` to stay in `Nat` (equal to the
  source's signed difference masked to 32 bits on well-formed inputs).
- `hi v`/`lo v` return unsigned 64-bit `Nat` bit patterns
  (`(l3 <<< 32) ||| l2`, `(l1 <<< 32) ||| l0`).  `fromParts hi lo` masks the
  low/high halves; `fromParts_hi`/`fromParts_lo` require the argument below
  `2^64`, and `fromParts_of_wellFormed` shows `fromParts (hi v) (lo v) = v`
  for well-formed `v`.  `fromU64` takes a `Nat` bit pattern; `fromI64` takes
  a 64-bit bit pattern and sign-extends limbs `l2,l3` to `LIMB_MASK` when the
  top limb's bit 31 (bit 63 of the input) is set, mirroring the source
  `value < 0` branch for a signed 64-bit input.  `toU64Raw`/`toI64Raw` return
  the low 64 bits as an unsigned `Nat` bit pattern, not a signed `Int`.
- `isZero`, `isNegative`, `isPositive`, `equal` are `Bool` functions matching
  the source branch tests.  `cmp` returns `Int` `(-1 | 0 | 1)` by comparing
  limbs `l3,l2,l1,l0` in that order; `cmpSigned` first compares sign flags
  (`isNegative`), then negates `cmp` for two negative values.  `testBit`
  takes an `Int` index (negative or `≥ 128` returns `false`); `setBit` takes
  a `Nat` index; `shl`/`shr`/`rotateLeft`/`rotateRight`/`wrappingShl`/
  `wrappingShr` take a nonnegative `Nat` amount (source negative amounts are
  not modelled).  `normalize` takes an `Int` width and uses `width.toNat` for
  shifts in the positive-width branch; `normalize` sign extension uses
  `testBit` on the masked value.
- `leadingZeros` uses a 32-bit count `clz32 x = 32 - (if x=0 then 0 else log2 x + 1)`;
  `trailingZeros` uses `tz32 x = if x=0 then 32 else Nat.trailingZeros x`;
  `countOnes` uses `popcount32` (32-step low-bit loop equivalent to
  `bits_count_ones` on a limb `< 2^32`).  The source's 64-bit
  `bits.leading_zeros(limb) - 32` and offsets `32/64/96` are modelled by
  the 32-bit counters and branch offsets directly.  `countZeros` is
  `128 - countOnes`, `leadingOnes`/`trailingOnes` apply the same counters to
  `bitNot`, and `bitWidth` is `128 - leadingZeros` by definition.
  `isPowerOfTwo` is `!(isZero v) && countOnes v == 1`; `nextPowerOfTwo` is
  the source three-branch selection; `ilog2` returns `Option Nat` (`none` on
  zero where source calls `_runtime_fail`), and `checkedIlog2` wraps it into
  `Option Int128` via `fromU64`.
- `swapBytes32` reverses the four bytes of a 32-bit limb by shifts/masks;
  `swapBytes` reverses limb order and each limb's bytes, matching the 16-byte
  reversal induced by `to_le_bytes` followed by `from_be_bytes`.  `swapBytes`
  is applied to all values; bounds on `swapBytes32` make its result
  well-formed.  `swapBytesWidth` implements the 16/32/64-bit fast branches
  and falls back to full `swapBytes`; its laws are not proved here.
- Failing source paths represented as `Option.none`: `checkedToU64`/
  `checkedToI64` when the value does not fit, `checkedShl`/`checkedShr` when
  the amount is negative or `≥ 128`, `checkedPow` when the exponent is
  negative, `divrem`/`div`/`rem` when the divisor is zero (panic in source),
  and `ilog2` on zero.  `_runtime_fail` messages/exit codes are not modelled.
- Wrapper models follow the explicit `signed : Bool` dispatch of the source:
  `checkedAdd`/`checkedSub` check sign-bit patterns for signed overflow and
  compare `s` against `a` (or `a` against `b`) for unsigned overflow;
  `checkedMul` uses the value-level `divrem` to check exact divisibility and
  the signed range bounds `minValue`/`maxSigned`; `overflowing*` return
  `(wrapped value, flag)` by testing the corresponding checked result;
  `carryingAdd` returns the unsigned carry comparison or the signed overflow
  flag; `borrowingSub` is defined analogously.  Existing `Int128X` theorems
  for checked/saturating add/sub/mul and their concrete cases are not
  duplicated; this file's wrapper theorems target the newly modelled
  limb-level nests (`overflowingNeg_flag_iff`, `shl_guard_laws`,
  `carryingAdd_eq_overflowingAdd`, `checkedPow_neg_none`).

## Theorem list (49)

**Limb model, masking and split/join (9):** `Int128.ext`, `maskLimb_eq_mod`,
`maskLimb_lt`, `maskLimb_of_lt`, `make_wellFormed`, `shiftLeft32_or_join`,
`fromParts_hi`, `fromParts_lo`, `fromParts_of_wellFormed`.

**Numeric value and u16 limbs (6):** `toNat_fromNat`, `toNat_fromNat_of_lt`,
`toNat_lt_M128`, `fromNat_toNat`, `u16Join`, `fromU16Limbs_u16Limbs`.

**Conversions, widening/narrowing and width edges (7):** `fitsU64_fromU64`,
`fromI64_fitsI64`, `fromI64_neg_one`, `checkedToU64_fromU64`,
`checkedToI64_fromI64`, `normalize_ge128`, `normalize_nonpos`.

**Shifts and signed shifts (4):** `toNat_shl`, `toNat_shr`,
`shrSigned_ge128_neg`, `shrSigned_nonneg`.

**Bitwise, predicates, comparison and bit tests (7):** `bitNot_not`,
`bitAnd_comm`, `bitAnd_wellFormed`, `testBit_out_of_range`,
`isZero_eq_true_iff`, `equal_true_iff`, `cmpSigned_negative_lt`.

**Counts, bit width and powers of two (6):** `leadingZeros_zero`,
`leadingZeros_le_add_bitWidth`, `trailingZeros_zero`,
`countZeros_add_countOnes`, `isPowerOfTwo_true_iff`, `nextPowerOfTwo_power`.

**Rotation and byte swap (4):** `rotateLeft_zero`, `rotateLeft_one_one`,
`swapBytes_wellFormed`, `swapBytes_concrete`.

**Multiplication, powers, overflow and guard laws (6):** `toNat_mul`,
`toNat_pow`, `overflowingNeg_flag_iff`, `shl_guard_laws`,
`carryingAdd_eq_overflowingAdd`, `checkedPow_neg_none`.

## Key laws

- **Limb masking and bounds:** `maskLimb_eq_mod` identifies `& LIMB_MASK`
  with `% 2^32`, `maskLimb_lt` bounds every masked limb, `maskLimb_of_lt`
  fixes already-small limbs, and `make_wellFormed`/`bitAnd_wellFormed`/
  `swapBytes_wellFormed` preserve well-formedness.
- **Split/join round-trips:** `fromParts_hi` and `fromParts_lo` recover each
  64-bit half (`h,l < 2^64`), `fromParts_of_wellFormed` reconstructs any
  well-formed limb record from `(hi v, lo v)`, `u16Join` joins a low/high
  16-bit pair, and `fromU16Limbs_u16Limbs` round-trips the eight 16-bit limbs.
- **Value conversion round-trips:** `toNat_fromNat` gives
  `toNat (fromNat x) = x % 2^128`; `toNat_fromNat_of_lt` and
  `fromNat_toNat` give exact round-trips inside `2^128` and on well-formed
  values; `toNat_lt_M128` bounds well-formed values.
- **Widening/narrowing:** `fitsU64_fromU64` and `fromI64_fitsI64` show
  `fromU64` is always `fitsU64` and `fromI64` sign-extends so it always
  satisfies `fitsI64`; `fromI64_neg_one` computes the concrete all-ones
  `-1` sign extension; `checkedToU64_fromU64` and `checkedToI64_fromI64`
  round-trip `x < 2^64` through checked conversions; `normalize_ge128`
  returns `v` unchanged and `normalize_nonpos` returns zero.
- **Shift value laws:** for well-formed `a` and `n < 128`, `toNat_shl` gives
  `toNat (shl a n) = (toNat a * 2^n) % 2^128` and `toNat_shr` gives
  `toNat (shr a n) = toNat a / 2^n`.  `shrSigned_ge128_neg` returns
  `maxValue` for negative values at amount `≥ 128`; `shrSigned_nonneg`
  coincides with logical `shr` for nonnegative values.
- **Bitwise and comparisons:** `bitNot_not` is involutive; `bitAnd_comm`
  commutes; `bitAnd_wellFormed` bounds the conjunction; `testBit_out_of_range`
  returns `false` outside `[0,128)`; `isZero_eq_true_iff` and
  `equal_true_iff` characterize the Boolean tests by limb equalities;
  `cmpSigned_negative_lt` makes any negative value compare `-1` against any
  nonnegative value.
- **Counts, width and powers:** `leadingZeros_zero` is 128;
  `leadingZeros_le_add_bitWidth` proves `leadingZeros v ≤ 128` and
  `leadingZeros v + bitWidth v = 128`; `trailingZeros_zero` is 128;
  `countZeros_add_countOnes` proves `countZeros v + countOnes v = 128`;
  `isPowerOfTwo_true_iff` characterizes powers of two by
  `isZero v = false ∧ countOnes v = 1`; `nextPowerOfTwo_power` fixes every
  power of two.
- **Rotation and byte swap examples:** `rotateLeft_zero` fixes the value for
  amount `0`; `rotateLeft_one_one` computes `1` rotated left one bit as
  `make 2 0 0 0`; `swapBytes_concrete` reverses all 16 bytes of a concrete
  four-limb value (e.g. `0x0D0E0F10` becomes the low limb `0x100F0E0D`).
- **Multiplication and power values:** `toNat_mul` proves
  `toNat (mul a b) = toNat a * toNat b % 2^128`; `toNat_pow` proves
  `toNat (pow a n) = toNat a ^ n % 2^128`.
- **Overflow rules:** `overflowingNeg_flag_iff` says the overflow flag of
  `overflowingNeg` is true iff the value is `minValue`;
  `shl_guard_laws` shows an out-of-range shift amount (`< 0` or `≥ 128`)
  makes `checkedShl` return `none` and `overflowingShl` return
  `(zero, true)`; `carryingAdd_eq_overflowingAdd` identifies carrying-add with
  the overflowing-add pair for both unsigned and signed `Bool` modes;
  `checkedPow_neg_none` says a negative exponent makes `checkedPow` `none`.

## Gaps / simplifications (honest)

- **Schoolbook/loop abstraction:** `mul` and `pow` are value-level modulo
  `2^128` definitions rather than the source's 16-bit limb convolution and
  binary exponentiation loops; `shl`/`shr` use value-level formulas rather
  than the 32-bit word/bit limb loop.  For well-formed inputs these are
  intended to equal the source results, but the equivalence to the literal
  loop code is a modelling assumption, not a machine-checked theorem.  The
  explicit `add`/`sub` limb algorithms and `swapBytes` limb reversal are
  structural, but no general `toNat (add a b) = (toNat a + toNat b) % 2^128`
  / `toNat (sub a b)` spec or associativity theorem is proved here (the
  corresponding modular Nat laws live in `Int128X`).
- **Division:** restoring long division (`divrem`, 351-371), `divrem_small`,
  signed trunc/floor/Euclid division and remainders, `div_ceil`,
  `next_multiple_of`, `midpoint`, `div_exact`, `is_multiple_of`, and
  `overflowing`/`checked` division wrappers are not modelled or proved here;
  the local `divrem`/`div`/`rem` are only Option-valued value-level helpers
  used by `checkedMul` (zero divisor gives `none`).
- **Parsing/formatting/bytes:** `digit_value`, `digit_char`,
  `to_str_radix`/`to_string`/`to_string_signed`, `from_str_radix`, `parse`,
  `from_ascii_bytes`, `format_into`, byte `to_le_bytes`/`from_le_bytes`/
  `to_be_bytes`/`from_be_bytes`, `byte_at`, `from_ne_bytes`/`to_ne_bytes`
  and the endian byte wrappers are omitted.  `swapBytes` is modelled directly
  on limbs rather than through `Bytes`; `swapBytesWidth` is defined but no
  theorem targets its branches.
- **Numeric helpers:** `ilog10`, `isqrt`, `reverse_bits`, `unbounded_shl`/
  `unbounded_shr`, `funnel_shl`/`funnel_shr` (defined, unproved), `highest_one`/
  `lowest_one`, `isolate_*`, `ilog`, `shl_exact`/`shr_exact`,
  `carrying_mul`, `carryless_mul`, `clamp_magnitude`,
  `wrapping_next_power_of_two`, `to_u64_saturating`/`to_i64_saturating`,
  `checked_cast_*`/`wrapping_cast_*`, `checked_ilog*`, `checked_next_power_of_two`,
  `checked_next_multiple_of`, `setBit` laws and `rotateRight` laws are not
  proved.
- **Wrappers:** `wrapping*`, `saturatingAdd/Sub/Mul/Div/Pow`, `overflowing*`
  for division/remainder, `borrowingSub` equality, `strict_*` and `unchecked_*`
  are defined only where listed above or omitted; no theorem covers
  `borrowingSub`, `overflowingAbs`, `overflowingShl` result value for valid
  amounts, `wrappingShl` modulo-128 values, or saturating add/sub/mul
  reformulations (the last are retained in `Int128X`).  `checkedAdd/Sub/Mul/
  Neg/Abs` are defined but their source-branch laws are not restated because
  `Int128X` already proves the corresponding checked/saturating contracts.
- **Signed/negative amounts and indices:** source integer parameters are
  signed 64-bit; model shift/rotate/wrapping amounts are `Nat` and only the
  `amount = 0` / `amount ≥ 128` branches are covered.  Negative rotation
  amounts (`n = amount % 128; if n < 0 then n += 128`), negative widths,
  negative `extract_bits`/`deposit_bits` starts, and `int128_from_u64_checked`
  negative inputs (source returns `none`) are not modelled.  `testBit` takes
  an `Int` index and proves only the out-of-range case; in-range bit-index
  laws and `setBit`/`testBit` interaction are not proved.
- **Signed interpretation:** `Int128` limbs are unsigned `Nat`s and all
  `toNat`/`fromNat`/`fits`/`fromI64` reasoning is over bit patterns; no
  two's-complement signed value function or signed arithmetic overflow
  soundness (`checkedAdd`/`checkedSub` equivalence to signed intervals) is
  proved here.  `cmp`/`cmpSigned` have only `cmpSigned_negative_lt` as an
  ordering law (no totality, antisymmetry, or `cmp`-equals-`toNat` order
  theorem).
- **Runtime and concurrency:** `_runtime_fail` panic paths are represented by
  `Option.none` or excluded; no error messages, exit behavior, FFI, heap
  allocation, `Bytes` aliasing, GC, or concurrency is modelled.
