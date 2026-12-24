# X Stdlib Numerics — Lean 4 Proof Ledger

This ledger records the Lean 4.37.1 models and machine-checked contracts in
`formal/XDesign/StdlibNumerics.lean` (namespace `XDesign.Stdlib.Numerics`) for
numeric code in `stdlib/core/math/{bigint,bigrat,bigfloat,bits}.x` and
`stdlib/ext/compat-rust/{int128,f16x,f128x}.x`.

The file imports the existing `XDesign.StdlibBigint`, `XDesign.StdlibBits`,
and `XDesign.StdlibBinary` modules and adds **150 theorems** at the original round (now **181**, see section 10; including helper
lemmas; 25 added in the second round). It uses Lean core only: no Mathlib, no `sorry`, no `admit`, and no
custom `axiom`. The build command is:

```bash
cd /c/Users/ixion/workspace/x-lang-org/x-lang/formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake build XDesign.StdlibNumerics
```

Result: `Build completed successfully (10 jobs).` (only harmless deprecation
warnings for `if_pos`/`if_neg` in the new file).

---

## 1. `bigint.x` — magnitude arithmetic and signed wrappers (`BigNum`, 53 theorems)

X source: `stdlib/core/math/bigint.x`.

Lean model:
- `B = 10^9`, `Limbs = List Nat` little-endian, local `rawVal` matching
  `Bigint.rawVal` (with bridge lemma `bigint_rawVal_eq`), `LimbNorm` (nonempty,
  digits `< B`, trimmed), and `sval (neg, ls) = ±rawVal ls` matching the
  sign-magnitude representation.
- `cmpAux`/`cmpLimbs`: recursive sign of length/high-limb comparison on limb
  lists, as in `bigint_mag_cmp`.
- `subAux`/`subLimbs`: borrow-propagating limb subtraction and trim.
- `addCore`/`addSigned`/`flipSign`: signed addition/subtraction dispatch
  (`bigint_add_signed`).
- `zeros`/`addRow`/`mulAux`/`mulLimbs`: schoolbook multiplication row
  accumulation, low/carry decomposition and final trim (`bigint_mag_mul`).
- `divAux`/`divLimb`: big-endian Horner division by a single limb
  (`bigint_mag_div_limb`).
- `signedDivMod`: sign wrapping of a supplied magnitude quotient/remainder
  (`bigint_divmod` wrapper logic).

Main contracts proved:
- `cmpLimbs_spec`: assuming `LimbNorm a` and `LimbNorm b`,
  `cmpLimbs a b = -1 ↔ rawVal a < rawVal b`, `= 1 ↔ rawVal a > rawVal b`,
  `= 0 ↔ rawVal a = rawVal b`; plus `cmpAux_trichotomy` and
  `cmpLimbs_trichotomy`.
- `subAux_spec` / `subLimbs_val`: with digit bounds, borrow `br ≤ 1`,
  `len b ≤ len a`, and `rawVal b + br ≤ rawVal a`, subtraction returns borrow
  `0`, digit-bounded limbs, and `rawVal (subLimbs a b) + rawVal b = rawVal a`.
- `zeros_length`, `zeros_digits`, `rawVal_zeros`, `rawVal_low_zeros`:
  zero-padding and low-zero value identities for schoolbook rows.
- `addRow_spec`: exact low/carry invariant for one schoolbook row
  (`B^len * carry` accounting).
- `mulAux_spec` and `mulLimbs_val`: for digit-bounded limbs with `b ≠ []`,
  `rawVal (mulLimbs a b) = rawVal a * rawVal b`.
- `divAux_spec`: Horner division invariant
  `rawVal q.reverse * d + r = r₀ * B^len + rawVal xs.reverse`, with
  `r < d` and quotient digits `< B`.
- `divLimb_spec`: `(divLimb a d).2 < d` and
  `rawVal (divLimb a d).1 * d + (divLimb a d).2 = rawVal a` for `d > 0`.
- `addCore_sval` and `addSigned_sval`: signed add/sub dispatch has the exact
  integer value (`sval a ± sval b`) under normalized/canonical inputs.
