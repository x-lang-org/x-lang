# X Stdlib MathFloat — Lean 4 Proof Ledger

This ledger records the Lean 4.37.1 model and machine-checked contracts in
`formal/XDesign/StdlibMathFloat.lean` (namespace `XDesign.Stdlib.MathFloat`)
for the pure-X floating-point kernel in `stdlib/core/math/math.x`.

## Scope

- Modeled (integer / bit-pattern level):
  - `math_internal_round_shift_right` (`math.x:2979`): round-to-nearest-even
    non-negative integer right shift (`roundShiftRight`), its literal
    bit-operation transcription (`roundShiftRightBits`), floor/half/ceil cases,
    tie-to-even selection, range/bounds, shift 0 identity, shift ≥ 64 zeroing
    on 63-bit non-negative magnitudes, and explicit examples.
  - Binary32 and binary64 bit-pattern decomposition and encoding
    (`f32SignBit` / `f32ExpField` / `f32Frac` / `f32Encode`, and the binary64
    counterparts), source constants (`2143289344`, `2139095040`, `2147483648`,
    `8388608`, `4294967295`, `9221120237041090560`, `9218868437227405312`,
    `9223372036854775808`), encoded special values (±0 / ±Inf / qNaN /
    smallest normal / smallest subnormal), and field round-trip
    (`f32Encode_fields_decode`, `f64Encode_fields`).
  - Rounding-mode models (`floorModel`, `ceilModel`, `truncModel`,
    `roundModel`, `roundEvenModel` for `math_floor`, `math_ceil`, `math_trunc`,
    `math_round`, `math_internal_roundeven_pure`): ordering
    `floor ≤ trunc ≤ ceil`, `floor ≤ roundEven ≤ ceil`, sign negation laws,
    integral agreement, tie-to-even vs half-away tie rules, and agreement with
    `roundShiftRight`.
  - Dekker/Veltkamp split terms of `math_internal_two_prod`
    (`math.x:956`): 26-bit even/odd split identity and product decomposition,
    plus a two-product error bound model `twoProdErrInt` derived from the
    verified `roundShiftRight` distance bounds.
  - Bounded-chunk scaling model of `math_ldexp` / `math_internal_pow2`
    (`math.x:1721,1762`): chunk count `ldexpChunks` (1000-step chunks) laws.
  - Half-quadrant reduction `math_internal_reduce_half_pi` (`math.x:408`):
    `quadrant k = ((k % 4) + 4) % 4` range, exact emod equivalence, small-value
    identity, mod-4 periodicity and concrete examples.

- Not modeled here (honest gaps):
  - X binary64 arithmetic itself (add/mul/div/sqrt, `Float` values, NaN
    payload propagation, hardware rounding modes beyond the integer
    significand model). Only the integer/bit-pattern surface above is
    formalized.
  - The actual `math_frexp` loop (doubling/halving over `float`) and the
    `math_ldexp` float multiplication loop are represented only by their
    integer chunk/significand schedules; the equivalence between the pure-X
    float loop and the integer model is not proved in Lean.
  - The full `math_to_bits` / `math_from_bits` float conversions (significand
    extraction via `math_ldexp(mantissa, 53) as integer`, subnormal
    `math_ldexp(fraction, -1074)`) are modeled at the bit-pattern field level;
    the float-to-integer cast round-trip is not proved.
  - Dekker split: the float arithmetic of `math_internal_two_prod`
    (`ca = split * a`, `a_hi = ca - (ca - a)`) is modeled algebraically on
    integer significands (split identity and product decomposition); the
    floating-point error bound is stated as a model (`twoProdErrInt`) rather
    than derived from Float semantics.
  - `math_fma`, elementary functions (`math_sin`, `math_cos`, `math_atan`,
    `math_exp`, `math_log`), polynomial approximations and the exact
    reduced-argument evaluation of `math_internal_reduce_half_pi` are not
    proved here.

## Differential test correspondence

The source-level runtime behavior covered by the models above is exercised by:

- `test/stdlib/math_float_round_diff_test.x` — `math_floor`, `math_ceil`,
  `math_round`, `math_trunc`, `math_roundeven`, `math_rint`,
  `math_round_ties_even`, `math_fract`, classification (`is_nan`,
  `is_infinite`, `is_finite`) against runtime libm vectors.
