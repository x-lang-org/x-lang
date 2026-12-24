# Proof Ledger: StdlibF128More

**File:** `formal/XDesign/StdlibF128More.lean`
**Namespace:** `XDesign.Stdlib.F128More`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibF128More.lean
```
**Check result:** exit 0, no errors, no warnings. The file is 1,451 lines and
declares 50 `theorem`s (plus definitions/structures only). There is no
`sorry`, `admit`, custom `axiom`, or `native_decide` in executable code, and
no `List.set` / `split_ifs` use. `#print axioms` on representative theorems
(`quadEncode_decode`, `quadNegBits_laws`, `roundTiesEvenMag_tie_even`,
`quadTotalCmp_eq_zero_iff`, `powiNat_spec`) reports only
`[propext, Classical.choice, Quot.sound]` (subsets of the standard Lean core
axioms). Only the two new formal files
`formal/XDesign/StdlibF128More.lean` and `formal/ProofLedgerF128More.md` were
created; no existing formal file (including `formal/XDesign.lean`), root, or
build configuration was modified.

## Source under proof

`stdlib/ext/compat-rust/f128x.x` (module `f128x`, 416 lines) — software
double-double 128-bit float helpers (record `F128 { hi: float, lo: float }`).
This file covers the parts not already modelled by the `F128X` section of
`formal/XDesign/StdlibCompatRust2.lean` / `ProofLedgerCompatRust2.md` (which
already proves `f128Cmp`/`f128Max`/`f128Min`/`f128Clamp`/`f128Abs`/
`f128Copysign`/`f128Split` on `Int` pairs, the four mask constants, disjoint
mask bits, bit-view decoders, decoder bounds, constant decodes, and the
fixed sign-bit flip examples/involution). Functions/lines referenced here:

- `f128x_from_float` / `f128x_to_float` / `f128x_to_f64` / `f128x_from_f64` /
  `f128x_to_f32` / `f128x_from_f32` (lines 23–45): pair projection and
  zero-`lo` construction.
- `f128x_neg` / `f128x_abs` (lines 84–96): sign-bit flip and absolute value.
- `f128x_is_nan` / `_is_infinite` / `_is_finite` / `_is_normal` /
  `_is_subnormal` / `_is_sign_*` / `f128x_classify` (lines 134–141): predicate
  and IEEE category surface.
- `f128x_unary` / `f128x_binary` (lines 168–174): wrappers that apply an
  operation to `hi` and reset `lo` to `0.0`.
- `f128x_powi` (lines 178–192): exponentiation-by-squaring loop with a
  negative-exponent reciprocal branch.
- `f128x_floor` / `_ceil` / `_round` / `_round_ties_even` / `_trunc` /
  `_fract` (lines 205–210): rounding family.
- `f128x_max` / `_min` / `_maximum` / `_minimum` (lines 266–286): selection
  and NaN-ignoring maximum/minimum branches.
- `f128x_exponent_mask` / `_mantissa_mask` / `_sign_mask` (lines 312–322) and
  bit-pattern views `f128x_from_bits` (lines 324–348, including the 53-bit
  high / 59-bit low mantissa split at lines 328–329 and the exp `32767` /
  exp `0` special branches at lines 330–342) and `f128x_to_bits` (lines
  350–392, including header/NaN/Inf/zero layouts and the `top52 << 60` +
  residual mantissa packing).
- `f128x_from_be_bytes` / `_from_le_bytes` / `_from_ne_bytes` /
  `f128x_to_be_bytes` / `_to_le_bytes` / `_to_ne_bytes` (lines 394–416)
  delegate to `int128` and are not separately modelled.

Earlier ledgers and `formal/XDesign/StdlibCompatRust2.lean` were read first;
the new development uses fresh definitions (`QuadBits`, `QuadLimbs`,
`QuadClass`, `Dyadic`, `F128Pair`, `quadTotalCmp`, `powiNat`, etc.) and does
not re-prove the existing `F128X` lemmas.

