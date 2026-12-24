/-
  XDesign.Stdlib.CompatZigMoreK
  ----------------------------
  Lean 4 models and machine-checked contracts for complementary pure subsets
  of small stdlib/ext/compat-zig modules:

    * `zigmathapi.x`  — truncating/floor/ceil division, exact division,
                        power-of-two rounding, checked 64-bit arithmetic,
                        sign extension, byte-level big-bit operations, CLZ,
                        two's-complement bit counts, fixed-width bitwise NOT,
                        byte swap and complex multiply-by-i
    * `zigzig3.x`     — little-endian encoders, compiler protocol framing,
                        error-bundle allocation/reading, color environment
                        selection, artifact cache names, CRT basenames, libc
                        directory detection, subprocess command formatting,
                        token smith source joining, Windows SDK comparison and
                        ZON identifier generation
    * `zigmemapi.x`   — generic list append/remove helpers, concat, text
                        equality, find-min, rotate/reverse and windows
    * `zigzir.x`      — switch-item bit packing, declaration body splitting,
                        body/ref slices, type declaration filters and param
                        body lookup
    * `zigsrc.x`      — code-point to string conversion, char formatting
                        quote quirk, escape rendering, build-id equality and
                        float-literal underscore stripping

  Conventions
  * Code-unit payloads are `List Nat` (`Str := List Nat`, `Bytes := List Nat`);
    `S "..."` maps a Lean literal to code units.
  * Source `integer` values are Lean `Int`; nonnegative lengths, masks,
    counters and byte values are `Nat`.  Mutable records/loops are modelled
    functionally.
  * This file is standalone (imports only core `Init`) and does not modify or
    import earlier formal files.
  * No `sorry`, `admit`, custom `axiom` or `native_decide`.  Concrete finite
    examples use kernel `decide`; symbolic branches use `by_cases` with
    `ite_eq_left`/`ite_eq_right` and `omega`.  `List.set` and `split_ifs` are
    not used.
-/
import Init

set_option maxRecDepth 200000

namespace XDesign.Stdlib.CompatZigMoreK

abbrev Str := List Nat
abbrev Bytes := List Nat

def S (s : String) : Str := s.toList.map Char.toNat

/-- Result model carrying only the error message code units (ErrorKind is
    abstracted; see ledger conventions). -/
inductive ZRes (α : Type) : Type where
  | ok (value : α)
  | err (message : Str)
  deriving DecidableEq

/-! ## zigmathapi.x — integer division, powers, checked arithmetic and bit helpers -/

def i64Max : Int := 9223372036854775807
def i64Min : Int := -9223372036854775807 - 1

def mathDivTrunc (a b : Int) : Int := a.tdiv b

def mathDivFloor (a b : Int) : Int :=
  let q := a.tdiv b
  let r := a.tmod b
  if r ≠ 0 ∧ ((r < 0) ≠ (b < 0)) then q - 1 else q

def mathDivCeil (a b : Int) : Int :=
  let q := a.tdiv b
  let r := a.tmod b
  if r ≠ 0 ∧ ((r < 0) = (b < 0)) then q + 1 else q

def mathDivExact (a b : Int) : ZRes Int :=
  if b = 0 then ZRes.err (S "division by zero")
  else if a.tmod b ≠ 0 then ZRes.err (S "inexact division")
  else ZRes.ok (a.tdiv b)

theorem mathDivTrunc_laws (a b : Int) :
    mathDivTrunc a b = a.tdiv b ∧
    b * mathDivTrunc a b + a.tmod b = a := by
  refine ⟨rfl, ?_⟩
  unfold mathDivTrunc
  exact Int.mul_tdiv_add_tmod a b

theorem mathDivFloorCeil_divisible (a b : Int) (hb : a.tmod b = 0) :
    mathDivFloor a b = a.tdiv b ∧ mathDivCeil a b = a.tdiv b := by
  unfold mathDivFloor mathDivCeil
  constructor
  · rw [hb]
    have hc : ¬ ((0 : Int) ≠ 0 ∧ (((0 : Int) < 0) ≠ (b < 0))) := by
      intro h; exact h.1 (by decide)
    rw [ite_eq_right hc]
  · rw [hb]
    have hc : ¬ ((0 : Int) ≠ 0 ∧ (((0 : Int) < 0) = (b < 0))) := by
      intro h; exact h.1 (by decide)
    rw [ite_eq_right hc]

theorem mathDivFloor_nonneg_pos (a b : Int) (ha : 0 ≤ a) (hb : 0 < b) :
    b * mathDivFloor a b ≤ a ∧ a < b * (mathDivFloor a b + 1) := by
  unfold mathDivFloor
  cases a with
  | ofNat m =>
    cases b with
    | ofNat n =>
      simp only [Int.tdiv, Int.tmod, Int.ofNat_eq_natCast] at hb ⊢
      have hn : (0 : Int) < (n : Int) := hb
      have hdm : (n : Int) * ((m / n : Nat) : Int) + ((m % n : Nat) : Int) = (m : Int) := by
        exact_mod_cast Nat.div_add_mod m n
      have hmod : ((m % n : Nat) : Int) < (n : Int) := by
        exact_mod_cast Nat.mod_lt m (by exact_mod_cast hn : 0 < n)
      have hcond : ¬ ((((m % n : Nat) : Int) ≠ (0 : Int)) ∧
          ((((m % n : Nat) : Int) < (0 : Int)) ≠ (((n : Nat) : Int) < (0 : Int)))) := by
        intro hc
        have h1 : ¬ (((m % n : Nat) : Int) < (0 : Int)) := by omega
        have h2 : ¬ (((n : Nat) : Int) < (0 : Int)) := by omega
        exact hc.2 (propext ⟨fun hp => absurd hp h1, fun hq => absurd hq h2⟩)
      rw [ite_eq_right hcond]
      constructor
      · rw [← hdm]; omega
      · rw [Int.mul_add, Int.mul_one]; omega
    | negSucc n => simp only [Int.negSucc_eq] at hb; omega
  | negSucc m => simp only [Int.negSucc_eq] at ha; omega

theorem mathDivCeil_nonneg_pos (a b : Int) (ha : 0 ≤ a) (hb : 0 < b) :
    b * (mathDivCeil a b - 1) < a ∧ a ≤ b * mathDivCeil a b := by
  unfold mathDivCeil
  cases a with
  | ofNat m =>
    cases b with
    | ofNat n =>
      simp only [Int.tdiv, Int.tmod, Int.ofNat_eq_natCast] at hb ⊢
      have hn : (0 : Int) < (n : Int) := hb
      have hdm : (n : Int) * ((m / n : Nat) : Int) + ((m % n : Nat) : Int) = (m : Int) := by
        exact_mod_cast Nat.div_add_mod m n
      have hmod : ((m % n : Nat) : Int) < (n : Int) := by
        exact_mod_cast Nat.mod_lt m (by exact_mod_cast hn : 0 < n)
      have hneg1 : ¬ (((m % n : Nat) : Int) < (0 : Int)) := by omega
      have hneg2 : ¬ (((n : Nat) : Int) < (0 : Int)) := by omega
      by_cases hr : m % n = 0
      · have hr0 : ((m % n : Nat) : Int) = (0 : Int) := by exact_mod_cast hr
        have hcond : ¬ ((((m % n : Nat) : Int) ≠ (0 : Int)) ∧
            ((((m % n : Nat) : Int) < (0 : Int)) = (((n : Nat) : Int) < (0 : Int)))) := by
          simp [hr0]
        rw [ite_eq_right hcond]
        constructor
        · rw [Int.mul_sub, Int.mul_one, ← hdm]; omega
        · rw [← hdm]; omega
      · have hp : 0 < ((m % n : Nat)) := Nat.pos_of_ne_zero hr
        have hpos : (0 : Int) < ((m % n : Nat) : Int) := by exact_mod_cast hp
        have hcond : ((((m % n : Nat) : Int) ≠ (0 : Int)) ∧
            ((((m % n : Nat) : Int) < (0 : Int)) = (((n : Nat) : Int) < (0 : Int)))) := by
          refine ⟨?_, ?_⟩
          · intro hz; exact hr (by exact_mod_cast hz)
          · exact propext ⟨fun hp => absurd hp hneg1, fun hq => absurd hq hneg2⟩
        rw [ite_eq_left hcond]
        have hcalc : (n : Int) * (((m / n : Nat) : Int) + 1 - 1) =
            (n : Int) * ((m / n : Nat) : Int) := by
          rw [show (((m / n : Nat) : Int) + 1 - 1) = ((m / n : Nat) : Int) by omega]
        constructor
        · rw [hcalc, ← hdm]; omega
        · rw [Int.mul_add, Int.mul_one]; omega
    | negSucc n => simp only [Int.negSucc_eq] at hb; omega
  | negSucc m => simp only [Int.negSucc_eq] at ha; omega

theorem mathDiv_examples :
    mathDivFloor (-7) 3 = -3 ∧ mathDivCeil (-7) 3 = -2 ∧
    mathDivFloor 7 (-3) = -3 ∧ mathDivCeil 7 (-3) = -2 ∧
    mathDivFloor (-7) (-3) = 2 ∧ mathDivCeil (-7) (-3) = 3 := by decide

theorem mathDivExact_laws (a b : Int) :
    (b = 0 → mathDivExact a b = ZRes.err (S "division by zero")) ∧
    (b ≠ 0 → a.tmod b ≠ 0 → mathDivExact a b = ZRes.err (S "inexact division")) ∧
    (b ≠ 0 → a.tmod b = 0 → mathDivExact a b = ZRes.ok (a.tdiv b)) := by
  unfold mathDivExact
  refine ⟨?_, ?_, ?_⟩
  · intro hb; rw [ite_eq_left hb]
  · intro hb hr
    rw [ite_eq_right hb]
    rw [ite_eq_left hr]
  · intro hb hr
    rw [ite_eq_right hb]
    have hn : ¬ (a.tmod b ≠ 0) := by intro h; exact h hr
    rw [ite_eq_right hn]

def ceilPow2Aux (value : Nat) : Nat → Nat → Nat
  | 0, p => p
  | fuel + 1, p => if p < value then ceilPow2Aux value fuel (p * 2) else p

def mathCeilPow2 (value : Nat) : Nat :=
  if value ≤ 1 then 1 else ceilPow2Aux value value 1

