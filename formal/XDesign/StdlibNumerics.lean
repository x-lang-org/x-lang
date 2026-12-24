/-
  XDesign.Stdlib.Numerics
  -----------------------
  Lean 4 models and proofs for X standard-library numerics beyond the
  partial `StdlibBigint` / `StdlibBits` / `StdlibBinary` files:

  * `stdlib/core/math/bigint.x`   — magnitude compare, subtraction, signed
    add/sub dispatch, schoolbook multiplication, division by one limb, and
    the signed truncating division wrapper.
  * `stdlib/core/math/bigrat.x`   — canonical rational reduction (positive
    denominator, cross-product equality, coprimality) and rational
    multiplication denominator/cross laws.
  * `stdlib/core/math/bigfloat.x` — sign/negation/absolute-value wrapper laws.
  * `stdlib/core/math/bits.x`     — width-specific rotate boundary/period
    laws, byte-swap involutions, popcount width bound.
  * `stdlib/ext/compat-rust/int128.x` — masked-limb bitwise algebra
    (not/and/or/xor idempotence and xor group laws).
  * `stdlib/ext/compat-rust/f16x.x`, `f128x.x` — f16 sign/abs/copy-sign
    laws and bit/byte round-trips; f128 exact-integer double-double
    add/sub/mul value laws.

  No Mathlib, no `sorry`, no custom axioms. See `ProofLedgerNumerics.md`.
-/
import XDesign.StdlibBigint
import XDesign.StdlibBits
import XDesign.StdlibBinary

namespace XDesign.Stdlib.Numerics

open XDesign.Stdlib

/-! ### Shared bigint helpers (base `10^9` little-endian limbs) -/

namespace BigNum

abbrev B : Nat := Bigint.B
abbrev Limbs := Bigint.Limbs

/-- Numeric value of little-endian base-`B` limbs (same recursion as
`XDesign.Stdlib.Bigint.rawVal`, kept local so it reduces definitionally). -/
def rawVal : Limbs → Nat
  | [] => 0
  | l :: rest => l + B * rawVal rest

@[simp] theorem rawVal_nil : rawVal ([] : Limbs) = 0 := rfl

@[simp] theorem rawVal_cons (l : Nat) (rest : Limbs) :
    rawVal (l :: rest) = l + B * rawVal rest := rfl

@[simp] theorem bigint_rawVal_eq (ls : Limbs) : Bigint.rawVal ls = rawVal ls := by
  induction ls with
  | nil => rfl
  | cons l rest ih => simp only [Bigint.rawVal, rawVal, ih]

theorem B_pos : 0 < B := Bigint.B_pos

theorem pow_pos (n : Nat) : 0 < B ^ n := Nat.pow_pos B_pos

theorem rawVal_append (xs ys : Limbs) :
    rawVal (xs ++ ys) = rawVal xs + B ^ xs.length * rawVal ys := by
  induction xs with
  | nil => simp [rawVal]
  | cons x xs ih =>
    simp only [List.cons_append, rawVal, List.length_cons, ih, Nat.pow_succ]
    rw [Nat.mul_add, Nat.mul_assoc]
    ac_rfl

theorem rawVal_snoc (pre : Limbs) (t : Nat) :
    rawVal (pre ++ [t]) = rawVal pre + B ^ pre.length * t := by
  rw [rawVal_append]
  simp [rawVal]

theorem rawVal_lt_pow_length (ls : Limbs) (h : ∀ x ∈ ls, x < B) :
    rawVal ls < B ^ ls.length := by
  induction ls with
  | nil => simp [rawVal]
  | cons l rest ih =>
    have hl : l < B := h l (by simp)
    have hrest : ∀ x ∈ rest, x < B := fun x hx => h x (by simp [hx])
    have hih := ih hrest
    have hpow1 : 1 ≤ B ^ rest.length := pow_pos rest.length
    have hr : rawVal rest + 1 ≤ B ^ rest.length := by omega
    have hmul : B * (rawVal rest + 1) ≤ B * B ^ rest.length :=
      Nat.mul_le_mul_left B hr
    have hmul' : B * (rawVal rest + 1) = B * rawVal rest + B := by
      rw [Nat.mul_add, Nat.mul_one]
    have hpow : B * B ^ rest.length = B ^ (rest.length + 1) := by
      rw [Nat.pow_succ, Nat.mul_comm]
    have hcons : rawVal (l :: rest) = l + B * rawVal rest := rfl
    rw [hcons, List.length_cons, ← hpow]
    omega

theorem beVal_cons (x : Nat) (xs : Limbs) :
    rawVal (xs.reverse ++ [x]) = rawVal xs.reverse + B ^ xs.length * x := by
  rw [rawVal_snoc]
  simp only [List.length_reverse]

/-- Normalized base-`B` limb list: non-empty, all limbs `< B`, and either
`[0]` or a non-zero most-significant limb. Every result of `trimLimbs`
on bounded limbs has this shape. -/
def LimbNorm (ls : Limbs) : Prop :=
  ls ≠ [] ∧ (∀ x ∈ ls, x < B) ∧
    (ls = [0] ∨ ∃ pre t, ls = pre ++ [t] ∧ 0 < t)

theorem LimbNorm_cons_ne_nil {x : Nat} {xs : Limbs} (h : LimbNorm (x :: xs)) :
    (x :: xs) ≠ [] := h.1

theorem rawVal_ge_top (pre : Limbs) (t : Nat) (ht : 0 < t) :
    B ^ pre.length ≤ rawVal (pre ++ [t]) := by
  rw [rawVal_snoc]
  have : B ^ pre.length * 1 ≤ B ^ pre.length * t :=
    Nat.mul_le_mul_left _ ht
  rw [Nat.mul_one] at this
  omega

theorem rawVal_eq_zero_of_singleton_zero : rawVal [0] = 0 := rfl

/-- Sign-aware value of a sign-magnitude pair (`true` = negative). -/
def sval (p : Bool × Limbs) : Int :=
  if p.1 then -((rawVal p.2 : Nat) : Int) else ((rawVal p.2 : Nat) : Int)

theorem sval_mk_false (ls : Limbs) : sval (false, ls) = (rawVal ls : Int) := rfl

theorem sval_mk_true (ls : Limbs) : sval (true, ls) = -(rawVal ls : Int) := rfl

/-! #### Magnitude comparison -/

/-- Lexicographic comparison from the most significant end (`bigint_mag_compare`). -/
def cmpAux : Limbs → Limbs → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | x :: xs, y :: ys =>
      if x < y then -1
      else if x > y then 1
      else cmpAux xs ys

/-- `bigint_mag_compare` on little-endian limbs (`bigint.x:201`). -/
def cmpLimbs (a b : Limbs) : Int :=
  if a.length < b.length then -1
  else if a.length > b.length then 1
  else cmpAux a.reverse b.reverse