## Model conventions and assumptions

- **64-bit word pair and 32-bit limb view.** `QuadBits := { hi : Nat,
  lo : Nat }` with `quadWell q := q.hi < 2^64 ∧ q.lo < 2^64`. The high word is
  the top 64 bits of the binary128 layout: bit 63 sign, bits 62..48 exponent
  field, bits 47..0 top mantissa. Field accessors:
  `quadSignNat q = (q.hi / 2^63) % 2`, `quadSign q = decide (quadSignNat q = 1)`,
  `quadExp q = (q.hi / 2^48) % 2^15`, `quadMantHi q = q.hi % 2^48`, and the
  112-bit fractional mantissa `quadMant q = quadMantHi q * 2^64 + q.lo`.
  `quadLimbsOf` / `quadBitsOfLimbs` split/combine into four 32-bit limbs
  (`l0 = lo % 2^32`, `l1 = lo / 2^32`, `l2 = hi % 2^32`, `l3 = hi / 2^32`)
  matching the source `Int128` limb layout; `quadLimbsWell l` bounds every
  limb below `2^32`.  Source `from_bits` extracts `high = (l3_mant << 37) +
  (l2 << 5) + ((l1 >> 27) & 31)` and `low = ((l1 & 134217727) << 32) + l0`;
  the model exposes exactly this split as `quadHigh53 q = quadMantHi q * 32 +
  q.lo / 2^59` and `quadLow59 q = q.lo % 2^59`, with
  `quadMant_split : quadMant q = quadHigh53 q * 2^59 + quadLow59 q`.
  `quadEncode s e m` packs `(signHi s) + (e % 2^15)*2^48 +
  (m / 2^64) % 2^48` into `hi` and `m % 2^64` into `lo`; `quadEncode_well`
  proves the packed word is well-formed for all `s,e,m`.
- **Classification.** `QuadClass := zero | subnormal | normal | infinite |
  nan`; `quadClass q` uses the IEEE binary128 field rules: exponent `32767`
  splits into `infinite` (mantissa zero) / `nan` (nonzero), exponent `0`
  splits into `zero` (mantissa zero) / `subnormal` (nonzero), otherwise
  `normal`.  This formalizes the binary128 bit-pattern category corresponding
  to the source's `f128x_classify` / predicate family and the special branches
  in `f128x_from_bits` (exp `32767`, exp `0`); the source's ordinary numeric
  `ldexp`/`frexp` conversions are not part of the classification model.
- **Sign and absolute value.** `quadNegBits q` flips the top word between
  `q.hi - 2^63` and `q.hi + 2^63` (condition `2^63 ≤ q.hi`), which is the
  arithmetic equivalent of XOR with the source sign mask for well-formed
  values; `quadAbsBits q` is `quadNegBits q` when the sign bit is set, else
  `q`.  `quadSignNat_eq_one_iff` characterizes the sign bit for well-formed
  values (`quadSignNat q = 1 ↔ 2^63 ≤ q.hi`).
- **Conversion helpers.** `F128Pair := { hi : Int, lo : Int }` replaces the
  floating pair by abstract integer-valued components (the model proves only
  projection/reset contracts, not floating semantics).  `f128FromFloat`,
  `f128FromF64`, `f128FromF32` build `{ hi := x, lo := 0 }`; the matching
  `f128To*` project `.hi`; `f128Unary`/`f128Binary` apply an `Int` operation
  to high components and return `lo = 0`, matching lines 168–174.
- **Exact dyadic rounding.** `Dyadic := { neg : Bool, mag : Nat, k : Nat }`
  represents the exact value `± mag / 2^k`.  `roundTiesEvenMag mag k` rounds
  `mag / 2^k` to a `Nat` with round-half-to-even on the tie `mag % 2^k =
  2^(k-1)` (for `k = 0` the value is exact); `dyadicRoundTiesEven`,
  `dyadicTrunc`, `dyadicFloor`, `dyadicCeil` apply the sign; `ceilMag` is
  `q` when `mag % 2^k = 0` else `q + 1`; `fractMag mag k = mag % 2^k` models
  the positive fractional magnitude of `f128x_fract` (the source subtracts
  `trunc(a.hi)` from `a`).  These are exact dyadic integer-rounding contracts,
  not floating `math.floor/round` implementations.