theorem mathCeilPow2_laws (value : Nat) (hv : 1 ≤ value) :
    (∃ k, mathCeilPow2 value = 2 ^ k) ∧
    value ≤ mathCeilPow2 value ∧
    mathCeilPow2 value / 2 < value := by
  have aux_of_ge : ∀ (p fuel : Nat), value ≤ p → ceilPow2Aux value fuel p = p := by
    intro p fuel h
    induction fuel generalizing p with
    | zero => rfl
    | succ fuel ih =>
        unfold ceilPow2Aux
        have hnot : ¬ (p < value) := by omega
        rw [ite_eq_right hnot]
  have aux_ge : ∀ (p fuel : Nat), 1 ≤ p → value + 1 ≤ p + fuel →
      value ≤ ceilPow2Aux value fuel p := by
    intro p fuel hp h
    induction fuel generalizing p with
    | zero =>
        unfold ceilPow2Aux
        omega
    | succ fuel ih =>
        unfold ceilPow2Aux
        by_cases hlt : p < value
        · rw [ite_eq_left hlt]
          apply ih (p := p * 2)
          · omega
          · omega
        · rw [ite_eq_right hlt]
          omega
  have aux_pow2 : ∀ (p fuel : Nat), (∃ k, p = 2 ^ k) →
      ∃ k, ceilPow2Aux value fuel p = 2 ^ k := by
    intro p fuel hp
    induction fuel generalizing p with
    | zero => exact hp
    | succ fuel ih =>
        unfold ceilPow2Aux
        by_cases hlt : p < value
        · rw [ite_eq_left hlt]
          apply ih
          obtain ⟨k, hk⟩ := hp
          refine ⟨k + 1, ?_⟩
          rw [hk, Nat.pow_succ]
        · rw [ite_eq_right hlt]
          exact hp
  have aux_half : ∀ (p fuel : Nat), p < value → ceilPow2Aux value fuel p / 2 < value := by
    intro p fuel hp
    induction fuel generalizing p with
    | zero =>
        unfold ceilPow2Aux
        omega
    | succ fuel ih =>
        unfold ceilPow2Aux
        have hlt : p < value := hp
        rw [ite_eq_left hlt]
        by_cases h2 : p * 2 < value
        · exact ih (p := p * 2) h2
        · have hge : value ≤ p * 2 := by omega
          rw [aux_of_ge (p * 2) fuel hge]
          have hdiv : (p * 2) / 2 = p := by omega
          rw [hdiv]
          omega
  unfold mathCeilPow2
  by_cases h : value ≤ 1
  · have hv1 : value = 1 := by omega
    rw [ite_eq_left h, hv1]
    refine ⟨⟨0, rfl⟩, by decide, by decide⟩
  · rw [ite_eq_right h]
    have hlt : 1 < value := by omega
    refine ⟨aux_pow2 1 value ⟨0, rfl⟩, ?_, ?_⟩
    · apply aux_ge 1 value (by omega)
      omega
    · exact aux_half 1 value hlt

def floorPow2Aux (value : Nat) : Nat → Nat → Nat
  | 0, p => p
  | fuel + 1, p => if p * 2 ≤ value then floorPow2Aux value fuel (p * 2) else p

def mathFloorPow2 (value : Nat) : Nat :=
  if value ≤ 1 then 1 else floorPow2Aux value value 1

theorem mathFloorPow2_laws (value : Nat) (hv : 1 ≤ value) :
    (∃ k, mathFloorPow2 value = 2 ^ k) ∧
    mathFloorPow2 value ≤ value ∧
    value < 2 * mathFloorPow2 value := by
  have aux_le : ∀ (p fuel : Nat), p ≤ value → floorPow2Aux value fuel p ≤ value := by
    intro p fuel hp
    induction fuel generalizing p with
    | zero => exact hp
    | succ fuel ih =>
        unfold floorPow2Aux
        by_cases h : p * 2 ≤ value
        · rw [ite_eq_left h]
          exact ih (p := p * 2) h
        · rw [ite_eq_right h]
          exact hp
  have aux_gt_half : ∀ (p fuel : Nat), 1 ≤ p → p ≤ value → value ≤ p + fuel →
      value < 2 * floorPow2Aux value fuel p := by
    intro p fuel hp1 hp hfuel
    induction fuel generalizing p with
    | zero =>
        unfold floorPow2Aux
        omega
    | succ fuel ih =>
        unfold floorPow2Aux
        by_cases h : p * 2 ≤ value
        · rw [ite_eq_left h]
          apply ih (p := p * 2)
          · omega
          · omega
          · omega
        · rw [ite_eq_right h]
          omega
  have aux_pow2 : ∀ (p fuel : Nat), (∃ k, p = 2 ^ k) →
      ∃ k, floorPow2Aux value fuel p = 2 ^ k := by
    intro p fuel hp
    induction fuel generalizing p with
    | zero => exact hp
    | succ fuel ih =>
        unfold floorPow2Aux
        by_cases h : p * 2 ≤ value
        · rw [ite_eq_left h]
          apply ih
          obtain ⟨k, hk⟩ := hp
          refine ⟨k + 1, ?_⟩
          rw [hk, Nat.pow_succ]
        · rw [ite_eq_right h]
          exact hp
  unfold mathFloorPow2
  by_cases h : value ≤ 1
  · have hv1 : value = 1 := by omega
    rw [ite_eq_left h, hv1]
    refine ⟨⟨0, rfl⟩, by decide, by decide⟩
  · rw [ite_eq_right h]
    have hlt : 1 < value := by omega
    refine ⟨aux_pow2 1 value ⟨0, rfl⟩, ?_, ?_⟩
    · exact aux_le 1 value (by omega)
    · apply aux_gt_half 1 value (by omega) (by omega)
      omega

def mathAdd (a b : Int) : ZRes Int :=
  if (b > 0 ∧ a > i64Max - b) ∨ (b < 0 ∧ a < i64Min - b) then
    ZRes.err (S "integer overflow")
  else ZRes.ok (a + b)

def mathSub (a b : Int) : ZRes Int :=
  if (b < 0 ∧ a > i64Max + b) ∨ (b > 0 ∧ a < i64Min + b) then
    ZRes.err (S "integer overflow")
  else ZRes.ok (a - b)

def mathMul (a b : Int) : ZRes Int :=
  if a = 0 ∨ b = 0 then ZRes.ok 0
  else if a > 0 ∧ b > 0 ∧ a > i64Max.tdiv b then ZRes.err (S "integer overflow")
  else if a < 0 ∧ b < 0 ∧ a < i64Max.tdiv b then ZRes.err (S "integer overflow")
  else if a < 0 ∧ b > 0 ∧ a < i64Min.tdiv b then ZRes.err (S "integer overflow")
  else if a > 0 ∧ b < 0 ∧ b < i64Min.tdiv a then ZRes.err (S "integer overflow")
  else ZRes.ok (a * b)

def mathNegate (a : Int) : ZRes Int :=
  if a = i64Min then ZRes.err (S "integer overflow") else ZRes.ok (-a)

theorem mathAdd_laws (a b : Int) (hmin : i64Min ≤ b) (hmax : b ≤ i64Max) :
    mathAdd a 0 = ZRes.ok a ∧
    mathAdd 0 b = ZRes.ok b ∧
    (mathAdd a b = ZRes.err (S "integer overflow") ↔
      (b > 0 ∧ i64Max - b < a) ∨ (b < 0 ∧ a < i64Min - b)) ∧
    (¬ ((b > 0 ∧ i64Max - b < a) ∨ (b < 0 ∧ a < i64Min - b)) →
      mathAdd a b = ZRes.ok (a + b)) := by
  unfold mathAdd i64Max i64Min at *
  refine ⟨?_, ?_, ?_, ?_⟩
  · have hc : ¬ (((0 : Int) > 0 ∧ 9223372036854775807 - 0 < a) ∨
        ((0 : Int) < 0 ∧ a < (-9223372036854775807 - 1) - 0)) := by omega
    rw [ite_eq_right hc]
    rw [Int.add_zero]
  · have hc : ¬ ((b > 0 ∧ 9223372036854775807 - b < 0) ∨
        (b < 0 ∧ 0 < (-9223372036854775807 - 1) - b)) := by omega
    rw [ite_eq_right hc]
    rw [Int.zero_add]
  · by_cases hc : (b > 0 ∧ 9223372036854775807 - b < a) ∨
        (b < 0 ∧ a < (-9223372036854775807 - 1) - b)
    · rw [ite_eq_left hc]
      exact ⟨fun _ => hc, fun _ => rfl⟩
    · rw [ite_eq_right hc]
      constructor
      · intro h; cases h
      · intro h; exact absurd h hc
  · intro hc
    rw [ite_eq_right hc]

theorem mathAdd_examples :
    mathAdd i64Max 1 = ZRes.err (S "integer overflow") ∧
    mathAdd i64Min (-1) = ZRes.err (S "integer overflow") ∧
    mathAdd 1 2 = ZRes.ok 3 ∧
    mathAdd i64Max 0 = ZRes.ok i64Max := by decide

theorem mathSub_laws (a b : Int) :
    mathSub a 0 = ZRes.ok a ∧
    mathSub a a = ZRes.ok 0 ∧
    (mathSub a b = ZRes.err (S "integer overflow") ↔
      (b < 0 ∧ a > i64Max + b) ∨ (b > 0 ∧ a < i64Min + b)) ∧
    (¬ ((b < 0 ∧ a > i64Max + b) ∨ (b > 0 ∧ a < i64Min + b)) →
      mathSub a b = ZRes.ok (a - b)) := by
  unfold mathSub i64Max i64Min at *
  refine ⟨?_, ?_, ?_, ?_⟩
  · have hc : ¬ (((0 : Int) < 0 ∧ a > 9223372036854775807 + 0) ∨
        ((0 : Int) > 0 ∧ a < (-9223372036854775807 - 1) + 0)) := by omega
    rw [ite_eq_right hc]
    rw [Int.sub_zero]
  · have hc : ¬ ((a < 0 ∧ a > 9223372036854775807 + a) ∨
        (a > 0 ∧ a < (-9223372036854775807 - 1) + a)) := by omega
    rw [ite_eq_right hc]
    rw [Int.sub_self]
  · by_cases hc : (b < 0 ∧ a > 9223372036854775807 + b) ∨
        (b > 0 ∧ a < (-9223372036854775807 - 1) + b)
    · rw [ite_eq_left hc]
      exact ⟨fun _ => hc, fun _ => rfl⟩
    · rw [ite_eq_right hc]
      constructor
      · intro h; cases h
      · intro h; exact absurd h hc
  · intro hc; rw [ite_eq_right hc]

theorem mathSub_examples :
    mathSub i64Max (-1) = ZRes.err (S "integer overflow") ∧
    mathSub i64Min 1 = ZRes.err (S "integer overflow") ∧
    mathSub 5 3 = ZRes.ok 2 ∧
    mathSub i64Max 0 = ZRes.ok i64Max := by decide

theorem mathMul_zero_one (a : Int) (hmin : i64Min ≤ a) (hmax : a ≤ i64Max) :
    mathMul a 0 = ZRes.ok 0 ∧ mathMul 0 a = ZRes.ok 0 ∧
    mathMul a 1 = ZRes.ok a := by
  unfold mathMul i64Min i64Max at *
  refine ⟨?_, ?_, ?_⟩
  · have hc : a = 0 ∨ (0 : Int) = 0 := Or.inr rfl
    rw [ite_eq_left hc]
  · have hc : (0 : Int) = 0 ∨ a = 0 := Or.inl rfl
    rw [ite_eq_left hc]
  · by_cases ha : a = 0
    · subst ha; rw [ite_eq_left (Or.inl rfl)]
    · have hc0 : ¬ (a = 0 ∨ (1 : Int) = 0) := by omega
      rw [ite_eq_right hc0]
      have h1 : ¬ (a > 0 ∧ (1 : Int) > 0 ∧ a > Int.tdiv 9223372036854775807 1) := by
        rw [Int.tdiv_one]; omega
      rw [ite_eq_right h1]
      have h2 : ¬ (a < 0 ∧ (1 : Int) < 0 ∧ a < Int.tdiv 9223372036854775807 1) := by omega
      rw [ite_eq_right h2]
      have h3 : ¬ (a < 0 ∧ (1 : Int) > 0 ∧ a < Int.tdiv (-9223372036854775807 - 1) 1) := by
        rw [Int.tdiv_one]; omega
      rw [ite_eq_right h3]
      have h4 : ¬ (a > 0 ∧ (1 : Int) < 0 ∧
          (1 : Int) < Int.tdiv (-9223372036854775807 - 1) a) := by omega
      rw [ite_eq_right h4]
      rw [Int.mul_one]

theorem mathMul_examples :
    mathMul 2 3 = ZRes.ok 6 ∧
    mathMul (-2) 3 = ZRes.ok (-6) ∧
    mathMul i64Max 2 = ZRes.err (S "integer overflow") ∧
    mathMul i64Min (-1) = ZRes.err (S "integer overflow") := by decide

