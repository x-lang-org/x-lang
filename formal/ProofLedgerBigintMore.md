# Proof Ledger: StdlibBigintMore

**File:** `formal/XDesign/StdlibBigintMore.lean`
**Namespace:** `XDesign.Stdlib.BigintMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibBigintMore.lean
```
**Check result:** exit 0, no errors or warnings.
**Checks:** 49 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`. `#print axioms` on six representative theorems (`compareSigned_spec`, `sval_mulBig`, `gcdLoop_greatest`, `parseBase_formatBase`, `parseBase_decimal_example`, `formatNatBase_chars_valid`) reports only subsets of `[propext, Classical.choice, Quot.sound]` (in fact all six report that set). Temp checker files under `C:/Users/ixion/workspace/tmp/` were removed. Only this ledger and `StdlibBigintMore.lean` were created.

## Source under proof

`stdlib/core/math/bigint.x` (module `bigint`), extending the existing
`XDesign.StdlibBigint` and `XDesign.Stdlib.Numerics` models without repeating
their contracts:

- Signed wrappers and order: `bigint_is_zero` (`bigint.x:89`),
  `bigint_is_negative` (`:93`), `bigint_sign` (`:97`),
  `bigint_compare` (`:265`), `bigint_negate` (`:379`),
  `bigint_add` / `bigint_sub` (`:371`, `:375`), `bigint_mul` (`:542`).
- Number-theory helpers: `bigint_gcd` (`:860`), `bigint_lcm` (`:871`).
- Parity: `bigint_is_even` (`:796`), `bigint_is_odd` (`:800`).
- Limb multiply-add: `bigint_mag_mul_add_small` (`:936`).
- Base parsing/formatting: `bigint_parse_base` (`:966`), including base range
  validation (`:967-971`), sign/no-digit rejection (`:973-990`), digit decoding
  (`:996-1003`), digit validation (`:1004-1008`), and Horner limb accumulation
  (`:1009`); `bigint_to_string_base` (`:1015`), including base range (`:1016-1020`),
  repeated small division and digit encoding (`:1021-1036`), and sign/zero output
  (`:1038-1049`).

Existing `StdlibBigint` contracts for trim/fromLimbs, add/mul limb loops,
`powLoop`, `gcdLoop_eq`, shifts and 9-digit chunk parse/format, and existing
`StdlibNumerics` contracts for `cmpLimbs`, `mulLimbs`, `divLimb`, `addSigned`,
and signed divmod are imported/reused, not restated.

## Model conventions and assumptions

- `SB := Bool × Limbs` is the sign-magnitude pair (`true` = negative) over
  little-endian base-`10^9` limbs from `Stdlib.Numerics.BigNum`; `rawVal`,
  `sval`, `LimbNorm`, `cmpLimbs`, `mulLimbs`, `addSigned` are the existing
  shared definitions.
- `BigNorm p := LimbNorm p.2 ∧ (p.1 = true → rawVal p.2 ≠ 0)` is the canonical
  sign-magnitude invariant (normalized limbs and no negative zero flag).
- `isZeroBig p := decide (p.2 = [0])` matches the source's
  `limbs.length() == 1 and limbs[0] == 0` on normalized lists. `isNegativeBig`
  and `signBig` follow the source boolean/integer branches. `isZeroBig_iff_rawVal_zero`
  bridges zero testing to `rawVal` under `LimbNorm`.
- `negBig p := Bigint.fromLimbs (!p.1) p.2` models `bigint_negate` through the
  existing `bigint_from_limbs` normalization; `sval_negBig` is a value law valid
  for all pairs (zero collapses through `fromLimbs`).
- `mulBig`: if either `isZeroBig` is true return `zeroSB`, otherwise
  `Bigint.fromLimbs (sign xor) (mulLimbs a.2 b.2)` (`bigint_mul`). The value law
  assumes `LimbNorm` inputs for `mulLimbs_val`; equal-value commutativity,
  zero-left and one-left laws are proved at the `sval`/pair level.
- `addBig`/`subBig` are aliases for existing `addSigned` with flip `false`/`true`;
  `addBig_comm_sval` derives one new commutativity value law from the existing
  `addSigned_sval`.
- `compareSigned` matches the four sign-flag cases of `bigint_compare`:
  same-sign uses `cmpLimbs` (negated for both-negative), mixed signs return
  `-1` for negative-left-positive-right and `1` otherwise. Its order spec is
  stated under `BigNorm` and relies on `cmpLimbs_spec`; trichotomy is proved
  unconditionally at the dispatch level.
- GCD additions use existing `Bigint.gcdLoop` and its `gcdLoop_eq` bridge to
  `Nat.gcd`; `lcmNat` models `bigint_lcm`'s magnitude formula
  `if a=0 or b=0 then 0 else (a / gcd a b) * b` over `Nat`.
