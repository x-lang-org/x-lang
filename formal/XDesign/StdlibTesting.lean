/-
  XDesign.Stdlib.Testing
  ----------------------
  Lean model and proofs for the pure assertion semantics of the X standard
  library module `stdlib/core/lang/testing.x` (module `testing`), one of the
  nineteen modules in the stage0 compiler closure.

  Model conventions
  * `Outcome` abstracts the observable result of an assertion: `pass`
    (normal return) or `fail message` (the runtime `_runtime_fail` panic
    path).  The panic abort itself (exit status, stderr) is not modelled.
  * Each assertion is a pure function returning `Outcome`: `isTrue`,
    `isFalse`, `equal`, `notEqual`, `isNone`, `isSome`, and `closeEnoughNat`.
  * Generic equality is parametrised by a `BEq` instance with `LawfulBEq`
    (X's `==` / `!=` on the type parameter); the theorems state pass/fail in
    terms of propositional equality.
  * Failure detail strings are abstracted: `withSuffix base message` models
    the `" (" + message + ")"` suffix branch; the formatted expected/got
    values (`string(expected)`, `string(actual)`) in `equal` / `notEqual` /
    `isNone` / `closeEnough` are not modelled character by character.
  * Floating-point special values are not modelled with IEEE-754 NaN bit
    patterns.  `closeEnoughNat` models the finite, non-negative-tolerance
    branch on natural numbers (absolute difference ≤ tolerance); rejection
    of a negative tolerance and NaN handling are recorded in the ledger.
  * `runAll` models a sequence of assertions: assertions run left to right
    and the first failing assertion short-circuits the sequence.
-/

namespace XDesign.Stdlib.Testing

/-- Observable result of one assertion. -/
inductive Outcome where
  | pass
  | fail (message : String)
  deriving Repr, DecidableEq

/-- Append a non-empty user message in parentheses, as testing.x does. -/
def withSuffix (base : String) (message : String) : String :=
  if message.length > 0 then base ++ " (" ++ message ++ ")" else base

/-- Failure detail of `testing.is_true`. -/
def isTrueMsg (message : String) : String :=
  if message.length > 0 then "testing.is_true failed: " ++ message
  else "testing.is_true failed"

/-- Failure detail of `testing.is_false`. -/
def isFalseMsg (message : String) : String :=
  if message.length > 0 then "testing.is_false failed: " ++ message
  else "testing.is_false failed"

/-- Failure detail of `testing.is_some`. -/
def isSomeMsg (message : String) : String :=
  if message.length > 0 then "testing.is_some failed: " ++ message
  else "testing.is_some failed"

/-- `testing.is_true(condition, message)`. -/
def isTrue (condition : Bool) (message : String) : Outcome :=
  if condition then Outcome.pass else Outcome.fail (isTrueMsg message)

/-- `testing.is_false(condition, message)`. -/
def isFalse (condition : Bool) (message : String) : Outcome :=
  if condition then Outcome.fail (isFalseMsg message) else Outcome.pass

/-- `testing.equal(actual, expected, message)`. -/
def equal [BEq α] (actual expected : α) (message : String) : Outcome :=
  if actual == expected then Outcome.pass
  else Outcome.fail (withSuffix "testing.equal failed" message)

/-- `testing.not_equal(actual, expected, message)`. -/
def notEqual [BEq α] (actual expected : α) (message : String) : Outcome :=
  if actual == expected then Outcome.fail (withSuffix "testing.not_equal failed" message)
  else Outcome.pass

/-- `testing.is_none(value, message)`. -/
def isNone {α : Type} (value : Option α) (message : String) : Outcome :=
  match value with
  | none => Outcome.pass
  | some _ => Outcome.fail (withSuffix "testing.is_none failed" message)

/-- `testing.is_some(value, message)`. -/
def isSome {α : Type} (value : Option α) (message : String) : Outcome :=
  match value with
  | some _ => Outcome.pass
  | none => Outcome.fail (isSomeMsg message)

/-- Absolute difference on natural numbers. -/
def natAbsDiff (a b : Nat) : Nat := if a ≤ b then b - a else a - b

/-- Finite non-negative-tolerance branch of `testing.close_enough`. -/
def closeEnoughNat (actual expected tolerance : Nat) : Bool :=
  decide (natAbsDiff actual expected ≤ tolerance)

/-- Sequence of assertions: left to right, first failure short-circuits. -/
def runAll : List Outcome → Outcome
  | [] => Outcome.pass
  | Outcome.pass :: rest => runAll rest
  | Outcome.fail message :: _ => Outcome.fail message

/-! ### Message helpers -/

theorem withSuffix_empty (base : String) : withSuffix base "" = base := by
  simp [withSuffix]

theorem withSuffix_nonempty (base message : String) (h : message.length > 0) :
    withSuffix base message = base ++ " (" ++ message ++ ")" := by
  unfold withSuffix
  rw [ite_eq_left h]

theorem withSuffix_none (base message : String) (h : ¬ message.length > 0) :
    withSuffix base message = base := by
  unfold withSuffix
  rw [ite_eq_right h]

theorem isTrueMsg_empty : isTrueMsg "" = "testing.is_true failed" := by
  simp [isTrueMsg]

theorem isTrueMsg_nonempty (message : String) (h : message.length > 0) :
    isTrueMsg message = "testing.is_true failed: " ++ message := by
  unfold isTrueMsg
  rw [ite_eq_left h]

theorem isFalseMsg_empty : isFalseMsg "" = "testing.is_false failed" := by
  simp [isFalseMsg]

theorem isSomeMsg_empty : isSomeMsg "" = "testing.is_some failed" := by
  simp [isSomeMsg]

/-! ### Truth assertions -/

theorem isTrue_pass_iff (condition : Bool) (message : String) :
    isTrue condition message = Outcome.pass ↔ condition = true := by
  unfold isTrue
  by_cases h : condition = true
  · simp [h]
  · simp [h]

theorem isTrue_pass (message : String) : isTrue true message = Outcome.pass := rfl

theorem isTrue_fail (message : String) :
    isTrue false message = Outcome.fail (isTrueMsg message) := rfl

theorem isTrue_fail_iff (condition : Bool) (message : String) :
    isTrue condition message = Outcome.fail (isTrueMsg message) ↔ condition = false := by
  unfold isTrue
  by_cases h : condition = true
  · simp [h]
  · simp [h]

theorem isFalse_pass_iff (condition : Bool) (message : String) :
    isFalse condition message = Outcome.pass ↔ condition = false := by
  unfold isFalse
  by_cases h : condition = true
  · simp [h]
  · simp [h]

theorem isFalse_fail_iff (condition : Bool) (message : String) :
    isFalse condition message = Outcome.fail (isFalseMsg message) ↔ condition = true := by
  unfold isFalse
  by_cases h : condition = true
  · simp [h]
  · simp [h]

theorem isFalse_fail (message : String) :
    isFalse true message = Outcome.fail (isFalseMsg message) := rfl

theorem isFalse_pass (message : String) : isFalse false message = Outcome.pass := rfl

/-! ### Equality assertions -/

theorem equal_pass_iff {α : Type} [BEq α] [LawfulBEq α]
    (actual expected : α) (message : String) :
    equal actual expected message = Outcome.pass ↔ actual = expected := by
  unfold equal
  by_cases h : (actual == expected) = true
  · have hab : actual = expected := beq_iff_eq.mp h
    simp [hab]
  · have hab : actual ≠ expected := fun he => h (beq_iff_eq.mpr he)
    simp [h, hab]

theorem notEqual_pass_iff {α : Type} [BEq α] [LawfulBEq α]
    (actual expected : α) (message : String) :
    notEqual actual expected message = Outcome.pass ↔ actual ≠ expected := by
  unfold notEqual
  by_cases h : (actual == expected) = true
  · have hab : actual = expected := beq_iff_eq.mp h
    simp [hab]
  · have hab : actual ≠ expected := fun he => h (beq_iff_eq.mpr he)
    simp [h, hab]

theorem equal_nat_refl (n : Nat) (message : String) :
    equal n n message = Outcome.pass :=
  (equal_pass_iff n n message).mpr rfl

theorem notEqual_nat_irrefl (n : Nat) (message : String) :
    notEqual n n message = Outcome.fail (withSuffix "testing.not_equal failed" message) := by
  simp [notEqual]

/-! ### Option assertions -/

theorem isNone_pass_iff {α : Type} (value : Option α) (message : String) :
    isNone value message = Outcome.pass ↔ value = none := by
  cases value with
  | none => simp [isNone]
  | some _ => simp [isNone]

theorem isSome_pass_iff {α : Type} (value : Option α) (message : String) :
    isSome value message = Outcome.pass ↔ ∃ inner, value = some inner := by
  cases value with
  | none => simp [isSome]
  | some inner =>
      constructor
      · intro _; exact ⟨inner, rfl⟩
      · intro _; simp [isSome]

theorem isNone_fail_some {α : Type} (inner : α) (message : String) :
    isNone (some inner) message =
      Outcome.fail (withSuffix "testing.is_none failed" message) := rfl

theorem isSome_fail_none (message : String) :
    isSome (none : Option Nat) message = Outcome.fail (isSomeMsg message) := rfl

/-! ### Tolerance assertions on natural numbers -/

theorem natAbsDiff_symm (a b : Nat) : natAbsDiff a b = natAbsDiff b a := by
  unfold natAbsDiff
  by_cases h : a ≤ b
  · rw [ite_eq_left h]
    by_cases h' : b ≤ a
    · rw [ite_eq_left h']; omega
    · rw [ite_eq_right h']
  · rw [ite_eq_right h]
    have h' : b ≤ a := Nat.le_of_lt (Nat.lt_of_not_le h)
    rw [ite_eq_left h']

theorem natAbsDiff_le_iff (a b tolerance : Nat) :
    natAbsDiff a b ≤ tolerance ↔ a ≤ b + tolerance ∧ b ≤ a + tolerance := by
  unfold natAbsDiff
  by_cases h : a ≤ b
  · rw [ite_eq_left h]; omega
  · rw [ite_eq_right h]; omega

theorem natAbsDiff_zero_iff (a b : Nat) : natAbsDiff a b = 0 ↔ a = b := by
  unfold natAbsDiff
  by_cases h : a ≤ b
  · rw [ite_eq_left h]; omega
  · rw [ite_eq_right h]; omega

theorem closeEnoughNat_iff (actual expected tolerance : Nat) :
    closeEnoughNat actual expected tolerance = true ↔
      actual ≤ expected + tolerance ∧ expected ≤ actual + tolerance := by
  unfold closeEnoughNat
  rw [decide_eq_true_iff, natAbsDiff_le_iff]

theorem closeEnoughNat_refl (actual tolerance : Nat) :
    closeEnoughNat actual actual tolerance = true := by
  rw [closeEnoughNat_iff]; omega

theorem closeEnoughNat_symm (actual expected tolerance : Nat) :
    closeEnoughNat actual expected tolerance = closeEnoughNat expected actual tolerance := by
  unfold closeEnoughNat
  rw [natAbsDiff_symm]

theorem closeEnoughNat_zero_iff (actual expected : Nat) :
    closeEnoughNat actual expected 0 = true ↔ actual = expected := by
  rw [closeEnoughNat_iff]; omega

theorem closeEnoughNat_mono (actual expected t1 t2 : Nat) (hle : t1 ≤ t2)
    (h : closeEnoughNat actual expected t1 = true) :
    closeEnoughNat actual expected t2 = true := by
  rw [closeEnoughNat_iff] at h ⊢
  omega

/-! ### Sequence of assertions -/

theorem runAll_nil : runAll [] = Outcome.pass := rfl

theorem runAll_cons_pass (rest : List Outcome) :
    runAll (Outcome.pass :: rest) = runAll rest := rfl

theorem runAll_cons_fail (message : String) (rest : List Outcome) :
    runAll (Outcome.fail message :: rest) = Outcome.fail message := rfl

theorem runAll_pass_iff : ∀ (outcomes : List Outcome),
    runAll outcomes = Outcome.pass ↔ ∀ o ∈ outcomes, o = Outcome.pass
  | [] => by simp [runAll]
  | o :: rest => by
      cases o with
      | pass =>
          simp only [runAll, List.mem_cons]
          constructor
          · intro h o' ho'
            rcases ho' with rfl | hmem
            · rfl
            · exact (runAll_pass_iff rest).mp h o' hmem
          · intro h
            apply (runAll_pass_iff rest).mpr
            intro o' hmem
            exact h o' (Or.inr hmem)
      | fail message =>
          simp [runAll]

theorem runAll_pair_pass_iff {α : Type} [BEq α] [LawfulBEq α]
    (condition : Bool) (actual expected : α) (message : String) :
    runAll [isTrue condition message, equal actual expected message] = Outcome.pass ↔
      condition = true ∧ actual = expected := by
  rw [runAll_pass_iff]
  constructor
  · intro h
    constructor
    · exact (isTrue_pass_iff condition message).mp (h (isTrue condition message) (by simp))
    · exact (equal_pass_iff actual expected message).mp (h (equal actual expected message) (by simp))
  · intro h o ho
    simp only [List.mem_cons, List.not_mem_nil, or_false] at ho
    rcases ho with rfl | rfl
    · exact (isTrue_pass_iff condition message).mpr h.1
    · exact (equal_pass_iff actual expected message).mpr h.2

theorem runAll_short_circuit (condition : Bool) (actual expected : Nat)
    (message : String) (h : condition = false) :
    runAll [isTrue condition message, equal actual expected message] =
      Outcome.fail (isTrueMsg message) := by
  simp [runAll, isTrue, h]

end XDesign.Stdlib.Testing