theorem mathNegate_laws (a : Int) :
    (a = i64Min → mathNegate a = ZRes.err (S "integer overflow")) ∧
    (a ≠ i64Min → mathNegate a = ZRes.ok (-a)) ∧
    mathNegate 0 = ZRes.ok 0 ∧
    (i64Min ≤ a → a ≤ i64Max → a ≠ i64Min →
      mathNegate a = ZRes.ok (-a) ∧
      (-a ≠ i64Min → mathNegate (-a) = ZRes.ok a)) := by
  unfold mathNegate i64Min i64Max at *
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h; rw [ite_eq_left h]
  · intro h; rw [ite_eq_right h]
  · have hc : (0 : Int) ≠ -9223372036854775807 - 1 := by omega
    rw [ite_eq_right hc]
    rw [Int.neg_zero]
  · intro hmin hmax hne
    have hz1 : a ≠ -9223372036854775807 - 1 := hne
    rw [ite_eq_right hz1]
    constructor
    · rfl
    · intro hneg
      have hz2 : -a ≠ -9223372036854775807 - 1 := hneg
      rw [ite_eq_right hz2]
      rw [Int.neg_neg]

def mathSignExtend (value : Nat) (bits : Nat) : Int :=
  if bits = 0 ∨ 64 ≤ bits then (value : Int)
  else
    let mod := 2 ^ bits
    let narrowed := value % mod
    if 2 ^ (bits - 1) ≤ narrowed then (narrowed : Int) - (mod : Int) else (narrowed : Int)

theorem mathSignExtend_bounds (value bits : Nat) (h0 : 0 < bits) (h64 : bits < 64)
    (hv : value < 2 ^ bits) :
    -((2 ^ (bits - 1) : Nat) : Int) ≤ mathSignExtend value bits ∧
    mathSignExtend value bits < ((2 ^ (bits - 1) : Nat) : Int) := by
  unfold mathSignExtend
  have hcond : ¬ (bits = 0 ∨ 64 ≤ bits) := by omega
  dsimp only
  rw [ite_eq_right hcond]
  have hmod : value % 2 ^ bits = value := Nat.mod_eq_of_lt hv
  rw [hmod]
  have hpow : 2 ^ bits = 2 ^ (bits - 1) * 2 := by
    rw [← Nat.pow_succ]
    congr 1
    omega
  have hpos : 0 < 2 ^ (bits - 1) := Nat.two_pow_pos (bits - 1)
  have hpowI : ((2 ^ bits : Nat) : Int) = ((2 ^ (bits - 1) : Nat) : Int) * 2 := by
    exact_mod_cast hpow
  have hvI : ((value : Nat) : Int) < ((2 ^ bits : Nat) : Int) := by exact_mod_cast hv
  have hposI : (0 : Int) < ((2 ^ (bits - 1) : Nat) : Int) := by exact_mod_cast hpos
  by_cases hs : 2 ^ (bits - 1) ≤ value
  · rw [ite_eq_left hs]
    have hsI : ((2 ^ (bits - 1) : Nat) : Int) ≤ (value : Int) := by exact_mod_cast hs
    constructor <;> omega
  · rw [ite_eq_right hs]
    have hsI : (value : Int) < ((2 ^ (bits - 1) : Nat) : Int) := by
      exact_mod_cast (by omega : value < 2 ^ (bits - 1))
    constructor <;> omega

theorem mathSignExtend_examples :
    mathSignExtend 255 8 = -1 ∧ mathSignExtend 127 8 = 127 ∧
    mathSignExtend 128 8 = -128 ∧ mathSignExtend 0 8 = 0 ∧
    mathSignExtend 5 0 = 5 ∧ mathSignExtend 5 64 = 5 := by decide

def zipMin (f : Nat → Nat → Nat) : List Nat → List Nat → List Nat
  | [], _ => []
  | _, [] => []
  | x :: xs, y :: ys => f x y :: zipMin f xs ys

def zipMax (f : Nat → Nat → Nat) : List Nat → List Nat → List Nat
  | [], [] => []
  | [], y :: ys => f 0 y :: zipMax f [] ys
  | x :: xs, [] => f x 0 :: zipMax f xs []
  | x :: xs, y :: ys => f x y :: zipMax f xs ys

structure BigSig where
  neg : Bool
  mag : List Nat
  deriving DecidableEq

def bigAnd (a b : BigSig) : BigSig :=
  ⟨a.neg && b.neg, zipMin (fun x y => x &&& y) a.mag b.mag⟩
def bigOr (a b : BigSig) : BigSig :=
  ⟨a.neg || b.neg, zipMax (fun x y => x ||| y) a.mag b.mag⟩
def bigXor (a b : BigSig) : BigSig :=
  ⟨a.neg != b.neg, zipMax (fun x y => x ^^^ y) a.mag b.mag⟩

theorem mathBigBitOps_laws (a b : BigSig) :
    (bigAnd a b).mag.length = min a.mag.length b.mag.length ∧
    (bigOr a b).mag.length = max a.mag.length b.mag.length ∧
    (bigXor a b).mag.length = max a.mag.length b.mag.length ∧
    (bigAnd a b).neg = (a.neg && b.neg) ∧
    (bigOr a b).neg = (a.neg || b.neg) ∧
    (bigXor a b).neg = (a.neg != b.neg) := by
  have min_len : ∀ (xs ys : List Nat),
      (zipMin (fun x y => x &&& y) xs ys).length = min xs.length ys.length := by
    intro xs
    induction xs with
    | nil => intro ys; simp [zipMin]
    | cons x xs ih =>
        intro ys
        cases ys with
        | nil => simp [zipMin]
        | cons y ys => simp [zipMin, ih]
  have max_len : ∀ (f : Nat → Nat → Nat) (xs ys : List Nat),
      (zipMax f xs ys).length = max xs.length ys.length := by
    intro f xs
    induction xs with
    | nil =>
        intro ys
        induction ys with
        | nil => simp [zipMax]
        | cons y ys ih => simp [zipMax, ih]
    | cons x xs ih =>
        intro ys
        cases ys with
        | nil => simp [zipMax, ih]
        | cons y ys => simp [zipMax, ih]
  refine ⟨?_, ?_, ?_, rfl, rfl, rfl⟩
  · exact min_len a.mag b.mag
  · exact max_len _ a.mag b.mag
  · exact max_len _ a.mag b.mag

theorem mathBigBitOps_examples :
    bigAnd ⟨false, [255, 240]⟩ ⟨true, [15]⟩ = ⟨false, [15]⟩ ∧
    bigOr ⟨true, [255, 240]⟩ ⟨false, [15]⟩ = ⟨true, [255, 240]⟩ ∧
    bigXor ⟨false, [170, 15]⟩ ⟨true, [85]⟩ = ⟨true, [255, 15]⟩ := by
  simp [bigAnd, bigOr, bigXor, zipMin, zipMax]

def mathBigClz (zero : Bool) (bitLen : Nat) : Nat :=
  if zero = true then 64
  else if bitLen % 64 = 0 then 0
  else 64 - bitLen % 64

theorem mathBigClz_laws (zero : Bool) (bitLen : Nat) :
    (zero = true → mathBigClz zero bitLen = 64) ∧
    (zero = false → bitLen % 64 = 0 → mathBigClz zero bitLen = 0) ∧
    (zero = false → bitLen % 64 ≠ 0 →
      mathBigClz zero bitLen = 64 - bitLen % 64 ∧
      1 ≤ mathBigClz zero bitLen ∧ mathBigClz zero bitLen ≤ 63) ∧
    mathBigClz zero bitLen ≤ 64 := by
  unfold mathBigClz
  by_cases hz : zero = true
  · rw [ite_eq_left hz]
    refine ⟨fun _ => rfl, ?_, ?_, by decide⟩
    · intro h; rw [hz] at h; exact False.elim (Bool.true_eq_false.mp h)
    · intro h; rw [hz] at h; exact False.elim (Bool.true_eq_false.mp h)
  · rw [ite_eq_right hz]
    by_cases hm : bitLen % 64 = 0
    · rw [ite_eq_left hm]
      refine ⟨fun h => absurd h hz, fun _ _ => rfl, fun _ hn => False.elim (hn hm), by decide⟩
    · rw [ite_eq_right hm]
      have hlt := Nat.mod_lt bitLen (by decide : 0 < 64)
      refine ⟨fun h => absurd h hz, fun _ h0 => absurd h0 hm, fun _ _ => ⟨rfl, by omega, by omega⟩,
        by omega⟩

def mathTwos (zero neg signed : Bool) (bitLen : Nat) : Nat :=
  if zero then (if signed then 1 else 0)
  else if signed then bitLen + 1
  else if neg then bitLen + 2
  else bitLen

theorem mathTwos_laws (bitLen : Nat) :
    mathTwos true false false bitLen = 0 ∧
    mathTwos true false true bitLen = 1 ∧
    mathTwos false false true bitLen = bitLen + 1 ∧
    mathTwos false true false bitLen = bitLen + 2 ∧
    mathTwos false false false bitLen = bitLen := by
  unfold mathTwos
  simp

def mathBigNotWrap (v bits : Nat) : Nat :=
  if bits = 0 then 0 else 2 ^ bits - 1 - (v % 2 ^ bits)

theorem mathBigNotWrap_laws (v bits : Nat) :
    (bits = 0 → mathBigNotWrap v bits = 0) ∧
    (0 < bits → mathBigNotWrap v bits < 2 ^ bits) ∧
    (0 < bits → v < 2 ^ bits → mathBigNotWrap v bits = 2 ^ bits - 1 - v) ∧
    (0 < bits → v < 2 ^ bits → mathBigNotWrap (mathBigNotWrap v bits) bits = v) := by
  unfold mathBigNotWrap
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h; rw [ite_eq_left h]
  · intro hpos; rw [ite_eq_right (by omega : ¬ bits = 0)]
    have hmod := Nat.mod_lt v (Nat.two_pow_pos bits)
    have hpow := Nat.two_pow_pos bits
    omega
  · intro hpos hv; rw [ite_eq_right (by omega : ¬ bits = 0), Nat.mod_eq_of_lt hv]
  · intro hpos hv; rw [ite_eq_right (by omega : ¬ bits = 0), Nat.mod_eq_of_lt hv]
    have hpow := Nat.two_pow_pos bits
    have hlt : 2 ^ bits - 1 - v < 2 ^ bits := by omega
    rw [ite_eq_right (by omega : ¬ bits = 0), Nat.mod_eq_of_lt hlt]
    omega

def mathBigByteSwap (count : Nat) (xs : List Nat) : List Nat :=
  xs.reverse ++ List.replicate (max count xs.length - xs.length) 0

theorem mathBigByteSwap_laws (count : Nat) (xs : List Nat) :
    (mathBigByteSwap count xs).length = max count xs.length ∧
    (count ≤ xs.length → mathBigByteSwap count xs = xs.reverse) ∧
    (mathBigByteSwap xs.length (mathBigByteSwap xs.length xs) = xs) ∧
    mathBigByteSwap 2 [1, 2] = [2, 1] ∧
    mathBigByteSwap 4 [1, 2] = [2, 1, 0, 0] := by
  unfold mathBigByteSwap
  refine ⟨?_, ?_, ?_, by decide, by decide⟩
  · rw [List.length_append, List.length_reverse, List.length_replicate]; omega
  · intro h
    have hsub : max count xs.length - xs.length = 0 := by omega
    rw [hsub, List.replicate_zero, List.append_nil]
  · have hinner : xs.reverse ++ List.replicate (max xs.length xs.length - xs.length) 0 =
        xs.reverse := by
      rw [Nat.max_self, Nat.sub_self, List.replicate_zero, List.append_nil]
    rw [hinner, List.length_reverse, Nat.max_self, Nat.sub_self, List.replicate_zero,
      List.append_nil, List.reverse_reverse]