- `signedDivMod_spec`: given a positive divisor (`rawVal b.2 ≠ 0`),
  magnitude quotient/remainder relation `magQ * b + magR = a` and
  `magR < b`, the sign wrapper satisfies
  `sval q * sval b + sval r = sval a`, and `r` is `± rawVal magR`.
- Supporting lemmas: `cmpAux_beVal_core`, `rawVal_append`, `rawVal_snoc`,
  `rawVal_lt_pow_length`, `beVal_cons`, `LimbNorm_cons_ne_nil`,
  `rawVal_ge_top`, `rawVal_eq_zero_of_singleton_zero`, `sval_mk_false/true`,
  `rawVal_reverse_length`, `trimLimbs_zero_iff_local`, `rawVal_trim*_local`,
  `sval_fromLimbs_*`, `flipSign_*`, `sval_fromLimbs_canon`,
  `length_le_of_rawVal_le`, `nat_le_of_mul_le_mul_add`,
  `div_lt_of_lt_mul`, `mod_add_mul_div_local`, `bool_*` helpers,
  `signedDivMod_sval_q/r`.

Honest gaps:
- Only division by a **single limb** is modeled/proved; Knuth Algorithm D
  multi-limb division is not modeled. `signedDivMod_spec` starts from supplied
  magnitude `magQ`/`magR` satisfying the division relation; it does not prove
  that a multi-limb quotient algorithm produces them, nor uniqueness/truncation
  direction beyond the stated remainder sign/magnitude relation.
- Not covered: decimal parse/format/to_string, arbitrary/binary shifts,
  `bigint_pow` / exponentiation, signed comparison API, gcd, and full bigint
  representation invariants across all public constructors.
- Theorems assume `LimbNorm` / digit `< B` hypotheses (callers must preserve
  the canonical invariant); overflow/aliasing/runtime representation is out of
  scope.

---

## 2. `bits.x` — rotations, byte swaps, popcount (`BitsNum`, 32 theorems)

X source: `stdlib/core/math/bits.x`.

Lean model:
- `rotl8/rotr8`, `rotl16/rotr16`, `rotl32/rotr32` as `BitVec w` rotate
  operations.
- `swapU16Core`/`swapU16` and `swapU32Core`/`swapU32`: 16-bit byte swap and
  32-bit byte swap modeled as two 16-bit swaps (equivalent to the rotating
  byte formula in `bits_reverse_bytes_u16` / `..._u32`).
- `popcount : Nat → Nat`: structural recursion matching the population-count
  loop of `bits_count_ones`.

Main contracts proved:
- `rotateLeft_zero`, `rotateLeft_width`, `rotateRight_zero`,
  `rotateRight_width`: rotate by 0 and by the bit width are identities, with
  supporting `ushiftRight_full_zero`.
- Width-specific wrappers: `rotl{8,16,32}_{zero,width}`, `rotr{8,16,32}_zero`,
  `rotr{8,16,32}_width`.
- Periodicity: `rotl{8,16,32}_mod` and `rotr{8,16,32}_mod`
  (`rotate x (n + w) = rotate x n`).
- `swapU16Core_lt`, `swapU16_lt`, `swapU16Core_involutive`,
  `swapU16_involutive`: results fit in 16 bits and swapping twice is the
  identity modulo `65536`.
- `swapU32Core_lt`, `swapU32Core_involutive`, `swapU32_involutive`: results
  fit in 32 bits and swapping twice is the identity modulo `2^32`.
- `popcount_zero`, `popcount_le_width`: for `n < 2^w`, `popcount n ≤ w`.

Honest gaps:
- Rotations are modeled with Lean `BitVec` rotate, not the exact X shift/or
  expression proof; boundary/period laws are proved, not equivalence of each
  low-level bit formula.
- 32-bit byte swap is modeled as two 16-bit swaps (mathematically equal to
  the source byte formula), and `swapU16Of` is an alias; no theorem relates
  `swapU32` to a single literal bit-formula.
- Not modeled: `clz`/`ctz`, bit reversal, first-bit/leading-bit scanning,
  and exact machine-width overflow behavior of X `u32`/`u64` operations beyond
  the modulo/width bounds stated here.

