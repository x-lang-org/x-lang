# X Stdlib Math (extended) — Lean 4 Proof Ledger

This ledger records the Lean 4.37.1 models and machine-checked contracts in
`formal/XDesign/StdlibMath2.lean` (outer namespace `XDesign.Stdlib.Math2`,
sub-namespaces `IntAlg`, `ComplexAlg`, `RandomAlg`, `DecimalAlg`,
`BigRatAlg`, `BigFloatAlg`, `RingAlg`, `BigIntXAlg`, `BigXAlg`).

The standalone Lean file imports only `Init` and adds **422 theorem
declarations** at the time of the original round, now **454** (see section 12) (plus definitions, structures and helper lemmas). No other
formal file or build root was edited. There is no Mathlib, no unfinished proof
step, no extra axiom, and no kernel-bypass decision procedure. The Lean file
contains no forbidden proof commands or custom axiom declarations.

This revision also incorporates a follow-up round of authorized source fixes
requested after the original formalization: `stdlib/core/math/crand.x`,
`bigintx.x`, `bigrat.x`, `bigfloat.x`, `bigx.x` and
`stdlib/core/data/ring.x` were repaired where feasible, focused regression
tests were added in `test/stdlib/math_regression_test.x` (with existing
expectations updated in `test/stdlib/bigx_test.x` and
`test/stdlib/container_ext_test.x`), and the Lean models/theorem statements
and this ledger were updated to match the fixed behavior. `random.x` needed no
source change: its wide-bound counterexample is out of the representable
signed `integer` domain (see finding 3 below). The source fixes and tests are
listed in section 11.

Check command:

```bash
cd formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibMath2.lean
```

Result after the follow-up updates: exit status 0, zero error lines. Warnings
are non-fatal and consist of deprecated `if_pos`/`if_neg` usages and unused
`simp` arguments.

The earlier formalizations (`StdlibNumerics`, `StdlibBigint`, `StdlibBits`,
`StdlibFormats`, `StdlibCrypto`, and their ledgers) were inspected first.
Covered ground is not re-proved here: for example `roundIncr`/`roundCoeff`/
`quantizeModel`/special decimal words, the xorshift core and `nextBelow`/u63
range, `BigNum` limb arithmetic, bit rotations/popcount, `RatNum.reduceN`,
`FloatNum.bfNeg/bfSign/bfAbs`, checked/saturating math wrappers, and Gaussian
complex add/sub/mul/scale/neg/conj algebra are left to those files. This file
extends coverage to the newer integer, complex, random, decimal, big-rational,
big-float, ring and bigintx/bigx algorithmic layers.

---


## 1. `IntAlg` — `stdlib/core/math/math.x` (84 theorems)

Source functions/lines modeled:
- integer-domain constants and truncating remainder: `tmod_bounds_pos`;
  `IMAX = 9223372036854775807`, `IMIN = -9223372036854775808` (`IMAX_eq`,
  `IMIN_eq`).
- `math_div_floor` (`math.x:1600`), `math_div_ceil` (`math.x:1619`),
  `math_mod_floor` (`math.x:1646`), Euclidean helpers
  (`math_euclid_div`, `math.x:1211`): `euclidRem`, `euclidDiv`, `divFloor`,
  `divCeil`, `modFloor`, `divCeilPos`.
- `math_abs_diff` (`math.x:672-696`): overflow-free core `absDiffCore`.
- `math_gcd` (`math.x:1232-1247`): `mathGcd` backed by fuel-indexed
  `gcdFuel`.
- `math_checked_lcm` / `math_lcm` (`math.x:1249-1281`): `lcmFormula` and
  magnitude/bound `checkedLcm`.
- `math_isqrt` (`math.x:867-888`): range-invariant `isqrtAux` / `isqrt`.
- `math_ilog10` (`math.x:890-899`): shift lemma and `ilog10Aux`.
- `math_add_mod` / `math_mul_mod` / `math_pow_mod` (`math.x:1315-1385`):
  `addModCore`, `mulModCore`, `powModAux`, `powMod`.
- `math_checked_factorial` / `math_factorial` (`math.x:1283-1313`):
  `prodRange`, `checkedMulNat`, `factorialAux`, `checkedFactorial`.

Key laws and examples:
- Euclidean division/remainder bounds and reconstruction
  (`divFloor_eq_euclidDiv`, `modFloor_nonneg`, `modFloor_lt`,
  `divFloor_modFloor_eq`, `divCeil_lower`, `divCeil_upper`,
  `divCeilPos_lower`, `divCeilPos_upper`).
- Exact gcd specification (`gcdFuel_spec`, `mathGcd_dvd_left/right`,
  `mathGcd_greatest`, `mathGcd_pos_of_ne`) and lcm magnitude/lcm identity
  (`lcmFormula_eq_lcm`, `checkedLcm_spec`), with the `IMIN,IMIN` overflow
  boundary (`checkedLcm_min_min`) and bound-exceeded `none` law.
- Integer-square-root exact specification, uniqueness and examples
  (`isqrt_spec`, `isqrt_spec_le`, `isqrt_spec_lt`, `isqrt_unique`,
  `isqrt_examples`).
- Modular arithmetic congruence/bounds and `powMod_spec` / `powMod_lt`,
  `powMod_mod_one`, `powMod_zero_exp`, `powMod_examples`.
- Factorial product invariant and overflow checks
  (`prodRange_succ_step`, `checkedMulNat_some/none`,
  `checkedFactorial_spec`, `checkedFactorial_examples` including `20!` and
  `21! = none`).

Honest gaps:
- `math_abs_diff` is modeled through the overflow-free core
  `absDiffCore`; the signed wrapper/overflow check itself is not formalized.
- `math_lcm` is verified in a magnitude formulation using `Nat.lcm` plus the
  `IMAX_NAT` bound (`checkedLcm`); the full signed Int coefficient
  reconstruction is not proved here.
- Floating-point `math.*` functions (rounding, fmod, div_euclid, pow10,
  sqrt, etc.) and checked/wrapping/saturating integer wrappers are out of
  scope or covered in `StdlibFormats`/`StdlibNumerics`.
- The source `math.x` loop bodies are represented by their mathematical
  recursions (fuel/range invariants) rather than by a stateful mutable
  execution model.

Theorems (84):
`IMAX_eq`, `IMIN_eq`, `tmod_bounds_pos`, `euclidRem_nonneg`, `euclidRem_lt`, `euclidDivRem_eq`, `euclidRem_mod_eq`, `divFloor_eq_euclidDiv`, `modFloor_eq_euclidRem`, `divFloor_modFloor_eq`, `modFloor_nonneg`, `modFloor_lt`, `divCeil_eq_pos`, `divCeilPos_lower`, `divCeilPos_upper`, `divCeil_lower`, `divCeil_upper`, `absDiffCore_nonneg`, `absDiffCore_comm`, `absDiffCore_self`, `absDiffCore_eq_natAbs`, `gcdFuel_zero`, `gcdFuel_step`, `gcdFuel_eq_of_ge`, `gcdFuel_spec_aux`, `gcdFuel_spec`, `mathGcd_nonneg`, `mathGcd_zero_left`, `mathGcd_zero_right`, `mathGcd_comm`, `mathGcd_self`, `mathGcd_neg_left`, `mathGcd_neg_right`, `mathGcd_dvd_left`, `mathGcd_dvd_right`, `mathGcd_greatest`, `mathGcd_pos_of_ne`, `lcmFormula_eq_lcm`, `checkedLcm_zero_left`, `checkedLcm_zero_right`, `checkedLcm_min_min`, `checkedLcm_spec`, `checkedLcm_none_of_bound_exceeds`, `checkedLcm_examples`, `sq_le_sq_of_le`, `lt_of_sq_lt_sq`, `sqrt_le_of_sq_le`, `sqrt_lt_of_sq_lt`, `sqrt_le_self`, `le_div_iff_mul_le`, `isqrtAux_spec`, `isqrt_spec`, `isqrt_spec_le`, `isqrt_spec_lt`, `isqrt_unique`, `isqrt_examples`, `ilog10Aux_shift`, `ilog10Aux_spec`, `ilog10_step`, `ilog10_stop`, `ilog10_examples`, `addModCore_spec`, `addModCore_lt`, `addModCore_comm`, `addModCore_zero_left`, `mulModCore_spec`, `mulModCore_lt`, `modMulPow`, `modMulLeft`, `powModAux_spec`, `powModAux_lt`, `powMod_spec`, `powMod_lt`, `powMod_zero_exp`, `powMod_mod_one`, `powMod_examples`, `prodRange_pos`, `prodRange_one_eq`, `prodRange_succ_step`, `checkedMulNat_some`, `checkedMulNat_none`, `factorialAux_spec`, `checkedFactorial_spec`, `checkedFactorial_examples`