def mathComplexMulbyi (r i : Int) : Int × Int := (-i, r)

theorem mathComplexMulbyi_laws (r i : Int) :
    mathComplexMulbyi r i = (-i, r) ∧
    mathComplexMulbyi (-i) r = (-r, -i) ∧
    mathComplexMulbyi (-r) (-i) = (i, -r) ∧
    mathComplexMulbyi i (-r) = (r, i) := by
  simp [mathComplexMulbyi]

/-! ## zigzig3.x — protocol framing, bundle reading, color, names, paths, SDK -/

def z3U32 (v : Nat) : Bytes :=
  [v % 256, (v / 256) % 256, (v / 65536) % 256, (v / 16777216) % 256]

def z3U64 (v : Nat) : Bytes := z3U32 v ++ z3U32 (v / 4294967296)

def z3WriteU32 (out : Bytes) (v : Nat) : Bytes := out ++ z3U32 v
def z3WriteU64 (out : Bytes) (v : Nat) : Bytes := out ++ z3U64 v

theorem zig3WriteU32_laws (out : Bytes) (v : Nat) :
    z3WriteU32 out v = out ++ z3U32 v ∧
    z3WriteU32 out v =
      out ++ [v % 256, (v / 256) % 256, (v / 65536) % 256, (v / 16777216) % 256] ∧
    (z3WriteU32 out v).length = out.length + 4 ∧
    z3WriteU32 out v = out ++ z3WriteU32 [] v ∧
    z3WriteU32 [] 305419896 = [120, 86, 52, 18] := by
  refine ⟨rfl, rfl, ?_, ?_, by decide⟩
  · simp [z3WriteU32, z3U32]
  · simp [z3WriteU32]

theorem zig3WriteU64_laws (out : Bytes) (v : Nat) :
    z3WriteU64 out v = out ++ z3U32 v ++ z3U32 (v / 4294967296) ∧
    (z3WriteU64 out v).length = out.length + 8 ∧
    (z3U64 v).length = 8 ∧
    z3WriteU64 [] 4294967296 = [0, 0, 0, 0, 1, 0, 0, 0] ∧
    z3WriteU64 [] 1 = [1, 0, 0, 0, 0, 0, 0, 0] := by
  refine ⟨?_, ?_, ?_, by decide, by decide⟩
  · simp only [z3WriteU64, z3U64, List.append_assoc]
  · simp [z3WriteU64, z3U64, z3U32]
  · simp [z3U64, z3U32]

def z3ServerHeader (tag len : Nat) : Bytes := z3U32 tag ++ z3U32 len
def z3Bodyless (tag : Nat) : Bytes := z3ServerHeader tag 0
def z3ServerU32 (tag value : Nat) : Bytes := z3U32 tag ++ z3U32 4 ++ z3U32 value
def z3ServerU64 (tag value : Nat) : Bytes := z3U32 tag ++ z3U32 8 ++ z3U64 value
def z3ServerString (tag : Nat) (text : Str) : Bytes :=
  z3U32 tag ++ z3U32 text.length ++ text
def z3ServerConfig (version : Nat) : Bytes := z3ServerU32 1 version
def z3CoverageId (id : Nat) : Bytes := z3ServerU64 2 id
def z3EmitDigest (digest : Str) : Bytes := z3ServerString 3 digest
def z3TestMeta (metaText : Str) : Bytes := z3ServerString 5 metaText
def z3TestResults (results : Str) : Bytes := z3ServerString 6 results
def z3BroadcastFuzz (input : Bytes) : Bytes :=
  z3U32 4 ++ z3U32 input.length ++ input

theorem zig3ServerFraming_laws (tag len value version id : Nat)
    (text digest metaText results : Str) :
    z3ServerHeader tag len = z3U32 tag ++ z3U32 len ∧
    (z3ServerHeader tag len).length = 8 ∧
    z3Bodyless tag = z3ServerHeader tag 0 ∧
    (z3Bodyless tag).length = 8 ∧
    z3ServerU32 tag value = z3U32 tag ++ z3U32 4 ++ z3U32 value ∧
    (z3ServerU32 tag value).length = 12 ∧
    z3ServerU64 tag value = z3U32 tag ++ z3U32 8 ++ z3U64 value ∧
    (z3ServerU64 tag value).length = 16 ∧
    z3ServerString tag text = z3U32 tag ++ z3U32 text.length ++ text ∧
    (z3ServerString tag text).length = 8 + text.length ∧
    z3ServerString tag [] = z3U32 tag ++ z3U32 0 ∧
    z3ServerConfig version = z3ServerU32 1 version ∧
    (z3ServerConfig version).length = 12 ∧
    z3CoverageId id = z3ServerU64 2 id ∧
    (z3CoverageId id).length = 16 ∧
    z3EmitDigest digest = z3ServerString 3 digest ∧
    (z3EmitDigest digest).length = 8 + digest.length ∧
    z3TestMeta metaText = z3ServerString 5 metaText ∧
    (z3TestMeta metaText).length = 8 + metaText.length ∧
    z3TestResults results = z3ServerString 6 results ∧
    (z3TestResults results).length = 8 + results.length := by
  have u32len : ∀ v : Nat, (z3U32 v).length = 4 := by intro v; rfl
  have u64len : ∀ v : Nat, (z3U64 v).length = 8 := by
    intro v; simp [z3U64, u32len]
  refine ⟨rfl, ?_, rfl, ?_, rfl, ?_, rfl, ?_, rfl, ?_, ?_, rfl, ?_, rfl, ?_, rfl, ?_, rfl, ?_,
    rfl, ?_⟩ <;> simp [z3ServerHeader, z3Bodyless, z3ServerU32, z3ServerU64, z3ServerString,
      z3ServerConfig, z3CoverageId, z3EmitDigest, z3TestMeta, z3TestResults, u32len, u64len]
  all_goals omega

def z3BuildSteps : List Str → Bytes
  | [] => []
  | s :: ss => s ++ [10] ++ z3BuildSteps ss

def z3ClientHeader := z3ServerHeader
def z3ClientBodyless := z3Bodyless
def z3ClientRunFuzz (name : Str) : Bytes := z3ServerString 7 name
def z3ClientRunTest (name : Str) : Bytes := z3ServerString 8 name

theorem zig3BroadcastAndClient_laws (tag len : Nat) (input : Bytes)
    (name : Str) (steps a b : List Str) :
    z3BroadcastFuzz input = z3U32 4 ++ z3U32 input.length ++ input ∧
    (z3BroadcastFuzz input).length = 8 + input.length ∧
    z3BroadcastFuzz [] = z3U32 4 ++ z3U32 0 ∧
    z3ClientHeader tag len = z3ServerHeader tag len ∧
    z3ClientBodyless tag = z3ServerHeader tag 0 ∧
    z3ClientRunFuzz name = z3ServerString 7 name ∧
    z3ClientRunTest name = z3ServerString 8 name ∧
    z3BuildSteps [] = [] ∧
    z3BuildSteps [name] = name ++ [10] ∧
    z3BuildSteps (name :: steps) = name ++ [10] ++ z3BuildSteps steps ∧
    z3BuildSteps (a ++ b) = z3BuildSteps a ++ z3BuildSteps b ∧
    z3BuildSteps [S "a", S "bc"] = S "a\nbc\n" := by
  have concat_steps : ∀ (xs ys : List Str),
      z3BuildSteps (xs ++ ys) = z3BuildSteps xs ++ z3BuildSteps ys := by
    intro xs
    induction xs with
    | nil => intro ys; simp [z3BuildSteps]
    | cons s ss ih =>
        intro ys
        simp only [List.cons_append, z3BuildSteps]
        rw [ih ys]
        simp only [List.append_assoc]
  refine ⟨rfl, ?_, ?_, rfl, rfl, rfl, rfl, rfl, by simp [z3BuildSteps], rfl, concat_steps a b, by decide⟩
  · simp [z3BroadcastFuzz, z3U32]; omega
  · simp [z3BroadcastFuzz]

structure Z3ErrMsg where
  message : Str
  notes : List Str
  deriving DecidableEq

structure Z3ErrBundle where
  messages : List Z3ErrMsg
  strings : List Str
  deriving DecidableEq

def z3AllocErrorBundle (message : Str) : Z3ErrBundle :=
  { messages := [⟨message, []⟩], strings := [message] }

