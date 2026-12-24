/-
  XDesign.Stdlib.BigintMore
  -------------------------
  Lean 4 model and proofs for further pure operations of X's `bigint`
  module (`stdlib/core/math/bigint.x`), extending `XDesign.Stdlib.Bigint`
  and `XDesign.Stdlib.Numerics` without duplicating their contracts:

  * signed sign-magnitude wrappers (`bigint_is_zero`, `bigint_is_negative`,
    `bigint_sign`, `bigint_negate`, `bigint_compare`, signed multiplication),
  * gcd/lcm laws built on `bigint_gcd` and `bigint_lcm`,
  * parity (`bigint_is_even` / `bigint_is_odd`),
  * the `bigint_mag_mul_add_small` limb step used by `bigint_parse_base`,
  * base 2..36 digit codes, parsing validation and parse/format round-trips
    matching `bigint_parse_base` / `bigint_to_string_base`,
  * concrete decimal/hex parsing and rejection examples.

  Lean core/Init only (no Mathlib). See `formal/ProofLedgerBigintMore.md`.
-/
import XDesign.StdlibNumerics

namespace XDesign.Stdlib.BigintMore

open XDesign.Stdlib.Numerics.BigNum

/-- Canonical sign-magnitude big integer value: sign flag (`true` = negative)
    paired with little-endian base-`10^9` limbs. -/
abbrev SB := Bool × Limbs

/-- Canonical zero pair. -/
def zeroSB : SB := (false, [0])

/-- Canonical/canonical-zero representation invariant: normalized limbs and a
    negative flag only on nonzero magnitude (`bigint_from_limbs`). -/
def BigNorm (p : SB) : Prop :=
  LimbNorm p.2 ∧ (p.1 = true → rawVal p.2 ≠ 0)

theorem LimbNorm_rawVal_zero_iff {ls : Limbs} (h : LimbNorm ls) :
    rawVal ls = 0 ↔ ls = [0] := by
  constructor
  · intro h0
    rcases h.2.2 with hz | ⟨pre, t, hpre, ht⟩
    · exact hz
    · exfalso
      have hge := rawVal_ge_top pre t ht
      rw [hpre] at h0
      have hpos := pow_pos pre.length
      omega
  · intro hl
    subst hl
    rfl

/-! ### Signed wrapper operations (`bigint_is_zero`, `bigint_is_negative`,
    `bigint_sign`, `bigint_negate`, `bigint_mul`) -/

/-- `bigint_is_zero` (`bigint.x:89`): one limb equal to zero. -/
def isZeroBig (p : SB) : Bool := decide (p.2 = [0])

theorem isZeroBig_eq_true_iff (p : SB) : isZeroBig p = true ↔ p.2 = [0] := by
  unfold isZeroBig
  by_cases h : p.2 = [0] <;> simp [h]

theorem isZeroBig_iff_rawVal_zero (p : SB) (hn : LimbNorm p.2) :
    isZeroBig p = true ↔ rawVal p.2 = 0 := by
  rw [isZeroBig_eq_true_iff, LimbNorm_rawVal_zero_iff hn]

/-- `bigint_is_negative` (`bigint.x:93`): negative flag on a nonzero value. -/
def isNegativeBig (p : SB) : Bool := p.1 && !isZeroBig p

theorem isNegativeBig_eq_true_iff (p : SB) :
    isNegativeBig p = true ↔ p.1 = true ∧ p.2 ≠ [0] := by
  unfold isNegativeBig isZeroBig
  by_cases hz : p.2 = [0]
  · simp [hz]
  · simp [hz]

/-- `bigint_sign` (`bigint.x:97`): -1, 0, or 1. -/
def signBig (p : SB) : Int :=
  if isZeroBig p then 0 else if p.1 then -1 else 1

/-- `bigint_negate` (`bigint.x:379`): flip sign through `bigint_from_limbs`. -/
def negBig (p : SB) : SB := Bigint.fromLimbs (!p.1) p.2

/-- `bigint_mul` (`bigint.x:542`) sign wrapper around schoolbook `mulLimbs`. -/
def mulBig (a b : SB) : SB :=
  if isZeroBig a || isZeroBig b then zeroSB
  else Bigint.fromLimbs (a.1 != b.1) (mulLimbs a.2 b.2)

/-- `bigint_add` (`bigint.x:371`) and `bigint_sub` (`bigint.x:375`). -/
def addBig (a b : SB) : SB := addSigned a b false
def subBig (a b : SB) : SB := addSigned a b true

theorem isNegativeBig_iff_sval_neg (p : SB) (hn : BigNorm p) :
    isNegativeBig p = true ↔ sval p < 0 := by
  constructor
  · intro hneg
    rcases (isNegativeBig_eq_true_iff p).mp hneg with ⟨hp1, hpne⟩
    have hraw0 : rawVal p.2 ≠ 0 := by
      intro h0
      exact hpne ((LimbNorm_rawVal_zero_iff hn.1).mp h0)
    have hposp : 0 < rawVal p.2 := Nat.pos_of_ne_zero hraw0
    unfold sval
    rw [hp1]
    simp only [ite_true]
    omega
  · intro hlt
    apply (isNegativeBig_eq_true_iff p).mpr
    constructor
    · cases hp : p.1 with
      | true => rfl
      | false =>
          exfalso
          unfold sval at hlt
          rw [hp] at hlt
          simp at hlt
          omega
    · intro hz
      have h0 : rawVal p.2 = 0 := (LimbNorm_rawVal_zero_iff hn.1).mpr hz
      have hp1 : p.1 = true := by
        cases hp : p.1 with
        | true => rfl
        | false =>
            exfalso
            unfold sval at hlt
            rw [hp] at hlt
            simp at hlt
            omega
      exact hn.2 hp1 h0