- Parity uses the low-limb test `headD 0 % 2 == 0`; `rawVal_mod_two_headD`
  proves the low-limb parity equals `rawVal` parity because `B = 10^9` is even.
- `mulAddSmall` reuses `Bigint.mulLimbLoop` with initial `carry := addend` and
  trims the result, matching `bigint_mag_mul_add_small`'s value-level effect.
- Base conversion is value-level over `Nat` digit sequences using ASCII codes
  (`List Nat`): `digitValue` decodes `0-9`, lowercase `a-z`, then uppercase
  `A-Z` as in `bigint_parse_base`; `digitCode` encodes `<10` with decimal digits
  and larger digits with the uppercase/lowercase letter branch.
  `formatNatFuel`/`formatNatBase` produce canonical most-significant-first
  digits with `"0"` (`[48]`) for zero; `parseNatAux` is the pure `Nat` Horner
  accumulator, while `parseBaseAux` performs the same loop over `Limbs` using
  `mulAddSmall`. `parseBaseSigned` wraps base-range, sign, empty/no-digit and
  digit validation and returns `Option SB` through `Bigint.fromLimbs`.
  `formatBase` emits optional `'-'` (`isNegativeBig`) followed by
  `formatNatBase` of `rawVal p.2`.
- Base range in all parse/format theorems is `2 ≤ base ≤ 36`; source `Result`
  error payloads and messages are represented by `none`.

## Theorem list (49)

**Signed wrappers, negation, multiplication, signed add (12):**
`LimbNorm_rawVal_zero_iff`, `isZeroBig_eq_true_iff`,
`isZeroBig_iff_rawVal_zero`, `isNegativeBig_eq_true_iff`,
`isNegativeBig_iff_sval_neg`, `signBig_eq`, `sval_negBig`, `sval_mulBig`,
`mulBig_zero_left`, `mulBig_comm_sval`, `mulBig_one_left_sval`,
`addBig_comm_sval`.

**Signed comparison and order laws (5):** `compareSigned_trichotomy`,
`compareSigned_spec`, `compareSigned_refl`, `compareSigned_antisymm`,
`compareSigned_trans_le`.

**GCD and LCM laws (11):** `gcdLoop_zero_left`, `gcdLoop_dvd_left`,
`gcdLoop_dvd_right`, `gcdLoop_pos`, `gcdLoop_greatest`,
`lcmNat_eq_nat_lcm`, `lcmNat_zero_left`, `lcmNat_zero_right`, `lcmNat_comm`,
`lcmNat_pos`, `lcmNat_mul_gcd`.

**Parity (4):** `rawVal_mod_two_headD`, `isEvenBig_iff_even`,
`isOddBig_iff_odd`, `isEvenBig_negBig`.

**Multiply-add and base digits (4):** `mulAddSmall_val`,
`digitValue_digitCode`, `digitValue_lt_36`,
`digitValue_rejects_out_of_range`.

**Base parse/format core (8):** `parseNatAux_append`,
`parseNatAux_formatNatFuel`, `parseNatAux_formatNatBase`, `parseBaseAux_val`,
`parseBaseAux_complete`, `parseBaseAux_formatNatBase`, `parseBase_formatBase`,
`formatNatBase_chars_valid`.

**Validation and concrete examples (5):**
`parseBaseAux_rejects_invalid_char`,
`parseBaseAux_rejects_digit_ge_base`, `parseBase_decimal_example`,
`parseBase_hex_example`, `parseBaseSigned_rejects_bad_inputs`.

## Key laws

- **Signed comparison contract:** under `BigNorm`,
  `compareSigned_spec` gives `compareSigned a b = -1 ↔ sval a < sval b`,
  `= 1 ↔ sval b < sval a`, `= 0 ↔ sval a = sval b`; `compareSigned_trichotomy`
  proves the result is always in `{-1,0,1}`; reflexivity, antisymmetry and
  transitivity of `≤ 0` follow (`compareSigned_refl`,
  `compareSigned_antisymm`, `compareSigned_trans_le`).
- **Signed wrappers and multiplication:** `signBig_eq` characterizes the sign
  as `-1/0/1` by `sval p` sign under `BigNorm`;
  `isNegativeBig_iff_sval_neg` matches negative flag to `sval p < 0`;
  `sval_negBig` proves negation; `sval_mulBig` is
  `sval (mulBig a b) = sval a * sval b` for `LimbNorm` limbs, with
  `mulBig_zero_left`, `mulBig_one_left_sval`, and `mulBig_comm_sval`.
  `addBig_comm_sval` adds signed-addition commutativity at value level.
- **GCD/LCM:** existing `gcdLoop_eq` is reused to prove
  `gcdLoop_zero_left`, divisibility of both arguments, positivity for nonzero
  input, and greatest-common-divisor divisibility (`Nat.dvd_gcd`).
  `lcmNat_eq_nat_lcm` identifies the source `(a / gcd) * b` formula with
  `Nat.lcm`; zero, commutativity, positivity and
  `Nat.gcd a b * lcmNat a b = a * b` follow.
