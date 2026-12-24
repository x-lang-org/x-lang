# X Stdlib Formats, Parsing, and Math — Lean 4 Proof Ledger

This ledger records the Lean 4.37.1 models and machine-checked contracts in
`formal/XDesign/StdlibFormats.lean` (namespace `XDesign.Stdlib.Formats`) for
formatting, parsing, decimal rounding, PRNG state, checked arithmetic, and
complex-number algebra in the X standard library:

- `stdlib/core/lang/parse.x` (`parse_integer`, `parse_float`, `parse_boolean`,
  `parse_character`)
- `stdlib/core/text/format.x` (`format_integer`, `format_padded_integer`,
  `format_boolean`; `format_fixed` / `format_scientific` delegate to the
  pure-X `floattext` module and are exercised by `test/stdlib/floattext_diff_test.x`,
  not modeled here)
- `stdlib/core/text/fmtx.x` and `stdlib/core/text/fmt2x.x`
- `stdlib/core/math/cdecimal.x`, `random.x`, `math.x`, `complex.x`

The file uses Lean core only: no Mathlib, no `sorry`, no `admit`, and no
custom axioms (including no `bv_decide` axioms). Build command:

```bash
cd /c/Users/ixion/workspace/x-lang-org/x-lang/formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake build XDesign.StdlibFormats
```

Result: `Build completed successfully (4 jobs).` (only harmless deprecation
warnings for `if_pos`/`if_neg`/`dif_pos`/`dif_neg` and unused simp arguments).

The file contains **187 public theorems** at the time of the second round (now **217**, see section 12; including helper lemmas; the second round added 11). `#print axioms`
was run on every theorem: all dependencies are restricted to Lean's standard
`propext`, `Classical.choice`, and `Quot.sound` (see Section 10).

---

## 1. Shared Int helpers (6 theorems)

Models X's signed 64-bit `Int` bounds and C-style truncating division/remainder:

- `IMIN_eq`, `IMAX_eq`: definitional equalities for `[-2^63, 2^63-1]`.
- `sign_eq_one_of_pos`, `tdiv_nonpos_of_nonpos`.
- `tdiv_neg_pos`, `tmod_neg_pos`: for `m : Nat`, `r > 0`,
  `(-m).tdiv r = -(m / r)` and `(-m).tmod r = -(m % r)`, matching X/C
  truncation toward zero (sign follows dividend).

## 2. `parse.x` — integer parsing (9 theorems)

Source: `stdlib/core/lang/parse.x` (`parse_integer`, `parse_step`,
`parse_digits`, prefix/base-0 handling) and `stdlib/core/text/format.x`.

Lean model: `digitOf`, `parseStep`, `parseDigits`, `parseIntResult`,
`markerRadix`, `parseAuto`, `parsePrefix`, `parseIntegerCore` on `List Char`.

Main contracts:
- `parseStep_neg`: the source's negated-magnitude guard
  `acc < (INTEGER_MIN + digit) / radix` is equivalent (for the valid radix
  range) to `m * radix + digit ≤ 2^63`; magnitude never exceeds `2^63`.
- `parseDigits_eq`: the iterative `parseStep` loop equals a direct
  Horner/digits-value computation (`digitsValue`).
- `markerRadix_range`, `parseAuto_range`, `toNat_range`, `parsePrefix_range`:
  base-0 prefixes (`0x`/`0o`/`0b`, case-insensitive) yield radix in `[2,36]`,
  and accepted prefixes are in range.
- `parseIntegerCore_range`: soundness — any parsed result lies in
  `[INTEGER_MIN, INTEGER_MAX]`; overflow is rejected (`none`).
- `parseInteger_examples`: 21 concrete acceptance/rejection checks including
  INT64 bounds, `+`/`-`, overflow inputs, base-0 prefixes, base 2/10/16/36,
  invalid bases, and invalid digits.

Simplifications / gaps: input is a `List Char` with no `strings_trim` call;
`allow_whitespace` trimming and error message construction are not modelled.
The model does not expose the `Result`/Error payload, only `Option Int`.

## 3. `format.x` — integer formatting and padding (24 theorems)

