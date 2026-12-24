# X Stdlib Floattext — Lean 4 Proof Ledger

This ledger records the Lean 4.37.1 model and machine-checked contracts in
`formal/XDesign/StdlibFloattext.lean` (namespace `XDesign.Stdlib.Floattext`)
for the pure-X binary64 decimal conversion module
`stdlib/core/text/floattext.x`.

## Scope

- Modeled: decimal digit-list valuation (`decVal`, `revVal`), carry increment
  (`incRev`, `incrementDigits`), length growth, all-nines carry value,
  half-to-even rounding decision predicate (`roundUpFrom`) and strict decimal
  float grammar classification (`floatLiteralOk`) with accepted/rejected
  examples, plus leading-zero layout lemmas and scanner-state invariants for
  `takeDigits` / `expTailOkF` / `mantissaOk` / `floatLiteralOk`.
- Not modeled here: the binary64 decomposition via X float arithmetic, the
  exact integer-based mantissa/exponent rounding to 53 bits in
  `floattext_parse`, and the public `floattext.fixed` / `scientific` strings
  for special values. These are covered by the differential test
  `test/stdlib/floattext_diff_test.x` (runtime reference vectors).

## Theorems (45)

- `revVal_append`, `decVal_eq_revVal_reverse`: value of reversed/forward digit lists.
- `incRev_val`, `incrementDigits_val`: increment adds one to the decimal value.
- `incRev_digits_ok`, `incrementDigits_digits_ok`: increment stays within digits 0..9.
- `incRev_length_le`, `incrementDigits_length_le`: length grows by at most one.
- `incRev_length_eq`: length grows by exactly one iff the input is all nines.
- `incRev_all_nines_result`: all-nines carry yields `10 ^ length`.
- `incrementDigits_examples`: numeric boundary examples (`9 -> 10`, `99 -> 100`, ...).
- `roundUpFrom_false_lt_five`, `roundUpFrom_true_gt_five`,
  `roundUpFrom_five_sticky`, `roundUpFrom_five_tie_even`,
  `roundUpFrom_five_tie_even_odd`, `roundUpFrom_five_tie_even_even`,
  `roundUpFrom_zero_sticky`, `roundUpFrom_no_sticky_cases`: half-to-even decision table.
- `decVal_replicate_zero_prefix`, `replicate_zero_prefix_length`: leading-zero layout lemmas.
- `floatLiteralOk_accepts`, `floatLiteralOk_rejects`, `floatLiteralOk_minus`,
  `floatLiteralOk_plus`: strict grammar classifier and signs.
- Scanner state invariants (added): `takeDigits_cons_digit`,
  `takeDigits_cons_non_digit`, `takeDigits_eq_nil_of_all_digits`,
  `takeDigits_length_le`, `takeDigits_append_of_all_digits` (`takeDigits`
  consumes exactly a digit run, never grows the list, and skips digit
  prefixes); `expTailOkF_e_requires_nonempty`,
  `expTailOkF_e_plus_requires_digits`, `expTailOkF_e_minus_requires_digits`,
  `expTailOkF_rejects_bad_head` (`expTailOkF` requires at least one
  exponent digit after `e/E` and optional sign); `mantissaOk_nil`,
  `mantissaOk_dot_nil`, `mantissaOk_head_non_digit_non_dot`,
  `mantissaOk_head_e`, `mantissaOk_head_E`, `mantissaOk_head_sign_minus`,
  `mantissaOk_head_sign_plus` (mantissa must begin with a digit or `.`);
  `floatLiteralOk_double_sign_minus_minus`,
  `floatLiteralOk_double_sign_plus_plus`,
  `floatLiteralOk_double_sign_minus_plus`,
  `floatLiteralOk_double_sign_plus_minus` (sign is not idempotent: double
  signs reject; single-sign application is idempotent via `mantissaOk`).

No `sorry`, `admit`, `native_decide` or custom axioms.  The `incrementDigits`
theorems (`incrementDigits_val`, `incrementDigits_digits_ok`,
`incrementDigits_length_le`, `incrementDigits_examples`) are not duplicated by
the added scanner invariants.

## Build

`cd formal && PATH=/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH lake build`
→ `Build completed successfully (115 jobs)` (Lean 4.37.1).
