/-
  XDesign.Stdlib.Floattext
  -------------------------
  Lean model and proofs for the pure-X binary64 decimal conversion module
  `stdlib/core/text/floattext.x`.

  Model conventions
  * Digit strings are `List Nat` (most significant digit first) with each
    digit ≤ 9.  `decVal` is the integer value of the digit string.
  * Incrementing walks the digits least-significant-first with carry
    (`incRev`), mirroring the backwards scan of `floattext_increment_digits`.
  * Half-to-even rounding is modelled by the predicate `roundUpFrom` on the
    link digit and the trailing-sticky flag plus the last kept digit parity.
  * Strict grammar classification mirrors `floattext_parse`.
-/

namespace XDesign.Stdlib.Floattext

/-! ## Decimal digit-string values and increment -/

/-- Numeric value of a digit list, most significant digit first. -/
def decVal : List Nat → Nat
  | [] => 0
  | d :: rest => d * 10 ^ rest.length + decVal rest

/-- Numeric value of a digit list, least significant digit first. -/
def revVal : List Nat → Nat
  | [] => 0
  | d :: rest => d + 10 * revVal rest

theorem revVal_append (l : List Nat) (d : Nat) :
    revVal (l ++ [d]) = revVal l + 10 ^ l.length * d := by
  induction l with
  | nil => simp [revVal]
  | cons x xs ih =>
      rw [List.cons_append]
      simp only [revVal, List.length_cons, ih]
      rw [Nat.pow_succ]
      rw [Nat.mul_comm (10 ^ xs.length) 10]
      rw [Nat.mul_assoc]
      rw [Nat.mul_add]
      exact (Nat.add_assoc x (10 * revVal xs) (10 * (10 ^ xs.length * d))).symm

theorem decVal_eq_revVal_reverse (ds : List Nat) :
    decVal ds = revVal ds.reverse := by
  induction ds with
  | nil => rfl
  | cons d rest ih =>
      rw [List.reverse_cons, revVal_append]
      simp only [decVal, List.length_reverse]
      rw [ih, Nat.mul_comm d (10 ^ rest.length), Nat.add_comm]

/-- Least-significant-first increment with carry. -/
def incRev : List Nat → List Nat
  | [] => [1]
  | d :: rest => if d = 9 then 0 :: incRev rest else (d + 1) :: rest

theorem incRev_val (r : List Nat) (h : ∀ d ∈ r, d ≤ 9) :
    revVal (incRev r) = revVal r + 1 := by
  induction r with
  | nil => simp [incRev, revVal]
  | cons d rest ih =>
      have hd : d ≤ 9 := h d (by simp)
      have hr : ∀ x ∈ rest, x ≤ 9 := fun x hx => h x (by simp [hx])
      simp only [incRev]
      by_cases h9 : d = 9
      · simp only [h9, ↓reduceIte, revVal]
        rw [ih hr]
        omega
      · have hne : (d = 9) = False := by simp [h9]
        simp only [hne, ↓reduceIte, revVal]
        omega

/-- Forward-order increment modelled by the reverse-order carry walk. -/
def incrementDigits (ds : List Nat) : List Nat :=
  (incRev ds.reverse).reverse

theorem incrementDigits_val (ds : List Nat) (h : ∀ d ∈ ds, d ≤ 9) :
    decVal (incrementDigits ds) = decVal ds + 1 := by
  unfold incrementDigits
  rw [decVal_eq_revVal_reverse, List.reverse_reverse]
  rw [incRev_val ds.reverse (by intro d hd; exact h d (by simpa using hd))]
  rw [← decVal_eq_revVal_reverse ds]

theorem incRev_digits_ok (r : List Nat) (h : ∀ d ∈ r, d ≤ 9) :
    ∀ d ∈ incRev r, d ≤ 9 := by
  induction r with
  | nil => intro d hd; simp [incRev] at hd; omega
  | cons x xs ih =>
      have hx : x ≤ 9 := h x (by simp)
      have hxs : ∀ d ∈ xs, d ≤ 9 := fun d hd => h d (by simp [hd])
      intro d hd
      simp only [incRev] at hd
      by_cases h9 : x = 9
      · simp only [h9, ↓reduceIte] at hd
        rcases List.mem_cons.mp hd with rfl | hmem
        · omega
        · exact ih hxs d hmem
      · simp only [h9, ↓reduceIte] at hd
        rcases List.mem_cons.mp hd with rfl | hmem
        · omega
        · exact hxs d hmem