---

## 2. `ComplexAlg` — `stdlib/core/math/complex.x` (36 theorems)

Source functions/lines modeled:
- `Complex` record fields and `complex_new`, `complex_zero/one/i`
  (`complex.x:13-32`) as integer-coefficient `Cx` and constants `cxZero`,
  `cxOne`, `cxI`.
- `complex_add` (`:50`), `complex_sub` (`:54`), `complex_mul` (`:58`),
  `complex_scale` (`:64`), `complex_mul_add` (`:68`),
  `complex_negate`/`complex_conjugate` (`:94-101`),
  `complex_from_real`/`from_imaginary` (`:274-281`),
  `complex_conj` (`:282`), `complex_is_zero` (`:286`),
  `complex_norm_sqr` (`:298`).
- `complex_polar`/`complex_rect` (`:140-147`) via `Trig` trig functions with
  a Pythagorean unit-hypothesis structure `PolarUnit`.

Key laws and examples:
- Conjugation and norm identities: `cxNormSqr_conj`, `cxNormSqr_neg`,
  `cxNormSqr_scale`, `cxMul_conj_eq`, `cxConj_mul`, `cxConj_involutive`,
  `cxNormSqr_nonneg`, `cxNormSqr_zero_iff`, `cxNormSqr_one`,
  `cxNormSqr_i`, `cxNormSqr_sum_sq`.
- The Brahmagupta product identity `cxNormSqr_mul` and polarization/lawn
  identities: `cxDot_comm`, `cxDot_self`, `cxNormSqr_add`, `cxNormSqr_sub`,
  `cxNormSqr_parallelogram`.
- Polar/rectangular roundtrip conditional on the Pythagorean identity:
  `cxPolar_zero`, `cxPolar_scale`, `cxPolar_rect`,
  `cxNormSqr_polar_unit` (the polar point has squared norm `m^2`).
- Real/imaginary subring and scalar laws: `cxFromReal_mul`, `cxFromImag_sq`,
  `cxScale_add`, `cxScale_scale`, `cxScale_zero`, `cxMulAdd_add_left`,
  `cxMulFromImag_comm`, `cxIsZero_spec`, plus `cxExamples`.

Honest gaps:
- The model uses `Int` coefficients to make algebraic identities exact; it
  does not model floating-point NaN/Infinity, signed zero, or IEEE rounding.
- Transcendental functions (`complex_exp/log/sqrt/pow/sin/cos/...`,
  `complex_arg/abs/phase`, `complex_div`, `complex_reciprocal`, `nth_root`)
  are not modeled. `cxDivExact` is defined as a division helper but has no
  theorem attached; general division is left as a gap.
- `complex_polar`/`rect` treat `cos`/`sin` abstractly via `Trig`; no
  floating-point range reduction or library `sin`/`cos` is verified.

Theorems (36):
`nat_mul_self_eq_zero`, `cx_ext`, `two_mul_int`, `sq_add`, `sq_sub`, `cxNormSqr_nonneg`, `cxNormSqr_zero_iff`, `cxNormSqr_conj`, `cxNormSqr_neg`, `cxNormSqr_scale`, `cxMul_conj_eq`, `cxConj_mul`, `cxNormSqr_mul`, `cxDot_comm`, `cxDot_self`, `cxNormSqr_add`, `cxNormSqr_sub`, `cxNormSqr_parallelogram`, `cxFromReal_mul`, `cxFromImag_sq`, `cxScale_add`, `cxScale_scale`, `cxScale_zero`, `cxMulAdd_add_left`, `cxIsZero_spec`, `cxPolar_zero`, `cxPolar_scale`, `cxPolar_rect`, `cxNormSqr_polar_unit`, `cxNormSqr_sum_sq`, `cxConj_involutive`, `cxConj_scale`, `cxMulFromImag_comm`, `cxNormSqr_one`, `cxNormSqr_i`, `cxExamples`

---

## 3. `RandomAlg` — `random.x`, `crand.x`, `bigintx.x` (52 theorems)

Source functions/lines modeled:
- `random_from_seed` (`random.x:17-23`) and `random_reseed`
  (`random.x:99-105`): `seedValue`, `reseedState` (mask to 32 bits and
  replace zero by `GOLDEN = 2654435769`).
- `random_next_u64` (`random.x:108-112`), `random_next_u63`
  (`random.x:115-119`), `random_next_float64/32` (`random.x:121-129`):
  `combineU64`, `u63Combine`, `f32Bits`, `f64Bits`.
- `random_next_below_wide` (`random.x:132-144`): `wideRemainder`,
  `wideAcceptedNat`, `wideAcceptedInt` and rejection-loop bounds. The source
  was not changed (the overflow witness is outside signed `integer` bounds).
- `random_weighted_choose` (`random.x:246-280`): `sumWeights`, `sumFirst`,
  `scanFind` scan bounds and completeness.
- `crand_int` (`crand.x:33-66`): `byteCount`, `excess_lt_eight`,
  `bits_add_excess`, `crandMask` and byte-mask/mod equivalence.
- `crand_prime` (`crand.x:119-172`) after the follow-up fix:
  `primeValidFirstBits` (1..8), `primeFirstByteSetMask` (two top bits in the
  first byte when `validFirstBits >= 2`), `primeSecondByteSetMask` (second
  top bit at bit 7 of the next byte when `validFirstBits = 1`, e.g. bits
  9/17), and `primeShiftA`/`primeShiftB` with
  `primeShiftB_nonneg_of_valid_ge_two`.
- `crand_text` (`crand.x:174-189`): `crandChar` base32 alphabet mapping.
- `crand_is_probable_prime` (`crand.x:72-117`): small prime list screening
  `crandSmallPrimes`, `scanSmall`, `smallPrimeScreen`.
- `bigintx_rand` mask (`bigintx.x:577-609`) and `bigx_rand`
  (`bigx.x:44-59`): `topBits`, `topMask`, `bytesNeeded_bounds`,
  `bigx_rand_mod_lt`.

Key laws and examples:
- Seed normalization is positive and within 32 bits; reseeding matches
  (`seedValue_pos`, `seedValue_lt`, `seedValue_zero`, `seedValue_small`,
  `reseedState_pos`, `reseedState_lt`).
- 64/63-bit combination ranges and high/low decompositions
  (`combineU64_div`, `combineU64_mod`, `u63Combine_lt`, `u63Combine_mod`,
  `f32Bits_lt`, `f64Bits_lt`).
- Rejection sampling remainder/acceptance equations
  (`wideRemainder_lt`, `wideRemainder_eq`, `wideAcceptedInt_nonneg`,
  `wideAccepted_mod`) and the out-of-domain nontermination witness
  (`wideAccepted_bug_lt_neg`). The witness records the mathematical Int edge
  `bound > INTEGER_MAX + 1`; on signed 64-bit `integer` no representable
  positive bound exceeds `INTEGER_MAX`, so the runtime path is unreachable.
- Weighted scan correctness: a located index is in range and respects
  cumulative weights (`scanFind_some_bound`), and a sum reaching the target
  guarantees a find (`scanFind_complete`), with `sumFirst_le_sumWeights`.
- Masking and byte-count laws (`byteCount_pos`,
  `bits_le_eight_byteCount`, `crandMask_lt/pos`,
  `crandMask_and_eq_mod`, `topMask_lt/pos`, `bytesNeeded_bounds`,
  `bigx_rand_mod_lt`).
- Fixed `crand_prime` top-bit placement: `primeValidFirstBits_pos` and
  `primeValidFirstBits_le_eight`; concrete `primeValidFirstBits_bits9 = 1`,
  `primeValidFirstBits_bits17 = 1`, `primeValidFirstBits_bits16 = 8`;
  mask-fit bounds `primeFirstByteSetMask_lt256`,
  `primeSecondByteSetMask_lt256`; cross-byte masks
  `crand_prime_bits9_cross_byte_mask`,
  `crand_prime_bits17_cross_byte_mask`,
  `crand_prime_bits16_in_byte_mask`; and
  `primeShiftB_nonneg_of_valid_ge_two` showing the second in-byte shift is
  non-negative exactly when the fixed code takes that branch.
- `crandChar` maps into the 32-character alphanumeric alphabet, and
  `smallPrimeScreen` examples; see `crandChar_examples`,
  `smallPrimeScreen_examples`.

Honest gaps:
- The xorshift32 state transition itself (`random_next_u32`), `nextBelow`,
  `next_u63` law and `random_range` are covered by the existing
  `StdlibFormats` ledger; they are not duplicated here.
