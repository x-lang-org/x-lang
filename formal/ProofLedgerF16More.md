# Proof Ledger: StdlibF16More

**File:** `formal/XDesign/StdlibF16More.lean`
**Namespace:** `XDesign.Stdlib.F16More`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibF16More.lean
```
**Check result:** exit 0, no errors, no warnings. `grep -c '^theorem'` reports **47** theorem declarations; no `sorry`, `admit`, custom `axiom`, `native_decide`, `split_ifs` or `List.set`. The file uses `import Init` only. No existing formal file (`formal/XDesign.lean`, `README.md`, base models) or build root was modified; the only new files are `formal/XDesign/StdlibF16More.lean` and this ledger.

**Axiom audit:** `#print axioms` was run on five cross-category representatives in a temporary copy outside the repository (`f16Fields_pack`, `f16Scaled_bounds`, `f16FromScaledMag_roundtrip`, `f16Div_same_one`, `f16Clamp_laws`); all report subsets of `[propext, Classical.choice, Quot.sound]`. A full sweep of all 47 theorems also exited 0: **9** depend on no axioms, **8** only on `propext`, **1** only on `Quot.sound` (`f16Sqrt_examples`), and **29** on `propext, Classical.choice, Quot.sound`. No theorem depends on `sorryAx`, `Lean.ofReduceBool`, `native_decide` or any custom axiom.

## Source under proof

`stdlib/ext/compat-rust/f16x.x` (module `f16x`, 414 lines): pure IEEE 754
binary16 software helpers over 16-bit bit patterns (`record F16 { bits: integer }`,
lines 16–18). There are no runtime primitives; the module converts to/from X
`float` and delegates generic float operations to `math`.

Covered source regions and modelled declarations:

- **Bit layout and encode/decode:** `F16X_*` constants (lines 20–33),
  `f16x_from_bits` / `f16x_to_bits` (35–41), constant constructors
  `f16x_zero` … `f16x_true_min` (45–56). Modelled by `f16Bits`, `f16Sign`,
  `f16Mag`, `f16Exp`, `f16Frac`, `f16Pack` and the named constant patterns
  (`f16Zero`, `f16NegZero`, `f16One`, `f16NegOne`, `f16Infinity`,
  `f16NegInfinity`, `f16Nan`, `f16MaxValue`, `f16MinValue`,
  `f16MinPositive`, `f16Epsilon`, `f16TrueMin`).
- **Classification:** `f16x_is_nan`, `is_infinite`, `is_finite`, `is_normal`,
  `is_subnormal`, `is_zero` (171–197) modelled by `f16IsNan`, `f16IsInf`,
  `f16IsFinite`, `f16IsNormal`, `f16IsSubnormal`, `f16IsZero`, their
  `Decidable` instances and Boolean guards `f16IsNanB`, `f16IsInfB`,
  `f16IsZeroB`, `f16IsFiniteB`. (`f16x_is_sign_negative/positive` and
  `f16x_classify`/`numbers.fp_category` are already covered in
  `ProofLedgerNumerics.md` / `ProofLedgerCompatRust2.md` and are not duplicated.)
- **Exact value / conversion:** `f16x_to_float` (70–96, finite normal/subnormal/
  zero value formulas and ±inf/NaN branches) and round-to-nearest-even logic in
  `f16x_from_float` (98–147: 53-bit significand normal branch lines 112–131,
  subnormal scaling branch lines 132–146). Modelled without binary64 floats by
  exact scaled integers in units of 2^-24 (`f16Scaled`, `f16AbsScaled`), the
  nearest-even shift `f16RoundShiftEven`, exponent locator `f16FindExpK`,
  scaled-to-bits encoder `f16FromMagBits` / `f16FromScaledMag` /
  `f16FromScaled`, and exact-division rounding `f16RoundDivEven`.
- **Arithmetic:** `f16x_add`, `f16x_sub`, `f16x_mul`, `f16x_div` (221–235),
  `f16x_sqrt` (293–295), plus `f16x_neg` (213–215). Modelled by `f16Add`
  (and `f16Sub a b = f16Add a (f16Neg b)`), `f16Mul`, `f16Div`, `f16Sqrt`
  with explicit NaN/infinity/zero guards and `f16RoundDivEven` /
  `f16SqrtFloor` rounding on the scaled-integer representation.