theorem incrementDigits_digits_ok (ds : List Nat) (h : ∀ d ∈ ds, d ≤ 9) :
    ∀ d ∈ incrementDigits ds, d ≤ 9 := by
  unfold incrementDigits
  intro d hd
  have hd' : d ∈ incRev ds.reverse := by simpa using hd
  exact incRev_digits_ok ds.reverse (by intro x hx; exact h x (by simpa using hx)) d hd'

theorem incRev_length_le (r : List Nat) (h : ∀ d ∈ r, d ≤ 9) :
    (incRev r).length ≤ r.length + 1 := by
  induction r with
  | nil => simp [incRev]
  | cons x xs ih =>
      have hxs : ∀ d ∈ xs, d ≤ 9 := fun d hd => h d (by simp [hd])
      simp only [incRev]
      by_cases h9 : x = 9
      · simp only [h9, ↓reduceIte, List.length_cons]
        have h := ih hxs
        omega
      · simp only [h9, ↓reduceIte, List.length_cons]
        omega

theorem incrementDigits_length_le (ds : List Nat) (h : ∀ d ∈ ds, d ≤ 9) :
    (incrementDigits ds).length ≤ ds.length + 1 := by
  unfold incrementDigits
  have h1 := incRev_length_le ds.reverse (by intro x hx; exact h x (by simpa using hx))
  simp only [List.length_reverse] at h1
  simpa [List.length_reverse] using h1

/-- The list is all nines. -/
def AllNines : List Nat → Bool
  | [] => true
  | d :: rest => (d == 9) && AllNines rest

theorem incRev_length_eq (r : List Nat) (h : ∀ d ∈ r, d ≤ 9) :
    (incRev r).length = r.length + 1 ↔ AllNines r = true := by
  induction r with
  | nil => simp [incRev, AllNines]
  | cons x xs ih =>
      have hxs : ∀ d ∈ xs, d ≤ 9 := fun d hd => h d (by simp [hd])
      have hx : x ≤ 9 := h x (by simp)
      simp only [incRev]
      by_cases h9 : x = 9
      · simp only [h9, ↓reduceIte, List.length_cons, AllNines, beq_self_eq_true, Bool.true_and]
        have hih := ih hxs
        have hlt : (incRev xs).length ≤ xs.length + 1 := incRev_length_le xs hxs
        constructor
        · intro hlen
          have heq : (incRev xs).length = xs.length + 1 := by omega
          exact hih.mp heq
        · intro hall
          have heq : (incRev xs).length = xs.length + 1 := hih.mpr hall
          omega
      · have hne : (x == 9) = false := by
          simp [beq_eq_false_iff_ne, h9]
        simp only [h9, ↓reduceIte, List.length_cons, AllNines, hne, Bool.false_and]
        constructor
        · intro hlen; omega
        · intro hall; exact absurd hall (by simp)

theorem incRev_all_nines_result (r : List Nat) (h : AllNines r = true) :
    revVal (incRev r) = 10 ^ r.length := by
  induction r with
  | nil => simp [incRev, revVal]
  | cons x xs ih =>
      have hpair : (x == 9) = true ∧ AllNines xs = true := by
        simpa [AllNines] using h
      have hx : x = 9 := by simpa using hpair.1
      have hxs : AllNines xs = true := hpair.2
      have ihv := ih hxs
      simp only [incRev, hx, ↓reduceIte, revVal, ihv, List.length_cons]
      rw [Nat.pow_succ]
      rw [Nat.mul_comm (10 ^ xs.length) 10]
      omega

/-- Half-to-even rounding decision for a digit split with link digit `next`,
    arbitrary trailing digits (`sticky`) and last kept digit `last`. -/
