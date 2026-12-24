# Proof Ledger: StdlibTesting

**File:** `formal/XDesign/StdlibTesting.lean`
**Namespace:** `XDesign.Stdlib.Testing`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibTesting.lean
```
**Check result:** exit 0, no errors, no warnings. `lake build` (with `import XDesign.StdlibTesting` added to `XDesign.lean`) succeeds: `Build completed successfully (125 jobs)`.
**Checks:** 37 `theorem` declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`. `#print axioms` on representative theorems (`isTrue_pass_iff`, `equal_pass_iff`, `notEqual_pass_iff`, `isNone_pass_iff`, `isSome_pass_iff`, `closeEnoughNat_iff`, `closeEnoughNat_refl`, `runAll_pass_iff`, `runAll_pair_pass_iff`) reports only subsets of `[propext, Classical.choice, Quot.sound]`.

## Source under proof

`stdlib/core/lang/testing.x` (module `testing`, 99 lines) — the lightweight assertion
module in the stage0 compiler closure.  Eight functions: `testing_fail`,
`testing_is_true`, `testing_is_false`, `testing_equal`, `testing_not_equal`,
`testing_is_none`, `testing_is_some`, `testing_close_enough`.  Every failure path
calls the `_runtime_fail` primitive.

## Model conventions and assumptions

- `Outcome` abstracts the observable result of one assertion: `pass` (normal
  return) or `fail message` (the `_runtime_fail` panic path).  The process abort,
  exit status and stderr output are not modelled.
- Each assertion is a pure function returning `Outcome`: `isTrue`, `isFalse`,
  `equal`, `notEqual`, `isNone`, `isSome`, and the finite branch `closeEnoughNat`.
- Generic equality is parametrised by `[BEq α] [LawfulBEq α]`, matching X's
  `==` / `!=` on the type parameter; pass/fail theorems are stated in terms of
  propositional equality `actual = expected`.
- Failure detail strings are abstracted: `withSuffix base message` models the
  `" (" + message + ")"` suffix branch of `testing_equal`, `testing_not_equal`,
  `testing_is_none` and `testing_close_enough`; the formatted expected/got
  values produced by `string(expected)` / `string(actual)` are replaced by the
  constant base `"testing.equal failed"` etc.
- Floats are not modelled with IEEE-754 NaN bit patterns.  `closeEnoughNat`
  models the finite, non-negative-tolerance branch on natural numbers
  (`natAbsDiff actual expected ≤ tolerance`); negative tolerance rejection and
  NaN handling in `testing_close_enough` are unmodelled (see gaps).
- `runAll` models a sequence of assertions in source order: the first failing
  assertion short-circuits the remaining checks.

## Theorem list (37)

**Message helpers (7):** `withSuffix_empty`, `withSuffix_nonempty`,
`withSuffix_none`, `isTrueMsg_empty`, `isTrueMsg_nonempty`, `isFalseMsg_empty`,
`isSomeMsg_empty`.

**Truth assertions (8):** `isTrue_pass_iff`, `isTrue_pass`, `isTrue_fail`,
`isTrue_fail_iff`, `isFalse_pass_iff`, `isFalse_fail_iff`, `isFalse_fail`,
`isFalse_pass`.

**Equality assertions (4):** `equal_pass_iff`, `notEqual_pass_iff`,
`equal_nat_refl`, `notEqual_nat_irrefl`.

**Option assertions (4):** `isNone_pass_iff`, `isSome_pass_iff`,
`isNone_fail_some`, `isSome_fail_none`.

**Tolerance assertions on natural numbers (8):** `natAbsDiff_symm`,
`natAbsDiff_le_iff`, `natAbsDiff_zero_iff`, `closeEnoughNat_iff`,
`closeEnoughNat_refl`, `closeEnoughNat_symm`, `closeEnoughNat_zero_iff`,
`closeEnoughNat_mono`.

**Sequence of assertions (6):** `runAll_nil`, `runAll_cons_pass`,
`runAll_cons_fail`, `runAll_pass_iff`, `runAll_pair_pass_iff`,
`runAll_short_circuit`.

## Key laws

- **Pass/fail characterisation:** `isTrue_pass_iff` (`is_true c m` passes iff
  `c = true`), `isFalse_pass_iff` (passes iff `c = false`), `equal_pass_iff`
  (passes iff `actual = expected`), `notEqual_pass_iff` (passes iff
  `actual ≠ expected`), `isNone_pass_iff` (passes iff `value = none`),
  `isSome_pass_iff` (passes iff `∃ inner, value = some inner`).
- **Failure messages:** `isTrueMsg_nonempty` shows the `": " ++ message` branch;
  `isTrueMsg_empty` / `isFalseMsg_empty` / `isSomeMsg_empty` the bare message;
  `withSuffix_nonempty` / `withSuffix_none` the parenthesised suffix branch.
- **Distance:** `natAbsDiff_le_iff` (`|a - b| ≤ t ↔ a ≤ b + t ∧ b ≤ a + t`),
  `natAbsDiff_symm`, `natAbsDiff_zero_iff`.
- **Tolerance:** `closeEnoughNat_iff` (passes iff both one-sided inequalities
  hold), `closeEnoughNat_refl`, `closeEnoughNat_symm`,
  `closeEnoughNat_zero_iff` (zero tolerance = exact equality),
  `closeEnoughNat_mono` (a larger tolerance stays passing).
- **Assertion sequence:** `runAll_pass_iff` (all assertions pass iff every
  element is `pass`), `runAll_pair_pass_iff` (two-check sequence passes iff both
  conditions hold), `runAll_short_circuit` (a failing first check returns its
  failure without evaluating the rest).

## Gaps / simplifications (honest)

- The runtime `_runtime_fail` abort (message printing, exit code, unwinding) is
  not modelled; `fail` only records the message string.
- The value formatting in failure details (`string(expected)`, `string(actual)`,
  `string(inner)`, `string(tolerance)`) is abstracted away; only the `" (" + message + ")"`
  suffix branch is modelled.
- `testing_close_enough`'s float behaviour is only modelled on the finite,
  non-negative-tolerance branch over natural numbers; negative tolerance
  rejection, NaN detection (`actual != actual`), and IEEE-754 rounding are not
  modelled.
- The default `message: string = ""` argument is a call-site elaboration detail
  in X and is not modelled separately.
- Traps/effects while evaluating `actual`/`expected`/`condition` arguments and
  concurrency between assertions are not modelled.
- Test discovery and execution (`x test`) are toolchain behaviour, not part of
  `stdlib/core/lang/testing.x`.