---

## 3. `bigrat.x` — canonical reduction and multiplication (`RatNum`, 14 theorems)

X source: `stdlib/core/math/bigrat.x`.

Lean model:
- `RatN = Bool × Nat × Nat` (sign flag, numerator, denominator) over natural
  magnitudes; `reduceN neg n d` cancels `gcd n d`, maps zero to `(false,0,1)`,
  and preserves the sign flag for nonzero input.
- `ratMulN`: multiply signs (`!=`), numerator product, denominator product,
  then `reduceN`.

Main contracts proved:
- `reduceN_den_pos`: for `0 < d`, reduced denominator is positive.
- `reduceN_zero`: `reduceN neg 0 d = (false,0,1)` for `d > 0`.
- `reduceN_cross`: for `0 < d`, `n * den' = num' * d` (the reduced pair has
  the same rational value by cross-multiplication).
- `reduceN_coprime`: for `0 < d` and `n ≠ 0`, reduced numerator and
  denominator are coprime (`Nat.Coprime`).
- `ratMulN_den_pos`: multiplication preserves positive denominator.
- `ratMulN_cross`: multiplication's unreduced cross product equals the
  reduced cross product.
- Second-round laws: `reduceN_idem` (normalization is idempotent for positive
  input denominators), `reduceN_sign_zero`, `reduceN_sign_nonzero`,
  `reduceN_num_le`, `reduceN_den_le` (sign and component-size bounds),
  `ratMulN_comm` (multiplication commutes),
  `ratMulN_zero_left` (multiplication by `(false,0,1)` yields canonical zero
  for positive denominator), and `ratMulN_one_left` (multiplication by
  `(false,1,1)` reduces the input).

Honest gaps:
- The model uses `Nat` magnitudes and `Nat.gcd`, rather than `Bigint` limb
  arithmetic; bridge to `Bigint` internals is not formalized.
- Not proved: preservation of sign in `reduceN_cross` as a signed rational
  equality, addition/subtraction/division/comparison, canonical zero/negative
  sign normalization for all wrapper operations, gcd implementation, and
  parse/format. Normalization idempotence and multiplication commutativity/
  identity/zero laws are now proved; associativity and signed arithmetic
  remain open.

---

## 4. `bigfloat.x` — sign/negation/abs wrapper laws (`FloatNum`, 3 theorems)

X source: `stdlib/core/math/bigfloat.x`.

Lean model:
- `structure Bf` with fields `num den : Int`, `inf`, `infNeg`, `negZero : Bool`.
- `bfNeg`: toggle `infNeg` for infinity; toggle `negZero` for zero; otherwise
  negate `num`.
- `bfSign`: ±1 for infinity/sign, ±1 by numerator sign, 0 for zero.
- `bfAbs`: clear `infNeg`/`negZero`, make negative numerator positive.

Main contracts proved:
- `bfNeg_involutive`: `bfNeg (bfNeg f) = f`.
- `bfSign_neg`: `bfSign (bfNeg f) = - bfSign f`.
- `bfAbs_idem`: `bfAbs (bfAbs f) = bfAbs f`.

Honest gaps:
- Only sign/finite-wrapper metadata is modeled; no double-double arithmetic,
  rounding, normalization, comparison, parsing, or infinity/NaN classification
  algorithms are proved here.
- `Bf` denominator is not constrained positive/zero and no value-level
  rational interpretation is stated; these are wrapper laws rather than a
  full floating-point semantics.

---

## 5. `int128.x` — masked-limb bitwise algebra (`Int128Num`, 10 theorems)

X source: `stdlib/ext/compat-rust/int128.x`.

Lean model:
- `LIMB = 2^32`, `MASK = 2^32 - 1`; `I128` has four `Nat` limbs
  (`l0..l3`), `masked a` requires each limb `< LIMB`.
- `notI` is `l xor MASK` per limb; `andI`/`orI`/`xorI` are limb-wise
  `Nat.land`/`lor`/`xor`; `makeI` masks inputs.

