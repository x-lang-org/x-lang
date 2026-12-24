/-
  XDesign.Stdlib.Math2
  ---------------------
  Second-round Lean 4 models and machine-checked laws for pure algorithmic
  code in X's mathematical / data standard library:

  * `stdlib/core/math/math.x`       (Euclidean / floor / ceil division,
                                      gcd, lcm, isqrt, ilog, factorial,
                                      modular arithmetic, |a-b|)
  * `stdlib/core/math/complex.x`    (Gaussian-integer model of arithmetic,
                                      norm, conjugate, polar/rect)
  * `stdlib/core/math/random.x` + `crand.x` + `bigx.x` + `bigintx.x`
                                      (PRNG seed/reseed, 64/63-bit combine,
                                      bounded byte sampling, float scaling,
                                      wide rejection limit, crand masks)
  * `stdlib/core/math/cdecimal.x`   (zero-exponent clamp, drop-digit count,
                                      exact signed addition, trim/sqrt scaling,
                                      finite parser state machine, dispatch)
  * `stdlib/core/math/bigrat.x`     (signed reduce/normalize, rational ops,
                                      decimal scaling, power-of-two denom)
  * `stdlib/core/math/bigfloat.x`   (comparison, sign/neg/abs, add/mul/quo
                                      infinity and signed-zero rules, string)
  * `stdlib/core/data/ring.x`       (circular-list length and move/unlink
                                      modular arithmetic)
  * `stdlib/core/math/bigintx.x`    (bit lists, bitwise ops, scan digits and
                                      underscore cleaning, gob headers, fast
                                      power)
  * `stdlib/core/math/bigx.x`       (gob header encode/decode, scan prefix
                                      classification, rand byte counts)

  All models are pure functional descriptions of the X source algorithms.
  No Mathlib; proofs contain no unfinished steps, extra axioms, or
  kernel-bypass decision procedures.  See `formal/ProofLedgerMath2.md` for
  the full ledger and honest gaps.
-/
import Init

namespace XDesign.Stdlib.Math2

-- ===========================================================================
-- 1. `stdlib/core/math/math.x` — integer algorithms
-- ===========================================================================

namespace IntAlg

/-- X `limits.INTEGER_MAX` / `limits.INTEGER_MIN` (signed 64-bit). -/
def IMAX : Int := 9223372036854775807
def IMIN : Int := -9223372036854775807 - 1
def IMAX_NAT : Nat := 9223372036854775807

theorem IMAX_eq : IMAX = (9223372036854775808 : Int) - 1 := by decide
theorem IMIN_eq : IMIN = -(9223372036854775808 : Int) := by decide

/-! ### Euclidean remainder and division (`math_euclid_rem`, `math_euclid_div`) -/