- **Total order key and min/max.** `quadRaw q = q.hi * 2^64 + q.lo`;
  `quadKeyBy true raw = 2^128 - 1 - raw` and `quadKeyBy false raw = raw +
  2^127` implement the standard unsigned total-order transform (negative
  patterns sorted after bitwise complement, positive patterns above `2^127`).
  `quadTotalCmp` compares keys returning `-1/0/1`; `quadMax`/`quadMin` select
  on this total order.  `quadIsNan q := quadClass q = nan`; `quadMaximum`
  and `quadMinimum` model the NaN-ignore branches of lines 276–286
  (`is_nan a → b`, `is_nan b → a`, otherwise `max`/`min`).  Note this bit-key
  comparator is a binary128 bit-pattern order model; the source
  `f128x_total_cmp` delegates to `math.total_cmp` on `hi` then `lo`.
- **Exponentiation loop.** `powiAux fuel result base e` is the fuel-indexed
  imitation of the `while e > 0` loop in `f128x_powi` (multiply when `e % 2 =
  1`, halve `e`, square `base` when the shifted exponent is still positive),
  over `Nat` multiplication; `powiNat base e = powiAux e 1 base e`.
  `powiSigned recip a n` models the integer-exponent wrapper: for `n < 0` it
  evaluates `powiNat (recip a) n.natAbs`, otherwise `powiNat a n.natAbs`,
  with reciprocal operation abstracted as a `Nat → Nat` parameter.

## Theorem list (50)

**Bit layout, encode/decode and limbs (13):** `quadExp_lt`, `quadExp_encode`,
`quadMantHi_encode`, `quadMant_encode`, `quadSignNat_encode`, `quadMantHi_lt`,
`quadEncode_well`, `quadEncode_decode`, `quadHigh53_lt`, `quadLow59_lt`,
`quadMant_split`, `quadLimbsOf_bitsOfLimbs`, `quadBitsOf_limbsOf`.

**Classification (7):** `quadClass_zero_iff`, `quadClass_subnormal_iff`,
`quadClass_infinite_iff`, `quadClass_nan_iff`, `quadClass_normal_iff`,
`quadClass_exhaustive`, `quadClass_examples`.

**Sign-bit negation and absolute value (5):** `quadSignNat_eq_one_iff`,
`quadNegBits_laws`, `quadNegBits_class`, `quadAbsBits_laws`,
`quadNegBits_examples`.

**Conversion helpers (3):** `f128FromFloat_fields`,
`f128Conversions_roundtrip`, `f128Unary_binary_fields`.

**Exact dyadic rounding (9):** `roundTiesEvenMag_zero_shift`,
`roundTiesEvenMag_bounds`, `roundTiesEvenMag_tie_even`,
`dyadicRoundTiesEven_neg`, `dyadicTrunc_laws`, `dyadicFloor_le_ceil`,
`dyadicFloor_ceil_neg`, `dyadicFractMag_lt`, `dyadicFloor_ceil_examples`.

**Total order, comparison and NaN-aware min/max (9):**
`quadTotalCmp_refl`, `quadTotalCmp_antisym`, `quadTotalCmp_trichotomy`,
`quadTotalCmp_eq_zero_iff`, `quadTotalCmp_examples`,
`quadMaximum_nan_left`, `quadMaximum_nan_right`, `quadMaximum_not_nan`,
`quadMinimum_laws`.

**Exponentiation-by-squaring loop (4):** `powiNat_zero_one`,
`powiNat_examples`, `powiNat_spec`, `powiSigned_branches`.