- `test/stdlib/math_elementary_diff_test.x` — pure-X elementary functions
  (`sin`, `cos`, `tan`, `atan`, `sinh`, `cosh`, `tanh`, `exp`, `exp2`, ...,
  `tgamma`, `lgamma`, etc.) against runtime libm primitives with documented
  tolerances.
- `test/stdlib/math_f32_bits_diff_test.x` — `math_f32_bits_from_float`,
  `math_f32_from_bits`, `math_f64_bits_from_float`, `math_f64_from_bits`,
  `math_nextafter32` against historical runtime conversion primitives,
  including subnormal, 2^24 rounding boundary and special-value vectors.

## Theorems (87)

### 1. `math_internal_round_shift_right` (24)

- Helpers: `mul_add_div_lt`, `add_mul_div_lt`, `div_mul_add`, `mod_mul_add`.
- `roundShiftRight_zero_shift`: `shift = 0` returns `m`.
- `roundShiftRightBits_eq`: bit-op transcription (`>>>`, `&&&`, `<<<`) equals
  the division/modulo formulation on naturals.
- `roundShiftRight_formula`: closed form
  `(m + 2^(shift-1) - 1 + (m / 2^shift) % 2) / 2^shift` for `shift ≥ 1`.
- `roundShiftRight_lt_half`, `roundShiftRight_gt_half`,
  `roundShiftRight_eq_half`: the three remainder cases.
- `roundShiftRight_bounds`, `roundShiftRight_ge_half_add_div`: floor/ceil
  bounds of the rounded quotient.
- `roundShiftRight_dist_le_half`: `q * 2^shift` stays within
  `±2^(shift-1)` of `m`.
- `roundShiftRight_tie_result_even`: tie result is even.
- `roundShiftRight_reconstruct_high`: tie result is floor or floor+1.
- `roundShiftRight_tie_even_half_up`, `roundShiftRight_tie_odd_half_up`:
  relation of the half-up quotient to tie-to-even output.
- `roundShiftRight_shift_one`, `roundShiftRight_mul_pow2`,
  `roundShiftRight_ge_64`, `roundShiftRight_eq_half_up_of_ne_tie`,
  `roundShiftRight_examples`.
- `roundShiftRight_dist_le_half_int`: `Int`-cast form used by the two-product
  error bound.
- `roundShiftRight_tie_even_roundeven`, `roundShiftRight_tie_odd_roundeven`:
  tie cases against the round-even decision predicate.

### 2. Binary32 bit patterns (12)

- `f32Encode_lt`: range `sign < 2`, `exp < 256`, `frac < 2^23` ⇒ code `< 2^32`.
- `f32Encode_fields`: sign/exp/frac fields of `f32Encode`.
- `decode32_repr`, `decode32_split`: two-view decomposition of a 32-bit code.
- `f32Encode_fields_decode`: `f32Encode (fields bits) = bits` for
  `bits < 2^32`.
- `f32Encode_neg_zero`, `f32Encode_pos_zero`, `f32Encode_smallest_normal`,
  `f32Encode_smallest_subnormal`, `f32Encode_inf`, `f32Encode_nan_q`:
  concrete source constants (sign 0x80000000, smallest normal 2^23, infinity
  0x7F800000, quiet NaN 0x7FC00000).
- `f32MaxBits_fields`: largest 32-bit pattern has exp field 255, frac
  0x7FFFFF, sign 1.

### 3. Binary64 bit patterns and source constants (7)

- `source_constant_identities`: hex identities for all binary32/binary64
  source constants (`0x7FC00000`, `0x7F800000`, `0x80000000`,
  `0x7FF8000000000000`, `2047 << 52 = 9218868437227405312`, `2^63` sign,
  `2^52`, `2^52-1`, `2^24`, `2^23`, `2^23-1`).
- `special_constant_fields`: field decomposition of ±0, Inf, qNaN, smallest
  normal and max finite patterns for both formats.
- `f64Encode_lt`, `f64Encode_fields`, `f64_encode_examples`.

### 4. Rounding-mode models (24)