theorem signBig_eq (p : SB) (hn : BigNorm p) :
    signBig p = if sval p < 0 then -1 else if sval p = 0 then 0 else 1 := by
  by_cases hz : isZeroBig p = true
  · have hraw0 : rawVal p.2 = 0 := (isZeroBig_iff_rawVal_zero p hn.1).mp hz
    have hsval0 : sval p = 0 := sval_of_rawVal_zero p hraw0
    unfold signBig
    rw [ite_eq_left hz, hsval0]
    simp
  · have hrawNe : rawVal p.2 ≠ 0 := by
      intro h0
      exact hz ((isZeroBig_iff_rawVal_zero p hn.1).mpr h0)
    have hpos : 0 < rawVal p.2 := Nat.pos_of_ne_zero hrawNe
    have hzF : isZeroBig p = false := by
      cases h : isZeroBig p with
      | false => rfl
      | true => exact absurd h hz
    cases hp : p.1 with
    | false =>
        have hsval : sval p = ((rawVal p.2 : Nat) : Int) := by
          simp [sval, hp]
        have hsp_pos : 0 < ((rawVal p.2 : Nat) : Int) := by omega
        have hsp_lt : ¬ sval p < 0 := by rw [hsval]; omega
        have hsp_ne : sval p ≠ 0 := by rw [hsval]; omega
        have hlhs : signBig p = 1 := by simp [signBig, hzF, hp]
        rw [hlhs, ite_eq_right hsp_lt, ite_eq_right hsp_ne]
    | true =>
        have hsval : sval p = -((rawVal p.2 : Nat) : Int) := by
          simp [sval, hp]
        have hlt : -((rawVal p.2 : Nat) : Int) < 0 := by omega
        have hsp_neg : sval p < 0 := by rw [hsval]; exact hlt
        have hlhs : signBig p = -1 := by simp [signBig, hzF, hp]
        rw [hlhs, ite_eq_left hsp_neg]

theorem sval_negBig (p : SB) : sval (negBig p) = - sval p := by
  unfold negBig
  rw [sval_fromLimbs_if]
  unfold sval
  cases p.1 <;> simp

theorem sval_mulBig (a b : SB) (ha : LimbNorm a.2) (hb : LimbNorm b.2) :
    sval (mulBig a b) = sval a * sval b := by
  unfold mulBig
  by_cases hzero : (isZeroBig a || isZeroBig b) = true
  · rw [ite_eq_left hzero]
    rw [Bool.or_eq_true] at hzero
    rcases hzero with hza | hzb
    · have hraw : rawVal a.2 = 0 := (isZeroBig_iff_rawVal_zero a ha).mp hza
      rw [sval_of_rawVal_zero a hraw]
      simp [zeroSB, sval]
    · have hraw : rawVal b.2 = 0 := (isZeroBig_iff_rawVal_zero b hb).mp hzb
      rw [sval_of_rawVal_zero b hraw]
      simp [zeroSB, sval]
  · rw [ite_eq_right hzero]
    have hmul : rawVal (mulLimbs a.2 b.2) = rawVal a.2 * rawVal b.2 :=
      mulLimbs_val a.2 b.2 ha.2.1 hb.2.1 hb.1
    rw [sval_fromLimbs_if, hmul]
    unfold sval
    cases a.1 <;> cases b.1 <;> simp [Int.neg_mul, Int.mul_neg]

theorem mulBig_zero_left (b : SB) : mulBig zeroSB b = zeroSB := by
  unfold mulBig zeroSB isZeroBig
  simp

theorem mulBig_comm_sval (a b : SB) (ha : LimbNorm a.2) (hb : LimbNorm b.2) :
    sval (mulBig a b) = sval (mulBig b a) := by
  rw [sval_mulBig a b ha hb, sval_mulBig b a hb ha, Int.mul_comm]

theorem mulBig_one_left_sval (b : SB) (hb : LimbNorm b.2) :
    sval (mulBig (false, [1]) b) = sval b := by
  have hone : LimbNorm ([1] : Limbs) := by
    refine ⟨by simp, ?_, Or.inr ⟨[], 1, rfl, by decide⟩⟩
    intro x hx
    simp at hx
    subst hx
    decide
  rw [sval_mulBig (false, [1]) b hone hb]
  unfold sval
  simp

theorem addBig_comm_sval (a b : SB) (ha : LimbNorm a.2) (hb : LimbNorm b.2)
    (ha0 : a.1 = true → rawVal a.2 ≠ 0)
    (hb0 : b.1 = true → rawVal b.2 ≠ 0) :
    sval (addBig a b) = sval (addBig b a) := by
  unfold addBig
  rw [addSigned_sval a b false ha hb ha0 hb0,
      addSigned_sval b a false hb ha hb0 ha0]
  simpa using Int.add_comm (sval a) (sval b)

/-! ### Signed comparison (`bigint_compare`) and order laws -/

/-- `bigint_compare` (`bigint.x:265`) on sign-magnitude pairs: sign first,
    magnitude order second, with the order reversed for negatives. -/
def compareSigned (a b : SB) : Int :=
  match a.1, b.1 with
  | false, false => cmpLimbs a.2 b.2
  | true, true => - cmpLimbs a.2 b.2
  | true, false => -1
  | false, true => 1

theorem compareSigned_trichotomy (a b : SB) :
    compareSigned a b = -1 ∨ compareSigned a b = 0 ∨ compareSigned a b = 1 := by
  rcases a with ⟨an, al⟩
  rcases b with ⟨bn, bl⟩
  unfold compareSigned
  cases an <;> cases bn
  · exact cmpLimbs_trichotomy al bl
  · right; right; rfl
  · left; rfl
  · rcases cmpLimbs_trichotomy al bl with h | h | h
    · right; right; show - cmpLimbs al bl = 1; simp [h]
    · right; left; show - cmpLimbs al bl = 0; simp [h]
    · left; show - cmpLimbs al bl = -1; simp [h]