- Probabilistic/uniformity and CSPRNG/runtime properties are not modeled.
  Gaussian/Box-Muller, exponential, shuffle, geometry and other float random
  APIs are unmodeled.
- The wide rejection counterexample remains a mathematical-Int witness only;
  representable signed 64-bit bounds cannot exceed `INTEGER_MAX`, so no
  source change was made in `random.x` (documented in findings).
- Miller-Rabin body, `crand_bytes` runtime calls, random prime loop
  termination, parity-bit placement at the last byte, and `bigx_rand`'s
  rejection/seed state evolution beyond the mask/bound lemmas are gaps.

Theorems (52):
`one_le_div_iff`, `seedValue_pos`, `seedValue_lt`, `seedValue_zero`, `seedValue_small`, `reseedState_pos`, `reseedState_lt`, `combineU64_lt`, `combineU64_div`, `combineU64_mod`, `u63Combine_lt`, `u63Combine_mod`, `f32Bits_lt`, `f64Bits_lt`, `wideRemainder_lt`, `wideRemainder_eq`, `wideAcceptedInt_nonneg`, `wideAccepted_mod`, `wideAccepted_bug_lt_neg`, `scanFind_some_bound`, `scanFind_complete`, `sumFirst_le_sumWeights`, `byteCount_pos`, `bits_le_eight_byteCount`, `excess_lt_eight`, `bits_add_excess`, `crandMask_lt`, `crandMask_pos`, `crandMask_and_eq_mod`, `primeValidFirstBits_pos`, `primeValidFirstBits_le_eight`, `primeValidFirstBits_bits9`, `primeValidFirstBits_bits17`, `primeValidFirstBits_bits16`, `primeFirstByteSetMask_lt256`, `primeSecondByteSetMask_lt256`, `crand_prime_bits9_cross_byte_mask`, `crand_prime_bits17_cross_byte_mask`, `crand_prime_bits16_in_byte_mask`, `primeShiftA_nonneg`, `primeShiftB_nonneg_of_valid_ge_two`, `crandChar_index`, `crandChar_alnum`, `crandChar_lt_256`, `crandChar_examples`, `smallPrimeScreen_lt2`, `smallPrimeScreen_examples`, `topBits_lt`, `topMask_lt`, `topMask_pos`, `bytesNeeded_bounds`, `bigx_rand_mod_lt`

---

## 4. `DecimalAlg` — `stdlib/core/math/cdecimal.x` (46 theorems)

Source functions/lines modeled:
- `cdecimal_pow10` (`cdecimal.x:132-137`): `pow10N` lemmas.
- `cdecimal_digits` (`:139-143`): `digitCount` backed by `ilog10Aux` with
  digit-count bounds.
- `cdecimal_round_unsigned` (`:153-251`): zero-result exponent clamp
  `zeroExpClamp` (`:157-165`, `:223-231`), drop-digit count `dropFor`
  (`:167-175`); `cdecimal_add_exact` (`:497-543`) signed-magnitude addition
  `addMag`; division exact-quotient trailing-zero trim `trimLoop`/`trimExact`
  (`:639-650`); `cdecimal_sqrt` odd-exponent normalization `sqrtNormExp`
  (`:794-800`); formatting dispatch `useScientific` (`:481-494`).
- `cdecimal_parse_format` finite path (`:254-345`): `CDecSt`, `cdecStep`,
  `cdecParseBody`, `cdecAccept`, `cdecParseFinite` (digits, dot, exponent
  marker, exponent sign, fraction digit count, accept/reject conditions).

Key laws and examples:
- Powers of ten monotonicity/additivity (`pow10N_pos`, `pow10N_add`,
  `pow10N_mono`, `pow10N_lt_succ`).
- Clamp bounds/idempotence (`zeroExpClamp_bounds`, `_id`, `_low`, `_high`,
  `_idem`); drop count lower bound, precision guarantee and zero case
  (`dropFor_nonneg`, `dropFor_etiny_le`, `dropFor_precision`,
  `dropFor_zero`).
- Exact signed addition value law (`addMag_val`), cancellation
  (`addMag_opposite_cancel`), commutativity of value (`addMag_comm_val`),
  magnitude bound (`addMag_abs_le`) and examples.
- Trim loop termination/specification (`trimLoop_spec`, `trimExact_spec`),
  quotient digit powers (`trimStep_value`, `trimStep_pow`), examples
  (`trimExact_examples`).
- Parser step laws (`cdecStep_digit_before_exp`,
  `cdecStep_digit_after_exp`, double-dot/exp-dot rejection, exp-before-digit
  rejection, minus-after-exp) and compositional append law
  `cdecParseBody_append`.
- Accepted/rejected concrete inputs (`cdecParseFinite_accept_123_45e2`,
  `cdecParseFinite_rejects`), acceptance implies a seen digit
  (`cdecParseFinite_seenDigit`), and digit-count bounds
  (`digitCount_bounds`).
- Fixed/scientific cutoff rules (`useScientific_false_bounds`,
  `useScientific_true_low`, `useScientific_true_high`,
  `useScientific_examples`).

Honest gaps:
- Rounding mode dispatch (`roundIncr`, `roundCoeff`, `quantizeModel`,
  special words) is already covered in `StdlibFormats` and is not duplicated.
- The full big-integer coefficient scaling in `cdecimal_add_exact` is
  represented by the signed-magnitude core `addMag`; `cdecimal_div`,
  `cdecimal_mul`, `cdecimal_fma`, `cdecimal_quantize` and `cdecimal_format`
  string output loops are not fully modeled.
- Parser special values (`nan`, `snan`, `inf`, `infinity`), whitespace trim,
  leading sign handling and final `bigint.parse` conversion are unmodeled;
  finite parser starts at the post-sign body and models state
  transitions/acceptance only.
- `cdecimal_pow10` negative-count runtime failure is represented by total
  `pow10N` on `Nat` rather than an error sum.

Theorems (46):
`pow10N_pos`, `pow10N_add`, `pow10N_mono`, `pow10N_lt_succ`, `zeroExpClamp_bounds`, `zeroExpClamp_id`, `zeroExpClamp_low`, `zeroExpClamp_high`, `zeroExpClamp_idem`, `drop0For_nonneg`, `dropFor_nonneg`, `dropFor_etiny_le`, `dropFor_precision`, `dropFor_zero`, `addMag_same_sign`, `signedVal_zero_right`, `addMag_val`, `addMag_opposite_cancel`, `addMag_comm_val`, `addMag_abs_le`, `addMag_examples`, `trimLoop_spec`, `trimExact_spec`, `trimStep_value`, `trimStep_pow`, `trimExact_examples`, `sqrtNorm_odd_exp`, `sqrtNorm_even_exp`, `sqrtNorm_value_odd`, `cdecStep_digit_before_exp`, `cdecStep_digit_after_exp`, `cdecStep_dot_twice_none`, `cdecStep_dot_after_exp_none`, `cdecStep_exp_before_digit_none`, `cdecStep_minus_after_exp`, `cdecParseBody_append`, `cdecParseFinite_accept_123_45e2`, `cdecParseFinite_rejects`, `cdecParseFinite_seenDigit`, `digitCount_zero`, `digitCount_pos`, `digitCount_bounds`, `useScientific_false_bounds`, `useScientific_true_low`, `useScientific_true_high`, `useScientific_examples`

---

## 5. `BigRatAlg` — `stdlib/core/math/bigrat.x` (47 theorems)

Source functions/lines modeled:
- `bigrat_reduce` / `bigrat_new` (`bigrat.x:21-46`): signed-normalizing
  `qnorm` (zero denominator sentinel, denominator sign move, zero numerator
  canonicalization, gcd magnitude reduction).
- `bigrat_add`, `bigrat_sub`, `bigrat_mul`, `bigrat_quo`, `bigrat_inv`,
  `bigrat_neg`, `bigrat_abs` (`:250-282`), `bigrat_cmp` (`:284-286`).
- `bigrat_set_string` decimal scaling loops (`:168-195`):
  `scaleNumLoop`, `scaleNumDen`; `bigrat_float_string` magnitude half-away
  rounding helper (`:302-347`) `roundHalfAwayDiv`.
- `bigrat_set_float64_pair` / `bigrat_float_prec` power-of-two denominator
  scan (`:368-389`, `:421-433`): `pow2Scan`, `denIsPow2`, `floatPrec`.

Key laws and examples:
- Normalization preserves rational cross-value (`qnorm_spec`,
  `qnorm_pos_spec`), moves denominator sign (`qnorm_neg_den_eq`), yields
  positive denominator for nonzero input (`qnorm_den_pos`), and canonicalizes
  zero numerator/zero denominator (`qnorm_zero_num`, `qnorm_zero_den`).