- `roundEvenUp_zero`, `roundUpHalf_zero`, `roundEvenUp_rem_gt`,
  `roundEvenUp_rem_lt`, `roundEvenUp_tie_even`, `roundEvenUp_tie_odd`,
  `roundUpHalf_ge`, `roundUpHalf_lt`: decision predicates for half-up and
  half-to-even rounding.
- `floorModel_le_ceilModel`, `floorModel_le_truncModel`,
  `truncModel_le_ceilModel`: ordering of truncation/floor/ceil models.
- `truncModel_neg`: sign symmetry of truncation.
- `floorModel_neg_eq_neg_ceil`, `ceilModel_neg_eq_neg_floor`: negative
  floor/ceil duality.
- `integral_models_agree`: `s = 0` all four modes agree with truncation.
- `roundEvenModel_tie_even`, `roundEvenModel_tie_odd`: tie-to-even outputs.
- `roundModel_tie`: half-away tie output.
- `roundEvenModel_eq_roundModel_no_tie`: modes agree off the tie.
- `roundEvenModel_neg`, `roundModel_neg`: sign negation symmetry.
- `roundEvenModel_eq_roundShiftRight`: round-even model equals
  `m / 2^s + (if roundEvenUp then 1 else 0)`, tying the float-kernel shift to
  the rounding-mode model.

### 5. Dekker split and two-product error (9)

- `splitHi_add_lo`, `splitLo_lt`, `splitHi_le`, `splitHi_decompose`: 26-bit
  split decomposition of a significand and bounds.
- `split_product_identity`: `(hi a + lo a)(hi b + lo b)` expands into the four
  partial products, without truncation.
- `splitHi_lt_of_lt_52`, `splitHi_lt_of_lt_53`: high part stays below 2^52 /
  2^53 when the operand does.
- `twoProdErrInt`: integer model of the product error term
  `m - roundShiftRight(m, shift) * 2^shift`.
- `twoProdErr_abs_le`: error stays within `±2^(shift-1)`.
- `twoProdErr_lt_ulp`: error is strictly smaller than one ulp `2^shift`.

### 6. `math_ldexp` / `math_internal_pow2` chunk model (4)

- `ldexpChunks_small`, `ldexpChunks_lt_1001`: chunk count for exponents ≤ 1000
  is 0 or 1 (bounded chunk loop terminates in at most one pass).
- `ldexpChunks_grow`: increasing exponent by 1000 increases chunk count by at
  most one step and preserves monotonicity.
- `ldexpChunks_exact_total`: consuming `k` full 1000-chunks accounts for
  exactly `1000 * k` exponent units.

### 7. Half-quadrant reduction `math_internal_reduce_half_pi` (7)

- `quadrant_nonneg`, `quadrant_lt`: `0 ≤ quadrant k < 4`.
- `emod_add_four`: `(k % 4 + 4) % 4 = k % 4`.
- `quadrant_eq_emod_of_nonneg`, `quadrant_eq_emod`: `quadrant k = k % 4`.
- `quadrant_value_of_small`: for `0 ≤ k < 4`, `quadrant k = k`.
- `quadrant_periodic_mod4`: `quadrant (k + 4) = quadrant k`.
- `quadrant_range`, `quadrant_examples`: exhaustive value range and concrete
  examples (including negative `k`).

(Counting note: helper lemmas `bool_eq_false_of_ne_true`, `mul_add_div_lt`,
`add_mul_div_lt`, `div_mul_add`, `mod_mul_add`, `emod_add_four` and the
`decode32_*`/`split*` helpers are included in the totals above; the file has
exactly 87 top-level `theorem` declarations.)

## Build and axiom check

- Build: `cd formal && lake build` → `Build completed successfully (113 jobs)`
  (Lean 4.37.1).
- No `sorry`, `admit`, `native_decide`, or custom `axiom` in the new file.
- `#print axioms` representative checks: theorems depend only on Lean's
  standard `[propext, Classical.choice, Quot.sound]` (e.g.
  `roundShiftRight_formula`, `f32Encode_fields`, `f64Encode_fields`,
  `twoProdErr_abs_le`, `quadrant_eq_emod`); `split_product_identity` uses only
  `[propext]`; `f32MaxBits_fields` is axiom-free (`decide` on a concrete
  instance).