theorem compareSigned_spec (a b : SB) (ha : BigNorm a) (hb : BigNorm b) :
    (compareSigned a b = -1 ↔ sval a < sval b) ∧
    (compareSigned a b = 1 ↔ sval b < sval a) ∧
    (compareSigned a b = 0 ↔ sval a = sval b) := by
  rcases a with ⟨an, al⟩
  rcases b with ⟨bn, bl⟩
  have hcmp := cmpLimbs_spec al bl ha.1 hb.1
  cases an <;> cases bn
  · -- false, false: compare = magnitude compare on non-negative values
    simp [compareSigned, sval]
    refine ⟨?_, ?_, ?_⟩
    · constructor
      · intro h; have := hcmp.1.mp h; omega
      · intro h; exact hcmp.1.mpr (by omega)
    · constructor
      · intro h; have := hcmp.2.1.mp h; omega
      · intro h; exact hcmp.2.1.mpr (by omega)
    · constructor
      · intro h; have := hcmp.2.2.mp h; omega
      · intro h; exact hcmp.2.2.mpr (by omega)
  · -- false, true: positive vs negative -> 1
    have hrb : rawVal bl ≠ 0 := hb.2 rfl
    have hrbpos : 0 < rawVal bl := Nat.pos_of_ne_zero hrb
    have hrbI : (0 : Int) < ((rawVal bl : Nat) : Int) := by omega
    change ((1 : Int) = -1 ↔ ((rawVal al : Nat) : Int) < -((rawVal bl : Nat) : Int)) ∧
      ((1 : Int) = 1 ↔ -((rawVal bl : Nat) : Int) < ((rawVal al : Nat) : Int)) ∧
      ((1 : Int) = 0 ↔ ((rawVal al : Nat) : Int) = -((rawVal bl : Nat) : Int))
    refine ⟨?_, ?_, ?_⟩
    · constructor <;> intro h <;> omega
    · constructor <;> intro h <;> omega
    · constructor <;> intro h <;> omega
  · -- true, false: negative vs positive -> -1
    have hra : rawVal al ≠ 0 := ha.2 rfl
    have hrapos : 0 < rawVal al := Nat.pos_of_ne_zero hra
    have hraI : (0 : Int) < ((rawVal al : Nat) : Int) := by omega
    change ((-1 : Int) = -1 ↔ -((rawVal al : Nat) : Int) < ((rawVal bl : Nat) : Int)) ∧
      ((-1 : Int) = 1 ↔ ((rawVal bl : Nat) : Int) < -((rawVal al : Nat) : Int)) ∧
      ((-1 : Int) = 0 ↔ -((rawVal al : Nat) : Int) = ((rawVal bl : Nat) : Int))
    refine ⟨?_, ?_, ?_⟩
    · constructor <;> intro h <;> omega
    · constructor <;> intro h <;> omega
    · constructor <;> intro h <;> omega
  · -- true, true: compare = -magnitude compare on negatives
    simp [compareSigned, sval]
    refine ⟨?_, ?_, ?_⟩
    · constructor
      · intro h
        have hc : cmpLimbs al bl = 1 := by omega
        have hlt := hcmp.2.1.mp hc
        omega
      · intro h
        have hgt : rawVal bl < rawVal al := by omega
        have hc := hcmp.2.1.mpr hgt
        omega
    · constructor
      · intro h
        have hc : cmpLimbs al bl = -1 := by omega
        have hlt := hcmp.1.mp hc
        omega
      · intro h
        have hlt : rawVal al < rawVal bl := by omega
        have hc := hcmp.1.mpr hlt
        omega
    · constructor
      · intro h
        have hc : cmpLimbs al bl = 0 := by omega
        have heq := hcmp.2.2.mp hc
        omega
      · intro h
        have heq : rawVal al = rawVal bl := by omega
        have hc := hcmp.2.2.mpr heq
        omega

theorem compareSigned_refl (a : SB) (ha : BigNorm a) :
    compareSigned a a = 0 := by
  exact (compareSigned_spec a a ha ha).2.2.mpr rfl

theorem compareSigned_antisymm (a b : SB) (ha : BigNorm a) (hb : BigNorm b) :
    compareSigned b a = - compareSigned a b := by
  have hsab := compareSigned_spec a b ha hb
  have hsba := compareSigned_spec b a hb ha
  rcases compareSigned_trichotomy a b with h | h | h
  · -- a < b
    have hlt := hsab.1.mp h
    have hgt : sval a < sval b := hlt
    have hba : compareSigned b a = 1 := hsba.2.1.mpr hgt
    simp [hba, h]
  · -- equal
    have heq := hsab.2.2.mp h
    have hba : compareSigned b a = 0 := hsba.2.2.mpr heq.symm
    simp [hba, h]
  · -- a > b
    have hgt := hsab.2.1.mp h
    have hba : compareSigned b a = -1 := hsba.1.mpr hgt
    simp [hba, h]

theorem compareSigned_trans_le (a b c : SB) (ha : BigNorm a) (hb : BigNorm b)
    (hc : BigNorm c)
    (hab : compareSigned a b ≤ 0) (hbc : compareSigned b c ≤ 0) :
    compareSigned a c ≤ 0 := by
  have hsab := compareSigned_spec a b ha hb
  have hsbc := compareSigned_spec b c hb hc
  have hsac := compareSigned_spec a c ha hc
  have habval : sval a ≤ sval b := by
    rcases compareSigned_trichotomy a b with h | h | h
    · have := hsab.1.mp h; omega
    · have := hsab.2.2.mp h; omega
    · exfalso; omega
  have hbcval : sval b ≤ sval c := by
    rcases compareSigned_trichotomy b c with h | h | h
    · have := hsbc.1.mp h; omega
    · have := hsbc.2.2.mp h; omega
    · exfalso; omega
  rcases compareSigned_trichotomy a c with h | h | h
  · omega
  · omega
  · have := hsac.2.1.mp h; omega

/-! ### GCD and LCM laws (`bigint_gcd`, `bigint_lcm`) -/

theorem gcdLoop_zero_left (y : Nat) : Bigint.gcdLoop 0 y = y := by
  rw [Bigint.gcdLoop_eq, Nat.gcd_zero_left]

theorem gcdLoop_dvd_left (x y : Nat) : Bigint.gcdLoop x y ∣ x := by
  rw [Bigint.gcdLoop_eq]
  exact Nat.gcd_dvd_left x y