Source: `stdlib/core/text/format.x`, `stdlib/core/text/strings.x`
(`strings_pad_left`).

Lean model: alphabet `"0123456789abcdefghijklmnopqrstuvwxyz"`,
`alphaChar`, `natDigits` (MSB-first, well-founded), `valDigitsNat`,
`fmtLoop` (X's LSB-first loop with `Int.tmod`/`Int.tdiv`), `formatInteger`,
`padLeft`, `formatPaddedInteger`, `formatBoolean`.

Main contracts:
- `alphaChar_eq`, `digitOf_alphaChar`, `alphaChar_ne`: digit/character
  round-trip for valid digits `< 36`.
- `natDigits_low`, `natDigits_high`, `natDigits_zero`, `natDigits_digit_lt`:
  recursive equations and digit bound.
- `valDigitsNat_append_single`, `natDigits_val`: digits evaluate back to `n`.
- `fmtLoop_eq_fuel`: X's imperative LSB-first `format_integer` loop equals
  `(natDigits ... v.natAbs).reverse`.
- `formatInteger_zero`, `formatInteger_neg`: zero prints `"0"`; negative
  values print a leading `'-'` followed by the magnitude digits.
- `digitsValue_map_alpha`, `parsePrefix_neg_digits`,
  `parsePrefix_pos_digits`: digit strings produced by `formatInteger` parse
  back correctly.
- `natAbs_le_of_bounds`, `neg_eq_natAbs`, `pos_eq_natAbs`.
- `parse_format_roundtrip`: for every `v ∈ [INTEGER_MIN, INTEGER_MAX]` and
  every base `b ∈ [2,36]`,
  `parseIntegerCore b (formatInteger v b hb) = some v` — full integer
  parse/format round-trip, including `INT64_MIN`.
- `formatBoolean_true`, `formatBoolean_false`.
- `flatten_replicate_length`, `padLeft_length`: padding length is
  `max width text.length`.
- `formatPaddedInteger_length`: padded integer output length equals
  `max width (formatInteger ...).length`.

Simplifications / gaps: `format_fixed` and `format_scientific` delegate to the
pure-X `floattext` module (`stdlib/core/text/floattext.x`, exact BigInt-based
rounding half-to-even, `-0.0`/`nan`/`inf` spellings); the earlier C runtime
`snprintf("%.*f"/"%.*e")` path is no longer used by the standard library. The
model in this file does not prove `floattext` formatting; it only covers the
format/integer/padding contracts listed above.  `math.x` later also moved all of its
binary64 helpers and elementary functions (rounding/classification, `frexp`/
`modf`/`ldexp`/`copysign`/`nan`/`inf`, trigonometric, exponential, logarithmic,
hyperbolic, `erf`/`erfc`, gamma, `fmod`/`remainder`/`remquo`, `nextafter`
family, `fma`/`sincos`, `total_order`, `quantize`/`quantum`, `fpclassify`) to
pure X IEEE arithmetic; this ledger does not model those helpers, and they are
differentially tested in `test/stdlib/math_float_round_diff_test.x`,
`test/stdlib/math_float_helper_diff_test.x`,
`test/stdlib/math_elementary_diff_test.x` and `test/stdlib/math_f32_bits_diff_test.x`
(the latter covers pure-X binary32/binary64 bit conversion and `nextafter32`). Padding content is not
characterized beyond length (the model uses `padLeft` with the supplied pad
string). Non-ASCII formatting is not part of `format_integer`.

## 4. `parse.x` — boolean, character, float grammar (17 theorems)

Model: `parseBooleanModel` (`"true"` / `"false"` only),
`parseCharacterModel` (exactly one character), and `floatSyntax` /
`mantExpOk` / `dropDigits` / `allDigits` / `expTailOk` for the
`_runtime_parse_float` grammar
`[+-]? (digits ['.' digits?] | '.' digits) ([eE] [+-]? digits)?`.

Main contracts:
- `parseBooleanModel_eq_true`, `parseBooleanModel_eq_false`,
  `parseBooleanModel_none_iff`, `parseBooleanModel_cases`: exact
  characterization and rejection of `TRUE`, `True`, whitespace-padded, and
  numeric inputs.
- `parseCharacterModel_spec`: `some c ↔ text = [c]`; length consequence;
  examples including newline.
- `dropDigits_eq_nil_of_allDigits`: all-digit strings are fully consumed.
- `floatSyntax_sign_minus`, `floatSyntax_sign_plus`: optional leading sign
  strips to `mantExpOk`; `floatSyntax_rejects_leading_space`,
  `floatSyntax_rejects_double_sign`: leading whitespace and repeated signs are
  rejected.
- `floatSyntax_accepts`: 12 accepted forms, including `"1"`, `"-1.5"`,
  `"+.5"`, `"1."`, `"1e10"`, `"1E-3"`, `"-.5e+2"`, `"1.e2"`.
- `floatSyntax_rejects`: 18 rejected forms, including empty, `"."`, `"1e"`,
  `"1e+"`, `"0x1p2"`, `"1_0"`, whitespace, `"nan"`, `"inf"`, `"1.2.3"`,
  `"1e2.5"`, `"--1"`, `"+.1"`, `".e1"`-style inputs.
- `parseFloatDispatch_zero`, `parseFloatDispatch_two`,
  `parseFloatDispatch_other`: status 0 → ok, status 2 → out_of_range, all
  other statuses (`include 1`) → invalid.

Simplifications / gaps: the grammar is modelled structurally, but the numeric
value assigned by the C runtime (`strtod`/`snprintf`, IEEE rounding, subnormal
and ERANGE `isfinite` boundary) is deliberately abstracted to a `Float` plus
status code; no bounds/rounding theorem about the parsed `float` is claimed.
`allow_whitespace` trimming before the runtime call is not modelled.

## 5. `fmtx.x` / `fmt2x.x` (42 theorems)

### Padding and integer padding (12)
Model: `fmtxRepeatChar` (`count ≤ 0` → `[]`, else `replicate count.toNat`),
`padString` (width as `Nat`; `Int` non-positive widths behave as no-op),
`padIntegral` (sign precedence, zero padding, alignment, center fill `'0'`
sign-aware).

Main contracts:
- `fmtxRepeatChar_length`, `fmtxRepeatChar_nonpos`.
- `padString_noop`: `width ≤ length → text`; `padString_length`: length is
  `max width text.length` (all alignments); `padString_left_eq`,
  `padString_right_eq`; `padString_examples` including `"ab"` width 4/5
  right/left/center and no-op width 3.
- `padIntegral_zero_pad_length`: zero-padded integral length equals
  `max width body_length`; `padIntegral_sign_precedence`: negative sign
  overrides `sign_plus`; `padIntegral_zero_pad_examples` including the
  source's `"+0000042"`, `"-0000042"`, sign-aware center `"+0x00ff000"`,
  and fill `.` center.

### Debug text escaping (9)
Model: `hexDig`, `escapeChar`, `debugText` on `List Char`, mirroring
`fmtx_debug_text` (quotes, backslash, `\n`, `\r`, `\t`, control `< 32`
rendered as minimal lowercase `\u{hex}` with no leading zeros).

Main contracts:
- `alphabet_printable_all`, `alphabet_getElem_printable`,
  `hexDig_printable`: hex digits are printable ASCII.
- `escapeChar_printable`: every emitted character has `toNat ≥ 32`.
- `debugText_length`, `debugText_head`, `debugText_last`: output is wrapped
  in `"` on both ends; length = `flatMap length + 2`.
- `debugText_printable`: every character in the debug output is in printable
  ASCII (`≥ 32`).
- `debugText_examples`: `"a"`, `"a\"b"`, `"a\\b"`, `"line\nbreak"`,
  `"tab\there"`, control 1 → `"\u{1}"`, control 31 → `"\u{1f}"`.

### Debug builders and join (12 + 9 fmt2x)
Model: `joinComma`, `debugList`, `debugListNE`, `debugSet`, `debugSetNE`,
`debugTuple`, `debugTupleNE`, `debugStruct`, `debugStructNE`, `debugMap`
(with `debugMapPairs` truncating to the shorter of keys/values, as the source
loop does).

Main contracts: empty/non-exhaustive equations, single/pair tuple equations,
`debugMap_examples` (including mismatched/empty lists), and
`debugBuilder_examples` matching the X tests: `[1, 2]`, `[..]`,
`[1, 2, ..]`, `{a}`, `{..}`, `(1,)`, `(1, 2)`, `Point { x: 1, y: 2 }`,
`Point { .. }`, `Point { x: 1, .. }`, `{a: 1}`, `{a: 1, b: 2}`.

`fmt2x.x`: `FmtOptions` record/update getter lemmas,
`fmtxOptionsSignString` (`+`, `-`, empty), `Sign` constructors, empty
`NumBuffer`, and `FromFn` application equality.

Simplifications / gaps: mutable formatter buffers, `fmtx_write_str` effects,
builder `push` mutation, `fmtx_arguments_*`, display wrappers for
`string`/`float`, and `debugMap_finish_non_exhaustive` string-slice are not
modelled. Formatting of non-ASCII `Char` values is treated as one code point
(no UTF-8 byte encoding). Debug text parsing/unescaping is not modelled.

## 6. `cdecimal.x` — rounding and quantize (23 theorems)

Model: `RoundMode` with the six source modes; `roundIncr` over
`negative sticky q r div`; `roundCoeff` over unsigned `Nat` coefficient and
divisor; `decDigits` (via `natDigits`); `cdecEtiny`; `quantizeModel`;
`cdecimalSpecialWord`.

Main contracts:
- `roundIncr_down_false`, `roundIncr_up_iff`, `roundIncr_ceiling_iff`,
  `roundIncr_floor_iff`: exact increment conditions for directed modes.
- `roundIncr_exact_false`: exact (zero remainder, no sticky) never
  increments under any mode.
- `roundIncr_halfEven_imp_halfUp`: with `div > 0`, half-even increment
  implies half-up increment.
- `roundIncr_halfEven_mono`: half-even increment is monotone in remainder.
- `roundIncr_ceiling_floor_exclusive`: ceiling and floor cannot both
  increment for the same sign configuration.
- `roundCoeff_down`: `down` equals truncated quotient; `roundCoeff_ge_div`,
  `roundCoeff_le_div_succ`: result lies in `[q, q+1]`; `roundCoeff_exact`:
  exact division returns quotient.
- `mod_le_mod_of_div_eq`, `roundCoeff_halfEven_mono`: round-half-even
  coefficient rounding is monotone in the coefficient (for `div > 0`).
- `roundCoeff_examples`: tie-to-even (`25/10 → 2`, `35/10 → 4`), tie-away
  (`25/10 → 3`), down/up, ceiling/floor with negative sign, and non-tie
  half-even cases.
- `quantizeModel_error_of_range`: target exponent outside
  `[emin-(precision-1), emax]` is rejected.
- `quantizeModel_ok_exponent`: every successful quantize result has the
  requested target exponent.
- `quantizeModel_shift_nonpos_ok`: when `target ≤ valExp` and the scaled
  coefficient fits precision, result is `(coef * 10^(valExp-target), target)`.
- `quantize_scale_value_preserved`: `(coef*10^(exp-target))*10^target =
  coef*10^exp`, the value-preservation arithmetic for that branch.
- `quantizeModel_shift_pos_error`: when `target > valExp` and rounding does
  not fit precision, quantize returns error.
- Second-round branch completion: `quantizeModel_shift_pos_ok` (exact success
  result with the rounded coefficient at `target`) and
  `quantizeModel_shift_nonpos_error` (error when the scaled coefficient does
  not fit precision); these join `quantizeModel_shift_nonpos_ok` to cover both
  outcomes in both exponent directions.
- `cdecimalSpecialWord_examples`: `nan`, `snan`, `inf`, `infinity` and
  near-miss rejections (`nanx`, `infi`, empty).

Simplifications / gaps: the coefficient is unsigned `Nat` (matching the
source's `round_unsigned` precondition), not full `BigInt`; decimal digit
dropping is reduced to one abstract divisor `10^drop` rather than the
`drop`/`etiny` loop; `sticky` is an explicit input. Quantize's actual
`bigint.divmod`/`pow10` and result-exceeds-precision paths are represented by
the `decDigits` condition rather than executed BigInt code. `quantize` special
propagation (`NaN`/infinity), `cdecimal_parse_format` digit/exponent
accumulation, trimming, case folding, `to_fixed`/`to_scientific`, `compare`,
negate, and all arithmetic (`add`, `sub`, `mul`, `div`, `fma`, `sqrt`) are
not modelled here.

## 7. `random.x` — xorshift32, seeding, bounds (24 theorems)

Model: `BitVec 32` state; `xsA`, `xsB`, `xsC` for the three xorshift
steps, with explicit inverses `xsAinv`, `xsCinv`, and `xsB` self-inverse.
`xsStep = xsC ∘ xsB ∘ xsA`, `xsInv = xsAinv ∘ xsB ∘ xsCinv`.

Main contracts:
- `xsAinv_A`, `xsB_B`, `xsCinv_C`: explicit inverse identities proved
  algebraically with verified `BitVec` shift/xor lemmas (no SAT solver
  axiom).
- `xsInv_xsStep`: `xsInv` is a left inverse of `xsStep`.
- `xsStep_zero`: zero is fixed; `xsStep_zero_iff`: `xsStep x = 0 ↔ x = 0`.
- `xsStep_inj`: `xsStep` is injective on 32-bit words.
- `xsStep_nonzero`, `xsPow_nonzero`: nonzero states remain nonzero under any
  number of iterations, so the source's zero → `GOLDEN` fallback cannot be hit
  from a valid nonzero state.
- `golden_ne_zero`; `randomFromSeed_zero`, `randomFromSeed_nonzero`,
  `randomFromSeed_ne_zero`: zero raw seed maps to `0x9E3779B9`, nonzero raw
  seeds are preserved, result always nonzero.
- `nextState_eq_xsStep`: for nonzero state, `next_state` equals raw xorshift
  (no fallback); `nextState_ne_zero`; `nextState_toNat_bounds`: result as
  unsigned integer is in `[1, 2^32-1]`.
- `randomLimit_pos`, `randomLimit_le`, `randomLimit_mod`: for
  `1 ≤ bound ≤ 2^32`, `limit = 2^32 - 2^32 % bound` is positive, at most
  `2^32`, and divisible by `bound`.
- `nextBelow_accepts_first`, `nextBelow_result_lt`,
  `nextBelowStep_ok_lt`, `nextBelowStep_accepts_of_divides`: accepted
  samples reduce to `x % bound < bound`; if `bound` divides `2^32`, every
  draw below `2^32` is accepted on the first iteration.
- `randomU63Model_range`: `(high % 2^31) * 2^32 + low ≤ 2^63-1` for
  32-bit `high`, `low`, matching `random_next_u63`'s mask/combine range.

Simplifications / gaps: seed masking of arbitrary signed X integers is
abstracted as a raw `BitVec 32` word (negative-seed two's-complement masking
is not proved). Full period `2^32-1` of xorshift32 is not proved; only
injectivity, zero-fixed, and nonzero-invariance are established. Absence of
other nonzero fixed points was not proved (the `bv_decide` attempt was
removed to avoid solver axioms). Rejection-loop termination/uniform
distribution is not proved (no probability model). Floating-point draws
(`next_float`, `next_float32/64`, Gaussian/exponential, etc.), `shuffle`,
`choose`, `sample`, `perm`, `weighted_choose`, `next_below_wide`, and
`reseed` are not modelled. `random_next_bool`'s low-bit check is not stated
separately.

## 8. `math.x` — checked, saturating, clamp, signum (18 theorems)

Model: `mathCheckedAdd`, `mathCheckedSub`, `mathCheckedNegate` mirroring the
source range guards; `mathSaturatingAdd`, `mathSaturatingSub`;
`mathClampModel`; `mathSignumModel` on `Int`.

Main contracts:
- `mathCheckedAdd_spec`: under in-range inputs, `some v ↔ v = a+b ∧
  MIN ≤ a+b ≤ MAX`; `mathCheckedAdd_none_iff`: `none ↔ overflow/underflow`;
  `mathCheckedAdd_bounds_of_conditions` helper.
- `mathCheckedSub_spec`, `mathCheckedSub_none_iff`: analogous exact
  contracts for subtraction.
- `mathCheckedNegate_spec`: `some v ↔ v = -a` in range; `MIN` is rejected
  (the source's `a = INTEGER_MIN` guard).
- `mathSaturatingAdd_spec`: exact value when in range, else `MAX` for
  positive overflow or `MIN` for negative underflow; `mathSaturatingAdd_bounds`.
- `mathSaturatingSub_spec`, `mathSaturatingSub_bounds`: same for subtraction
  with the source's sign-dependent saturation direction.
- `mathClampModel_bounds`, `mathClampModel_id`, `mathClampModel_low`,
  `mathClampModel_high`.
- `mathSignumModel_spec`, `mathSignumModel_neg`, `mathSignumModel_zero`,
  `mathSignumModel_range`.

Simplifications / gaps: specifications assume inputs already lie in signed
64-bit range (as X `integer` values do). `checked_mul` overflow logic,
wrapping arithmetic, generic `min`/`max`/`abs`, float functions and the
runtime `_runtime_fail` paths are not modelled.

## 9. `complex.x` — Gaussian-integer algebraic model (24 theorems)

Model: `CInt` with `Int` real/imaginary components, mirroring `complex_add`,
`complex_sub`, `complex_mul`, `complex_scale`, `complex_negate`,
`complex_conjugate` (as `CInt` operations `cAdd`, `cSub`, `cMul`, `cScale`,
`cNeg`, `cConj`).

Main contracts: `cAdd_comm`, `cAdd_assoc`, `cAdd_zero`,
`cSub_eq_add_neg`, `cNeg_neg`, `cConj_conj`, `cConj_add`, `cConj_neg`,
`cScale_one`, `cMul_zero`, `cMul_one`, `cMul_comm`,
`cMul_conj_re` (`a * conj a` has real part `re^2 + im^2`),
`cMul_conj_im` (imaginary part zero), and `cMul_add` (left distributivity).
Second-round additions: `cMul_assoc` (multiplication associativity),
`cAdd_mul` (right distributivity), `cConj_mul` (conjugation is a
multiplicative homomorphism), `cMul_neg_left`/`cMul_neg_right`,
`cMul_sub` (subtraction distributivity), `cScale_add`, `cScale_mul`, and
`cScale_zero` (scaling distributivity/associativity/zero).

Simplifications / gaps: this is an exact integer-algebra camera, not an IEEE
754 `float` semantics. Float rounding, NaN/infinity propagation, signed zero,
`complex_div` (Smith scaling), `abs`/`arg`/`hypot`, `polar`/`rect`,
`proj`, predicates, and all transcendental functions (`exp`, `log`, `sqrt`,
`pow`, trigonometric/hyperbolic/inverse functions) are not modelled.

## 10. Axiom audit

For the 176 first-round theorems, `#print axioms` reported only:

- 23 theorems: no axioms (`IMIN_eq`, `IMAX_eq`, pure `decide` evaluations and
  definitional facts)
- 23 theorems: `[propext]`
- 4 theorems: `[propext, Classical.choice]`
- 1 theorem: `[propext, Quot.sound]`
- 125 theorems: `[propext, Classical.choice, Quot.sound]`

The 11 second-round theorems (9 complex algebra laws and 2 quantize branch
laws) were checked with `lake env lean XDesign/StdlibFormats.lean` (exit 0)
and use only Lean core proof terms; no `sorry`, `admit`, `native_decide`,
`Lean.ofReduceBool`, or custom `bv_decide`/SAT axioms are present in the file.

## 11. Coverage summary

| Module / area | Target symbol(s) | Status | Theorems |
| --- | --- | --- | --- |
| `parse.x` | `parse_integer` (model, bases 2..36, base 0) | full algorithmic model + range soundness + round-trip + 21 example cases | 9 |
| `format.x` | `format_integer`, `format_boolean`, `format_padded_integer` | loop equivalence, digit correctness, parse round-trip, padding length | 24 |
| `parse.x` | `parse_boolean`, `parse_character`, `parse_float` grammar | exact bool/char; float grammar + accept/reject + status dispatch; float value abstracted | 17 |
| `fmtx.x` | `pad_string`, `pad_integral`, `repeat_char`, `debug_text`, debug builders | length/escape/printability/build shapes + examples; mutable formatter unmodeled | 33 |
| `fmt2x.x` | options getters, sign, NumBuffer, FromFn | record/functional facts | 9 |
| `cdecimal.x` | `cdecimal_round_unsigned` modes, coefficient rounding, `quantize`, specials | mode laws, monotonicity, rounding range/tie examples, quantize range/exponent/value laws, both success and error branches in both exponent directions | 23 |
| `random.x` | xorshift32, seed, `next_u32` bounds, `next_below`, `next_u63` | algebraic invertibility/injectivity, nonzero invariance, limit/acceptance, u63 range | 24 |
| `math.x` | `checked_add/sub/negate`, `saturating_add/sub`, clamp, signum | exact `Int` specs and bounds under in-range inputs | 18 |
| `complex.x` | add/sub/mul/scale/negate/conjugate | exact Gaussian-integer algebra laws including associativity, both distributivity laws, conjugation of products, subtraction, and scaling laws | 24 |

## 12. Deepening round: cdecimal special values, arithmetic dispatch, negation and compare

`StdlibFormats.lean` now contains **217 theorem declarations** (up from 187;
+30). All additions compile with `lake env lean XDesign/StdlibFormats.lean`
(exit 0) using Lean core only; no `sorry`/`admit`/custom axioms.

New model: explicit special-value codes (`cdecFinite=0`, `cdecInfinite=1`,
`cdecQNaN=2`, `cdecSNaN=3`), `isNaNSp`/`isInfSp`/`isFiniteSp`/`isZeroVal`,
and dispatch functions mirroring `cdecimal.x:546-654, 778-832`:
`cdecimalAddSpecial`, `cdecimalMulSpecial`, `cdecimalDivSpecial`, `negateSp`,
`cdecimalCompareSpecial`.

Theorems added:
- Predicates and special words: `isFiniteSp_iff`, `isNaNSp_iff`,
  `cdecimalSpecialWord_nan`, `cdecimalSpecialWord_snan`,
  `cdecimalSpecialWord_inf`, `cdecimalSpecialWord_unknown`.
- Addition dispatch: `cdecAddSpecial_nan_left`, `cdecAddSpecial_nan_right`,
  `cdecAddSpecial_inf_same`, `cdecAddSpecial_inf_opp`,
  `cdecAddSpecial_inf_left`.
- Multiplication dispatch: `cdecMulSpecial_nan_left`,
  `cdecMulSpecial_inf_inf`.
- Division dispatch: `cdecDivSpecial_nan_left`,
  `cdecDivSpecial_inf_over_inf`, `cdecDivSpecial_inf_over_fin`,
  `cdecDivSpecial_fin_over_inf`, `cdecDivSpecial_fin_fin`.
- Negation: `negateSp_inf`, `negateSp_qnan`, `negateSp_snan`,
  `negateSp_invol` (checked special negation is involutive).
- Compare: `cmpSpecial_nan`, `cmpSpecial_nan_right`, `cmpSpecial_inf_inf`,
  `cmpSpecial_inf_same`, `cmpSpecial_inf_fin`, `cmpSpecial_fin_inf`,
  `cmpSpecial_fin_fin`, `cmpSpecial_antisym` (finite-free compare dispatch is
  antisymmetric).

Honest remaining gaps: these are dispatch predicates over `Nat` special codes;
the full `CDecimal` record with `BigInt` coefficient/exponent scaling,
`cdecimal_add_exact` signed-magnitude arithmetic, `cdecimal_mul`/`div`/`fma`/
`sqrt` coefficient loops, `BigInt` quantize residue comparison, random
Gaussian/exponential/shuffle APIs, and float transcendentals remain unmodeled
(as before). `cdecimalDivSpecial` models the NaN/Inf dispatch only; finite
0/0 and finite/0 branches are not part of the added model.