- Rational operation specifications by cross multiplication:
  `ratAdd_spec`, `ratSub_spec`, `ratMul_spec`, `ratQuo_spec`,
  `ratInv_spec`; addition commutativity `ratAdd_comm`; subtraction as adding
  negated rational `ratSub_eq_add_neg`; neg/abs/sign laws
  (`ratNeg_involutive`, `ratAbs_of_nonneg/neg`, `ratAbs_num_nonneg`,
  `ratSign_pos/zero/neg`).
- Comparison laws: `ratCmp_self`, `ratCmp_zero_iff`,
  `ratCmp_antisymm`; integrality characterization
  `ratIsInt_true_iff`, `ratIsInt_den_one`.
- Decimal scaling loops equal powers of ten (`scaleNumLoop_spec`,
  `scaleNumDen_pos/neg/zero`, examples) and half-away rounding bounds
  (`roundHalfAwayDiv_lower/upper`, examples).
- Power-of-two denominator detection: `pow2Scan_le_one`,
  `pow2Scan_odd`, `pow2Scan_even_step`, `pow2Scan_two_pow`,
  `denIsPow2_two_pow`, `floatPrec_two_pow`, `denIsPow2_odd_false`,
  `pow2Scan_twelve`, `floatPrec_examples`, `qnorm_examples`.

Honest gaps:
- `bigrat_set_string` full string parser (slash fraction, base-prefixed
  integers via `bigint_parse_auto`, mantissa digits, multiple dots) is not
  modeled; only its decimal scale arithmetic is. The previously reported
  exponent-parser defect was fixed in the follow-up (`bigrat.x:133-146`):
  empty exponents and non-digit exponent characters now return
  `invalid_input`. Focused test cases were added, but the parser logic itself
  remains an unmodeled gap.
- `bigrat_float_string` string formatting (padding, decimal point, negative
  zero suppression) is not modeled; only the integer rounding helper is.
- `bigrat_float64/float32`, `bigrat_set_float64`, `bigrat_float_prec` loop
  body for non-powers, text marshal/unmarshal and copy mutate semantics are
  not modeled.
- `qnorm` output coprimality (`gcd(num, den) = 1`) is not separately proved;
  the proved contract is value preservation and normalized sign/shape.
- Runtime failures for zero denominators in `bigrat_reduce`, `bigrat_quo`,
  `bigrat_inv` are modeled by the `0/0` sentinel produced by `qnorm` (as
  `bigrat_new` does for zero denominator), not by an error type.

Theorems (47):
`qrat_ext`, `qnorm_zero_den`, `qnorm_zero_num`, `qnorm_neg_den_eq`, `qnorm_pos_den_pos`, `qnorm_den_pos`, `qnorm_pos_spec`, `qnorm_spec`, `ratAdd_spec`, `ratSub_spec`, `ratMul_spec`, `ratQuo_spec`, `ratInv_spec`, `ratAdd_comm`, `ratSub_eq_add_neg`, `ratNeg_num`, `ratNeg_den`, `ratNeg_involutive`, `ratAbs_num_nonneg`, `ratAbs_of_nonneg`, `ratAbs_of_neg`, `ratSign_neg`, `ratSign_zero`, `ratSign_pos`, `ratCmp_self`, `ratCmp_zero_iff`, `ratCmp_antisymm`, `ratIsInt_true_iff`, `ratIsInt_den_one`, `scaleNumLoop_spec`, `scaleNumDen_pos`, `scaleNumDen_neg`, `scaleNumDen_zero`, `scaleNumDen_examples`, `roundHalfAwayDiv_lower`, `roundHalfAwayDiv_upper`, `roundHalfAwayDiv_examples`, `pow2Scan_le_one`, `pow2Scan_odd`, `pow2Scan_even_step`, `pow2Scan_two_pow`, `denIsPow2_two_pow`, `floatPrec_two_pow`, `denIsPow2_odd_false`, `pow2Scan_twelve`, `floatPrec_examples`, `qnorm_examples`
---

## 6. `BigFloatAlg` — `stdlib/core/math/bigfloat.x` (51 theorems)

Source functions/lines modeled:
- constants `bigfloat.x:14-27` (`bfAbove`, `bfBelow`, `bfExact`, rounding
  mode constants).
- `bigfloat_new` (`:39-43`), `bigfloat_copy` (`:65-68`),
  `bigfloat_set_prec` (`:310-316`), `bigfloat_set_mode` (`:322-326`),
  `bigfloat_set_inf` (`:109-116`).
- `bigfloat_sign` (`:163-169`), `bigfloat_signbit` (`:171-175`),
  `bigfloat_neg` (`:186-199`), `bigfloat_abs` (`:201-209`),
  `bigfloat_cmp` (`:211-226`).
- `bigfloat_add_impl` (`:228-246`), `bigfloat_sub` (`:252-254`),
  `bigfloat_mul` (`:256-275`), `bigfloat_quo` (`:279-307`), modeled with
  `Option BFloat` where source calls `_runtime_fail` (opposite infinities,
  inf*0, inf/inf, finite division by zero). The follow-up fixed finite
  signed-zero handling: zero products/quotients set `negZero` from
  `signbit(a) != signbit(b)`, nonzero results clear it, and infinity branches
  clear `negZero`.
- `bigfloat_sqrt` (`:431-494`) full scaled-integer rounding model:
  `bfSqrtA`, `bfSqrtQ` (floor sqrt of scaled rational), `bfSqrtExact`,
  `bfSqrtHalfCmp`, `bfSqrtRoundUp` with all six modes, `bfSqrtValue` and
  `bfSqrtAcc` (exact/above/below); special-value dispatch included.
- `bigfloat_set_mant_exp` scaling (`:417-429`) modeled by `bfScaleExp` /
  `bfSetMantExp`; `bigfloat_mant_exp` (`:389-415`) exponent computation is
  documented as a model gap below.
- `bigfloat_string` (`:496-506`), `qratString` for finite rational rendering.

Key laws and examples:
- Constructor/default precision/fields and setters
  (`bfNew_prec_zero/pos`, `bfNew_fields`, `bfSetPrec_zero/pos`,
  `bfSetPrec_preserves_value`, `bfSetMode_mode`, `bfCopy_fields`).
- Sign/signbit special-value semantics (`bfSign_pos_inf`, `bfSign_neg_inf`,
  `bfSign_finite`, `bfSignBit_inf`, `bfSignBit_zero`); neg flips infinity
  sign/zero flag and negates nonzero values (`bfNeg_inf_flip`,
  `bfNeg_zero_flip`, `bfNeg_nonzero_value`); absolute value resets infinity
  sign and nonnegative finite value (`bfAbs_inf`, `bfAbs_finite`).
- Addition special cases (`bfAdd_inf_same`, `bfAdd_inf_opposite`,
  `bfAdd_inf_left/right`, finite result/zero rule `bfAdd_finite_result`,
  `bfAdd_finite_negZero`), subtraction definitional relation
  `bfSub_eq_add_neg`.
- Multiplication/division special cases and corrected finite signed-zero
  rules (`bfMul_inf_zero_none`, `bfMul_finite_result`,
  `bfMul_finite_negZero_zero`, `bfMul_finite_negZero_nonzero`,
  `bfQuo_inf_inf_none`, `bfQuo_finite_inf_result`, `bfQuo_zero_den_none`,
  `bfQuo_finite_result`, `bfQuo_finite_negZero_zero`,
  `bfQuo_finite_negZero_nonzero`).
- Square-root laws updated for fixed behavior: `bfSqrt_neg_inf_none`,
  `bfSqrt_pos_inf` (sets `acc := Exact`), `bfSqrt_negative_none`,
  `bfSqrt_zero` (zero value and exact accuracy), `bfSqrt_pos_finite`
  (routes positive finite values to `bfSqrtValue`/`bfSqrtAcc` with
  `negZero := false`), and accuracy selection lemmas
  `bfSqrtExact_true_acc`, `bfSqrtExact_false_acc`.
- Mantissa-scaling model: `bfSetMantExp_inf`, `bfSetMantExp_zero`, and
  concrete scaling examples `bfSetMantExp_examples` (3 * 2^2 = 12,
  3 / 2 = 3/2).
- String forms (`bfString_pos_inf`, `bfString_neg_inf`, `bfString_neg_zero`,
  `bfString_zero`, `bfString_finite_nonzero`) and `bfCmp_self`.

Honest gaps:
- Source finite `bigfloat_add`, `bigfloat_mul` and `bigfloat_quo` still
  operate on exact rationals without applying `prec`/`mode` rounding; the
  model mirrors that dispatch and proves the corrected signed-zero rules. It
  does not claim binary precision rounding for those operations.