theorem gcdLoop_dvd_right (x y : Nat) : Bigint.gcdLoop x y ∣ y := by
  rw [Bigint.gcdLoop_eq]
  exact Nat.gcd_dvd_right x y

theorem gcdLoop_pos (x y : Nat) (h : x ≠ 0 ∨ y ≠ 0) :
    0 < Bigint.gcdLoop x y := by
  rw [Bigint.gcdLoop_eq]
  rcases h with hx | hy
  · exact Nat.gcd_pos_of_pos_left y (Nat.pos_of_ne_zero hx)
  · exact Nat.gcd_pos_of_pos_right x (Nat.pos_of_ne_zero hy)

theorem gcdLoop_greatest (d x y : Nat) (hx : d ∣ x) (hy : d ∣ y) :
    d ∣ Bigint.gcdLoop x y := by
  rw [Bigint.gcdLoop_eq]
  exact Nat.dvd_gcd hx hy

/-- `bigint_lcm` (`bigint.x:871`) magnitude: zero if either operand is zero,
    otherwise `(a / gcd a b) * b`. -/
def lcmNat (a b : Nat) : Nat :=
  if a = 0 ∨ b = 0 then 0 else (a / Nat.gcd a b) * b

theorem lcmNat_eq_nat_lcm (a b : Nat) : lcmNat a b = Nat.lcm a b := by
  unfold lcmNat
  by_cases hzero : a = 0 ∨ b = 0
  · rw [ite_eq_left hzero]
    rcases hzero with ha | hb
    · subst ha; exact (Nat.lcm_zero_left b).symm
    · subst hb; exact (Nat.lcm_zero_right a).symm
  · rw [ite_eq_right hzero]
    have ha0 : a ≠ 0 := by intro h; exact hzero (Or.inl h)
    have hb0 : b ≠ 0 := by intro h; exact hzero (Or.inr h)
    have hgpos : 0 < Nat.gcd a b :=
      Nat.gcd_pos_of_pos_left b (Nat.pos_of_ne_zero ha0)
    have hga : Nat.gcd a b * (a / Nat.gcd a b) = a :=
      Nat.mul_div_cancel' (Nat.gcd_dvd_left a b)
    have hcalc : Nat.gcd a b * ((a / Nat.gcd a b) * b) = a * b := by
      rw [← Nat.mul_assoc, hga]
    have hlcm : Nat.gcd a b * Nat.lcm a b = a * b := Nat.gcd_mul_lcm a b
    exact Nat.eq_of_mul_eq_mul_left hgpos (hcalc.trans hlcm.symm)

theorem lcmNat_zero_left (b : Nat) : lcmNat 0 b = 0 := by
  rw [lcmNat_eq_nat_lcm, Nat.lcm_zero_left]

theorem lcmNat_zero_right (a : Nat) : lcmNat a 0 = 0 := by
  rw [lcmNat_eq_nat_lcm, Nat.lcm_zero_right]

theorem lcmNat_comm (a b : Nat) : lcmNat a b = lcmNat b a := by
  rw [lcmNat_eq_nat_lcm, lcmNat_eq_nat_lcm, Nat.lcm_comm]

theorem lcmNat_pos {a b : Nat} (ha : 0 < a) (hb : 0 < b) : 0 < lcmNat a b := by
  rw [lcmNat_eq_nat_lcm]
  exact Nat.lcm_pos ha hb

theorem lcmNat_mul_gcd (a b : Nat) : Nat.gcd a b * lcmNat a b = a * b := by
  rw [lcmNat_eq_nat_lcm]
  exact Nat.gcd_mul_lcm a b

/-! ### Parity (`bigint_is_even`, `bigint_is_odd`) -/

/-- `bigint_is_even` (`bigint.x:796`): low limb parity. -/
def isEvenBig (p : SB) : Bool := (p.2.headD 0) % 2 == 0

/-- `bigint_is_odd` (`bigint.x:800`): negated evenness. -/
def isOddBig (p : SB) : Bool := !isEvenBig p

theorem rawVal_mod_two_headD (ls : Limbs) :
    rawVal ls % 2 = ls.headD 0 % 2 := by
  induction ls with
  | nil => rfl
  | cons l rest ih =>
      change (l + B * rawVal rest) % 2 = l % 2
      have hB : B = 2 * (B / 2) := by decide
      rw [hB, Nat.mul_assoc]
      exact Nat.add_mul_mod_self_left l 2 ((B / 2) * rawVal rest)

theorem isEvenBig_iff_even (p : SB) :
    isEvenBig p = true ↔ rawVal p.2 % 2 = 0 := by
  unfold isEvenBig
  rw [beq_iff_eq, rawVal_mod_two_headD]

theorem isOddBig_iff_odd (p : SB) :
    isOddBig p = true ↔ rawVal p.2 % 2 ≠ 0 := by
  by_cases h : isEvenBig p = true
  · have h2 : isOddBig p = false := by simp [isOddBig, h]
    have hraw : rawVal p.2 % 2 = 0 := (isEvenBig_iff_even p).mp h
    simp [h2, hraw]
  · have h2 : isOddBig p = true := by
      cases he : isEvenBig p with
      | false => simp [isOddBig, he]
      | true => exact absurd he h
    have hraw : rawVal p.2 % 2 ≠ 0 := by
      intro h0
      exact h ((isEvenBig_iff_even p).mpr h0)
    simp [h2, hraw]