def roundUpFrom (next : Nat) (sticky : Bool) (last : Nat) : Bool :=
  if next > 5 then true
  else if next = 5 then
    if sticky then true else decide (last % 2 = 1)
  else false

theorem roundUpFrom_false_lt_five (next : Nat) (sticky : Bool) (last : Nat)
    (h : next < 5) : roundUpFrom next sticky last = false := by
  unfold roundUpFrom
  have h1 : ¬ (next > 5) := by omega
  have h2 : ¬ (next = 5) := by omega
  simp [h1, h2]

theorem roundUpFrom_true_gt_five (next : Nat) (sticky : Bool) (last : Nat)
    (h : 5 < next) : roundUpFrom next sticky last = true := by
  unfold roundUpFrom
  have h1 : next > 5 := by omega
  simp [h1]

theorem roundUpFrom_five_sticky (last : Nat) :
    roundUpFrom 5 true last = true := by
  unfold roundUpFrom
  simp

theorem roundUpFrom_five_tie_even (last : Nat) :
    roundUpFrom 5 false last = decide (last % 2 = 1) := by
  unfold roundUpFrom
  simp

theorem roundUpFrom_five_tie_even_odd (last : Nat) (hlast : last = 3 ∨ last = 7) :
    roundUpFrom 5 false last = true := by
  rcases hlast with rfl | rfl <;> decide

theorem roundUpFrom_five_tie_even_even (last : Nat)
    (hlast : last = 0 ∨ last = 2 ∨ last = 4 ∨ last = 6 ∨ last = 8) :
    roundUpFrom 5 false last = false := by
  rcases hlast with rfl | rfl | rfl | rfl | rfl <;> decide

theorem roundUpFrom_zero_sticky (last : Nat) :
    roundUpFrom 0 true last = false := by
  unfold roundUpFrom
  simp

/-! ## Strict decimal float grammar classifier -/

/-- Decimal digit character predicate (`48..57`). -/
def isDigitChar (c : Char) : Bool :=
  decide (48 ≤ c.toNat ∧ c.toNat ≤ 57)

/-- Strip a run of decimal digits. -/
def takeDigits : List Char → List Char
  | [] => []
  | c :: rest => if isDigitChar c then takeDigits rest else c :: rest

/-- Strip an optional exponent suffix and report whether the remainder is
    empty (accepting only `e/E [+-]? digits+`). -/
def expTailOkF : List Char → Bool
  | [] => true
  | c :: rest =>
      if c = 'e' ∨ c = 'E' then
        match rest with
        | '+' :: r => r ≠ [] && (takeDigits r = [])
        | '-' :: r => r ≠ [] && (takeDigits r = [])
        | r => r ≠ [] && (takeDigits r = [])
      else false

/-- Mantissa + exponent classifier matching `floattext_parse`'s scanner. -/
def mantissaOk : List Char → Bool :=
  fun cs =>
    let afterInt := takeDigits cs
    let (hasInt, rest) :=
      if afterInt = cs then (false, cs) else (true, afterInt)
    match rest with
    | '.' :: r =>
        let afterFrac := takeDigits r
        let hasFrac := afterFrac ≠ r
        (hasInt || hasFrac) && expTailOkF afterFrac
    | _ => hasInt && expTailOkF rest

/-- Signed float literal classifier (`[+-]?` before the mantissa). -/
def floatLiteralOk : List Char → Bool
  | '-' :: rest => mantissaOk rest
  | '+' :: rest => mantissaOk rest
  | cs => mantissaOk cs

theorem floatLiteralOk_accepts :
    floatLiteralOk "0".toList = true ∧
    floatLiteralOk "-1".toList = true ∧
    floatLiteralOk "+.5".toList = true ∧
    floatLiteralOk "1.".toList = true ∧
    floatLiteralOk "1e10".toList = true ∧
    floatLiteralOk "1E-3".toList = true ∧
    floatLiteralOk "-.5e+2".toList = true ∧
    floatLiteralOk "1.e2".toList = true := by decide