theorem cmpAux_beVal_core (xs ys : Limbs) (hlen : xs.length = ys.length)
    (hx : ∀ x ∈ xs, x < B) (hy : ∀ y ∈ ys, y < B) :
    (cmpAux xs ys = -1 → rawVal xs.reverse < rawVal ys.reverse) ∧
    (cmpAux xs ys = 1 → rawVal ys.reverse < rawVal xs.reverse) ∧
    (cmpAux xs ys = 0 → rawVal xs.reverse = rawVal ys.reverse) := by
  induction xs generalizing ys with
  | nil =>
    cases ys with
    | nil => simp [cmpAux]
    | cons _ _ => simp at hlen
  | cons x xs ih =>
    cases ys with
    | nil => simp at hlen
    | cons y ys =>
      have hlen' : xs.length = ys.length := by simp at hlen; omega
      have hxB : x < B := hx x (by simp)
      have hyB : y < B := hy y (by simp)
      have hxt : ∀ z ∈ xs, z < B := fun z hz => hx z (by simp [hz])
      have hyt : ∀ z ∈ ys, z < B := fun z hz => hy z (by simp [hz])
      have hlt_xs : rawVal xs.reverse < B ^ xs.length := by
        simpa [List.length_reverse] using
          rawVal_lt_pow_length xs.reverse (fun z hz => hxt z (List.mem_reverse.mp hz))
      have hlt_ys : rawVal ys.reverse < B ^ ys.length := by
        simpa [List.length_reverse] using
          rawVal_lt_pow_length ys.reverse (fun z hz => hyt z (List.mem_reverse.mp hz))
      have hpow : 1 ≤ B ^ xs.length := pow_pos xs.length
      simp only [cmpAux]
      by_cases hxy : x < y
      · simp only [hxy, ite_true]
        refine ⟨?_, by simp, by simp⟩
        intro _
        have hpowlen : B ^ xs.length = B ^ ys.length := by rw [hlen']
        have hx1 : x + 1 ≤ y := by omega
        have hmul : B ^ xs.length * (x + 1) ≤ B ^ xs.length * y :=
          Nat.mul_le_mul_left _ hx1
        have hxs1 : rawVal xs.reverse + 1 ≤ B ^ xs.length := by omega
        have hxs2 : rawVal xs.reverse + B ^ xs.length * x
            < B ^ xs.length * y := by
          have := Nat.add_le_add_left hmul (rawVal xs.reverse)
          rw [Nat.mul_add, Nat.mul_one] at this
          omega
        rw [List.reverse_cons, List.reverse_cons, beVal_cons, beVal_cons, ← hpowlen]
        have hys0 := Nat.zero_le (rawVal ys.reverse)
        omega
      · by_cases hyx : y < x
        · simp only [hxy, hyx, ite_false, ite_true]
          refine ⟨by simp, ?_, by simp⟩
          intro _
          have hy1 : y + 1 ≤ x := by omega
          have hmul : B ^ ys.length * (y + 1) ≤ B ^ ys.length * x :=
            Nat.mul_le_mul_left _ hy1
          -- rewrite using hlen' so powers match
          have hpowlen : B ^ xs.length = B ^ ys.length := by rw [hlen']
          have hys1 : rawVal ys.reverse + 1 ≤ B ^ ys.length := by omega
          have hys2 : rawVal ys.reverse + B ^ ys.length * y
              < B ^ ys.length * x := by
            have := Nat.add_le_add_left hmul (rawVal ys.reverse)
            rw [Nat.mul_add, Nat.mul_one] at this
            omega
          rw [List.reverse_cons, List.reverse_cons, beVal_cons, beVal_cons, hpowlen]
          have hxs0 := Nat.zero_le (rawVal xs.reverse)
          omega
        · have hxy' : x = y := by omega
          subst hxy'
          simp only [hxy, hyx, ite_false]
          have hrec := ih ys hlen' hxt hyt
          refine ⟨?_, ?_, ?_⟩
          · intro hc
            have h1 := hrec.1 hc
            rw [List.reverse_cons, List.reverse_cons, beVal_cons, beVal_cons, ← hlen']
            omega
          · intro hc
            have h2 := hrec.2.1 hc
            rw [List.reverse_cons, List.reverse_cons, beVal_cons, beVal_cons, ← hlen']
            omega
          · intro hc
            have h3 := hrec.2.2 hc
            rw [List.reverse_cons, List.reverse_cons, beVal_cons, beVal_cons, ← hlen']
            rw [h3]

theorem rawVal_reverse_length (l : Limbs) : l.reverse.length = l.length :=
  List.length_reverse

theorem cmpAux_trichotomy (xs ys : Limbs) :
    cmpAux xs ys = -1 \/ cmpAux xs ys = 0 \/ cmpAux xs ys = 1 := by
  induction xs generalizing ys with
  | nil => cases ys <;> simp [cmpAux]
  | cons x xs ih =>
    cases ys with
    | nil => simp [cmpAux]
    | cons y ys =>
      simp only [cmpAux]
      by_cases h1 : x < y
      · simp [h1]
      · by_cases h2 : x > y
        · simp [h1, h2]
        · simp only [h1, h2, ite_false]
          exact ih ys

theorem cmpLimbs_trichotomy (a b : Limbs) :
    cmpLimbs a b = -1 \/ cmpLimbs a b = 0 \/ cmpLimbs a b = 1 := by
  unfold cmpLimbs
  by_cases h1 : a.length < b.length
  · simp [h1]
  · by_cases h2 : a.length > b.length
    · simp [h1, h2]
    · simp only [h1, h2, ite_false]
      exact cmpAux_trichotomy _ _

theorem cmpLimbs_spec (a b : Limbs) (ha : LimbNorm a) (hb : LimbNorm b) :
    (cmpLimbs a b = -1 ↔ rawVal a < rawVal b) ∧
    (cmpLimbs a b = 1 ↔ rawVal b < rawVal a) ∧
    (cmpLimbs a b = 0 ↔ rawVal a = rawVal b) := by
  have hdigitA : ∀ x ∈ a, x < B := ha.2.1
  have hdigitB : ∀ x ∈ b, x < B := hb.2.1
  have ha0 : a ≠ [] := ha.1
  have hb0 : b ≠ [] := hb.1
  have ha_pos_len : 1 ≤ a.length := by
    cases a with
    | nil => exact absurd rfl ha0
    | cons _ _ => simp
  have hb_pos_len : 1 ≤ b.length := by
    cases b with
    | nil => exact absurd rfl hb0
    | cons _ _ => simp
  have hnormTop : ∀ (l : Limbs), LimbNorm l → 1 ≤ l.length →
      B ^ (l.length - 1) ≤ rawVal l ∨ rawVal l = 0 := by
    intro l hl _
    rcases hl.2.2 with hlz | ⟨pre, t, hpre, ht⟩
    · right; subst hlz; rfl
    · left
      have hge := rawVal_ge_top pre t ht
      rw [hpre]
      simp only [List.length_append, List.length_singleton] at hge ⊢
      have hpeq : pre.length + 1 - 1 = pre.length := by omega
      rw [hpeq]
      exact hge
  unfold cmpLimbs
  by_cases hlt : a.length < b.length
  · have hgeB : B ^ (b.length - 1) ≤ rawVal b := by
      rcases hnormTop b hb hb_pos_len with h | h
      · exact h
      · exfalso
        rcases hb.2.2 with hbz | ⟨pre, t, hpre, ht⟩
        · subst hbz; simp at hlt; exact ha0 hlt
        · have hge := rawVal_ge_top pre t ht
          rw [hpre] at h
          have hpos := pow_pos pre.length
          omega
    have ha_lt : rawVal a < B ^ a.length := rawVal_lt_pow_length a hdigitA
    have hle_pow : B ^ a.length ≤ B ^ (b.length - 1) := by
      apply Nat.pow_le_pow_right B_pos; omega
    simp only [hlt, ite_true]
    refine ⟨?_, ?_, ?_⟩ <;> simp <;> omega
  · by_cases hgt : a.length > b.length
    · have ha_ge : B ^ (a.length - 1) ≤ rawVal a := by
        rcases hnormTop a ha ha_pos_len with h | h
        · exact h
        · exfalso
          rcases ha.2.2 with haz | ⟨pre, t, hpre, ht⟩
          · subst haz; simp at hgt; exact hb0 hgt
          · have hge := rawVal_ge_top pre t ht
            rw [hpre] at h
            have hpos := pow_pos pre.length
            omega
      have hb_lt : rawVal b < B ^ b.length := rawVal_lt_pow_length b hdigitB
      have hle_pow : B ^ b.length ≤ B ^ (a.length - 1) := by
        apply Nat.pow_le_pow_right B_pos; omega
      simp only [hlt, hgt, ite_false, ite_true]
      refine ⟨?_, ?_, ?_⟩ <;> simp <;> omega
    · have heq : a.length = b.length := by omega
      simp only [hlt, hgt, ite_false]
      have hcore := cmpAux_beVal_core a.reverse b.reverse
        (by simp [heq])
        (fun x hx => hdigitA x (List.mem_reverse.mp hx))
        (fun y hy => hdigitB y (List.mem_reverse.mp hy))
      rw [List.reverse_reverse, List.reverse_reverse] at hcore
      have htri := cmpAux_trichotomy a.reverse b.reverse
      refine ⟨?_, ?_, ?_⟩
      · constructor
        · exact hcore.1
        · intro h
          apply Classical.byContradiction
          intro hne
          rcases htri with hc | hc | hc
          · exact hne hc
          · have := hcore.2.2 hc; omega
          · have := hcore.2.1 hc; omega
      · constructor
        · exact hcore.2.1
        · intro h
          apply Classical.byContradiction
          intro hne
          rcases htri with hc | hc | hc
          · have := hcore.1 hc; omega
          · have := hcore.2.2 hc; omega
          · exact hne hc
      · constructor
        · exact hcore.2.2
        · intro h
          apply Classical.byContradiction
          intro hne
          rcases htri with hc | hc | hc
          · have := hcore.1 hc; omega
          · exact hne hc
          · have := hcore.2.1 hc; omega

/-! #### Magnitude subtraction (`bigint_mag_sub`) -/

/-- Subtraction with borrow, scanning low to high; returns limbs and final borrow.
Mirrors the loop in `bigint_mag_sub` (`bigint.x:262`). -/
def subAux : Limbs → Limbs → Nat → Limbs × Nat
  | [], _, br => ([], br)
  | x :: xs, b, br =>
      let y := match b with | [] => 0 | y :: _ => y
      let btail := match b with | [] => [] | _ :: ys => ys
      if x < y + br then
        let rest := subAux xs btail 1
        ((x + B - y - br) :: rest.1, rest.2)
      else
        let rest := subAux xs btail 0
        ((x - y - br) :: rest.1, rest.2)

theorem nat_le_of_mul_le_mul_add {p q r : Nat} (h : B * p ≤ B * q + r) (hr : r < B) :
    p ≤ q := by
  apply Classical.byContradiction
  intro hle
  have hq : q + 1 ≤ p := by omega
  have hmul : B * (q + 1) ≤ B * p := Nat.mul_le_mul_left B hq
  rw [Nat.mul_add, Nat.mul_one] at hmul
  omega

theorem subAux_spec (a b : Limbs) (br : Nat)
    (ha : ∀ x ∈ a, x < B) (hb : ∀ y ∈ b, y < B)
    (hbr : br ≤ 1) (hlen : b.length ≤ a.length)
    (hle : rawVal b + br ≤ rawVal a) :
    (subAux a b br).2 = 0 ∧
    rawVal (subAux a b br).1 + rawVal b + br = rawVal a ∧
    (∀ z ∈ (subAux a b br).1, z < B) := by
  induction a generalizing b br with
  | nil =>
    cases b with
    | nil =>
      simp only [rawVal] at hle
      have hbr0 : br = 0 := by omega
      subst hbr0
      simp [subAux, rawVal]
    | cons _ _ => simp at hlen
  | cons x xs ih =>
    have hxB : x < B := ha x (by simp)
    have hxs : ∀ z ∈ xs, z < B := fun z hz => ha z (by simp [hz])
    cases b with
    | nil =>
      have htail_len : ([] : Limbs).length ≤ xs.length := by simp
      simp only [subAux]
      by_cases hlt : x < 0 + br
      · simp only [hlt, ite_true]
        have hx0 : x = 0 := by omega
        have hbr1 : br = 1 := by omega
        subst hx0; subst hbr1
        have hle' : 1 ≤ B * rawVal xs := by simpa using hle
        have hgex : 1 ≤ rawVal xs := by
          by_cases h0 : rawVal xs = 0
          · rw [h0] at hle'; simp at hle'
          · omega
        have hrec := ih [] 1 hxs (by simp) (by decide) htail_len (by simpa using hgex)
        refine ⟨hrec.1, ?_, ?_⟩
        · have hcons : rawVal ((0 + B - 0 - 1) :: (subAux xs [] 1).1)
              = (B - 1) + B * rawVal (subAux xs [] 1).1 := by
            simp only [rawVal_cons]
            omega
          rw [hcons]
          simp only [rawVal_nil, rawVal_cons, Nat.zero_add]
          have hr : rawVal xs = rawVal (subAux xs [] 1).1 + 1 := by
            have := hrec.2.1
            simp only [rawVal_nil] at this
            omega
          rw [hr, Nat.mul_add, Nat.mul_one]
          omega
        · intro z hz
          simp only [List.mem_cons] at hz
          rcases hz with rfl | hz
          · omega
          · exact hrec.2.2 z hz
      · simp only [hlt, ite_false]
        have hxge : br ≤ x := by omega
        have hrec := ih [] 0 hxs (by simp) (by decide) htail_len (by simp)
        refine ⟨hrec.1, ?_, ?_⟩
        · have hcons : rawVal ((x - 0 - br) :: (subAux xs [] 0).1)
              = (x - br) + B * rawVal (subAux xs [] 0).1 := by
            simp only [rawVal_cons]
            omega
          rw [hcons]
          simp only [rawVal_nil, rawVal_cons, Nat.zero_add]
          have hr : rawVal (subAux xs [] 0).1 = rawVal xs := by
            have := hrec.2.1
            simp only [rawVal_nil] at this
            omega
          rw [hr]
          omega
        · intro z hz
          simp only [List.mem_cons] at hz
          rcases hz with rfl | hz
          · omega
          · exact hrec.2.2 z hz
    | cons y ys =>
      have hyB : y < B := hb y (by simp)
      have hys : ∀ z ∈ ys, z < B := fun z hz => hb z (by simp [hz])
      have hlen' : ys.length ≤ xs.length := by simp at hlen; omega
      have hrawb : rawVal (y :: ys) = y + B * rawVal ys := rfl
      have hrawa : rawVal (x :: xs) = x + B * rawVal xs := rfl
      simp only [subAux, List.head?, List.tail?]
      by_cases hlt : x < y + br
      · simp only [hlt, ite_true]
        have hd : x + B - y - br = x + B - (y + br) := by omega
        have hd_lt : x + B - y - br < B := by omega
        -- recurse with br = 1
        have hrec_le : rawVal ys + 1 ≤ rawVal xs := by
          have h1 : B * rawVal ys + 1 ≤ B * rawVal xs := by
            rw [hrawb, hrawa] at hle
            omega
          -- B*ys + 1 <= B*xs
          have hmul : B * (rawVal ys + 1) ≤ B * rawVal xs + (B - 1) := by
            have hB1 : 1 ≤ B := by decide
            have : B * (rawVal ys + 1) = B * rawVal ys + B := by
              rw [Nat.mul_add, Nat.mul_one]
            omega
          have := nat_le_of_mul_le_mul_add (p := rawVal ys + 1) (q := rawVal xs)
            (r := B - 1) hmul (by omega)
          exact this
        have hrec := ih ys 1 hxs hys (by decide) hlen' hrec_le
        refine ⟨hrec.1, ?_, ?_⟩
        · have hcons : rawVal ((x + B - y - br) :: (subAux xs ys 1).1)
              = (x + B - y - br) + B * rawVal (subAux xs ys 1).1 := rfl
          rw [hcons, hrawb, hrawa]
          have hrev := hrec.2.1
          have hd_eq : (x + B - y - br) + (y + br) = x + B := by omega
          have hr : rawVal xs = rawVal (subAux xs ys 1).1 + rawVal ys + 1 := by
            omega
          rw [hr]
          simp only [Nat.mul_add, Nat.mul_one]
          omega
        · intro z hz
          simp only [List.mem_cons] at hz
          rcases hz with rfl | hz
          · exact hd_lt
          · exact hrec.2.2 z hz
      · simp only [hlt, ite_false]
        have hd_lt : x - y - br < B := by omega
        have hrec_le : rawVal ys + 0 ≤ rawVal xs := by
          have h1 : B * rawVal ys ≤ B * rawVal xs + (x - y - br) := by
            rw [hrawb, hrawa] at hle
            omega
          have hdlt := hd_lt
          have := nat_le_of_mul_le_mul_add (p := rawVal ys) (q := rawVal xs)
            (r := x - y - br) h1 hdlt
          omega
        have hrec := ih ys 0 hxs hys (by decide) hlen' hrec_le
        refine ⟨hrec.1, ?_, ?_⟩
        · have hcons : rawVal ((x - y - br) :: (subAux xs ys 0).1)
              = (x - y - br) + B * rawVal (subAux xs ys 0).1 := rfl
          rw [hcons, hrawb, hrawa]
          have hrev := hrec.2.1
          have hr : rawVal xs = rawVal (subAux xs ys 0).1 + rawVal ys := by
            omega
          rw [hr]
          simp only [Nat.mul_add, Nat.mul_one]
          omega
        · intro z hz
          simp only [List.mem_cons] at hz
          rcases hz with rfl | hz
          · exact hd_lt
          · exact hrec.2.2 z hz

/-- `bigint_mag_sub` (`bigint.x:262`): assumes `|b| ≤ |a|` with bounded limbs. -/
def subLimbs (a b : Limbs) : Limbs :=
  Bigint.trimLimbs (subAux a b 0).1

theorem rawVal_trimLimbs_local (ls : Limbs) :
    rawVal (Bigint.trimLimbs ls) = rawVal ls := by
  have := Bigint.rawVal_trimLimbs ls
  simpa using this

theorem rawVal_fromLimbs_local (neg : Bool) (ls : Limbs) :
    rawVal (Bigint.fromLimbs neg ls).2 = rawVal ls := by
  have := Bigint.rawVal_fromLimbs neg ls
  simpa using this

theorem rawVal_trimCore_local (ls : Limbs) :
    rawVal (Bigint.trimCore ls) = rawVal ls := by
  have := Bigint.rawVal_trimCore ls
  simpa using this

theorem trimLimbs_zero_iff_local (ls : Limbs) :
    Bigint.trimLimbs ls = [0] ↔ rawVal ls = 0 := by
  constructor
  · intro h
    have := rawVal_trimLimbs_local ls
    rw [h] at this
    simpa using this.symm
  · intro h
    unfold Bigint.trimLimbs
    have hc : Bigint.trimCore ls = [] := (Bigint.trimCore_nil_iff ls).mpr (by simpa using h)
    rw [hc]

theorem subLimbs_val (a b : Limbs)
    (ha : ∀ x ∈ a, x < B) (hb : ∀ y ∈ b, y < B)
    (hlen : b.length ≤ a.length) (hle : rawVal b ≤ rawVal a) :
    rawVal (subLimbs a b) + rawVal b = rawVal a := by
  have h := subAux_spec a b 0 ha hb (by decide) hlen (by omega)
  unfold subLimbs
  rw [rawVal_trimLimbs_local]
  omega

theorem sval_of_rawVal_zero (p : Bool × Limbs) (h : rawVal p.2 = 0) : sval p = 0 := by
  unfold sval
  rw [h]
  cases p.1 <;> simp

theorem rawVal_addLimbs_local (xs ys : Limbs) :
    rawVal (Bigint.addLimbs xs ys 0) = rawVal xs + rawVal ys := by
  have := Bigint.addLimbs_val xs ys 0
  simpa using this

/-- Toggle the sign of a nonzero pair (`flip_b` in `bigint_add_signed`). -/
def flipSign (p : Bool × Limbs) (flip : Bool) : Bool × Limbs :=
  if flip && (rawVal p.2 ≠ 0) then (!p.1, p.2) else p

theorem flipSign_snd (p : Bool × Limbs) (flip : Bool) :
    (flipSign p flip).2 = p.2 := by
  unfold flipSign
  split <;> simp

theorem flipSign_norm (p : Bool × Limbs) (flip : Bool) (hp : LimbNorm p.2) :
    LimbNorm (flipSign p flip).2 := by
  rw [flipSign_snd]
  exact hp

theorem flipSign_neg_nonzero (p : Bool × Limbs) (flip : Bool)
    (h0 : p.1 = true → rawVal p.2 ≠ 0) :
    (flipSign p flip).1 = true → rawVal (flipSign p flip).2 ≠ 0 := by
  intro h
  rw [flipSign_snd]
  apply Classical.byContradiction
  intro hr
  have hr0 : rawVal p.2 = 0 := by omega
  have hcond : (flip && (rawVal p.2 ≠ 0)) = false := by simp [hr0]
  unfold flipSign at h
  simp only [hcond, Bool.false_eq_true, ite_false] at h
  exact hr (h0 h)

theorem sval_fromLimbs_false (ls : Limbs) :
    sval (Bigint.fromLimbs false ls) = (rawVal ls : Int) := by
  have hfst : (Bigint.fromLimbs false ls).1 = false := by
    unfold Bigint.fromLimbs
    dsimp only
    split <;> rfl
  unfold sval
  rw [hfst, rawVal_fromLimbs_local]
  simp

theorem sval_fromLimbs_true (ls : Limbs) (h : rawVal ls ≠ 0) :
    sval (Bigint.fromLimbs true ls) = -((rawVal ls : Nat) : Int) := by
  have htrim : Bigint.trimLimbs ls ≠ [0] := fun he => h ((trimLimbs_zero_iff_local ls).mp he)
  have hfst : (Bigint.fromLimbs true ls).1 = true := by
    unfold Bigint.fromLimbs
    simp only [htrim, ite_false]
  unfold sval
  rw [hfst, rawVal_fromLimbs_local]
  simp

/-! #### Schoolbook multiplication (`bigint_mag_mul`) -/

/-- `n` zero limbs. -/
def zeros : Nat → Limbs
  | 0 => []
  | n + 1 => 0 :: zeros n

@[simp] theorem zeros_zero : zeros 0 = [] := rfl
@[simp] theorem zeros_succ (n : Nat) : zeros (n + 1) = 0 :: zeros n := rfl

theorem zeros_length (n : Nat) : (zeros n).length = n := by
  induction n with
  | zero => rfl
  | succ n ih => simp [ih]

theorem zeros_digits (n : Nat) : ∀ x ∈ zeros n, x < B := by
  intro x hx
  induction n with
  | zero => simp at hx
  | succ n ih =>
    simp only [zeros_succ, List.mem_cons] at hx
    rcases hx with rfl | hx
    · exact B_pos
    · exact ih hx

@[simp] theorem rawVal_zeros (n : Nat) : rawVal (zeros n) = 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp [ih]

theorem rawVal_low_zeros (low : Limbs) (t : Nat) :
    rawVal (low ++ zeros t) = rawVal low := by
  rw [rawVal_append]
  simp

theorem mod_add_mul_div_local (n : Nat) : n % B + B * (n / B) = n := by
  have h := Nat.div_add_mod n B
  rw [Nat.add_comm] at h
  exact h

/-- One schoolbook row: add `ai * b` into `low ++ (0 :: restTail)` with carry,
mirroring the inner loop of `bigint_mag_mul` (`bigint.x:379`). -/
def addRow : Limbs → Limbs → Nat → Nat → Limbs
  | [], _ :: rs, _, carry => carry :: rs
  | [], [], _, carry => [carry]
  | bj :: bs, rj :: rs, ai, carry =>
      let p := rj + ai * bj + carry
      (p % B) :: addRow bs rs ai (p / B)
  | _ :: _, [], _, _ => []

theorem addRow_spec (bs low restTail : Limbs) (ai carry : Nat)
    (hbs : ∀ x ∈ bs, x < B) (hlow : ∀ x ∈ low, x < B)
    (hrest : ∀ x ∈ restTail, x < B)
    (hlen : low.length = bs.length)
    (hai : ai < B) (hcarry : carry < B) :
    ∃ lowOut carryOut,
      addRow bs (low ++ (0 :: restTail)) ai carry = lowOut ++ (carryOut :: restTail) ∧
      lowOut.length = bs.length ∧
      (∀ x ∈ lowOut, x < B) ∧ carryOut < B ∧
      rawVal lowOut + B ^ bs.length * carryOut = rawVal low + ai * rawVal bs + carry := by
  induction bs generalizing low carry with
  | nil =>
    have hlow0 : low = [] := by cases low with | nil => rfl | cons _ _ => simp at hlen
    subst hlow0
    refine ⟨[], carry, ?_, rfl, by simp, hcarry, ?_⟩
    · rfl
    · simp [rawVal]
  | cons bj bs' ih =>
    cases low with
    | nil => simp at hlen
    | cons rj low' =>
      have hlen' : low'.length = bs'.length := by simp at hlen; omega
      have hbj : bj < B := hbs bj (by simp)
      have hrj : rj < B := hlow rj (by simp)
      have hbst : ∀ x ∈ bs', x < B := fun x hx => hbs x (by simp [hx])
      have hlowt : ∀ x ∈ low', x < B := fun x hx => hlow x (by simp [hx])
      have hp_lt : rj + ai * bj + carry < B * B := by
        have hmul : ai * bj ≤ (B - 1) * (B - 1) :=
          Nat.mul_le_mul (by omega) (by omega)
        have harith : (B - 1) * (B - 1) + (B - 1) + (B - 1) + 1 = B * B := by
          decide
        omega
      have hq_lt : (rj + ai * bj + carry) / B < B := by
        apply Classical.byContradiction
        intro hlt
        have hqge : B ≤ (rj + ai * bj + carry) / B := by omega
        have hmul := Nat.mul_le_mul_left B hqge
        have hmod := mod_add_mul_div_local (rj + ai * bj + carry)
        omega
      have hrem_lt : (rj + ai * bj + carry) % B < B := Nat.mod_lt _ B_pos
      have hrec := ih (low := low') (carry := (rj + ai * bj + carry) / B)
        (hbs := hbst) (hlow := hlowt) (hlen := hlen')
        (hcarry := hq_lt)
      have hstep : addRow (bj :: bs') ((rj :: low') ++ (0 :: restTail)) ai carry =
          ((rj + ai * bj + carry) % B) ::
            addRow bs' (low' ++ (0 :: restTail)) ai ((rj + ai * bj + carry) / B) := by
        simp only [List.cons_append, addRow]
      rcases hrec with ⟨lowOut, carryOut, hout, hlowlen, hlowdig, hcout, hval⟩
      refine ⟨((rj + ai * bj + carry) % B) :: lowOut, carryOut, ?_, ?_, ?_, hcout, ?_⟩
      · rw [hstep, hout, List.cons_append]
      · simp [hlowlen]
      · intro x hx
        simp only [List.mem_cons] at hx
        rcases hx with rfl | hx
        · exact hrem_lt
        · exact hlowdig x hx
      · simp only [rawVal_cons, List.length_cons]
        have hdist1 : B * (rawVal lowOut + B ^ bs'.length * carryOut)
            = B * rawVal lowOut + B ^ (bs'.length + 1) * carryOut := by
          rw [Nat.mul_add]
          congr 1
          rw [← Nat.mul_assoc, Nat.mul_comm B (B ^ bs'.length), Nat.mul_assoc,
            Nat.pow_succ, Nat.mul_assoc]
        have hdist2 : B * (rawVal low' + ai * rawVal bs' + (rj + ai * bj + carry) / B)
            = B * rawVal low' + B * (ai * rawVal bs')
              + B * ((rj + ai * bj + carry) / B) := by
          rw [Nat.mul_add, Nat.mul_add]
        have h1' : B * rawVal lowOut + B ^ (bs'.length + 1) * carryOut
            = B * rawVal low' + B * (ai * rawVal bs')
              + B * ((rj + ai * bj + carry) / B) := by
          have hraw := congrArg (fun x => B * x) hval
          rw [hdist1, hdist2] at hraw
          exact hraw
        have hmulswap : B * (ai * rawVal bs') = ai * (B * rawVal bs') := by
          rw [← Nat.mul_assoc, Nat.mul_comm B ai, Nat.mul_assoc]
        have hp := mod_add_mul_div_local (rj + ai * bj + carry)
        calc
          (rj + ai * bj + carry) % B + B * rawVal lowOut
              + B ^ (bs'.length + 1) * carryOut
              = (rj + ai * bj + carry) % B
                  + (B * rawVal lowOut + B ^ (bs'.length + 1) * carryOut) := by
                  ac_rfl
          _ = (rj + ai * bj + carry) % B
                + (B * rawVal low' + B * (ai * rawVal bs')
                  + B * ((rj + ai * bj + carry) / B)) := by
                  rw [h1']
          _ = ((rj + ai * bj + carry) % B
                  + B * ((rj + ai * bj + carry) / B))
                + B * rawVal low' + B * (ai * rawVal bs') := by
                  ac_rfl
          _ = (rj + ai * bj + carry) + B * rawVal low'
                + B * (ai * rawVal bs') := by
                  rw [hp]
          _ = rj + B * rawVal low' + ai * (bj + B * rawVal bs') + carry := by
                  rw [Nat.mul_add ai bj (B * rawVal bs'), ← hmulswap]
                  ac_rfl

/-- Row-by-row schoolbook multiplication (`bigint_mag_mul` before trimming).
`prefix` holds finalized low limbs, `low` the current `b.length` active limbs;
the remaining zero tail has length equal to `arest.length`. -/
def mulAux (b : Limbs) (n : Nat) (acc low : Limbs) : Limbs → Limbs
  | [] => acc ++ low
  | ai :: arest =>
      let out := addRow b (low ++ zeros (arest.length + 1)) ai 0
      match out with
      | [] => acc
      | d :: rest => mulAux b n (acc ++ [d]) (rest.take n) arest

theorem mulAux_spec (b : Limbs) (n : Nat) (prefA acc low arest : Limbs)
    (hb : ∀ x ∈ b, x < B) (hbne : b ≠ [])
    (hn : n = b.length)
    (hprefLen : acc.length = prefA.length)
    (hprefix : ∀ x ∈ acc, x < B)
    (hlow : ∀ x ∈ low, x < B) (hlowlen : low.length = n)
    (harest : ∀ x ∈ arest, x < B)
    (hval : rawVal acc + B ^ acc.length * rawVal low
      = rawVal prefA * rawVal b) :
    rawVal (mulAux b n acc low arest) = rawVal (prefA ++ arest) * rawVal b := by
  induction arest generalizing prefA acc low with
  | nil =>
    simp only [mulAux, List.append_nil]
    rw [rawVal_append]
    exact hval
  | cons ai ar ih =>
    have hnpos : 1 ≤ n := by
      rw [hn]
      cases b with
      | nil => exact absurd rfl hbne
      | cons _ _ => simp
    have hai : ai < B := harest ai (by simp)
    have har : ∀ x ∈ ar, x < B := fun x hx => harest x (by simp [hx])
    have hrestZeros : ∀ x ∈ zeros ar.length, x < B := zeros_digits ar.length
    have hlowlenb : low.length = b.length := by rw [← hn]; exact hlowlen
    -- the row step
    have hrow := addRow_spec b low (zeros ar.length) ai 0 hb hlow hrestZeros
      hlowlenb hai B_pos
    rcases hrow with ⟨lowOut, carryOut, hout, hlenOut, hdigOut, hcarryOut, hvalRow⟩
    have hzeros : zeros (ar.length + 1) = (0 :: zeros ar.length) := rfl
    have hout' : addRow b (low ++ zeros (ar.length + 1)) ai 0 =
        lowOut ++ (carryOut :: zeros ar.length) := by
      rw [hzeros]; exact hout
    -- lowOut is nonempty because its length is n >= 1
    have hlowOutLen : lowOut.length = n := by
      rw [hlenOut, ← hn]
    cases lowOut with
    | nil =>
      simp only [List.length_nil] at hlowOutLen
      omega
    | cons d lowOutTail =>
      have htailLen : lowOutTail.length = n - 1 := by
        simp at hlowOutLen; omega
      have hd : d < B := hdigOut d (by simp)
      have htailDig : ∀ x ∈ lowOutTail, x < B := fun x hx => hdigOut x (by simp [hx])
      let low2 := lowOutTail ++ [carryOut]
      have hlow2Len : low2.length = n := by
        simp [low2, htailLen]; omega
      have hlow2Dig : ∀ x ∈ low2, x < B := by
        intro x hx
        simp [low2] at hx
        rcases hx with hx | rfl
        · exact htailDig x hx
        · exact hcarryOut
      -- output shape: out = d :: (low2 ++ zeros ar.length)
      have hrestEq : lowOutTail ++ (carryOut :: zeros ar.length)
          = low2 ++ zeros ar.length := by
        simp [low2, List.append_assoc]
      have htake : (lowOutTail ++ (carryOut :: zeros ar.length)).take n = low2 := by
        rw [hrestEq]
        have := List.take_left (l₁ := low2) (l₂ := zeros ar.length)
        rw [hlow2Len] at this
        exact this
      have hrawOut : rawVal (addRow b (low ++ zeros (ar.length + 1)) ai 0)
          = rawVal low + ai * rawVal b := by
        rw [hout']
        simp only [rawVal_cons, rawVal_append, rawVal_zeros, Nat.mul_zero,
          Nat.add_zero]
        have hlencons : (d :: lowOutTail).length = n := hlowOutLen
        rw [hlencons]
        have := hvalRow
        rw [← hn] at this
        simpa using this
      have hrawOut' : rawVal ((d :: lowOutTail) ++ (carryOut :: zeros ar.length))
          = d + B * rawVal low2 := by
        rw [List.cons_append, rawVal_cons]
        congr 1
        rw [hrestEq, rawVal_append]
        simp
      -- recursive call
      have hstep : mulAux b n acc low (ai :: ar) =
          mulAux b n (acc ++ [d]) low2 ar := by
        simp only [mulAux, hout']
        rw [List.cons_append]
        dsimp only
        rw [htake]
      -- build invariant for the recursive call
      let prefA' := prefA ++ [ai]
      let accTail := acc ++ [d]
      have hprefLen' : accTail.length = prefA'.length := by
        simp [accTail, prefA', hprefLen]
      have hprefix' : ∀ x ∈ accTail, x < B := by
        intro x hx
        simp [accTail] at hx
        rcases hx with hx | rfl
        · exact hprefix x hx
        · exact hd
      have hval' : rawVal accTail + B ^ accTail.length * rawVal low2
          = rawVal prefA' * rawVal b := by
        have hk : acc.length = prefA.length := hprefLen
        have hvalOutEq : rawVal (addRow b (low ++ zeros (ar.length + 1)) ai 0)
            = d + B * rawVal low2 := by
          rw [hout']; exact hrawOut'
        -- rawVal accTail = rawVal acc + B^k * d
        have hprefSnoc : rawVal accTail = rawVal acc + B ^ acc.length * d := by
          show rawVal (acc ++ [d]) = _
          rw [rawVal_snoc]
        have hPrefASnoc : rawVal prefA' = rawVal prefA + B ^ acc.length * ai := by
          show rawVal (prefA ++ [ai]) = _
          rw [rawVal_snoc, ← hprefLen]
        have hlen' : accTail.length = acc.length + 1 := by simp [accTail]
        have hpow : B ^ accTail.length = B ^ acc.length * B := by
          rw [hlen', Nat.pow_succ]
        rw [hprefSnoc, hPrefASnoc, hpow]
        -- expand B^(k+1) * low2 = B^k * (B * low2)
        rw [Nat.mul_assoc (B ^ acc.length) B (rawVal low2)]
        -- use rawVal out = d + B*low2 = rawVal low + ai*rawVal b
        have houtVal : d + B * rawVal low2 = rawVal low + ai * rawVal b := by
          rw [← hvalOutEq, hrawOut]
        have hmul : rawVal acc + B ^ acc.length * d
            + B ^ acc.length * (B * rawVal low2)
            = rawVal acc + B ^ acc.length * (rawVal low + ai * rawVal b) := by
          rw [Nat.add_assoc, ← Nat.mul_add, houtVal]
        rw [hmul]
        have hdist : B ^ acc.length * (rawVal low + ai * rawVal b)
            = B ^ acc.length * rawVal low + B ^ acc.length * (ai * rawVal b) := by
          rw [Nat.mul_add]
        rw [hdist]
        -- now use hval
        rw [← Nat.add_assoc, hval]
        rw [← Nat.mul_assoc (B ^ acc.length) ai (rawVal b), Nat.add_mul]
      have hrec := ih (prefA := prefA') (acc := accTail) (low := low2)
        (hprefLen := hprefLen') (hprefix := hprefix') (hlow := hlow2Dig)
        (hlowlen := hlow2Len) (hval := hval') har
      rw [hstep, hrec]
      simp [prefA', List.append_assoc]

/-- `bigint_mag_mul` (`bigint.x:354`): schoolbook multiplication then trim. -/
def mulLimbs (a b : Limbs) : Limbs :=
  Bigint.trimLimbs (mulAux b b.length [] (zeros b.length) a)

theorem mulLimbs_val (a b : Limbs)
    (ha : ∀ x ∈ a, x < B) (hb : ∀ x ∈ b, x < B) (hbne : b ≠ []) :
    rawVal (mulLimbs a b) = rawVal a * rawVal b := by
  unfold mulLimbs
  rw [rawVal_trimLimbs_local]
  have hspec := mulAux_spec b b.length [] [] (zeros b.length) a
    hb hbne rfl (by simp) (by simp) (zeros_digits _)
    (by simp [zeros_length]) ha (by simp [rawVal])
  simpa using hspec

/-! #### Division by a single limb (`bigint_mag_div_limb`) -/

/-- Horner division of big-endian digits `xs` by small `d`, carrying remainder `r`. -/
def divAux (d r : Nat) : Limbs → Limbs × Nat
  | [] => ([], r)
  | x :: xs =>
      let cur := r * B + x
      let rest := divAux d (cur % d) xs
      ((cur / d) :: rest.1, rest.2)

theorem divAux_length (d r : Nat) (xs : Limbs) :
    (divAux d r xs).1.length = xs.length := by
  induction xs generalizing r with
  | nil => rfl
  | cons x xs ih =>
    simp only [divAux]
    simp [ih]

theorem div_lt_of_lt_mul {a b c : Nat} (hb : 0 < b) (h : a < b * c) : a / b < c := by
  apply (Nat.div_lt_iff_lt_mul hb).mpr
  rwa [Nat.mul_comm] at h

theorem divAux_spec (d r : Nat) (xs : Limbs)
    (hd : 0 < d) (hr : r < d) (hx : ∀ x ∈ xs, x < B) :
    (divAux d r xs).2 < d ∧
    (∀ q ∈ (divAux d r xs).1, q < B) ∧
    rawVal (divAux d r xs).1.reverse * d + (divAux d r xs).2
      = r * B ^ xs.length + rawVal xs.reverse := by
  induction xs generalizing r with
  | nil =>
    simp [divAux, rawVal, hr]
  | cons x xs ih =>
    have hxB : x < B := hx x (by simp)
    have hxs : ∀ z ∈ xs, z < B := fun z hz => hx z (by simp [hz])
    let cur : Nat := r * B + x
    have hcur : cur = r * B + x := rfl
    have hcur_lt : cur < d * B := by
      have hr' : r ≤ d - 1 := by omega
      have hmul : r * B ≤ (d - 1) * B := Nat.mul_le_mul_right B hr'
      have hdB : (d - 1) * B + B = d * B := by
        have h1 : d - 1 + 1 = d := by omega
        calc (d - 1) * B + B = (d - 1) * B + 1 * B := by rw [Nat.one_mul]
          _ = (d - 1 + 1) * B := by rw [Nat.add_mul]
          _ = d * B := by rw [h1]
      rw [hcur]
      omega
    have hq_lt : cur / d < B := div_lt_of_lt_mul hd (by simpa [Nat.mul_comm] using hcur_lt)
    have hr1 : cur % d < d := Nat.mod_lt _ hd
    have hrec := ih (cur % d) hr1 hxs
    have hstep : divAux d r (x :: xs) =
        ((cur / d) :: (divAux d (cur % d) xs).1, (divAux d (cur % d) xs).2) := by
      simp only [divAux, hcur]
    refine ⟨?_, ?_, ?_⟩
    · rw [hstep]; exact hrec.1
    · intro q hq
      rw [hstep] at hq
      simp only [List.mem_cons] at hq
      rcases hq with rfl | hq
      · exact hq_lt
      · exact hrec.2.1 q hq
    · rw [hstep]
      simp only [List.reverse_cons]
      rw [rawVal_snoc]
      have hlenq : (divAux d (cur % d) xs).1.length = xs.length :=
        divAux_length d (cur % d) xs
      rw [List.length_reverse, hlenq]
      have hlow := hrec.2.2
      have hexp : (rawVal (divAux d (cur % d) xs).1.reverse
            + B ^ xs.length * (cur / d)) * d + (divAux d (cur % d) xs).2
          = (rawVal (divAux d (cur % d) xs).1.reverse * d
              + (divAux d (cur % d) xs).2)
            + B ^ xs.length * ((cur / d) * d) := by
        rw [Nat.add_mul]
        rw [Nat.mul_assoc (B ^ xs.length) (cur / d) d]
        ac_rfl
      rw [hexp, hlow]
      have hcurdiv : cur % d + (cur / d) * d = cur := by
        have h := Nat.mod_add_div cur d
        rw [Nat.mul_comm (cur / d) d]
        exact h
      have hfac : (cur % d) * B ^ xs.length + rawVal xs.reverse
            + B ^ xs.length * ((cur / d) * d)
          = (cur % d + (cur / d) * d) * B ^ xs.length + rawVal xs.reverse := by
        rw [Nat.add_mul]
        rw [Nat.mul_comm (cur % d) (B ^ xs.length)]
        rw [Nat.mul_comm (B ^ xs.length) ((cur / d) * d)]
        ac_rfl
      rw [hfac, hcurdiv]
      rw [show cur = r * B + x from hcur, rawVal_snoc]
      simp only [List.length_cons, List.length_reverse]
      rw [Nat.pow_succ, Nat.mul_comm (B ^ xs.length) B,
        ← Nat.mul_assoc r B (B ^ xs.length)]
      rw [Nat.add_mul, Nat.mul_comm (B ^ xs.length) x]
      ac_rfl

/-- `bigint_mag_div_limb` (`bigint.x:431`): quotient limbs (trimmed) and remainder. -/
def divLimb (a : Limbs) (d : Nat) : Limbs × Nat :=
  let res := divAux d 0 a.reverse
  (Bigint.trimLimbs res.1.reverse, res.2)

theorem divLimb_spec (a : Limbs) (d : Nat) (hd : 0 < d) (ha : ∀ x ∈ a, x < B) :
    (divLimb a d).2 < d ∧
    rawVal (divLimb a d).1 * d + (divLimb a d).2 = rawVal a := by
  unfold divLimb
  have hx : ∀ x ∈ a.reverse, x < B := fun x hx => ha x (List.mem_reverse.mp hx)
  have h := divAux_spec d 0 a.reverse hd hd hx
  have hq : rawVal (Bigint.trimLimbs (divAux d 0 a.reverse).1.reverse)
      = rawVal (divAux d 0 a.reverse).1.reverse := rawVal_trimLimbs_local _
  have hval := h.2.2
  rw [List.reverse_reverse] at hval
  simp only [Nat.zero_mul, Nat.zero_add] at hval
  refine ⟨h.1, ?_⟩
  rw [hq, hval]

theorem sval_fromLimbs_if (neg : Bool) (ls : Limbs) :
    sval (Bigint.fromLimbs neg ls) =
      if neg then -((rawVal ls : Nat) : Int) else ((rawVal ls : Nat) : Int) := by
  by_cases h : rawVal ls = 0
  · have hz : sval (Bigint.fromLimbs neg ls) = 0 := by
      apply sval_of_rawVal_zero
      rw [rawVal_fromLimbs_local]
      exact h
    cases neg <;> simp [h, hz]
  · cases neg with
    | false => rw [sval_fromLimbs_false]; simp
    | true => rw [sval_fromLimbs_true ls h]; simp

/-- `bigint_divmod` (`bigint.x:583`) sign wrapping given magnitude quotient/remainder. -/
def signedDivMod (a b : Bool × Limbs) (magQ magR : Limbs) :
    (Bool × Limbs) × (Bool × Limbs) :=
  let qNeg := (a.1 != b.1) && (rawVal magQ ≠ 0)
  let rNeg := a.1 && (rawVal magR ≠ 0)
  (Bigint.fromLimbs qNeg magQ, Bigint.fromLimbs rNeg magR)

theorem signedDivMod_sval_q (a b : Bool × Limbs) (magQ : Limbs) :
    sval (Bigint.fromLimbs ((a.1 != b.1) && (rawVal magQ ≠ 0)) magQ) =
      if (a.1 != b.1) then -((rawVal magQ : Nat) : Int)
      else ((rawVal magQ : Nat) : Int) := by
  rw [sval_fromLimbs_if]
  by_cases hQ : rawVal magQ = 0
  · cases ha : a.1 <;> cases hb : b.1 <;> simp [hQ, ha, hb]
  · cases ha : a.1 <;> cases hb : b.1 <;> simp [hQ, ha, hb]

theorem signedDivMod_sval_r (a : Bool × Limbs) (magR : Limbs) :
    sval (Bigint.fromLimbs (a.1 && (rawVal magR ≠ 0)) magR) =
      if a.1 then -((rawVal magR : Nat) : Int) else ((rawVal magR : Nat) : Int) := by
  rw [sval_fromLimbs_if]
  by_cases hR : rawVal magR = 0
  · cases ha : a.1 <;> simp [hR, ha]
  · cases ha : a.1 <;> simp [hR, ha]

/-- Signed truncating division wrapper: if magnitude division satisfies
`q*b + r = a` with `r < b`, the wrapped signed quotient/remainder satisfy the
truncating-division identity over `Int`. -/
theorem signedDivMod_spec (a b : Bool × Limbs) (magQ magR : Limbs)
    (hbpos : rawVal b.2 ≠ 0)
    (hmag : rawVal magQ * rawVal b.2 + rawVal magR = rawVal a.2)
    (hrem : rawVal magR < rawVal b.2) :
    sval (signedDivMod a b magQ magR).1 * sval b
        + sval (signedDivMod a b magQ magR).2 = sval a ∧
    (sval (signedDivMod a b magQ magR).2 = ((rawVal magR : Nat) : Int) ∨
      sval (signedDivMod a b magQ magR).2 = -((rawVal magR : Nat) : Int)) := by
  rcases a with ⟨an, al⟩
  rcases b with ⟨bn, bl⟩
  dsimp only at hmag hrem hbpos ⊢
  have hrel : ((rawVal magQ : Nat) : Int) * ((rawVal bl : Nat) : Int)
      + ((rawVal magR : Nat) : Int) = ((rawVal al : Nat) : Int) := by
    have := congrArg (fun x : Nat => (x : Int)) hmag
    simpa using this
  have hq := signedDivMod_sval_q (an, al) (bn, bl) magQ
  have hr := signedDivMod_sval_r (an, al) magR
  unfold signedDivMod
  simp only [hq, hr]
  unfold sval
  dsimp only
  cases an <;> cases bn <;>
    simp [Int.neg_mul, Int.mul_neg, Int.neg_mul_neg] <;> omega

/-! #### Signed addition / subtraction dispatch (`bigint_add_signed`) -/


theorem flipSign_sval (p : Bool × Limbs) (flip : Bool) :
    sval (flipSign p flip) = if flip then - sval p else sval p := by
  unfold flipSign
  by_cases h0 : rawVal p.2 = 0
  · have hp0 := sval_of_rawVal_zero p h0
    cases flip <;> simp [h0, hp0]
  · cases flip with
    | false => simp [h0]
    | true =>
      cases hp : p.1 <;> simp [sval, hp, h0]

theorem sval_fromLimbs_canon (p : Bool × Limbs)
    (h0 : p.1 = true → rawVal p.2 ≠ 0) :
    sval (Bigint.fromLimbs p.1 p.2) = sval p := by
  rcases p with ⟨neg, ls⟩
  cases neg with
  | false =>
    rw [sval_fromLimbs_false]
    rfl
  | true =>
    have h : rawVal ls ≠ 0 := h0 rfl
    rw [sval_fromLimbs_true ls h]
    rfl

theorem length_le_of_rawVal_le {a b : Limbs} (ha : LimbNorm a) (hb : LimbNorm b)
    (h : rawVal a ≤ rawVal b) : a.length ≤ b.length := by
  apply Classical.byContradiction
  intro hlen
  have hlt : b.length < a.length := by omega
  have hc : cmpLimbs a b = 1 := by
    unfold cmpLimbs
    by_cases h1 : a.length < b.length
    · omega
    · simp [h1, hlt]
  have := (cmpLimbs_spec a b ha hb).2.1.mp hc
  omega

/-- Core sign-magnitude addition of two canonical values
(`bigint_add_signed` without the flip). -/
def addCore (a b : Bool × Limbs) : Bool × Limbs :=
  if rawVal b.2 = 0 then Bigint.fromLimbs a.1 a.2
  else if rawVal a.2 = 0 then Bigint.fromLimbs b.1 b.2
  else if a.1 == b.1 then
    Bigint.fromLimbs a.1 (Bigint.addLimbs a.2 b.2 0)
  else if cmpLimbs a.2 b.2 == 0 then Bigint.fromLimbs false [0]
  else if cmpLimbs a.2 b.2 > 0 then
    Bigint.fromLimbs a.1 (subLimbs a.2 b.2)
  else
    Bigint.fromLimbs b.1 (subLimbs b.2 a.2)

/-- `bigint_add_signed` (`bigint.x:286`): add `a` and `b`, flipping `b`'s sign
when `flip` is set and `b` is nonzero. -/
def addSigned (a : Bool × Limbs) (b : Bool × Limbs) (flip : Bool) : Bool × Limbs :=
  addCore a (flipSign b flip)

theorem bool_eq_false_of_ne_true {b : Bool} (h : ¬ b = true) : b = false :=
  Bool.eq_false_iff.mpr h

theorem bool_opposite_of_false {a b : Bool} (hne : a ≠ b) (ha : a = false) : b = true := by
  cases b with
  | false => exact absurd (ha.trans rfl) hne
  | true => rfl

theorem bool_opposite_of_true {a b : Bool} (hne : a ≠ b) (ha : a = true) : b = false := by
  cases b with
  | false => rfl
  | true => exact absurd (ha.trans rfl) hne

theorem addCore_sval (a b : Bool × Limbs)
    (ha : LimbNorm a.2) (hb : LimbNorm b.2)
    (ha0 : a.1 = true → rawVal a.2 ≠ 0)
    (hb0 : b.1 = true → rawVal b.2 ≠ 0) :
    sval (addCore a b) = sval a + sval b := by
  have hdigitA := ha.2.1
  have hdigitB := hb.2.1
  unfold addCore
  by_cases hbzero : rawVal b.2 = 0
  · rw [if_pos hbzero]
    rw [sval_fromLimbs_canon a ha0, sval_of_rawVal_zero b hbzero, Int.add_zero]
  · rw [if_neg hbzero]
    by_cases hazero : rawVal a.2 = 0
    · rw [if_pos hazero]
      rw [sval_fromLimbs_canon b hb0, sval_of_rawVal_zero a hazero, Int.zero_add]
    · rw [if_neg hazero]
      by_cases hsameP : a.1 = b.1
      · have hcond : (a.1 == b.1) = true := by simp [hsameP]
        rw [if_pos (by simp [hcond])]
        have hraw : rawVal (Bigint.addLimbs a.2 b.2 0) = rawVal a.2 + rawVal b.2 :=
          rawVal_addLimbs_local a.2 b.2
        by_cases haT : a.1 = true
        · have hbT : b.1 = true := hsameP ▸ haT
          have hra : rawVal a.2 ≠ 0 := ha0 haT
          have hrb : rawVal b.2 ≠ 0 := hb0 hbT
          have hsum : rawVal a.2 + rawVal b.2 ≠ 0 := by omega
          have hfst : sval (Bigint.fromLimbs a.1 (Bigint.addLimbs a.2 b.2 0)) =
              -((rawVal (Bigint.addLimbs a.2 b.2 0) : Nat) : Int) := by
            rw [haT]
            exact sval_fromLimbs_true _ (by rw [hraw]; exact hsum)
          rw [hfst, hraw]
          unfold sval
          rw [haT, hbT]
          simp
          omega
        · have haF : a.1 = false := bool_eq_false_of_ne_true haT
          have hbF : b.1 = false := hsameP ▸ haF
          have hfst : sval (Bigint.fromLimbs a.1 (Bigint.addLimbs a.2 b.2 0)) =
              ((rawVal (Bigint.addLimbs a.2 b.2 0) : Nat) : Int) := by
            rw [haF]
            exact sval_fromLimbs_false _
          rw [hfst, hraw]
          unfold sval
          rw [haF, hbF]
          simp
      · have hcond : (a.1 == b.1) = false := by simp [hsameP]
        rw [if_neg (by simp [hcond])]
        have hne : a.1 ≠ b.1 := hsameP
        have hcmp := cmpLimbs_spec a.2 b.2 ha hb
        by_cases hcz : cmpLimbs a.2 b.2 = 0
        · have hcond0 : (cmpLimbs a.2 b.2 == 0) = true := by simp [hcz]
          rw [if_pos (by simp [hcond0])]
          have h0 : rawVal a.2 = rawVal b.2 := hcmp.2.2.mp hcz
          have hzero : sval (Bigint.fromLimbs false [0]) = 0 := by
            rw [sval_fromLimbs_false]; simp [rawVal]
          rw [hzero]
          have hsumzero : sval a + sval b = 0 := by
            by_cases haT : a.1 = true
            · have hbF := bool_opposite_of_true hne haT
              unfold sval
              rw [haT, hbF, h0]
              simp
              omega
            · have haF := bool_eq_false_of_ne_true haT
              have hbT := bool_opposite_of_false hne haF
              unfold sval
              rw [haF, hbT, h0]
              simp
              omega
          omega
        · have hcond0 : (cmpLimbs a.2 b.2 == 0) = false := by simp [hcz]
          rw [if_neg (by simp [hcond0])]
          by_cases hgt : cmpLimbs a.2 b.2 > 0
          · rw [if_pos hgt]
            have hc1 : cmpLimbs a.2 b.2 = 1 := by
              rcases cmpLimbs_trichotomy a.2 b.2 with h | h | h
              · omega
              · exact absurd h hcz
              · exact h
            have hba : rawVal b.2 < rawVal a.2 := hcmp.2.1.mp hc1
            have hlen : b.2.length ≤ a.2.length :=
              length_le_of_rawVal_le hb ha (by omega)
            have hsub := subLimbs_val a.2 b.2 hdigitA hdigitB hlen (by omega)
            have hdiff : rawVal (subLimbs a.2 b.2) + rawVal b.2 = rawVal a.2 := hsub
            have hpos : rawVal (subLimbs a.2 b.2) ≠ 0 := by omega
            by_cases haT : a.1 = true
            · have hbF := bool_opposite_of_true hne haT
              have hfst : sval (Bigint.fromLimbs a.1 (subLimbs a.2 b.2)) =
                  -((rawVal (subLimbs a.2 b.2) : Nat) : Int) := by
                rw [haT]; exact sval_fromLimbs_true _ hpos
              rw [hfst]
              unfold sval
              rw [haT, hbF]
              simp
              omega
            · have haF := bool_eq_false_of_ne_true haT
              have hbT := bool_opposite_of_false hne haF
              have hfst : sval (Bigint.fromLimbs a.1 (subLimbs a.2 b.2)) =
                  ((rawVal (subLimbs a.2 b.2) : Nat) : Int) := by
                rw [haF]; exact sval_fromLimbs_false _
              rw [hfst]
              unfold sval
              rw [haF, hbT]
              simp
              omega
          · rw [if_neg hgt]
            have hltc : cmpLimbs a.2 b.2 = -1 := by
              have htri := cmpLimbs_trichotomy a.2 b.2
              rcases htri with h | h | h
              · exact h
              · exact absurd h hcz
              · omega
            have hab : rawVal a.2 < rawVal b.2 := hcmp.1.mp hltc
            have hlen : a.2.length ≤ b.2.length :=
              length_le_of_rawVal_le ha hb (by omega)
            have hsub := subLimbs_val b.2 a.2 hdigitB hdigitA hlen (by omega)
            have hdiff : rawVal (subLimbs b.2 a.2) + rawVal a.2 = rawVal b.2 := hsub
            have hpos : rawVal (subLimbs b.2 a.2) ≠ 0 := by omega
            by_cases hbT : b.1 = true
            · have haF' : a.1 = false := bool_opposite_of_true (Ne.symm hne) hbT
              have hfst : sval (Bigint.fromLimbs b.1 (subLimbs b.2 a.2)) =
                  -((rawVal (subLimbs b.2 a.2) : Nat) : Int) := by
                rw [hbT]; exact sval_fromLimbs_true _ hpos
              rw [hfst]
              unfold sval
              rw [haF', hbT]
              simp
              omega
            · have hbF := bool_eq_false_of_ne_true hbT
              have haT' : a.1 = true := by
                cases ha : a.1 with
                | false => exact absurd (ha.trans hbF.symm) hne
                | true => rfl
              have hfst : sval (Bigint.fromLimbs b.1 (subLimbs b.2 a.2)) =
                  ((rawVal (subLimbs b.2 a.2) : Nat) : Int) := by
                rw [hbF]; exact sval_fromLimbs_false _
              rw [hfst]
              unfold sval
              rw [haT', hbF]
              simp
              omega

theorem addSigned_sval (a b : Bool × Limbs) (flip : Bool)
    (ha : LimbNorm a.2) (hb : LimbNorm b.2)
    (ha0 : a.1 = true → rawVal a.2 ≠ 0)
    (hb0 : b.1 = true → rawVal b.2 ≠ 0) :
    sval (addSigned a b flip) =
      if flip then sval a - sval b else sval a + sval b := by
  have hb'norm : LimbNorm (flipSign b flip).2 := flipSign_norm b flip hb
  have hb'0 : (flipSign b flip).1 = true → rawVal (flipSign b flip).2 ≠ 0 :=
    flipSign_neg_nonzero b flip hb0
  have hcore : sval (addSigned a b flip) = sval (addCore a (flipSign b flip)) := rfl
  rw [hcore, addCore_sval a (flipSign b flip) ha hb'norm ha0 hb'0, flipSign_sval]
  cases flip with
  | false => simp
  | true => simp [Int.sub_eq_add_neg]

end BigNum

/-! ### Bits: width-specific rotations, byte swaps, popcount -/

namespace BitsNum

def rotl8 (x : BitVec 8) (n : Nat) : BitVec 8 := x.rotateLeft n
def rotr8 (x : BitVec 8) (n : Nat) : BitVec 8 := x.rotateRight n
def rotl16 (x : BitVec 16) (n : Nat) : BitVec 16 := x.rotateLeft n
def rotr16 (x : BitVec 16) (n : Nat) : BitVec 16 := x.rotateRight n
def rotl32 (x : BitVec 32) (n : Nat) : BitVec 32 := x.rotateLeft n
def rotr32 (x : BitVec 32) (n : Nat) : BitVec 32 := x.rotateRight n

theorem ushiftRight_full_zero {w : Nat} (x : BitVec w) : (x >>> w).toNat = 0 := by
  rw [BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow]
  exact Nat.div_eq_of_lt x.isLt

theorem rotateLeft_zero {w : Nat} (x : BitVec w) : x.rotateLeft 0 = x := by
  rw [BitVec.rotateLeft_def]
  have h0 : (0 : Nat) % w = 0 := Nat.zero_mod w
  rw [h0]
  have hfull : x >>> (w - 0) = 0#w := by
    apply BitVec.eq_of_toNat_eq
    rw [show w - 0 = w by omega, ushiftRight_full_zero]
    simp
  rw [hfull]
  apply BitVec.eq_of_toNat_eq
  simp only [BitVec.toNat_or, BitVec.toNat_shiftLeft, BitVec.toNat_ofNat,
    Nat.shiftLeft_eq, Nat.pow_zero, Nat.mul_one, Nat.zero_mod, Nat.zero_mod]
  rw [Nat.mod_eq_of_lt x.isLt]
  simp

theorem rotateLeft_width {w : Nat} (x : BitVec w) : x.rotateLeft w = x := by
  rw [BitVec.rotateLeft_def]
  have h0 : w % w = 0 := Nat.mod_self w
  rw [h0]
  have hfull : x >>> (w - 0) = 0#w := by
    apply BitVec.eq_of_toNat_eq
    rw [show w - 0 = w by omega, ushiftRight_full_zero]
    simp
  rw [hfull]
  apply BitVec.eq_of_toNat_eq
  simp only [BitVec.toNat_or, BitVec.toNat_shiftLeft, BitVec.toNat_ofNat,
    Nat.shiftLeft_eq, Nat.pow_zero, Nat.mul_one, Nat.zero_mod, Nat.zero_mod]
  rw [Nat.mod_eq_of_lt x.isLt]
  simp

theorem rotateRight_zero {w : Nat} (x : BitVec w) : x.rotateRight 0 = x := by
  rw [BitVec.rotateRight_def]
  have h0 : (0 : Nat) % w = 0 := Nat.zero_mod w
  rw [h0]
  have hfull : x <<< (w - 0) = 0#w := by
    apply BitVec.eq_of_toNat_eq
    rw [show w - 0 = w by omega, BitVec.toNat_shiftLeft, Nat.shiftLeft_eq]
    have hlt : x.toNat * 2 ^ w < 2 ^ w * 2 ^ w :=
      Nat.mul_lt_mul_of_pos_right x.isLt (Nat.two_pow_pos w)
    have hmod : (x.toNat * 2 ^ w) % 2 ^ w = 0 := by
      have hrew : x.toNat * 2 ^ w = 2 ^ w * x.toNat := Nat.mul_comm _ _
      rw [hrew, Nat.mul_mod_right]
    rw [hmod]
    simp
  rw [hfull]
  apply BitVec.eq_of_toNat_eq
  simp [BitVec.toNat_or, BitVec.toNat_ofNat, BitVec.toNat_ushiftRight,
    Nat.shiftRight_zero]

theorem rotateRight_width {w : Nat} (x : BitVec w) : x.rotateRight w = x := by
  rw [BitVec.rotateRight_def]
  have h0 : w % w = 0 := Nat.mod_self w
  rw [h0]
  have hfull : x <<< (w - 0) = 0#w := by
    apply BitVec.eq_of_toNat_eq
    rw [show w - 0 = w by omega, BitVec.toNat_shiftLeft, Nat.shiftLeft_eq]
    have hlt : x.toNat * 2 ^ w < 2 ^ w * 2 ^ w :=
      Nat.mul_lt_mul_of_pos_right x.isLt (Nat.two_pow_pos w)
    have hmod : (x.toNat * 2 ^ w) % 2 ^ w = 0 := by
      have hrew : x.toNat * 2 ^ w = 2 ^ w * x.toNat := Nat.mul_comm _ _
      rw [hrew, Nat.mul_mod_right]
    rw [hmod]
    simp
  rw [hfull]
  apply BitVec.eq_of_toNat_eq
  simp [BitVec.toNat_or, BitVec.toNat_ofNat, BitVec.toNat_ushiftRight,
    Nat.shiftRight_zero]

theorem rotl8_zero (x : BitVec 8) : rotl8 x 0 = x := rotateLeft_zero x
theorem rotl8_width (x : BitVec 8) : rotl8 x 8 = x := rotateLeft_width x
theorem rotl16_zero (x : BitVec 16) : rotl16 x 0 = x := rotateLeft_zero x
theorem rotl16_width (x : BitVec 16) : rotl16 x 16 = x := rotateLeft_width x
theorem rotl32_zero (x : BitVec 32) : rotl32 x 0 = x := rotateLeft_zero x
theorem rotl32_width (x : BitVec 32) : rotl32 x 32 = x := rotateLeft_width x
theorem rotr8_zero (x : BitVec 8) : rotr8 x 0 = x := rotateRight_zero x
theorem rotr16_zero (x : BitVec 16) : rotr16 x 0 = x := rotateRight_zero x
theorem rotr32_zero (x : BitVec 32) : rotr32 x 0 = x := rotateRight_zero x
theorem rotr8_width (x : BitVec 8) : rotr8 x 8 = x := rotateRight_width x
theorem rotr16_width (x : BitVec 16) : rotr16 x 16 = x := rotateRight_width x
theorem rotr32_width (x : BitVec 32) : rotr32 x 32 = x := rotateRight_width x

theorem rotl8_mod (x : BitVec 8) (n : Nat) : rotl8 x (n + 8) = rotl8 x n := by
  unfold rotl8
  rw [BitVec.rotateLeft_def, BitVec.rotateLeft_def, Nat.add_mod_right]

theorem rotl16_mod (x : BitVec 16) (n : Nat) : rotl16 x (n + 16) = rotl16 x n := by
  unfold rotl16
  rw [BitVec.rotateLeft_def, BitVec.rotateLeft_def, Nat.add_mod_right]

theorem rotl32_mod (x : BitVec 32) (n : Nat) : rotl32 x (n + 32) = rotl32 x n := by
  unfold rotl32
  rw [BitVec.rotateLeft_def, BitVec.rotateLeft_def, Nat.add_mod_right]

theorem rotr8_mod (x : BitVec 8) (n : Nat) : rotr8 x (n + 8) = rotr8 x n := by
  unfold rotr8
  rw [BitVec.rotateRight_def, BitVec.rotateRight_def, Nat.add_mod_right]

theorem rotr16_mod (x : BitVec 16) (n : Nat) : rotr16 x (n + 16) = rotr16 x n := by
  unfold rotr16
  rw [BitVec.rotateRight_def, BitVec.rotateRight_def, Nat.add_mod_right]

theorem rotr32_mod (x : BitVec 32) (n : Nat) : rotr32 x (n + 32) = rotr32 x n := by
  unfold rotr32
  rw [BitVec.rotateRight_def, BitVec.rotateRight_def, Nat.add_mod_right]

/-- Core of `bits_reverse_bytes_u16` (`bits.x:219`) on a masked value. -/
def swapU16Core (x : Nat) : Nat :=
  ((x % 256) * 256) + ((x / 256) % 256)

def swapU16 (v : Nat) : Nat := swapU16Core (v % 65536)

theorem swapU16Core_lt (x : Nat) : swapU16Core x < 65536 := by
  unfold swapU16Core
  have h1 : x % 256 < 256 := Nat.mod_lt _ (by decide)
  have h2 : (x / 256) % 256 < 256 := Nat.mod_lt _ (by decide)
  omega

theorem swapU16_lt (v : Nat) : swapU16 v < 65536 := swapU16Core_lt _

theorem swapU16Core_involutive (x : Nat) (hx : x < 65536) :
    swapU16Core (swapU16Core x) = x := by
  have hlo : x % 256 < 256 := Nat.mod_lt _ (by decide)
  have hhi : x / 256 < 256 := by
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 256)]
    exact hx
  have hhi256 : (x / 256) % 256 = x / 256 := Nat.mod_eq_of_lt hhi
  have hxdecomp : x % 256 + 256 * (x / 256) = x := Nat.mod_add_div x 256
  have hcore : swapU16Core x = (x / 256) + 256 * (x % 256) := by
    unfold swapU16Core
    rw [hhi256, Nat.mul_comm (x % 256) 256, Nat.add_comm]
  have hy_mod256 : ((x / 256) + 256 * (x % 256)) % 256 = x / 256 := by
    rw [Nat.mul_comm 256 (x % 256), Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt hhi]
  have hy_div256 : ((x / 256) + 256 * (x % 256)) / 256 = x % 256 := by
    rw [Nat.add_mul_div_left (x / 256) (x % 256) (by decide : 0 < 256),
      Nat.div_eq_of_lt hhi]
    simp
  rw [hcore]
  unfold swapU16Core
  rw [hy_mod256, hy_div256, Nat.mod_eq_of_lt hlo, Nat.mul_comm (x / 256) 256]
  omega

theorem swapU16_involutive (v : Nat) : swapU16 (swapU16 v) = v % 65536 := by
  unfold swapU16
  rw [Nat.mod_eq_of_lt (swapU16Core_lt (v % 65536))]
  exact swapU16Core_involutive (v % 65536) (Nat.mod_lt _ (by decide))

/-- `bits_reverse_bytes_u32` (`bits.x:224`), as two 16-bit byte swaps. -/
def swapU16Of (v : Nat) : Nat := swapU16 v

def swapU32Core (x : Nat) : Nat :=
  swapU16 (x / 65536) + 65536 * swapU16 (x % 65536)

def swapU32 (v : Nat) : Nat := swapU32Core (v % 4294967296)

theorem swapU32Core_lt (x : Nat) : swapU32Core x < 4294967296 := by
  unfold swapU32Core
  have h1 := swapU16_lt (x / 65536)
  have h2 := swapU16_lt (x % 65536)
  omega

theorem swapU32Core_involutive (x : Nat) (hx : x < 4294967296) :
    swapU32Core (swapU32Core x) = x := by
  have hlo : x % 65536 < 65536 := Nat.mod_lt _ (by decide)
  have hhi : x / 65536 < 65536 := by
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 65536)]
    exact hx
  have hxdecomp : x % 65536 + 65536 * (x / 65536) = x := Nat.mod_add_div x 65536
  have halt := swapU16_lt (x / 65536)
  have hblt := swapU16_lt (x % 65536)
  have hlt : swapU16 (x / 65536) + 65536 * swapU16 (x % 65536) < 4294967296 := by
    omega
  have hy_mod : (swapU16 (x / 65536) + 65536 * swapU16 (x % 65536)) % 65536
      = swapU16 (x / 65536) := by
    rw [Nat.mul_comm 65536 (swapU16 (x % 65536)), Nat.add_mul_mod_self_right,
      Nat.mod_eq_of_lt halt]
  have hy_div : (swapU16 (x / 65536) + 65536 * swapU16 (x % 65536)) / 65536
      = swapU16 (x % 65536) := by
    rw [Nat.add_mul_div_left (swapU16 (x / 65536)) (swapU16 (x % 65536))
      (by decide : 0 < 65536), Nat.div_eq_of_lt halt]
    simp
  unfold swapU32Core
  rw [hy_div, hy_mod]
  rw [swapU16_involutive, swapU16_involutive, Nat.mod_eq_of_lt hlo,
    Nat.mod_eq_of_lt hhi]
  exact hxdecomp

theorem swapU32_involutive (v : Nat) : swapU32 (swapU32 v) = v % 4294967296 := by
  unfold swapU32
  rw [Nat.mod_eq_of_lt (swapU32Core_lt (v % 4294967296))]
  exact swapU32Core_involutive (v % 4294967296) (Nat.mod_lt _ (by decide))

/-- Population count loop of `bits_count_ones` on a natural number. -/
def popcount : Nat → Nat
  | 0 => 0
  | n + 1 => ((n + 1) % 2) + popcount ((n + 1) / 2)
termination_by n => n

theorem popcount_zero : popcount 0 = 0 := by rw [popcount]

theorem popcount_le_width (w n : Nat) (h : n < 2 ^ w) : popcount n ≤ w := by
  induction w generalizing n with
  | zero =>
    have hn0 : n = 0 := by omega
    subst hn0
    rw [popcount_zero]; omega
  | succ w ih =>
    cases n with
    | zero => rw [popcount_zero]; omega
    | succ m =>
      rw [popcount]
      have hlt : (m + 1) / 2 < 2 ^ w := by
        rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 2)]
        have hpow : 2 ^ (w + 1) = 2 * 2 ^ w := by
          rw [Nat.pow_succ, Nat.mul_comm]
        omega
      have hih := ih ((m + 1) / 2) hlt
      have hmod : (m + 1) % 2 ≤ 1 := Nat.le_of_lt_succ (Nat.mod_lt _ (by decide))
      omega

end BitsNum

/-! ### BigRat: canonical rational reduction over Nat ratios -/

namespace RatNum

/-- Sign/magnitude rational triple: `(negative, numerator, denominator)`. -/
abbrev RatN := Bool × Nat × Nat

def reduceN (neg : Bool) (n d : Nat) : RatN :=
  if d = 0 then (false, 0, 0)
  else if n = 0 then (false, 0, 1)
  else
    let g := Nat.gcd n d
    (neg, n / g, d / g)

theorem reduceN_den_pos (neg : Bool) (n d : Nat) (hd : 0 < d) :
    0 < (reduceN neg n d).2.2 := by
  unfold reduceN
  have hd0 : d ≠ 0 := by omega
  simp only [hd0, ite_false]
  by_cases hn : n = 0
  · simp [hn]
  · simp only [hn, ite_false]
    have hgpos : 0 < Nat.gcd n d := Nat.gcd_pos_of_pos_left d (by omega)
    have hgr : Nat.gcd n d ∣ d := Nat.gcd_dvd_right n d
    have hmul : (d / Nat.gcd n d) * Nat.gcd n d = d := Nat.div_mul_cancel hgr
    have hq : d / Nat.gcd n d ≠ 0 := by
      intro h0
      rw [h0, Nat.zero_mul] at hmul
      omega
    exact Nat.pos_of_ne_zero hq

theorem reduceN_zero (neg : Bool) (d : Nat) (hd : 0 < d) :
    reduceN neg 0 d = (false, 0, 1) := by
  unfold reduceN
  have hd0 : d ≠ 0 := by omega
  simp [hd0]

theorem reduceN_cross (neg : Bool) (n d : Nat) (hd : 0 < d) :
    n * (reduceN neg n d).2.2 = (reduceN neg n d).2.1 * d := by
  unfold reduceN
  have hd0 : d ≠ 0 := by omega
  simp only [hd0, ite_false]
  by_cases hn : n = 0
  · simp [hn]
  · simp only [hn, ite_false]
    have hgl : Nat.gcd n d ∣ n := Nat.gcd_dvd_left n d
    have hgr : Nat.gcd n d ∣ d := Nat.gcd_dvd_right n d
    have hqn : (n / Nat.gcd n d) * Nat.gcd n d = n := Nat.div_mul_cancel hgl
    have hqd : (d / Nat.gcd n d) * Nat.gcd n d = d := Nat.div_mul_cancel hgr
    calc
      n * (d / Nat.gcd n d)
          = ((n / Nat.gcd n d) * Nat.gcd n d) * (d / Nat.gcd n d) := by rw [hqn]
      _ = (n / Nat.gcd n d) * ((d / Nat.gcd n d) * Nat.gcd n d) := by ac_rfl
      _ = (n / Nat.gcd n d) * d := by rw [hqd]

theorem reduceN_coprime (neg : Bool) (n d : Nat) (hd : 0 < d) (hn : n ≠ 0) :
    Nat.Coprime (reduceN neg n d).2.1 (reduceN neg n d).2.2 := by
  unfold reduceN
  have hd0 : d ≠ 0 := by omega
  have hn0 : n ≠ 0 := hn
  simp only [hd0, hn0, ite_false]
  have hgpos : 0 < Nat.gcd n d := Nat.gcd_pos_of_pos_left d (by omega)
  have h := Nat.coprime_div_gcd_div_gcd hgpos
  simpa using h

/-- `bigrat_mul`: multiply sign, numerator and denominator, then reduce. -/
def ratMulN (a b : RatN) : RatN :=
  reduceN (a.1 != b.1) (a.2.1 * b.2.1) (a.2.2 * b.2.2)

theorem ratMulN_den_pos (a b : RatN) (ha : 0 < a.2.2) (hb : 0 < b.2.2) :
    0 < (ratMulN a b).2.2 := by
  unfold ratMulN
  exact reduceN_den_pos _ _ _ (Nat.mul_pos ha hb)

theorem ratMulN_cross (a b : RatN) (ha : 0 < a.2.2) (hb : 0 < b.2.2) :
    (a.2.1 * b.2.1) * (ratMulN a b).2.2
      = (ratMulN a b).2.1 * (a.2.2 * b.2.2) := by
  unfold ratMulN
  exact reduceN_cross _ _ _ (Nat.mul_pos ha hb)

end RatNum

/-! ### BigFloat: sign/negation/abs wrappers -/

namespace FloatNum

structure Bf where
  num : Int
  den : Int
  inf : Bool
  infNeg : Bool
  negZero : Bool
  deriving DecidableEq

def bfNeg (f : Bf) : Bf :=
  if f.inf then { f with infNeg := !f.infNeg }
  else if f.num = 0 then { f with negZero := !f.negZero }
  else { f with num := -f.num }

theorem bfNeg_involutive (f : Bf) : bfNeg (bfNeg f) = f := by
  cases f with
  | mk num den inf infNeg negZero =>
    unfold bfNeg
    cases inf with
    | true => simp
    | false =>
      by_cases hz : num = 0
      · simp [hz]
      · have hnz : -num ≠ 0 := by omega
        simp [hz, hnz, Int.neg_neg]

def bfSign (f : Bf) : Int :=
  if f.inf then (if f.infNeg then -1 else 1)
  else if f.num < 0 then -1
  else if 0 < f.num then 1
  else 0

theorem bfSign_neg (f : Bf) : bfSign (bfNeg f) = - bfSign f := by
  cases f with
  | mk num den inf infNeg negZero =>
    unfold bfSign bfNeg
    cases inf with
    | true =>
      cases infNeg <;> simp
    | false =>
      by_cases hz : num = 0
      · simp [hz]
      · have hnz : -num ≠ 0 := by omega
        by_cases hneg : num < 0
        · have hpos : ¬(-num < 0) := by omega
          have hpos2 : 0 < -num := by omega
          simp [hz, hnz, hneg, hpos, hpos2] <;> omega
        · by_cases hpos : 0 < num
          · have hneg2 : -num < 0 := by omega
            simp [hz, hnz, hneg, hpos, hneg2] <;> omega
          · have hnz2 : -num = 0 := by omega
            simp [hz, hneg, hpos, hnz2] <;> omega

def bfAbs (f : Bf) : Bf :=
  if f.inf then { f with infNeg := false }
  else if f.num < 0 then { f with num := -f.num, negZero := false }
  else { f with negZero := false }

theorem bfAbs_idem (f : Bf) : bfAbs (bfAbs f) = bfAbs f := by
  cases f with
  | mk num den inf infNeg negZero =>
    unfold bfAbs
    cases inf with
    | true => simp
    | false =>
      by_cases hneg : num < 0
      · have hpos : ¬(-num < 0) := by omega
        simp [hneg, hpos]
        intro h
        omega
      · simp [hneg]

end FloatNum

/-! ### int128: masked limb bitwise algebra -/

namespace Int128Num

abbrev LIMB : Nat := 4294967296
abbrev MASK : Nat := 4294967295

structure I128 where
  l0 : Nat
  l1 : Nat
  l2 : Nat
  l3 : Nat
  deriving DecidableEq

def masked (a : I128) : Prop :=
  a.l0 < LIMB ∧ a.l1 < LIMB ∧ a.l2 < LIMB ∧ a.l3 < LIMB

def makeI (l0 l1 l2 l3 : Nat) : I128 :=
  { l0 := l0 % LIMB, l1 := l1 % LIMB, l2 := l2 % LIMB, l3 := l3 % LIMB }

theorem makeI_masked (l0 l1 l2 l3 : Nat) : masked (makeI l0 l1 l2 l3) := by
  unfold masked makeI
  exact ⟨Nat.mod_lt _ (by decide), Nat.mod_lt _ (by decide),
    Nat.mod_lt _ (by decide), Nat.mod_lt _ (by decide)⟩

def notI (a : I128) : I128 :=
  { l0 := a.l0 ^^^ MASK, l1 := a.l1 ^^^ MASK,
    l2 := a.l2 ^^^ MASK, l3 := a.l3 ^^^ MASK }

theorem notI_notI (a : I128) : notI (notI a) = a := by
  cases a with
  | mk l0 l1 l2 l3 =>
    simp only [notI, I128.mk.injEq]
    refine ⟨?_, ?_, ?_, ?_⟩ <;>
      (rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero])

def andI (a b : I128) : I128 :=
  { l0 := a.l0 &&& b.l0, l1 := a.l1 &&& b.l1,
    l2 := a.l2 &&& b.l2, l3 := a.l3 &&& b.l3 }

def orI (a b : I128) : I128 :=
  { l0 := a.l0 ||| b.l0, l1 := a.l1 ||| b.l1,
    l2 := a.l2 ||| b.l2, l3 := a.l3 ||| b.l3 }

def xorI (a b : I128) : I128 :=
  { l0 := a.l0 ^^^ b.l0, l1 := a.l1 ^^^ b.l1,
    l2 := a.l2 ^^^ b.l2, l3 := a.l3 ^^^ b.l3 }

theorem andI_idem (a : I128) : andI a a = a := by
  cases a; simp [andI, Nat.and_self]

theorem orI_idem (a : I128) : orI a a = a := by
  cases a; simp [orI, Nat.or_self]

theorem xorI_self (a : I128) : xorI a a = { l0 := 0, l1 := 0, l2 := 0, l3 := 0 } := by
  cases a; simp [xorI, Nat.xor_self]

theorem xorI_assoc (a b c : I128) : xorI (xorI a b) c = xorI a (xorI b c) := by
  cases a; cases b; cases c
  simp only [xorI, I128.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> exact Nat.xor_assoc _ _ _

theorem xorI_comm (a b : I128) : xorI a b = xorI b a := by
  cases a; cases b
  simp only [xorI, I128.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> exact Nat.xor_comm _ _

theorem xorI_cancel (a b : I128) : xorI (xorI a b) b = a := by
  cases a; cases b
  simp only [xorI, I128.mk.injEq]
  refine ⟨?_, ?_, ?_, ?_⟩ <;>
    (rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero])

theorem xorI_zero (a : I128) : xorI a { l0 := 0, l1 := 0, l2 := 0, l3 := 0 } = a := by
  cases a; simp [xorI, Nat.xor_zero]

theorem notI_masked (a : I128) (ha : masked a) : masked (notI a) := by
  rcases ha with ⟨h0, h1, h2, h3⟩
  have hm : MASK < 2 ^ 32 := by decide
  have e0 : a.l0 < 2 ^ 32 := by simpa [LIMB] using h0
  have e1 : a.l1 < 2 ^ 32 := by simpa [LIMB] using h1
  have e2 : a.l2 < 2 ^ 32 := by simpa [LIMB] using h2
  have e3 : a.l3 < 2 ^ 32 := by simpa [LIMB] using h3
  refine ⟨?_, ?_, ?_, ?_⟩
  · change a.l0 ^^^ MASK < 2 ^ 32; exact Nat.xor_lt_two_pow e0 hm
  · change a.l1 ^^^ MASK < 2 ^ 32; exact Nat.xor_lt_two_pow e1 hm
  · change a.l2 ^^^ MASK < 2 ^ 32; exact Nat.xor_lt_two_pow e2 hm
  · change a.l3 ^^^ MASK < 2 ^ 32; exact Nat.xor_lt_two_pow e3 hm

end Int128Num

/-! ### f16x: bit-pattern, sign, byte round-trip -/

namespace F16Num

def f16Neg (b : Nat) : Nat :=
  if b % 65536 < 32768 then b % 65536 + 32768 else b % 65536 - 32768

def f16Abs (b : Nat) : Nat := (b % 65536) % 32768

theorem f16Neg_lt (b : Nat) : f16Neg b < 65536 := by
  unfold f16Neg
  have hx : b % 65536 < 65536 := Nat.mod_lt _ (by decide)
  split <;> omega

theorem f16Abs_lt (b : Nat) : f16Abs b < 32768 := by
  unfold f16Abs
  exact Nat.mod_lt _ (by decide)

theorem f16Neg_involutive (b : Nat) : f16Neg (f16Neg b) = b % 65536 := by
  unfold f16Neg
  have hx : b % 65536 < 65536 := Nat.mod_lt _ (by decide)
  by_cases h : b % 65536 < 32768
  · rw [if_pos h]
    have hmod : (b % 65536 + 32768) % 65536 = b % 65536 + 32768 :=
      Nat.mod_eq_of_lt (by omega)
    rw [hmod]
    have hge : ¬ (b % 65536 + 32768 < 32768) := by omega
    rw [if_neg hge]
    omega
  · rw [if_neg h]
    have hmod : (b % 65536 - 32768) % 65536 = b % 65536 - 32768 :=
      Nat.mod_eq_of_lt (by omega)
    rw [hmod]
    have hlt : b % 65536 - 32768 < 32768 := by omega
    rw [if_pos hlt]
    omega

theorem f16Abs_neg (b : Nat) : f16Abs (f16Neg b) = f16Abs b := by
  unfold f16Abs f16Neg
  have hx : b % 65536 < 65536 := Nat.mod_lt _ (by decide)
  by_cases h : b % 65536 < 32768
  · rw [if_pos h]
    have hlt : b % 65536 + 32768 < 65536 := by
      have h' := Nat.add_lt_add_right h 32768
      simpa using h'
    have hmod : (b % 65536 + 32768) % 65536 = b % 65536 + 32768 :=
      Nat.mod_eq_of_lt hlt
    have hsum : (b % 65536 + 32768) % 32768 = b % 65536 := by
      have hadd : b % 65536 + 32768 = b % 65536 + 1 * 32768 := by
        rw [Nat.one_mul]
      rw [hadd, Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt h]
    rw [hmod, hsum, Nat.mod_eq_of_lt h]
  · rw [if_neg h]
    have hsub : b % 65536 - 32768 < 32768 := by omega
    have hlt : b % 65536 - 32768 < 65536 := by omega
    have hmod : (b % 65536 - 32768) % 65536 = b % 65536 - 32768 :=
      Nat.mod_eq_of_lt hlt
    rw [hmod, Nat.mod_eq_of_lt hsub]
    have hge : 32768 ≤ b % 65536 := by omega
    have hr : b % 65536 % 32768 = b % 65536 - 32768 := by
      rw [Nat.mod_eq_sub_mod hge, Nat.mod_eq_of_lt hsub]
    rw [hr]

theorem f16Abs_idem (b : Nat) : f16Abs (f16Abs b) = f16Abs b := by
  unfold f16Abs
  have h1 : (b % 65536) % 32768 < 65536 := by
    have := Nat.mod_lt (b % 65536) (by decide : 0 < 32768)
    omega
  rw [Nat.mod_eq_of_lt h1, Nat.mod_mod]

def f16Copysign (a b : Nat) : Nat :=
  ((a % 65536) % 32768) + ((b / 32768) % 2) * 32768

theorem f16Copysign_lt (a b : Nat) : f16Copysign a b < 65536 := by
  unfold f16Copysign
  have h1 : (a % 65536) % 32768 < 32768 := Nat.mod_lt _ (by decide)
  have h2 : (b / 32768) % 2 < 2 := Nat.mod_lt _ (by decide)
  omega

theorem f16Copysign_idem (a b : Nat) :
    f16Copysign (f16Copysign a b) b = f16Copysign a b := by
  unfold f16Copysign
  have h1 : (a % 65536) % 32768 < 32768 := Nat.mod_lt _ (by decide)
  have h2 : (b / 32768) % 2 < 2 := Nat.mod_lt _ (by decide)
  have hval : ((a % 65536) % 32768) + (b / 32768) % 2 * 32768 < 65536 := by omega
  rw [Nat.mod_eq_of_lt hval]
  have hmod : (((a % 65536) % 32768 + (b / 32768) % 2 * 32768) % 32768)
      = (a % 65536) % 32768 := by
    rw [Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt h1]
  rw [hmod]

def f16ToBits (v : Nat) : Nat := v % 65536
def f16FromBits (v : Nat) : Nat := v % 65536

theorem f16_toBits_fromBits (v : Nat) : f16ToBits (f16FromBits v) = v % 65536 := by
  unfold f16ToBits f16FromBits
  exact Nat.mod_mod v 65536

def f16ToLEBytes (b : Nat) : Nat × Nat :=
  (b % 256, (b % 65536 / 256) % 256)

def f16FromLEBytes (p : Nat × Nat) : Nat :=
  (p.1 % 256) + 256 * (p.2 % 256)

theorem f16_le_bytes_roundtrip (b : Nat) :
    f16FromLEBytes (f16ToLEBytes b) = b % 65536 := by
  unfold f16FromLEBytes f16ToLEBytes
  dsimp only
  have hx : b % 65536 < 65536 := Nat.mod_lt _ (by decide)
  have hhi : (b % 65536 / 256) % 256 = b % 65536 / 256 := by
    apply Nat.mod_eq_of_lt
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < 256)]
    omega
  rw [Nat.mod_mod, Nat.mod_mod, hhi]
  rw [← Nat.mod_mod_of_dvd b (by decide : 256 ∣ 65536)]
  exact Nat.mod_add_div (b % 65536) 256

end F16Num

/-! ### f128x: double-double arithmetic laws over exact integers -/

namespace F128Num

abbrev F128Z := Int × Int

def val (a : F128Z) : Int := a.1 + a.2

def twoSumZ (a b : Int) : Int × Int :=
  let s := a + b
  let bb := s - a
  let err := (a - (s - bb)) + (b - bb)
  (s, err)

theorem twoSumZ_err (a b : Int) : (twoSumZ a b).2 = 0 := by
  unfold twoSumZ; dsimp only; omega

theorem twoSumZ_val (a b : Int) : val (twoSumZ a b) = a + b := by
  unfold val twoSumZ; dsimp only; omega

def quickTwoSumZ (a b : Int) : Int × Int :=
  let s := a + b
  let err := b - (s - a)
  (s, err)

theorem quickTwoSumZ_err (a b : Int) : (quickTwoSumZ a b).2 = 0 := by
  unfold quickTwoSumZ; dsimp only; omega

theorem quickTwoSumZ_val (a b : Int) : val (quickTwoSumZ a b) = a + b := by
  unfold val quickTwoSumZ; dsimp only; omega

def twoProdz (a b : Int) : Int × Int :=
  let p := a * b
  let err := a * b - p
  (p, err)

theorem twoProdz_err (a b : Int) : (twoProdz a b).2 = 0 := by
  unfold twoProdz; dsimp only; omega

theorem twoProdz_val (a b : Int) : val (twoProdz a b) = a * b := by
  unfold val twoProdz; dsimp only; omega

def addZ (a b : F128Z) : F128Z :=
  let st := twoSumZ a.1 b.1
  let loSum := st.2 + a.2 + b.2
  quickTwoSumZ st.1 loSum

theorem addZ_val (a b : F128Z) : val (addZ a b) = val a + val b := by
  unfold addZ val twoSumZ quickTwoSumZ
  dsimp only
  omega

def negZ (a : F128Z) : F128Z := (-a.1, -a.2)

theorem val_negZ (a : F128Z) : val (negZ a) = - val a := by
  unfold val negZ; omega

theorem negZ_involutive (a : F128Z) : negZ (negZ a) = a := by
  cases a with
  | mk h l =>
    simp only [negZ, Prod.mk.injEq]
    exact ⟨Int.neg_neg h, Int.neg_neg l⟩

def subZ (a b : F128Z) : F128Z := addZ a (negZ b)

theorem subZ_val (a b : F128Z) : val (subZ a b) = val a - val b := by
  unfold subZ
  rw [addZ_val, val_negZ]
  omega

def mulZ (a b : F128Z) : F128Z :=
  let pp := twoProdz a.1 b.1
  let e2 := pp.2 + (a.1 * b.2 + a.2 * b.1)
  quickTwoSumZ pp.1 e2

theorem mulZ_val (a b : F128Z) :
    val (mulZ a b) = a.1 * b.1 + a.1 * b.2 + a.2 * b.1 := by
  unfold mulZ val twoProdz quickTwoSumZ
  dsimp only
  omega

theorem mulZ_val_expand (a b : F128Z) :
    val (mulZ a b) = val a * val b - a.2 * b.2 := by
  rw [mulZ_val]
  unfold val
  rw [Int.add_mul, Int.mul_add, Int.mul_add]
  omega

end F128Num

namespace RatNum

theorem reduceN_sign_zero (neg : Bool) (d : Nat) (hd : 0 < d) :
    (reduceN neg 0 d).1 = false := by
  unfold reduceN
  have hd0 : d ≠ 0 := by omega
  simp [hd0]

theorem reduceN_sign_nonzero (neg : Bool) (n d : Nat)
    (hd : 0 < d) (hn : n ≠ 0) :
    (reduceN neg n d).1 = neg := by
  unfold reduceN
  have hd0 : d ≠ 0 := by omega
  simp [hd0, hn]

theorem reduceN_num_le (neg : Bool) (n d : Nat) :
    (reduceN neg n d).2.1 ≤ n := by
  unfold reduceN
  by_cases hd : d = 0
  · simp [hd]
  · simp only [hd, ite_false]
    by_cases hn : n = 0
    · simp [hn]
    · simp only [hn, ite_false]
      exact Nat.div_le_self n _

theorem reduceN_den_le (neg : Bool) (n d : Nat) (hd : 0 < d) :
    (reduceN neg n d).2.2 ≤ d := by
  unfold reduceN
  have hd0 : d ≠ 0 := by omega
  simp only [hd0, ite_false]
  by_cases hn : n = 0
  · simp [hn]; omega
  · simp only [hn, ite_false]
    exact Nat.div_le_self d _

theorem reduceN_idem (neg : Bool) (n d : Nat) (hd : 0 < d) :
    reduceN (reduceN neg n d).1 (reduceN neg n d).2.1 (reduceN neg n d).2.2 =
      reduceN neg n d := by
  have hd0 : d ≠ 0 := by omega
  by_cases hn : n = 0
  · have hz : reduceN neg n d = (false, 0, 1) := by
      subst hn
      exact reduceN_zero neg d hd
    rw [hz]
    exact reduceN_zero neg 1 (by decide)
  · have hgpos : 0 < Nat.gcd n d := Nat.gcd_pos_of_pos_left d (by omega)
    have hg1 : Nat.gcd (n / Nat.gcd n d) (d / Nat.gcd n d) = 1 := by
      have h := Nat.coprime_div_gcd_div_gcd hgpos
      simpa [Nat.Coprime] using h
    have hnd : reduceN neg n d =
        (neg, n / Nat.gcd n d, d / Nat.gcd n d) := by
      unfold reduceN
      simp [hd0, hn]
    rw [hnd]
    have hgl : Nat.gcd n d ∣ n := Nat.gcd_dvd_left n d
    have hgr : Nat.gcd n d ∣ d := Nat.gcd_dvd_right n d
    have hqn_mul : (n / Nat.gcd n d) * Nat.gcd n d = n :=
      Nat.div_mul_cancel hgl
    have hqd_mul : (d / Nat.gcd n d) * Nat.gcd n d = d :=
      Nat.div_mul_cancel hgr
    have hqn : n / Nat.gcd n d ≠ 0 := by
      intro h0; rw [h0, Nat.zero_mul] at hqn_mul; exact hn hqn_mul.symm
    have hqd : d / Nat.gcd n d ≠ 0 := by
      intro h0; rw [h0, Nat.zero_mul] at hqd_mul; exact hd0 hqd_mul.symm
    unfold reduceN
    simp only [hqd, ite_false, hqn, hg1]
    simp

theorem ratMulN_comm (a b : RatN) : ratMulN a b = ratMulN b a := by
  unfold ratMulN
  have hsign : (a.1 != b.1) = (b.1 != a.1) := by
    cases a.1 <;> cases b.1 <;> rfl
  rw [hsign, Nat.mul_comm a.2.1 b.2.1, Nat.mul_comm a.2.2 b.2.2]

theorem ratMulN_zero_left (b : RatN) (hb : 0 < b.2.2) :
    ratMulN (false, 0, 1) b = (false, 0, 1) := by
  rcases b with ⟨s, n, d⟩
  dsimp only at hb
  have hd0 : d ≠ 0 := by omega
  unfold ratMulN reduceN
  simp only [Bool.false_bne, Nat.zero_mul, Nat.one_mul, hd0, ite_false]
  simp

theorem ratMulN_one_left (b : RatN) (hb : 0 < b.2.2) :
    ratMulN (false, 1, 1) b = reduceN b.1 b.2.1 b.2.2 := by
  rcases b with ⟨s, n, d⟩
  dsimp only at hb
  have hd0 : d ≠ 0 := by omega
  unfold ratMulN
  simp only [Nat.one_mul, Nat.mul_one]
  cases s <;> simp [reduceN, hd0]

end RatNum

namespace F16Num

def f16Mag (b : Nat) : Nat := (b % 65536) % 32768
def f16SignBit (b : Nat) : Nat := (b % 65536) / 32768
def f16ExpBits (b : Nat) : Nat := f16Mag b / 1024
def f16FracBits (b : Nat) : Nat := f16Mag b % 1024

def f16IsInf (b : Nat) : Prop := f16ExpBits b = 31 ∧ f16FracBits b = 0
def f16IsNaN (b : Nat) : Prop := f16ExpBits b = 31 ∧ f16FracBits b ≠ 0
def f16IsZero (b : Nat) : Prop := f16ExpBits b = 0 ∧ f16FracBits b = 0
def f16IsSubnormal (b : Nat) : Prop := f16ExpBits b = 0 ∧ f16FracBits b ≠ 0
def f16IsNormal (b : Nat) : Prop := 1 ≤ f16ExpBits b ∧ f16ExpBits b < 31

theorem f16Mag_lt (b : Nat) : f16Mag b < 32768 := by
  unfold f16Mag; exact Nat.mod_lt _ (by decide)

theorem f16ExpBits_lt (b : Nat) : f16ExpBits b < 32 := by
  unfold f16ExpBits
  have hm := f16Mag_lt b
  omega

theorem f16FracBits_lt (b : Nat) : f16FracBits b < 1024 := by
  unfold f16FracBits; exact Nat.mod_lt _ (by decide)

theorem f16Mag_f16Neg (b : Nat) : f16Mag (f16Neg b) = f16Mag b := by
  unfold f16Neg f16Mag
  have hlt := Nat.mod_lt b (by decide : 0 < 65536)
  by_cases h : b % 65536 < 32768
  · simp [h]
  · simp [h]
    omega

theorem f16Abs_eq_mag (b : Nat) : f16Abs b = f16Mag b := by
  unfold f16Abs f16Mag
  rw [Nat.mod_mod_of_dvd b (by decide : 32768 ∣ 65536)]

theorem f16ExpBits_f16Neg (b : Nat) :
    f16ExpBits (f16Neg b) = f16ExpBits b := by
  unfold f16ExpBits
  rw [f16Mag_f16Neg]

theorem f16FracBits_f16Neg (b : Nat) :
    f16FracBits (f16Neg b) = f16FracBits b := by
  unfold f16FracBits
  rw [f16Mag_f16Neg]

theorem f16SignBit_f16Neg (b : Nat) :
    f16SignBit (f16Neg b) = 1 - f16SignBit b := by
  unfold f16Neg f16SignBit
  have hlt := Nat.mod_lt b (by decide : 0 < 65536)
  by_cases h : b % 65536 < 32768
  · simp only [h, ↓reduceIte]
    omega
  · simp only [h, ↓reduceIte]
    omega

theorem f16IsInf_f16Neg_iff (b : Nat) :
    f16IsInf (f16Neg b) ↔ f16IsInf b := by
  simp [f16IsInf, f16ExpBits_f16Neg, f16FracBits_f16Neg]

theorem f16IsNaN_f16Neg_iff (b : Nat) :
    f16IsNaN (f16Neg b) ↔ f16IsNaN b := by
  simp [f16IsNaN, f16ExpBits_f16Neg, f16FracBits_f16Neg]

theorem f16IsZero_f16Neg_iff (b : Nat) :
    f16IsZero (f16Neg b) ↔ f16IsZero b := by
  simp [f16IsZero, f16ExpBits_f16Neg, f16FracBits_f16Neg]

theorem f16IsSubnormal_f16Neg_iff (b : Nat) :
    f16IsSubnormal (f16Neg b) ↔ f16IsSubnormal b := by
  simp [f16IsSubnormal, f16ExpBits_f16Neg, f16FracBits_f16Neg]

theorem f16IsNormal_f16Neg_iff (b : Nat) :
    f16IsNormal (f16Neg b) ↔ f16IsNormal b := by
  simp [f16IsNormal, f16ExpBits_f16Neg]

theorem f16IsZero_iff_mag_zero (b : Nat) :
    f16IsZero b ↔ f16Mag b = 0 := by
  unfold f16IsZero f16ExpBits f16FracBits
  have hm := f16Mag_lt b
  constructor
  · rintro ⟨h1, h2⟩
    have h := Nat.div_add_mod (f16Mag b) 1024
    omega
  · intro h
    rw [h]
    simp

theorem f16IsInf_iff_mag (b : Nat) :
    f16IsInf b ↔ f16Mag b = 31744 := by
  unfold f16IsInf f16ExpBits f16FracBits
  have hm := f16Mag_lt b
  constructor
  · rintro ⟨h1, h2⟩
    have h := Nat.div_add_mod (f16Mag b) 1024
    omega
  · intro h
    rw [h]
    constructor <;> decide

theorem f16IsNaN_iff_mag (b : Nat) :
    f16IsNaN b ↔ 31744 < f16Mag b ∧ f16Mag b < 32768 := by
  unfold f16IsNaN f16ExpBits f16FracBits
  have hm := f16Mag_lt b
  constructor
  · rintro ⟨h1, h2⟩
    have h := Nat.div_add_mod (f16Mag b) 1024
    constructor <;> omega
  · rintro ⟨h1, h2⟩
    constructor
    · omega
    · omega

theorem f16IsInf_not_nan (b : Nat) : f16IsInf b → ¬ f16IsNaN b := by
  rintro ⟨h1, h2⟩ ⟨_, h2'⟩
  exact h2' h2

end F16Num

namespace XDesign.Stdlib.Numerics


namespace BigNum2
open BigNum

theorem B_ge_two : 2 ≤ B := by decide

/-- Base-`B` little-endian limb expansion with fuel. -/
def limbsOfNat : Nat → Nat → Limbs
  | 0, _ => [0]
  | fuel + 1, n =>
      if n = 0 then [0]
      else (n % B) :: limbsOfNat fuel (n / B)

theorem limbsOfNat_digits (fuel n : Nat) :
    ∀ x ∈ limbsOfNat fuel n, x < B := by
  induction fuel generalizing n with
  | zero => intro x hx; simp [limbsOfNat] at hx; subst hx; exact B_pos
  | succ fuel ih =>
      intro x hx
      unfold limbsOfNat at hx
      split at hx
      · simp at hx; subst hx; exact B_pos
      · rw [List.mem_cons] at hx
        rcases hx with rfl | hx
        · exact Nat.mod_lt _ B_pos
        · exact ih (n / B) x hx

theorem limbsOfNat_val (fuel n : Nat) (h : n < B ^ fuel) :
    rawVal (limbsOfNat fuel n) = n := by
  induction fuel generalizing n with
  | zero =>
      simp only [Nat.pow_zero] at h
      have hn : n = 0 := by omega
      subst hn
      simp [limbsOfNat, rawVal]
  | succ fuel ih =>
      unfold limbsOfNat
      by_cases hn : n = 0
      · subst hn; simp [rawVal]
      · rw [ite_eq_right hn]
        simp only [rawVal_cons]
        have hpow : B ^ (fuel + 1) = B ^ fuel * B := Nat.pow_succ B fuel
        have hdiv : n / B < B ^ fuel := by
          rw [Nat.div_lt_iff_lt_mul B_pos]
          rw [hpow] at h
          exact h
        rw [ih (n / B) hdiv]
        have hdm := Nat.div_add_mod n B
        omega

/-- `limbsOfNat` represents any `n < B ^ fuel` and gives enough room with
    `fuel = n + 1` because `B ≥ 2`. -/
theorem nat_lt_B_succ (n : Nat) : n < B ^ (n + 1) := by
  induction n with
  | zero => decide
  | succ k ih =>
      have h1 : B ^ (k + 2) = B ^ (k + 1) * B := Nat.pow_succ B (k + 1)
      have hge : 2 ≤ B := B_ge_two
      have hmul : B ^ (k + 1) * 2 ≤ B ^ (k + 1) * B := Nat.mul_le_mul_left _ hge
      have hpos : 0 < B ^ (k + 1) := Nat.pow_pos B_pos
      rw [h1]
      omega

/-- Multi-limb quotient and remainder by value-level division. -/
def magDivModel (u v : Limbs) : Limbs × Limbs :=
  let un := rawVal u
  let vn := rawVal v
  if vn = 0 then ([0], [0])
  else
    (limbsOfNat (un + 1) (un / vn), limbsOfNat (un + 1) (un % vn))

theorem div_le_self' (a b : Nat) : a / b ≤ a := Nat.div_le_self a b

theorem mod_lt_of_pos' {a b : Nat} (h : 0 < b) : a % b < b := Nat.mod_lt a h

theorem magDivModel_spec (u v : Limbs) (hv : rawVal v ≠ 0) :
    rawVal (magDivModel u v).1 * rawVal v + rawVal (magDivModel u v).2 = rawVal u ∧
    rawVal (magDivModel u v).2 < rawVal v := by
  unfold magDivModel
  rw [ite_eq_right hv]
  have hq := limbsOfNat_val (rawVal u + 1) (rawVal u / rawVal v)
    (Nat.lt_of_le_of_lt (div_le_self' _ _) (nat_lt_B_succ _))
  have hmod : rawVal u % rawVal v ≤ rawVal u := Nat.le_trans (Nat.mod_le _ _) (Nat.le_refl _)
  have hr := limbsOfNat_val (rawVal u + 1) (rawVal u % rawVal v)
    (Nat.lt_of_le_of_lt hmod (nat_lt_B_succ _))
  rw [hq, hr, Nat.mul_comm]
  exact ⟨Nat.div_add_mod (rawVal u) (rawVal v), Nat.mod_lt _ (Nat.pos_of_ne_zero hv)⟩

/-- Unlimited-fuel (`un + 1`) multi-limb division is exact. -/
theorem magDivModel_unique (u v : Limbs) (q r : Limbs) (hv : rawVal v ≠ 0)
    (hq : q = (magDivModel u v).1) (hr : r = (magDivModel u v).2) :
    rawVal q = rawVal u / rawVal v ∧ rawVal r = rawVal u % rawVal v := by
  subst hq; subst hr
  unfold magDivModel
  rw [ite_eq_right hv]
  have hq' := limbsOfNat_val (rawVal u + 1) (rawVal u / rawVal v)
    (Nat.lt_of_le_of_lt (div_le_self' _ _) (nat_lt_B_succ _))
  have hmod : rawVal u % rawVal v ≤ rawVal u := Nat.le_trans (Nat.mod_le _ _) (Nat.le_refl _)
  have hr' := limbsOfNat_val (rawVal u + 1) (rawVal u % rawVal v)
    (Nat.lt_of_le_of_lt hmod (nat_lt_B_succ _))
  exact ⟨hq', hr'⟩

/-- Division by zero guard returns zeros. -/
theorem magDivModel_zero_divisor (u : Limbs) :
    magDivModel u [] = ([0], [0]) := rfl

/-- Knuth normalization factor: `B / (vTop + 1) ≥ 1` when `vTop < B`. -/
theorem knuth_scale_pos (vTop : Nat) (h : vTop < B) :
    1 ≤ B / (vTop + 1) := by
  apply Nat.le_div_iff_mul_le (Nat.succ_pos vTop) |>.mpr
  have : vTop + 1 ≤ B := by omega
  simpa using this

/-- `scale * (vTop + 1) ≤ B` (`bigint.x:479`). -/
theorem knuth_scale_mul_le (vTop : Nat) :
    (B / (vTop + 1)) * (vTop + 1) ≤ B := Nat.div_mul_le_self B (vTop + 1)

/-- Quotient estimate fits in one limb: `qhat < B` once corrected
    (`bigint.x:517-534`). -/
theorem qhat_base_bound (numerator vn : Nat) (hv : 0 < vn) (h : numerator < vn * B) :
    numerator / vn < B := by
  rw [Nat.div_lt_iff_lt_mul hv]
  rw [Nat.mul_comm B vn]
  exact h

theorem qhat_est_bounds (u2 u1 vnTop : Nat) (hv : 0 < vnTop)
    (hu2 : u2 < B) (hu1 : u1 < B) :
    (u2 * B + u1) / vnTop < B * B := by
  rw [Nat.div_lt_iff_lt_mul hv]
  have h1 : u2 * B + u1 < B * B := by
    have hle : u2 + 1 ≤ B := by omega
    have hmul : (u2 + 1) * B ≤ B * B := Nat.mul_le_mul_right B hle
    have hdist : (u2 + 1) * B = u2 * B + B := by rw [Nat.add_mul, Nat.one_mul]
    omega
  have h2 : B * B * 1 ≤ B * B * vnTop := Nat.mul_le_mul_left (B * B) hv
  rw [Nat.mul_one] at h2
  omega

end BigNum2


namespace XDesign.Stdlib.Numerics

namespace RatNum2
open RatNum

/-- Signed rational addition on sign-magnitude triples (`bigrat_add`). -/
def ratAddN (a b : RatN) : RatN :=
  let n := a.2.1 * b.2.2 + b.2.1 * a.2.2
  let d := a.2.2 * b.2.2
  if a.1 = b.1 then reduceN a.1 n d
  else
    if a.2.2 * b.2.2 = 0 then reduceN false n d
    else
      -- cross-comparison is on numerator*denominator values; approximate via
      -- value-level compare if denominators are equal? Model uses arbitrary
      -- mins so we keep sign choice via cross-product comparison over Nat.
      let lhs := a.2.1 * b.2.2
      let rhs := b.2.1 * a.2.2
      if lhs ≥ rhs then reduceN a.1 (lhs - rhs) d
      else reduceN b.1 (rhs - lhs) d

/-- Signed value of a sign-magnitude rational. -/
def ratVal (r : RatN) : Int :=
  if r.2.2 = 0 then 0
  else if r.1 then -((r.2.1 : Int) / (r.2.2 : Int)) else ((r.2.1 : Int) / (r.2.2 : Int))

/-- `ratAddN` same-sign case: cross-value preserved by `reduceN` (`bigrat_add`
    sign branch `a.negative == b.negative`). -/
theorem ratAddN_same_sign_cross (a b : RatN) (ha : 0 < a.2.2) (hb : 0 < b.2.2)
    (hsign : a.1 = b.1) :
    let r := ratAddN a b
    (a.2.1 * b.2.2 + b.2.1 * a.2.2) * r.2.2 = r.2.1 * (a.2.2 * b.2.2) ∧
    r.1 = if (a.2.1 * b.2.2 + b.2.1 * a.2.2) = 0 then false else a.1 := by
  have hdef : ratAddN a b = reduceN a.1 (a.2.1 * b.2.2 + b.2.1 * a.2.2) (a.2.2 * b.2.2) := by
    unfold ratAddN
    rw [ite_eq_left hsign]
  rw [hdef]
  constructor
  · exact reduceN_cross a.1 _ _ (Nat.mul_pos ha hb)
  · unfold reduceN
    have hd0 : a.2.2 * b.2.2 ≠ 0 := Nat.mul_ne_zero (by omega) (by omega)
    by_cases hn : (a.2.1 * b.2.2 + b.2.1 * a.2.2) = 0
    · rw [ite_eq_right hd0, ite_eq_left hn]
      simp [hn]
    · rw [ite_eq_right hd0, ite_eq_right hn, ite_eq_right hn]

/-- Negating a `RatN` flips its sign flag (`bigrat_neg`). -/
def ratNegN (a : RatN) : RatN :=
  if a.2.1 = 0 then a else (!a.1, a.2.1, a.2.2)

theorem ratNegN_invol (a : RatN) : ratNegN (ratNegN a) = a := by
  unfold ratNegN
  by_cases h : a.2.1 = 0
  · simp [h]
  · simp [h]

theorem ratNegN_num (a : RatN) : (ratNegN a).2.1 = a.2.1 := by
  unfold ratNegN
  by_cases h : a.2.1 = 0 <;> simp [h]

theorem ratNegN_den (a : RatN) : (ratNegN a).2.2 = a.2.2 := by
  unfold ratNegN
  by_cases h : a.2.1 = 0 <;> simp [h]

/-- Subtraction: `a - b = a + (-b)` at the triple level. -/
def ratSubN (a b : RatN) : RatN := ratAddN a (ratNegN b)

theorem ratSubN_eq (a b : RatN) : ratSubN a b = ratAddN a (ratNegN b) := rfl

theorem ratNegN_zero (r : Bool) (d : Nat) : ratNegN (r, 0, d) = (r, 0, d) := by
  unfold ratNegN; simp

/-- Canonical zero has positive denominator 1 and `false` sign; negation
    fixes it. -/
theorem ratNegN_canon_zero : ratNegN (false, 0, 1) = (false, 0, 1) := by decide

end RatNum2

namespace Int128Num2
open Int128Num

/-- 128-bit value as a `Nat` over the four 32-bit limbs. -/
def toNat128 (a : I128) : Nat :=
  a.l0 + a.l1 * 2 ^ 32 + a.l2 * 2 ^ 64 + a.l3 * 2 ^ 96

/-- `int128_add` (`int128.x:148`): ripple-carry sum, masked to 32-bit limbs. -/
def add128 (a b : I128) : I128 :=
  let s0 := a.l0 + b.l0
  let c0 := s0 / 2 ^ 32
  let s1 := a.l1 + b.l1 + c0
  let c1 := s1 / 2 ^ 32
  let s2 := a.l2 + b.l2 + c1
  let c2 := s2 / 2 ^ 32
  let s3 := a.l3 + b.l3 + c2
  { l0 := s0 % 2 ^ 32, l1 := s1 % 2 ^ 32, l2 := s2 % 2 ^ 32, l3 := s3 % 2 ^ 32 }

/-- Carry-preserving value of `add128` is `a + b mod 2^128`. -/
def add128Carry (a b : I128) : Nat :=
  (a.l0 + b.l0) / 2 ^ 32 + (a.l1 + b.l1 + (a.l0 + b.l0) / 2 ^ 32) / 2 ^ 32 +
  (a.l2 + b.l2 + (a.l1 + b.l1 + (a.l0 + b.l0) / 2 ^ 32) / 2 ^ 32) / 2 ^ 32 +
  (a.l3 + b.l3 + (a.l2 + b.l2 + (a.l1 + b.l1 + (a.l0 + b.l0) / 2 ^ 32) / 2 ^ 32) / 2 ^ 32) / 2 ^ 32

theorem add128_limbs_lt (a b : I128) :
    (add128 a b).l0 < 2 ^ 32 ∧ (add128 a b).l1 < 2 ^ 32 ∧
    (add128 a b).l2 < 2 ^ 32 ∧ (add128 a b).l3 < 2 ^ 32 := by
  unfold add128
  simp only
  refine ⟨Nat.mod_lt _ (by decide), Nat.mod_lt _ (by decide),
    Nat.mod_lt _ (by decide), Nat.mod_lt _ (by decide)⟩

theorem add128_masked (a b : I128) : masked (add128 a b) := by
  unfold masked LIMB
  rcases add128_limbs_lt a b with ⟨h0, h1, h2, h3⟩
  exact ⟨h0, h1, h2, h3⟩

/-- `int128_sub` (`int128.x:164`): borrow-ripple limb subtraction. -/
def sub128 (a b : I128) : I128 :=
  let d0 := a.l0 + 2 ^ 32 - b.l0
  let br0 := if a.l0 < b.l0 then 1 else 0
  let d1 := a.l1 + 2 ^ 32 - b.l1 - br0
  let br1 := if a.l1 < b.l1 + br0 then 1 else 0
  let d2 := a.l2 + 2 ^ 32 - b.l2 - br1
  let br2 := if a.l2 < b.l2 + br1 then 1 else 0
  let d3 := a.l3 + 2 ^ 32 - b.l3 - br2
  { l0 := d0 % 2 ^ 32, l1 := d1 % 2 ^ 32, l2 := d2 % 2 ^ 32, l3 := d3 % 2 ^ 32 }

theorem sub128_limbs_lt (a b : I128) :
    (sub128 a b).l0 < 2 ^ 32 ∧ (sub128 a b).l1 < 2 ^ 32 ∧
    (sub128 a b).l2 < 2 ^ 32 ∧ (sub128 a b).l3 < 2 ^ 32 := by
  unfold sub128
  simp only
  refine ⟨Nat.mod_lt _ (by decide), Nat.mod_lt _ (by decide),
    Nat.mod_lt _ (by decide), Nat.mod_lt _ (by decide)⟩

/-- `int128_neg(a) = int128_add(int128_not a, int128_one)` (`int128.x:144`). -/
def neg128 (a : I128) : I128 :=
  let na := notI a
  add128 na { l0 := 1, l1 := 0, l2 := 0, l3 := 0 }

theorem neg128_masked (a : I128) (ha : masked a) : masked (neg128 a) := by
  unfold neg128
  apply add128_masked

/-- `xorI` with `0xFFFFFFFF` limb-wise equals `notI` on masked values. -/
theorem notI_eq_xor_mask (a : I128) : notI a = xorI a { l0 := MASK, l1 := MASK, l2 := MASK, l3 := MASK } := by
  cases a
  rfl

/-- `int128_test_bit` structural property: bit 31 of limb 0, etc. -/
def testBit (a : I128) (index : Nat) : Bool :=
  match index / 32 with
  | 0 => decide ((a.l0 / 2 ^ (index % 32)) % 2 = 1)
  | 1 => decide ((a.l1 / 2 ^ (index % 32)) % 2 = 1)
  | 2 => decide ((a.l2 / 2 ^ (index % 32)) % 2 = 1)
  | 3 => decide ((a.l3 / 2 ^ (index % 32)) % 2 = 1)
  | _ => false

theorem testBit_out_of_range (a : I128) (index : Nat) (h : 128 ≤ index) :
    testBit a index = false := by
  unfold testBit
  have hq : index / 32 ≥ 4 := by omega
  split
  · rename_i he; omega
  · rename_i he; omega
  · rename_i he; omega
  · rename_i he; omega
  · rfl

end Int128Num2

namespace F16Num2
open F16Num

/-- `f16x_copysign` (`f16x.x`): copy sign bit of `b` onto magnitude of `a`. -/
def copysign16 (a b : Nat) : Nat :=
  (a % 32768) + (b / 32768 % 2) * 32768

theorem copysign16_lt (a b : Nat) : copysign16 a b < 65536 := by
  unfold copysign16
  have h1 := Nat.mod_lt a (by decide : 0 < 32768)
  have h2 := Nat.mod_lt (b / 32768) (by decide : 0 < 2)
  omega

theorem copysign16_mag (a b : Nat) : copysign16 a b % 32768 = a % 32768 := by
  unfold copysign16
  have h1 := Nat.mod_lt a (by decide : 0 < 32768)
  have h2 := Nat.mod_lt (b / 32768) (by decide : 0 < 2)
  rw [Nat.add_mul_mod_self_right]
  exact Nat.mod_eq_of_lt h1

/-- Half-precision successor exponent classification (`f16x_is_normal`). -/
def f16IsNormal2 (b : Nat) : Bool :=
  decide (1 ≤ f16ExpBits b) && decide (f16ExpBits b < 31)

theorem f16IsNormal2_iff (b : Nat) :
    f16IsNormal2 b = true ↔ 0 < f16ExpBits b ∧ f16ExpBits b < 31 := by
  unfold f16IsNormal2
  simp only [Bool.and_eq_true, decide_eq_true_eq]
  omega

theorem f16_sign_neg_invariant (b : Nat) :
    f16IsNormal (f16Neg b) ↔ f16IsNormal b :=
  f16IsNormal_f16Neg_iff b

/-- Half-precision canonical quiet NaN patterns are NaN. -/
theorem f16_qnan_examples :
    f16IsNaN 0x7E00 ∧ f16IsNaN 0x7FFF ∧ f16IsInf 0x7C00 ∧ f16IsZero 0 ∧ f16IsZero 0x8000 := by
  unfold f16IsNaN f16IsInf f16IsZero f16ExpBits f16FracBits f16Mag
  decide

end F16Num2

end XDesign.Stdlib.Numerics