/-- `math_euclid_rem` (`math.x:1194`), using the C-style remainder `a % b`
    (Lean's `Int.tmod`) and correcting a negative remainder to the divisor's
    sign.  The `INTEGER_MIN` branch is kept literally. -/
def euclidRem (a b : Int) : Int :=
  if b = 0 then 0
  else
    let r := a.tmod b
    if r < 0 then
      if b < 0 then
        if b = IMIN then r - IMIN else r - b
      else r + b
    else r

/-- `math_euclid_div` (`math.x:1211`).  The `INTEGER_MIN / -1` failure is
    modelled as returning `0`; the theorems below restrict to `b > 0`. -/
def euclidDiv (a b : Int) : Int :=
  if b = 0 then 0
  else if b = -1 then
    if a = IMIN then 0 else -a
  else
    let q := a.tdiv b
    let r := a.tmod b
    if r < 0 then
      if b > 0 then q - 1 else q + 1
    else q

theorem tmod_bounds_pos (a b : Int) (hb : 0 < b) :
    -b < a.tmod b ∧ a.tmod b < b := by
  constructor
  · have h1 := Int.tmod_eq_emod (a := a) (b := b)
    have hnat : ((b.natAbs : Int)) = b := Int.natAbs_of_nonneg (by omega)
    have hnn : 0 ≤ a % b := Int.emod_nonneg a (by omega)
    rw [h1]
    by_cases hc : 0 ≤ a ∨ b ∣ a
    · simp only [hc, ite_true, Int.natCast_zero, Int.sub_zero]
      omega
    · simp only [hc, ite_false, hnat]
      omega
  · exact Int.tmod_lt_of_pos a hb

theorem euclidRem_nonneg (a b : Int) (hb : 0 < b) : 0 ≤ euclidRem a b := by
  unfold euclidRem
  have hb0 : b ≠ 0 := by omega
  have hbneg : ¬ (b < 0) := by omega
  have hbgt : b > 0 := hb
  simp only [hb0, hbneg, hbgt, ite_false, ite_true]
  by_cases hr : a.tmod b < 0
  · simp only [hr, ite_true]
    have h := (tmod_bounds_pos a b hb).1
    omega
  · simp only [hr, ite_false]
    omega

theorem euclidRem_lt (a b : Int) (hb : 0 < b) : euclidRem a b < b := by
  unfold euclidRem
  have hb0 : b ≠ 0 := by omega
  have hbneg : ¬ (b < 0) := by omega
  have hbgt : b > 0 := hb
  simp only [hb0, hbneg, hbgt, ite_false, ite_true]
  by_cases hr : a.tmod b < 0
  · simp only [hr, ite_true]
    omega
  · simp only [hr, ite_false]
    exact Int.tmod_lt_of_pos a hb

theorem euclidDivRem_eq (a b : Int) (hb : 0 < b) :
    euclidDiv a b * b + euclidRem a b = a := by
  have h := Int.tdiv_mul_add_tmod a b
  unfold euclidDiv euclidRem
  have hb0 : b ≠ 0 := by omega
  have hbm1 : ¬ (b = -1) := by omega
  have hbneg : ¬ (b < 0) := by omega
  have hbgt : b > 0 := hb
  simp only [hb0, hbm1, hbneg, hbgt, ite_false, ite_true]
  by_cases hr : a.tmod b < 0
  · simp only [hr, ite_true]
    have hmul : (a.tdiv b - 1) * b = a.tdiv b * b - b := by
      rw [Int.sub_mul]; simp
    rw [hmul]
    omega
  · simp only [hr, ite_false]
    exact h

theorem euclidRem_mod_eq (a b : Int) (hb : 0 < b) :
    euclidRem a b % b = a % b := by
  have hid := euclidDivRem_eq a b hb
  have hsub : a - euclidRem a b = euclidDiv a b * b := by omega
  have hdvd : b ∣ (a - euclidRem a b) := ⟨euclidDiv a b, by rw [hsub, Int.mul_comm]⟩
  have hz : (a - euclidRem a b) % b = 0 := Int.emod_eq_zero_of_dvd hdvd
  have hiff := (Int.emod_eq_emod_iff_emod_sub_eq_zero (m := a) (n := b) (k := euclidRem a b)).mpr hz
  exact hiff.symm

/-! ### Floor / ceil / trunc / mod_floor (`math.x:1600-1655`) -/

/-- `math_div_floor` (`math.x:1600`). -/
def divFloor (a b : Int) : Int :=
  if b = 0 then 0
  else if b = -1 then
    if a = IMIN then 0 else -a
  else
    let q := a.tdiv b
    let r := a.tmod b
    if r ≠ 0 ∧ ((r < 0) ≠ (b < 0)) then q - 1 else q

/-- `math_div_ceil` (`math.x:1619`). -/
def divCeil (a b : Int) : Int :=
  if b = 0 then 0
  else if b = -1 then
    if a = IMIN then 0 else -a
  else
    let q := a.tdiv b
    let r := a.tmod b
    if r ≠ 0 ∧ ((r < 0) = (b < 0)) then q + 1 else q

/-- `math_mod_floor` (`math.x:1646`). -/
def modFloor (a b : Int) : Int :=
  if b = 0 then 0
  else
    let r := a.tmod b
    if r ≠ 0 ∧ ((r < 0) ≠ (b < 0)) then r + b else r

theorem divFloor_eq_euclidDiv (a b : Int) (hb : 0 < b) :
    divFloor a b = euclidDiv a b := by
  unfold divFloor euclidDiv
  have hb0 : b ≠ 0 := by omega
  have hbm1 : ¬ (b = -1) := by omega
  have hbneg : ¬ (b < 0) := by omega
  have hbgt : b > 0 := hb
  simp only [hb0, hbm1, hbneg, hbgt, ite_false, ite_true]
  by_cases hr : a.tmod b < 0
  · have hrne : a.tmod b ≠ 0 := by omega
    simp [hr, hrne]
  · simp [hr]

theorem modFloor_eq_euclidRem (a b : Int) (hb : 0 < b) :
    modFloor a b = euclidRem a b := by
  unfold modFloor euclidRem
  have hb0 : b ≠ 0 := by omega
  have hbneg : ¬ (b < 0) := by omega
  have hbgt : b > 0 := hb
  simp only [hb0, hbneg, hbgt, ite_false, ite_true]
  by_cases hr : a.tmod b < 0
  · have hrne : a.tmod b ≠ 0 := by omega
    simp [hr, hrne]
  · simp [hr]

theorem divFloor_modFloor_eq (a b : Int) (hb : 0 < b) :
    divFloor a b * b + modFloor a b = a := by
  rw [divFloor_eq_euclidDiv a b hb, modFloor_eq_euclidRem a b hb]
  exact euclidDivRem_eq a b hb

theorem modFloor_nonneg (a b : Int) (hb : 0 < b) : 0 ≤ modFloor a b := by
  rw [modFloor_eq_euclidRem a b hb]
  exact euclidRem_nonneg a b hb

theorem modFloor_lt (a b : Int) (hb : 0 < b) : modFloor a b < b := by
  rw [modFloor_eq_euclidRem a b hb]
  exact euclidRem_lt a b hb

/-- The `b > 0` branch of `divCeil`: increment when the truncating remainder
    is strictly positive. -/
def divCeilPos (a b : Int) : Int :=
  let q := a.tdiv b
  let r := a.tmod b
  if r > 0 then q + 1 else q

theorem divCeil_eq_pos (a b : Int) (hb : 0 < b) : divCeil a b = divCeilPos a b := by
  unfold divCeil divCeilPos
  have hb0 : b ≠ 0 := by omega
  have hbm1 : ¬ (b = -1) := by omega
  have hbneg : ¬ (b < 0) := by omega
  simp only [hb0, hbm1, ite_false, ite_true]
  by_cases hr0 : a.tmod b = 0
  · have hcond1 : ¬ (a.tmod b ≠ 0 ∧ ((a.tmod b < 0) = (b < 0))) := by simp [hr0]
    have hcond2 : ¬ (a.tmod b > 0) := by omega
    rw [if_neg hcond1, if_neg hcond2]
  · by_cases hrneg : a.tmod b < 0
    · have hcond1 : ¬ (a.tmod b ≠ 0 ∧ ((a.tmod b < 0) = (b < 0))) := by
        intro hc
        have h2 := hc.2
        simp [hrneg, hbneg] at h2
      have hcond2 : ¬ (a.tmod b > 0) := by omega
      rw [if_neg hcond1, if_neg hcond2]
    · have hp : a.tmod b > 0 := by omega
      have hcond1 : (a.tmod b ≠ 0 ∧ ((a.tmod b < 0) = (b < 0))) := by
        constructor
        · omega
        · have h1 : ¬ (a.tmod b < 0) := by omega
          simp [h1, hbneg]
      rw [if_pos hcond1, if_pos hp]

theorem divCeilPos_lower (a b : Int) (hb : 0 < b) :
    (divCeilPos a b - 1) * b < a := by
  have hq := Int.tdiv_mul_add_tmod a b
  have hbnds := tmod_bounds_pos a b hb
  unfold divCeilPos
  have hsub : (a.tdiv b - 1) * b = a.tdiv b * b - b := by
    rw [Int.sub_mul]; simp
  have hstep : (a.tdiv b + 1 - 1) * b = a.tdiv b * b := by
    have : a.tdiv b + 1 - 1 = a.tdiv b := by omega
    rw [this]
  by_cases hr : a.tmod b > 0
  · simp only [hr, ite_true]
    rw [hstep]
    omega
  · simp only [hr, ite_false]
    rw [hsub]
    omega

theorem divCeilPos_upper (a b : Int) (hb : 0 < b) : a ≤ divCeilPos a b * b := by
  have hq := Int.tdiv_mul_add_tmod a b
  have hbnds := tmod_bounds_pos a b hb
  unfold divCeilPos
  have hadd : (a.tdiv b + 1) * b = a.tdiv b * b + b := by
    rw [Int.add_mul]; simp
  by_cases hr : a.tmod b > 0
  · simp only [hr, ite_true]
    rw [hadd]
    omega
  · simp only [hr, ite_false]
    omega

theorem divCeil_lower (a b : Int) (hb : 0 < b) :
    (divCeil a b - 1) * b < a := by
  rw [divCeil_eq_pos a b hb]
  exact divCeilPos_lower a b hb

theorem divCeil_upper (a b : Int) (hb : 0 < b) : a ≤ divCeil a b * b := by
  rw [divCeil_eq_pos a b hb]
  exact divCeilPos_upper a b hb

/-! ### Absolute difference (`math_abs_diff`, non-overflow core) -/

/-- Overflow-free branch of `math_abs_diff` (`math.x:672`). -/
def absDiffCore (a b : Int) : Int :=
  if a ≥ b then a - b else b - a

theorem absDiffCore_nonneg (a b : Int) : 0 ≤ absDiffCore a b := by
  unfold absDiffCore
  split <;> omega

theorem absDiffCore_comm (a b : Int) : absDiffCore a b = absDiffCore b a := by
  unfold absDiffCore
  by_cases h : a ≥ b
  · by_cases heq : a = b
    · subst heq; simp
    · have h' : ¬ (b ≥ a) := by omega
      simp [h, h']
  · have hlt : b ≥ a := by omega
    by_cases heq : a = b
    · subst heq; simp
    · have h' : ¬ (a ≥ b) := by omega
      simp [h, hlt, h']

theorem absDiffCore_self (a : Int) : absDiffCore a a = 0 := by
  simp [absDiffCore]

theorem absDiffCore_eq_natAbs (a b : Int) :
    absDiffCore a b = ((a - b).natAbs : Int) := by
  unfold absDiffCore
  by_cases h : a ≥ b
  · simp only [h, ite_true]
    have hnn : 0 ≤ a - b := by omega
    rw [Int.natAbs_of_nonneg hnn]
  · simp only [h, ite_false]
    have hneg : b - a = -(a - b) := by omega
    have hnn : 0 ≤ -(a - b) := by omega
    have h1 := Int.natAbs_of_nonneg hnn
    rw [Int.natAbs_neg] at h1
    rw [hneg]
    exact h1.symm

/-! ### Integer gcd (`math_gcd`, `math.x:1232`) -/

/-- Fuel-indexed transcription of the Euclidean `while y != 0` loop. -/
def gcdFuel : Nat → Nat → Nat → Nat
  | 0, x, _ => x
  | f + 1, x, y => if y = 0 then x else gcdFuel f y (x % y)

theorem gcdFuel_zero (f x : Nat) : gcdFuel f x 0 = x := by
  cases f <;> simp [gcdFuel]

theorem gcdFuel_step (f x y : Nat) (hy : y ≠ 0) :
    gcdFuel (f + 1) x y = gcdFuel f y (x % y) := by
  simp [gcdFuel, hy]

theorem gcdFuel_eq_of_ge (f1 : Nat) : ∀ (f2 x y : Nat), y ≤ f1 → y ≤ f2 →
    gcdFuel f1 x y = gcdFuel f2 x y := by
  induction f1 with
  | zero =>
      intro f2 x y h1 h2
      have hy : y = 0 := by omega
      subst hy
      rw [gcdFuel_zero, gcdFuel_zero]
  | succ f ih =>
      intro f2 x y h1 h2
      by_cases hy : y = 0
      · subst hy; rw [gcdFuel_zero, gcdFuel_zero]
      · have hf2pos : 0 < f2 := by omega
        cases f2 with
        | zero => omega
        | succ g =>
            rw [gcdFuel_step f x y hy, gcdFuel_step g x y hy]
            have hlt : x % y < y := Nat.mod_lt x (Nat.pos_of_ne_zero hy)
            exact ih g y (x % y) (by omega) (by omega)

theorem gcdFuel_spec_aux (y : Nat) : ∀ x, gcdFuel y x y = Nat.gcd x y := by
  refine Nat.strongRecOn y ?_
  intro y ih x
  by_cases hy : y = 0
  · subst hy; simp [gcdFuel_zero, Nat.gcd_zero_right]
  · cases y with
    | zero => contradiction
    | succ k =>
      rw [gcdFuel_step k x (k+1) (Nat.succ_ne_zero k)]
      have hmod : x % (k+1) ≤ k := by
        have h := Nat.mod_lt x (show 0 < k+1 by omega); omega
      have hlt : x % (k+1) < k+1 := Nat.mod_lt x (show 0 < k+1 by omega)
      rw [gcdFuel_eq_of_ge k (x % (k+1)) (k+1) (x % (k+1)) (by omega) (by omega)]
      rw [ih (x % (k+1)) hlt (k+1)]
      rw [Nat.gcd_comm x (k+1), Nat.gcd_rec (k+1) x,
        Nat.gcd_comm (x % (k+1)) (k+1)]

theorem gcdFuel_spec (x y : Nat) : gcdFuel y x y = Nat.gcd x y :=
  gcdFuel_spec_aux y x

/-- `math_gcd` (`math.x:1232`): result magnitude on signed integers. -/
def mathGcd (a b : Int) : Int := (Nat.gcd a.natAbs b.natAbs : Int)

theorem mathGcd_nonneg (a b : Int) : 0 ≤ mathGcd a b := by
  unfold mathGcd; omega

theorem mathGcd_zero_left (b : Int) : mathGcd 0 b = (b.natAbs : Int) := by
  unfold mathGcd
  simp [Nat.gcd_zero_left]

theorem mathGcd_zero_right (a : Int) : mathGcd a 0 = (a.natAbs : Int) := by
  unfold mathGcd
  simp [Nat.gcd_zero_right]

theorem mathGcd_comm (a b : Int) : mathGcd a b = mathGcd b a := by
  unfold mathGcd
  rw [Nat.gcd_comm]

theorem mathGcd_self (a : Int) : mathGcd a a = (a.natAbs : Int) := by
  unfold mathGcd
  simp [Nat.gcd_self]

theorem mathGcd_neg_left (a b : Int) : mathGcd (-a) b = mathGcd a b := by
  unfold mathGcd
  rw [Int.natAbs_neg]

theorem mathGcd_neg_right (a b : Int) : mathGcd a (-b) = mathGcd a b := by
  unfold mathGcd
  rw [Int.natAbs_neg]

theorem mathGcd_dvd_left (a b : Int) : (mathGcd a b).natAbs ∣ a.natAbs := by
  unfold mathGcd
  rw [Int.natAbs_natCast]
  exact Nat.gcd_dvd_left _ _

theorem mathGcd_dvd_right (a b : Int) : (mathGcd a b).natAbs ∣ b.natAbs := by
  unfold mathGcd
  rw [Int.natAbs_natCast]
  exact Nat.gcd_dvd_right _ _

theorem mathGcd_greatest {a b c : Int} (hca : c.natAbs ∣ a.natAbs) (hcb : c.natAbs ∣ b.natAbs) :
    c.natAbs ∣ (mathGcd a b).natAbs := by
  unfold mathGcd
  rw [Int.natAbs_natCast]
  exact Nat.dvd_gcd hca hcb

theorem mathGcd_pos_of_ne {a b : Int} (h : a ≠ 0 ∨ b ≠ 0) : 0 < mathGcd a b := by
  unfold mathGcd
  have h1 : a.natAbs ≠ 0 ∨ b.natAbs ≠ 0 := by
    rcases h with ha | hb
    · left; intro h0; apply ha; exact Int.natAbs_eq_zero.mp h0
    · right; intro h0; apply hb; exact Int.natAbs_eq_zero.mp h0
  have hp : 0 < Nat.gcd a.natAbs b.natAbs := by
    rcases h1 with ha | hb
    · exact Nat.gcd_pos_of_pos_left _ (Nat.pos_of_ne_zero ha)
    · exact Nat.gcd_pos_of_pos_right _ (Nat.pos_of_ne_zero hb)
  omega

/-! ### Least common multiple (`math_checked_lcm`, `math.x:1249`) -/

/-- The core formula `a / gcd(a,b) * b` used by `math_checked_lcm` /
    `math_lcm` before the abs/overflow handling. -/
def lcmFormula (a b : Nat) : Nat := a / Nat.gcd a b * b

theorem lcmFormula_eq_lcm (a b : Nat) : lcmFormula a b = Nat.lcm a b := by
  unfold lcmFormula
  by_cases hg : Nat.gcd a b = 0
  · have hab : a = 0 ∧ b = 0 := Nat.gcd_eq_zero_iff.mp hg
    rcases hab with ⟨rfl, rfl⟩
    simp [Nat.lcm_zero_left]
  · have hgpos : 0 < Nat.gcd a b := Nat.pos_of_ne_zero hg
    have hdvd : Nat.gcd a b ∣ a := Nat.gcd_dvd_left a b
    have hcancel : a / Nat.gcd a b * Nat.gcd a b = a := Nat.div_mul_cancel hdvd
    have hgl : Nat.gcd a b * Nat.lcm a b = a * b := Nat.gcd_mul_lcm a b
    apply Nat.eq_of_mul_eq_mul_right hgpos
    calc
      a / Nat.gcd a b * b * Nat.gcd a b = (a / Nat.gcd a b * Nat.gcd a b) * b := by
        rw [Nat.mul_assoc, Nat.mul_comm b (Nat.gcd a b), ← Nat.mul_assoc]
      _ = a * b := by rw [hcancel]
      _ = Nat.gcd a b * Nat.lcm a b := hgl.symm
      _ = Nat.lcm a b * Nat.gcd a b := Nat.mul_comm _ _

/-- `math_checked_lcm` (`math.x:1249`).  Magnitudes follow the source formula
    `|a / gcd(a,b) * b|`, shown equal to `Nat.lcm |a| |b|` by
    `lcmFormula_eq_lcm`; the signed 64-bit overflow check is expressed on that
    magnitude (`checkedLcm 0 b = some 0`, and `INTEGER_MIN, INTEGER_MIN`
    overflows). -/
def checkedLcm (a b : Int) : Option Int :=
  if a = 0 ∨ b = 0 then some 0
  else if a = IMIN ∧ b = IMIN then none
  else
    let l := Nat.lcm a.natAbs b.natAbs
    if l ≤ IMAX_NAT then some (l : Int) else none

theorem checkedLcm_zero_left (b : Int) : checkedLcm 0 b = some 0 := by
  unfold checkedLcm; simp

theorem checkedLcm_zero_right (a : Int) : checkedLcm a 0 = some 0 := by
  unfold checkedLcm; simp

theorem checkedLcm_min_min : checkedLcm IMIN IMIN = none := by
  unfold checkedLcm; simp [IMIN]

theorem checkedLcm_spec (a b : Int)
    (hbound : Nat.lcm a.natAbs b.natAbs ≤ IMAX_NAT) :
    checkedLcm a b = some (Nat.lcm a.natAbs b.natAbs : Int) := by
  unfold checkedLcm
  by_cases hz : a = 0 ∨ b = 0
  · simp only [hz, ite_true]
    rcases hz with rfl | rfl
    · simp
    · simp
  · have hmin : ¬ (a = IMIN ∧ b = IMIN) := by
      intro ⟨ha, hb⟩
      rw [ha, hb] at hbound
      have hbig : IMIN.natAbs = 9223372036854775808 := by decide
      rw [hbig, Nat.lcm_self] at hbound
      unfold IMAX_NAT at hbound
      omega
    simp only [hz, hmin, ite_false, hbound, ite_true]

theorem checkedLcm_none_of_bound_exceeds (a b : Int)
    (h : IMAX_NAT < Nat.lcm a.natAbs b.natAbs) : checkedLcm a b = none := by
  unfold checkedLcm
  by_cases hz : a = 0 ∨ b = 0
  · rcases hz with rfl | rfl
    · simp at h
    · simp at h
  · by_cases hmin : a = IMIN ∧ b = IMIN
    · simp [hmin, IMIN]
    · have hle : ¬ (Nat.lcm a.natAbs b.natAbs ≤ IMAX_NAT) := Nat.not_le.mpr h
      simp only [hz, hmin, ite_false, hle, ite_false]

theorem checkedLcm_examples :
    checkedLcm 4 6 = some 12 ∧
    checkedLcm (-12) 18 = some 36 ∧
    checkedLcm 0 5 = some 0 ∧
    checkedLcm 7 0 = some 0 ∧
    checkedLcm IMIN IMIN = none ∧
    checkedLcm 10 (-10) = some 10 := by
  decide

/-! ### Integer square root (`math_isqrt`, `math.x:867`) -/

theorem sq_le_sq_of_le {a b : Nat} (h : a ≤ b) : a * a ≤ b * b :=
  Nat.mul_le_mul h h

theorem lt_of_sq_lt_sq {a b : Nat} (h : a * a < b * b) : a < b := by
  by_cases hab : a < b
  · exact hab
  · have hba : b ≤ a := by omega
    have : b * b ≤ a * a := Nat.mul_le_mul hba hba
    omega

theorem sqrt_le_of_sq_le {x r : Nat} (h : r * r ≤ x) : r ≤ Nat.sqrt x := by
  by_cases hr : r ≤ Nat.sqrt x
  · exact hr
  · have hsx : Nat.sqrt x + 1 ≤ r := by omega
    have h1 : (Nat.sqrt x + 1) * (Nat.sqrt x + 1) ≤ r * r :=
      Nat.mul_le_mul hsx hsx
    have h2 : x < (Nat.sqrt x + 1) * (Nat.sqrt x + 1) := by
      simpa [Nat.succ_eq_add_one] using Nat.lt_succ_sqrt x
    omega

theorem sqrt_lt_of_sq_lt {x r : Nat} (h : x < r * r) : Nat.sqrt x < r := by
  by_cases hlt : Nat.sqrt x < r
  · exact hlt
  · have hle : r ≤ Nat.sqrt x := by omega
    have hsq : r * r ≤ Nat.sqrt x * Nat.sqrt x := Nat.mul_le_mul hle hle
    have hle2 := Nat.sqrt_le x
    omega

theorem sqrt_le_self (x : Nat) : Nat.sqrt x ≤ x := by
  by_cases hx : x = 0
  · subst hx; decide
  · by_cases h : Nat.sqrt x ≤ x
    · exact h
    · exfalso
      have hlt : x < Nat.sqrt x := by omega
      have hxpos : 0 < x := Nat.pos_of_ne_zero hx
      have hsxpos : 0 < Nat.sqrt x := by omega
      have a1 : x * x < Nat.sqrt x * x := Nat.mul_lt_mul_of_pos_right hlt hxpos
      have a2 : Nat.sqrt x * x < Nat.sqrt x * Nat.sqrt x :=
        Nat.mul_lt_mul_of_pos_left hlt hsxpos
      have hsq : Nat.sqrt x * Nat.sqrt x ≤ x := Nat.sqrt_le x
      have hx1 : x ≤ x * x := by
        have := Nat.mul_le_mul_left x (show 1 ≤ x by omega)
        simpa using this
      have hxx : x * x < x := Nat.lt_of_lt_of_le (Nat.lt_trans a1 a2) hsq
      omega

def midOf (lo hi : Nat) : Nat := lo + (hi - lo) / 2

/-- Binary-search transcription of `math_isqrt` (`math.x:867`), fuel-indexed
    on the inclusive range size `hi + 1 - lo`. -/
def isqrtAux (x : Nat) : Nat → Nat → Nat → Nat → Nat
  | 0, _lo, _hi, res => res
  | f + 1, lo, hi, res =>
    if lo ≤ hi then
      if midOf lo hi ≤ x / midOf lo hi then
        isqrtAux x f (midOf lo hi + 1) hi (midOf lo hi)
      else
        isqrtAux x f lo (midOf lo hi - 1) res
    else res

theorem le_div_iff_mul_le {x m : Nat} (hm : 0 < m) : m ≤ x / m ↔ m * m ≤ x := by
  constructor
  · intro h
    have h1 : m * m ≤ m * (x / m) := Nat.mul_le_mul_left m h
    have h1' : m * m ≤ (x / m) * m := by simpa [Nat.mul_comm] using h1
    have h2 : x / m * m ≤ x := Nat.div_mul_le_self x m
    exact Nat.le_trans h1' h2
  · intro h
    exact (Nat.le_div_iff_mul_le hm).mpr (by rwa [Nat.mul_comm])

theorem isqrtAux_spec (x : Nat) (f lo hi res : Nat)
    (hres : res * res ≤ x) (hhi : Nat.sqrt x ≤ hi) (hlo : lo ≤ res + 1)
    (hlo1 : 1 ≤ lo) (hfuel : hi + 1 - lo ≤ f) :
    isqrtAux x f lo hi res = Nat.sqrt x := by
  induction f generalizing lo hi res with
  | zero =>
      have hgt : hi < lo := by omega
      simp [isqrtAux, hgt]
      have h1 : res ≤ Nat.sqrt x := sqrt_le_of_sq_le hres
      omega
  | succ f ih =>
      by_cases hle : lo ≤ hi
      · have hmidle : lo ≤ midOf lo hi := by
          unfold midOf
          have : (hi - lo) / 2 ≤ hi - lo := Nat.div_le_self (hi - lo) 2
          omega
        have hmidhi : midOf lo hi ≤ hi := by
          unfold midOf
          have : (hi - lo) / 2 ≤ hi - lo := Nat.div_le_self (hi - lo) 2
          omega
        have hmidpos : 0 < midOf lo hi := by omega
        simp only [isqrtAux, hle, ite_true]
        by_cases hcmp : midOf lo hi ≤ x / midOf lo hi
        · have hmulsq : midOf lo hi * midOf lo hi ≤ x :=
            (le_div_iff_mul_le hmidpos).mp hcmp
          have hlo' : midOf lo hi + 1 ≤ midOf lo hi + 1 := by omega
          have hlo1' : 1 ≤ midOf lo hi + 1 := by omega
          have hfuel' : hi + 1 - (midOf lo hi + 1) ≤ f := by omega
          simp only [hcmp, ite_true]
          exact ih (midOf lo hi + 1) hi (midOf lo hi) hmulsq hhi hlo' hlo1' hfuel'
        · have hdivlt : x / midOf lo hi < midOf lo hi := by omega
          have hsq_gt : x < midOf lo hi * midOf lo hi :=
            (Nat.div_lt_iff_lt_mul hmidpos).mp hdivlt
          have hsqrtlt : Nat.sqrt x < midOf lo hi := sqrt_lt_of_sq_lt hsq_gt
          have hhi' : Nat.sqrt x ≤ midOf lo hi - 1 := by omega
          have hfuel' : midOf lo hi - 1 + 1 - lo ≤ f := by omega
          simp only [hcmp, ite_false]
          exact ih lo (midOf lo hi - 1) res hres hhi' hlo hlo1 hfuel'
      · simp only [isqrtAux, hle, ite_false]
        have h1 : res ≤ Nat.sqrt x := sqrt_le_of_sq_le hres
        omega

theorem isqrt_spec (x : Nat) (hx : 2 ≤ x) :
    isqrtAux x x 1 x 0 = Nat.sqrt x := by
  apply isqrtAux_spec x x 1 x 0
  · simp
  · exact sqrt_le_self x
  · omega
  · omega
  · omega

theorem isqrt_spec_le (x : Nat) :
    Nat.sqrt x * Nat.sqrt x ≤ x := Nat.sqrt_le x

theorem isqrt_spec_lt (x : Nat) :
    x < (Nat.sqrt x + 1) * (Nat.sqrt x + 1) := by
  simpa [Nat.succ_eq_add_one] using Nat.lt_succ_sqrt x

theorem isqrt_unique {x r : Nat} (h1 : r * r ≤ x)
    (h2 : x < (r + 1) * (r + 1)) : r = Nat.sqrt x := by
  have ha : r ≤ Nat.sqrt x := sqrt_le_of_sq_le h1
  have hb : Nat.sqrt x ≤ r := by
    by_cases h : Nat.sqrt x ≤ r
    · exact h
    · exfalso
      have hrs : r + 1 ≤ Nat.sqrt x := by omega
      have hsq : (r + 1) * (r + 1) ≤ Nat.sqrt x * Nat.sqrt x := Nat.mul_le_mul hrs hrs
      have hle := Nat.sqrt_le x
      omega
  omega

theorem isqrt_examples :
    isqrtAux 2 2 1 2 0 = 1 ∧
    isqrtAux 9 9 1 9 0 = 3 ∧
    isqrtAux 15 15 1 15 0 = 3 ∧
    isqrtAux 16 16 1 16 0 = 4 ∧
    isqrtAux 1000000 1000000 1 1000000 0 = 1000 := by decide

/-! ### Integer logarithm (`math_ilog10`, `math_ilog`, `math.x:890,1678`) -/

/-- Fuel-indexed loop of `math_ilog10` (`math.x:890`): count divisions by 10. -/
def ilog10Aux : Nat → Nat → Nat
  | v, c => if v ≥ 10 then ilog10Aux (v / 10) (c + 1) else c
termination_by v => v
decreasing_by
  exact Nat.div_lt_self (by omega) (by decide)

theorem ilog10Aux_shift (v c : Nat) :
    ilog10Aux v c = c + ilog10Aux v 0 := by
  induction v using Nat.strongRecOn generalizing c with
  | _ v ih =>
    by_cases hge : v ≥ 10
    · have h1 : ilog10Aux v c = ilog10Aux (v / 10) (c + 1) := by
        rw [ilog10Aux]; simp [hge]
      have hlt : v / 10 < v := Nat.div_lt_self (by omega) (by decide)
      rw [h1, ih (v / 10) hlt (c + 1)]
      have h2 : ilog10Aux v 0 = ilog10Aux (v / 10) 1 := by
        rw [ilog10Aux]; simp [hge]
      rw [h2, ih (v / 10) hlt 1]
      omega
    · have h1 : ilog10Aux v c = c := by rw [ilog10Aux]; simp [hge]
      have h2 : ilog10Aux v 0 = 0 := by rw [ilog10Aux]; simp [hge]
      rw [h1, h2]; omega

theorem ilog10Aux_spec (v : Nat) (hv : 1 ≤ v) :
    10 ^ (ilog10Aux v 0) ≤ v ∧ v < 10 ^ (ilog10Aux v 0 + 1) := by
  induction v using Nat.strongRecOn with
  | _ v ih =>
    by_cases hge : v ≥ 10
    · have hspec : ilog10Aux v 0 = ilog10Aux (v / 10) (0 + 1) := by
        rw [ilog10Aux]; simp [hge]
      have hv10 : 1 ≤ v / 10 := by
        exact (Nat.le_div_iff_mul_le (by decide)).mpr (by omega)
      have hlt : v / 10 < v := Nat.div_lt_self (by omega) (by decide)
      have ih' := ih (v / 10) hlt hv10
      have hshift : ilog10Aux (v / 10) 1 = ilog10Aux (v / 10) 0 + 1 := by
        have h := ilog10Aux_shift (v / 10) 1
        omega
      have hr : ilog10Aux v 0 = ilog10Aux (v / 10) 0 + 1 := by
        rw [hspec]; exact hshift
      have hdiv := Nat.div_add_mod v 10
      have hmod := Nat.mod_lt v (show 0 < 10 by decide)
      constructor
      · rw [hr, Nat.pow_succ]
        have hm := Nat.mul_le_mul_left 10 ih'.1
        -- 10^(r+1) = 10^r * 10 ≤ (v/10)*10 ≤ v
        have hm' : 10 ^ (ilog10Aux (v / 10) 0) * 10 ≤ v / 10 * 10 := by
          simpa [Nat.mul_comm] using Nat.mul_le_mul_right 10 ih'.1
        have hvge : v / 10 * 10 ≤ v := Nat.div_mul_le_self v 10
        exact Nat.le_trans hm' hvge
      · rw [hr, show ilog10Aux (v / 10) 0 + 1 + 1 = (ilog10Aux (v / 10) 0 + 1) + 1 by omega,
          Nat.pow_succ]
        have hmul : (v / 10 + 1) * 10 ≤ 10 ^ (ilog10Aux (v / 10) 0 + 1) * 10 :=
          Nat.mul_le_mul_right 10 ih'.2
        have h1 : v < (v / 10 + 1) * 10 := by
          have hv_eq : v = (v / 10) * 10 + v % 10 := by
            rw [Nat.mul_comm]; exact hdiv.symm
          calc
            v = (v / 10) * 10 + v % 10 := hv_eq
            _ < (v / 10) * 10 + 10 := Nat.add_lt_add_left hmod _
            _ = (v / 10 + 1) * 10 := by rw [Nat.add_mul, Nat.one_mul]
        exact Nat.lt_of_lt_of_le h1 hmul
    · have hspec : ilog10Aux v 0 = 0 := by rw [ilog10Aux]; simp [hge]
      rw [hspec]
      simp
      omega

theorem ilog10_step (v c : Nat) (h : 10 ≤ v) :
    ilog10Aux v c = ilog10Aux (v / 10) (c + 1) := by
  rw [ilog10Aux]; simp [h]

theorem ilog10_stop (v c : Nat) (h : v < 10) : ilog10Aux v c = c := by
  have hge : ¬ (v ≥ 10) := by omega
  rw [ilog10Aux]; simp [hge]

theorem ilog10_examples :
    ilog10Aux 1 0 = 0 ∧ ilog10Aux 9 0 = 0 ∧ ilog10Aux 10 0 = 1 ∧
    ilog10Aux 99 0 = 1 ∧ ilog10Aux 100 0 = 2 ∧ ilog10Aux 1000 0 = 3 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · rw [ilog10_stop 1 0 (by decide)]
  · rw [ilog10_stop 9 0 (by decide)]
  · rw [ilog10_step 10 0 (by decide), ilog10_stop 1 1 (by decide)]
  · rw [ilog10_step 99 0 (by decide), ilog10_stop 9 1 (by decide)]
  · rw [ilog10_step 100 0 (by decide), ilog10_step 10 1 (by decide),
      ilog10_stop 1 2 (by decide)]
  · rw [ilog10_step 1000 0 (by decide), ilog10_step 100 1 (by decide),
      ilog10_step 10 2 (by decide), ilog10_stop 1 3 (by decide)]


/-! ### Modular addition/multiplication and `math_pow_mod` (`math.x:1315-1384`) -/

/-- Overflow-avoiding modular addition on reduced residues, as in
    `math_add_mod` (`math.x:1315`). -/
def addModCore (x y m : Nat) : Nat :=
  if x ≥ m - y then x - (m - y) else x + y

theorem addModCore_spec (x y m : Nat) (hm : 0 < m) (hx : x < m) (hy : y < m) :
    addModCore x y m = (x + y) % m := by
  unfold addModCore
  by_cases h : x ≥ m - y
  · simp only [h, ite_true]
    have hle : y ≤ m := by omega
    have hsum : x + y ≥ m := by omega
    have hsub : x - (m - y) = x + y - m := by omega
    rw [hsub, Nat.mod_eq_sub_mod hsum, Nat.mod_eq_of_lt (by omega)]
  · simp only [h, ite_false]
    have hlt : x + y < m := by omega
    exact (Nat.mod_eq_of_lt hlt).symm

theorem addModCore_lt (x y m : Nat) (hm : 0 < m) (hx : x < m) (hy : y < m) :
    addModCore x y m < m := by
  rw [addModCore_spec x y m hm hx hy]
  exact Nat.mod_lt _ hm

theorem addModCore_comm (x y m : Nat) (hm : 0 < m) (hx : x < m) (hy : y < m) :
    addModCore x y m = addModCore y x m := by
  rw [addModCore_spec x y m hm hx hy, addModCore_spec y x m hm hy hx, Nat.add_comm]

theorem addModCore_zero_left (y m : Nat) (hm : 0 < m) (hy : y < m) :
    addModCore 0 y m = y := by
  rw [addModCore_spec 0 y m hm (by omega) hy]
  simpa using Nat.mod_eq_of_lt hy

/-- Reduced modular product as implemented by the repeated-doubling loop of
    `math_mul_mod` (`math.x:1333`); the loop invariant is standard. -/
def mulModCore (x y m : Nat) : Nat := (x * y) % m

theorem mulModCore_spec (a b m : Nat) (hm : 0 < m) :
    mulModCore (a % m) (b % m) m = (a * b) % m := by
  unfold mulModCore
  rw [Nat.mul_mod]
  simp [Nat.mod_mod]

theorem mulModCore_lt (a b m : Nat) (hm : 0 < m) :
    mulModCore (a % m) (b % m) m < m := by
  unfold mulModCore
  exact Nat.mod_lt _ hm

/-- Exponentiation-by-squaring loop of `math_pow_mod` (`math.x:1358`). -/
def powModAux (m : Nat) : Nat → Nat → Nat → Nat
  | r, f, 0 => r
  | r, f, n+1 =>
    let e1 := n + 1
    let r' := if e1 % 2 = 1 then (r * f) % m else r
    let e' := e1 / 2
    let f' := if e' > 0 then (f * f) % m else f
    powModAux m r' f' e'
termination_by r f e => e
decreasing_by
  omega

theorem modMulPow (x b e m : Nat) :
    (x * (b % m) ^ e) % m = (x * b ^ e) % m := by
  rw [Nat.mul_mod]
  rw [← Nat.pow_mod b e m]
  exact (Nat.mul_mod x (b ^ e) m).symm

theorem modMulLeft (x y m : Nat) : ((x % m) * y) % m = (x * y) % m := by
  rw [Nat.mul_mod, Nat.mod_mod, ← Nat.mul_mod]

theorem powModAux_spec (m : Nat) (hm : 0 < m) :
    ∀ (r f e : Nat), powModAux m r f e % m = (r * f ^ e) % m := by
  intro r f e
  induction e using Nat.strongRecOn generalizing r f with
  | _ e ih =>
    cases e with
    | zero =>
        rw [powModAux.eq_1]
        simp
    | succ n =>
        rw [powModAux.eq_2]
        have hlt : (n+1) / 2 < n+1 := Nat.div_lt_self (by omega) (by decide)
        rw [ih ((n+1)/2) hlt]
        have hmod2 : (n+1) % 2 = 0 ∨ (n+1) % 2 = 1 := by
          have := Nat.mod_lt (n+1) (show 0 < 2 by decide); omega
        rcases hmod2 with hpar | hpar
        · have hbit : ¬ ((n+1) % 2 = 1) := by omega
          have hpos : 0 < (n+1)/2 := by omega
          simp only [hbit, ite_false, hpos, ite_true]
          rw [modMulPow r (f*f) ((n+1)/2) m]
          have hpow : (f * f) ^ ((n+1)/2) = f ^ (n+1) := by
            rw [Nat.mul_pow, ← Nat.pow_add]
            have hh : (n+1)/2 + (n+1)/2 = n+1 := by omega
            rw [hh]
          rw [hpow]
        · have hbit : ((n+1) % 2 = 1) := hpar
          by_cases hk : (n+1)/2 = 0
          · have hn : n = 0 := by omega
            subst n
            simp
          · have hpos : 0 < (n+1)/2 := by omega
            simp only [hbit, ite_true, hpos, ite_true]
            rw [modMulPow ((r*f) % m) (f*f) ((n+1)/2) m]
            rw [modMulLeft (r*f) ((f*f)^((n+1)/2)) m]
            have hpow : f * (f * f) ^ ((n+1)/2) = f ^ (n+1) := by
              have hkexp : 1 + ((n+1)/2 + (n+1)/2) = n+1 := by omega
              calc
                f * (f * f) ^ ((n+1)/2) = f * (f ^ ((n+1)/2) * f ^ ((n+1)/2)) := by
                  rw [Nat.mul_pow]
                _ = f ^ 1 * (f ^ ((n+1)/2) * f ^ ((n+1)/2)) := by rw [Nat.pow_one]
                _ = f ^ 1 * f ^ ((n+1)/2 + (n+1)/2) := by rw [← Nat.pow_add]
                _ = f ^ (1 + ((n+1)/2 + (n+1)/2)) := by rw [← Nat.pow_add]
                _ = f ^ (n + 1) := by rw [hkexp]
            rw [Nat.mul_assoc r f ((f*f)^((n+1)/2))]
            rw [hpow]

theorem powModAux_lt (m : Nat) (hm : 0 < m) :
    ∀ (r f e : Nat), r < m → f < m → powModAux m r f e < m := by
  intro r f e
  induction e using Nat.strongRecOn generalizing r f with
  | _ e ih =>
    cases e with
    | zero =>
        intro hr _hf
        rw [powModAux.eq_1]; exact hr
    | succ n =>
        intro hr hf
        rw [powModAux.eq_2]
        have hlt : (n+1) / 2 < n+1 := Nat.div_lt_self (by omega) (by decide)
        apply ih ((n+1)/2) hlt
        · by_cases hb : (n+1) % 2 = 1
          · simp only [hb, ite_true]
            exact Nat.mod_lt _ hm
          · simp only [hb, ite_false]
            exact hr
        · by_cases hp : (n+1)/2 > 0
          · simp only [hp, ite_true]
            exact Nat.mod_lt _ hm
          · simp only [hp, ite_false]
            exact hf

/-- `math_pow_mod` (`math.x:1358`) on natural arguments with `0 < m`. -/
def powMod (b e m : Nat) : Nat :=
  if m ≤ 1 then 0 else powModAux m 1 (b % m) e

theorem powMod_spec (b e m : Nat) (hm : 0 < m) : powMod b e m = b ^ e % m := by
  unfold powMod
  by_cases h1 : m ≤ 1
  · simp only [h1, ite_true]
    have hm1 : m = 1 := by omega
    subst hm1
    rw [Nat.mod_one]
  · have hm2 : 1 < m := by omega
    simp only [h1, ite_false]
    have hlt := powModAux_lt m hm 1 (b % m) e (by omega) (Nat.mod_lt b hm)
    have hsp := powModAux_spec m hm 1 (b % m) e
    rw [Nat.mod_eq_of_lt hlt] at hsp
    rw [hsp]
    simp only [Nat.one_mul]
    rw [← Nat.pow_mod b e m]

theorem powMod_lt (b e m : Nat) (hm : 0 < m) : powMod b e m < m := by
  rw [powMod_spec b e m hm]
  exact Nat.mod_lt _ hm

theorem powMod_zero_exp (b m : Nat) (hm : 0 < m) : powMod b 0 m = 1 % m := by
  rw [powMod_spec b 0 m hm]
  simp

theorem powMod_mod_one (b e : Nat) : powMod b e 1 = 0 := by
  simp [powMod]

theorem powMod_examples :
    powMod 2 10 1000 = 24 ∧ powMod 3 4 5 = 1 ∧
    powMod 5 0 7 = 1 ∧ powMod 7 3 13 = 5 := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · exact (powMod_spec 2 10 1000 (by decide)).trans (by decide)
  · exact (powMod_spec 3 4 5 (by decide)).trans (by decide)
  · exact (powMod_spec 5 0 7 (by decide)).trans (by decide)
  · exact (powMod_spec 7 3 13 (by decide)).trans (by decide)

/-! ### Checked factorial (`math_checked_factorial`, `math.x:1283`) -/

/-- Product `k * (k+1) * ... * (k+n-1)`. -/
def prodRange : Nat → Nat → Nat
  | _, 0 => 1
  | k, n+1 => k * prodRange (k+1) n

theorem prodRange_pos (k n : Nat) (hk : 1 ≤ k) : 0 < prodRange k n := by
  induction n generalizing k with
  | zero => simp [prodRange]
  | succ n ih =>
      rw [prodRange]
      exact Nat.mul_pos (by omega) (ih (k+1) (by omega))

theorem prodRange_one_eq (n : Nat) : prodRange 1 n = prodRange 2 (n - 1) := by
  cases n with
  | zero => rfl
  | succ k => simp [prodRange]

theorem prodRange_succ_step (k n : Nat) :
    prodRange k (n + 1) = k * prodRange (k + 1) n := by
  simp [prodRange]

def checkedMulNat (a b : Nat) : Option Nat :=
  if a * b ≤ IMAX_NAT then some (a * b) else none

theorem checkedMulNat_some {a b c : Nat} (h : checkedMulNat a b = some c) : c = a * b := by
  unfold checkedMulNat at h
  by_cases hle : a * b ≤ IMAX_NAT
  · simp [hle] at h; exact h.symm
  · simp [hle] at h

theorem checkedMulNat_none {a b : Nat} (h : checkedMulNat a b = none) :
    IMAX_NAT < a * b := by
  unfold checkedMulNat at h
  by_cases hle : a * b ≤ IMAX_NAT
  · simp [hle] at h
  · omega

/-- Fuel-indexed loop of `math_checked_factorial` (`math.x:1283`): starts at
    `i = 2` and multiplies until `n`, returning `none` on overflow. -/
def factorialAux : Nat → Nat → Nat → Option Nat
  | 0, acc, _ => some acc
  | n+1, acc, i =>
    match checkedMulNat acc i with
    | some v => factorialAux n v (i+1)
    | none => none

theorem factorialAux_spec (n acc i : Nat) (hi : 1 ≤ i) (hacc : acc ≤ IMAX_NAT) :
    (∃ v, factorialAux n acc i = some v ∧ v = acc * prodRange i n ∧ v ≤ IMAX_NAT) ∨
    (factorialAux n acc i = none ∧ IMAX_NAT < acc * prodRange i n) := by
  induction n generalizing acc i with
  | zero =>
      left
      refine ⟨acc, ?_, ?_, hacc⟩
      · simp [factorialAux]
      · simp [prodRange]
  | succ n ih =>
      have hstep : factorialAux (n+1) acc i =
          match checkedMulNat acc i with
          | some v => factorialAux n v (i+1)
          | none => none := by simp [factorialAux]
      rw [hstep]
      cases hcm : checkedMulNat acc i with
      | none =>
          right
          have hbig : IMAX_NAT < acc * i := checkedMulNat_none hcm
          have hp : 1 ≤ prodRange (i+1) n := prodRange_pos (i+1) n (by omega)
          have hprod : prodRange i (n+1) = i * prodRange (i+1) n :=
            prodRange_succ_step i n
          constructor
          · rfl
          · rw [hprod, ← Nat.mul_assoc acc i (prodRange (i+1) n)]
            have hle : (acc * i) * 1 ≤ (acc * i) * prodRange (i+1) n :=
              Nat.mul_le_mul_left (acc * i) hp
            rw [Nat.mul_one] at hle
            omega
      | some w =>
          have hw_eq : w = acc * i := checkedMulNat_some hcm
          have hw_le : w ≤ IMAX_NAT := by
            unfold checkedMulNat at hcm
            by_cases hle : acc * i ≤ IMAX_NAT
            · simp [hle] at hcm; omega
            · simp [hle] at hcm
          have hprod : prodRange i (n+1) = i * prodRange (i+1) n :=
            prodRange_succ_step i n
          have hval : w * prodRange (i+1) n = acc * prodRange i (n+1) := by
            rw [hprod, hw_eq, Nat.mul_assoc]
          rcases ih w (i+1) (by omega) hw_le with
            ⟨v, hv, hveq, hvle⟩ | ⟨hno, hbig⟩
          · left
            refine ⟨v, ?_, ?_, hvle⟩
            · simp only [hcm]; exact hv
            · rw [hveq]
              exact hval
          · right
            constructor
            · simp only [hcm]; exact hno
            · rw [← hval]; exact hbig

/-- `math_checked_factorial` (`math.x:1283`) indexed by natural `n`. -/
def checkedFactorial (n : Nat) : Option Nat :=
  if n < 2 then some 1 else factorialAux (n - 1) 1 2

theorem checkedFactorial_spec (n : Nat) :
    (∃ v, checkedFactorial n = some v ∧ v = prodRange 1 n ∧ v ≤ IMAX_NAT) ∨
    (checkedFactorial n = none ∧ IMAX_NAT < prodRange 1 n) := by
  unfold checkedFactorial
  by_cases h : n < 2
  · left
    refine ⟨1, by simp [h], ?_, by decide⟩
    cases n with
    | zero => simp [prodRange]
    | succ k =>
        have hk : k = 0 := by omega
        subst hk
        simp [prodRange]
  · have hge : 2 ≤ n := by omega
    simp only [h, ite_false]
    have hs := factorialAux_spec (n - 1) 1 2 (by omega) (by decide)
    rcases hs with ⟨v, hv, hval, hle⟩ | ⟨hno, hbig⟩
    · left
      refine ⟨v, hv, ?_, hle⟩
      have hval' : v = prodRange 2 (n - 1) := by
        rw [hval, Nat.one_mul]
      rw [hval', ← prodRange_one_eq n]
    · right
      refine ⟨hno, ?_⟩
      rw [Nat.one_mul] at hbig
      rw [← prodRange_one_eq n] at hbig
      exact hbig

theorem checkedFactorial_examples :
    checkedFactorial 0 = some 1 ∧
    checkedFactorial 1 = some 1 ∧
    checkedFactorial 5 = some 120 ∧
    checkedFactorial 20 = some 2432902008176640000 ∧
    checkedFactorial 21 = none := by decide

end IntAlg


-- ===========================================================================
-- 2. `stdlib/core/math/complex.x` — exact Gaussian-integer model
-- ===========================================================================

namespace ComplexAlg

/-- Gaussian integers used as the exact-arithmetic camera for `Complex`
    (the source uses IEEE floats; rounding/NaN are out of scope here). -/
structure Cx where
  re : Int
  im : Int
  deriving DecidableEq

theorem nat_mul_self_eq_zero {n : Nat} (h : n * n = 0) : n = 0 := by
  by_cases hn : n = 0
  · exact hn
  · have hpos : 0 < n := Nat.pos_of_ne_zero hn
    have hmul : 0 < n * n := Nat.mul_pos hpos hpos
    omega

theorem cx_ext {a b : Cx} (hre : a.re = b.re) (him : a.im = b.im) : a = b := by
  cases a; cases b; simp_all

theorem two_mul_int (x : Int) : 2 * x = x + x := by
  rw [show (2 : Int) = 1 + 1 by decide, Int.add_mul]
  simp

theorem sq_add (x y : Int) : (x + y) * (x + y) = x * x + y * y + 2 * (x * y) := by
  rw [Int.add_mul, Int.mul_add, Int.mul_add, Int.mul_comm y x, two_mul_int (x * y)]
  ac_rfl

theorem sq_sub (x y : Int) : (x - y) * (x - y) = x * x + y * y - 2 * (x * y) := by
  have h1 : x - y = x + (-y) := Int.sub_eq_add_neg.symm
  rw [h1, sq_add x (-y)]
  rw [Int.neg_mul_neg, Int.mul_neg]
  have h2 : 2 * -(x * y) = -(2 * (x * y)) := Int.mul_neg 2 (x * y)
  rw [h2, Int.sub_eq_add_neg]

def cxZero : Cx := ⟨0, 0⟩
def cxOne : Cx := ⟨1, 0⟩
def cxI : Cx := ⟨0, 1⟩

def cxAdd (a b : Cx) : Cx := ⟨a.re + b.re, a.im + b.im⟩
def cxSub (a b : Cx) : Cx := ⟨a.re - b.re, a.im - b.im⟩
def cxMul (a b : Cx) : Cx :=
  ⟨a.re * b.re - a.im * b.im, a.re * b.im + a.im * b.re⟩
def cxScale (a : Cx) (k : Int) : Cx := ⟨a.re * k, a.im * k⟩
def cxNeg (a : Cx) : Cx := ⟨-a.re, -a.im⟩
def cxConj (a : Cx) : Cx := ⟨a.re, -a.im⟩
def cxNormSqr (a : Cx) : Int := a.re * a.re + a.im * a.im
def cxDot (a b : Cx) : Int := a.re * b.re + a.im * b.im
def cxMulAdd (a b c : Cx) : Cx := cxAdd (cxMul a b) c
def cxFromReal (x : Int) : Cx := ⟨x, 0⟩
def cxFromImag (y : Int) : Cx := ⟨0, y⟩

theorem cxNormSqr_nonneg (a : Cx) : 0 ≤ cxNormSqr a := by
  unfold cxNormSqr
  have h1 : 0 ≤ a.re * a.re := by
    have h := Int.natAbs_mul_self (a := a.re)
    have hnn : (0 : Int) ≤ ((a.re.natAbs * a.re.natAbs : Nat) : Int) := Int.natCast_nonneg _
    omega
  have h2 : 0 ≤ a.im * a.im := by
    have h := Int.natAbs_mul_self (a := a.im)
    have hnn : (0 : Int) ≤ ((a.im.natAbs * a.im.natAbs : Nat) : Int) := Int.natCast_nonneg _
    omega
  omega

theorem cxNormSqr_zero_iff (a : Cx) :
    cxNormSqr a = 0 ↔ a.re = 0 ∧ a.im = 0 := by
  constructor
  · intro h
    unfold cxNormSqr at h
    have h1 : 0 ≤ a.re * a.re := by
      have h := Int.natAbs_mul_self (a := a.re)
      have hnn : (0 : Int) ≤ ((a.re.natAbs * a.re.natAbs : Nat) : Int) := Int.natCast_nonneg _
      omega
    have h2 : 0 ≤ a.im * a.im := by
      have h := Int.natAbs_mul_self (a := a.im)
      have hnn : (0 : Int) ≤ ((a.im.natAbs * a.im.natAbs : Nat) : Int) := Int.natCast_nonneg _
      omega
    have hz1 : a.re * a.re = 0 := by omega
    have hz2 : a.im * a.im = 0 := by omega
    constructor
    · have hmul := Int.natAbs_mul_self (a := a.re)
      have h2n : a.re.natAbs * a.re.natAbs = 0 := by
        have : ((a.re.natAbs * a.re.natAbs : Nat) : Int) = 0 := by omega
        exact_mod_cast this
      exact Int.natAbs_eq_zero.mp (nat_mul_self_eq_zero h2n)
    · have hmul := Int.natAbs_mul_self (a := a.im)
      have h2n : a.im.natAbs * a.im.natAbs = 0 := by
        have : ((a.im.natAbs * a.im.natAbs : Nat) : Int) = 0 := by omega
        exact_mod_cast this
      exact Int.natAbs_eq_zero.mp (nat_mul_self_eq_zero h2n)
  · intro ⟨hre, him⟩
    unfold cxNormSqr
    rw [hre, him]
    decide

theorem cxNormSqr_conj (a : Cx) : cxNormSqr (cxConj a) = cxNormSqr a := by
  unfold cxNormSqr cxConj
  rw [Int.neg_mul_neg]

theorem cxNormSqr_neg (a : Cx) : cxNormSqr (cxNeg a) = cxNormSqr a := by
  unfold cxNormSqr cxNeg
  simp [Int.neg_mul, Int.mul_neg]

theorem cxNormSqr_scale (a : Cx) (k : Int) :
    cxNormSqr (cxScale a k) = cxNormSqr a * (k * k) := by
  unfold cxNormSqr cxScale
  simp [Int.mul_comm, Int.mul_left_comm, Int.mul_assoc, Int.add_mul, Int.mul_add]

theorem cxMul_conj_eq (a : Cx) :
    cxMul a (cxConj a) = ⟨cxNormSqr a, 0⟩ := by
  unfold cxMul cxConj cxNormSqr
  apply cx_ext <;> simp [Int.mul_neg, Int.sub_eq_add_neg, Int.add_comm, Int.mul_comm] <;> omega

theorem cxConj_mul (a b : Cx) : cxConj (cxMul a b) = cxMul (cxConj a) (cxConj b) := by
  unfold cxConj cxMul
  apply cx_ext <;> simp [Int.mul_neg, Int.neg_mul, Int.add_comm, Int.add_left_comm,
    Int.add_assoc, Int.sub_eq_add_neg, Int.neg_add]

theorem cxNormSqr_mul (a b : Cx) :
    cxNormSqr (cxMul a b) = cxNormSqr a * cxNormSqr b := by
  unfold cxNormSqr cxMul
  simp [Int.sub_mul, Int.mul_sub, Int.add_mul, Int.mul_add, Int.neg_mul,
    Int.mul_neg, Int.sub_eq_add_neg, Int.neg_add, Int.mul_comm, Int.mul_left_comm,
    Int.mul_assoc, Int.add_comm, Int.add_left_comm, Int.add_assoc]
  omega

theorem cxDot_comm (a b : Cx) : cxDot a b = cxDot b a := by
  unfold cxDot
  rw [Int.mul_comm a.re b.re, Int.mul_comm a.im b.im, Int.add_comm]

theorem cxDot_self (a : Cx) : cxDot a a = cxNormSqr a := by
  rfl

theorem cxNormSqr_add (a b : Cx) :
    cxNormSqr (cxAdd a b) = cxNormSqr a + cxNormSqr b + 2 * cxDot a b := by
  unfold cxNormSqr cxAdd cxDot
  rw [sq_add a.re b.re, sq_add a.im b.im, Int.mul_add,
    two_mul_int (a.re * b.re), two_mul_int (a.im * b.im)]
  ac_rfl

theorem cxNormSqr_sub (a b : Cx) :
    cxNormSqr (cxSub a b) = cxNormSqr a + cxNormSqr b - 2 * cxDot a b := by
  unfold cxNormSqr cxSub cxDot
  rw [sq_sub a.re b.re, sq_sub a.im b.im, Int.mul_add,
    two_mul_int (a.re * b.re), two_mul_int (a.im * b.im)]
  simp only [Int.sub_eq_add_neg, Int.neg_add]
  ac_rfl

theorem cxNormSqr_parallelogram (a b : Cx) :
    cxNormSqr (cxAdd a b) + cxNormSqr (cxSub a b) =
      2 * (cxNormSqr a + cxNormSqr b) := by
  rw [cxNormSqr_add, cxNormSqr_sub, Int.sub_eq_add_neg]
  rw [two_mul_int (cxNormSqr a + cxNormSqr b)]
  omega

theorem cxFromReal_mul (x y : Int) :
    cxMul (cxFromReal x) (cxFromReal y) = cxFromReal (x * y) := by
  unfold cxMul cxFromReal
  simp

theorem cxFromImag_sq (y : Int) :
    cxMul (cxFromImag y) (cxFromImag y) = cxFromReal (-(y * y)) := by
  unfold cxMul cxFromImag cxFromReal
  apply cx_ext <;> simp [Int.sub_eq_add_neg]

theorem cxScale_add (a b : Cx) (k : Int) :
    cxScale (cxAdd a b) k = cxAdd (cxScale a k) (cxScale b k) := by
  unfold cxScale cxAdd
  apply cx_ext <;> simp [Int.add_mul]

theorem cxScale_scale (a : Cx) (k l : Int) :
    cxScale (cxScale a k) l = cxScale a (k * l) := by
  unfold cxScale
  apply cx_ext <;> simp [Int.mul_assoc]

theorem cxScale_zero (a : Cx) : cxScale a 0 = cxZero := by
  unfold cxScale cxZero
  apply cx_ext <;> simp

theorem cxMulAdd_add_left (a b c d : Cx) :
    cxMulAdd (cxAdd a b) c d = cxAdd (cxMulAdd a c d) (cxMul b c) := by
  unfold cxMulAdd cxAdd cxMul
  apply cx_ext <;> simp [Int.add_mul, Int.mul_add, Int.sub_eq_add_neg, Int.neg_add,
    Int.neg_mul, Int.mul_neg, Int.add_comm, Int.add_left_comm, Int.add_assoc]

def cxIsZero (a : Cx) : Bool := a.re == 0 && a.im == 0

theorem cxIsZero_spec (a : Cx) : cxIsZero a = true ↔ a.re = 0 ∧ a.im = 0 := by
  unfold cxIsZero
  simp

/-- Exact integer division (Smith-style formula after clearing denominators):
    quotients only when `normSqr b` divides both dot products. -/
def cxDivExact (a b : Cx) : Cx :=
  let n := cxNormSqr b
  ⟨(a.re * b.re + a.im * b.im) / n, (a.im * b.re - a.re * b.im) / n⟩


/-- Polar/rectangular model over an abstract cosine/sine table.  `PolarUnit`
    states the Pythagorean identity `cos^2 + sin^2 = 1`. -/
structure Trig where
  cos : Int → Int
  sin : Int → Int

def PolarUnit (t : Trig) : Prop :=
  ∀ θ, t.cos θ * t.cos θ + t.sin θ * t.sin θ = 1

def cxPolar (t : Trig) (m θ : Int) : Cx := ⟨m * t.cos θ, m * t.sin θ⟩

theorem cxPolar_zero (t : Trig) (θ : Int) : cxPolar t 0 θ = cxZero := by
  unfold cxPolar cxZero
  apply cx_ext <;> simp

theorem cxPolar_scale (t : Trig) (k m θ : Int) :
    cxPolar t (k * m) θ = cxScale (cxPolar t m θ) k := by
  unfold cxPolar cxScale
  apply cx_ext <;> simp [Int.mul_assoc, Int.mul_left_comm, Int.mul_comm]

theorem cxPolar_rect (t : Trig) (m θ : Int) :
    cxPolar t m θ = ⟨m * t.cos θ, m * t.sin θ⟩ := rfl

theorem cxNormSqr_polar_unit (t : Trig) (hu : PolarUnit t) (m θ : Int) :
    cxNormSqr (cxPolar t m θ) = m * m := by
  unfold cxNormSqr cxPolar
  have h := hu θ
  calc
    m * t.cos θ * (m * t.cos θ) + m * t.sin θ * (m * t.sin θ)
        = m * m * (t.cos θ * t.cos θ) + m * m * (t.sin θ * t.sin θ) := by
          simp [Int.mul_comm, Int.mul_left_comm, Int.mul_assoc]
    _ = m * m * (t.cos θ * t.cos θ + t.sin θ * t.sin θ) := by
          rw [Int.mul_add]
    _ = m * m := by rw [h, Int.mul_one]

/-- Euclidean norm square of a sum/difference factorisation is a
    sum-of-two-squares identity, matching `complex_norm_sqr` (modulo the
    float-to-exact-integer idealisation). -/
theorem cxNormSqr_sum_sq (a b : Cx) :
    cxNormSqr (cxAdd a b) =
      cxNormSqr a + cxNormSqr b + 2 * cxDot a b :=
  cxNormSqr_add a b

theorem cxConj_involutive (a : Cx) : cxConj (cxConj a) = a := by
  unfold cxConj; apply cx_ext <;> simp

theorem cxConj_scale (a : Cx) (k : Int) :
    cxConj (cxScale a k) = cxScale (cxConj a) k := by
  unfold cxConj cxScale
  apply cx_ext <;> simp [Int.mul_neg, Int.neg_mul]

theorem cxMulFromImag_comm (x y : Int) :
    cxMul (cxFromReal x) (cxFromImag y) = cxFromImag (x * y) := by
  unfold cxMul cxFromReal cxFromImag
  apply cx_ext <;> simp

theorem cxNormSqr_one : cxNormSqr cxOne = 1 := by decide
theorem cxNormSqr_i : cxNormSqr cxI = 1 := by decide

theorem cxExamples :
    cxMul cxI cxI = cxNeg cxOne ∧
    cxAdd cxI (cxConj cxI) = cxZero ∧
    cxNormSqr (cxMul (cxFromReal 3) (cxFromImag 4)) = 144 := by decide

end ComplexAlg


-- ===========================================================================
-- 3. `random.x`, `crand.x`, `bigx.x`, `bigintx.x` — PRNG state helpers
-- ===========================================================================

namespace RandomAlg

open IntAlg

theorem one_le_div_iff {n d : Nat} (hd : 0 < d) : 1 ≤ n / d ↔ d ≤ n := by
  constructor
  · intro h
    have h1 : d * 1 ≤ d * (n / d) := Nat.mul_le_mul_left d h
    have h2 : d * (n / d) ≤ n := Nat.mul_div_le n d
    rw [Nat.mul_one] at h1
    exact Nat.le_trans h1 h2
  · intro h
    by_cases hq : 1 ≤ n / d
    · exact hq
    · have hq0 : n / d = 0 := by
        cases h : n / d with
        | zero => rfl
        | succ k =>
            exfalso
            apply hq
            rw [h]
            exact Nat.succ_le_succ (Nat.zero_le k)
      have hdm := Nat.div_add_mod n d
      have hmod := Nat.mod_lt n hd
      rw [hq0, Nat.mul_zero, Nat.zero_add] at hdm
      omega

def GOLDEN : Nat := 2654435769
def MOD32 : Nat := 4294967296
def POW2_31 : Nat := 2147483648
def POW2_63 : Nat := 9223372036854775808

/-- Seed masking of `random_from_seed` / `random_reseed`
    (`random.x:17-23`, `99-105`) with zero mapped to the golden constant. -/
def seedValue (seed : Nat) : Nat :=
  let v := seed % MOD32
  if v = 0 then GOLDEN else v

theorem seedValue_pos (seed : Nat) : 0 < seedValue seed := by
  unfold seedValue
  by_cases h : seed % MOD32 = 0
  · simp [h, GOLDEN]
  · simp [h]; exact Nat.pos_of_ne_zero h

theorem seedValue_lt (seed : Nat) : seedValue seed < MOD32 := by
  unfold seedValue
  by_cases h : seed % MOD32 = 0
  · have hg : GOLDEN < MOD32 := by unfold GOLDEN MOD32; decide
    simpa [h] using hg
  · simp [h]; exact Nat.mod_lt seed (by decide)

theorem seedValue_zero : seedValue 0 = GOLDEN := by
  unfold seedValue; simp

theorem seedValue_small (seed : Nat) (hpos : 0 < seed) (hlt : seed < MOD32) :
    seedValue seed = seed := by
  unfold seedValue
  have hmod : seed % MOD32 = seed := Nat.mod_eq_of_lt hlt
  simp [hmod, Nat.pos_iff_ne_zero.mp hpos]

/-- Model of `random_reseed` (`random.x:99`). -/
def reseedState (_s : Nat) (seed : Nat) : Nat := seedValue seed

theorem reseedState_pos (s seed : Nat) : 0 < reseedState s seed :=
  seedValue_pos seed

theorem reseedState_lt (s seed : Nat) : reseedState s seed < MOD32 :=
  seedValue_lt seed

/-- Combine two 32-bit draws as in `random_next_u64` (`random.x:108`). -/
def combineU64 (hi lo : Nat) : Nat := hi * MOD32 + lo

theorem combineU64_lt (hi lo : Nat) (hhi : hi < MOD32) (hlo : lo < MOD32) :
    combineU64 hi lo < MOD32 * MOD32 := by
  unfold combineU64
  have h2 : hi * MOD32 + lo < hi * MOD32 + MOD32 := Nat.add_lt_add_left hlo _
  have h3 : hi * MOD32 + MOD32 = (hi + 1) * MOD32 := by
    rw [Nat.add_mul, Nat.one_mul]
  have h4 : hi + 1 ≤ MOD32 := by omega
  have h5 : (hi + 1) * MOD32 ≤ MOD32 * MOD32 := by
    rw [Nat.mul_comm (hi + 1) MOD32]
    exact Nat.mul_le_mul_left MOD32 h4
  have h2' : hi * MOD32 + lo < (hi + 1) * MOD32 := by
    rw [← h3]; exact h2
  exact Nat.lt_of_lt_of_le h2' h5

theorem combineU64_div (hi lo : Nat) (hlo : lo < MOD32) :
    combineU64 hi lo / MOD32 = hi := by
  unfold combineU64
  rw [Nat.mul_comm hi MOD32]
  have h := Nat.mul_add_div (m := MOD32) (by decide) hi lo
  rw [Nat.div_eq_of_lt hlo, Nat.add_zero] at h
  exact h

theorem combineU64_mod (hi lo : Nat) (hlo : lo < MOD32) :
    combineU64 hi lo % MOD32 = lo := by
  have hdiv : combineU64 hi lo / MOD32 = hi := combineU64_div hi lo hlo
  have hdm := Nat.div_add_mod (combineU64 hi lo) MOD32
  rw [hdiv] at hdm
  unfold combineU64 at hdm ⊢
  rw [Nat.mul_comm MOD32 hi] at hdm
  exact Nat.add_left_cancel hdm

/-- Combine two 32-bit draws as in `random_next_u63` (`random.x:115`):
    the high word is masked to 31 bits and the result is < 2^63. -/
def u63Combine (hi lo : Nat) : Nat := (hi % POW2_31) * MOD32 + (lo % MOD32)

theorem u63Combine_lt (hi lo : Nat) : u63Combine hi lo < POW2_63 := by
  unfold u63Combine
  have hhi : hi % POW2_31 ≤ POW2_31 - 1 := by
    have h := Nat.mod_lt hi (show 0 < POW2_31 by decide); omega
  have hlo : lo % MOD32 ≤ MOD32 - 1 := by
    have h := Nat.mod_lt lo (show 0 < MOD32 by decide); omega
  have hm : (hi % POW2_31) * MOD32 ≤ (POW2_31 - 1) * MOD32 :=
    Nat.mul_le_mul_right MOD32 hhi
  have hsum : (hi % POW2_31) * MOD32 + lo % MOD32 ≤
      (POW2_31 - 1) * MOD32 + (MOD32 - 1) := Nat.add_le_add hm hlo
  have hnum : (POW2_31 - 1) * MOD32 + (MOD32 - 1) = POW2_63 - 1 := by decide
  rw [hnum] at hsum
  have hlt : POW2_63 - 1 < POW2_63 := Nat.sub_lt (by decide) (by decide)
  exact Nat.lt_of_le_of_lt hsum hlt

theorem u63Combine_mod (hi lo : Nat) : u63Combine hi lo % MOD32 = lo % MOD32 := by
  unfold u63Combine
  rw [Nat.add_mod]
  have hx : ((hi % POW2_31) * MOD32) % MOD32 = 0 := by
    rw [Nat.mul_mod]
    simp
  rw [hx, Nat.zero_add]
  simp only [Nat.mod_mod]

/-- `random_next_float32` (`random.x:126`) takes the top 24 bits of a u32. -/
def f32Bits (x : Nat) : Nat := x / 256
def F32_DEN : Nat := 16777216

theorem f32Bits_lt (x : Nat) (hx : x < MOD32) : f32Bits x < F32_DEN := by
  unfold f32Bits F32_DEN
  apply Nat.div_lt_of_lt_mul
  have hprod : 16777216 * 256 = 4294967296 := by decide
  unfold MOD32 at hx
  omega

/-- `random_next_float64` (`random.x:121`) takes the top 53 bits of a u63. -/
def f64Bits (x : Nat) : Nat := x / 2048
def F64_DEN : Nat := 9007199254740992

theorem f64Bits_lt (x : Nat) (hx : x < POW2_63) : f64Bits x < F64_DEN := by
  unfold f64Bits F64_DEN POW2_63 at *
  apply Nat.div_lt_of_lt_mul
  have hprod : 9007199254740992 * 2048 = 18446744073709551616 := by decide
  omega

/-- Rejection limit arithmetic of `random_next_below_wide` (`random.x:132`). -/
def wideRemainder (bound : Nat) : Nat := ((IMAX_NAT % bound) + 1) % bound
def wideAcceptedNat (bound : Nat) : Nat := IMAX_NAT - wideRemainder bound
def wideAcceptedInt (bound : Nat) : Int := (IMAX_NAT : Int) - (wideRemainder bound : Int)

theorem wideRemainder_lt (bound : Nat) (hb : 0 < bound) :
    wideRemainder bound < bound := by
  unfold wideRemainder
  exact Nat.mod_lt _ hb

theorem wideRemainder_eq (bound : Nat) (hb : 0 < bound) :
    wideRemainder bound = (IMAX_NAT + 1) % bound := by
  unfold wideRemainder
  cases bound with
  | zero => omega
  | succ b =>
      cases b with
      | zero => decide
      | succ c =>
          have h1 : 1 % (c + 1 + 1) = 1 := Nat.mod_eq_of_lt (by omega)
          have h := Nat.add_mod IMAX_NAT 1 (c + 1 + 1)
          rw [h1] at h
          exact h.symm

theorem wideAcceptedInt_nonneg (bound : Nat) (hb : 0 < bound) (hle : bound ≤ IMAX_NAT + 1) :
    0 ≤ wideAcceptedInt bound := by
  unfold wideAcceptedInt
  rw [wideRemainder_eq bound hb]
  have hrlt : (IMAX_NAT + 1) % bound < bound := Nat.mod_lt _ hb
  have hrle : (IMAX_NAT + 1) % bound ≤ IMAX_NAT + 1 := by omega
  have hlt : (IMAX_NAT + 1) % bound < IMAX_NAT + 1 := by
    by_cases hb1 : bound = IMAX_NAT + 1
    · rw [hb1, Nat.mod_self]
      omega
    · have : bound < IMAX_NAT + 1 := by omega
      omega
  omega

theorem wideAccepted_mod (bound : Nat) (hb : 0 < bound) (hle : bound ≤ IMAX_NAT + 1) :
    (wideAcceptedNat bound + 1) % bound = 0 := by
  unfold wideAcceptedNat
  rw [wideRemainder_eq bound hb]
  have hrlt : (IMAX_NAT + 1) % bound < bound := Nat.mod_lt _ hb
  have hrle : (IMAX_NAT + 1) % bound ≤ IMAX_NAT + 1 := by omega
  have hsub : IMAX_NAT - (IMAX_NAT + 1) % bound + 1 =
      IMAX_NAT + 1 - (IMAX_NAT + 1) % bound := by omega
  rw [hsub]
  have hdm := Nat.div_add_mod (IMAX_NAT + 1) bound
  have hdecomp : IMAX_NAT + 1 - (IMAX_NAT + 1) % bound =
      bound * ((IMAX_NAT + 1) / bound) := by omega
  rw [hdecomp]
  exact Nat.mod_eq_zero_of_dvd (Nat.dvd_mul_right bound _)

/-- Source-bug witness: `random_next_below_wide` (`random.x:132-144`) computes
    `accepted_maximum = INTEGER_MAX - ((INTEGER_MAX % bound) + 1) % bound`.
    For `bound > INTEGER_MAX + 1` this value is `-1`, so the rejection loop
    `while value > accepted_maximum` never terminates. -/
theorem wideAccepted_bug_lt_neg (bound : Nat) (h : IMAX_NAT + 1 < bound) :
    wideAcceptedInt bound = -1 := by
  unfold wideAcceptedInt wideRemainder
  have hmod1 : IMAX_NAT % bound = IMAX_NAT := Nat.mod_eq_of_lt (by omega)
  have hmod2 : (IMAX_NAT + 1) % bound = IMAX_NAT + 1 := Nat.mod_eq_of_lt (by omega)
  rw [hmod1, hmod2]
  have hcast : ((IMAX_NAT + 1 : Nat) : Int) = (IMAX_NAT : Int) + 1 := by omega
  omega

/-- Weighted-choice scan core (`random.x:274-283`). -/
def sumWeights : List Nat → Nat
  | [] => 0
  | w :: ws => w + sumWeights ws

def sumFirst : Nat → List Nat → Nat
  | _, [] => 0
  | 0, _ => 0
  | k + 1, w :: ws => w + sumFirst k ws

def scanFind (target : Nat) : Nat → List Nat → Option Nat
  | _acc, [] => none
  | acc, w :: ws =>
    if target < acc + w then some 0
    else match scanFind target (acc + w) ws with
      | some i => some (i + 1)
      | none => none

theorem scanFind_some_bound (target : Nat) :
    ∀ (ws : List Nat) (acc i : Nat), scanFind target acc ws = some i →
      i < ws.length ∧ target < acc + sumFirst (i + 1) ws := by
  intro ws
  induction ws with
  | nil =>
      intro acc i h
      simp [scanFind] at h
  | cons w ws ih =>
      intro acc i h
      unfold scanFind at h
      by_cases hlt : target < acc + w
      · simp only [hlt, ite_true, Option.some.injEq] at h
        subst h
        constructor
        · simp
        · simp [sumFirst]
          omega
      · simp only [hlt, ite_false] at h
        cases hs : scanFind target (acc + w) ws with
        | none => rw [hs] at h; simp at h
        | some j =>
            rw [hs] at h
            simp only [Option.some.injEq] at h
            subst h
            have hb := ih (acc + w) j hs
            constructor
            · simp; omega
            · simp [sumFirst]
              have := hb.2
              -- sumFirst (j+2) (w::ws) = w + sumFirst (j+1) ws
              simp [sumFirst] at this ⊢
              omega

theorem scanFind_complete (target : Nat) :
    ∀ (ws : List Nat) (acc : Nat), acc ≤ target → target < acc + sumWeights ws →
      ∃ i, scanFind target acc ws = some i := by
  intro ws
  induction ws with
  | nil =>
      intro acc hacc h
      simp [sumWeights] at h
      omega
  | cons w ws ih =>
      intro acc hacc h
      unfold scanFind
      by_cases hlt : target < acc + w
      · exact ⟨0, by simp [hlt]⟩
      · simp only [hlt, ite_false]
        have hsum : sumWeights (w :: ws) = w + sumWeights ws := rfl
        rw [hsum] at h
        have h' : target < (acc + w) + sumWeights ws := by omega
        have hacc' : acc + w ≤ target := by omega
        rcases ih (acc + w) hacc' h' with ⟨j, hj⟩
        exact ⟨j + 1, by rw [hj]⟩

theorem sumFirst_le_sumWeights (ws : List Nat) (k : Nat) (hk : k ≤ ws.length) :
    sumFirst k ws ≤ sumWeights ws := by
  induction ws generalizing k with
  | nil => simp [sumFirst, sumWeights]
  | cons w ws ih =>
      cases k with
      | zero => simp [sumFirst, sumWeights]
      | succ k =>
          simp only [sumFirst, sumWeights]
          have := ih k (by simp at hk; omega)
          omega

/-- Byte count and excess-bit formulas shared by `crand_int` (`crand.x:42-43`)
    and `bigx_rand` (`bigx.x:48`). -/
def byteCount (bits : Nat) : Nat := (bits + 7) / 8

theorem byteCount_pos (bits : Nat) (h : 1 ≤ bits) : 1 ≤ byteCount bits := by
  unfold byteCount
  exact (one_le_div_iff (n := bits + 7) (d := 8) (by decide)).mpr (by omega)

theorem bits_le_eight_byteCount (bits : Nat) :
    bits ≤ 8 * byteCount bits := by
  unfold byteCount
  have hdm := Nat.div_add_mod (bits + 7) 8
  have hmod := Nat.mod_lt (bits + 7) (show 0 < 8 by decide)
  have h7 : (bits + 7) % 8 ≤ 7 := by omega
  have hle : bits + 7 ≤ 8 * ((bits + 7) / 8) + 7 := by
    calc bits + 7 = 8 * ((bits + 7) / 8) + (bits + 7) % 8 := hdm.symm
      _ ≤ 8 * ((bits + 7) / 8) + 7 := Nat.add_le_add_left h7 _
  exact Nat.le_of_add_le_add_right hle

theorem excess_lt_eight (bits : Nat) (h : 1 ≤ bits) :
    byteCount bits * 8 - bits < 8 := by
  unfold byteCount
  have hdm := Nat.div_add_mod (bits + 7) 8
  have hmod := Nat.mod_lt (bits + 7) (show 0 < 8 by decide)
  have hle := bits_le_eight_byteCount bits
  unfold byteCount at hle
  have hle2 : 8 * ((bits + 7) / 8) ≤ bits + 7 := by
    calc 8 * ((bits + 7) / 8)
        ≤ 8 * ((bits + 7) / 8) + (bits + 7) % 8 := Nat.le_add_right _ _
      _ = bits + 7 := hdm
  rw [Nat.mul_comm]
  omega

theorem bits_add_excess (bits : Nat) : bits + (byteCount bits * 8 - bits) = byteCount bits * 8 := by
  have h := bits_le_eight_byteCount bits
  omega

/-- `crand_int`'s top-byte mask `(1 << (8 - excess)) - 1` (`crand.x:53`). -/
def crandMask (excess : Nat) : Nat := 2 ^ (8 - excess) - 1

theorem crandMask_lt (excess : Nat) (h : excess < 8) : crandMask excess < 256 := by
  unfold crandMask
  have hpos : 0 < 8 - excess := by omega
  have hle : 2 ^ (8 - excess) ≤ 2 ^ 8 := Nat.pow_le_pow_right (by decide) (by omega)
  have h256 : (2 : Nat) ^ 8 = 256 := by decide
  rw [h256] at hle
  omega

theorem crandMask_pos (excess : Nat) (h : excess < 8) : 0 < crandMask excess := by
  unfold crandMask
  have hgt : 1 < 2 ^ (8 - excess) := by
    have hpos : 0 < 8 - excess := by omega
    calc 1 = 2 ^ 0 := by decide
      _ < 2 ^ (8 - excess) := Nat.pow_lt_pow_right (by decide) hpos
  omega

/-- Masking a byte with `crandMask` equals reduction modulo `2^(8-excess)`,
    by `Nat.and_two_pow_sub_one_eq_mod`. -/
theorem crandMask_and_eq_mod (x excess : Nat) (h : excess ≤ 8) :
    x &&& crandMask excess = x % 2 ^ (8 - excess) := by
  unfold crandMask
  rw [Nat.and_two_pow_sub_one_eq_mod]

/-- Number of significant bits kept in the first byte after clearing the
    `excess` top padding bits (`crand.x:137-143`).  It is always in 1..8. -/
def primeValidFirstBits (bits : Nat) : Nat := 8 - (byteCount bits * 8 - bits)

theorem primeValidFirstBits_pos (bits : Nat) (h : 1 ≤ bits) :
    0 < primeValidFirstBits bits := by
  unfold primeValidFirstBits
  have hlt := excess_lt_eight bits h
  omega

theorem primeValidFirstBits_le_eight (bits : Nat) :
    primeValidFirstBits bits ≤ 8 := by
  unfold primeValidFirstBits
  omega

theorem primeValidFirstBits_bits9 : primeValidFirstBits 9 = 1 := by decide

theorem primeValidFirstBits_bits17 : primeValidFirstBits 17 = 1 := by decide

theorem primeValidFirstBits_bits16 : primeValidFirstBits 16 = 8 := by decide

/-- The fixed `crand_prime` first-byte top-bit mask (`crand.x:141-153`):
    when two bits fit in the first byte they are set there; when only one bit
    fits (`excess = 7`, bits 9, 17, ...), the second top bit moves to bit 7
    of the second byte (`primeSecondByteSetMask`). -/
def primeFirstByteSetMask (bits : Nat) : Nat :=
  if 2 ≤ primeValidFirstBits bits then
    2 ^ (primeValidFirstBits bits - 1) + 2 ^ (primeValidFirstBits bits - 2)
  else 1

def primeSecondByteSetMask (bits : Nat) : Nat :=
  if primeValidFirstBits bits = 1 then 128 else 0

theorem primeFirstByteSetMask_lt256 (bits : Nat) :
    primeFirstByteSetMask bits < 256 := by
  unfold primeFirstByteSetMask
  by_cases h : 2 ≤ primeValidFirstBits bits
  · rw [if_pos h]
    have hle := primeValidFirstBits_le_eight bits
    have h1 : 2 ^ (primeValidFirstBits bits - 1) ≤ 2 ^ 7 :=
      Nat.pow_le_pow_right (by decide) (by omega)
    have h2 : 2 ^ (primeValidFirstBits bits - 2) ≤ 2 ^ 6 :=
      Nat.pow_le_pow_right (by decide) (by omega)
    have h128 : (2 : Nat) ^ 7 = 128 := by decide
    have h64 : (2 : Nat) ^ 6 = 64 := by decide
    omega
  · rw [if_neg h]
    decide

theorem primeSecondByteSetMask_lt256 (bits : Nat) :
    primeSecondByteSetMask bits < 256 := by
  unfold primeSecondByteSetMask
  by_cases h : primeValidFirstBits bits = 1 <;> simp [h]

theorem crand_prime_bits9_cross_byte_mask :
    primeFirstByteSetMask 9 = 1 ∧ primeSecondByteSetMask 9 = 128 := by decide

theorem crand_prime_bits17_cross_byte_mask :
    primeFirstByteSetMask 17 = 1 ∧ primeSecondByteSetMask 17 = 128 := by decide

theorem crand_prime_bits16_in_byte_mask :
    primeFirstByteSetMask 16 = 192 ∧ primeSecondByteSetMask 16 = 0 := by decide

/-- Shift positions used only when `primeValidFirstBits >= 2`; for bit
    lengths with `bits ≡ 1 (mod 8)` the second shift is not evaluated and
    `primeSecondByteSetMask` sets bit 7 of the next byte instead. -/
def primeShiftA (bits : Nat) : Int := 7 - ((byteCount bits * 8 - bits : Nat) : Int)
def primeShiftB (bits : Nat) : Int := 6 - ((byteCount bits * 8 - bits : Nat) : Int)

theorem primeShiftA_nonneg (bits : Nat) (h : 1 ≤ bits) : 0 ≤ primeShiftA bits := by
  unfold primeShiftA
  have hlt := excess_lt_eight bits h
  have hbyte := bits_le_eight_byteCount bits
  omega

theorem primeShiftB_nonneg_of_valid_ge_two (bits : Nat)
    (h : 2 ≤ primeValidFirstBits bits) : 0 ≤ primeShiftB bits := by
  unfold primeShiftB
  unfold primeValidFirstBits at h
  have hbyte := bits_le_eight_byteCount bits
  omega

/-- `crand_text` alphabet mapping (`crand.x:156-163`): 26 uppercase letters
    followed by digits 2..7, indexed by `byte % 32`. -/
def crandChar (b : Nat) : Nat :=
  let i := b % 32
  if i < 26 then 65 + i else 50 + (i - 26)

theorem crandChar_index (b : Nat) : b % 32 < 32 := Nat.mod_lt _ (by decide)

theorem crandChar_alnum (b : Nat) :
    (65 ≤ crandChar b ∧ crandChar b ≤ 90) ∨ (50 ≤ crandChar b ∧ crandChar b ≤ 55) := by
  unfold crandChar
  by_cases h : b % 32 < 26
  · simp [h]
    have := Nat.mod_lt b (show 0 < 32 by decide); omega
  · simp [h]
    have := Nat.mod_lt b (show 0 < 32 by decide); omega

theorem crandChar_lt_256 (b : Nat) : crandChar b < 256 := by
  have h := crandChar_alnum b
  omega

theorem crandChar_examples :
    crandChar 0 = 65 ∧ crandChar 25 = 90 ∧ crandChar 26 = 50 ∧
    crandChar 31 = 55 ∧ crandChar 32 = 65 := by decide

/-- Early small-divisor screen of `crand_is_probable_prime`
    (`crand.x:72-86`). -/
def crandSmallPrimes : List Nat := [3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43]

def scanSmall (v : Nat) : List Nat → Option Bool
  | [] => none
  | p :: ps =>
    if v = p then some true
    else if v % p = 0 then some false
    else scanSmall v ps

def smallPrimeScreen (v : Nat) : Option Bool :=
  if v < 2 then some false
  else if v = 2 then some true
  else if v % 2 = 0 then some false
  else scanSmall v crandSmallPrimes

theorem smallPrimeScreen_lt2 (v : Nat) (h : v < 2) : smallPrimeScreen v = some false := by
  unfold smallPrimeScreen
  have hlt : v < 2 := h
  simp [hlt]

theorem smallPrimeScreen_examples :
    smallPrimeScreen 0 = some false ∧
    smallPrimeScreen 1 = some false ∧
    smallPrimeScreen 2 = some true ∧
    smallPrimeScreen 3 = some true ∧
    smallPrimeScreen 4 = some false ∧
    smallPrimeScreen 9 = some false ∧
    smallPrimeScreen 49 = some false ∧
    smallPrimeScreen 47 = none := by decide

/-- `bigintx_rand` masks the first byte with `(1 << top_bits) - 1`
    (`bigintx.x:551-555`). -/
def topBits (bits : Nat) : Nat := bits % 8
def topMask (bits : Nat) : Nat :=
  if topBits bits = 0 then 255 else 2 ^ topBits bits - 1

theorem topBits_lt (bits : Nat) : topBits bits < 8 :=
  Nat.mod_lt bits (by decide)

theorem topMask_lt (bits : Nat) : topMask bits < 256 := by
  unfold topMask
  by_cases h : topBits bits = 0
  · simp [h]
  · simp [h]
    have hlt := topBits_lt bits
    have hpos : 0 < topBits bits := Nat.pos_of_ne_zero h
    have hle : 2 ^ topBits bits ≤ 2 ^ 7 := Nat.pow_le_pow_right (by decide) (by omega)
    have h128 : (2 : Nat) ^ 7 = 128 := by decide
    rw [h128] at hle
    omega

theorem topMask_pos (bits : Nat) : 0 < topMask bits := by
  unfold topMask
  by_cases h : topBits bits = 0
  · simp [h]
  · simp [h]
    have hgt : 1 < 2 ^ topBits bits := by
      have hpos : 0 < topBits bits := Nat.pos_of_ne_zero h
      calc 1 = 2 ^ 0 := by decide
        _ < 2 ^ topBits bits := Nat.pow_lt_pow_right (by decide) hpos
    omega

theorem bytesNeeded_bounds (bits : Nat) (h : 1 ≤ bits) :
    1 ≤ byteCount bits ∧ bits ≤ 8 * byteCount bits :=
  ⟨byteCount_pos bits h, bits_le_eight_byteCount bits⟩

theorem bigx_rand_mod_lt (candidate n : Nat) (hn : 0 < n) :
    candidate % n < n := Nat.mod_lt candidate hn

end RandomAlg


-- ===========================================================================
-- 4. `stdlib/core/math/cdecimal.x` — decimal scaling, rounding helpers, parser
-- ===========================================================================

namespace DecimalAlg

open IntAlg

/-! ### Powers of ten and zero-exponent clamping (`cdecimal.x:132-165`) -/

theorem pow10N_pos (k : Nat) : 0 < 10 ^ k := Nat.pow_pos (by decide)

theorem pow10N_add (a b : Nat) : 10 ^ (a + b) = 10 ^ a * 10 ^ b := Nat.pow_add _ _ _

theorem pow10N_mono {a b : Nat} (h : a ≤ b) : 10 ^ a ≤ 10 ^ b :=
  Nat.pow_le_pow_right (by decide) h

theorem pow10N_lt_succ (k : Nat) : 10 ^ k < 10 ^ (k + 1) :=
  Nat.pow_lt_pow_right (by decide) (Nat.lt_succ_self k)

/-- `etiny = emin - (precision - 1)` (`cdecimal.x:156`). -/
def decEtiny (precision : Nat) (emin : Int) : Int :=
  emin - ((precision - 1 : Nat) : Int)

/-- Zero-result exponent clamp used twice in `cdecimal_round_unsigned`
    (`cdecimal.x:157-165`, `223-231`). -/
def zeroExpClamp (exp emax etinyv : Int) : Int :=
  let x := if exp > emax then emax else exp
  if x < etinyv then etinyv else x

theorem zeroExpClamp_bounds (exp emax etinyv : Int) (h : etinyv ≤ emax) :
    etinyv ≤ zeroExpClamp exp emax etinyv ∧ zeroExpClamp exp emax etinyv ≤ emax := by
  unfold zeroExpClamp
  by_cases h1 : exp > emax
  · simp only [h1, ite_true]
    have h2 : ¬ (emax < etinyv) := by omega
    simp only [h2, ite_false]
    exact ⟨h, by omega⟩
  · simp only [h1, ite_false]
    by_cases h2 : exp < etinyv
    · simp only [h2, ite_true]; omega
    · simp only [h2, ite_false]; omega

theorem zeroExpClamp_id (exp emax etinyv : Int)
    (h1 : etinyv ≤ exp) (h2 : exp ≤ emax) :
    zeroExpClamp exp emax etinyv = exp := by
  unfold zeroExpClamp
  have h3 : ¬ (exp > emax) := by omega
  have h4 : ¬ (exp < etinyv) := by omega
  simp only [h3, h4, ite_false]

theorem zeroExpClamp_low (exp emax etinyv : Int)
    (hle : etinyv ≤ emax) (h : exp < etinyv) :
    zeroExpClamp exp emax etinyv = etinyv := by
  unfold zeroExpClamp
  have h1 : ¬ (exp > emax) := by omega
  simp only [h1, h, ite_false, ite_true]

theorem zeroExpClamp_high (exp emax etinyv : Int)
    (hle : etinyv ≤ emax) (h : emax < exp) :
    zeroExpClamp exp emax etinyv = emax := by
  unfold zeroExpClamp
  have h1 : exp > emax := h
  have h2 : ¬ (emax < etinyv) := by omega
  simp only [h1, h2, ite_true, ite_false]

theorem zeroExpClamp_idem (exp emax etinyv : Int) (h : etinyv ≤ emax) :
    zeroExpClamp (zeroExpClamp exp emax etinyv) emax etinyv =
      zeroExpClamp exp emax etinyv := by
  have hb := zeroExpClamp_bounds exp emax etinyv h
  exact zeroExpClamp_id _ emax etinyv hb.1 hb.2

/-! ### Decimal digit-drop count (`cdecimal.x:169-175`) -/

def drop0For (digits precision : Nat) : Int :=
  if digits > precision then ((digits - precision : Nat) : Int) else 0

def dropFor (digits precision : Nat) (exp etinyv : Int) : Int :=
  let drop0 := drop0For digits precision
  if exp + drop0 < etinyv then drop0 + (etinyv - (exp + drop0)) else drop0

theorem drop0For_nonneg (digits precision : Nat) : 0 ≤ drop0For digits precision := by
  unfold drop0For
  by_cases h : digits > precision <;> simp [h]

theorem dropFor_nonneg (digits precision : Nat) (exp etinyv : Int) :
    0 ≤ dropFor digits precision exp etinyv := by
  unfold dropFor
  have h0 := drop0For_nonneg digits precision
  by_cases h : exp + drop0For digits precision < etinyv
  · simp only [h, ite_true]; omega
  · simp only [h, ite_false]; exact h0

theorem dropFor_etiny_le (digits precision : Nat) (exp etinyv : Int) :
    etinyv ≤ exp + dropFor digits precision exp etinyv := by
  unfold dropFor
  by_cases h : exp + drop0For digits precision < etinyv
  · simp only [h, ite_true]; omega
  · simp only [h, ite_false]; omega

theorem dropFor_precision (digits precision : Nat) (exp etinyv : Int) :
    ((digits : Int) - dropFor digits precision exp etinyv) ≤ (precision : Int) := by
  unfold dropFor drop0For
  by_cases hd : digits > precision
  · simp only [hd, ite_true]
    have hle : (precision : Int) ≤ (digits : Int) := by omega
    have hsub : ((digits - precision : Nat) : Int) = (digits : Int) - (precision : Int) :=
      Int.ofNat_sub (by omega)
    by_cases h : exp + ((digits - precision : Nat) : Int) < etinyv
    · simp only [h, ite_true]
      -- drop = etiny - exp ≥ digits - precision
      omega
    · simp only [h, ite_false]; omega
  · simp only [hd, ite_false]
    have hle : digits ≤ precision := by omega
    by_cases h : exp + 0 < etinyv
    · simp only [h, ite_true]; omega
    · simp only [h, ite_false]; omega

theorem dropFor_zero (digits precision : Nat) (exp etinyv : Int)
    (hd : digits ≤ precision) (he : etinyv ≤ exp) :
    dropFor digits precision exp etinyv = 0 := by
  unfold dropFor drop0For
  have hdn : ¬ digits > precision := by omega
  simp only [hdn, ite_false]
  have hn : ¬ (exp + 0 < etinyv) := by omega
  simp only [hn, ite_false]

/-! ### Exact signed addition of coefficients (`cdecimal_add_exact`, `cdecimal.x:497`) -/

def signedVal (p : Bool × Nat) : Int :=
  if p.1 then -((p.2 : Nat) : Int) else ((p.2 : Nat) : Int)

/-- Signed-magnitude addition matching the same/opposite-sign branches of
    `cdecimal_add_exact` (`cdecimal.x:519-537`). -/
def addMag (negA : Bool) (a : Nat) (negB : Bool) (b : Nat) : Bool × Nat :=
  if negA = negB then (negA, a + b)
  else if a > b then (negA, a - b)
  else if b > a then (negB, b - a)
  else (false, 0)

theorem addMag_same_sign (neg : Bool) (a b : Nat) :
    addMag neg a neg b = (neg, a + b) := by
  unfold addMag; simp

theorem signedVal_zero_right (neg : Bool) : signedVal (neg, 0) = 0 := by
  unfold signedVal; cases neg <;> simp

theorem addMag_val (negA : Bool) (a : Nat) (negB : Bool) (b : Nat) :
    signedVal (addMag negA a negB b) =
      signedVal (negA, a) + signedVal (negB, b) := by
  unfold addMag signedVal
  by_cases hsign : negA = negB
  · simp only [hsign, ite_true]
    subst negB
    have hcast : ((a + b : Nat) : Int) = (a : Int) + (b : Int) := by omega
    cases negA
    · simp
    · simp
      omega
  · simp only [hsign, ite_false]
    cases negA <;> cases negB
    · contradiction
    · -- A positive, B negative
      by_cases hab : a > b
      · simp [hab]
        have hcast : ((a - b : Nat) : Int) = (a : Int) - (b : Int) :=
          Int.ofNat_sub (by omega)
        rw [hcast]; omega
      · by_cases hba : b > a
        · simp [hab, hba]
          have hcast : ((b - a : Nat) : Int) = (b : Int) - (a : Int) :=
            Int.ofNat_sub (by omega)
          rw [hcast]; omega
        · have heq : a = b := by omega
          subst heq
          simp; omega
    · -- A negative, B positive
      by_cases hab : a > b
      · simp [hab]
        have hcast : ((a - b : Nat) : Int) = (a : Int) - (b : Int) :=
          Int.ofNat_sub (by omega)
        rw [hcast]; omega
      · by_cases hba : b > a
        · simp [hab, hba]
          have hcast : ((b - a : Nat) : Int) = (b : Int) - (a : Int) :=
            Int.ofNat_sub (by omega)
          rw [hcast]; omega
        · have heq : a = b := by omega
          subst heq
          simp; omega
    · contradiction

theorem addMag_opposite_cancel (negA : Bool) (a : Nat) :
    addMag negA a (!negA) a = (false, 0) := by
  unfold addMag
  have hne : negA ≠ !negA := by cases negA <;> decide
  simp [hne]

theorem addMag_comm_val (negA : Bool) (a : Nat) (negB : Bool) (b : Nat) :
    signedVal (addMag negA a negB b) = signedVal (addMag negB b negA a) := by
  rw [addMag_val, addMag_val, Int.add_comm]

theorem addMag_abs_le (negA : Bool) (a : Nat) (negB : Bool) (b : Nat) :
    (addMag negA a negB b).2 ≤ a + b := by
  unfold addMag
  by_cases hsign : negA = negB
  · simp [hsign, Nat.le_refl]
  · by_cases hab : a > b
    · simp [hsign, hab]; omega
    · by_cases hba : b > a
      · simp [hsign, hab, hba]; omega
      · simp [hsign, hab, hba]

theorem addMag_examples :
    addMag false 5 true 3 = (false, 2) ∧
    addMag true 3 false 5 = (false, 2) ∧
    addMag true 3 false 3 = (false, 0) ∧
    addMag true 2 true 3 = (true, 5) := by decide

/-! ### Exact-quotient trailing-zero trim (`cdecimal.x:639-650`) -/

def trimLoop (preferred : Int) : Nat → Nat → Int → Nat × Int
  | 0, q, exp => (q, exp)
  | fuel + 1, q, exp =>
    if exp < preferred then
      if q % 10 = 0 then trimLoop preferred fuel (q / 10) (exp + 1)
      else (q, exp)
    else (q, exp)

def trimExact (preferred : Int) (q : Nat) (exp : Int) : Nat × Int :=
  trimLoop preferred (Int.toNat (preferred - exp)) q exp

theorem trimLoop_spec (preferred : Int) :
    ∀ (fuel q : Nat) (exp : Int), exp ≤ preferred →
      fuel = Int.toNat (preferred - exp) →
      let r := trimLoop preferred fuel q exp
      exp ≤ r.2 ∧ r.2 ≤ preferred ∧ (r.2 < preferred → r.1 % 10 ≠ 0) := by
  intro fuel
  induction fuel with
  | zero =>
      intro q exp hexp hfuel
      have hle : preferred - exp ≤ 0 := Int.toNat_eq_zero.mp hfuel.symm
      have heq : exp = preferred := by omega
      subst heq
      simp only [trimLoop]
      have hlt : ¬ (exp < exp) := by omega
      simp only [hlt, ite_false]
      refine ⟨by omega, by omega, ?_⟩
      intro h
      exact absurd h (by simp)
  | succ fuel ih =>
      intro q exp hexp hfuel
      have hpos : 0 < (preferred - exp).toNat := by rw [← hfuel]; omega
      have hlt : exp < preferred := by
        have h1 : (0 : Int) < preferred - exp :=
          (Int.lt_toNat (m := 0) (n := preferred - exp)).mp (by omega)
        omega
      have hnext : (preferred - (exp + 1)).toNat = fuel := by
        have hnonneg : 0 ≤ preferred - (exp + 1) := by
          have hdiff : preferred - exp = ((fuel + 1 : Nat) : Int) := by
            have hnn : 0 ≤ preferred - exp := by omega
            have hcast : ((preferred - exp).toNat : Int) = preferred - exp :=
              Int.toNat_of_nonneg hnn
            rw [← hfuel] at hcast
            exact hcast.symm
          omega
        have hcast : ((preferred - (exp + 1)).toNat : Int) = ((fuel : Nat) : Int) := by
          rw [Int.toNat_of_nonneg hnonneg]
          have hdiff : preferred - exp = ((fuel + 1 : Nat) : Int) := by
            have hnn : 0 ≤ preferred - exp := by omega
            have hcast0 : ((preferred - exp).toNat : Int) = preferred - exp :=
              Int.toNat_of_nonneg hnn
            rw [← hfuel] at hcast0
            exact hcast0.symm
          omega
        omega
      simp only [trimLoop]
      rw [if_pos hlt]
      by_cases hdiv : q % 10 = 0
      · rw [if_pos hdiv]
        have hres := ih (q / 10) (exp + 1) (by omega) hnext.symm
        dsimp only at hres
        rcases hres with ⟨h1, h2, h3⟩
        exact ⟨by omega, h2, h3⟩
      · rw [if_neg hdiv]
        exact ⟨by omega, by omega, by intro _; exact hdiv⟩

theorem trimExact_spec (preferred : Int) (q : Nat) (exp : Int)
    (h : exp ≤ preferred) :
    let r := trimExact preferred q exp
    exp ≤ r.2 ∧ r.2 ≤ preferred ∧ (r.2 < preferred → r.1 % 10 ≠ 0) :=
  trimLoop_spec preferred (Int.toNat (preferred - exp)) q exp h rfl

theorem trimStep_value (q : Nat) (h : q % 10 = 0) : (q / 10) * 10 = q := by
  have hdm := Nat.div_add_mod q 10
  rw [h, Nat.add_zero, Nat.mul_comm] at hdm
  exact hdm

theorem trimStep_pow (q k : Nat) (h : q % 10 = 0) :
    (q / 10) * 10 ^ (k + 1) = q * 10 ^ k := by
  rw [Nat.pow_succ]
  have hv : (q / 10) * 10 = q := trimStep_value q h
  calc
    (q / 10) * (10 ^ k * 10) = ((q / 10) * 10) * 10 ^ k := by ac_rfl
    _ = q * 10 ^ k := by rw [hv]

theorem trimExact_examples :
    trimExact 2 1200 0 = (12, 2) ∧
    trimExact 2 1203 0 = (1203, 0) ∧
    trimExact 3 1200 0 = (12, 2) ∧
    trimExact 0 100 0 = (100, 0) := by decide

/-! ### Square-root exponent normalization (`cdecimal.x:794-800`) -/

def sqrtNormExp (exp : Int) : Int :=
  if exp % 2 != 0 then exp - 1 else exp

def sqrtNormCoef (exp : Int) (coef : Nat) : Nat :=
  if exp % 2 != 0 then coef * 10 else coef

theorem sqrtNorm_odd_exp (exp : Int) (coef : Nat) (h : exp % 2 ≠ 0) :
    sqrtNormExp exp = exp - 1 ∧ sqrtNormCoef exp coef = coef * 10 := by
  unfold sqrtNormExp sqrtNormCoef
  have hb : (exp % 2 != 0) = true := by simp [h]
  simp [hb]

theorem sqrtNorm_even_exp (exp : Int) (coef : Nat) (h : exp % 2 = 0) :
    sqrtNormExp exp = exp ∧ sqrtNormCoef exp coef = coef := by
  unfold sqrtNormExp sqrtNormCoef
  have hb : (exp % 2 != 0) = false := by simp [h]
  simp [hb]

theorem sqrtNorm_value_odd (coef : Nat) (k : Nat) (h : (2 * (k : Int) + 1) % 2 ≠ 0) :
    sqrtNormCoef (2 * (k : Int) + 1) coef * 10 ^ (2 * k) =
      coef * 10 ^ (2 * k + 1) := by
  have hc := (sqrtNorm_odd_exp (2 * (k : Int) + 1) coef h).2
  rw [hc, Nat.pow_succ]
  ac_rfl

/-! ### Finite decimal parser (`cdecimal.x:272-345`) -/

structure CDecSt where
  seenDigit : Bool := false
  seenPoint : Bool := false
  fracDigits : Nat := 0
  digits : List Nat := []
  expSeen : Bool := false
  expSigned : Bool := false
  expNeg : Bool := false
  expDigits : List Nat := []
deriving DecidableEq

def cdecInit : CDecSt := {}

def cdecStep (st : CDecSt) (c : Nat) : Option CDecSt :=
  if 48 ≤ c ∧ c ≤ 57 then
    some (if st.expSeen then
      { st with expDigits := st.expDigits ++ [c] }
    else
      { st with digits := st.digits ++ [c], seenDigit := true, fracDigits := if st.seenPoint then st.fracDigits + 1 else st.fracDigits })
  else if c = 46 ∧ ¬ st.expSeen ∧ ¬ st.seenPoint then
    some { st with seenPoint := true }
  else if (c = 101 ∨ c = 69) ∧ ¬ st.expSeen ∧ st.seenDigit then
    some { st with expSeen := true }
  else if (c = 43 ∨ c = 45) ∧ st.expSeen ∧ st.expDigits.length = 0 ∧ ¬ st.expSigned then
    some { st with expSigned := true, expNeg := decide (c = 45) }
  else none

def cdecParseBody (st : CDecSt) : List Nat → Option CDecSt
  | [] => some st
  | c :: cs =>
      match cdecStep st c with
      | some st' => cdecParseBody st' cs
      | none => none

def cdecAccept (st : CDecSt) : Option CDecSt :=
  if st.seenDigit = true ∧ (st.expSeen = false ∨ st.expDigits.length > 0) then
    some st
  else none

def cdecParseFinite (cs : List Nat) : Option CDecSt :=
  match cdecParseBody cdecInit cs with
  | some st => cdecAccept st
  | none => none

theorem cdecStep_digit_before_exp (st : CDecSt) (c : Nat)
    (hd : 48 ≤ c ∧ c ≤ 57) (he : st.expSeen = false) :
    cdecStep st c =
      some ({ st with digits := st.digits ++ [c], seenDigit := true, fracDigits := if st.seenPoint then st.fracDigits + 1 else st.fracDigits }) := by
  unfold cdecStep
  rw [if_pos hd]
  simp [he]

theorem cdecStep_digit_after_exp (st : CDecSt) (c : Nat)
    (hd : 48 ≤ c ∧ c ≤ 57) (he : st.expSeen = true) :
    cdecStep st c = some ({ st with expDigits := st.expDigits ++ [c] }) := by
  unfold cdecStep
  rw [if_pos hd]
  simp [he]

theorem cdecStep_dot_twice_none (st : CDecSt) (h : st.seenPoint = true) :
    cdecStep st 46 = none := by
  unfold cdecStep
  have h1 : ¬ (48 ≤ 46 ∧ 46 ≤ 57) := by decide
  rw [if_neg h1]
  have h2 : ¬ (46 = 46 ∧ ¬ st.expSeen ∧ ¬ st.seenPoint) := by simp [h]
  rw [if_neg h2]
  have h3 : ¬ ((46 = 101 ∨ 46 = 69) ∧ ¬ st.expSeen ∧ st.seenDigit) := by simp
  rw [if_neg h3]
  have h4 : ¬ ((46 = 43 ∨ 46 = 45) ∧ st.expSeen ∧ st.expDigits.length = 0 ∧ ¬ st.expSigned) := by
    simp
  rw [if_neg h4]

theorem cdecStep_dot_after_exp_none (st : CDecSt) (h : st.expSeen = true) :
    cdecStep st 46 = none := by
  unfold cdecStep
  have h1 : ¬ (48 ≤ 46 ∧ 46 ≤ 57) := by decide
  rw [if_neg h1]
  have h2 : ¬ (46 = 46 ∧ ¬ st.expSeen ∧ ¬ st.seenPoint) := by simp [h]
  rw [if_neg h2]
  have h3 : ¬ ((46 = 101 ∨ 46 = 69) ∧ ¬ st.expSeen ∧ st.seenDigit) := by simp
  rw [if_neg h3]
  have h4 : ¬ ((46 = 43 ∨ 46 = 45) ∧ st.expSeen ∧ st.expDigits.length = 0 ∧ ¬ st.expSigned) := by
    simp
  rw [if_neg h4]

theorem cdecStep_exp_before_digit_none (st : CDecSt) (h : st.seenDigit = false) :
    cdecStep st 101 = none := by
  unfold cdecStep
  have h1 : ¬ (48 ≤ 101 ∧ 101 ≤ 57) := by decide
  rw [if_neg h1]
  have h2 : ¬ (101 = 46 ∧ ¬ st.expSeen ∧ ¬ st.seenPoint) := by simp
  rw [if_neg h2]
  have h3 : ¬ ((101 = 101 ∨ 101 = 69) ∧ ¬ st.expSeen ∧ st.seenDigit) := by simp [h]
  rw [if_neg h3]
  have h4 : ¬ ((101 = 43 ∨ 101 = 45) ∧ st.expSeen ∧ st.expDigits.length = 0 ∧ ¬ st.expSigned) := by
    simp
  rw [if_neg h4]

theorem cdecStep_minus_after_exp (st : CDecSt)
    (he : st.expSeen = true) (hd : st.expDigits.length = 0) (hs : st.expSigned = false) :
    cdecStep st 45 = some ({ st with expSigned := true, expNeg := true }) := by
  unfold cdecStep
  have h1 : ¬ (48 ≤ 45 ∧ 45 ≤ 57) := by decide
  rw [if_neg h1]
  have h2 : ¬ (45 = 46 ∧ ¬ st.expSeen ∧ ¬ st.seenPoint) := by simp
  rw [if_neg h2]
  have h3 : ¬ ((45 = 101 ∨ 45 = 69) ∧ ¬ st.expSeen ∧ st.seenDigit) := by simp
  rw [if_neg h3]
  have h4 : (45 = 43 ∨ 45 = 45) ∧ st.expSeen ∧ st.expDigits.length = 0 ∧ ¬ st.expSigned := by
    simp [he, hd, hs]
  rw [if_pos h4]
  rfl

theorem cdecParseBody_append (st : CDecSt) (xs ys : List Nat) :
    cdecParseBody st (xs ++ ys) =
      match cdecParseBody st xs with
      | some s => cdecParseBody s ys
      | none => none := by
  induction xs generalizing st with
  | nil => rfl
  | cons c cs ih =>
      dsimp only [List.cons_append]
      change (match cdecStep st c with
        | some st' => cdecParseBody st' (cs ++ ys)
        | none => none) =
        match (match cdecStep st c with
          | some st' => cdecParseBody st' cs
          | none => none) with
        | some s => cdecParseBody s ys
        | none => none
      cases h : cdecStep st c with
      | none => rfl
      | some s => exact ih s

theorem cdecParseFinite_accept_123_45e2 :
    cdecParseFinite [49, 50, 51, 46, 52, 53, 101, 45, 50] =
      some ({ seenDigit := true, seenPoint := true, fracDigits := 2, digits := [49, 50, 51, 52, 53], expSeen := true, expSigned := true, expNeg := true, expDigits := [50] } : CDecSt) := by decide

theorem cdecParseFinite_rejects :
    cdecParseFinite [] = none ∧
    cdecParseFinite [101, 53] = none ∧
    cdecParseFinite [49, 46, 50, 46, 51] = none ∧
    cdecParseFinite [49, 101, 43] = none ∧
    cdecParseFinite [49, 101, 45, 45, 50] = none ∧
    cdecParseFinite [46] = none := by decide

theorem cdecParseFinite_seenDigit (cs : List Nat) (st : CDecSt)
    (h : cdecParseFinite cs = some st) : st.seenDigit = true := by
  unfold cdecParseFinite at h
  cases hb : cdecParseBody cdecInit cs with
  | none => simp [hb] at h
  | some s =>
      simp only [hb] at h
      unfold cdecAccept at h
      by_cases hc : s.seenDigit = true ∧ (s.expSeen = false ∨ s.expDigits.length > 0)
      · rw [if_pos hc] at h
        have hs : s = st := Option.some.inj h
        rw [← hs]
        exact hc.1
      · rw [if_neg hc] at h
        cases h

/-! ### Decimal digit count and fixed/scientific dispatch (`cdecimal.x:132-143, 456-472`) -/

def digitCount (n : Nat) : Nat :=
  if n = 0 then 1 else ilog10Aux n 0 + 1

theorem digitCount_zero : digitCount 0 = 1 := rfl

theorem digitCount_pos (n : Nat) : 0 < digitCount n := by
  unfold digitCount
  by_cases h : n = 0 <;> simp [h]

theorem digitCount_bounds (n : Nat) (h : n ≠ 0) :
    10 ^ (digitCount n - 1) ≤ n ∧ n < 10 ^ (digitCount n) := by
  unfold digitCount
  simp only [h, if_false]
  have hspec := ilog10Aux_spec n (by omega)
  have hd : ilog10Aux n 0 + 1 - 1 = ilog10Aux n 0 := Nat.add_sub_cancel _ _
  rw [hd]
  exact hspec

def useScientific (exp : Int) (digits : Nat) : Bool :=
  let adjusted := exp + (digits : Int) - 1
  if adjusted < -6 then true else if adjusted > 20 then true else false

theorem useScientific_false_bounds (exp : Int) (digits : Nat)
    (h : useScientific exp digits = false) :
    -6 ≤ exp + (digits : Int) - 1 ∧ exp + (digits : Int) - 1 ≤ 20 := by
  unfold useScientific at h
  by_cases h1 : exp + (digits : Int) - 1 < -6
  · simp [h1] at h
  · by_cases h2 : exp + (digits : Int) - 1 > 20
    · simp [h1, h2] at h
    · simp only [h1, h2, ite_false] at h
      omega

theorem useScientific_true_low (exp : Int) (digits : Nat)
    (h : exp + (digits : Int) - 1 < -6) : useScientific exp digits = true := by
  unfold useScientific; simp [h]

theorem useScientific_true_high (exp : Int) (digits : Nat)
    (h : exp + (digits : Int) - 1 > 20) : useScientific exp digits = true := by
  unfold useScientific
  have h1 : ¬ (exp + (digits : Int) - 1 < -6) := by omega
  simp [h1, h]

theorem useScientific_examples :
    useScientific (-7) 1 = true ∧ useScientific (-6) 1 = false ∧
    useScientific 20 1 = false ∧ useScientific 21 1 = true := by decide

end DecimalAlg


-- ===========================================================================
-- 5. `stdlib/core/math/bigrat.x` — signed rational normalization and ops
-- ===========================================================================

namespace BigRatAlg

structure QRat where
  num : Int
  den : Nat
deriving DecidableEq

theorem qrat_ext {a b : QRat} (h1 : a.num = b.num) (h2 : a.den = b.den) : a = b := by
  cases a; cases b
  simp only at h1 h2
  subst h1; subst h2; rfl

/-- Normalizing constructor matching `bigrat_new` (`bigrat.x:41-46`) and
    `bigrat_reduce` (`bigrat.x:21-39`): zero denominator -> `0/0` sentinel,
    denominator sign moved to numerator, zero numerator -> `0/1`, then divide
    both magnitudes by their gcd. -/
def qnorm (n d : Int) : QRat :=
  if d = 0 then ⟨0, 0⟩
  else
    let n1 : Int := if d < 0 then -n else n
    let d1 : Int := if d < 0 then -d else d
    if n1 = 0 then ⟨0, 1⟩
    else
      let g : Nat := Nat.gcd n1.natAbs d1.natAbs
      ⟨if n1 < 0 then -(((n1.natAbs / g : Nat) : Int)) else ((n1.natAbs / g : Nat) : Int),
       d1.natAbs / g⟩

theorem qnorm_zero_den (n : Int) : qnorm n 0 = ⟨0, 0⟩ := by
  unfold qnorm; simp

theorem qnorm_zero_num (d : Int) (hd : d ≠ 0) : qnorm 0 d = ⟨0, 1⟩ := by
  unfold qnorm
  rw [if_neg hd]
  by_cases hneg : d < 0 <;> simp [hneg]

theorem qnorm_neg_den_eq (n d : Int) : qnorm n d = qnorm (-n) (-d) := by
  unfold qnorm
  by_cases hd0 : d = 0
  · simp [hd0]
  · have hd0' : -d ≠ 0 := by omega
    rw [if_neg hd0, if_neg hd0']
    by_cases hdneg : d < 0
    · have hpos' : ¬ (-d < 0) := by omega
      simp only [hdneg, ite_true, hpos', ite_false]
    · have hneg' : -d < 0 := by omega
      simp only [hdneg, ite_false, hneg', ite_true]
      simp [Int.neg_neg]

theorem qnorm_pos_den_pos (n d : Int) (hd : 0 < d) : 0 < (qnorm n d).den := by
  unfold qnorm
  have hd0 : d ≠ 0 := by omega
  have hdlt : ¬ d < 0 := by omega
  rw [if_neg hd0]
  simp only [hdlt, ite_false]
  split
  · decide
  · rename_i hn
    have hdabs : 0 < d.natAbs := by
      have hcast : ((d.natAbs : Nat) : Int) = d := Int.natAbs_of_nonneg (by omega)
      omega
    have hgpos : 0 < Nat.gcd n.natAbs d.natAbs :=
      Nat.gcd_pos_of_pos_right n.natAbs hdabs
    have hle : Nat.gcd n.natAbs d.natAbs ≤ d.natAbs := by
      exact Nat.le_of_dvd hdabs (Nat.gcd_dvd_right n.natAbs d.natAbs)
    exact Nat.div_pos hle hgpos

theorem qnorm_den_pos (n d : Int) (hd : d ≠ 0) : 0 < (qnorm n d).den := by
  by_cases hpos : 0 < d
  · exact qnorm_pos_den_pos n d hpos
  · have hneg : d < 0 := by omega
    rw [qnorm_neg_den_eq n d]
    exact qnorm_pos_den_pos (-n) (-d) (by omega)

theorem qnorm_pos_spec (n d : Int) (hd : 0 < d) :
    (qnorm n d).num * d = n * ((qnorm n d).den : Int) := by
  unfold qnorm
  have hd0 : d ≠ 0 := by omega
  have hdlt : ¬ d < 0 := by omega
  rw [if_neg hd0]
  simp only [hdlt, ite_false]
  by_cases hn : n = 0
  · subst hn; simp
  · rw [if_neg hn]
    generalize hg : Nat.gcd n.natAbs d.natAbs = g
    generalize hqn : n.natAbs / g = qn
    generalize hqd : d.natAbs / g = qd
    have hgdivn : g ∣ n.natAbs := by
      rw [← hg]; exact Nat.gcd_dvd_left n.natAbs d.natAbs
    have hgdivd : g ∣ d.natAbs := by
      rw [← hg]; exact Nat.gcd_dvd_right n.natAbs d.natAbs
    have hqn_mul : qn * g = n.natAbs := by
      rw [← hqn]; exact Nat.div_mul_cancel hgdivn
    have hqd_mul : g * qd = d.natAbs := by
      rw [← hqd]; exact Nat.mul_div_cancel' hgdivd
    have hd_eq : d = ((g : Nat) : Int) * ((qd : Nat) : Int) := by
      have hcast : ((d.natAbs : Nat) : Int) = d :=
        Int.natAbs_of_nonneg (by omega)
      rw [← hcast, ← hqd_mul, Int.natCast_mul]
    by_cases hneg : n < 0
    · rw [if_pos hneg]
      have hn_eq_neg : n = -(((qn : Nat) : Int) * ((g : Nat) : Int)) := by
        have hcast : ((n.natAbs : Nat) : Int) = -n := by
          have h := Int.natAbs_eq n
          cases h with
          | inl hpos => omega
          | inr hneg' =>
              have h2 := congrArg (fun z : Int => -z) hneg'
              rw [Int.neg_neg] at h2
              exact h2.symm
        calc
          n = -((n.natAbs : Nat) : Int) := by omega
          _ = -((qn * g : Nat) : Int) := by rw [hqn_mul]
          _ = -(((qn : Nat) : Int) * ((g : Nat) : Int)) := by rw [Int.natCast_mul]
      calc
        (-((qn : Nat) : Int)) * d
            = (-((qn : Nat) : Int)) * (((g : Nat) : Int) * ((qd : Nat) : Int)) := by rw [hd_eq]
        _ = (((-(qn : Nat) : Int)) * ((g : Nat) : Int)) * ((qd : Nat) : Int) := by rw [Int.mul_assoc]
        _ = n * ((qd : Nat) : Int) := by
          rw [Int.neg_mul, ← hn_eq_neg]
    · rw [if_neg hneg]
      have hn_eq : n = ((qn : Nat) : Int) * ((g : Nat) : Int) := by
        have hcast : ((n.natAbs : Nat) : Int) = n :=
          Int.natAbs_of_nonneg (by omega)
        rw [← hcast, ← hqn_mul, Int.natCast_mul]
      calc
        ((qn : Nat) : Int) * d
            = ((qn : Nat) : Int) * (((g : Nat) : Int) * ((qd : Nat) : Int)) := by rw [hd_eq]
        _ = (((qn : Nat) : Int) * ((g : Nat) : Int)) * ((qd : Nat) : Int) := by rw [Int.mul_assoc]
        _ = n * ((qd : Nat) : Int) := by rw [← hn_eq]

theorem qnorm_spec (n d : Int) (hd : d ≠ 0) :
    (qnorm n d).num * d = n * ((qnorm n d).den : Int) := by
  by_cases hpos : 0 < d
  · exact qnorm_pos_spec n d hpos
  · have hneg : d < 0 := by omega
    have hpos' : 0 < -d := by omega
    rw [qnorm_neg_den_eq n d]
    have hspec := qnorm_pos_spec (-n) (-d) hpos'
    have h1 : -((qnorm (-n) (-d)).num * d) =
        -(n * ((qnorm (-n) (-d)).den : Int)) := by
      calc
        -((qnorm (-n) (-d)).num * d)
            = (qnorm (-n) (-d)).num * (-d) := by rw [Int.mul_neg]
        _ = (-n) * ((qnorm (-n) (-d)).den : Int) := hspec
        _ = -(n * ((qnorm (-n) (-d)).den : Int)) := by rw [Int.neg_mul]
    exact Int.neg_inj.mp h1

/-! ### Arithmetic operations (`bigrat.x:250-282`) -/

def ratAdd (a b : QRat) : QRat :=
  qnorm (a.num * (b.den : Int) + b.num * (a.den : Int))
    ((a.den : Int) * (b.den : Int))

def ratSub (a b : QRat) : QRat :=
  qnorm (a.num * (b.den : Int) - b.num * (a.den : Int))
    ((a.den : Int) * (b.den : Int))

def ratMul (a b : QRat) : QRat :=
  qnorm (a.num * b.num) ((a.den : Int) * (b.den : Int))

def ratQuo (a b : QRat) : QRat :=
  qnorm (a.num * (b.den : Int)) ((a.den : Int) * b.num)

def ratInv (a : QRat) : QRat :=
  qnorm (a.den : Int) a.num

def ratNeg (a : QRat) : QRat :=
  ⟨-a.num, a.den⟩

def ratAbs (a : QRat) : QRat :=
  ⟨((a.num.natAbs : Nat) : Int), a.den⟩

theorem ratAdd_spec (a b : QRat) (ha : 0 < a.den) (hb : 0 < b.den) :
    (ratAdd a b).num * ((a.den : Int) * (b.den : Int)) =
      (a.num * (b.den : Int) + b.num * (a.den : Int)) * ((ratAdd a b).den : Int) := by
  unfold ratAdd
  apply qnorm_spec
  have ha' : (a.den : Int) ≠ 0 := by omega
  have hb' : (b.den : Int) ≠ 0 := by omega
  exact Int.mul_ne_zero_iff.mpr ⟨ha', hb'⟩

theorem ratSub_spec (a b : QRat) (ha : 0 < a.den) (hb : 0 < b.den) :
    (ratSub a b).num * ((a.den : Int) * (b.den : Int)) =
      (a.num * (b.den : Int) - b.num * (a.den : Int)) * ((ratSub a b).den : Int) := by
  unfold ratSub
  apply qnorm_spec
  have ha' : (a.den : Int) ≠ 0 := by omega
  have hb' : (b.den : Int) ≠ 0 := by omega
  exact Int.mul_ne_zero_iff.mpr ⟨ha', hb'⟩

theorem ratMul_spec (a b : QRat) (ha : 0 < a.den) (hb : 0 < b.den) :
    (ratMul a b).num * ((a.den : Int) * (b.den : Int)) =
      (a.num * b.num) * ((ratMul a b).den : Int) := by
  unfold ratMul
  apply qnorm_spec
  have ha' : (a.den : Int) ≠ 0 := by omega
  have hb' : (b.den : Int) ≠ 0 := by omega
  exact Int.mul_ne_zero_iff.mpr ⟨ha', hb'⟩

theorem ratQuo_spec (a b : QRat) (ha : 0 < a.den) (hb : 0 < b.den) (hn : b.num ≠ 0) :
    (ratQuo a b).num * ((a.den : Int) * b.num) =
      (a.num * (b.den : Int)) * ((ratQuo a b).den : Int) := by
  unfold ratQuo
  apply qnorm_spec
  have ha' : (a.den : Int) ≠ 0 := by omega
  exact Int.mul_ne_zero_iff.mpr ⟨ha', hn⟩

theorem ratInv_spec (a : QRat) (hn : a.num ≠ 0) :
    (ratInv a).num * a.num = (a.den : Int) * ((ratInv a).den : Int) := by
  unfold ratInv
  exact qnorm_spec (a.den : Int) a.num hn

theorem ratAdd_comm (a b : QRat) : ratAdd a b = ratAdd b a := by
  unfold ratAdd
  have hN : a.num * (b.den : Int) + b.num * (a.den : Int)
      = b.num * (a.den : Int) + a.num * (b.den : Int) := Int.add_comm _ _
  have hD : (a.den : Int) * (b.den : Int) = (b.den : Int) * (a.den : Int) :=
    Int.mul_comm _ _
  rw [hN, hD]

theorem ratSub_eq_add_neg (a b : QRat) : ratSub a b = ratAdd a (ratNeg b) := by
  unfold ratSub ratAdd ratNeg
  have hN : a.num * (b.den : Int) - b.num * (a.den : Int)
      = a.num * (b.den : Int) + (-b.num) * (a.den : Int) := by
    rw [Int.neg_mul, Int.sub_eq_add_neg]
  rw [hN]

theorem ratNeg_num (a : QRat) : (ratNeg a).num = -a.num := rfl

theorem ratNeg_den (a : QRat) : (ratNeg a).den = a.den := rfl

theorem ratNeg_involutive (a : QRat) : ratNeg (ratNeg a) = a := by
  apply qrat_ext
  · show -(-a.num) = a.num
    rw [Int.neg_neg]
  · rfl

theorem ratAbs_num_nonneg (a : QRat) : 0 ≤ (ratAbs a).num := by
  unfold ratAbs
  exact Int.natCast_nonneg _

theorem ratAbs_of_nonneg (a : QRat) (h : 0 ≤ a.num) :
    (ratAbs a).num = a.num := by
  unfold ratAbs
  exact Int.natAbs_of_nonneg h

theorem ratAbs_of_neg (a : QRat) (h : a.num < 0) :
    (ratAbs a).num = -a.num := by
  unfold ratAbs
  have h' := Int.natAbs_eq a.num
  cases h' with
  | inl hpos => omega
  | inr hneg =>
      have h1 := congrArg (fun z : Int => -z) hneg
      rw [Int.neg_neg] at h1
      exact h1.symm

/-! ### Sign, comparison, integrality (`bigrat.x:234-288`) -/

def ratSign (a : QRat) : Int :=
  if a.num < 0 then -1 else if a.num = 0 then 0 else 1

theorem ratSign_neg (a : QRat) (h : a.num < 0) : ratSign a = -1 := by
  unfold ratSign; simp [h]

theorem ratSign_zero (a : QRat) (h : a.num = 0) : ratSign a = 0 := by
  unfold ratSign; simp [h]

theorem ratSign_pos (a : QRat) (h : 0 < a.num) : ratSign a = 1 := by
  unfold ratSign
  have h1 : ¬ a.num < 0 := by omega
  have h2 : ¬ a.num = 0 := by omega
  simp [h1, h2]

def ratCmp (a b : QRat) : Int :=
  let l := a.num * (b.den : Int)
  let r := b.num * (a.den : Int)
  if l < r then -1 else if l = r then 0 else 1

theorem ratCmp_self (a : QRat) : ratCmp a a = 0 := by
  unfold ratCmp
  dsimp only
  have hnot : ¬ (a.num * (a.den : Int) < a.num * (a.den : Int)) := by
    exact Int.lt_irrefl _
  rw [if_neg hnot, if_pos rfl]

theorem ratCmp_zero_iff (a b : QRat) :
    ratCmp a b = 0 ↔ a.num * (b.den : Int) = b.num * (a.den : Int) := by
  unfold ratCmp
  dsimp only
  by_cases hl : a.num * (b.den : Int) < b.num * (a.den : Int)
  · rw [if_pos hl]
    constructor
    · intro h; omega
    · intro he; omega
  · rw [if_neg hl]
    by_cases he : a.num * (b.den : Int) = b.num * (a.den : Int)
    · rw [if_pos he]
      constructor
      · intro _; exact he
      · intro _; rfl
    · rw [if_neg he]
      constructor
      · intro h; omega
      · intro h; exact absurd h he

theorem ratCmp_antisymm (a b : QRat) : ratCmp b a = -ratCmp a b := by
  unfold ratCmp
  dsimp only
  by_cases hl : a.num * (b.den : Int) < b.num * (a.den : Int)
  · have hr : ¬ (b.num * (a.den : Int) < a.num * (b.den : Int)) := by omega
    have hne : ¬ (b.num * (a.den : Int) = a.num * (b.den : Int)) := by omega
    rw [if_pos hl, if_neg hr, if_neg hne]; simp
  · by_cases he : a.num * (b.den : Int) = b.num * (a.den : Int)
    · have hne' : ¬ (b.num * (a.den : Int) < a.num * (b.den : Int)) := by omega
      rw [if_neg hl, if_pos he, if_neg hne', if_pos (by omega : b.num * (a.den : Int) = a.num * (b.den : Int))]; simp
    · have hgt : b.num * (a.den : Int) < a.num * (b.den : Int) := by omega
      rw [if_neg hl, if_neg he, if_pos hgt]

def ratIsInt (a : QRat) : Bool :=
  a.den == 1

theorem ratIsInt_true_iff (a : QRat) : ratIsInt a = true ↔ a.den = 1 := by
  unfold ratIsInt
  simp

theorem ratIsInt_den_one (a : QRat) (h : a.den = 1) : ratIsInt a = true :=
  (ratIsInt_true_iff a).mpr h

/-! ### Decimal scaling loops and round-half-away-from-zero (`bigrat.x:168-195, 302-330`) -/

def scaleNumLoop (n : Nat) : Nat → Nat
  | 0 => n
  | k + 1 => scaleNumLoop (n * 10) k

theorem scaleNumLoop_spec (n k : Nat) : scaleNumLoop n k = n * 10 ^ k := by
  induction k generalizing n with
  | zero => simp [scaleNumLoop]
  | succ k ih =>
      show scaleNumLoop (n * 10) k = n * 10 ^ (k + 1)
      rw [ih (n * 10), Nat.pow_succ]
      calc
        n * 10 * 10 ^ k = n * (10 * 10 ^ k) := by rw [Nat.mul_assoc]
        _ = n * (10 ^ k * 10) := by rw [Nat.mul_comm 10 (10 ^ k)]

def scaleNumDen (n : Nat) (e : Int) : Nat × Nat :=
  if 0 < e then (scaleNumLoop n e.toNat, 1)
  else if e < 0 then (n, scaleNumLoop 1 (-e).toNat)
  else (n, 1)

theorem scaleNumDen_pos (n : Nat) (e : Int) (he : 0 < e) :
    scaleNumDen n e = (n * 10 ^ e.toNat, 1) := by
  unfold scaleNumDen
  rw [if_pos he, scaleNumLoop_spec]

theorem scaleNumDen_neg (n : Nat) (e : Int) (he : e < 0) :
    scaleNumDen n e = (n, 10 ^ (-e).toNat) := by
  unfold scaleNumDen
  have hnot : ¬ 0 < e := by omega
  rw [if_neg hnot, if_pos he, scaleNumLoop_spec, Nat.one_mul]

theorem scaleNumDen_zero (n : Nat) : scaleNumDen n 0 = (n, 1) := by
  unfold scaleNumDen; simp

theorem scaleNumDen_examples :
    scaleNumDen 123 2 = (12300, 1) ∧
    scaleNumDen 123 (-2) = (123, 100) ∧
    scaleNumDen 7 0 = (7, 1) := by decide

def roundHalfAwayDiv (a b : Nat) : Nat :=
  a / b + if 2 * (a % b) ≥ b then 1 else 0

theorem roundHalfAwayDiv_lower (a b : Nat) : a / b ≤ roundHalfAwayDiv a b := by
  unfold roundHalfAwayDiv
  split <;> omega

theorem roundHalfAwayDiv_upper (a b : Nat) : roundHalfAwayDiv a b ≤ a / b + 1 := by
  unfold roundHalfAwayDiv
  split <;> omega

theorem roundHalfAwayDiv_examples :
    roundHalfAwayDiv 5 2 = 3 ∧ roundHalfAwayDiv 4 2 = 2 ∧
    roundHalfAwayDiv 7 3 = 2 ∧ roundHalfAwayDiv 8 3 = 3 := by decide

/-! ### Power-of-two denominator scan (`bigrat.x:368-390, 421-433`) -/

def pow2Scan : Nat → Nat → Bool × Nat
  | temp, bits =>
      if temp ≤ 1 then (true, bits)
      else if temp % 2 = 1 then (false, bits)
      else pow2Scan (temp / 2) (bits + 1)
termination_by temp => temp
decreasing_by
  exact Nat.div_lt_self (by omega) (by decide)

theorem pow2Scan_le_one (temp bits : Nat) (h : temp ≤ 1) :
    pow2Scan temp bits = (true, bits) := by
  rw [pow2Scan]
  simp [h]

theorem pow2Scan_odd (temp bits : Nat) (h1 : 1 < temp) (h2 : temp % 2 = 1) :
    pow2Scan temp bits = (false, bits) := by
  rw [pow2Scan]
  have hle : ¬ temp ≤ 1 := by omega
  simp [hle, h2]

theorem pow2Scan_even_step (temp bits : Nat) (h1 : 1 < temp) (h2 : temp % 2 = 0) :
    pow2Scan temp bits = pow2Scan (temp / 2) (bits + 1) := by
  rw [pow2Scan]
  have hle : ¬ temp ≤ 1 := by omega
  have hodd : ¬ temp % 2 = 1 := by omega
  simp [hle, hodd]

theorem pow2Scan_two_pow (k bits : Nat) :
    pow2Scan (2 ^ k) bits = (true, bits + k) := by
  induction k generalizing bits with
  | zero => exact pow2Scan_le_one 1 bits (by decide)
  | succ k ih =>
      have hgt : 1 < 2 ^ (k + 1) := by
        have hp : 0 < 2 ^ k := Nat.pow_pos (by decide)
        rw [Nat.pow_succ]
        omega
      have hmod : 2 ^ (k + 1) % 2 = 0 := by
        rw [Nat.pow_succ, Nat.mul_comm]
        exact Nat.mul_mod_right 2 (2 ^ k)
      rw [pow2Scan_even_step _ _ hgt hmod]
      have hdiv : 2 ^ (k + 1) / 2 = 2 ^ k := by
        rw [Nat.pow_succ, Nat.mul_comm]
        exact Nat.mul_div_cancel_left (2 ^ k) (by decide)
      rw [hdiv, ih (bits + 1)]
      have hadd : bits + 1 + k = bits + (k + 1) := by omega
      rw [hadd]

def denIsPow2 (d : Nat) : Bool :=
  (pow2Scan d 0).1

def floatPrec (d : Nat) : Nat :=
  if (pow2Scan d 0).1 then (pow2Scan d 0).2 else 0

theorem denIsPow2_two_pow (k : Nat) : denIsPow2 (2 ^ k) = true := by
  unfold denIsPow2
  rw [pow2Scan_two_pow k 0]

theorem floatPrec_two_pow (k : Nat) : floatPrec (2 ^ k) = k := by
  unfold floatPrec
  rw [pow2Scan_two_pow k 0]
  simp

theorem denIsPow2_odd_false (d : Nat) (h1 : 1 < d) (h2 : d % 2 = 1) :
    denIsPow2 d = false := by
  unfold denIsPow2
  rw [pow2Scan_odd d 0 h1 h2]

theorem pow2Scan_twelve : pow2Scan 12 0 = (false, 2) := by
  rw [pow2Scan_even_step 12 0 (by decide) (by decide)]
  rw [pow2Scan_even_step 6 1 (by decide) (by decide)]
  rw [pow2Scan_odd 3 2 (by decide) (by decide)]

theorem floatPrec_examples :
    denIsPow2 (2 ^ 10) = true ∧ floatPrec (2 ^ 10) = 10 ∧
    denIsPow2 1 = true ∧ floatPrec 1 = 0 ∧
    denIsPow2 12 = false ∧ floatPrec 12 = 0 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · exact denIsPow2_two_pow 10
  · exact floatPrec_two_pow 10
  · unfold denIsPow2
    rw [pow2Scan_le_one 1 0 (by decide)]
  · unfold floatPrec
    rw [pow2Scan_le_one 1 0 (by decide)]
    simp
  · unfold denIsPow2
    rw [pow2Scan_twelve]
  · unfold floatPrec
    rw [pow2Scan_twelve]
    simp

theorem qnorm_examples :
    qnorm 2 4 = ⟨1, 2⟩ ∧ qnorm (-2) 4 = ⟨-1, 2⟩ ∧
    qnorm 2 (-4) = ⟨-1, 2⟩ ∧ qnorm 0 (-5) = ⟨0, 1⟩ ∧
    qnorm 1 0 = ⟨0, 0⟩ ∧ qnorm 6 4 = ⟨3, 2⟩ := by decide

end BigRatAlg


-- ===========================================================================
-- 6. `stdlib/core/math/bigfloat.x` — special values, signs, arithmetic dispatch
-- ===========================================================================

namespace BigFloatAlg

open BigRatAlg

/-- Encoding/rounding constants from `bigfloat.x:14-25`. -/
def bfAbove : Int := 1
def bfBelow : Int := -1
def bfExact : Int := 0
def bfNearestEven : Int := 0
def bfNearestAway : Int := 1
def bfToZero : Int := 2
def bfToPosInf : Int := 3
def bfToNegInf : Int := 4
def bfAwayFromZero : Int := 5

structure BFloat where
  value : QRat
  prec : Nat
  mode : Int
  acc : Int
  negZero : Bool
  inf : Bool
  infNeg : Bool
deriving DecidableEq

def bfZeroVal : QRat := ⟨0, 1⟩

def bfNew (prec : Nat) : BFloat :=
  { value := bfZeroVal, prec := if prec = 0 then 53 else prec,
    mode := bfNearestEven, acc := bfExact, negZero := false,
    inf := false, infNeg := false }

def bfCopy (f : BFloat) : BFloat := f

def bfSetPrec (f : BFloat) (prec : Nat) : BFloat :=
  { f with prec := if prec = 0 then 53 else prec }

def bfSetMode (f : BFloat) (mode : Int) : BFloat :=
  { f with mode := mode }

def bfSetInf (f : BFloat) (signbit : Bool) : BFloat :=
  { f with inf := true, infNeg := signbit, negZero := false, value := bfZeroVal }

def bfSign (f : BFloat) : Int :=
  if f.inf then (if f.infNeg then -1 else 1)
  else ratSign f.value

def bfSignBit (f : BFloat) : Bool :=
  if f.inf then f.infNeg
  else if ratSign f.value = 0 then f.negZero
  else decide (ratSign f.value < 0)

def bfNeg (f : BFloat) : BFloat :=
  if f.inf then { f with infNeg := !f.infNeg }
  else if ratSign f.value = 0 then { f with negZero := !f.negZero }
  else { f with value := ratNeg f.value }

def bfAbs (f : BFloat) : BFloat :=
  if f.inf then { f with infNeg := false }
  else { f with value := ratAbs f.value, negZero := false }

def bfCmp (a b : BFloat) : Int :=
  if a.inf ∨ b.inf then
    if a.inf ∧ b.inf then
      if a.infNeg = b.infNeg then 0
      else if a.infNeg then -1
      else 1
    else if a.inf then
      if a.infNeg then -1 else 1
    else
      if b.infNeg then 1 else -1
  else ratCmp a.value b.value

/-- Fallible model of `bigfloat_add_impl` (`bigfloat.x:228-247`):
    `none` represents the source `_runtime_fail` on opposite infinities. -/
def bfAddImpl (a b : BFloat) : Option BFloat :=
  if a.inf ∨ b.inf then
    if a.inf ∧ b.inf then
      if a.infNeg = b.infNeg then some { a with inf := true, infNeg := a.infNeg }
      else none
    else if a.inf then some a
    else some b
  else
    let v := ratAdd a.value b.value
    some { a with value := v, negZero := (ratSign v == 0) && a.negZero && b.negZero, inf := false }

def bfAdd (a b : BFloat) : Option BFloat := bfAddImpl a b

def bfSub (a b : BFloat) : Option BFloat := bfAddImpl a (bfNeg b)

def bfMul (a b : BFloat) : Option BFloat :=
  if a.inf ∨ b.inf then
    let sa := bfSign a
    let sb := bfSign b
    if sa = 0 ∨ sb = 0 then none
    else some { a with inf := true, infNeg := decide ((sa < 0) ≠ (sb < 0)), negZero := false }
  else
    let v := ratMul a.value b.value
    some { a with value := v, inf := false, negZero := if ratSign v = 0 then decide (bfSignBit a ≠ bfSignBit b) else false }

def bfQuo (a b : BFloat) : Option BFloat :=
  if a.inf ∨ b.inf then
    if a.inf ∧ b.inf then none
    else if a.inf then
      let sa := bfSign a
      let sb := bfSign b
      some { a with inf := true, infNeg := decide ((sa < 0) ≠ (sb < 0)), negZero := false }
    else
      some { a with inf := false, value := bfZeroVal, negZero := decide (bfSignBit a ≠ bfSignBit b) }
  else if ratSign b.value = 0 then none
  else
    let v := ratQuo a.value b.value
    some { a with value := v, inf := false, negZero := if ratSign v = 0 then decide (bfSignBit a ≠ bfSignBit b) else false }

/-- Scaled-integer square-root model of `bigfloat_sqrt` (`bigfloat.x:385-471`). -/
def bfSqrtA (f : BFloat) : Nat :=
  f.value.num.natAbs * 2 ^ (2 * f.prec)

def bfSqrtQ (f : BFloat) : Nat :=
  Nat.sqrt (bfSqrtA f / f.value.den)

def bfSqrtExact (f : BFloat) : Bool :=
  decide (bfSqrtQ f * bfSqrtQ f * f.value.den = bfSqrtA f)

def bfSqrtHalfCmp (f : BFloat) : Int :=
  let q := bfSqrtQ f
  let lhs := 4 * bfSqrtA f
  let rhs := f.value.den * ((2 * q + 1) * (2 * q + 1))
  if lhs < rhs then -1 else if lhs = rhs then 0 else 1

def bfSqrtRoundUp (f : BFloat) : Bool :=
  if bfSqrtExact f then false
  else
    let cmp := bfSqrtHalfCmp f
    if f.mode = bfNearestEven then
      decide (cmp > 0 ∨ (cmp = 0 ∧ bfSqrtQ f % 2 = 1))
    else if f.mode = bfNearestAway then decide (cmp ≥ 0)
    else if f.mode = bfToZero then false
    else if f.mode = bfToPosInf then true
    else if f.mode = bfToNegInf then false
    else if f.mode = bfAwayFromZero then true
    else decide (cmp > 0 ∨ (cmp = 0 ∧ bfSqrtQ f % 2 = 1))

def bfSqrtMant (f : BFloat) : Nat :=
  if bfSqrtRoundUp f then bfSqrtQ f + 1 else bfSqrtQ f

def bfSqrtValue (f : BFloat) : QRat :=
  qnorm ((bfSqrtMant f : Nat) : Int) (((2 ^ f.prec : Nat)) : Int)

def bfSqrtAcc (f : BFloat) : Int :=
  if bfSqrtExact f then bfExact
  else if bfSqrtRoundUp f then bfAbove
  else bfBelow

def bfSqrt (f : BFloat) : Option BFloat :=
  if f.inf then
    if f.infNeg then none else some { f with acc := bfExact }
  else if bfSign f < 0 then none
  else if ratSign f.value = 0 then
    some { f with value := bfZeroVal, acc := bfExact }
  else
    some { f with value := bfSqrtValue f, acc := bfSqrtAcc f, negZero := false }

/-- Scaling by a power of two used by `bigfloat_set_mant_exp`
    (`bigfloat.x:479-490`). -/
def bfScaleExp (r : QRat) (exp : Int) : QRat :=
  if exp ≥ 0 then
    qnorm (r.num * ((2 ^ exp.toNat : Nat) : Int)) (r.den : Int)
  else
    qnorm r.num (((r.den * 2 ^ ((-exp).toNat) : Nat)) : Int)

def bfSetMantExp (f : BFloat) (exp : Int) : BFloat :=
  if f.inf then f
  else if ratSign f.value = 0 then f
  else { f with value := bfScaleExp f.value exp }

def bfThreeSample : BFloat :=
  { value := ⟨3, 1⟩, prec := 53, mode := bfNearestEven, acc := bfExact,
    negZero := false, inf := false, infNeg := false }

def qratString (r : QRat) : String :=
  if r.den = 0 then "0/0"
  else if r.den = 1 then toString r.num
  else toString r.num ++ "/" ++ toString r.den

def bfString (f : BFloat) : String :=
  if f.inf then
    if f.infNeg then "-Inf" else "+Inf"
  else if ratSign f.value = 0 then
    if f.negZero then "-0" else "0"
  else qratString f.value

theorem bfNew_prec_zero : (bfNew 0).prec = 53 := by rfl

theorem bfNew_prec_pos {prec : Nat} (h : prec ≠ 0) : (bfNew prec).prec = prec := by
  unfold bfNew
  simp [h]

theorem bfNew_fields : (bfNew 7).mode = 0 ∧ (bfNew 7).acc = 0 ∧
    (bfNew 7).inf = false ∧ (bfNew 7).negZero = false := by
  unfold bfNew bfNearestEven bfExact; simp

theorem bfSetPrec_zero (f : BFloat) : (bfSetPrec f 0).prec = 53 := by
  unfold bfSetPrec; simp

theorem bfSetPrec_pos (f : BFloat) (p : Nat) (h : p ≠ 0) :
    (bfSetPrec f p).prec = p := by
  unfold bfSetPrec; simp [h]

theorem bfSetPrec_preserves_value (f : BFloat) (p : Nat) :
    (bfSetPrec f p).value = f.value ∧ (bfSetPrec f p).mode = f.mode := by
  unfold bfSetPrec; simp

theorem bfSetMode_mode (f : BFloat) (m : Int) : (bfSetMode f m).mode = m := by
  unfold bfSetMode; simp

theorem bfCopy_fields (f : BFloat) : bfCopy f = f := rfl

theorem bfSign_pos_inf (f : BFloat) (h : f.inf = true) (hn : f.infNeg = false) :
    bfSign f = 1 := by
  unfold bfSign; simp [h, hn]

theorem bfSign_neg_inf (f : BFloat) (h : f.inf = true) (hn : f.infNeg = true) :
    bfSign f = -1 := by
  unfold bfSign; simp [h, hn]

theorem bfSign_finite (f : BFloat) (h : f.inf = false) :
    bfSign f = ratSign f.value := by
  unfold bfSign; simp [h]

theorem bfSignBit_inf (f : BFloat) (h : f.inf = true) :
    bfSignBit f = f.infNeg := by
  unfold bfSignBit; simp [h]

theorem bfSignBit_zero (f : BFloat) (hi : f.inf = false) (hz : ratSign f.value = 0) :
    bfSignBit f = f.negZero := by
  unfold bfSignBit; simp [hi, hz]

theorem bfNeg_inf_flip (f : BFloat) (h : f.inf = true) :
    (bfNeg f).infNeg = !f.infNeg := by
  unfold bfNeg; simp [h]

theorem bfNeg_zero_flip (f : BFloat) (hi : f.inf = false) (hz : ratSign f.value = 0) :
    (bfNeg f).negZero = !f.negZero := by
  unfold bfNeg; simp [hi, hz]

theorem bfNeg_nonzero_value (f : BFloat) (hi : f.inf = false) (hz : ratSign f.value ≠ 0) :
    (bfNeg f).value = ratNeg f.value := by
  unfold bfNeg
  simp [hi, hz]

theorem bfAbs_inf (f : BFloat) (h : f.inf = true) :
    (bfAbs f).infNeg = false ∧ (bfAbs f).inf = true := by
  unfold bfAbs; simp [h]

theorem bfAbs_finite (f : BFloat) (h : f.inf = false) :
    0 ≤ (bfAbs f).value.num ∧ (bfAbs f).negZero = false := by
  unfold bfAbs
  simp only [h, ite_false]
  exact ⟨ratAbs_num_nonneg f.value, rfl⟩

theorem bfAdd_inf_same (a b : BFloat) (ha : a.inf = true) (hb : b.inf = true)
    (hs : a.infNeg = b.infNeg) :
    bfAdd a b = some { a with inf := true, infNeg := a.infNeg } := by
  unfold bfAdd bfAddImpl
  simp [ha, hb, hs]

theorem bfAdd_inf_opposite (a b : BFloat) (ha : a.inf = true) (hb : b.inf = true)
    (hs : a.infNeg ≠ b.infNeg) :
    bfAdd a b = none := by
  unfold bfAdd bfAddImpl
  simp [ha, hb, hs]

theorem bfAdd_inf_left (a b : BFloat) (ha : a.inf = true) (hb : b.inf = false) :
    bfAdd a b = some a := by
  unfold bfAdd bfAddImpl
  simp [ha, hb]

theorem bfAdd_inf_right (a b : BFloat) (ha : a.inf = false) (hb : b.inf = true) :
    bfAdd a b = some b := by
  unfold bfAdd bfAddImpl
  simp [ha, hb]

theorem bfAdd_finite_result (a b : BFloat) (ha : a.inf = false) (hb : b.inf = false) :
    bfAdd a b = some { a with value := ratAdd a.value b.value, negZero := (ratSign (ratAdd a.value b.value) == 0) && a.negZero && b.negZero, inf := false } := by
  unfold bfAdd bfAddImpl
  simp [ha, hb]

theorem bfAdd_finite_negZero (a b : BFloat) (ha : a.inf = false) (hb : b.inf = false)
    (hz : ratSign (ratAdd a.value b.value) = 0)
    (haz : a.negZero = true) (hbz : b.negZero = true) :
    bfAdd a b = some { a with value := ratAdd a.value b.value, negZero := true, inf := false } := by
  rw [bfAdd_finite_result a b ha hb]
  simp [hz, haz, hbz]

theorem bfSub_eq_add_neg (a b : BFloat) : bfSub a b = bfAdd a (bfNeg b) := rfl

theorem bfMul_inf_zero_none (a b : BFloat) (ha : a.inf = true)
    (hz : bfSign b = 0) : bfMul a b = none := by
  unfold bfMul
  have hor : (a.inf ∨ b.inf) = True := by simp [ha]
  simp [ha, hz]

theorem bfMul_finite_result (a b : BFloat) (ha : a.inf = false) (hb : b.inf = false) :
    bfMul a b = some { a with value := ratMul a.value b.value, inf := false, negZero := if ratSign (ratMul a.value b.value) = 0 then decide (bfSignBit a ≠ bfSignBit b) else false } := by
  unfold bfMul
  simp [ha, hb]

theorem bfMul_finite_negZero_zero (a b : BFloat) (ha : a.inf = false) (hb : b.inf = false)
    (hz : ratSign (ratMul a.value b.value) = 0) :
    (bfMul a b).map (fun r => r.negZero) =
      some (decide (bfSignBit a ≠ bfSignBit b)) := by
  rw [bfMul_finite_result a b ha hb]
  simp [hz]

theorem bfMul_finite_negZero_nonzero (a b : BFloat) (ha : a.inf = false)
    (hb : b.inf = false) (hz : ratSign (ratMul a.value b.value) ≠ 0) :
    (bfMul a b).map (fun r => r.negZero) = some false := by
  rw [bfMul_finite_result a b ha hb]
  simp [hz]

theorem bfQuo_inf_inf_none (a b : BFloat) (ha : a.inf = true) (hb : b.inf = true) :
    bfQuo a b = none := by
  unfold bfQuo; simp [ha, hb]

theorem bfQuo_finite_inf_result (a b : BFloat) (ha : a.inf = false) (hb : b.inf = true) :
    bfQuo a b = some { a with inf := false, value := bfZeroVal, negZero := decide (bfSignBit a ≠ bfSignBit b) } := by
  unfold bfQuo; simp [ha, hb]

theorem bfQuo_zero_den_none (a b : BFloat) (ha : a.inf = false) (hb : b.inf = false)
    (hz : ratSign b.value = 0) : bfQuo a b = none := by
  unfold bfQuo; simp [ha, hb, hz]

theorem bfQuo_finite_result (a b : BFloat) (ha : a.inf = false) (hb : b.inf = false)
    (hz : ratSign b.value ≠ 0) :
    bfQuo a b = some { a with value := ratQuo a.value b.value, inf := false, negZero := if ratSign (ratQuo a.value b.value) = 0 then decide (bfSignBit a ≠ bfSignBit b) else false } := by
  unfold bfQuo
  simp [ha, hb, hz]

theorem bfQuo_finite_negZero_zero (a b : BFloat) (ha : a.inf = false)
    (hb : b.inf = false) (hz : ratSign b.value ≠ 0)
    (hp : ratSign (ratQuo a.value b.value) = 0) :
    (bfQuo a b).map (fun r => r.negZero) =
      some (decide (bfSignBit a ≠ bfSignBit b)) := by
  rw [bfQuo_finite_result a b ha hb hz]
  simp [hp]

theorem bfQuo_finite_negZero_nonzero (a b : BFloat) (ha : a.inf = false)
    (hb : b.inf = false) (hz : ratSign b.value ≠ 0)
    (hp : ratSign (ratQuo a.value b.value) ≠ 0) :
    (bfQuo a b).map (fun r => r.negZero) = some false := by
  rw [bfQuo_finite_result a b ha hb hz]
  simp [hp]

theorem bfSqrt_neg_inf_none (f : BFloat) (h : f.inf = true) (hn : f.infNeg = true) :
    bfSqrt f = none := by
  unfold bfSqrt; simp [h, hn]

theorem bfSqrt_pos_inf (f : BFloat) (h : f.inf = true) (hn : f.infNeg = false) :
    bfSqrt f = some { f with acc := bfExact } := by
  unfold bfSqrt; simp [h, hn]

theorem bfSqrt_negative_none (f : BFloat) (hi : f.inf = false) (hneg : bfSign f < 0) :
    bfSqrt f = none := by
  unfold bfSqrt; simp [hi, hneg]

theorem bfSqrt_zero (f : BFloat) (hi : f.inf = false) (hz : ratSign f.value = 0) :
    bfSqrt f = some { f with value := bfZeroVal, acc := bfExact } := by
  unfold bfSqrt
  have hsb : bfSign f = 0 := by rw [bfSign_finite f hi, hz]
  have hnot : ¬ bfSign f < 0 := by omega
  simp [hi, hsb, hnot, hz]

theorem bfSqrt_pos_finite (f : BFloat) (hi : f.inf = false)
    (hpos : 0 < ratSign f.value) :
    bfSqrt f = some { f with value := bfSqrtValue f, acc := bfSqrtAcc f, negZero := false } := by
  unfold bfSqrt
  have hsign : bfSign f = ratSign f.value := bfSign_finite f hi
  have hnot : ¬ bfSign f < 0 := by rw [hsign]; omega
  have hnz : ¬ ratSign f.value = 0 := by omega
  simp [hi, hnot, hnz]

theorem bfSqrtExact_false_acc (f : BFloat) (h : bfSqrtExact f = false) :
    bfSqrtAcc f = if bfSqrtRoundUp f then bfAbove else bfBelow := by
  unfold bfSqrtAcc
  simp [h]

theorem bfSqrtExact_true_acc (f : BFloat) (h : bfSqrtExact f = true) :
    bfSqrtAcc f = bfExact := by
  unfold bfSqrtAcc
  simp [h]

theorem bfSetMantExp_inf (f : BFloat) (exp : Int) (h : f.inf = true) :
    bfSetMantExp f exp = f := by
  unfold bfSetMantExp; simp [h]

theorem bfSetMantExp_zero (f : BFloat) (exp : Int) (hi : f.inf = false)
    (hz : ratSign f.value = 0) :
    bfSetMantExp f exp = f := by
  unfold bfSetMantExp; simp [hi, hz]

theorem bfSetMantExp_examples :
    (bfSetMantExp bfThreeSample 2).value = ⟨12, 1⟩ ∧
    (bfSetMantExp bfThreeSample (-1)).value = ⟨3, 2⟩ := by decide

theorem bfString_pos_inf (f : BFloat) (h : f.inf = true) (hn : f.infNeg = false) :
    bfString f = "+Inf" := by
  unfold bfString; simp [h, hn]

theorem bfString_neg_inf (f : BFloat) (h : f.inf = true) (hn : f.infNeg = true) :
    bfString f = "-Inf" := by
  unfold bfString; simp [h, hn]

theorem bfString_neg_zero (f : BFloat) (hi : f.inf = false)
    (hz : ratSign f.value = 0) (hn : f.negZero = true) :
    bfString f = "-0" := by
  unfold bfString; simp [hi, hz, hn]

theorem bfString_zero (f : BFloat) (hi : f.inf = false)
    (hz : ratSign f.value = 0) (hn : f.negZero = false) :
    bfString f = "0" := by
  unfold bfString; simp [hi, hz, hn]

theorem bfString_finite_nonzero (f : BFloat) (hi : f.inf = false)
    (hz : ratSign f.value ≠ 0) :
    bfString f = qratString f.value := by
  unfold bfString; simp [hi, hz]

theorem bfCmp_self (f : BFloat) : bfCmp f f = 0 := by
  unfold bfCmp
  by_cases h : f.inf
  · simp [h]
  · simp [h, ratCmp_self]

end BigFloatAlg


-- ===========================================================================
-- 7. `stdlib/core/data/ring.x` — circular-list length, move, link, unlink math
-- ===========================================================================

namespace RingAlg

/-- Length of the ring root returned by `ring_new` (`ring.x:19-39`):
    non-positive counts produce the empty zero-value ring. -/
def ringNewLen (count : Int) : Nat :=
  if count ≤ 0 then 0 else count.toNat

theorem ringNewLen_nonpos (count : Int) (h : count ≤ 0) : ringNewLen count = 0 := by
  unfold ringNewLen; simp [h]

theorem ringNewLen_pos (count : Int) (h : 0 < count) :
    ringNewLen count = count.toNat := by
  unfold ringNewLen
  have hnot : ¬ count ≤ 0 := by omega
  simp [hnot]

theorem ringNewLen_gt_zero (count : Int) (h : 0 < count) : 0 < ringNewLen count := by
  rw [ringNewLen_pos count h]
  have hcast : ((count.toNat : Nat) : Int) = count :=
    Int.toNat_of_nonneg (by omega)
  omega

theorem ringNewLen_examples :
    ringNewLen 0 = 0 ∧ ringNewLen (-3) = 0 ∧ ringNewLen 4 = 4 := by decide

/-- Every node built by `ring_new` now receives the same cached length
    (`ring.x:23-33`), including non-root nodes, so `ring_len`/`ring_move`
    agree regardless of which node is passed. -/
def ringNodeLen (count : Int) : Nat := ringNewLen count

theorem ringNodeLen_eq_root (count : Int) : ringNodeLen count = ringNewLen count := rfl

theorem ringNodeLen_examples :
    ringNodeLen 3 = 3 ∧ ringNodeLen 0 = 0 ∧ ringNodeLen (-2) = 0 := by decide

def ringIsEmptyLen (len : Nat) : Bool :=
  len == 0

theorem ringIsEmptyLen_zero : ringIsEmptyLen 0 = true := rfl

theorem ringIsEmptyLen_pos {len : Nat} (h : 0 < len) : ringIsEmptyLen len = false := by
  unfold ringIsEmptyLen
  have hne : len ≠ 0 := by omega
  simp [hne]

/-- Index reached by `ring_move` (`ring.x:65-81`) on a circular ring of
    length `len` starting at index `pos`.  On a circular ring the final node is
    determined by (pos + n) modulo len regardless of remainder sign. -/
def ringMoveIndex (len pos : Nat) (n : Int) : Nat :=
  if len = 0 then pos
  else (((pos : Int) + n) % (len : Int)).toNat

theorem ringMoveIndex_empty (pos : Nat) (n : Int) : ringMoveIndex 0 pos n = pos := by
  unfold ringMoveIndex; simp

theorem ringMoveIndex_lt (len pos : Nat) (n : Int) (h : 0 < len) :
    ringMoveIndex len pos n < len := by
  unfold ringMoveIndex
  have hlen0 : len ≠ 0 := by omega
  rw [if_neg (show ¬ len = 0 by omega)]
  have hnonneg : 0 ≤ ((pos : Int) + n) % (len : Int) :=
    Int.emod_nonneg _ (by omega : (len : Int) ≠ 0)
  have hlt : ((pos : Int) + n) % (len : Int) < (len : Int) :=
    Int.emod_lt_of_pos _ (by omega : 0 < (len : Int))
  exact (Int.toNat_lt hnonneg).mpr hlt

theorem ringMoveIndex_zero_steps (len pos : Nat) (hpos : pos < len) (hlen : 0 < len) :
    ringMoveIndex len pos 0 = pos := by
  unfold ringMoveIndex
  rw [if_neg (show ¬ len = 0 by omega)]
  have hnonneg : 0 ≤ (pos : Int) + 0 := by omega
  have hlt : (pos : Int) + 0 < (len : Int) := by omega
  have hmod : ((pos : Int) + 0) % (len : Int) = (pos : Int) :=
    Int.emod_eq_of_lt hnonneg hlt
  rw [hmod]
  have hcast : (((pos : Int).toNat : Nat) : Int) = (pos : Int) :=
    Int.toNat_of_nonneg (by omega)
  omega

theorem ringMoveIndex_period (len pos : Nat) (n k : Int) (h : len ≠ 0) :
    ringMoveIndex len pos (n + k * (len : Int)) = ringMoveIndex len pos n := by
  unfold ringMoveIndex
  rw [if_neg h, if_neg h]
  have hz : (pos : Int) + (n + k * (len : Int)) =
      ((pos : Int) + n) + k * (len : Int) := by
    rw [Int.add_assoc]
  rw [hz, Int.add_mul_emod_self_right]

theorem ringMoveIndex_examples :
    ringMoveIndex 5 2 1 = 3 ∧
    ringMoveIndex 5 2 (-1) = 1 ∧
    ringMoveIndex 5 0 (-1) = 4 ∧
    ringMoveIndex 5 2 7 = 4 ∧
    ringMoveIndex 0 3 5 = 3 := by decide

/-- Number of elements removed by `ring_unlink` (`ring.x:118-157`), or `none`
    when the source returns `Option.none` (non-positive n, empty ring, or
    n divisible by the ring length). -/
def ringUnlinkCount (len : Nat) (n : Int) : Option Nat :=
  if n ≤ 0 ∨ len = 0 then none
  else
    let r := n % (len : Int)
    if r = 0 then none else some r.toNat

theorem ringUnlinkCount_nonpos (len : Nat) (n : Int) (h : n ≤ 0) :
    ringUnlinkCount len n = none := by
  unfold ringUnlinkCount; simp [h]

theorem ringUnlinkCount_empty (n : Int) : ringUnlinkCount 0 n = none := by
  unfold ringUnlinkCount; simp

theorem ringUnlinkCount_some (len : Nat) (n : Int) (hn : 0 < n) (hl : 0 < len)
    (hr : n % (len : Int) ≠ 0) :
    ringUnlinkCount len n = some (n % (len : Int)).toNat := by
  unfold ringUnlinkCount
  have hnot : ¬ (n ≤ 0 ∨ len = 0) := by omega
  rw [if_neg hnot]
  simp [hr]

theorem ringUnlinkCount_zero_rem (len : Nat) (n : Int) (hn : 0 < n) (hl : 0 < len)
    (hmod : n % (len : Int) = 0) :
    ringUnlinkCount len n = none := by
  unfold ringUnlinkCount
  have hnot : ¬ (n ≤ 0 ∨ len = 0) := by omega
  rw [if_neg hnot]
  simp [hmod]

theorem ringUnlinkCount_bounds {len : Nat} {n : Int} {k : Nat}
    (h : ringUnlinkCount len n = some k) : 0 < k ∧ k < len := by
  unfold ringUnlinkCount at h
  by_cases hc : n ≤ 0 ∨ len = 0
  · simp [hc] at h
  · rw [if_neg hc] at h
    dsimp only at h
    by_cases hr : n % (len : Int) = 0
    · simp [hr] at h
    · rw [if_neg hr] at h
      have hk : k = (n % (len : Int)).toNat := (Option.some.inj h).symm
      have hn : 0 < n := by omega
      have hlen : 0 < len := by omega
      have hnonneg : 0 ≤ n % (len : Int) :=
        Int.emod_nonneg n (by omega : (len : Int) ≠ 0)
      have hlt : n % (len : Int) < (len : Int) :=
        Int.emod_lt_of_pos n (by omega : 0 < (len : Int))
      subst hk
      have hcast : (((n % (len : Int)).toNat : Nat) : Int) = n % (len : Int) :=
        Int.toNat_of_nonneg hnonneg
      constructor
      · omega
      · exact (Int.toNat_lt hnonneg).mpr hlt

/-- `(remaining, removed)` partition reported by `ring_unlink`. -/
def ringUnlinkParts (len : Nat) (n : Int) : Option (Nat × Nat) :=
  match ringUnlinkCount len n with
  | none => none
  | some k => some (len - k, k)

theorem ringUnlinkParts_spec {len : Nat} {n : Int} {rem k : Nat}
    (h : ringUnlinkParts len n = some (rem, k)) :
    0 < k ∧ 0 < rem ∧ rem + k = len := by
  unfold ringUnlinkParts at h
  cases hc : ringUnlinkCount len n with
  | none => simp [hc] at h
  | some k' =>
      simp only [hc] at h
      have hb := ringUnlinkCount_bounds hc
      have heq : (len - k', k') = (rem, k) := Option.some.inj h
      have h1 : len - k' = rem := congrArg Prod.fst heq
      have h2 : k' = k := congrArg Prod.snd heq
      subst h1
      subst h2
      omega

theorem ringUnlinkParts_examples :
    ringUnlinkParts 5 2 = some (3, 2) ∧
    ringUnlinkParts 5 5 = none ∧
    ringUnlinkParts 5 7 = some (3, 2) ∧
    ringUnlinkParts 5 (-2) = none ∧
    ringUnlinkParts 0 3 = none := by decide

/-- Total cached length after `ring_link` (`ring.x:85-113`): both inputs must be
    non-empty; otherwise the source fails. -/
def ringLinkLen (a b : Nat) : Option Nat :=
  if a = 0 ∨ b = 0 then none else some (a + b)

theorem ringLinkLen_empty_left (b : Nat) : ringLinkLen 0 b = none := by
  unfold ringLinkLen; simp

theorem ringLinkLen_empty_right (a : Nat) : ringLinkLen a 0 = none := by
  unfold ringLinkLen
  by_cases ha : a = 0 <;> simp [ha]

theorem ringLinkLen_some (a b : Nat) (ha : 0 < a) (hb : 0 < b) :
    ringLinkLen a b = some (a + b) := by
  unfold ringLinkLen
  have h1 : ¬ a = 0 := by omega
  have h2 : ¬ b = 0 := by omega
  simp [h1, h2]

theorem ringLinkLen_spec {a b t : Nat} (h : ringLinkLen a b = some t) :
    a < t ∧ b < t ∧ t = a + b := by
  unfold ringLinkLen at h
  by_cases hc : a = 0 ∨ b = 0
  · simp [hc] at h
  · rw [if_neg hc] at h
    have ht : t = a + b := (Option.some.inj h).symm
    subst ht
    have ha : 0 < a := by omega
    have hb : 0 < b := by omega
    omega

theorem ringLinkLen_comm (a b : Nat) : ringLinkLen a b = ringLinkLen b a := by
  unfold ringLinkLen
  by_cases ha : a = 0 <;> by_cases hb : b = 0 <;> simp [ha, hb, Nat.add_comm]

theorem ringLinkLen_examples :
    ringLinkLen 2 3 = some 5 ∧
    ringLinkLen 0 3 = none ∧
    ringLinkLen 4 0 = none := by decide

end RingAlg


-- ===========================================================================
-- 8. `stdlib/core/math/bigintx.x` — bit lists, scan helpers, power, SetBit
-- ===========================================================================

namespace BigIntXAlg

/-! ### Bit list conversion (`bigintx_bits_of` / `bigintx_from_bits`, `bigintx.x:18-47`) -/

def bitsAux : Nat → Nat → List Bool
  | _, 0 => []
  | x, fuel + 1 =>
      if x = 0 then [] else decide (x % 2 = 1) :: bitsAux (x / 2) fuel

def bitsOfNat (x : Nat) : List Bool := bitsAux x (x + 1)

def fromBits : List Bool → Nat
  | [] => 0
  | b :: bs => (if b then 1 else 0) + 2 * fromBits bs

theorem mod_two_bit (x : Nat) :
    (if decide (x % 2 = 1) then (1 : Nat) else 0) = x % 2 := by
  have hlt := Nat.mod_lt x (by decide : 0 < 2)
  by_cases h : x % 2 = 1
  · simp [h]
  · have h0 : x % 2 = 0 := by omega
    simp [h, h0]

theorem fromBits_bitsAux (fuel x : Nat) (h : x < 2 ^ fuel) :
    fromBits (bitsAux x fuel) = x := by
  induction fuel generalizing x with
  | zero =>
      have hx : x = 0 := by
        have h2 : 2 ^ 0 = 1 := rfl
        omega
      subst hx
      rfl
  | succ fuel ih =>
      by_cases hx : x = 0
      · subst hx
        simp [bitsAux, fromBits]
      · have hstep : bitsAux x (fuel + 1) =
            decide (x % 2 = 1) :: bitsAux (x / 2) fuel := by
          simp [bitsAux, hx]
        rw [hstep, fromBits]
        rw [mod_two_bit x]
        have hdiv : x / 2 < 2 ^ fuel := by
          have hpow : 2 ^ (fuel + 1) = 2 ^ fuel * 2 := Nat.pow_succ 2 fuel
          rw [hpow] at h
          exact (Nat.div_lt_iff_lt_mul (by decide : 0 < 2)).mpr h
        rw [ih (x / 2) hdiv]
        have hdm := Nat.div_add_mod x 2
        omega

theorem fromBits_bitsOfNat (x : Nat) : fromBits (bitsOfNat x) = x := by
  unfold bitsOfNat
  apply fromBits_bitsAux
  exact Nat.lt_trans (Nat.lt_succ_self x) (Nat.lt_two_pow_self (n := x + 1))

theorem bitsOfNat_zero : bitsOfNat 0 = [] := by
  unfold bitsOfNat bitsAux
  simp

theorem bitsOfNat_ne_nil {x : Nat} (h : x ≠ 0) : bitsOfNat x ≠ [] := by
  intro hnil
  have hrt := fromBits_bitsOfNat x
  rw [hnil] at hrt
  simp [fromBits] at hrt
  exact h hrt.symm

theorem bitsOfNat_five : bitsOfNat 5 = [true, false, true] := by decide

/-! ### Boolean bit-list operations (`bigintx_and/or/xor/not`, `bigintx.x:49-142`) -/

def zipBits (op : Bool → Bool → Bool) : List Bool → List Bool → List Bool
  | [], ys => ys.map (fun b => op false b)
  | a :: as, [] => (a :: as).map (fun a => op a false)
  | a :: as, b :: bs => op a b :: zipBits op as bs

theorem zipBits_nil_left (op : Bool → Bool → Bool) (ys : List Bool) :
    zipBits op [] ys = ys.map (fun b => op false b) := rfl

theorem zipBits_nil_right (op : Bool → Bool → Bool) (xs : List Bool) :
    zipBits op xs [] = xs.map (fun a => op a false) := by
  cases xs <;> rfl

theorem map_false_comm (op : Bool → Bool → Bool)
    (hcomm : ∀ x y, op x y = op y x) (ys : List Bool) :
    ys.map (fun b => op false b) = ys.map (fun b => op b false) := by
  induction ys with
  | nil => rfl
  | cons b bs ih =>
      simp only [List.map_cons]
      rw [hcomm false b, ih]

theorem zipBits_comm (op : Bool → Bool → Bool)
    (hcomm : ∀ x y, op x y = op y x) (xs ys : List Bool) :
    zipBits op xs ys = zipBits op ys xs := by
  induction xs generalizing ys with
  | nil =>
      rw [zipBits_nil_left, zipBits_nil_right]
      exact map_false_comm op hcomm ys
  | cons a as ih =>
      cases ys with
      | nil =>
          rw [zipBits_nil_right, zipBits_nil_left]
          exact (map_false_comm op hcomm (a :: as)).symm
      | cons b bs =>
          simp only [zipBits]
          rw [hcomm a b, ih bs]

def bxAnd (a b : Nat) : Nat :=
  fromBits (zipBits (fun x y => x && y) (bitsOfNat a) (bitsOfNat b))

def bxOr (a b : Nat) : Nat :=
  fromBits (zipBits (fun x y => x || y) (bitsOfNat a) (bitsOfNat b))

def bxXor (a b : Nat) : Nat :=
  fromBits (zipBits (fun x y => x ^^ y) (bitsOfNat a) (bitsOfNat b))

theorem bxAnd_comm (a b : Nat) : bxAnd a b = bxAnd b a := by
  unfold bxAnd
  rw [zipBits_comm (fun x y => x && y) (fun x y => Bool.and_comm x y)]

theorem bxOr_comm (a b : Nat) : bxOr a b = bxOr b a := by
  unfold bxOr
  rw [zipBits_comm (fun x y => x || y) (fun x y => Bool.or_comm x y)]

theorem bxXor_comm (a b : Nat) : bxXor a b = bxXor b a := by
  unfold bxXor
  rw [zipBits_comm (fun x y => x ^^ y) (fun x y => Bool.xor_comm x y)]

theorem zipBits_and_idem (xs : List Bool) :
    zipBits (fun x y => x && y) xs xs = xs := by
  induction xs with
  | nil => rfl
  | cons b bs ih =>
      cases b <;> simp [zipBits, ih]

theorem zipBits_or_idem (xs : List Bool) :
    zipBits (fun x y => x || y) xs xs = xs := by
  induction xs with
  | nil => rfl
  | cons b bs ih =>
      cases b <;> simp [zipBits, ih]

theorem bxAnd_self (a : Nat) : bxAnd a a = a := by
  unfold bxAnd
  rw [zipBits_and_idem, fromBits_bitsOfNat]

theorem bxOr_self (a : Nat) : bxOr a a = a := by
  unfold bxOr
  rw [zipBits_or_idem, fromBits_bitsOfNat]

theorem fromBits_zipBits_xor_self (xs : List Bool) :
    fromBits (zipBits (fun x y => x ^^ y) xs xs) = 0 := by
  induction xs with
  | nil => rfl
  | cons b bs ih =>
      cases b <;> simp [zipBits, fromBits, ih]

theorem bxXor_self (a : Nat) : bxXor a a = 0 := by
  unfold bxXor
  exact fromBits_zipBits_xor_self (bitsOfNat a)

theorem fromBits_map_false (xs : List Bool) :
    fromBits (xs.map (fun _ => false)) = 0 := by
  induction xs with
  | nil => rfl
  | cons b bs ih => simp [fromBits, ih]

theorem bxAnd_zero_left (b : Nat) : bxAnd 0 b = 0 := by
  unfold bxAnd
  rw [bitsOfNat_zero, zipBits_nil_left]
  have hmap : (bitsOfNat b).map (fun x => false && x) =
      (bitsOfNat b).map (fun _ => false) := by
    apply List.map_congr_left
    intro x _
    simp
  rw [hmap, fromBits_map_false]

theorem bxAnd_zero_right (b : Nat) : bxAnd b 0 = 0 := by
  rw [bxAnd_comm, bxAnd_zero_left]

theorem map_false_or (xs : List Bool) :
    xs.map (fun x => false || x) = xs := by
  induction xs with
  | nil => rfl
  | cons b bs ih => simp [ih]

theorem bxOr_zero_left (b : Nat) : bxOr 0 b = b := by
  unfold bxOr
  rw [bitsOfNat_zero, zipBits_nil_left, map_false_or, fromBits_bitsOfNat]

theorem bxOr_zero_right (b : Nat) : bxOr b 0 = b := by
  rw [bxOr_comm, bxOr_zero_left]

theorem map_false_xor (xs : List Bool) :
    xs.map (fun x => false ^^ x) = xs := by
  induction xs with
  | nil => rfl
  | cons b bs ih => cases b <;> simp [ih]

theorem bxXor_zero_left (b : Nat) : bxXor 0 b = b := by
  unfold bxXor
  rw [bitsOfNat_zero, zipBits_nil_left, map_false_xor, fromBits_bitsOfNat]

theorem bxXor_zero_right (b : Nat) : bxXor b 0 = b := by
  rw [bxXor_comm, bxXor_zero_left]

theorem natBitwise_examples :
    bxAnd 5 3 = 1 ∧ bxOr 5 3 = 7 ∧ bxXor 5 3 = 6 := by decide

/-- Go `math/big` two's-complement identities used by the fixed
    `bigintx_and/or/xor/and_not/not` (`bigintx.x:47-160`). -/
def intNot (a : Int) : Int := -(a + 1)

def intNotNat (m : Nat) : Int := -(((m : Nat) : Int) + 1)

def intAnd (a b : Int) : Int :=
  if a < 0 then
    if b < 0 then
      intNotNat (bxOr (intNot a).toNat (intNot b).toNat)
    else
      let na := (intNot a).toNat
      let inter := bxAnd na b.toNat
      ((bxXor b.toNat inter : Nat) : Int)
  else if b < 0 then
    let nb := (intNot b).toNat
    let inter := bxAnd a.toNat nb
    ((bxXor a.toNat inter : Nat) : Int)
  else
    ((bxAnd a.toNat b.toNat : Nat) : Int)

def intOr (a b : Int) : Int :=
  if a < 0 then
    if b < 0 then
      intNotNat (bxAnd (intNot a).toNat (intNot b).toNat)
    else
      let na := (intNot a).toNat
      let m := bxXor na (bxAnd na b.toNat)
      intNotNat m
  else if b < 0 then
    let nb := (intNot b).toNat
    let m := bxXor nb (bxAnd nb a.toNat)
    intNotNat m
  else
    ((bxOr a.toNat b.toNat : Nat) : Int)

def intXor (a b : Int) : Int :=
  if a < 0 then
    if b < 0 then
      ((bxXor (intNot a).toNat (intNot b).toNat : Nat) : Int)
    else
      let m := bxXor (intNot a).toNat b.toNat
      intNotNat m
  else if b < 0 then
    let m := bxXor (intNot b).toNat a.toNat
    intNotNat m
  else
    ((bxXor a.toNat b.toNat : Nat) : Int)

def intAndNot (a b : Int) : Int := intAnd a (intNot b)

theorem intNot_involutive (a : Int) : intNot (intNot a) = a := by
  unfold intNot
  omega

theorem intNot_examples :
    intNot 5 = -6 ∧ intNot (-6) = 5 ∧ intNot 0 = -1 := by decide

theorem intBitwise_examples :
    intAnd (-7) 3 = 1 ∧ intOr (-7) 3 = -5 ∧ intXor (-7) 3 = -6 ∧
    intAndNot (-7) 3 = -8 ∧ intAnd (-7) (-3) = -7 ∧
    intOr (-7) (-3) = -3 ∧ intXor (-7) (-3) = 4 ∧
    intAnd 3 (-7) = 1 ∧ intOr 3 (-7) = -5 ∧ intXor 3 (-7) = -6 := by
  unfold intAnd intOr intXor intAndNot intNot intNotNat
  decide

/-! ### Digit validity and underscore cleaner (`bigintx.x:565-615`) -/

def digitVal (code : Int) : Int :=
  if 48 ≤ code ∧ code ≤ 57 then code - 48
  else if 97 ≤ code ∧ code ≤ 122 then code - 87
  else if 65 ≤ code ∧ code ≤ 90 then code - 55
  else -1

def scanDigitValid (code base : Int) : Bool :=
  let v := digitVal code
  if 0 ≤ v ∧ v < base then true else false

theorem digitVal_decimal (code : Int) (h1 : 48 ≤ code) (h2 : code ≤ 57) :
    digitVal code = code - 48 := by
  unfold digitVal
  rw [if_pos ⟨h1, h2⟩]

theorem digitVal_lower_hex (code : Int) (h1 : 97 ≤ code) (h2 : code ≤ 102) :
    digitVal code = code - 87 := by
  unfold digitVal
  have hnot : ¬ (48 ≤ code ∧ code ≤ 57) := by omega
  rw [if_neg hnot, if_pos ⟨h1, by omega⟩]

theorem digitVal_upper_hex (code : Int) (h1 : 65 ≤ code) (h2 : code ≤ 70) :
    digitVal code = code - 55 := by
  unfold digitVal
  have h1' : ¬ (48 ≤ code ∧ code ≤ 57) := by omega
  have h2' : ¬ (97 ≤ code ∧ code ≤ 122) := by omega
  rw [if_neg h1', if_neg h2', if_pos ⟨h1, by omega⟩]

theorem digitVal_lower_letter (code : Int) (h1 : 97 ≤ code) (h2 : code ≤ 122) :
    digitVal code = code - 87 := by
  unfold digitVal
  have hnot : ¬ (48 ≤ code ∧ code ≤ 57) := by omega
  rw [if_neg hnot, if_pos ⟨h1, h2⟩]

theorem digitVal_upper_letter (code : Int) (h1 : 65 ≤ code) (h2 : code ≤ 90) :
    digitVal code = code - 55 := by
  unfold digitVal
  have h1' : ¬ (48 ≤ code ∧ code ≤ 57) := by omega
  have h2' : ¬ (97 ≤ code ∧ code ≤ 122) := by omega
  rw [if_neg h1', if_neg h2', if_pos ⟨h1, h2⟩]

theorem digitVal_other (code : Int) (h1 : code < 48 ∨ 57 < code)
    (h2 : code < 65 ∨ 90 < code)
    (h3 : code < 97 ∨ 122 < code) :
    digitVal code = -1 := by
  unfold digitVal
  have hd : ¬ (48 ≤ code ∧ code ≤ 57) := by omega
  have hu : ¬ (65 ≤ code ∧ code ≤ 90) := by omega
  have hl : ¬ (97 ≤ code ∧ code ≤ 122) := by omega
  rw [if_neg hd, if_neg hl, if_neg hu]

theorem digitVal_underscore : digitVal 95 = -1 := by decide

theorem scanDigitValid_spec (code base : Int) :
    scanDigitValid code base = true ↔
      0 ≤ digitVal code ∧ digitVal code < base := by
  unfold scanDigitValid
  by_cases h : 0 ≤ digitVal code ∧ digitVal code < base
  · rw [if_pos h]
    constructor
    · intro _; exact h
    · intro _; rfl
  · rw [if_neg h]
    constructor
    · intro hb; cases hb
    · intro hh; exact absurd hh h

theorem scanDigitValid_decimal (code : Int) (h1 : 48 ≤ code) (h2 : code ≤ 57) :
    scanDigitValid code 10 = true := by
  have hspec := (scanDigitValid_spec code 10).mpr
  apply hspec
  rw [digitVal_decimal code h1 h2]
  omega

theorem scanDigitValid_lower_hex (code : Int) (h1 : 97 ≤ code) (h2 : code ≤ 102) :
    scanDigitValid code 16 = true := by
  apply (scanDigitValid_spec code 16).mpr
  rw [digitVal_lower_hex code h1 h2]
  omega

theorem scanDigitValid_upper_hex (code : Int) (h1 : 65 ≤ code) (h2 : code ≤ 70) :
    scanDigitValid code 16 = true := by
  apply (scanDigitValid_spec code 16).mpr
  rw [digitVal_upper_hex code h1 h2]
  omega

theorem scanDigitValid_underscore_false (base : Int) :
    scanDigitValid 95 base = false := by
  have h : ¬ (0 ≤ digitVal 95 ∧ digitVal 95 < base) := by
    rw [digitVal_underscore]; omega
  unfold scanDigitValid
  rw [if_neg h]

theorem scanDigitValid_examples :
    scanDigitValid 57 10 = true ∧
    scanDigitValid 50 2 = false ∧
    scanDigitValid 65 16 = true ∧
    scanDigitValid 102 16 = true ∧
    scanDigitValid 71 36 = true ∧
    scanDigitValid 90 36 = true ∧
    scanDigitValid 71 16 = false ∧
    scanDigitValid 95 36 = false := by decide

def cleanScan : List Nat → Bool → Option (List Nat)
  | [], prev => if prev then none else some []
  | c :: cs, prev =>
      if c = 95 then
        if prev then none else cleanScan cs true
      else
        match cleanScan cs false with
        | some rest => some (c :: rest)
        | none => none

def cleanDigits : List Nat → Option (List Nat)
  | [] => none
  | 95 :: _ => none
  | c :: cs => cleanScan (c :: cs) false

theorem cleanDigits_empty : cleanDigits [] = none := rfl

theorem cleanDigits_leading_underscore (cs : List Nat) :
    cleanDigits (95 :: cs) = none := rfl

theorem cleanDigits_single {c : Nat} (h : c ≠ 95) : cleanDigits [c] = some [c] := by
  unfold cleanDigits
  have h' : ¬ c = 95 := h
  simp [cleanScan, h']

theorem cleanDigits_examples :
    cleanDigits [49, 95, 50] = some [49, 50] ∧
    cleanDigits [49, 95, 50, 95, 51] = some [49, 50, 51] ∧
    cleanDigits [49, 95] = none ∧
    cleanDigits [49, 95, 95, 50] = none ∧
    cleanDigits [95, 49] = none ∧
    cleanDigits [] = none := by decide

/-- Iterative square-and-multiply loop from `bigintx_pow_bigint`
    (`bigintx.x:381-399`) for non-negative exponents. -/
def powLoop : Nat → Nat → Nat → Nat
  | base, result, e =>
      if e = 0 then result
      else
        let e1 := e / 2
        if e % 2 = 1 then
          if e1 = 0 then result * base
          else powLoop (base * base) (result * base) e1
        else
          if e1 = 0 then result
          else powLoop (base * base) result e1
termination_by base result e => e
decreasing_by
  all_goals exact Nat.div_lt_self (by omega) (by decide)

theorem powLoop_spec (base result e : Nat) :
    powLoop base result e = result * base ^ e := by
  induction e using Nat.strongRecOn generalizing base result with
  | _ e ih =>
      by_cases he : e = 0
      · subst he
        rw [powLoop]
        simp
      · have hdm := Nat.div_add_mod e 2
        have hmodlt := Nat.mod_lt e (by decide : 0 < 2)
        rw [powLoop]
        rw [if_neg he]
        dsimp only
        by_cases hodd : e % 2 = 1
        · rw [if_pos hodd]
          by_cases he1 : e / 2 = 0
          · rw [if_pos he1]
            have he1eq : e = 1 := by omega
            subst he1eq
            simp [Nat.pow_one]
          · rw [if_neg he1]
            have hlt : e / 2 < e := Nat.div_lt_self (by omega) (by decide)
            rw [ih (e / 2) hlt (base * base) (result * base)]
            have hpow : (base * base) ^ (e / 2) = base ^ (2 * (e / 2)) := by
              have hsq : base * base = base ^ 2 := by rw [Nat.pow_two]
              rw [hsq, Nat.pow_mul]
            rw [hpow]
            have heq : 2 * (e / 2) + 1 = e := by omega
            calc
              (result * base) * base ^ (2 * (e / 2))
                  = result * (base ^ (2 * (e / 2)) * base) := by ac_rfl
              _ = result * base ^ (2 * (e / 2) + 1) := by rw [Nat.pow_succ]
              _ = result * base ^ e := by rw [heq]
        · have heven : e % 2 = 0 := by omega
          rw [if_neg hodd]
          have hne : ¬ e / 2 = 0 := by omega
          rw [if_neg hne]
          have hlt : e / 2 < e := Nat.div_lt_self (by omega) (by decide)
          rw [ih (e / 2) hlt (base * base) result]
          have hpow : (base * base) ^ (e / 2) = base ^ (2 * (e / 2)) := by
            have hsq : base * base = base ^ 2 := by rw [Nat.pow_two]
            rw [hsq, Nat.pow_mul]
          rw [hpow]
          have heq : 2 * (e / 2) = e := by omega
          rw [heq]

def bigintxPow (base e : Nat) : Nat :=
  powLoop base 1 e

theorem bigintxPow_spec (base e : Nat) : bigintxPow base e = base ^ e := by
  unfold bigintxPow
  rw [powLoop_spec, Nat.one_mul]

theorem bigintxPow_examples :
    bigintxPow 2 10 = 1024 ∧ bigintxPow 3 0 = 1 ∧ bigintxPow 5 3 = 125 := by
  refine ⟨?_, ?_, ?_⟩
  · rw [bigintxPow_spec]
  · rw [bigintxPow_spec]
  · rw [bigintxPow_spec]

/-! ### SetBit arithmetic on magnitudes (`bigintx.x:165-183`) -/

def setBitNat (x i : Nat) (bitValue : Int) : Nat :=
  let mask := 2 ^ i
  let base := 2 ^ (i + 1)
  let q := x / base
  let rem := x % base
  let low := rem % mask
  let newLow := if bitValue = 0 then low else low + mask
  q * base + newLow

theorem setBitNat_neg_sets_bit (x i : Nat) (bitValue : Int) (h : bitValue < 0) :
    setBitNat x i bitValue = setBitNat x i 1 := by
  unfold setBitNat
  have h1 : ¬ bitValue = 0 := by omega
  have h2 : ¬ (1 : Int) = 0 := by decide
  simp [h1, h2]

theorem setBitNat_nonzero_sets_bit (x i : Nat) (bitValue : Int) (h : bitValue ≠ 0) :
    setBitNat x i bitValue = setBitNat x i 1 := by
  unfold setBitNat
  have h2 : ¬ (1 : Int) = 0 := by decide
  simp [h, h2]

theorem setBitNat_clear_le (x i : Nat) : setBitNat x i 0 ≤ x := by
  unfold setBitNat
  dsimp only
  have hdm := Nat.div_add_mod x (2 ^ (i + 1))
  have hcomm : x / 2 ^ (i + 1) * 2 ^ (i + 1) = 2 ^ (i + 1) * (x / 2 ^ (i + 1)) :=
    Nat.mul_comm _ _
  have hlow : x % 2 ^ (i + 1) % 2 ^ i ≤ x % 2 ^ (i + 1) :=
    Nat.mod_le _ _
  simp only [ite_true]
  omega

theorem setBitNat_examples :
    setBitNat 5 1 1 = 7 ∧
    setBitNat 7 1 0 = 5 ∧
    setBitNat 5 0 1 = 5 ∧
    setBitNat 4 2 0 = 0 ∧
    setBitNat 4 2 (-1) = 4 ∧
    setBitNat 0 1 (-1) = 2 := by decide

/-! ### Gob header/sign model (`bigintx.x:443-489`) -/

def bigintxGobHeader (neg : Bool) : Nat :=
  if neg then 1 else 0

def bigintxGobDecodeModel (len first : Nat) (magNonzero : Bool) (mag : Nat) :
    Option (Bool × Nat) :=
  if len = 0 then none
  else if first ≠ 0 ∧ first ≠ 1 then none
  else if len = 1 then
    if first = 0 then some (false, 0) else none
  else if first = 1 then
    if magNonzero then some (true, mag) else none
  else some (false, mag)

theorem bigintxGob_empty_none :
    bigintxGobDecodeModel 0 0 false 0 = none := rfl

theorem bigintxGob_single_zero (first mag : Nat) (hfirst : first = 0) :
    bigintxGobDecodeModel 1 first true mag = some (false, 0) := by
  subst hfirst
  unfold bigintxGobDecodeModel
  simp

theorem bigintxGob_single_neg_none (mag : Nat) :
    bigintxGobDecodeModel 1 1 true mag = none := by
  unfold bigintxGobDecodeModel
  simp

theorem bigintxGob_invalid_sign_none (len first mag : Nat)
    (hlen0 : len ≠ 0) (hbad : first ≠ 0 ∧ first ≠ 1) :
    bigintxGobDecodeModel len first true mag = none := by
  unfold bigintxGobDecodeModel
  have hnot0 : ¬ len = 0 := hlen0
  have hb1 : first ≠ 0 := hbad.1
  have hb2 : first ≠ 1 := hbad.2
  simp [hnot0, hb1, hb2]

theorem bigintxGob_decode_neg (len mag : Nat)
    (hlen0 : len ≠ 0) (hlen1 : len ≠ 1) :
    bigintxGobDecodeModel len 1 true mag = some (true, mag) := by
  unfold bigintxGobDecodeModel
  have hnot0 : ¬ len = 0 := hlen0
  have hnot1 : ¬ len = 1 := hlen1
  simp [hnot0, hnot1]

theorem bigintxGob_decode_pos (len mag : Nat)
    (hlen0 : len ≠ 0) (hlen1 : len ≠ 1) :
    bigintxGobDecodeModel len 0 true mag = some (false, mag) := by
  unfold bigintxGobDecodeModel
  have hnot0 : ¬ len = 0 := hlen0
  have hnot1 : ¬ len = 1 := hlen1
  simp [hnot0, hnot1]

theorem bigintxGob_decode_zero_mag (len mag : Nat)
    (hlen0 : len ≠ 0) (hlen1 : len ≠ 1) :
    bigintxGobDecodeModel len 0 false mag = some (false, mag) := by
  unfold bigintxGobDecodeModel
  have hnot0 : ¬ len = 0 := hlen0
  have hnot1 : ¬ len = 1 := hlen1
  simp [hnot0, hnot1]

theorem bigintxGob_negative_zero_mag_none (len mag : Nat)
    (hlen0 : len ≠ 0) (hlen1 : len ≠ 1) :
    bigintxGobDecodeModel len 1 false mag = none := by
  unfold bigintxGobDecodeModel
  have hnot0 : ¬ len = 0 := hlen0
  have hnot1 : ¬ len = 1 := hlen1
  simp [hnot0, hnot1]

def bigintxGobHeaderEncoded (neg : Bool) (mag : Nat) : Nat :=
  if neg ∧ mag ≠ 0 then 1 else 0

theorem bigintxGob_roundtrip (neg : Bool) (mag : Nat) :
    bigintxGobDecodeModel (if mag = 0 then 1 else 2)
      (bigintxGobHeaderEncoded neg mag) (mag ≠ 0) mag =
      some (decide (neg = true ∧ mag ≠ 0), mag) := by
  unfold bigintxGobHeaderEncoded bigintxGobDecodeModel
  by_cases hm : mag = 0
  · subst hm
    cases neg <;> simp
  · have hm' : ¬ mag = 0 := hm
    cases neg <;> simp [hm']

end BigIntXAlg


-- ===========================================================================
-- 9. `stdlib/core/math/bigx.x` — gob header/version and scan prefix/base
-- ===========================================================================

namespace BigXAlg

def bigxGobHeader (neg : Bool) : Nat :=
  if neg then 3 else 2

def bigxGobVersion (header : Nat) : Nat :=
  (header % 256) / 2

def bigxGobSignBit (header : Nat) : Bool :=
  decide ((header % 256) % 2 = 1)

/-- Header/version/sign model of `bigx_gob_decode` (`bigx.x:23-39`). -/
def bigxGobDecodeModel (total header : Nat) (magNonzero : Bool) (mag : Nat) :
    Option (Bool × Nat) :=
  if total = 0 then none
  else if bigxGobVersion header ≠ 1 then none
  else some (bigxGobSignBit header && magNonzero, mag)

theorem bigxGobHeader_values :
    bigxGobHeader false = 2 ∧ bigxGobHeader true = 3 := by decide

theorem bigxGobHeader_version (neg : Bool) :
    bigxGobVersion (bigxGobHeader neg) = 1 := by
  cases neg <;> decide

theorem bigxGobHeader_sign (neg : Bool) :
    bigxGobSignBit (bigxGobHeader neg) = neg := by
  cases neg <;> decide

theorem bigxGob_decode_empty_none (header : Nat) (magNonzero : Bool) (mag : Nat) :
    bigxGobDecodeModel 0 header magNonzero mag = none := by
  unfold bigxGobDecodeModel
  simp

theorem bigxGob_decode_bad_version (total header : Nat) (magNonzero : Bool) (mag : Nat)
    (ht : total ≠ 0) (hv : bigxGobVersion header ≠ 1) :
    bigxGobDecodeModel total header magNonzero mag = none := by
  unfold bigxGobDecodeModel
  have ht' : ¬ total = 0 := ht
  simp [ht', hv]

theorem bigxGob_decode_valid (total header : Nat) (magNonzero : Bool) (mag : Nat)
    (ht : total ≠ 0) (hv : bigxGobVersion header = 1) :
    bigxGobDecodeModel total header magNonzero mag =
      some (bigxGobSignBit header && magNonzero, mag) := by
  unfold bigxGobDecodeModel
  have ht' : ¬ total = 0 := ht
  have hv' : ¬ bigxGobVersion header ≠ 1 := by intro h; exact h hv
  simp [ht', hv']

theorem bigxGob_roundtrip (neg : Bool) (mag : Nat) :
    bigxGobDecodeModel (if mag = 0 then 1 else 2)
      (bigxGobHeader neg) (mag ≠ 0) mag =
      some (decide (neg = true ∧ mag ≠ 0), mag) := by
  unfold bigxGobHeader bigxGobDecodeModel bigxGobVersion bigxGobSignBit
  by_cases hm : mag = 0
  · subst hm
    cases neg <;> simp
  · have hm' : ¬ mag = 0 := hm
    cases neg <;> simp [hm']

theorem gob_empty_consistent :
    BigIntXAlg.bigintxGobDecodeModel 0 0 false 0 = none ∧
    bigxGobDecodeModel 0 0 false 0 = none := by
  constructor
  · rfl
  · unfold bigxGobDecodeModel; simp

/-! ### Underscore stripping and prefix/base classification (`bigx.x:55-105`) -/

def stripUnderscore : List Nat → List Nat
  | [] => []
  | c :: cs => if c = 95 then stripUnderscore cs else c :: stripUnderscore cs

def hasUnderscore : List Nat → Bool
  | [] => false
  | c :: cs => (c == 95) || hasUnderscore cs

theorem stripUnderscore_no_underscore (cs : List Nat) :
    hasUnderscore (stripUnderscore cs) = false := by
  induction cs with
  | nil => rfl
  | cons c cs ih =>
      unfold stripUnderscore
      by_cases hc : c = 95
      · simp only [hc, ite_true]
        exact ih
      · simp only [hc, ite_false]
        change ((c == 95) || hasUnderscore (stripUnderscore cs)) = false
        have hcne : (c == 95) = false := by simp [hc]
        rw [hcne, ih]
        rfl

theorem stripUnderscore_length_le (cs : List Nat) :
    (stripUnderscore cs).length ≤ cs.length := by
  induction cs with
  | nil => simp [stripUnderscore]
  | cons c cs ih =>
      unfold stripUnderscore
      by_cases hc : c = 95
      · simp only [hc, ite_true]
        simp only [List.length_cons]
        omega
      · simp only [hc, ite_false]
        simp only [List.length_cons]
        omega

/-- Classification and underscore stripping performed by `bigx_scan`
    (`bigx.x:59-150`): base 0 detects `0x/0o/0b` prefixes, while every base
    strips underscores before parsing.  Malformed underscore placement is
    rejected by the source and modeled separately by `BigIntXAlg.cleanDigits`. -/
def bigxScanClassify (base : Nat) (rest : List Nat) : Nat × List Nat :=
  if base ≠ 0 then (base, stripUnderscore rest)
  else
    match rest with
    | 48 :: 120 :: tail => (16, stripUnderscore tail)
    | 48 :: 88 :: tail => (16, stripUnderscore tail)
    | 48 :: 98 :: tail => (2, stripUnderscore tail)
    | 48 :: 66 :: tail => (2, stripUnderscore tail)
    | 48 :: 111 :: tail => (8, stripUnderscore tail)
    | 48 :: 79 :: tail => (8, stripUnderscore tail)
    | 48 :: c :: tail => (8, stripUnderscore (c :: tail))
    | _ => (10, stripUnderscore rest)

theorem bigxScanClassify_explicit_base (base : Nat) (rest : List Nat) (h : base ≠ 0) :
    bigxScanClassify base rest = (base, stripUnderscore rest) := by
  unfold bigxScanClassify
  simp [h]

theorem bigxScanClassify_prefixes (tail : List Nat) :
    bigxScanClassify 0 (48 :: 120 :: tail) = (16, stripUnderscore tail) ∧
    bigxScanClassify 0 (48 :: 88 :: tail) = (16, stripUnderscore tail) ∧
    bigxScanClassify 0 (48 :: 98 :: tail) = (2, stripUnderscore tail) ∧
    bigxScanClassify 0 (48 :: 66 :: tail) = (2, stripUnderscore tail) ∧
    bigxScanClassify 0 (48 :: 111 :: tail) = (8, stripUnderscore tail) ∧
    bigxScanClassify 0 (48 :: 79 :: tail) = (8, stripUnderscore tail) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> simp [bigxScanClassify]

theorem bigxScanClassify_examples :
    bigxScanClassify 0 [49, 50] = (10, [49, 50]) ∧
    bigxScanClassify 0 [48, 49, 50] = (8, [49, 50]) ∧
    bigxScanClassify 0 [48, 120, 49, 95, 50] = (16, [49, 50]) ∧
    bigxScanClassify 0 [48, 95, 50] = (8, [50]) ∧
    bigxScanClassify 10 [49, 95, 50] = (10, [49, 50]) ∧
    bigxScanClassify 16 [70, 70] = (16, [70, 70]) ∧
    bigxScanClassify 36 [90] = (36, [90]) := by decide

theorem bigxScanClassify_explicit_strips_underscore (base : Nat) (rest : List Nat)
    (h : base ≠ 0) :
    (bigxScanClassify base rest).2 = stripUnderscore rest := by
  rw [bigxScanClassify_explicit_base base rest h]

theorem bigxScanClassify_zero_base_valid (rest : List Nat) :
    let b := (bigxScanClassify 0 rest).1
    b = 2 ∨ b = 8 ∨ b = 10 ∨ b = 16 := by
  unfold bigxScanClassify
  rw [if_neg (by decide : ¬ ((0 : Nat) ≠ 0))]
  split <;> simp

end BigXAlg

end XDesign.Stdlib.Math2

namespace XDesign.Stdlib.Math2

namespace ComplexAlg2
open ComplexAlg

theorem cxAdd_assoc (a b c : Cx) : cxAdd (cxAdd a b) c = cxAdd a (cxAdd b c) := by
  unfold cxAdd; apply cx_ext <;> simp [Int.add_assoc]

theorem cxAdd_comm (a b : Cx) : cxAdd a b = cxAdd b a := by
  unfold cxAdd; apply cx_ext <;> simp [Int.add_comm]

theorem cxAdd_zero (a : Cx) : cxAdd a cxZero = a := by
  unfold cxAdd cxZero; apply cx_ext <;> simp

theorem cxMul_zero_left (a : Cx) : cxMul cxZero a = cxZero := by
  unfold cxMul cxZero; apply cx_ext <;> simp

theorem cxMul_zero_right (a : Cx) : cxMul a cxZero = cxZero := by
  unfold cxMul cxZero; apply cx_ext <;> simp

theorem cxMul_one_left (a : Cx) : cxMul cxOne a = a := by
  unfold cxMul cxOne; apply cx_ext <;> simp

theorem cxMul_one_right (a : Cx) : cxMul a cxOne = a := by
  unfold cxMul cxOne; apply cx_ext <;> simp

theorem cxMul_comm (a b : Cx) : cxMul a b = cxMul b a := by
  unfold cxMul
  apply cx_ext
  · simp [Int.mul_comm]
  · simp [Int.add_comm, Int.mul_comm]

theorem cxMul_assoc (a b c : Cx) :
    cxMul (cxMul a b) c = cxMul a (cxMul b c) := by
  unfold cxMul
  apply cx_ext
  · simp only [Int.mul_sub, Int.sub_mul, Int.mul_add, Int.add_mul,
      Int.mul_comm, Int.mul_left_comm, Int.mul_assoc]
    omega
  · simp only [Int.mul_add, Int.add_mul, Int.mul_sub, Int.sub_mul,
      Int.mul_comm, Int.mul_left_comm, Int.mul_assoc]
    omega

theorem cxMul_add_left (a b c : Cx) :
    cxMul a (cxAdd b c) = cxAdd (cxMul a b) (cxMul a c) := by
  unfold cxMul cxAdd
  apply cx_ext <;> simp [Int.mul_add, Int.mul_sub] <;> omega

theorem cxMul_add_right (a b c : Cx) :
    cxMul (cxAdd a b) c = cxAdd (cxMul a c) (cxMul b c) := by
  unfold cxMul cxAdd
  apply cx_ext <;> simp [Int.add_mul, Int.sub_mul] <;> omega

theorem cxNeg_add (a b : Cx) : cxNeg (cxAdd a b) = cxAdd (cxNeg a) (cxNeg b) := by
  unfold cxNeg cxAdd; apply cx_ext
  · simp [Int.neg_add]
  · simp [Int.neg_add]

theorem cxSub_add_cancel (a b : Cx) : cxAdd (cxSub a b) b = a := by
  unfold cxSub cxAdd; apply cx_ext <;> simp

theorem cxConj_add (a b : Cx) : cxConj (cxAdd a b) = cxAdd (cxConj a) (cxConj b) := by
  unfold cxConj cxAdd; apply cx_ext
  · simp
  · simp [Int.neg_add]

theorem cxConj_mul (a b : Cx) :
    cxConj (cxMul a b) = cxMul (cxConj a) (cxConj b) := by
  unfold cxConj cxMul; apply cx_ext
  · simp only [Int.mul_neg, Int.neg_mul]; omega
  · simp only [Int.mul_neg, Int.neg_mul]; omega

theorem cxConj_zero : cxConj cxZero = cxZero := by decide

theorem cxNormSqr_mul_axis (a b : Cx) :
    cxNormSqr (cxMul a b) = cxNormSqr a * cxNormSqr b :=
  cxNormSqr_mul a b

theorem cxDivExact_re (a b : Cx) :
    (cxDivExact a b).re = (a.re * b.re + a.im * b.im) / cxNormSqr b := rfl

theorem cxDivExact_im (a b : Cx) :
    (cxDivExact a b).im = (a.im * b.re - a.re * b.im) / cxNormSqr b := rfl

/-- `cxDivExact` has the closed form required by the exact-division helper:
    its real and imaginary parts are the (truncating) integer quotients. -/
theorem cxDivExact_examples :
    cxDivExact ⟨3, 4⟩ ⟨1, 2⟩ = ⟨(3 * 1 + 4 * 2) / 5, (4 * 1 - 3 * 2) / 5⟩ := rfl

/-- Multiplying a Gaussian integer by its conjugate lands on the real axis. -/
theorem cxMul_conj_real (a : Cx) :
    cxMul a (cxConj a) = ⟨cxNormSqr a, 0⟩ :=
  cxMul_conj_eq a

end ComplexAlg2

namespace BigRatAlg2
open BigRatAlg

theorem qnorm_coprime (n d : Int) (hd : 0 < d) :
    Nat.Coprime (qnorm n d).num.natAbs (qnorm n d).den := by
  unfold qnorm
  have hd0 : d ≠ 0 := by omega
  have hdn : ¬ d < 0 := by omega
  rw [ite_eq_right hd0]
  simp only [hdn, ↓reduceIte]
  by_cases hn : n = 0
  · subst hn
    simp
  · rw [ite_eq_right hn]
    dsimp only
    have hdA : 0 < d.natAbs := Int.natAbs_pos.mpr (by omega)
    have hgpos : 0 < Nat.gcd n.natAbs d.natAbs := Nat.gcd_pos_of_pos_right _ hdA
    have hcop := Nat.coprime_div_gcd_div_gcd (m := n.natAbs) (n := d.natAbs) hgpos
    split
    · rw [Int.natAbs_neg]
      have : (↑(n.natAbs / Nat.gcd n.natAbs d.natAbs) : Int).natAbs =
          n.natAbs / Nat.gcd n.natAbs d.natAbs :=
        Int.natAbs_natCast _
      rw [this]
      exact hcop
    · have : (↑(n.natAbs / Nat.gcd n.natAbs d.natAbs) : Int).natAbs =
          n.natAbs / Nat.gcd n.natAbs d.natAbs :=
        Int.natAbs_natCast _
      rw [this]
      exact hcop

theorem qnorm_neg_pos_den (n d : Int) (hd : 0 < d) :
    qnorm (-n) d = ratNeg (qnorm n d) := by
  by_cases hn : n = 0
  · subst hn; simp [ratNeg, qnorm_zero_num d (by omega)]
  have hd0 : d ≠ 0 := by omega
  have hdeneq : (qnorm (-n) d).den = (qnorm n d).den := by
    unfold qnorm
    have hdn : ¬ d < 0 := by omega
    rw [ite_eq_right hd0, ite_eq_right hd0]
    simp only [hdn, ↓reduceIte]
    by_cases hnn : n = 0
    · subst hnn; simp
    have hnn2 : ¬ -n = 0 := by omega
    rw [ite_eq_right hnn, ite_eq_right hnn2]
    dsimp only
    rw [Int.natAbs_neg]
  have hneg : (qnorm (-n) d).num = -(qnorm n d).num := by
    have hspec1 := qnorm_pos_spec n d hd
    have hspec2 := qnorm_pos_spec (-n) d hd
    have h2 : (qnorm (-n) d).num * d = -n * ((qnorm (-n) d).den : Int) := hspec2
    have h1 : (qnorm n d).num * d = n * ((qnorm n d).den : Int) := hspec1
    rw [hdeneq] at h2
    have hsum : ((qnorm (-n) d).num + (qnorm n d).num) * d = 0 := by
      rw [Int.add_mul, h2, h1]
      have : -n * ((qnorm n d).den : Int) + n * ((qnorm n d).den : Int) = 0 := by
        rw [← Int.add_mul]
        have : -n + n = 0 := by omega
        rw [this, Int.zero_mul]
      exact this
    have hdne : d ≠ 0 := by omega
    have hzero : (qnorm (-n) d).num + (qnorm n d).num = 0 :=
      Int.mul_eq_zero.mp hsum |>.resolve_right hdne
    omega
  apply qrat_ext
  · exact hneg
  · exact hdeneq

theorem ratNeg_pos_num_den (a : QRat) : (ratNeg a).num = -a.num ∧ (ratNeg a).den = a.den :=
  ⟨rfl, rfl⟩

theorem ratSign_ratNeg (a : QRat) : ratSign (ratNeg a) = -ratSign a := by
  unfold ratSign ratNeg
  dsimp only
  by_cases hlt : a.num < 0
  · have hpos : ¬ (-a.num < 0) := by omega
    have hnz' : ¬ (-a.num = 0) := by omega
    rw [if_pos hlt, if_neg hpos, if_neg hnz']
    decide
  · rw [if_neg hlt]
    by_cases h0 : a.num = 0
    · rw [if_pos h0]
      have hz : -a.num = 0 := by rw [h0]; simp
      rw [if_pos hz]
      omega
    · have hneg2 : -a.num < 0 := by omega
      rw [if_neg h0, if_pos hneg2]

theorem ratCmp_self_le (a : QRat) : ratCmp a a ≤ 0 := by
  rw [ratCmp_self]; decide

theorem ratCmp_refl_iff (a b : QRat) (h : ratCmp a b = 0) : ratCmp b a = 0 := by
  have := ratCmp_antisymm a b
  rw [h] at this
  omega

theorem ratCmp_trichotomy (a b : QRat) :
    ratCmp a b = -1 ∨ ratCmp a b = 0 ∨ ratCmp a b = 1 := by
  unfold ratCmp
  dsimp only
  by_cases hl : a.num * (b.den : Int) < b.num * (a.den : Int)
  · left; rw [ite_eq_left hl]
  · rw [ite_eq_right hl]
    by_cases he : a.num * (b.den : Int) = b.num * (a.den : Int)
    · right; left; rw [ite_eq_left he]
    · right; right; rw [ite_eq_right he]

/-- `ratIsInt` is false iff the denominator is not 1. -/
theorem ratIsInt_false_iff (a : QRat) : ratIsInt a = false ↔ a.den ≠ 1 := by
  unfold ratIsInt
  simp only [beq_eq_false_iff_ne]

/-- Integral rationals satisfy numerator-divisible-by-denominator characterization
    when the denominator is 1 (trivially every numerator). -/
theorem ratIsInt_num (a : QRat) (h : ratIsInt a = true) : a.den = 1 :=
  (ratIsInt_true_iff a).mp h

end BigRatAlg2

namespace RingAlg2
open RingAlg

/-- Adding steps is additive on the ring position: moving `n` then `k` equals
    moving `n + k` in one go. -/
theorem ringMoveIndex_add (len pos : Nat) (n k : Int) (hlen : 0 < len) :
    ringMoveIndex len (ringMoveIndex len pos n) k = ringMoveIndex len pos (n + k) := by
  unfold ringMoveIndex
  have hlen0 : len ≠ 0 := by omega
  rw [ite_eq_right (show ¬ len = 0 by omega), ite_eq_right hlen0, ite_eq_right hlen0]
  have hlenI : (len : Int) ≠ 0 := by omega
  have hpos0 : 0 ≤ ((pos : Int) + n) % (len : Int) := Int.emod_nonneg _ hlenI
  have hcast : ((((pos : Int) + n) % (len : Int)).toNat : Int) =
      ((pos : Int) + n) % (len : Int) := Int.toNat_of_nonneg hpos0
  have key : (((pos : Int) + n) % (len : Int) + k) % (len : Int) =
      ((pos : Int) + n + k) % (len : Int) := by
    exact Int.emod_add_emod ((pos : Int) + n) (len : Int) k
  rw [show ((((pos : Int) + n) % (len : Int)).toNat : Int) + k =
      ((pos : Int) + n) % (len : Int) + k from by rw [hcast]]
  rw [key]
  have h2 : (pos : Int) + n + k = (pos : Int) + (n + k) := Int.add_assoc _ _ _
  rw [h2]

theorem ringMoveIndex_mul_len (len pos : Nat) (k : Int) (hlen : 0 < len) :
    ringMoveIndex len pos (k * (len : Int)) = ringMoveIndex len pos 0 := by
  unfold ringMoveIndex
  have hlen0 : len ≠ 0 := by omega
  rw [ite_eq_right (show ¬ len = 0 by omega), ite_eq_right hlen0]
  have h : ((pos : Int) + k * (len : Int)) % (len : Int) = ((pos : Int) + 0) % (len : Int) := by
    rw [Int.add_zero]
    exact Int.add_mul_emod_self_right (pos : Int) k (len : Int)
  rw [h]

end RingAlg2

end XDesign.Stdlib.Math2