- The `bigfloat_sqrt` model mirrors the fixed scaled-integer sqrt, half-way
  comparison, six rounding modes and accuracy field, and proves the dispatch
  and accuracy-selection laws above; it does not prove a theorem relating
  `bfSqrtValue` to a real-valued square root (e.g. inequalities against
  `sqrt`), so numeric correctness at that level remains a gap beyond the
  mirrored algorithm definition.
- `bigfloat_mant_exp` (`:389-415`) now computes the normalized binary
  exponent and mantissa in source, but only the inverse scaling side
  (`bfSetMantExp` and examples) is modeled; the exponent normalization
  algorithm itself is an unmodeled gap.
- `bigfloat_parse` (`:146-161`), `bigfloat_set_string` (`:118-144`),
  float64/32 conversions, int/int64/uint64/rat conversions,
  `bigfloat_min_prec`, `bigfloat_acc`, gob encode/decode, append and
  `bigfloat_text/format` are unmodeled.
- `bfCmp` is defined following source infinity/zero order, but only
  `bfCmp_self` is proved; full trichotomy/order transitivity is a gap.
- `bigfloat` precision is modeled as `Nat` (source `integer`); negative
  precision values and overflow bounds are not modeled.

Theorems (51):
`bfNew_prec_zero`, `bfNew_prec_pos`, `bfNew_fields`, `bfSetPrec_zero`, `bfSetPrec_pos`, `bfSetPrec_preserves_value`, `bfSetMode_mode`, `bfCopy_fields`, `bfSign_pos_inf`, `bfSign_neg_inf`, `bfSign_finite`, `bfSignBit_inf`, `bfSignBit_zero`, `bfNeg_inf_flip`, `bfNeg_zero_flip`, `bfNeg_nonzero_value`, `bfAbs_inf`, `bfAbs_finite`, `bfAdd_inf_same`, `bfAdd_inf_opposite`, `bfAdd_inf_left`, `bfAdd_inf_right`, `bfAdd_finite_result`, `bfAdd_finite_negZero`, `bfSub_eq_add_neg`, `bfMul_inf_zero_none`, `bfMul_finite_result`, `bfMul_finite_negZero_zero`, `bfMul_finite_negZero_nonzero`, `bfQuo_inf_inf_none`, `bfQuo_finite_inf_result`, `bfQuo_zero_den_none`, `bfQuo_finite_result`, `bfQuo_finite_negZero_zero`, `bfQuo_finite_negZero_nonzero`, `bfSqrt_neg_inf_none`, `bfSqrt_pos_inf`, `bfSqrt_negative_none`, `bfSqrt_zero`, `bfSqrt_pos_finite`, `bfSqrtExact_false_acc`, `bfSqrtExact_true_acc`, `bfSetMantExp_inf`, `bfSetMantExp_zero`, `bfSetMantExp_examples`, `bfString_pos_inf`, `bfString_neg_inf`, `bfString_neg_zero`, `bfString_zero`, `bfString_finite_nonzero`, `bfCmp_self`

---

## 7. `RingAlg` — `stdlib/core/data/ring.x` (26 theorems)

Source functions/lines modeled:
- `ring_new` (`ring.x:19-35`) root and per-node length/emptiness
  (`ringNewLen`, `ringNodeLen`, `ringIsEmptyLen`); after the follow-up fix
  every created node (root and non-root) receives `length = count`.
- `ring_len`/`ring_is_empty` (`:37-43`) cached length.
- `ring_move` (`:73-90`): index movement on a circular ring of length
  `len` (`ringMoveIndex` using `pos + n` modulo `len`).
- `ring_link` (`:92-115`): total cached length `ringLinkLen` (fail on empty
  ring, sum of lengths otherwise).
- `ring_unlink` (`:117-157`): removal count `ringUnlinkCount` and
  `(remaining, removed)` partition `ringUnlinkParts` (including `n <= 0`,
  empty, divisible and out-of-range cases).

Key laws and examples:
- New ring length: non-positive count gives zero, positive count gives the
  literal count and positive length (`ringNewLen_nonpos/pos/gt_zero`,
  examples); fixed per-node length equals root length
  (`ringNodeLen_eq_root`, `ringNodeLen_examples`); emptiness predicate
  (`ringIsEmptyLen_zero/pos`).
- Move index: empty ring leaves position; result always `< len`; zero steps
  leave a valid position; adding multiples of `len` is periodic; concrete
  forward/backward/period examples (`ringMoveIndex_empty/lt/zero_steps/
  period/examples`).
- Unlink count/partition: non-positive/empty cases return `none`; otherwise
  the count is in `1..len-1`, with exactly-divisible inputs returning
  `none`; every `some (rem,k)` satisfies `0 < k`, `0 < rem`,
  `rem + k = len` (`ringUnlinkParts_spec`), plus examples
  (`ringUnlinkParts_examples`).
- Link length: empty inputs return `none`, nonempty inputs return
  `some (a+b)` with total strictly larger than each side; commutativity of
  total length (`ringLinkLen_spec`, `ringLinkLen_comm`, examples).

Honest gaps:
- The actual circular doubly-linked list pointer graph (`next`/`prev`
  mutation, `ring_link` return node, `ring_unlink` relinking, `ring_do`
  traversal, `ring_set_value`/`get_value`) is not modeled; only cached
  length/move/unlink/link arithmetic is.
- `ring_new` is modeled by its resulting equal node lengths (`ringNodeLen`);
  the imperative node-construction loop and pointer wiring are not
  separately verified. The previous stale per-node length defect was fixed in
  source and is covered by `ringNodeLen` plus a regression test.
- `ring_move`'s source `%` sign convention is not separately modeled;
  because next/prev walk on a circular ring, the final node depends only on
  `(pos + n) mod len`, which is the modeled contract.

Theorems (26):
`ringNewLen_nonpos`, `ringNewLen_pos`, `ringNewLen_gt_zero`, `ringNewLen_examples`, `ringNodeLen_eq_root`, `ringNodeLen_examples`, `ringIsEmptyLen_zero`, `ringIsEmptyLen_pos`, `ringMoveIndex_empty`, `ringMoveIndex_lt`, `ringMoveIndex_zero_steps`, `ringMoveIndex_period`, `ringMoveIndex_examples`, `ringUnlinkCount_nonpos`, `ringUnlinkCount_empty`, `ringUnlinkCount_some`, `ringUnlinkCount_zero_rem`, `ringUnlinkCount_bounds`, `ringUnlinkParts_spec`, `ringUnlinkParts_examples`, `ringLinkLen_empty_left`, `ringLinkLen_empty_right`, `ringLinkLen_some`, `ringLinkLen_spec`, `ringLinkLen_comm`, `ringLinkLen_examples`

---

## 8. `BigIntXAlg` — `stdlib/core/math/bigintx.x` (65 theorems)

Source functions/lines modeled:
- `bigintx_bits_of` (`bigintx.x:18-34`) and `bigintx_from_bits`
  (`:36-46`): LSB-first Boolean bit lists `bitsAux`/`bitsOfNat` and
  `fromBits`.
- Fixed bitwise layer (`bigintx.x:48-196`): nonnegative helpers
  `bigintx_not_value` (`~x = -(x+1)`), `bigintx_and_nonneg`,
  `bigintx_or_nonneg`, `bigintx_xor_nonneg`, and general two's-complement
  `bigintx_and/or/xor/and_not/not` modeled by `intNot`, `intNotNat`,
  `intAnd`, `intOr`, `intXor`, `intAndNot` (with `bxAnd`, `bxOr`, `bxXor`
  for the nonnegative bit loops).
- `bigintx_pow_bigint` (`:433-...`): square-and-multiply `powLoop` /
  `bigintxPow` for non-negative exponents.
- `bigintx_set_bit` (`:201-218`): magnitude `setBitNat` (normalized
  quotient/remainder and `low = rem % mask`); any nonzero `bit_value`
  (including negative) now sets the bit.
- `bigintx_scan_digit_valid` (`:611-621`): `digitVal` with digit/letter
  ranges widened to `a..z`/`A..Z` (base 2..36), `scanDigitValid`.
- `bigintx_scan_clean_digits` (`:623-647`): `cleanScan`, `cleanDigits`
  (empty/leading/trailing/double underscore rejection and stripping).
- `bigintx_gob_encode`/`bigintx_gob_decode` (`:536-568`) header/sign model
  `bigintxGobHeader`, `bigintxGobHeaderEncoded`, `bigintxGobDecodeModel`
  with sign-byte validation and negative-zero rejection.

Key laws and examples:
- Bit-list roundtrip: `fromBits_bitsOfNat` (all Nat), `fromBits_bitsAux`
  with sufficient fuel, `bitsOfNat_zero`, `bitsOfNat_ne_nil`,
  `bitsOfNat_five`; `mod_two_bit`.