Main contracts proved:
- `makeI_masked`: `makeI l0 l1 l2 l3` is always masked.
- `notI_notI`: double bitwise complement is identity.
- `andI_idem`, `orI_idem`: idempotence of AND/OR.
- `xorI_self`, `xorI_zero`, `xorI_cancel`: XOR with self gives all-zero
  limbs, XOR with zero is identity, `(a xor b) xor b = a`.
- `xorI_assoc`, `xorI_comm`: associativity and commutativity of limb-wise XOR.
- `notI_masked`: complement of a masked value remains masked.

Honest gaps:
- Only bitwise algebra is modeled; 128-bit addition, subtraction, two's
  complement negation, shifts, comparisons, conversions, and overflow
  semantics are not proved.
- `andI`/`orI` out-of-range behavior assumes input limbs; no theorem relates
  out-of-mask inputs to truncation.

---

## 6. `f16x.x` — f16 sign/abs/copysign, byte round-trips, and classification (`F16Num`, 26 theorems)

X source: `stdlib/ext/compat-rust/f16x.x`.

Lean model:
- `f16Neg b`: toggle sign bit (`±32768`) of `b % 65536`.
- `f16Abs b`: `(b % 65536) % 32768` (clear sign bit).
- `f16Copysign a b`: keep magnitude bits of `a` and sign bit of `b`.
- `f16ToBits`/`f16FromBits`: modulo `65536`; `f16ToLEBytes`/`f16FromLEBytes`:
  little-endian two-byte encode/decode.
- Second-round classification model: `f16Mag` (magnitude bits `(b % 65536) %
  32768`), `f16SignBit`, `f16ExpBits` (`mag / 1024`), `f16FracBits`
  (`mag % 1024`), and predicates `f16IsInf`, `f16IsNaN`, `f16IsZero`,
  `f16IsSubnormal`, `f16IsNormal`.

Main contracts proved:
- `f16Neg_lt`, `f16Abs_lt`, `f16Copysign_lt`: results fit 16 bits (abs/copysign
  fit 15 magnitude bits for abs).
- `f16Neg_involutive`: `f16Neg (f16Neg b) = b % 65536`.
- `f16Abs_neg`: `f16Abs (f16Neg b) = f16Abs b`.
- `f16Abs_idem`: `f16Abs (f16Abs b) = f16Abs b`.
- `f16Copysign_idem`: `f16Copysign (f16Copysign a b) b = f16Copysign a b`.
- `f16_toBits_fromBits`: bit conversion round-trip modulo `65536`.
- `f16_le_bytes_roundtrip`: LE byte encode then decode yields `b % 65536`.
- Second-round classification contracts: `f16Mag_lt`, `f16ExpBits_lt`,
  `f16FracBits_lt` (range bounds); `f16Mag_f16Neg`, `f16Abs_eq_mag`,
  `f16ExpBits_f16Neg`, `f16FracBits_f16Neg`, `f16SignBit_f16Neg` (negation
  preserves exponent/fraction and toggles the sign bit);
  `f16IsInf_f16Neg_iff`, `f16IsNaN_f16Neg_iff`, `f16IsZero_f16Neg_iff`,
  `f16IsSubnormal_f16Neg_iff`, `f16IsNormal_f16Neg_iff` (classification is
  sign-independent); `f16IsZero_iff_mag_zero`, `f16IsInf_iff_mag`
  (`mag = 31744`), `f16IsNaN_iff_mag` (`31744 < mag < 32768`), and
  `f16IsInf_not_nan`.

Honest gaps:
- Classification predicates and sign invariance are now modeled/proved, but
  arithmetic (`+`, `*`, div, sqrt), float conversions, comparison, rounding,
  subnormal value interpretation, and full X f16 `to_bits` layout beyond the
  bit/sign/byte operations proved are not modeled.
- Models are over `Nat` bit patterns, not the X runtime `u16`/f16 struct.

---

## 7. `f128x.x` — double-double value laws over exact integers (`F128Num`, 12 theorems)

X source: `stdlib/ext/compat-rust/f128x.x`.

Lean model:
- `F128Z = Int × Int` with `val (hi,lo) = hi + lo`, an exact-integer
  idealization of the double-double `(hi, lo)` pair dataflow.