- **Comparison, min/max and clamp:** `f16x_min`, `f16x_max`, `f16x_maximum`,
  `f16x_minimum` (245–277), `f16x_clamp`, `f16x_clamp_magnitude` (279–287),
  `f16x_total_cmp` (311). `f16x_total_cmp` calls `math.total_cmp` ->
  `math_total_order` (`stdlib/core/math/math.x:1030–1066`); `minimum`/`maximum`
  call `math.minimum`/`math.maximum` (`1068–1086`) after their NaN guards.
  Modelled by `f16TotalKey`/`f16TotalCmp`, `f16NumericKey`, `f16Lt`, `f16Le`,
  `f16Min`, `f16Max`, `f16Minimum`, `f16Maximum`, `f16Clamp`,
  `f16ClampMagnitude`.

Reviewed first to avoid duplication: `ProofLedgerNumerics.md` §6 (`F16Num`,
26 theorems in `StdlibNumerics.lean`: sign/abs/copysign, fields bounds,
LE-byte round-trip, basic classification, qNaN examples) and
`ProofLedgerCompatRust2.md` `f16x.x` (`F16X`, 111 theorems in
`StdlibCompatRust2.lean`: field reconstruction, classification partition and
mutual exclusion, neg/abs/copysign laws, `next_up`/`next_down` examples,
sampled half-even rounding and `f16RoundEven11`, `f16FpCategory`, copysign
examples and a bit-folding total-order key). This file covers the previously
unmodelled areas (bit-field encoder, compression of classification through
pack, exact scaled value and round-trips, general even-shift rounding,
arithmetic/NaN propagation, total comparison through `math_total_order`,
min/max/minimum/maximum and clamp) and does not restate those ledgers' theorems.

## Model conventions and assumptions

- **Bit patterns:** canonical patterns are `Nat` reduced modulo 65536
  (`f16Bits b = b % 65536`), with `f16Sign = bits / 32768`,
  `f16Mag = bits % 32768`, `f16Exp = mag / 1024`, `f16Frac = mag % 1024` and
  `f16Pack s e f = s * 32768 + e * 1024 + f`. Field bounds are hypotheses of
  pack/decode theorems (`s < 2`, `e < 32`, `f < 1024`).
- **Classification:** predicates are field equations: NaN = exp 31 and frac ≠ 0;
  infinity = exp 31 and frac = 0; normal = `0 < exp < 31`; subnormal = exp 0
  and frac ≠ 0; zero = exp 0 and frac 0; finite = exp ≠ 31. Boolean guards are
  `decide` of these propositions with transparent core `Decidable` instances.
- **Scaled integer value:** `f16Scaled b : Int` is the exact value multiplied
  by `2^24 = 16777216` (`f16ScaleDen`) for finite patterns: subnormal magnitude
  is `frac`, normal magnitude is `(1024 + frac) * 2^(exp-1)`, and sign applies
  `-`. Every finite binary16 value is a multiple of 2^-24, so this is exact;
  non-finite patterns use magnitude marker 0 (only meaningful for finite
  patterns or with explicit non-finite guards). `f16MaxScaled = 1098974756864 =
  65504 * 2^24`. Negative zero and positive zero share scaled value 0; encoding
  functions take an explicit sign bit (`f16FromScaledMag`) and preserve zero
  sign, while `f16FromScaled : Int -> Nat` necessarily encodes 0 as `+0`.
- **Rounding and overflow:** `f16RoundShiftEven m k` divides `m` by `2^k` and
  rounds to nearest, ties to even on the quotient. `f16FindExpK` locates the
  normal exponent by repeated halving (fuel 64) so a magnitude `q * 2^k` with
  `1024 ≤ q < 2048` has exponent `k`. `f16FromMagBits` handles subnormal
  magnitudes (`< 1024`) exactly, rounds normal magnitudes with
  `f16RoundShiftEven`, carries `q ≥ 2048` into the next exponent, and maps
  exponent overflow (`≥ 31`) to infinity (31744); `f16FromScaledMag` adds the
  sign bit and `f16FromScaled` dispatches on the sign of an `Int`.
- **Arithmetic:** finite operands are handled as exact scaled integers. Add/sub
  sum/difference the signed scaled values and re-encode with `f16FromScaled`.
  Mul computes the scaled product and rounds division by `2^24` with
  `f16RoundDivEven` (ties to even), then encodes with explicit sign. Div computes
  `2^24 * |a| / |b|` rounded by `f16RoundDivEven`. Sqrt takes the nearest
  integer to `sqrt(|a| * 2^24)` using `f16SqrtFloor` (fueled binary search over
  `[0, 2^32]`, sufficient because `f16AbsScaled ≤ 65504 * 2^24`) and
  `f16RoundSqrtEven`, then encodes with sign 0; it preserves ±0 and +infinity
  and returns canonical NaN for negative finite values and negative infinity.
  NaN/infinity/zero operands are guarded before finite paths. Canonical quiet
  NaN is 32256 (`0x7E00`).