- List bitwise algebra for nonnegative helpers: `zipBits_comm` gives
  `bxAnd_comm`, `bxOr_comm`, `bxXor_comm`; idempotence `bxAnd_self`,
  `bxOr_self`; self-xor `bxXor_self`; zero laws `bxAnd_zero_left/right`,
  `bxOr_zero_left/right`, `bxXor_zero_left/right`;
  `natBitwise_examples` (5 & 3 = 1, 5 | 3 = 7, 5 ^ 3 = 6).
- Fixed signed two's-complement layer: `intNot_involutive` (double
  complement), `intNot_examples` (not 5 = -6, not -6 = 5, not 0 = -1),
  and `intBitwise_examples` covering mixed/both-negative operands
  (-7 & 3 = 1, -7 | 3 = -5, -7 ^ 3 = -6, -7 & ~3 = -8, -7 & -3 = -7,
  -7 | -3 = -3, -7 ^ -3 = 4, and symmetric operands).
- Digit validity characterization `scanDigitValid_spec` (valid iff digitVal
  in `[0, base)`), decimal/lowercase/uppercase letter acceptance including
  base-36 `G`/`Z`, invalid base-16 `G`/underscore rejection;
  `digitVal_lower_letter`, `digitVal_upper_letter`,
  `scanDigitValid_examples`.
- Cleaner empty/leading underscore theorems, singleton law
  `cleanDigits_single`, and concrete underscore cases
  (`cleanDigits_examples`).
- Power loop correctness: `powLoop_spec` proves square-and-multiply returns
  `result * base^e`; `bigintxPow_spec` gives `base^e` and examples.
- SetBit: nonzero/negative bit value sets the bit
  (`setBitNat_nonzero_sets_bit`, `setBitNat_neg_sets_bit`), clearing never
  exceeds input (`setBitNat_clear_le`), updated examples
  `setBitNat_examples` (including `setBitNat 4 2 (-1) = 4` and
  `setBitNat 0 1 (-1) = 2`).
- Gob header/sign: empty decode error, canonical one-byte zero accepted only
  for sign byte 0, one-byte `[1]` rejected (`bigintxGob_single_neg_none`),
  invalid sign bytes rejected, negative/positive nonzero decode laws, zero
  magnitude non-negative law, negative-zero payload rejection
  (`bigintxGob_negative_zero_mag_none`), and roundtrip
  `bigintxGob_roundtrip` using the encoded sign byte helper.

Honest gaps:
- The signed Int bitwise model is defined via the source's two's-complement
  reduction formulas and checked on concrete cases plus `intNot` involution;
  general laws such as commutation, associativity, De Morgan identities or
  bitwise self-idempotence for the full Int model are not proved.
- `bigintx_and_not`, `max_len`, `bigintx_divmod`, `bigintx_probably_prime`
  (Miller-Rabin/Fermat), `bigintx_jacobi`, `bigintx_set_frac`,
  `bigintx_text`, `bigintx_marshal_text`/`unmarshal_text`,
  `bigintx_fill_bytes`, `bigintx_parse_literal`/`int_from_string`,
  `bigintx_sign`, `bigintx_mod_sqrt`, `bigintx_round`,
  `bigintx_euclid_divmod/div/mod`, `bigintx_rem`, `bigintx_exp`,
  `bigintx_gcd_ext`, `bigintx_append`, `bigintx_set`,
  `bigintx_rand`, and `bigintx_scan` state machine are unmodeled or only
  partially represented by helper components.
- The gob model abstracts magnitude payload bytes as a `Nat` plus a length
  category (1 vs >1), proving sign-byte/empty/single-byte/negative-zero
  semantics; it does not model big-endian byte serialization of BigInt
  magnitudes.
- `bigintx_set_bit` still computes on the magnitude and reapplies the sign;
  negative-operand two's-complement SetBit parity beyond the requested
  `bit_value` fix is not separately modeled or claimed.
- `cleanDigits_examples` covers the underscore cases; a full `cleanScan`
  no-underscore/preservation proof for all valid strings is not included.
- `powLoop`/`bigintxPow` assume a natural exponent; source `BigInt`
  negative exponent behavior (unchecked in `bigintx_pow_bigint`) is not
  modeled.

Theorems (65):
`mod_two_bit`, `fromBits_bitsAux`, `fromBits_bitsOfNat`, `bitsOfNat_zero`, `bitsOfNat_ne_nil`, `bitsOfNat_five`, `zipBits_nil_left`, `zipBits_nil_right`, `map_false_comm`, `zipBits_comm`, `bxAnd_comm`, `bxOr_comm`, `bxXor_comm`, `zipBits_and_idem`, `zipBits_or_idem`, `bxAnd_self`, `bxOr_self`, `fromBits_zipBits_xor_self`, `bxXor_self`, `fromBits_map_false`, `bxAnd_zero_left`, `bxAnd_zero_right`, `map_false_or`, `bxOr_zero_left`, `bxOr_zero_right`, `map_false_xor`, `bxXor_zero_left`, `bxXor_zero_right`, `natBitwise_examples`, `intNot_involutive`, `intNot_examples`, `intBitwise_examples`, `digitVal_decimal`, `digitVal_lower_hex`, `digitVal_upper_hex`, `digitVal_lower_letter`, `digitVal_upper_letter`, `digitVal_other`, `digitVal_underscore`, `scanDigitValid_spec`, `scanDigitValid_decimal`, `scanDigitValid_lower_hex`, `scanDigitValid_upper_hex`, `scanDigitValid_underscore_false`, `scanDigitValid_examples`, `cleanDigits_empty`, `cleanDigits_leading_underscore`, `cleanDigits_single`, `cleanDigits_examples`, `powLoop_spec`, `bigintxPow_spec`, `bigintxPow_examples`, `setBitNat_neg_sets_bit`, `setBitNat_nonzero_sets_bit`, `setBitNat_clear_le`, `setBitNat_examples`, `bigintxGob_empty_none`, `bigintxGob_single_zero`, `bigintxGob_single_neg_none`, `bigintxGob_invalid_sign_none`, `bigintxGob_decode_neg`, `bigintxGob_decode_pos`, `bigintxGob_decode_zero_mag`, `bigintxGob_negative_zero_mag_none`, `bigintxGob_roundtrip`

---

## 9. `BigXAlg` — `stdlib/core/math/bigx.x` (15 theorems)

Source functions/lines modeled:
- `bigx_gob_encode` (`bigx.x:14-21`) header `2`/`3`,
  `bigx_gob_decode` (`:23-42`) version `header >> 1 == 1`, low sign bit,
  and empty data now returning an `invalid_input` error (matching
  `bigintx`): `bigxGobHeader`, `bigxGobVersion`, `bigxGobSignBit`,
  `bigxGobDecodeModel`.
- `bigx_scan` (`:61-152`) prefix/base classification and underscore
  stripping for all bases (including explicit bases), modeled by
  `stripUnderscore`, `hasUnderscore`, `bigxScanClassify` (malformed
  underscore rejection is tested in source; the classifier strips).

Key laws and examples:
- Header constants/version/sign: `bigxGobHeader_values`,
  `bigxGobHeader_version`, `bigxGobHeader_sign`.
- Decode laws: empty returns `none` (`bigxGob_decode_empty_none`), bad
  version returns `none` (`bigxGob_decode_bad_version`), valid version
  returns sign-adjusted magnitude (`bigxGob_decode_valid`), roundtrip
  `bigxGob_roundtrip`, and empty-data consistency with `bigintx`:
  `gob_empty_consistent` (both `none`).
- Underscore stripping removes all underscores and cannot increase length
  (`stripUnderscore_no_underscore`, `stripUnderscore_length_le`).
- Classification: explicit base keeps its base and strips underscores
  (`bigxScanClassify_explicit_base`,
  `bigxScanClassify_explicit_strips_underscore`), including decimal and
  base-36 examples; prefix cases `0x/0X`, `0b/0B`, `0o/0O`
  (`bigxScanClassify_prefixes`); concrete decimal/octal/hex examples; and
  zero-base result bases are only `2,8,10,16`
  (`bigxScanClassify_zero_base_valid`).

Honest gaps:
- `bigx_rand` (`bigx.x:44-59`) is represented only by its mask/mod bound in
  `RandomAlg.bigx_rand_mod_lt`; state seeding/rejection is not modeled here.
- `bigx_gob_encode` payload uses `bigint.bytes(x)` in source; the model
  abstracts payload bytes as a magnitude and length category, matching the
  header/version/sign/empty semantics but not Go byte encoding.