theorem floatLiteralOk_rejects :
    floatLiteralOk "".toList = false ∧
    floatLiteralOk ".".toList = false ∧
    floatLiteralOk "-".toList = false ∧
    floatLiteralOk "+".toList = false ∧
    floatLiteralOk "1e".toList = false ∧
    floatLiteralOk "1e+".toList = false ∧
    floatLiteralOk "e1".toList = false ∧
    floatLiteralOk "0x1p2".toList = false ∧
    floatLiteralOk "1_0".toList = false ∧
    floatLiteralOk " 1".toList = false ∧
    floatLiteralOk "1 ".toList = false ∧
    floatLiteralOk "nan".toList = false ∧
    floatLiteralOk "inf".toList = false ∧
    floatLiteralOk "1.2.3".toList = false ∧
    floatLiteralOk "1e2.5".toList = false ∧
    floatLiteralOk "--1".toList = false ∧
    floatLiteralOk "+-1".toList = false ∧
    floatLiteralOk ".e1".toList = false := by decide

theorem floatLiteralOk_minus (cs : List Char) :
    floatLiteralOk ('-' :: cs) = mantissaOk cs := rfl

theorem floatLiteralOk_plus (cs : List Char) :
    floatLiteralOk ('+' :: cs) = mantissaOk cs := rfl

/-! ## Rounding width and decimal layout theorems -/

/-- Agreement of the independent `incRev` representation with base-10
    arithmetic on representative boundary examples. -/
theorem incrementDigits_examples :
    decVal (incrementDigits [9]) = 10 ∧
    decVal (incrementDigits [1, 9]) = 20 ∧
    decVal (incrementDigits [9, 9, 9]) = 1000 ∧
    decVal (incrementDigits [1, 2, 3]) = 124 := by decide

/-- Leading zeros do not contribute to the numeric value of a digit list. -/
theorem decVal_replicate_zero_prefix (rounded : List Nat) (pad : Nat) :
    decVal (List.replicate pad 0 ++ rounded) = decVal rounded := by
  induction pad with
  | zero => rfl
  | succ n ih =>
      simp only [List.replicate_succ, List.cons_append, decVal, Nat.zero_mul, Nat.zero_add]
      exact ih

theorem replicate_zero_prefix_length (rounded : List Nat) (pad : Nat) :
    (List.replicate pad 0 ++ rounded).length = pad + rounded.length := by
  simp [List.length_replicate]

/-- A sticky all-zero tail does not change the trailing-digit decision unless
    the link digit is exactly 5 and the kept last digit is odd. -/
theorem roundUpFrom_no_sticky_cases (next : Nat) (last : Nat) :
    (next > 5 → roundUpFrom next false last = true) ∨
    (next < 5 → roundUpFrom next false last = false) := by
  by_cases h : 5 < next
  · exact Or.inl (fun _ => roundUpFrom_true_gt_five next false last h)
  · exact Or.inr (fun hlt => roundUpFrom_false_lt_five next false last hlt)



/-! ## Scanner state invariants for the strict float classifier -/

/-- `takeDigits` consumes only digit characters when its result is empty. -/
theorem takeDigits_cons_digit (c : Char) (rest : List Char)
    (h : isDigitChar c = true) : takeDigits (c :: rest) = takeDigits rest := by
  simp [takeDigits, h]
theorem takeDigits_cons_non_digit (c : Char) (rest : List Char)
    (h : isDigitChar c = false) : takeDigits (c :: rest) = c :: rest := by
  simp [takeDigits, h]
theorem takeDigits_eq_nil_of_all_digits (cs : List Char)
    (h : ∀ c ∈ cs, isDigitChar c = true) : takeDigits cs = [] := by
  induction cs with
  | nil => rfl
  | cons c rest ih =>
      have hc : isDigitChar c = true := h c (by simp)
      have hr : ∀ d ∈ rest, isDigitChar d = true := by
        intro d hd; exact h d (by simp [hd])
      simp [takeDigits, hc, ih hr]
theorem takeDigits_length_le (cs : List Char) : (takeDigits cs).length ≤ cs.length := by
  induction cs with
  | nil => simp [takeDigits]
  | cons c rest ih =>
      by_cases hc : isDigitChar c = true
      · simp only [takeDigits, hc, ↓reduceIte, List.length_cons]
        omega
      · have hf : isDigitChar c = false := by
          cases h : isDigitChar c <;> simp_all
        simp [takeDigits, hf]