def z3SplitLinesAux (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | c :: cs =>
      if c = 10 then cur.reverse :: z3SplitLinesAux [] cs
      else z3SplitLinesAux (c :: cur) cs

def z3SplitLines (s : Str) : List Str := z3SplitLinesAux [] s

def z3ReadLines (text : Str) : List Str :=
  (z3SplitLines text).filter (fun l => decide (0 < l.length))

def z3ErrorBundleReadAlloc (text : Str) : Z3ErrBundle :=
  let ls := z3ReadLines text
  { messages := ls.map (fun l => ⟨l, []⟩), strings := ls }

theorem zig3ErrorBundle_laws (message : Str) (text : Str) :
    (z3AllocErrorBundle message).messages = [⟨message, []⟩] ∧
    (z3AllocErrorBundle message).strings = [message] ∧
    (z3AllocErrorBundle message).messages.length = 1 ∧
    z3ErrorBundleReadAlloc [] = ⟨[], []⟩ ∧
    z3ErrorBundleReadAlloc [10] = ⟨[], []⟩ ∧
    z3ErrorBundleReadAlloc (S "a\nb") = ⟨[⟨S "a", []⟩, ⟨S "b", []⟩], [S "a", S "b"]⟩ ∧
    z3ErrorBundleReadAlloc (S "a\nb\n") =
      ⟨[⟨S "a", []⟩, ⟨S "b", []⟩], [S "a", S "b"]⟩ ∧
    (z3ErrorBundleReadAlloc text).strings.length =
      (z3ErrorBundleReadAlloc text).messages.length ∧
    (∀ x ∈ (z3ErrorBundleReadAlloc text).strings, 0 < x.length) := by
  refine ⟨rfl, rfl, rfl, by decide, by decide, by decide, by decide, by simp [z3ErrorBundleReadAlloc], ?_⟩
  intro x hx
  unfold z3ErrorBundleReadAlloc z3ReadLines at hx
  have hfilter := List.mem_filter.mp hx
  exact of_decide_eq_true hfilter.2

structure Z3Env where
  noColor : Bool
  clicolorZero : Bool
  forceColor : Bool
  wtSession : Bool
  ansicon : Bool
  hasTerm : Bool
  termDumb : Bool
  isWindows : Bool
  deriving DecidableEq

def z3ColorSetting (e : Z3Env) : Str :=
  if e.noColor = true then S "off"
  else if e.clicolorZero = true then S "off"
  else if e.forceColor = true then S "on"
  else S "auto"

def z3TerminalMode (e : Z3Env) : Str :=
  if e.wtSession = true then S "conhost_vt"
  else if e.ansicon = true then S "ansi"
  else if e.hasTerm = true then
    (if e.termDumb = true then S "no_color" else S "ansi")
  else if e.isWindows = true then S "windows"
  else S "ansi"

theorem zig3Color_laws (e : Z3Env) :
    (e.noColor = true → z3ColorSetting e = S "off") ∧
    (e.noColor = false → e.clicolorZero = true → z3ColorSetting e = S "off") ∧
    (e.noColor = false → e.clicolorZero = false → e.forceColor = true →
      z3ColorSetting e = S "on") ∧
    (e.noColor = false → e.clicolorZero = false → e.forceColor = false →
      z3ColorSetting e = S "auto") ∧
    (e.noColor = true → e.forceColor = true → z3ColorSetting e = S "off") ∧
    (e.wtSession = true → z3TerminalMode e = S "conhost_vt") ∧
    (e.wtSession = false → e.ansicon = true → z3TerminalMode e = S "ansi") ∧
    (e.wtSession = false → e.ansicon = false → e.hasTerm = true → e.termDumb = true →
      z3TerminalMode e = S "no_color") ∧
    (e.wtSession = false → e.ansicon = false → e.hasTerm = true → e.termDumb = false →
      z3TerminalMode e = S "ansi") ∧
    (e.wtSession = false → e.ansicon = false → e.hasTerm = false → e.isWindows = true →
      z3TerminalMode e = S "windows") ∧
    (e.wtSession = false → e.ansicon = false → e.hasTerm = false → e.isWindows = false →
      z3TerminalMode e = S "ansi") := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold z3ColorSetting
    rw [ite_eq_left h]
  · intro h1 h2
    have hn1 : ¬ (e.noColor = true) := by rw [h1]; decide
    unfold z3ColorSetting
    rw [ite_eq_right hn1, ite_eq_left h2]
  · intro h1 h2 h3
    have hn1 : ¬ (e.noColor = true) := by rw [h1]; decide
    have hn2 : ¬ (e.clicolorZero = true) := by rw [h2]; decide
    unfold z3ColorSetting
    rw [ite_eq_right hn1, ite_eq_right hn2, ite_eq_left h3]
  · intro h1 h2 h3
    have hn1 : ¬ (e.noColor = true) := by rw [h1]; decide
    have hn2 : ¬ (e.clicolorZero = true) := by rw [h2]; decide
    have hn3 : ¬ (e.forceColor = true) := by rw [h3]; decide
    unfold z3ColorSetting
    rw [ite_eq_right hn1, ite_eq_right hn2, ite_eq_right hn3]
  · intro h1 h2
    unfold z3ColorSetting
    rw [ite_eq_left h1]
  · intro h
    unfold z3TerminalMode
    rw [ite_eq_left h]
  · intro h1 h2
    have hn1 : ¬ (e.wtSession = true) := by rw [h1]; decide
    unfold z3TerminalMode
    rw [ite_eq_right hn1, ite_eq_left h2]
  · intro h1 h2 h3 h4
    have hn1 : ¬ (e.wtSession = true) := by rw [h1]; decide
    have hn2 : ¬ (e.ansicon = true) := by rw [h2]; decide
    unfold z3TerminalMode
    rw [ite_eq_right hn1, ite_eq_right hn2, ite_eq_left h3, ite_eq_left h4]
  · intro h1 h2 h3 h4
    have hn1 : ¬ (e.wtSession = true) := by rw [h1]; decide
    have hn2 : ¬ (e.ansicon = true) := by rw [h2]; decide
    have hn4 : ¬ (e.termDumb = true) := by rw [h4]; decide
    unfold z3TerminalMode
    rw [ite_eq_right hn1, ite_eq_right hn2, ite_eq_left h3, ite_eq_right hn4]
  · intro h1 h2 h3 h4
    have hn1 : ¬ (e.wtSession = true) := by rw [h1]; decide
    have hn2 : ¬ (e.ansicon = true) := by rw [h2]; decide
    have hn3 : ¬ (e.hasTerm = true) := by rw [h3]; decide
    unfold z3TerminalMode
    rw [ite_eq_right hn1, ite_eq_right hn2, ite_eq_right hn3, ite_eq_left h4]
  · intro h1 h2 h3 h4
    have hn1 : ¬ (e.wtSession = true) := by rw [h1]; decide
    have hn2 : ¬ (e.ansicon = true) := by rw [h2]; decide
    have hn3 : ¬ (e.hasTerm = true) := by rw [h3]; decide
    have hn4 : ¬ (e.isWindows = true) := by rw [h4]; decide
    unfold z3TerminalMode
    rw [ite_eq_right hn1, ite_eq_right hn2, ite_eq_right hn3, ite_eq_right hn4]

def z3AllowedChar (c : Nat) : Bool :=
  decide ((48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
    c = 45 ∨ c = 46)

def z3SanitizeChar (c : Nat) : Nat :=
  if z3AllowedChar c = true then c else 95

def z3SanitizeName (xs : Str) : Str := xs.map z3SanitizeChar

def z3EmitArtifactCacheName (name ext : Str) : Str :=
  z3SanitizeName name ++ (if ext = [] then [] else 46 :: ext)

theorem zig3ArtifactName_laws (name ext : Str) :
    z3EmitArtifactCacheName name [] = z3SanitizeName name ∧
    (ext ≠ [] → z3EmitArtifactCacheName name ext = z3SanitizeName name ++ 46 :: ext) ∧
    (z3SanitizeName name).length = name.length ∧
    (z3EmitArtifactCacheName name ext).length =
      name.length + (if ext = [] then 0 else ext.length + 1) ∧
    z3SanitizeName (z3SanitizeName name) = z3SanitizeName name ∧
    z3EmitArtifactCacheName (S "a b.c/d") (S "o") = S "a_b.c_d.o" ∧
    z3EmitArtifactCacheName [] [] = [] ∧
    z3EmitArtifactCacheName [] (S "o") = S ".o" := by
  have char_idem : ∀ c : Nat, z3SanitizeChar (z3SanitizeChar c) = z3SanitizeChar c := by
    intro c
    by_cases h : z3AllowedChar c = true
    · have hc : z3SanitizeChar c = c := by
        unfold z3SanitizeChar; rw [ite_eq_left h]
      rw [hc]
      exact hc
    · have hc : z3SanitizeChar c = 95 := by
        unfold z3SanitizeChar; rw [ite_eq_right h]
      rw [hc]
      have h95 : z3AllowedChar 95 = false := by decide
      have hn95 : ¬ (z3AllowedChar 95 = true) := by rw [h95]; decide
      unfold z3SanitizeChar
      rw [ite_eq_right hn95]
  have name_idem : ∀ xs : Str, z3SanitizeName (z3SanitizeName xs) = z3SanitizeName xs := by
    intro xs
    induction xs with
    | nil => rfl
    | cons c cs ih =>
        simp only [z3SanitizeName] at ih ⊢
        rw [List.map_cons, List.map_cons, char_idem, ih]
  refine ⟨?_, ?_, ?_, ?_, name_idem name, by decide, by decide, by decide⟩
  · unfold z3EmitArtifactCacheName; rw [ite_eq_left rfl, List.append_nil]
  · intro h
    unfold z3EmitArtifactCacheName
    rw [ite_eq_right h]
  · simp [z3SanitizeName]
  · by_cases h : ext = []
    · simp [h, z3EmitArtifactCacheName, z3SanitizeName]
    · simp [h, z3EmitArtifactCacheName, z3SanitizeName]

def z3CrtBasenames (osName : Str) (isMingw : Bool) : List Str :=
  if osName = S "windows" then
    (if isMingw = true then
      [S "crt1.o", S "crt2.o", S "crtbegin.o", S "crtend.o"]
    else
      [S "ucrt.lib", S "vcruntime.lib", S "msvcrt.lib", S "legacy_stdio_definitions.lib"])
  else if osName = S "macos" then []
  else [S "crt1.o", S "crti.o", S "crtn.o", S "Scrt1.o", S "gcrt1.o"]

def z3LibcDirsDetect (ex isDir : Str → Bool) (candidates : List Str) : List Str :=
  candidates.filter (fun c => ex c && isDir c)

def z3LibcDirsDetectFromBuilding (ex isDir : Str → Bool) (install : Str)
    (candidates : List Str) : List Str :=
  z3LibcDirsDetect ex isDir (install :: candidates)

theorem zig3PathTables_laws (osName : Str) (isMingw : Bool)
    (ex isDir : Str → Bool) (install x : Str) (candidates : List Str) :
    (osName = S "windows" → isMingw = true →
      z3CrtBasenames osName isMingw =
        [S "crt1.o", S "crt2.o", S "crtbegin.o", S "crtend.o"]) ∧
    (osName = S "windows" → isMingw = false →
      z3CrtBasenames osName isMingw =
        [S "ucrt.lib", S "vcruntime.lib", S "msvcrt.lib", S "legacy_stdio_definitions.lib"]) ∧
    (osName = S "macos" → z3CrtBasenames osName isMingw = []) ∧
    (osName ≠ S "windows" → osName ≠ S "macos" →
      z3CrtBasenames osName isMingw =
        [S "crt1.o", S "crti.o", S "crtn.o", S "Scrt1.o", S "gcrt1.o"]) ∧
    (x ∈ z3LibcDirsDetect ex isDir candidates ↔
      x ∈ candidates ∧ ex x = true ∧ isDir x = true) ∧
    (z3LibcDirsDetect ex isDir candidates).length ≤ candidates.length ∧
    z3LibcDirsDetect ex isDir [] = [] ∧
    z3LibcDirsDetectFromBuilding ex isDir install candidates =
      z3LibcDirsDetect ex isDir (install :: candidates) ∧
    (z3LibcDirsDetectFromBuilding ex isDir install candidates).length ≤
      candidates.length + 1 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, rfl, rfl, ?_⟩
  · intro h h2
    unfold z3CrtBasenames
    rw [ite_eq_left h, ite_eq_left h2]
  · intro h h2
    have hn : ¬ (isMingw = true) := by rw [h2]; decide
    unfold z3CrtBasenames
    rw [ite_eq_left h, ite_eq_right hn]
  · intro h
    have hnw : ¬ (osName = S "windows") := by
      intro hw; rw [h] at hw; exact absurd hw (by decide)
    unfold z3CrtBasenames
    rw [ite_eq_right hnw, ite_eq_left h]
  · intro h1 h2
    unfold z3CrtBasenames
    rw [ite_eq_right h1, ite_eq_right h2]
  · unfold z3LibcDirsDetect
    rw [List.mem_filter]
    constructor
    · intro h
      refine ⟨h.1, ?_⟩
      have hb := h.2
      have hex : ex x = true := by
        by_cases hx : ex x = true
        · exact hx
        · have hf : ex x = false := by cases ex x <;> simp_all
          rw [hf] at hb; simp at hb
      refine ⟨hex, ?_⟩
      by_cases hd : isDir x = true
      · exact hd
      · have hf : isDir x = false := by cases isDir x <;> simp_all
        rw [hex, hf] at hb; simp at hb
    · intro h
      refine ⟨h.1, ?_⟩
      rw [h.2.1, h.2.2]
      rfl
  · exact List.length_filter_le _ _
  · unfold z3LibcDirsDetectFromBuilding z3LibcDirsDetect
    simpa using List.length_filter_le (fun c => ex c && isDir c) (install :: candidates)

structure Z3Libc where
  includeDir : Str
  sysIncludeDir : Str
  crtDir : Str
  msvcLibDir : Str
  kernel32LibDir : Str
  gccDir : Str
  deriving DecidableEq

def z3LibcInit : Z3Libc := ⟨[], [], [], [], [], []⟩

def z3LibcFields (i : Z3Libc) : List Str :=
  [i.includeDir, i.sysIncludeDir, i.crtDir, i.msvcLibDir, i.kernel32LibDir, i.gccDir]

def z3FnvStep (h c : Nat) : Nat := (h ^^^ c) * 16777619

def z3HashStr (h : Nat) : Str → Nat
  | [] => h
  | c :: cs => z3HashStr (z3FnvStep h c) cs

def z3HashFields (h : Nat) : List Str → Nat
  | [] => h
  | s :: ss => z3HashFields (z3HashStr h s) ss

def z3LibcAddToHash (i : Z3Libc) (seed : Nat) : Nat :=
  z3HashFields seed (z3LibcFields i)

theorem zig3LibcHash_laws (seed : Nat) (a b : Str) (xs ys : List Str) (i : Z3Libc) :
    z3HashStr seed (a ++ b) = z3HashStr (z3HashStr seed a) b ∧
    z3HashFields seed (xs ++ ys) = z3HashFields (z3HashFields seed xs) ys ∧
    z3HashFields seed [] = seed ∧
    z3LibcAddToHash z3LibcInit seed = seed ∧
    z3LibcAddToHash { z3LibcInit with includeDir := a } seed = z3HashStr seed a ∧
    z3LibcAddToHash i seed =
      z3HashStr (z3HashStr (z3HashStr (z3HashStr (z3HashStr
        (z3HashStr seed i.includeDir) i.sysIncludeDir) i.crtDir) i.msvcLibDir)
        i.kernel32LibDir) i.gccDir := by
  have hs_concat : ∀ (h : Nat) (x y : Str),
      z3HashStr h (x ++ y) = z3HashStr (z3HashStr h x) y := by
    intro h x y
    induction x generalizing h with
    | nil => simp [z3HashStr]
    | cons c cs ih =>
        simp only [List.cons_append, z3HashStr]
        exact ih (z3FnvStep h c)
  have hf_concat : ∀ (h : Nat) (x y : List Str),
      z3HashFields h (x ++ y) = z3HashFields (z3HashFields h x) y := by
    intro h x y
    induction x generalizing h with
    | nil => simp [z3HashFields]
    | cons s ss ih =>
        simp only [List.cons_append, z3HashFields]
        exact ih (z3HashStr h s)
  refine ⟨hs_concat seed a b, hf_concat seed xs ys, rfl, ?_, ?_, rfl⟩
  · simp [z3LibcAddToHash, z3LibcFields, z3LibcInit, z3HashFields, z3HashStr]
  · simp [z3LibcAddToHash, z3LibcFields, z3LibcInit, z3HashFields, z3HashStr]

structure Z3WinSdk where
  path : Str
  version : Str
  valid : Bool
  deriving DecidableEq

def z3WinSdkDeinit (_sdk : Z3WinSdk) : Z3WinSdk := ⟨[], [], false⟩
def z3WinSdkFree (sdk : Z3WinSdk) : Z3WinSdk := z3WinSdkDeinit sdk

def z3StrLt : Str → Str → Bool
  | [], [] => false
  | [], _ :: _ => true
  | _ :: _, [] => false
  | x :: xs, y :: ys =>
      if x < y then true else if y < x then false else z3StrLt xs ys

def z3WinSdkLessThan (a b : Z3WinSdk) : Bool := z3StrLt a.version b.version

def z3WinSdkSwap (a b : Z3WinSdk) : Z3WinSdk × Z3WinSdk := (b, a)

theorem zig3WindowsSdk_laws (a b : Z3WinSdk) :
    z3WinSdkDeinit a = (⟨[], [], false⟩ : Z3WinSdk) ∧
    z3WinSdkFree a = z3WinSdkDeinit a ∧
    z3WinSdkSwap a b = (b, a) ∧
    z3WinSdkSwap (z3WinSdkSwap a b).1 (z3WinSdkSwap a b).2 = (a, b) ∧
    z3WinSdkLessThan a b = z3StrLt a.version b.version ∧
    (∀ s : Str, z3StrLt s s = false) ∧
    z3StrLt [] [1] = true ∧
    z3StrLt [1] [] = false ∧
    z3StrLt [1, 2] [1, 3] = true ∧
    z3StrLt [10] [2] = false ∧
    z3StrLt [1] [1, 0] = true := by
  have irrefl : ∀ s : Str, z3StrLt s s = false := by
    intro s
    induction s with
    | nil => rfl
    | cons x xs ih =>
        simp only [z3StrLt]
        have h1 : ¬ (x < x) := by omega
        rw [ite_eq_right h1, ite_eq_right h1]
        exact ih
  refine ⟨rfl, rfl, rfl, ?_, rfl, irrefl, by decide, by decide, by decide, by decide, by decide⟩
  · cases h : z3WinSdkSwap a b with
    | mk x y =>
        simp only [z3WinSdkSwap, Prod.mk.injEq] at h
        obtain ⟨hx, hy⟩ := h
        subst hx; subst hy
        rfl

def z3NeedsQuote : Str → Bool
  | [] => false
  | c :: cs => if c = 32 ∨ c = 34 ∨ c = 9 then true else z3NeedsQuote cs

def z3EscapeQuotes : Str → Str
  | [] => []
  | c :: cs => (if c = 34 then [92, 34] else [c]) ++ z3EscapeQuotes cs

def z3QuoteArg (s : Str) : Str :=
  if z3NeedsQuote s = true then [34] ++ z3EscapeQuotes s ++ [34] else s

def z3FormatArgs : List Str → Str
  | [] => []
  | [a] => z3QuoteArg a
  | a :: rest => z3QuoteArg a ++ 32 :: z3FormatArgs rest

def z3TokenSmithSource : List Str → Str
  | [] => []
  | t :: [] => t
  | t :: (u :: us) => t ++ 32 :: z3TokenSmithSource (u :: us)

def z3ZonAllowed (c : Nat) : Bool :=
  decide ((65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨ (48 ≤ c ∧ c ≤ 57) ∨ c = 95)

def z3ZonGenerate (text : Str) : Str := 46 :: text.filter z3ZonAllowed

theorem zig3Formatting_laws (a b d : Str) (rest : List Str) (text : Str) (ch : Nat) :
    z3FormatArgs [] = [] ∧
    z3FormatArgs [a] = z3QuoteArg a ∧
    z3FormatArgs (a :: b :: d :: rest) = z3QuoteArg a ++ 32 :: z3FormatArgs (b :: d :: rest) ∧
    (z3NeedsQuote a = false → z3QuoteArg a = a) ∧
    (z3NeedsQuote a = true → z3QuoteArg a = [34] ++ z3EscapeQuotes a ++ [34]) ∧
    z3FormatArgs [S "a", S "b"] = S "a b" ∧
    z3FormatArgs [S "a b"] = [34, 97, 32, 98, 34] ∧
    z3FormatArgs [S "a\"b"] = [34, 97, 92, 34, 98, 34] ∧
    z3TokenSmithSource [] = [] ∧
    z3TokenSmithSource [a] = a ∧
    z3TokenSmithSource [a, b] = a ++ 32 :: b ∧
    z3TokenSmithSource [S "x", S "yz"] = S "x yz" ∧
    z3ZonGenerate [] = [46] ∧
    z3ZonGenerate (S "a-b c_1") = S ".abc_1" ∧
    z3ZonGenerate (S "A9_") = S ".A9_" ∧
    (z3ZonGenerate text).length = 1 + (text.filter z3ZonAllowed).length ∧
    (z3ZonGenerate text).length ≤ 1 + text.length ∧
    (ch ∈ z3ZonGenerate text ↔ ch = 46 ∨ (ch ∈ text ∧ z3ZonAllowed ch = true)) := by
  refine ⟨rfl, rfl, rfl, ?_, ?_, by decide, by decide, by decide, rfl, rfl, rfl, by decide,
    rfl, by decide, by decide, by unfold z3ZonGenerate; simp; omega, ?_, ?_⟩
  · intro h
    unfold z3QuoteArg
    rw [ite_eq_right (by rw [h]; decide)]
  · intro h
    unfold z3QuoteArg
    rw [ite_eq_left h]
  · unfold z3ZonGenerate
    simp
    have hle := List.length_filter_le z3ZonAllowed text
    omega
  · constructor
    · intro h
      unfold z3ZonGenerate at h
      have hc := List.mem_cons.mp h
      rcases hc with h46 | hf
      · exact Or.inl h46
      · exact Or.inr (List.mem_filter.mp hf)
    · intro h
      unfold z3ZonGenerate
      rcases h with h46 | ⟨hm, hp⟩
      · exact List.mem_cons.mpr (Or.inl h46)
      · exact List.mem_cons.mpr (Or.inr (List.mem_filter.mpr ⟨hm, hp⟩))

/-! ## zigmemapi.x — generic list helpers, range removal, find-min -/

theorem memListAppend_laws {α : Type} (xs : List α) (v : α) :
    (xs ++ [v]).length = xs.length + 1 ∧
    (xs ++ [v]).drop xs.length = [v] ∧
    (∀ x : α, x ∈ xs ++ [v] ↔ x ∈ xs ∨ x = v) := by
  refine ⟨by simp, by simp, ?_⟩
  intro x
  simp [List.mem_append]

def memAppendN {α : Type} (xs : List α) (v : α) (count : Int) : List α :=
  xs ++ (if count ≤ 0 then [] else List.replicate count.toNat v)

theorem memListAppendNTimes_laws {α : Type} (xs : List α) (v : α) (count : Int) :
    (count ≤ 0 → memAppendN xs v count = xs) ∧
    (0 < count → memAppendN xs v count = xs ++ List.replicate count.toNat v) ∧
    (0 < count → (memAppendN xs v count).length = xs.length + count.toNat) ∧
    (memAppendN xs v count).length =
      xs.length + (if count ≤ 0 then 0 else count.toNat) ∧
    (∀ x : α, x ∈ memAppendN xs v count ↔
      x ∈ xs ∨ (x = v ∧ 0 < count)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro h; unfold memAppendN; rw [ite_eq_left h, List.append_nil]
  · intro h; unfold memAppendN; rw [ite_eq_right (by omega : ¬ count ≤ 0)]
  · intro h
    unfold memAppendN
    rw [ite_eq_right (by omega : ¬ count ≤ 0)]
    simp [List.length_replicate]
  · unfold memAppendN
    by_cases h : count ≤ 0
    · rw [ite_eq_left h]; simp [h]
    · rw [ite_eq_right h]
      simp [List.length_replicate]
  · intro x
    unfold memAppendN
    by_cases h : count ≤ 0
    · rw [ite_eq_left h, List.append_nil]
      have hn : ¬ (0 < count) := by omega
      simp [hn]
    · rw [ite_eq_right h]
      simp [List.mem_append, List.mem_replicate]
      constructor
      · intro hx
        rcases hx with hx | ⟨hne, hxv⟩
        · exact Or.inl hx
        · exact Or.inr ⟨hxv, by omega⟩
      · intro hx
        rcases hx with hx | ⟨hxv, hpos⟩
        · exact Or.inl hx
        · exact Or.inr ⟨by omega, hxv⟩

def memAppendSlice {α : Type} (xs ys : List α) : List α := xs ++ ys

theorem memListAppendSlice_laws {α : Type} (xs ys zs : List α) :
    memAppendSlice xs ys = xs ++ ys ∧
    (memAppendSlice xs ys).length = xs.length + ys.length ∧
    memAppendSlice (memAppendSlice xs ys) zs =
      memAppendSlice xs (memAppendSlice ys zs) ∧
    (∀ x : α, x ∈ memAppendSlice xs ys ↔ x ∈ xs ∨ x ∈ ys) := by
  refine ⟨rfl, by simp [memAppendSlice], ?_, ?_⟩
  · simp [memAppendSlice, List.append_assoc]
  · intro x; simp [memAppendSlice, List.mem_append]

def memRemoveRange {α : Type} (items : List α) (start count : Nat) : List α :=
  items.take start ++ items.drop (start + count)

theorem memListRemoveRange_laws {α : Type} (items : List α) (start count : Nat) :
    memRemoveRange items start 0 = items ∧
    (start ≥ items.length → memRemoveRange items start count = items) ∧
    (start + count ≤ items.length →
      (memRemoveRange items start count).length = items.length - count) ∧
    (memRemoveRange items start count).length ≤ items.length ∧
    (∀ x : α, x ∈ memRemoveRange items start count ↔
      x ∈ items.take start ∨ x ∈ items.drop (start + count)) ∧
    (memRemoveRange [1, 2, 3, 4, 5] 1 2 : List Nat) = [1, 4, 5] := by
  refine ⟨?_, ?_, ?_, ?_, ?_, by decide⟩
  · unfold memRemoveRange
    rw [Nat.add_zero]
    exact List.take_append_drop start items
  · intro h
    unfold memRemoveRange
    rw [List.take_of_length_le (by omega : items.length ≤ start)]
    simp [List.drop_eq_nil_of_le (by omega : items.length ≤ start + count)]
  · intro h
    unfold memRemoveRange
    rw [List.length_append, List.length_take, List.length_drop]
    omega
  · unfold memRemoveRange
    rw [List.length_append, List.length_take, List.length_drop]
    omega
  · intro x
    simp [memRemoveRange, List.mem_append]

def memConcat {α : Type} (a b : List α) : List α := a ++ b

theorem memConcat_laws {α : Type} (a b c : List α) :
    memConcat [] b = b ∧
    memConcat a [] = a ∧
    (memConcat a b).length = a.length + b.length ∧
    memConcat (memConcat a b) c = memConcat a (memConcat b c) ∧
    (∀ x : α, x ∈ memConcat a b ↔ x ∈ a ∨ x ∈ b) := by
  simp [memConcat, List.append_assoc, List.mem_append]

def memTextEqual (a b : Str) : Bool := decide (a = b)
def memTextNotEqual (a b : Str) : Bool := decide (a ≠ b)

theorem memTextEqual_laws (a b : Str) :
    (memTextEqual a b = true ↔ a = b) ∧
    (memTextNotEqual a b = true ↔ a ≠ b) ∧
    (memTextEqual a b = false ↔ a ≠ b) ∧
    memTextEqual a a = true ∧
    memTextNotEqual a b = memTextNotEqual b a ∧
    memTextEqual (S "ab") (S "ab") = true ∧
    memTextEqual (S "ab") (S "ac") = false := by
  refine ⟨?_, ?_, ?_, ?_, ?_, by decide, by decide⟩
  · unfold memTextEqual; constructor <;> intro h
    · exact of_decide_eq_true h
    · exact decide_eq_true h
  · unfold memTextNotEqual; constructor <;> intro h
    · exact of_decide_eq_true h
    · exact decide_eq_true h
  · unfold memTextEqual; by_cases h : a = b <;> simp [h]
  · unfold memTextEqual
    exact decide_eq_true rfl
  · unfold memTextNotEqual
    by_cases h : a = b
    · rw [h]
    · have h' : b ≠ a := fun hh => h hh.symm
      rw [decide_eq_true h, decide_eq_true h']

def memMinFrom (best : Int) (bestIdx : Nat) : Nat → List Int → Int × Nat
  | _, [] => (best, bestIdx)
  | i, x :: xs =>
      if x < best then memMinFrom x i (i + 1) xs
      else memMinFrom best bestIdx (i + 1) xs

def memFindMinPair (items : List Int) : Option (Int × Nat) :=
  match items with
  | [] => none
  | x :: xs => some (memMinFrom x 0 1 xs)

def memFindMin (items : List Int) : Int :=
  match items with
  | [] => -1
  | x :: xs => ((memMinFrom x 0 1 xs).2 : Int)

theorem memFindMin_laws (items : List Int) :
    memFindMin [] = -1 ∧
    memFindMin [5] = 0 ∧
    memFindMin [3, 1, 2] = 1 ∧
    memFindMin [2, 1, 1] = 1 ∧
    memFindMin [3, 2, 1] = 2 ∧
    (∀ (v : Int) (j : Nat), memFindMinPair items = some (v, j) →
      j < items.length ∧
      v ∈ items ∧
      (∀ x ∈ items, v ≤ x) ∧
      memFindMin items = (j : Int)) := by
  have aux_spec : ∀ (best : Int) (bi i : Nat) (rest : List Int), bi < i →
      let r := memMinFrom best bi i rest
      bi ≤ r.2 ∧ r.2 < i + rest.length ∧
      r.1 ≤ best ∧ (r.1 = best ∨ r.1 ∈ rest) ∧
      (∀ x ∈ rest, r.1 ≤ x) := by
    intro best bi i rest hbi
    induction rest generalizing best bi i with
    | nil =>
        simp only [memMinFrom]
        refine ⟨by omega, by omega, Int.le_refl best, ?_, ?_⟩
        · simp
        · intro x hx
          cases hx
    | cons x xs ih =>
        simp only [memMinFrom]
        by_cases hlt : x < best
        · rw [ite_eq_left hlt]
          have h1 := ih x i (i + 1) (by omega)
          obtain ⟨hbi_le, hlt_len, hv_le, hmem, hmin⟩ := h1
          refine ⟨by omega, ?_, ?_, ?_, ?_⟩
          · simp [List.length_cons]; omega
          · omega
          · rcases hmem with heq | hxs
            · exact Or.inr (List.mem_cons.mpr (Or.inl heq))
            · exact Or.inr (List.mem_cons.mpr (Or.inr hxs))
          · intro y hy
            rcases List.mem_cons.mp hy with heq | hys
            · rw [heq]; exact hv_le
            · exact hmin y hys
        · rw [ite_eq_right hlt]
          have h1 := ih best bi (i + 1) (by omega)
          obtain ⟨hbi_le, hlt_len, hv_le, hmem, hmin⟩ := h1
          refine ⟨hbi_le, ?_, hv_le, ?_, ?_⟩
          · simp [List.length_cons]; omega
          · rcases hmem with heq | hxs
            · exact Or.inl heq
            · exact Or.inr (List.mem_cons.mpr (Or.inr hxs))
          · intro y hy
            rcases List.mem_cons.mp hy with heq | hys
            · rw [heq]; omega
            · exact hmin y hys
  refine ⟨rfl, rfl, by decide, by decide, by decide, ?_⟩
  intro v j hp
  cases items with
  | nil => simp [memFindMinPair] at hp
  | cons x xs =>
      simp only [memFindMinPair, Option.some.injEq] at hp
      have hspec := aux_spec x 0 1 xs (by decide)
      dsimp only at hspec
      have hp' : memMinFrom x 0 1 xs = (v, j) := hp
      rw [hp'] at hspec
      obtain ⟨hbi_le, hlt_len, hv_le, hmem, hmin⟩ := hspec
      refine ⟨?_, ?_, ?_, ?_⟩
      · simp [List.length_cons] at hlt_len ⊢; omega
      · exact List.mem_cons.mpr hmem
      · intro y hy
        rcases List.mem_cons.mp hy with heq | hys
        · rw [heq]; exact hv_le
        · exact hmin y hys
      · change ((memMinFrom x 0 1 xs).2 : Int) = (j : Int)
        rw [hp']

/-! ## zigzir.x — item masks, declaration bodies, slices and prefix filters -/

def zirItemWrap (v : Nat) : Nat := v
def zirItemUnwrap (v : Nat) : Nat := v
def zirBodyLen (v : Nat) : Nat := v % 65536
def zirNotesLen (v : Nat) : Nat := v % 65536

theorem zirItemMasks_laws (v : Nat) :
    zirItemWrap v = v ∧
    zirItemUnwrap (zirItemWrap v) = v ∧
    zirBodyLen v = v % 65536 ∧
    zirBodyLen v < 65536 ∧
    zirNotesLen v = v % 65536 ∧
    zirNotesLen v = zirBodyLen v ∧
    zirBodyLen 0 = 0 ∧
    zirBodyLen 65535 = 65535 ∧
    zirBodyLen 65536 = 0 ∧
    zirBodyLen 305419896 = 22136 := by
  refine ⟨rfl, rfl, rfl, ?_, rfl, rfl, by decide, by decide, by decide, by decide⟩
  exact Nat.mod_lt v (by decide : 0 < 65536)

def zirSplitSemiAux (cur : Str) : Str → List Str
  | [] => [cur.reverse]
  | c :: cs =>
      if c = 59 then cur.reverse :: zirSplitSemiAux [] cs
      else zirSplitSemiAux (c :: cur) cs

def zirSplitSemi (s : Str) : List Str := zirSplitSemiAux [] s

def zirDeclarationBodies (decl : Str) : List Str := zirSplitSemi decl

theorem zirDeclarationBodies_laws (s : Str) :
    zirSplitSemi [] = [S ""] ∧
    zirSplitSemi (S ";") = [S "", S ""] ∧
    zirSplitSemi (S "a;b;c") = [S "a", S "b", S "c"] ∧
    zirSplitSemi (S "a;") = [S "a", S ""] ∧
    zirSplitSemi (S "abc") = [S "abc"] ∧
    zirDeclarationBodies s = zirSplitSemi s ∧
    zirSplitSemi s ≠ [] := by
  have aux_ne : ∀ (cur : Str) (rest : Str), zirSplitSemiAux cur rest ≠ [] := by
    intro cur rest
    induction rest generalizing cur with
    | nil => simp [zirSplitSemiAux]
    | cons c cs ih =>
        unfold zirSplitSemiAux
        by_cases h : c = 59
        · rw [ite_eq_left h]
          exact List.cons_ne_nil _ _
        · rw [ite_eq_right h]
          exact ih _
  refine ⟨by decide, by decide, by decide, by decide, by decide, rfl, ?_⟩
  exact aux_ne [] s

def zirSlice {α : Type} (items : List α) (start len : Int) : List α :=
  if len ≤ 0 then []
  else
    let s : Int := if start < 0 then 0 else start
    let e : Int := start + len
    if s ≥ e then [] else (items.drop s.toNat).take (e - s).toNat

def zirBodySlice (items : List Str) (start len : Int) : List Str :=
  zirSlice items start len

def zirRefSlice (items : List Nat) (start len : Int) : List Nat :=
  zirSlice items start len

theorem zirSlices_laws (items : List Str) (refs : List Nat) (start len : Int)
    (hs : 0 ≤ start) (hl : 0 ≤ len) :
    zirSlice items start len = (items.drop start.toNat).take len.toNat ∧
    (zirSlice items start len).length ≤ len.toNat ∧
    (∀ x : Str, x ∈ zirSlice items start len → x ∈ items) ∧
    (len ≤ 0 → zirSlice items start len = []) ∧
    (0 ≤ len → zirSlice items 0 len = items.take len.toNat) ∧
    zirBodySlice items start len = zirSlice items start len ∧
    zirRefSlice refs start len = zirSlice refs start len ∧
    zirBodySlice [S "a", S "b", S "c"] 1 2 = [S "b", S "c"] ∧
    zirRefSlice [1, 2, 3, 4] 1 2 = [2, 3] ∧
    zirSlice [1, 2, 3] (-1) 2 = [1] ∧
    zirSlice [1, 2, 3] 0 (-2) = [] := by
  have slice_eq : zirSlice items start len = (items.drop start.toNat).take len.toNat := by
    unfold zirSlice
    by_cases hnle : len ≤ 0
    · rw [ite_eq_left hnle]
      have hlen0 : len = 0 := by omega
      rw [hlen0]
      simp
    · rw [ite_eq_right hnle]
      dsimp only
      have hns : ¬ start < 0 := by omega
      rw [ite_eq_right hns]
      have hge : ¬ start ≥ start + len := by omega
      rw [ite_eq_right hge]
      have hsub : start + len - start = len := by omega
      rw [hsub]
  refine ⟨slice_eq, ?_, ?_, ?_, ?_, rfl, rfl, by decide, by decide, by decide, by decide⟩
  · rw [slice_eq, List.length_take]
    exact Nat.min_le_left _ _
  · intro x hx
    rw [slice_eq] at hx
    exact List.mem_of_mem_drop (List.mem_of_mem_take hx)
  · intro h; unfold zirSlice; rw [ite_eq_left h]
  · intro h0
    unfold zirSlice
    by_cases hle : len ≤ 0
    · rw [ite_eq_left hle]
      have hlen0 : len = 0 := by omega
      rw [hlen0]
      simp
    · rw [ite_eq_right hle]
      dsimp only
      rw [ite_eq_right (by omega : ¬ (0 : Int) < 0)]
      have hge : ¬ (0 : Int) ≥ 0 + len := by omega
      rw [ite_eq_right hge]
      have hsub : 0 + len - 0 = len := by omega
      rw [hsub, Int.toNat_zero, List.drop_zero]

def zirStartsWith (pre xs : Str) : Bool :=
  decide (xs.take pre.length = pre)

def zirParamBody (decls : List Str) (name : Str) : List Str :=
  decls.filter (fun d => zirStartsWith (S "param:" ++ name ++ S ":") d)

def zirTypeDecls (decls : List Str) : List Str :=
  decls.filter (fun d => zirStartsWith (S "type:") d)

theorem zirPrefixFilters_laws (decls : List Str) (name x : Str) :
    (x ∈ zirParamBody decls name ↔
      x ∈ decls ∧ zirStartsWith (S "param:" ++ name ++ S ":") x = true) ∧
    (x ∈ zirTypeDecls decls ↔ x ∈ decls ∧ zirStartsWith (S "type:") x = true) ∧
    (zirParamBody decls name).length ≤ decls.length ∧
    (zirTypeDecls decls).length ≤ decls.length ∧
    zirParamBody [] name = [] ∧
    zirTypeDecls [] = [] ∧
    zirStartsWith [] x = true ∧
    zirParamBody [S "param:x:1", S "param:y:2", S "param:x:3"] (S "x") =
      [S "param:x:1", S "param:x:3"] ∧
    zirTypeDecls [S "type:A", S "fn:f", S "type:B"] = [S "type:A", S "type:B"] := by
  refine ⟨?_, ?_, ?_, ?_, by simp [zirParamBody], by simp [zirTypeDecls], by simp [zirStartsWith],
    by decide, by decide⟩
  · unfold zirParamBody; exact List.mem_filter
  · unfold zirTypeDecls; exact List.mem_filter
  · exact List.length_filter_le _ _
  · exact List.length_filter_le _ _

/-! ## zigsrc.x — code-point conversion, char formatting, escape rendering, build-id -/

def srcIsScalar (c : Int) : Bool :=
  decide (0 ≤ c ∧ c ≤ 1114111 ∧ ¬ (55296 ≤ c ∧ c ≤ 57343))

def srcCharFromCode (c : Int) : Str :=
  if srcIsScalar c = true then [c.toNat] else []

theorem zigsrcCharFromCode_laws (c : Int) :
    (srcIsScalar c = true → srcCharFromCode c = [c.toNat]) ∧
    (srcIsScalar c = false → srcCharFromCode c = []) ∧
    (srcCharFromCode c).length ≤ 1 ∧
    srcCharFromCode 65 = [65] ∧
    srcCharFromCode 0 = [0] ∧
    srcCharFromCode 1114111 = [1114111] ∧
    srcCharFromCode 55296 = [] ∧
    srcCharFromCode 57343 = [] ∧
    srcCharFromCode 57344 = [57344] ∧
    srcCharFromCode 1114112 = [] ∧
    srcCharFromCode (-1) = [] := by
  have hgen : ∀ (c : Int), srcIsScalar c = true → srcCharFromCode c = [c.toNat] := by
    intro c h; unfold srcCharFromCode; rw [ite_eq_left h]
  have hfalse : ∀ (c : Int), srcIsScalar c = false → srcCharFromCode c = [] := by
    intro c h
    have hn : ¬ (srcIsScalar c = true) := by rw [h]; decide
    unfold srcCharFromCode
    rw [ite_eq_right hn]
  have hlen : ∀ (c : Int), (srcCharFromCode c).length ≤ 1 := by
    intro c
    by_cases h : srcIsScalar c = true
    · rw [hgen c h]; simp
    · by_cases hf : srcIsScalar c = false
      · rw [hfalse c hf]; simp
      · have hval : srcIsScalar c = true ∨ srcIsScalar c = false := by cases srcIsScalar c <;> simp
        rcases hval with hv | hv
        · exact absurd hv h
        · exact absurd hv hf
  refine ⟨hgen c, hfalse c, hlen c, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide⟩

def srcHexDigit (n : Nat) : Nat := if n < 10 then 48 + n else 87 + n

def srcPad2 (n : Nat) : Str :=
  if n < 16 then [48, srcHexDigit n]
  else [srcHexDigit (n / 16), srcHexDigit (n % 16)]

def srcHexNatAux : Nat → Nat → Str
  | 0, _ => []
  | k + 1, n =>
      if n < 16 then [srcHexDigit n]
      else srcHexNatAux k (n / 16) ++ [srcHexDigit (n % 16)]

def srcHexNat (n : Nat) : Str :=
  if n = 0 then [48] else srcHexNatAux (n + 1) n

def srcEscapeChar (code : Nat) : Str :=
  if code = 10 then [92, 110]
  else if code = 13 then [92, 114]
  else if code = 9 then [92, 116]
  else if code = 92 then [92, 92]
  else if code = 39 then [92, 39]
  else if code = 34 then [92, 34]
  else if 32 ≤ code ∧ code ≤ 126 then [code]
  else if code ≤ 255 then [92, 120] ++ srcPad2 code
  else [92, 117, 123] ++ srcHexNat code ++ [125]

def srcFmtChar (ch : Nat) (inString : Bool) : Str :=
  if inString = true ∧ ch = 34 then [34] else srcEscapeChar ch

theorem zigsrcFmtChar_laws (ch : Nat) (inString : Bool) :
    (inString = true ∧ ch = 34 → srcFmtChar ch inString = [34]) ∧
    (¬ (inString = true ∧ ch = 34) → srcFmtChar ch inString = srcEscapeChar ch) ∧
    srcFmtChar 34 true = [34] ∧
    srcFmtChar 34 false = [92, 34] ∧
    srcFmtChar 97 true = [97] ∧
    srcFmtChar 10 false = [92, 110] ∧
    srcEscapeChar 10 = [92, 110] ∧
    srcEscapeChar 13 = [92, 114] ∧
    srcEscapeChar 9 = [92, 116] ∧
    srcEscapeChar 92 = [92, 92] ∧
    srcEscapeChar 39 = [92, 39] ∧
    srcEscapeChar 34 = [92, 34] ∧
    srcEscapeChar 97 = [97] ∧
    srcEscapeChar 126 = [126] ∧
    srcEscapeChar 0 = [92, 120, 48, 48] ∧
    srcEscapeChar 31 = [92, 120, 49, 102] := by
  have hgen : ∀ (ch : Nat) (inString : Bool),
      (inString = true ∧ ch = 34) → srcFmtChar ch inString = [34] := by
    intro ch inString h; unfold srcFmtChar; rw [ite_eq_left h]
  have hother : ∀ (ch : Nat) (inString : Bool),
      ¬ (inString = true ∧ ch = 34) → srcFmtChar ch inString = srcEscapeChar ch := by
    intro ch inString h; unfold srcFmtChar; rw [ite_eq_right h]
  refine ⟨hgen ch inString, hother ch inString, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide⟩

def srcStringEscape : Str → Str
  | [] => []
  | c :: cs => srcEscapeChar c ++ srcStringEscape cs

theorem zigsrcStringEscape_laws (a b : Str) :
    srcStringEscape [] = [] ∧
    srcStringEscape (a ++ b) = srcStringEscape a ++ srcStringEscape b ∧
    srcStringEscape (S "ab") = S "ab" ∧
    srcStringEscape [10] = [92, 110] ∧
    srcStringEscape (S "a\nb") = [97, 92, 110, 98] ∧
    srcStringEscape [34] = [92, 34] ∧
    srcStringEscape (S "a\\b") = [97, 92, 92, 98] ∧
    srcStringEscape (S "a\tb") = [97, 92, 116, 98] := by
  have concat_esc : ∀ (x y : Str),
      srcStringEscape (x ++ y) = srcStringEscape x ++ srcStringEscape y := by
    intro x y
    induction x with
    | nil => simp [srcStringEscape]
    | cons c cs ih =>
        simp only [List.cons_append, srcStringEscape]
        rw [ih]
        simp only [List.append_assoc]
  refine ⟨rfl, concat_esc a b, by decide, by decide, by decide, by decide, by decide, by decide⟩

def srcStripUnderscores (s : Str) : Str :=
  s.filter (fun c => decide (c ≠ 95))

def srcBuildIdEql (a b : Bytes) : Bool := decide (a = b)

def srcBuildIdParse (decode : Str → ZRes Bytes) (text : Str) : ZRes Bytes :=
  match decode text with
  | ZRes.err message => ZRes.err message
  | ZRes.ok data =>
      if data.length = 20 then ZRes.ok data
      else ZRes.err (S "zigsrc: build id must be 20 bytes")

def srcBuildIdInitHex (decode : Str → ZRes Bytes) (text : Str) : ZRes Bytes :=
  srcBuildIdParse decode text

def srcParseFloatLit (parseFn : Str → ZRes Int) (text : Str) : ZRes Int :=
  parseFn (srcStripUnderscores text)

theorem zigsrcBuildIdAndFloat_laws (decode : Str → ZRes Bytes) (parseFn : Str → ZRes Int)
    (text a b : Str) (data : Bytes) (msg : Str) :
    (srcBuildIdEql a b = true ↔ a = b) ∧
    srcBuildIdEql a a = true ∧
    srcBuildIdInitHex decode text = srcBuildIdParse decode text ∧
    (decode text = ZRes.ok data → data.length = 20 →
      srcBuildIdParse decode text = ZRes.ok data) ∧
    (decode text = ZRes.ok data → data.length ≠ 20 →
      srcBuildIdParse decode text = ZRes.err (S "zigsrc: build id must be 20 bytes")) ∧
    (decode text = ZRes.err msg → srcBuildIdParse decode text = ZRes.err msg) ∧
    srcParseFloatLit parseFn text = parseFn (srcStripUnderscores text) ∧
    srcStripUnderscores [] = [] ∧
    srcStripUnderscores (S "1_000") = S "1000" ∧
    srcStripUnderscores (a ++ b) = srcStripUnderscores a ++ srcStripUnderscores b ∧
    (∀ c ∈ srcStripUnderscores text, c ≠ 95) := by
  refine ⟨?_, ?_, rfl, ?_, ?_, ?_, rfl, by decide, by decide, ?_, ?_⟩
  · unfold srcBuildIdEql; constructor <;> intro h
    · exact of_decide_eq_true h
    · exact decide_eq_true h
  · unfold srcBuildIdEql; exact decide_eq_true rfl
  · intro hd hlen
    unfold srcBuildIdParse
    rw [hd]
    dsimp only
    rw [ite_eq_left hlen]
  · intro hd hlen
    unfold srcBuildIdParse
    rw [hd]
    dsimp only
    have hne : ¬ (data.length = 20) := hlen
    rw [ite_eq_right hne]
  · intro hd
    unfold srcBuildIdParse
    rw [hd]
  · unfold srcStripUnderscores
    rw [List.filter_append]
  · intro c hc
    unfold srcStripUnderscores at hc
    have h := (List.mem_filter.mp hc).2
    exact of_decide_eq_true h

end XDesign.Stdlib.CompatZigMoreK