## Key laws

- **Bit-field bounds and round-trips:** `quadExp_lt` (`< 2^15`),
  `quadMantHi_lt` (`< 2^48`), `quadHigh53_lt` (`< 2^53`), `quadLow59_lt`
  (`< 2^59`); `quadEncode_well` shows every packed field fits two 64-bit
  words; `quadEncode_decode` proves
  `quadEncode (quadSign q) (quadExp q) (quadMant q) = q` for well-formed `q`,
  and `quadMant_encode` proves the mantissa round-trips for all `m < 2^112`;
  `quadSignNat_encode` / `quadExp_encode` / `quadMantHi_encode` give exact
  encode projections; `quadMant_split` gives the source's 53/59-bit split;
  `quadLimbsOf_bitsOfLimbs` / `quadBitsOf_limbsOf` prove the two-way
  64-bit-pair ↔ four-32-bit-limb round-trip.
- **Classification consistency:** the five `quadClass_*_iff` theorems give
  exact branch predicates (for example `quadClass q = nan ↔ quadExp q = 32767
  ∧ quadMant q ≠ 0` and `quadClass q = normal ↔ quadExp q ≠ 0 ∧ quadExp q ≠
  32767`); `quadClass_exhaustive` gives the five-way partition;
  `quadClass_examples` checks concrete encodings (zero, negative zero, one,
  min normal, max finite, smallest subnormal, infinity, negative infinity,
  canonical NaN with mantissa `2^111`).
- **Sign laws:** `quadNegBits_laws` proves well-formedness preservation,
  `quadSignNat (quadNegBits q) = 1 - quadSignNat q`, exponent and mantissa
  preservation, and involution for well-formed `q`; `quadNegBits_class`
  shows classification is invariant under negation; `quadAbsBits_laws` proves
  the cleared sign, exponent/mantissa preservation, idempotence, and
  `quadAbsBits (quadNegBits q) = quadAbsBits q`; `quadNegBits_examples`
  checks zero/negative-zero/infinity sign flips and absolute value of `-0`.
- **Conversions:** `f128FromFloat_fields` gives `hi = x, lo = 0` and
  `fromF64`/`fromF32` aliasing; `f128Conversions_roundtrip` proves all three
  `to (from x) = x` round-trips; `f128Unary_binary_fields` gives the exact
  high projection and zero-low wrapper behavior.
- **Rounding:** `roundTiesEvenMag_zero_shift` (k = 0 exact),
  `roundTiesEvenMag_bounds` (`q ≤ round ≤ q + 1` for `k ≥ 1`),
  `roundTiesEvenMag_tie_even` (an exact tie with even quotient stays at the
  quotient), `dyadicRoundTiesEven_neg` (odd symmetry), `dyadicTrunc_laws`
  (negation symmetry, zero-shift identity, small magnitude truncates to 0),
  `dyadicFloor_le_ceil`, `dyadicFloor_ceil_neg`
  (`floor(-d) = -ceil(d)` and `ceil(-d) = -floor(d)`),
  `dyadicFloor_ceil_examples` (concrete positive/negative dyadic values), and
  `dyadicFractMag_lt` (`fractMag < 2^k` and
  `fractMag + truncMag * 2^k = mag`).
- **Order and min/max:** `quadTotalCmp_refl`, antisymmetry, trichotomy, and
  `quadTotalCmp_eq_zero_iff` (for well-formed operands, comparison returns 0
  iff the bit patterns are equal, via raw-word injectivity and disjoint
  negative/positive key ranges); `quadTotalCmp_examples` checks the concrete
  chain `-inf < -0 < 0 < 1 < inf < nan` and `nan > 0`; `quadMaximum_nan_left`
  / `_nan_right` / `_not_nan` and `quadMinimum_laws` prove the NaN-ignore
  branches and fallback to `quadMax`/`quadMin`.