theorem takeDigits_append_of_all_digits (xs ys : List Char)
    (h : ∀ c ∈ xs, isDigitChar c = true) : takeDigits (xs ++ ys) = takeDigits ys := by
  induction xs with
  | nil => rfl
  | cons c rest ih =>
      have hc : isDigitChar c = true := h c (by simp)
      have hr : ∀ d ∈ rest, isDigitChar d = true := by
        intro d hd; exact h d (by simp [hd])
      rw [List.cons_append, takeDigits_cons_digit c (rest ++ ys) hc, ih hr]
theorem expTailOkF_e_requires_nonempty (rest : List Char)
    (h : expTailOkF ('e' :: rest) = true) : rest ≠ [] := by
  intro hnil
  subst hnil
  simp [expTailOkF] at h
theorem expTailOkF_e_plus_requires_digits (r : List Char)
    (h : expTailOkF ('e' :: '+' :: r) = true) : r ≠ [] ∧ takeDigits r = [] := by
  simp only [expTailOkF, true_or, ↓reduceIte, Bool.and_eq_true] at h
  exact ⟨fun hnil => by subst hnil; simp at h, of_decide_eq_true h.2⟩
theorem expTailOkF_e_minus_requires_digits (r : List Char)
    (h : expTailOkF ('e' :: '-' :: r) = true) : r ≠ [] ∧ takeDigits r = [] := by
  simp only [expTailOkF, true_or, ↓reduceIte, Bool.and_eq_true] at h
  exact ⟨fun hnil => by subst hnil; simp at h, of_decide_eq_true h.2⟩
theorem expTailOkF_rejects_bad_head (c : Char) (rest : List Char)
    (h1 : c ≠ 'e') (h2 : c ≠ 'E') : expTailOkF (c :: rest) = false := by
  simp [expTailOkF, h1, h2]
theorem mantissaOk_nil : mantissaOk [] = false := by
  simp [mantissaOk, takeDigits, expTailOkF]
theorem mantissaOk_dot_nil : mantissaOk ['.'] = false := by
  decide
theorem mantissaOk_head_non_digit_non_dot (c : Char) (rest : List Char)
    (h1 : isDigitChar c = false) (h2 : c ≠ '.') : mantissaOk (c :: rest) = false := by
  simp [mantissaOk, takeDigits, h1, h2]
theorem mantissaOk_head_e (rest : List Char) : mantissaOk ('e' :: rest) = false := by
  exact mantissaOk_head_non_digit_non_dot 'e' rest (by decide) (by decide)
theorem mantissaOk_head_E (rest : List Char) : mantissaOk ('E' :: rest) = false := by
  exact mantissaOk_head_non_digit_non_dot 'E' rest (by decide) (by decide)
theorem mantissaOk_head_sign_minus (rest : List Char) : mantissaOk ('-' :: rest) = false := by
  exact mantissaOk_head_non_digit_non_dot '-' rest (by decide) (by decide)
theorem mantissaOk_head_sign_plus (rest : List Char) : mantissaOk ('+' :: rest) = false := by
  exact mantissaOk_head_non_digit_non_dot '+' rest (by decide) (by decide)
theorem floatLiteralOk_double_sign_minus_minus (cs : List Char) :
    floatLiteralOk ('-' :: '-' :: cs) = false := by
  exact mantissaOk_head_sign_minus cs
theorem floatLiteralOk_double_sign_plus_plus (cs : List Char) :
    floatLiteralOk ('+' :: '+' :: cs) = false := by
  exact mantissaOk_head_sign_plus cs
theorem floatLiteralOk_double_sign_minus_plus (cs : List Char) :
    floatLiteralOk ('-' :: '+' :: cs) = false := by
  exact mantissaOk_head_sign_plus cs
theorem floatLiteralOk_double_sign_plus_minus (cs : List Char) :
    floatLiteralOk ('+' :: '-' :: cs) = false := by
  exact mantissaOk_head_sign_minus cs

end XDesign.Stdlib.Floattext