- **Comparison and min/max:** `f16TotalKey` models `math_total_order`:
  any half NaN gets key 65536 (above +infinity, all NaN patterns tied);
  non-NaN patterns use `65535 - bits` for negative sign and `bits + 32768` for
  positive sign, so `-0 < +0` and numeric/infinity order matches. `f16TotalCmp`
  returns `-1`, `0`, `1` from key comparison. `f16NumericKey` uses
  `65536 - bits` for negative sign (and `bits + 32768` for positive), which
  deliberately ties `-0` and `+0` for value comparisons. `f16Lt`/`f16Le` guard
  any NaN operand to `false` (matching floating comparison in `clamp`), then
  compare numeric keys. `f16Min`/`f16Max` ignore one NaN operand (returning the
  other), `f16Minimum`/`f16Maximum` propagate a NaN operand (returning its bit
  pattern) and otherwise follow `math_minimum`/`math_maximum` (a strict
  comparison miss returns the second argument). `f16Clamp` implements the two
  guarded comparisons of `f16x_clamp`; `f16ClampMagnitude` composes it with
  `f16Mag` (the source's `f16x_abs`).

## Theorem list (47, exact grouped names)

**Bit-field encode/decode (4):** `f16Pack_lt`, `f16Fields_pack`,
`f16Pack_fields`, `f16Pack_examples`.

**Classification, Boolean guards and constants (5):** `f16IsNanB_iff`,
`f16Class_pack`, `f16Finite_classification`, `f16SpecialConstants_classify`,
`f16FiniteConstants_classify`.

**Scaled integer value (8):** `f16AbsScaled_subnormal`,
`f16AbsScaled_normal`, `f16Neg_fields`, `f16Scaled_neg`,
`f16Scaled_zero_iff`, `f16Scaled_bounds`, `f16Scaled_class_bounds`,
`f16Scaled_examples`.

**Round-to-nearest-even and scaled-to-bits conversion (10):**
`f16RoundShiftEven_exact_mul`, `f16RoundShiftEven_tie_even`,
`f16FindExpK_mul`, `f16FromMagBits_lt`, `f16FromScaledMag_lt`,
`f16FromScaledMag_zero`, `f16FromScaledMag_neg`,
`f16FromScaledMag_roundtrip`, `f16FromScaled_scaled_nonneg`,
`f16FromScaled_examples`.

**Arithmetic and NaN/infinity propagation (10):** `f16RoundDivEven_mul`,
`f16NaN_finite_of`, `f16NaN_propagation`, `f16Add_comm_finite`,
`f16Add_zero_pos`, `f16Sub_self_zero`, `f16Mul_one_left`, `f16Div_same_one`,
`f16Sqrt_examples`, `f16Arithmetic_examples`.

**Comparison, min/max and clamp (10):** `f16TotalKey_injective`,
`f16TotalCmp_lt_iff`, `f16TotalCmp_eq_zero_iff`, `f16TotalCmp_antisym`,
`f16TotalOrder_examples`, `f16MinMax_nan_ignore`, `f16MinimumMaximum_nan`,
`f16MinMax_bounds`, `f16Clamp_laws`, `f16MinMaxClamp_examples`.

## Key laws

- **Encode/decode round-trips:** `f16Pack_lt` bounds a canonical pack; the three
  conjuncts of `f16Fields_pack` recover `s`, `e`, `f` with
  `f16Sign/Exp/Frac (f16Pack s e f) = s/e/f`; `f16Pack_fields` rebuilds any
  16-bit pattern from its decoded fields; `f16Pack_examples` gives concrete
  patterns (`±1`, `±∞`, qNaN, true minimum 1, min subnormal with sign, epsilon
  bits 512).
- **Classification consistency:** `f16Class_pack` packages five equivalences
  under canonical field bounds — NaN ↔ `e = 31 ∧ f ≠ 0`, infinity ↔
  `e = 31 ∧ f = 0`, normal ↔ `0 < e ∧ e < 31`, zero ↔ `e = 0 ∧ f = 0`,
  subnormal ↔ `e = 0 ∧ f ≠ 0`. `f16Finite_classification` expresses finite as
  zero-or-subnormal-or-normal; `f16IsNanB_iff` ties the Bool guard to the Prop.
  `f16SpecialConstants_classify` classifies ±0, ±∞ and NaN; the finite
  constants theorem classifies ±1, max/min values, min positive as normal and
  epsilon/true-min patterns as subnormal.
- **Scaled value semantics:** subnormal `f16AbsScaled = frac`;
  normal `f16AbsScaled = (1024 + frac) * 2^(exp-1)`. `f16Scaled_neg` flips the
  scaled value under negation; `f16Scaled_zero_iff` says for finite patterns
  scaled value 0 iff zero; `f16Scaled_bounds` bounds it by `±65504 * 2^24`;
  `f16Scaled_class_bounds` places normal magnitudes at `≥ 1024` and subnormal
  magnitudes at `< 1024`; `f16Scaled_examples` evaluates ±1, max finite,
  min positive normal, true min, epsilon and both zero patterns.
- **Rounding and scaled→bits:** `f16RoundShiftEven_exact_mul` proves exact
  multiples pass through unchanged; `f16RoundShiftEven_tie_even` proves a tie
  at `q * 2^k + 2^(k-1)` rounds to even `q` or `q+1` by quotient parity.
  `f16FindExpK_mul` characterizes the exponent locator on
  `1024 ≤ q < 2048`; `f16FromMagBits_lt` and `f16FromScaledMag_lt` ensure
  encoded patterns fit 15/16 bits. `f16FromScaledMag_zero` and `_neg` cover
  signed zero and sign-toggle encoding; `f16FromScaledMag_roundtrip` proves
  every finite pattern decodes to scaled magnitude and re-encodes identically;
  `f16FromScaled_scaled_nonneg` proves the signed-integer encoder recovers
  finite non-negative patterns. `f16FromScaled_examples` records concrete
  conversions: tie cases `1 + 2^-11 → 1`, `1 + 3·2^-11 → 1 + 2·2^-10` (bits
  15362), overflow boundary `65519·2^24 → max finite (31743)`,
  `65520·2^24 → +∞ (31744)`, negative overflow → `-∞ (64512)`, and ±1.
- **Arithmetic laws and special values:** `f16RoundDivEven_mul` proves exact
  divisibility rounding; `f16NaN_propagation` proves canonical NaN absorbing
  on either side of add, mul and div; `f16Add_comm_finite` proves commutativity
  on finite inputs; `f16Add_zero_pos` proves adding +0 to a non-negative finite
  pattern returns it; `f16Sub_self_zero` proves finite self-subtraction yields
  +0; `f16Mul_one_left` proves multiplication by one returns finite patterns;
  `f16Div_same_one` proves finite nonzero self-division yields one.
  `f16Sqrt_examples` checks ±0 preservation, `sqrt 1 = 1`, `sqrt 4 = 2`,
  `sqrt 0.25 = 0.5`, `sqrt +∞ = +∞`, and NaN for negative/-∞/NaN inputs.
  `f16Arithmetic_examples` fixes concrete add/sub/mul/div results
  (`1+1=2`, `1+(-1)=0`, `∞+∞=∞`, `∞+(-∞)=NaN`, `4-2=2`, `2*3=6`,
  `0*∞=NaN`, `1*(-1)=-1`, `6/2=3`, `1/2=0.5`, `1/+0=+∞`, `-1/+0=-∞`,
  `0/0=NaN`, `∞/∞=NaN`, `0/1=0`) with bit patterns.
- **Comparison, min/max and clamp:** `f16TotalKey_injective` proves the total
  key separates canonical non-NaN bit patterns; `f16TotalCmp_lt_iff` ties
  `-1` to key order; `f16TotalCmp_eq_zero_iff` proves zero comparison iff bit
  equality for non-NaN canonical patterns; `f16TotalCmp_antisym` proves sign
  reversal. `f16TotalOrder_examples` demonstrates the `math_total_order` chain
  `-∞ < -max < -1 < -0 < +0 < 1 < max < +∞ < NaN` with all NaN patterns tied
  (65024 and 32256 share the top key). `f16MinMax_nan_ignore` covers ignoring
  a NaN operand; `f16MinimumMaximum_nan` covers NaN propagation for
  `minimum`/`maximum`; `f16MinMax_bounds` proves the selected min is numerically
  ≤ both operands and selected max ≥ both; `f16Clamp_laws` gives the below/
  above/inside branches and reflexive idempotence; `f16MinMaxClamp_examples`
  gives concrete min/max/NaN/minimum/maximum/signed-zero/clamp results.

## Source observations and honest gaps

- **Constant/constructor anomalies (not silently corrected):**
  `F16X_EPSILON = 0.0009765625 = 2^-10` (`f16x.x:31`) but
  `f16x_epsilon()` returns bits 512 (`f16x.x:55`), which is subnormal
  `2^-15`; the Lean constant `f16Epsilon = 512` classifies it as subnormal
  (`f16FiniteConstants_classify`), matching actual returned bits.
  `f16x_min_exact_integer()` returns `f16x_neg_infinity()` (`f16x.x:57`)
  rather than a finite exact integer, and `f16x_max_exact_integer()` returns
  max finite bits 31743 (`f16x.x:58`); neither is incorporated into constants.
  The `f16x_value_*` metadata accessors (lines 59–66) are not separately
  modelled.
- **IEEE rounding is not proved bit-exact:** `f16x_from_float` operates on
  binary64 values and a 53-bit significand with a sticky/remainder half point;
  the Lean model works on an exact integer grid of 2^-24 and proves exact-shift,
  tie-to-even, exponent-location, overflow and finite round-trip laws, plus
  concrete tie/overflow examples. It does not prove general correct rounding of
  all binary64 inputs, subnormal rounding from precision finer than 2^-24,
  53-bit significand `rem`/`half` branch equivalence, all exponent-carry edge
  cases, or round-to-nearest overflow at every boundary.
- **No binary64 Float semantics:** `f16x_to_float`/`f16x_from_float` are not
  connected to Lean `Float`; `f16x_to_f32`/`to_f64`/`from_f32`/`from_f64`
  wrappers, `f16x_to_int_unchecked`, NaN payload/signaling distinctions and
  hardware float behavior are unmodelled. Non-finite scaled magnitudes are a
  marker 0; arithmetic relies on explicit guards rather than a float datatype.
- **Arithmetic abstraction:** add/sub are exact scaled-integer sums/differences
  re-encoded by `f16FromScaled : Int -> Nat`, which has no signed-zero
  distinction, so e.g. `(-0) + (-0)` is modelled as `+0` and exact-zero
  cancellation yields `+0`; mul/div preserve signed zero through their explicit
  sign bit and `f16FromScaledMag`. Mul/div round first to the 2^-24 scaled grid
  and then to binary16 (potential double rounding relative to exact rational
  rounding); only concrete examples, finite commutativity, identities and NaN
  propagation are proved, not full IEEE add/mul/div rounding correctness,
  associativity/distributivity, or exhaustive overflow/underflow thresholds.
  `f16Sqrt` uses a fueled binary-search floor `f16SqrtFloor`; its general
  floor correctness is not proved, and only `f16Sqrt_examples` are
  kernel-checked. `f16x_rem`, `f16x_mul_add`, `f16x_powi`, `f16x_powf`,
  `f16x_rem_euclid`, `f16x_div_euclid`, `f16x_midpoint`, `f16x_signum`,
  `f16x_ceil/floor/round/round_ties_even/trunc/fract/recip`, the unary/binary
  wrappers, `sin_cos`, all transcendental wrappers (`sin`…`tanh`, `exp`,
  `exp_m1`, `ln`, `log*`, `erf`, `gamma`, `to_degrees`, `to_radians`,
  `atan2`, `hypot`) are unmodelled.
- **Min/max/clamp:** numeric key ordering is only used after NaN guards;
  behavior for arbitrary out-of-range bit integers is totalized by masks but
  theorems assume canonical bit patterns where needed. `f16ClampMagnitude` is
  defined as clamp with `f16Mag` bounds but has no dedicated theorem.
- **Total comparison:** the model follows `math_total_order` (lines 1030–1058):
  all NaN patterns collapse to one key above +infinity, both-NaN comparison is
  zero, and signed zero is ordered `-0 < +0`. It does not model binary64 NaN
  payload ordering that would appear if `f16x_to_float` preserved payload bits
  (it maps every half NaN to `math.NAN`), and out-of-range bits are masked.
- **Bytes and formatting:** little-endian round-trip is already in
  `ProofLedgerNumerics.md` and not duplicated; `f16x_to_be_bytes` /
  `from_be_bytes` / `to_ne_bytes` / `from_ne_bytes` / `f16x_byte_at` (373–414)
  are not separately modelled. `f16x.x` contains no formatting functions.
- **Pre-existing material not duplicated:** `f16x_neg`, `f16x_abs`,
  `f16x_copysign`, `f16x_next_up`/`next_down` examples, half-even sampled
  rounding and `numbers.fp_category` remain covered by
  `StdlibNumerics.lean` / `StdlibCompatRust2.lean`; this file adds only the
  sign/field/encoder/arithmetic/order contracts listed above. `next_up`/`next_down`
  monotonicity and signed-zero successor laws beyond the existing ledger are
  not re-proved here.