- `bigx_scan` sign handling, empty/no-digit errors, malformed underscore
  errors (leading/trailing/double), base range diagnostics and final
  `bigint.parse_base` conversion are not modeled in `bigxScanClassify`; the
  model covers prefix/base classification and underscore stripping, while
  `BigIntXAlg.cleanDigits` separately models underscore-placement rules and
  the regression test exercises them.
- No direct theorem is attached to the `bigx_scan` leading-zero octal case
  beyond examples; arbitrary prefix-plus-character full parser behavior is
  a gap. Explicit base prefixes (e.g. base 16 with `0x`) remain governed by
  `bigint.parse_base` in source; tests cover valid base-10/2/16/36 digits and
  explicit-base underscores.

Theorems (15):
`bigxGobHeader_values`, `bigxGobHeader_version`, `bigxGobHeader_sign`, `bigxGob_decode_empty_none`, `bigxGob_decode_bad_version`, `bigxGob_decode_valid`, `bigxGob_roundtrip`, `gob_empty_consistent`, `stripUnderscore_no_underscore`, `stripUnderscore_length_le`, `bigxScanClassify_explicit_base`, `bigxScanClassify_prefixes`, `bigxScanClassify_examples`, `bigxScanClassify_explicit_strips_underscore`, `bigxScanClassify_zero_base_valid`

---

## 10. Axiom audit

Using a temporary copy of the file (outside the repository, removed after the
check) with `#print axioms` for 30 representative theorems across all nine
namespaces, the Lean kernel reported either:

- `does not depend on any axioms`, for example
  `ComplexAlg.cxPolar_rect`,
  `RandomAlg.crand_prime_bits9_cross_byte_mask`,
  `RandomAlg.bigx_rand_mod_lt`,
  `DecimalAlg.cdecParseBody_append`,
  `DecimalAlg.cdecParseFinite_accept_123_45e2`,
  `BigFloatAlg.bfSetMantExp_examples`,
  `RingAlg.ringNodeLen_examples`, and
  `BigIntXAlg.intBitwise_examples`; or
- dependence only on Lean's standard core axioms `[propext]`,
  `[propext, Classical.choice]`, or
  `[propext, Classical.choice, Quot.sound]` (from `Init`/`by_cases`/tactic
  automation), for example `IntAlg.gcdFuel_spec`,
  `IntAlg.isqrt_spec`, `IntAlg.powMod_spec`,
  `ComplexAlg.cxNormSqr_mul`,
  `RandomAlg.primeSecondByteSetMask_lt256`,
  `RandomAlg.wideAccepted_bug_lt_neg`,
  `DecimalAlg.trimLoop_spec`, `BigRatAlg.qnorm_spec`,
  `BigRatAlg.ratAdd_spec`, `BigFloatAlg.bfAdd_inf_same`,
  `BigFloatAlg.bfMul_finite_negZero_zero`,
  `BigFloatAlg.bfQuo_finite_negZero_zero`,
  `BigFloatAlg.bfSqrt_pos_finite`,
  `RingAlg.ringMoveIndex_period`,
  `BigIntXAlg.fromBits_bitsOfNat`, `BigIntXAlg.powLoop_spec`,
  `BigIntXAlg.setBitNat_neg_sets_bit`,
  `BigIntXAlg.bigintxGob_roundtrip`, `BigXAlg.bigxGob_roundtrip`,
  `BigXAlg.gob_empty_consistent`, and
  `BigXAlg.bigxScanClassify_explicit_strips_underscore`.

No custom axioms are introduced. The file contains no unfinished proof
steps or custom axiom declarations, and uses no kernel-bypass decision
procedure.

---

## 11. Follow-up source fixes, tests, and remaining findings

Exact paths are relative to the repository root. The follow-up round fixed the
concrete defects reported in the original ledger where feasible and added
focused regression coverage. Modified source files:
`stdlib/core/math/crand.x`, `stdlib/core/math/bigintx.x`,
`stdlib/core/math/bigrat.x`, `stdlib/core/math/bigfloat.x`,
`stdlib/core/math/bigx.x`, and `stdlib/core/data/ring.x`.
Modified/new tests: `test/stdlib/math_regression_test.x` (new), plus
expectation updates in `test/stdlib/bigx_test.x` and
`test/stdlib/container_ext_test.x`. `stdlib/core/math/random.x` was not
modified (see item 3). No compiler runtime or `XDesign.lean` was edited.

1. **Negative shift in `crand_prime` for `bits ≡ 1 (mod 8)` — FIXED**
   (`stdlib/core/math/crand.x:137-162`). Instead of unconditionally evaluating
   `1 << (6 - excess)` (negative for bits 9, 17, 25, ...), the source now
   computes `valid_first_bits = 8 - excess`: when it is `>= 2` both top bits
   are set in the first byte; when it is `1` (bits 9/17/...) only bit 0 of the
   first byte is set and bit 7 of the second byte receives the second top bit.
   Parity is now applied to the last (least significant) byte, fixing the
   big-endian odd-bit placement for multi-byte candidates. Formal laws:
   `RandomAlg.primeValidFirstBits_*`,
   `RandomAlg.primeFirstByteSetMask_lt256`,
   `RandomAlg.primeSecondByteSetMask_lt256`,
   `RandomAlg.crand_prime_bits9_cross_byte_mask`,
   `RandomAlg.crand_prime_bits17_cross_byte_mask`,
   `RandomAlg.crand_prime_bits16_in_byte_mask`,
   `RandomAlg.primeShiftB_nonneg_of_valid_ge_two`. Regression tests cover
   primes of 9/16/17 bits. Remaining gap: the prime-search loop and
   Miller-Rabin body are unmodeled; the formal laws cover top-bit/parity mask
   arithmetic.

2. **Negative BigInt bitwise operations — FIXED** (`stdlib/core/math/bigintx.x:48-196`).
   The source now implements Go `math/big` two's-complement semantics:
   `~x = -(x+1)` and general `and/or/xor/and_not/not` reduce negative
   operands through nonnegative bit loops using De Morgan/complement
   identities. Examples: `-7 & 3 = 1`, `-7 | 3 = -5`, `-7 ^ 3 = -6`,
   `~0 = -1`. Formal witnesses:
   `BigIntXAlg.intNot_involutive`, `BigIntXAlg.intNot_examples`, and
   `BigIntXAlg.intBitwise_examples`; the positive helper laws remain
   (`bxAnd_comm`, etc.). Regression tests cover mixed-sign and both-negative
   operands. Remaining gap: general algebraic laws for the Int model beyond
   involution and concrete examples are not proved.

3. **Wide rejection bound edge in `random.x` — OUT OF REPRESENTABLE DOMAIN**
   (`stdlib/core/math/random.x:132-144`). The mathematical Int model still
   has the witness `RandomAlg.wideAccepted_bug_lt_neg` for
   `bound > INTEGER_MAX + 1`, where `accepted_maximum` would be `-1`.
   Source `random.x` was not changed because `bound` is a signed X `integer`
   with maximum `limits.INTEGER_MAX`; no representable positive bound can
   exceed `INTEGER_MAX`, so the nontermination path is unreachable without a
   wider caller type or overflow. The model records this caveat honestly.

4. **Gob decode length-1 sign-byte quirk and empty-data inconsistency —
   FIXED** (`bigintx.x:536-568`, `bigx.x:23-42`). `bigintx_gob_decode` now
   validates the sign byte (0 or 1), accepts a one-byte payload only for the
   canonical zero encoding `[0]`, rejects `[1]` as negative zero, and rejects
   invalid sign bytes and sign-1/zero-magnitude payloads.
   `bigx_gob_decode` now returns an `invalid_input` error for empty data,
   matching `bigintx_gob_decode`. Formal laws:
   `BigIntXAlg.bigintxGob_single_zero`,
   `BigIntXAlg.bigintxGob_single_neg_none`,
   `BigIntXAlg.bigintxGob_invalid_sign_none`,
   `BigIntXAlg.bigintxGob_negative_zero_mag_none`,
   `BigIntXAlg.bigintxGob_roundtrip`,
   `BigXAlg.bigxGob_decode_empty_none`, and
   `BigXAlg.gob_empty_consistent`. Regression tests cover one-byte, negative
   zero, bad sign, and empty-data cases; `bigx_test.x` was updated. Remaining
   gap: magnitude byte serialization/deserialization is abstracted as Nat.

5. **`bigintx_set_bit` negative `bit_value` acted like clearing — FIXED**
   (`stdlib/core/math/bigintx.x:201-218`). Any nonzero `bit_value` (negative
   or positive) now sets the bit; only zero clears it. Formal laws:
   `BigIntXAlg.setBitNat_nonzero_sets_bit`,
   `BigIntXAlg.setBitNat_neg_sets_bit`, and updated
   `BigIntXAlg.setBitNat_examples`; regression tests cover negative
   `bit_value` set/clear cases. Remaining gap: source still computes SetBit
   on the magnitude and reapplies the sign (not remodelled beyond the
   requested `bit_value` fix).