- `twoSumZ` (Knuth error-free two-sum: `s = a+b`, `bb = s-a`,
  `err = (a-(s-bb)) + (b-bb)`), `quickTwoSumZ`, `twoProdz` (`p=a*b`,
  `err=a*b-p`).
- `addZ`, `subZ`, `negZ`, `mulZ` mirror the double-double composition
  formulas using exact `Int` operations.

Main contracts proved:
- `twoSumZ_err`, `twoSumZ_val`: error term is 0 and `val (twoSumZ a b)=a+b`.
- `quickTwoSumZ_err`, `quickTwoSumZ_val`: error term is 0 and value is `a+b`.
- `twoProdz_err`, `twoProdz_val`: error term is 0 and value is `a*b`.
- `addZ_val`: `val (addZ a b) = val a + val b`.
- `val_negZ`, `negZ_involutive`: negation flips total value and is involutive.
- `subZ_val`: `val (subZ a b) = val a - val b`.
- `mulZ_val`: `val (mulZ a b) = a.1*b.1 + a.1*b.2 + a.2*b.1`.
- `mulZ_val_expand`: `val (mulZ a b) = val a * val b - a.2*b.2`
  (the discarded low×low term).

Honest gaps:
- The exact `Int` model has **no floating-point rounding**: `twoSumZ` and
  `twoProdz` are trivially exact (`err = 0`) rather than modeling IEEE-754
  rounding/exception behavior. The theorems establish algebraic dataflow
  relationships of the ideal real/integer arithmetic, not bit-level IEEE
  correctness or error bounds.
- Not modeled: NaN/Inf, signed zero, f128 parsing/formatting, comparisons,
  fused operations, and hardware rounding modes. The `mulZ` formula omits
  the `lo*lo` term by design (`- a.2*b.2`).

---

## 8. Build, axiom, and cleanliness record

- `lake build XDesign.StdlibNumerics` output:
  `Build completed successfully (10 jobs).`
- Source scan: no `sorry`, `admit`, or custom `axiom` in
  `XDesign/StdlibNumerics.lean` (only the header comment says "no `sorry`").
- `#print axioms` was run from a temporary checker outside the repo and then
  removed. Representative results:
  - `BigNum.cmpLimbs_spec`, `subLimbs_val`, `addCore_sval`, `mulLimbs_val`,
    `divLimb_spec`, `signedDivMod_spec`:
    `[propext, Classical.choice, Quot.sound]`
  - `BitsNum.rotateLeft_width`, `swapU16_involutive`, `swapU32_involutive`,
    `popcount_le_width`: `[propext, Classical.choice, Quot.sound]`
  - `RatNum.reduceN_coprime`, `ratMulN_cross`: `[propext, Classical.choice,
    Quot.sound]`
  - `FloatNum.bfSign_neg`, `Int128Num.xorI_assoc`,
    `F128Num.mulZ_val_expand`: `[propext, Classical.choice, Quot.sound]`
  - `F16Num.f16_le_bytes_roundtrip`: `[propext]`
  These are Lean's standard logical axioms only; no custom axioms. The 25
  second-round theorems were checked with
  `lake env lean XDesign/StdlibNumerics.lean` (exit 0) and contain no
  `sorry`/`admit`/`native_decide`.
- Scratch files (`/tmp/axcheck.lean`, `/tmp/checknum.lean`) were removed.
- Only `formal/XDesign/StdlibNumerics.lean` and this ledger were created;
  `XDesign.lean` and existing/other agents' files were not modified.

---

## 9. Coverage summary (honest)