- **Parity:** `rawVal_mod_two_headD` shows high limbs contribute zero modulo 2;
  `isEvenBig_iff_even` and `isOddBig_iff_odd` relate the low-limb check to
  `rawVal % 2`; `isEvenBig_negBig` shows negation preserves parity.
- **Small multiply-add:** `mulAddSmall_val` proves
  `rawVal (mulAddSmall xs factor addend) = rawVal xs * factor + addend`,
  including the carry tail and trim/zero normalization.
- **Digit validation:** `digitValue_digitCode` round-trips every digit
  `d < 36` for both `upper = true` and `false`; `digitValue_lt_36` bounds
  decoded digits; `digitValue_rejects_out_of_range` rejects codes outside
  ASCII digit/letter ranges.
- **Base conversion round-trip:** `parseNatAux_formatNatBase` parses the
  canonical formatted digits of `n` back to `some n` for every base `2..36`;
  `parseBaseAux_val` and `parseBaseAux_complete` show the limb accumulator
  `parseBaseAux` succeeds exactly insofar as `parseNatAux` does and agrees on
  `rawVal`; `parseBaseAux_formatNatBase` combines them for formatted digits.
  `parseBase_formatBase` proves signed round-trip:
  for every `p : SB` and valid base, `parseBaseSigned base (formatBase base upper p)`
  returns `some p'` with `sval p' = sval p`.
  `formatNatBase_chars_valid` bounds all emitted codes to `48..122`.
- **Parsing rejection:** invalid characters and digits `≥ base` yield `none`
  in `parseBaseAux`; `parseBaseSigned_rejects_bad_inputs` proves bases `<2`
  or `>36` reject every input, and empty/sign-only inputs reject. Concrete
  value examples: decimal `"123"` (codes `[49,50,51]`) yields `sval = 123`,
  and hexadecimal `"ff"` (`[102,102]`) yields `sval = 255`.

## Gaps / simplifications (honest)

- Multi-limb Knuth D division, schoolbook multiplication, normalization,
  `powLoop`, and existing `cmpLimbs`/`addSigned` contracts are in earlier files
  and are not re-proved here; this file adds pure-wrapper and base-conversion
  laws only. `mulBig` is only proved commutative/identity at `sval` level; no
  `mulBig` output `LimbNorm` invariant or associativity is proved, because
  `mulLimbs` output normalization is not separately established here.
- `compareSigned` uses the four sign-case dispatch of `bigint_compare`; its
  order equivalence requires `BigNorm` (in particular canonical zero sign).
  Non-normalized negative-zero pairs are outside the contract. No
  `bigint_add_into`/`sub_into`/`mul_into` in-place variants or `bigint_abs`
  wrapper are modeled.
- GCD/LCM results are magnitude-level `Nat` laws using the existing
  `gcdLoop_eq`; no signed `BigInt` wrapper, Bezout linear combination,
  `bigint_mod_inverse`, or `bigint_gcd`'s signed/loop implementation beyond the
  existing `gcdLoop` is modeled. LCM is proved equal to `Nat.lcm`, but the
  source's intermediate `bigint_div`/`bigint_mul` calls are not executed.
- Parity is only the low-limb parity test; no parity laws for arithmetic
  operations or bit extraction (`bigint_bit`, `bigint_bit_length`,
  `trailing_zero_bits`) are modeled.
- Base parse/format is value-level:
  - `bigint_to_string_base`'s repeated `bigint_mag_div_limb` loop is not
    executed; formatting uses value-level `Nat` division/remainder in
    `formatNatFuel`. Existing `divLimb_spec` proves the single-limb step
    separately, but the loop composition is not proved.
  - `bigint_parse`'s right-to-left 9-digit decimal chunking path (and the
    existing `parseChunk` lemmas in `StdlibBigint`) is not re-connected to
    `parseBaseAux`; generic base parsing uses the `bigint_parse_base` Horner
    accumulation loop.
  - `parseBaseSigned` and `formatBase` do not model the X `Result`/`Error`
    record or messages, only `Option` success/failure; formatting assumes a
    valid base `2..36` rather than returning an error for invalid base.
  - The round-trip theorem is value-level (`sval p' = sval p`) and existential
    over `p'`; it does not assert structural pair equality, since
    `Bigint.fromLimbs` trims and canonicalizes negative zero.
  - Leading-zero inputs are accepted by Horner parsing (as in the source) but
    canonical minimal-length formatting and concrete exact limb-list outputs
    are not separately proved. The concrete examples assert value equality via
    `parseBaseAux_complete`, not literal limb-list equality.
- UTF-8/string object representation is abstracted as ASCII `List Nat`; the
  source `String`/`Result`/runtime building blocks are not modeled.