6. **BigRat exponent parser skipped non-digits — FIXED**
   (`stdlib/core/math/bigrat.x:133-146`). The exponent parser now rejects an
   empty exponent after an optional sign and returns `invalid_input` for any
   non-digit character instead of silently skipping it. Regression tests
   reject `"1e"`, `"1e+"`, `"1e-"`, `"1e2x"`, `"1e2.5"` and accept
   `"1e+2"`/`"1e-2"`. Remaining gap: the full string parser is still
   unmodeled in Lean (only scaling loops are modeled).

7. **`bigintx_scan_digit_valid` letters capped at A-F — FIXED**
   (`stdlib/core/math/bigintx.x:611-621`). `digitVal` now recognizes full
   `a..z`/`A..Z` ranges, so values 10..35 validate whenever `< base`
   (`scanDigitValid 71 36 = true` for `G`, `scanDigitValid 90 36 = true` for
   `Z`, and `scanDigitValid 71 16 = false`). Formal laws:
   `BigIntXAlg.digitVal_lower_letter`, `BigIntXAlg.digitVal_upper_letter`,
   updated `scanDigitValid_examples`; regression tests cover base-36 `Z`/`z`
   and rejection of out-of-base letters. Note `bigx_scan` uses
   `bigint.parse_base` directly, which already handled bases to 36.

8. **`bigx_scan` stripped underscores only for base 0 — FIXED**
   (`stdlib/core/math/bigx.x:80-152`). Underscores are now validated and
   removed for every base, including explicit bases; leading, trailing and
   consecutive underscores are rejected. Formal model
   `BigXAlg.bigxScanClassify` now strips underscores for explicit bases
   (`bigxScanClassify_explicit_base`,
   `bigxScanClassify_explicit_strips_underscore`,
   `bigxScanClassify_examples`). Regression tests cover `"1_000"` base 10,
   `"0x1_0"` base 0, `"1_010"` base 2, and malformed leading/trailing/double
   underscores. Remaining gap: the classifier does not model the scan error
   returns or final `parse_base` call; `BigIntXAlg.cleanDigits` models
   underscore placement rules separately.

9. **BigFloat stubs, sqrt truncation, and signed-zero multiply — FIXED**
   (`stdlib/core/math/bigfloat.x:256-307, 389-494, 496-506`).
   - `bigfloat_mant_exp` now returns normalized `(mantissa, exp)` with
     `0.5 <= |m| < 1`; `bigfloat_set_mant_exp` scales by `2^exp`.
   - `bigfloat_sqrt` now computes `floor(sqrt(num*2^(2p)/den))`, compares
     the exact half-way point `4A` vs `den*(2q+1)^2`, applies all six
     rounding modes, and sets `acc` to Exact/Above/Below. The model
     `BigFloatAlg.bfSqrt*` mirrors this and proves dispatch/accuracy laws
     (`bfSqrt_pos_inf`, `bfSqrt_zero`, `bfSqrt_pos_finite`,
     `bfSqrtExact_true_acc`, `bfSqrtExact_false_acc`).
   - finite `bigfloat_mul` and `bigfloat_quo` now set `neg_zero` from
     `signbit(a) != signbit(b)` when the result is zero and clear it
     otherwise; infinity branches clear it; finite/inf quotient uses
     `signbit`. The old locking theorem `bfMul_preserves_negZero` was
     replaced by `bfMul_finite_negZero_zero/nonzero` and
     `bfQuo_finite_negZero_zero/nonzero`; `bfSetMantExp_*` covers scaling.
   - Regression tests check `-0 * 3 = -0`, `-0 * -3 = 0`,
     `0 * -3 = -0`, corresponding quotients, MantExp/SetMantExp roundtrip
     examples, and sqrt modes/tie cases (`sqrt` of 2 at prec 2 and rational
     tie 1.5625). Remaining gaps: `bigfloat_mant_exp` exponent algorithm is
     not modeled (only scaling); source finite add/mul/quo still use exact
     rationals without precision rounding; sqrt formal model mirrors source
     but does not prove real-sqrt inequalities; non-decimal parse and string
     formatting remain unmodeled.

10. **Ring cached-length initialization quirk — FIXED**
    (`stdlib/core/data/ring.x:23-33`). `ring_new` now initializes both the
    root and every other node with `length: count`, so `ring_len`/`ring_move`
    work on non-root nodes. Formal model: `RingAlg.ringNodeLen_eq_root` and
    `RingAlg.ringNodeLen_examples`; regression tests check lengths of
    next/prev nodes and moving from a non-root node, and
    `container_ext_test.x` expectations were updated from stale `1` to `3`.
    Remaining gap: pointer wiring/link/unlink traversal are unmodeled.

11. **BigRat zero-denominator representation divergence — NOT CHANGED**
    (`stdlib/core/math/bigrat.x:21-46`, `:267-272`). `bigrat_new` returns
    `Rat(0,0)` for zero denominator, while `bigrat_reduce` calls
    `_runtime_fail`; the model's `qnorm` follows the `(0,0)` sentinel
    (`qnorm_zero_den`). This entry-point divergence remains documented, not
    changed in the follow-up.

Other remaining model gaps not tied to a fixed defect: source `bigfloat`
precision/mode rounding in add/mul/quo, `bigintx_scan` full scanner state
machine, `bigx_scan` full error/prefix parser, `bigrat` full string/float
formatting, `crand_prime` probabilistic test/loop, compressed/pointer state
models for ring, and the per-module gaps enumerated in sections 1-9.

---

## 12. Deepening round: complex algebra, rational normalization/comparison, ring move algebra

`StdlibMath2.lean` now contains **454 theorem declarations** (up from 422; +32).
All additions compile with `lake env lean XDesign/StdlibMath2.lean` (exit 0)
using Lean core only; no `sorry`/`admit`/custom axioms.

### `ComplexAlg2` (21 theorems)
New models/lemmas on the Gaussian-integer `Cx` camera: full ring laws beyond
the earlier norm/dot identities: `cxAdd_assoc`, `cxAdd_comm`, `cxAdd_zero`,
`cxMul_zero_left`, `cxMul_zero_right`, `cxMul_one_left`, `cxMul_one_right`,
`cxMul_comm`, `cxMul_assoc`, `cxMul_add_left`, `cxMul_add_right`, `cxNeg_add`,
`cxSub_add_cancel`, `cxConj_add`, `cxConj_mul`, `cxConj_zero`,
`cxNormSqr_mul_axis` (alias of Brahmagupta law), `cxDivExact_re`,
`cxDivExact_im`, `cxDivExact_examples`, `cxMul_conj_real`.

Honest remaining gaps: exact `complex_div` cancellation (Smith scaling)
theorems, reciprocal/nth_root, float NaN/Inf/polar semantics, and general
complex-root/pow identities remain unmodeled; `cxDivExact_mul_cancel` was not
proved (left as gap).

### `BigRatAlg2` (9 theorems)
Modeled new facts about `qnorm`/`QRat`: `qnorm_coprime` (reduced numerator and
denominator coprime for positive denominator), `qnorm_neg_pos_den`
(`qnorm (-n) d = ratNeg (qnorm n d)`), `ratNeg_pos_num_den`,
`ratSign_ratNeg` (negation negates the sign), `ratCmp_self_le`,
`ratCmp_refl_iff`, `ratCmp_trichotomy`, `ratIsInt_false_iff`, `ratIsInt_num`.

Honest remaining gaps: `ratAdd`/`ratSub`/`ratMul`/`ratQuo` value
associativity/distributivity laws and decimal-parser/round-half-away
equivalences are not added in this round; `qnorm_coprime` covers positive
denominators only.

### `RingAlg2` (2 theorems)
New circular-index algebra: `ringMoveIndex_add` (moving `n` then `k` equals
moving `n + k`; `(pos+n)%len` plus `k` modulo `len` without relying on
overflow) and `ringMoveIndex_mul_len` (multiple-of-length move equals zero
move). Honest gaps: pointer-level link/unlink models, `ring_do`, and
negative-step remainder sign convention remain as before.

### Axiom audit for this round
Temporary `#print axioms` checks on representative new theorems
(`ComplexAlg2.cxMul_assoc`, `BigRatAlg2.qnorm_coprime`,
`BigRatAlg2.ratCmp_trichotomy`, `RingAlg2.ringMoveIndex_add`) show dependence
only on standard core axioms (`propext`, `Classical.choice`, `Quot.sound`) or
no axioms; no `sorryAx` and no custom axioms are introduced.