| Source | Modeled and proved | Not yet modeled/proved |
| --- | --- | --- |
| `bigint.x` | magnitude compare; subtraction; signed add/sub dispatch; schoolbook mul; single-limb division; signed divmod wrapper | multi-limb division (Knuth D), parse/format, shifts, pow, gcd, signed compare, full public invariants |
| `bigrat.x` | `reduceN` denom positivity/zero/cross value/coprime/idempotence/sign and size bounds; `ratMulN` denom/cross/comm/identity/zero laws | signed value laws, add/sub/div/cmp, associativity, Bigint bridge, gcd implementation, parse/format |
| `bigfloat.x` | `bfNeg` involution, sign negation law, `bfAbs` idempotence | arithmetic, rounding, compare, classification, full value semantics |
| `bits.x` | rotl/rotr boundary+period laws for 8/16/32; u16/u32 byte-swap involution; popcount width bound | clz/ctz, reverse bits, first-bit scan, literal bit-formula equivalence |
| `int128.x` | masked bitwise not/and/or/xor laws and group/idempotence laws | add/sub, neg, shifts, comparisons, conversions, overflow |
| `f16x.x` | sign/abs/copysign laws and bounds; bits/LE-byte round-trips; magnitude/exp/frac/sign model and classification predicates with negation-invariance and exact magnitude characterizations | arithmetic, conversions, rounding, compare, subnormal value interpretation |
| `f128x.x` | exact-int double-double two-sum/two-prod value laws; add/sub/neg/mul total-value laws | IEEE rounding/error bounds, NaN/Inf/signed-zero, parse/format, compare |

---

## 10. Deepening round: multi-limb division model, signed RatN ops, Int128 add/sub, F16 helpers

`StdlibNumerics.lean` now contains **181 theorem declarations** (up from 150;
+31). All additions compile with `lake env lean XDesign/StdlibNumerics.lean`
(exit 0) using Lean core only; no `sorry`/`admit`/custom axioms.

### `BigNum2` (13 theorems)
Model: `limbsOfNat` (fuel-driven base-`B` expansion of a `Nat`), value-level
multi-limb division `magDivModel` (quotient/remainder via `limbsOfNat` with
fuel `un+1`), and Knuth normalization helpers. Theorems: `B_ge_two`,
`limbsOfNat_digits`, `limbsOfNat_val`, `nat_lt_B_succ`, `div_le_self'`,
`mod_lt_of_pos'`, `magDivModel_spec`, `magDivModel_unique`,
`magDivModel_zero_divisor`, `knuth_scale_pos`, `knuth_scale_mul_le`,
`qhat_base_bound`, `qhat_est_bounds`.
Honest gaps: this is a *specification-level* multi-limb division using
`Nat` division (`/`, `%`) as the value oracle; the source's in-place Knuth
D limb loops (`bigint_mag_divmod`, borrow/correct loops, scale-then-rescale
`bigint_mag_mul_limb`) are not executed line-by-line, and no theorem states
limb-by-limb agreement with `bigint.x:454-582`; Parse/format and shifts remain
unmodeled.

### `RatNum2` (7 theorems)
Signed sign-magnitude rational additions: `ratAddN` (same-sign via `reduceN`,
different-sign via cross-product comparison), `ratNegN`/`ratSubN` and related
lemmas `ratAddN_same_sign_cross`, `ratNegN_invol`, `ratNegN_num`,
`ratNegN_den`, `ratSubN_eq`, `ratNegN_zero`, `ratNegN_canon_zero`.
Honest gaps: `ratAddN` opposite-sign model uses denominator product without
separate sign normalization proof; division/compare/signed-value laws not
added beyond the sign flag laws.

### `Int128Num2` (6 theorems)
`toNat128`, ripple-carry `add128` (`int128_add`), borrow-ripple `sub128`
(`int128_sub`), `neg128` (`int128_add(not a, 1)`), `testBit`, and
`notI_eq_xor_mask`. Theorems: `add128_limbs_lt`, `add128_masked`,
`sub128_limbs_lt`, `neg128_masked`, `notI_eq_xor_mask`, `testBit_out_of_range`.
Honest gaps: no value-level addition/multiplication identities modulo `2^128`,
shift/rotation laws, signed comparisons, or div/rem; only mask/bounds are proved.

### `F16Num2` (5 theorems)
`copysign16`, `f16IsNormal2`, and quiet-NaN examples: `copysign16_lt`,
`copysign16_mag`, `f16IsNormal2_iff`, `f16_sign_neg_invariant`,
`f16_qnan_examples`. Honest gaps: arithmetic, rounding, subnormal value
interpretation, and conversion remain unmodeled.