- **Exponentiation:** `powiNat_zero_one` (`powiNat a 0 = 1`,
  `powiNat a 1 = a`), `powiNat_spec` (`powiNat base e = base ^ e`, proved via
  a fuel invariant for the halving/squaring loop), `powiNat_examples`
  (`2^10 = 1024`, `3^5 = 243`, `5^0 = 1`, `7^1 = 7`, `0^0 = 1`), and
  `powiSigned_branches` (negative/non-negative exponent branch selection with
  the abstract reciprocal parameter).

## Gaps / simplifications (honest)

- **Floating-point arithmetic is not modelled bit-exactly.** `f128x_add`,
  `f128x_sub`, `f128x_mul`, `f128x_div`, `f128x_sqrt`, `two_sum`,
  `two_prod`, `quick_two_sum`, `f128x_rem_euclid`, `f128x_div_euclid`,
  `f128x_mul_add`, `f128x_recip`, and all transcendental functions
  (lines 47–124, 176–177, 193–204, 228–264) are outside this file's model;
  the double-double rounding-error algebra and IEEE special-value corner
  cases are not proved.  `powi` is modelled over `Nat` multiplication, not
  over `F128` pairs, and the negative-exponent reciprocal is abstract.
- **Numeric conversion is field-only.** `f128x_from_bits`/`f128x_to_bits`
  use `math.ldexp`, `math.frexp`, integer casts and truncation to 106 bits in
  the source; the Lean model proves the bit-field encode/decode, limb view,
  high53/low59 split and special-value classification, but does not prove the
  floating magnitude round-trip or finite-range rounding/truncation.  NaN
  payload/signaling-bit propagation and signed-zero arithmetic beyond bit
  classification are not modelled.
- **Comparison correspondence is at bit-pattern level.** `f128x_total_cmp`
  calls `math.total_cmp` on `hi` then `lo`; the Lean `quadTotalCmp` is a
  canonical binary128 bit-pattern total-order key over `QuadBits`, not the
  source's double-double pair comparator.  `quadMax`/`quadMin` therefore use
  the bit-key order; `f128x_max`/`_min` in `StdlibCompatRust2.lean` already
  model the `Int`-pair comparator separately.  `quadMaximum`/`quadMinimum`
  model only the NaN-dispatch structure of lines 276–286, not the underlying
  float comparison.
- **Classification is layout-based.** The source `f128x_classify` delegates
  to `numbers.fp_category(a.hi)` (high double), while `quadClass` classifies
  the 128-bit field layout; equivalence of the two for every source `F128`
  value (including subnormal conversions in `from_bits`) is not proved.
- **Rounding is exact dyadic rounding.** `roundTiesEvenMag`,
  `dyadicTrunc`, `dyadicFloor` and `dyadicCeil` model exact rational dyadics
  and round-half-to-even; the source delegates to float `math.round`,
  `math.round_ties_even`, `math.floor`, `math.ceil`, `math.trunc` with
  floating-point NaN/infinity and rounding-edge behavior.  `f128x_fract` is
  represented only through the fractional magnitude bound/decomposition.
- **Conversions and wrappers are abstract.** `F128Pair` uses `Int` components
  and proves projection/zero-low/reset-low contracts; actual `float`/`f64`/
  `f32` conversion, byte-order helpers (`f128x_*_bytes`, delegating to
  `int128`), and aliasing/FFI effects are not modelled.
- **Previously covered material is intentionally not re-proved.** The
  existing `XDesign.Stdlib.CompatRust2.F128X` namespace retains its `F128Z`
  Int-pair comparison/selection/clamp/abs/copysign/split laws and `F128Bits`
  mask/decoder/constant/sign-flip laws; the new file's `quadNegBits_laws`
  and sign examples cover the `u64`-pair bit-view with new field,
  classification and limb-roundtrip laws rather than duplicating that
  theorem set.  Runtime/FFI effects, `math.*` library primitives and the
  X runtime's floating implementation are not verified here.