theorem isEvenBig_negBig (p : SB) : isEvenBig (negBig p) = isEvenBig p := by
  have hraw : rawVal (negBig p).2 = rawVal p.2 := by
    unfold negBig
    exact rawVal_fromLimbs_local _ _
  have hp := isEvenBig_iff_even p
  have hn := isEvenBig_iff_even (negBig p)
  by_cases hb : isEvenBig p = true
  · have hb' : isEvenBig (negBig p) = true := by
      apply hn.mpr
      rw [hraw]
      exact hp.mp hb
    rw [hb, hb']
  · have hbf : isEvenBig p = false := by
      cases he : isEvenBig p with
      | false => rfl
      | true => exact absurd he hb
    have hb' : isEvenBig (negBig p) = false := by
      cases he : isEvenBig (negBig p) with
      | false => rfl
      | true =>
          have hr : rawVal (negBig p).2 % 2 = 0 := hn.mp he
          have hrp : rawVal p.2 % 2 = 0 := by rw [← hraw]; exact hr
          exact absurd (hp.mpr hrp) hb
    rw [hb', hbf]

/-! ### Small limb multiply-add and base 2..36 parsing/formatting -/

/-- `bigint_mag_mul_add_small` (`bigint.x:936`): `a * factor + addend`
    limb-wise with carry `addend`. -/
def mulAddSmall (xs : Limbs) (factor addend : Nat) : Limbs :=
  let r := Bigint.mulLimbLoop xs factor addend
  Bigint.trimLimbs (if r = [] then [0] else r)

theorem mulAddSmall_val (xs : Limbs) (factor addend : Nat) :
    rawVal (mulAddSmall xs factor addend) = rawVal xs * factor + addend := by
  unfold mulAddSmall
  dsimp only
  have hloop : rawVal (Bigint.mulLimbLoop xs factor addend) =
      rawVal xs * factor + addend := by
    simpa only [bigint_rawVal_eq] using Bigint.mulLimbLoop_val xs factor addend
  by_cases he : Bigint.mulLimbLoop xs factor addend = []
  · rw [ite_eq_left he]
    have hval : rawVal xs * factor + addend = 0 := by
      rw [← hloop, he]
      rfl
    rw [rawVal_trimLimbs_local, hval]
    rfl
  · rw [ite_eq_right he]
    rw [rawVal_trimLimbs_local]
    exact hloop

/-- Parse-side digit decoding of `bigint_parse_base` (`bigint.x:997`):
    ASCII `0-9`, lowercase `a-z`, or uppercase `A-Z` to a digit value. -/
def digitValue (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 97 ≤ c ∧ c ≤ 122 then some (c - 97 + 10)
  else if 65 ≤ c ∧ c ≤ 90 then some (c - 65 + 10)
  else none

/-- Format-side digit encoding of `bigint_to_string_base` (`bigint.x:1027`). -/
def digitCode (upper : Bool) (d : Nat) : Nat :=
  if d < 10 then 48 + d
  else
    match upper with
    | true => 65 + d - 10
    | false => 97 + d - 10

theorem digitValue_digitCode (upper : Bool) (d : Nat) (hd : d < 36) :
    digitValue (digitCode upper d) = some d := by
  unfold digitCode digitValue
  by_cases h10 : d < 10
  · rw [ite_eq_left h10]
    have hc : 48 ≤ 48 + d ∧ 48 + d ≤ 57 := by omega
    rw [ite_eq_left hc]
    congr 1
    omega
  · rw [ite_eq_right h10]
    have hge : 10 ≤ d := by omega
    cases upper
    · dsimp only
      have hc1 : ¬ (48 ≤ 97 + d - 10 ∧ 97 + d - 10 ≤ 57) := by omega
      have hc2 : 97 ≤ 97 + d - 10 ∧ 97 + d - 10 ≤ 122 := by omega
      rw [ite_eq_right hc1, ite_eq_left hc2]
      congr 1
      omega
    · dsimp only
      have hc1 : ¬ (48 ≤ 65 + d - 10 ∧ 65 + d - 10 ≤ 57) := by omega
      have hc2 : ¬ (97 ≤ 65 + d - 10 ∧ 65 + d - 10 ≤ 122) := by omega
      have hc3 : 65 ≤ 65 + d - 10 ∧ 65 + d - 10 ≤ 90 := by omega
      rw [ite_eq_right hc1, ite_eq_right hc2, ite_eq_left hc3]
      congr 1
      omega

theorem digitValue_lt_36 (c d : Nat) (h : digitValue c = some d) : d < 36 := by
  unfold digitValue at h
  by_cases h1 : 48 ≤ c ∧ c ≤ 57
  · rw [ite_eq_left h1] at h
    simp at h
    omega
  · rw [ite_eq_right h1] at h
    by_cases h2 : 97 ≤ c ∧ c ≤ 122
    · rw [ite_eq_left h2] at h
      simp at h
      omega
    · rw [ite_eq_right h2] at h
      by_cases h3 : 65 ≤ c ∧ c ≤ 90
      · rw [ite_eq_left h3] at h
        simp at h
        omega
      · rw [ite_eq_right h3] at h
        simp at h

theorem digitValue_rejects_out_of_range (c : Nat) (h : c < 48 ∨ 122 < c) :
    digitValue c = none := by
  unfold digitValue
  by_cases h1 : 48 ≤ c ∧ c ≤ 57
  · omega
  · rw [ite_eq_right h1]
    by_cases h2 : 97 ≤ c ∧ c ≤ 122
    · omega
    · rw [ite_eq_right h2]
      by_cases h3 : 65 ≤ c ∧ c ≤ 90
      · omega
      · rw [ite_eq_right h3]

/-- Left-to-right numeric accumulation of `bigint_parse_base`. -/
def parseNatAux (base : Nat) : Nat → List Nat → Option Nat
  | acc, [] => some acc
  | acc, c :: cs =>
      match digitValue c with
      | none => none
      | some d =>
          if d < base then parseNatAux base (acc * base + d) cs
          else none

theorem parseNatAux_append (base acc : Nat) (cs ts : List Nat) :
    parseNatAux base acc (cs ++ ts) =
      match parseNatAux base acc cs with
      | none => none
      | some v => parseNatAux base v ts := by
  induction cs generalizing acc with
  | nil => rfl
  | cons c cs ih =>
      simp only [List.cons_append]
      cases hv : digitValue c with
      | none => simp [parseNatAux, hv]
      | some d =>
          by_cases hd : d < base
          · simp [parseNatAux, hv, hd, ih (acc * base + d)]
          · simp [parseNatAux, hv, hd]

/-- Fuel-bounded most-significant-first base-`base` digit codes
    (`bigint_to_string_base` digit extraction). -/
def formatNatFuel (base : Nat) (upper : Bool) : Nat → Nat → List Nat
  | 0, _ => []
  | fuel + 1, n =>
      if n = 0 then []
      else formatNatFuel base upper fuel (n / base) ++ [digitCode upper (n % base)]

/-- Canonical base-`base` digit string of `n`, `"0"` for zero. -/
def formatNatBase (base : Nat) (upper : Bool) (n : Nat) : List Nat :=
  if n = 0 then [48] else formatNatFuel base upper n n

theorem parseNatAux_formatNatFuel (base : Nat) (upper : Bool) (fuel n acc : Nat)
    (hb2 : 2 ≤ base) (hb36 : base ≤ 36) (hfuel : n < base ^ fuel) :
    parseNatAux base acc (formatNatFuel base upper fuel n) =
      some (acc * base ^ (formatNatFuel base upper fuel n).length + n) := by
  induction fuel generalizing n acc with
  | zero =>
      simp only [Nat.pow_zero] at hfuel
      have hn : n = 0 := by omega
      subst hn
      simp [formatNatFuel, parseNatAux]
  | succ fuel ih =>
      unfold formatNatFuel
      by_cases hn : n = 0
      · subst hn
        simp [parseNatAux]
      · rw [ite_eq_right hn]
        have hq : n / base < base ^ fuel := by
          apply Nat.div_lt_of_lt_mul
          rw [Nat.mul_comm]
          simp only [Nat.pow_succ] at hfuel
          exact hfuel
        have hd : n % base < base := Nat.mod_lt n (by omega)
        have hd36 : n % base < 36 := by omega
        have hrec := ih (n / base) acc hq
        have hmod : (n / base) * base + n % base = n := by
          have h := Nat.div_add_mod n base
          rw [Nat.mul_comm] at h
          exact h
        have happ := parseNatAux_append base acc
          (formatNatFuel base upper fuel (n / base)) [digitCode upper (n % base)]
        rw [happ]
        have hsingle : parseNatAux base (acc * base ^
              (formatNatFuel base upper fuel (n / base)).length + (n / base))
              [digitCode upper (n % base)] =
              some ((acc * base ^
                (formatNatFuel base upper fuel (n / base)).length + (n / base)) * base
                + n % base) := by
          unfold parseNatAux
          rw [digitValue_digitCode upper (n % base) hd36]
          dsimp only
          rw [ite_eq_left hd]
          rfl
        rw [hrec]
        dsimp only
        rw [hsingle]
        congr 1
        rw [List.length_append, List.length_singleton]
        calc
          (acc * base ^ (formatNatFuel base upper fuel (n / base)).length +
              n / base) * base + n % base
              = acc * (base ^ (formatNatFuel base upper fuel (n / base)).length * base)
                  + ((n / base) * base + n % base) := by
                rw [Nat.add_mul, Nat.mul_assoc]
                ac_rfl
          _ = acc * base ^ ((formatNatFuel base upper fuel (n / base)).length + 1) + n := by
                rw [← Nat.pow_succ, hmod]

theorem parseNatAux_formatNatBase (base : Nat) (upper : Bool) (n : Nat)
    (hb2 : 2 ≤ base) (hb36 : base ≤ 36) :
    parseNatAux base 0 (formatNatBase base upper n) = some n := by
  unfold formatNatBase
  by_cases hn : n = 0
  · rw [ite_eq_left hn]
    subst hn
    have hbpos : 0 < base := by omega
    simp [parseNatAux, digitValue, hbpos]
  · rw [ite_eq_right hn]
    have hfuel : n < base ^ n := Nat.lt_pow_self (n := n) (a := base) (by omega)
    have h := parseNatAux_formatNatFuel base upper n n 0 hb2 hb36 hfuel
    simpa using h

/-- Limb accumulator of `bigint_parse_base` (`bigint.x:993`): decode each
    character, reject invalid digits, multiply the accumulator by `base`
    and add the digit with `mulAddSmall`. -/
def parseBaseAux (base : Nat) : Limbs → List Nat → Option Limbs
  | acc, [] => some acc
  | acc, c :: cs =>
      match digitValue c with
      | none => none
      | some d =>
          if d < base then parseBaseAux base (mulAddSmall acc base d) cs
          else none

theorem parseBaseAux_val (base : Nat) (acc : Limbs) (cs : List Nat) (out : Limbs)
    (h : parseBaseAux base acc cs = some out) :
    parseNatAux base (rawVal acc) cs = some (rawVal out) := by
  induction cs generalizing acc out with
  | nil =>
      have hacc : acc = out := by simpa [parseBaseAux] using h
      subst out
      simp [parseNatAux]
  | cons c cs ih =>
      cases hv : digitValue c with
      | none => simp [parseBaseAux, hv] at h
      | some d =>
          by_cases hd : d < base
          · have h' : parseBaseAux base (mulAddSmall acc base d) cs = some out := by
              simpa [parseBaseAux, hv, hd] using h
            have hrec := ih (mulAddSmall acc base d) out h'
            rw [mulAddSmall_val] at hrec
            simpa [parseNatAux, hv, hd] using hrec
          · simp [parseBaseAux, hv, hd] at h

theorem parseBaseAux_complete (base : Nat) (acc : Limbs) (cs : List Nat) (v : Nat)
    (h : parseNatAux base (rawVal acc) cs = some v) :
    ∃ out : Limbs, parseBaseAux base acc cs = some out ∧ rawVal out = v := by
  induction cs generalizing acc v with
  | nil =>
      exact ⟨acc, rfl, by simpa [parseNatAux] using h⟩
  | cons c cs ih =>
      cases hv : digitValue c with
      | none => simp [parseNatAux, hv] at h
      | some d =>
          by_cases hd : d < base
          · have h' : parseNatAux base (rawVal acc * base + d) cs = some v := by
              simpa [parseNatAux, hv, hd] using h
            have hacc : rawVal (mulAddSmall acc base d) = rawVal acc * base + d :=
              mulAddSmall_val acc base d
            have h'2 : parseNatAux base (rawVal (mulAddSmall acc base d)) cs = some v := by
              rw [hacc]
              exact h'
            rcases ih (mulAddSmall acc base d) v h'2 with ⟨out, hp, hr⟩
            refine ⟨out, ?_, hr⟩
            simpa [parseBaseAux, hv, hd] using hp
          · simp [parseNatAux, hv, hd] at h

theorem parseBaseAux_formatNatBase (base : Nat) (upper : Bool) (n : Nat)
    (hb2 : 2 ≤ base) (hb36 : base ≤ 36) :
    ∃ out : Limbs, parseBaseAux base [0] (formatNatBase base upper n) = some out ∧
      rawVal out = n := by
  have hnat := parseNatAux_formatNatBase base upper n hb2 hb36
  exact parseBaseAux_complete base [0] (formatNatBase base upper n) n
    (by simpa using hnat)

/-- Sign/digit body of `bigint_parse_base`. -/
def parseBaseDigits (base : Nat) (neg : Bool) (cs : List Nat) : Option SB :=
  match parseBaseAux base [0] cs with
  | none => none
  | some ls => some (Bigint.fromLimbs neg ls)

/-- `bigint_parse_base` (`bigint.x:966`) with optional leading sign and base
    range validation (`2..36`, nonempty input, valid digits). -/
def parseBaseSigned (base : Nat) (cs : List Nat) : Option SB :=
  if base < 2 ∨ 36 < base then none
  else
    match cs with
    | [] => none
    | c :: rest =>
        if c = 45 then
          if rest = [] then none else parseBaseDigits base true rest
        else if c = 43 then
          if rest = [] then none else parseBaseDigits base false rest
        else parseBaseDigits base false cs

/-- `bigint_to_string_base` (`bigint.x:1015`) sign + canonical base-`base`
    digits for magnitude (base validity is the caller's contract). -/
def formatBase (base : Nat) (upper : Bool) (p : SB) : List Nat :=
  (if isNegativeBig p then [45] else []) ++
    formatNatBase base upper (rawVal p.2)

theorem parseBase_formatBase (base : Nat) (upper : Bool) (p : SB)
    (hb2 : 2 ≤ base) (hb36 : base ≤ 36) :
    ∃ p' : SB, parseBaseSigned base (formatBase base upper p) = some p' ∧
      sval p' = sval p := by
  have hguard : ¬ (base < 2 ∨ 36 < base) := by omega
  have hfmt := parseBaseAux_formatNatBase base upper (rawVal p.2) hb2 hb36
  rcases hfmt with ⟨out, hparse, hval⟩
  have hrest_ne : formatNatBase base upper (rawVal p.2) ≠ [] := by
    unfold formatNatBase
    by_cases h0 : rawVal p.2 = 0
    · rw [ite_eq_left h0]
      simp
    · rw [ite_eq_right h0]
      have hm1 : rawVal p.2 = (rawVal p.2 - 1) + 1 := by omega
      have hm1ne : (rawVal p.2 - 1) + 1 ≠ 0 := by omega
      rw [hm1]
      unfold formatNatFuel
      rw [ite_eq_right hm1ne]
      simp
  have hchars : ∀ c ∈ formatNatBase base upper (rawVal p.2), 48 ≤ c := by
    intro c hc
    unfold formatNatBase at hc
    by_cases h0 : rawVal p.2 = 0
    · rw [ite_eq_left h0] at hc
      simp at hc
      subst hc
      decide
    · rw [ite_eq_right h0] at hc
      have hfuelch : ∀ (fuel m : Nat) (c : Nat),
          c ∈ formatNatFuel base upper fuel m → 48 ≤ c := by
        intro fuel
        induction fuel with
        | zero =>
            intro m c hmem
            have hnil : formatNatFuel base upper 0 m = [] := rfl
            rw [hnil] at hmem
            exact absurd hmem (by simp)
        | succ fuel ih =>
            intro m c hmem
            unfold formatNatFuel at hmem
            by_cases hm : m = 0
            · rw [ite_eq_left hm] at hmem
              simp at hmem
            · rw [ite_eq_right hm] at hmem
              simp only [List.mem_append, List.mem_singleton] at hmem
              rcases hmem with hm1 | rfl
              · exact ih (m / base) c hm1
              · unfold digitCode
                by_cases h10 : m % base < 10
                · rw [ite_eq_left h10]
                  omega
                · rw [ite_eq_right h10]
                  cases upper <;> dsimp only <;> omega
      exact hfuelch (rawVal p.2) (rawVal p.2) c hc
  by_cases hneg : isNegativeBig p = true
  · have hp1 : p.1 = true := (isNegativeBig_eq_true_iff p).mp hneg |>.1
    refine ⟨Bigint.fromLimbs true out, ?_, ?_⟩
    · unfold formatBase
      rw [ite_eq_left hneg]
      change parseBaseSigned base (45 :: formatNatBase base upper (rawVal p.2)) =
        some (Bigint.fromLimbs true out)
      unfold parseBaseSigned
      rw [ite_eq_right hguard]
      dsimp only
      rw [ite_eq_left rfl, ite_eq_right hrest_ne]
      unfold parseBaseDigits
      rw [hparse]
    · rw [sval_fromLimbs_if, ite_eq_left (by decide : true = true)]
      rw [hval]
      unfold sval
      rw [hp1, ite_eq_left (by decide : true = true)]
  · have hcons : ∃ c rest', formatNatBase base upper (rawVal p.2) = c :: rest' := by
      cases h : formatNatBase base upper (rawVal p.2) with
      | nil => exact absurd h hrest_ne
      | cons c rest' => exact ⟨c, rest', rfl⟩
    rcases hcons with ⟨c, rest', hrestEq⟩
    have hc48 : 48 ≤ c := hchars c (by rw [hrestEq]; simp)
    have hc45 : c ≠ 45 := by omega
    have hc43 : c ≠ 43 := by omega
    refine ⟨Bigint.fromLimbs false out, ?_, ?_⟩
    · unfold formatBase
      rw [ite_eq_right hneg]
      change parseBaseSigned base (formatNatBase base upper (rawVal p.2)) =
        some (Bigint.fromLimbs false out)
      rw [hrestEq]
      unfold parseBaseSigned
      rw [ite_eq_right hguard]
      dsimp only
      rw [ite_eq_right hc45, ite_eq_right hc43]
      unfold parseBaseDigits
      rw [← hrestEq]
      rw [hparse]
    · rw [sval_fromLimbs_false, hval]
      by_cases hp1 : p.1 = true
      · have hp0 : p.2 = [0] := by
          by_cases hne : p.2 = [0]
          · exact hne
          · exfalso
            exact hneg ((isNegativeBig_eq_true_iff p).mpr ⟨hp1, hne⟩)
        unfold sval
        rw [hp1, hp0, ite_eq_left (by decide : true = true)]
        simp [rawVal]
      · have hpF : p.1 = false := by
          cases h : p.1 with
          | false => rfl
          | true => exact absurd h hp1
        unfold sval
        rw [hpF, ite_eq_right (by decide : ¬ (false = true))]

theorem formatNatBase_chars_valid (base : Nat) (upper : Bool) (n : Nat)
    (hb2 : 2 ≤ base) (hb36 : base ≤ 36) :
    ∀ c ∈ formatNatBase base upper n, 48 ≤ c ∧ c ≤ 122 := by
  intro c hc
  unfold formatNatBase at hc
  by_cases h0 : n = 0
  · rw [ite_eq_left h0] at hc
    simp at hc
    subst hc
    decide
  · rw [ite_eq_right h0] at hc
    have hfuel : ∀ (fuel m : Nat) (c : Nat),
        c ∈ formatNatFuel base upper fuel m → 48 ≤ c ∧ c ≤ 122 := by
      intro fuel
      induction fuel with
      | zero =>
          intro m c hmem
          have hnil : formatNatFuel base upper 0 m = [] := rfl
          rw [hnil] at hmem
          exact absurd hmem (by simp)
      | succ fuel ih =>
          intro m c hmem
          unfold formatNatFuel at hmem
          by_cases hm : m = 0
          · rw [ite_eq_left hm] at hmem
            simp at hmem
          · rw [ite_eq_right hm] at hmem
            simp only [List.mem_append, List.mem_singleton] at hmem
            rcases hmem with hm1 | rfl
            · exact ih (m / base) c hm1
            · have hd : m % base < base := Nat.mod_lt m (by omega)
              have hd36 : m % base < 36 := by omega
              unfold digitCode
              by_cases h10 : m % base < 10
              · rw [ite_eq_left h10]; omega
              · rw [ite_eq_right h10]
                cases upper <;> dsimp only <;> omega
    exact hfuel n n c hc

theorem parseBaseAux_rejects_invalid_char (base : Nat) (acc : Limbs) (c : Nat)
    (rest : List Nat) (h : digitValue c = none) :
    parseBaseAux base acc (c :: rest) = none := by
  simp [parseBaseAux, h]

theorem parseBaseAux_rejects_digit_ge_base (base : Nat) (acc : Limbs) (c d : Nat)
    (rest : List Nat) (hv : digitValue c = some d) (hd : base ≤ d) :
    parseBaseAux base acc (c :: rest) = none := by
  have hnot : ¬ d < base := by omega
  simp [parseBaseAux, hv, hnot]

theorem parseBase_decimal_example :
    ∃ p : SB, parseBaseSigned 10 [49, 50, 51] = some p ∧ sval p = 123 := by
  have hnat : parseNatAux 10 0 [49, 50, 51] = some 123 := by
    simp [parseNatAux, digitValue]
  rcases parseBaseAux_complete 10 [0] [49, 50, 51] 123
      (by simpa using hnat) with ⟨out, hp, hval⟩
  refine ⟨Bigint.fromLimbs false out, ?_, ?_⟩
  · unfold parseBaseSigned
    rw [ite_eq_right (by decide : ¬ (10 < 2 ∨ 36 < 10))]
    dsimp only
    rw [ite_eq_right (by decide : ¬ (49 = 45)),
        ite_eq_right (by decide : ¬ (49 = 43))]
    unfold parseBaseDigits
    rw [hp]
  · rw [sval_fromLimbs_false, hval]
    rfl

theorem parseBase_hex_example :
    ∃ p : SB, parseBaseSigned 16 [102, 102] = some p ∧ sval p = 255 := by
  have hnat : parseNatAux 16 0 [102, 102] = some 255 := by
    simp [parseNatAux, digitValue]
  rcases parseBaseAux_complete 16 [0] [102, 102] 255
      (by simpa using hnat) with ⟨out, hp, hval⟩
  refine ⟨Bigint.fromLimbs false out, ?_, ?_⟩
  · unfold parseBaseSigned
    rw [ite_eq_right (by decide : ¬ (16 < 2 ∨ 36 < 16))]
    dsimp only
    rw [ite_eq_right (by decide : ¬ (102 = 45)),
        ite_eq_right (by decide : ¬ (102 = 43))]
    unfold parseBaseDigits
    rw [hp]
  · rw [sval_fromLimbs_false, hval]
    rfl

theorem parseBaseSigned_rejects_bad_inputs :
    (∀ cs, parseBaseSigned 1 cs = none) ∧
    (∀ cs, parseBaseSigned 37 cs = none) ∧
    parseBaseSigned 10 [] = none ∧
    parseBaseSigned 10 [45] = none := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro cs
    unfold parseBaseSigned
    rw [ite_eq_left (by decide : 1 < 2 ∨ 36 < 1)]
  · intro cs
    unfold parseBaseSigned
    rw [ite_eq_left (by decide : 37 < 2 ∨ 36 < 37)]
  · unfold parseBaseSigned
    rw [ite_eq_right (by decide : ¬ (10 < 2 ∨ 36 < 10))]
  · unfold parseBaseSigned
    rw [ite_eq_right (by decide : ¬ (10 < 2 ∨ 36 < 10))]
    dsimp only
    rw [ite_eq_left rfl, ite_eq_left rfl]

end XDesign.Stdlib.BigintMore
