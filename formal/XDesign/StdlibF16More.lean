/-
  XDesign.Stdlib.F16More
  ----------------------
  Lean 4 core/Init-only contract model for the IEEE binary16 helpers in
  `stdlib/ext/compat-rust/f16x.x` (module `f16x`) not already covered by
  `XDesign.Stdlib.Numerics` (F16Num) and `XDesign.Stdlib.CompatRust2` (F16X):
  bit-field pack/unpack and classification consistency, exact scaled-integer
  value interpretation, round-to-nearest-even conversion, arithmetic
  (add/sub/mul/div/sqrt), total comparison ordering, min/max and clamp.

  Model conventions:
  * Bit patterns are canonical 16-bit `Nat`s (`f16Bits b = b % 65536`); fields
    are decoded as sign (`f16Sign`), exponent (`f16Exp`) and fraction
    (`f16Frac`), with `f16Pack` the inverse encoder.
  * Finite binary16 values are represented by the exact scaled integer
    `value * 2^24` (`f16Scaled`); every finite half value is a multiple of
    2^-24, so subnormals are exact integers and normal spacing is a power of two.
  * `f16FromScaledMag` / `f16FromScaled` convert a scaled magnitude (or signed
    scaled integer) back to the nearest binary16 pattern using round-to-nearest-
    even (`f16RoundShiftEven`), with overflow to infinity and sign preserved.
  * Arithmetic guards NaN/infinity explicitly and operates on scaled integers
    (with ties-to-even division rounding `f16RoundDivEven`); this is a pure
    algebraic contract, not a bit-exact model of binary64 intermediate rounding.
  * `f16TotalKey`/`f16TotalCmp` model `f16x_total_cmp` -> `math_total_order`:
    all half NaNs collapse to one key above +infinity, and `-0 < +0`;
    `f16NumericKey` orders non-NaN values with `+0` and `-0` tied for min/max.

  Source under proof: `stdlib/ext/compat-rust/f16x.x` (414 lines).
  Lean core/Init only (no Mathlib); checked with Lean 4.37.1.
  See `formal/ProofLedgerF16More.md` for the theorem index, key laws and gaps.
-/

import Init

namespace XDesign.Stdlib.F16More

/-! ## Bit-field encode/decode (`f16x_from_bits`, `f16x_to_bits`, lines 35-41) -/

def f16Bits (b : Nat) : Nat := b % 65536
def f16Sign (b : Nat) : Nat := f16Bits b / 32768
def f16Mag (b : Nat) : Nat := f16Bits b % 32768
def f16Exp (b : Nat) : Nat := f16Mag b / 1024
def f16Frac (b : Nat) : Nat := f16Mag b % 1024
def f16Pack (s e f : Nat) : Nat := s * 32768 + e * 1024 + f

theorem f16Pack_lt (s e f : Nat) (hs : s < 2) (he : e < 32) (hf : f < 1024) :
    f16Pack s e f < 65536 := by
  unfold f16Pack
  omega

theorem f16Fields_pack (s e f : Nat) (hs : s < 2) (he : e < 32) (hf : f < 1024) :
    f16Sign (f16Pack s e f) = s ∧
    f16Exp (f16Pack s e f) = e ∧
    f16Frac (f16Pack s e f) = f := by
  refine ⟨?_, ?_, ?_⟩
  · unfold f16Sign f16Bits f16Pack
    have hrest : e * 1024 + f < 32768 := by omega
    have hlt := f16Pack_lt s e f hs he hf
    unfold f16Pack at hlt
    rw [Nat.mod_eq_of_lt hlt]
    have hre : s * 32768 + e * 1024 + f = 32768 * s + (e * 1024 + f) := by
      rw [Nat.mul_comm s 32768, Nat.add_assoc]
    rw [hre, Nat.mul_add_div (by decide : 32768 > 0)]
    rw [Nat.div_eq_of_lt hrest, Nat.add_zero]
  · unfold f16Exp f16Mag f16Bits f16Pack
    have hrest : 1024 * e + f < 32768 := by omega
    have hlt := f16Pack_lt s e f hs he hf
    unfold f16Pack at hlt
    rw [Nat.mod_eq_of_lt hlt]
    have hassoc : s * 32768 + e * 1024 + f = s * 32768 + (1024 * e + f) := by
      rw [Nat.add_assoc, Nat.mul_comm e 1024]
    rw [hassoc, Nat.mul_add_mod_self_right]
    rw [Nat.mod_eq_of_lt hrest]
    rw [Nat.mul_add_div (by decide : 1024 > 0)]
    have hfdiv : f / 1024 = 0 := Nat.div_eq_of_lt hf
    rw [hfdiv, Nat.add_zero]
  · unfold f16Frac f16Mag f16Bits f16Pack
    have hrest : e * 1024 + f < 32768 := by omega
    have hlt := f16Pack_lt s e f hs he hf
    unfold f16Pack at hlt
    rw [Nat.mod_eq_of_lt hlt]
    have hassoc : s * 32768 + e * 1024 + f = s * 32768 + (e * 1024 + f) := by
      rw [Nat.add_assoc]
    rw [hassoc, Nat.mul_add_mod_self_right]
    rw [Nat.mod_eq_of_lt hrest]
    rw [Nat.mul_add_mod_self_right, Nat.mod_eq_of_lt hf]

theorem f16Pack_fields (b : Nat) :
    f16Pack (f16Sign b) (f16Exp b) (f16Frac b) = f16Bits b := by
  unfold f16Pack f16Sign f16Exp f16Frac f16Mag
  calc
    f16Bits b / 32768 * 32768 + (f16Bits b % 32768) / 1024 * 1024 +
        (f16Bits b % 32768) % 1024
        = 32768 * (f16Bits b / 32768) +
            (1024 * ((f16Bits b % 32768) / 1024) + (f16Bits b % 32768) % 1024) := by
          rw [Nat.mul_comm (f16Bits b / 32768) 32768,
            Nat.mul_comm ((f16Bits b % 32768) / 1024) 1024, Nat.add_assoc]
    _ = 32768 * (f16Bits b / 32768) + f16Bits b % 32768 := by
          rw [Nat.div_add_mod (f16Bits b % 32768) 1024]
    _ = f16Bits b := Nat.div_add_mod (f16Bits b) 32768

theorem f16Pack_examples :
    f16Pack 0 15 0 = 15360 ∧
    f16Pack 1 15 0 = 48128 ∧
    f16Pack 0 31 0 = 31744 ∧
    f16Pack 1 31 0 = 64512 ∧
    f16Pack 0 31 512 = 32256 ∧
    f16Pack 0 0 1 = 1 ∧
    f16Pack 1 0 1 = 32769 ∧
    f16Pack 0 0 512 = 512 := by
  decide

/-! ## Classification and constant constructors (lines 43-66, 169-209) -/

def f16IsZero (b : Nat) : Prop := f16Exp b = 0 ∧ f16Frac b = 0
def f16IsNormal (b : Nat) : Prop := 0 < f16Exp b ∧ f16Exp b < 31
def f16IsSubnormal (b : Nat) : Prop := f16Exp b = 0 ∧ f16Frac b ≠ 0
def f16IsFinite (b : Nat) : Prop := f16Exp b ≠ 31

def f16IsInf (b : Nat) : Prop := f16Exp b = 31 ∧ f16Frac b = 0
def f16IsNan (b : Nat) : Prop := f16Exp b = 31 ∧ f16Frac b ≠ 0

instance f16IsZeroDecidable (b : Nat) : Decidable (f16IsZero b) := by
  unfold f16IsZero; infer_instance
instance f16IsSubnormalDecidable (b : Nat) : Decidable (f16IsSubnormal b) := by
  unfold f16IsSubnormal; infer_instance
instance f16IsNormalDecidable (b : Nat) : Decidable (f16IsNormal b) := by
  unfold f16IsNormal; infer_instance
instance f16IsInfDecidable (b : Nat) : Decidable (f16IsInf b) := by
  unfold f16IsInf; infer_instance
instance f16IsNanDecidable (b : Nat) : Decidable (f16IsNan b) := by
  unfold f16IsNan; infer_instance
instance f16IsFiniteDecidable (b : Nat) : Decidable (f16IsFinite b) := by
  unfold f16IsFinite; infer_instance

def f16IsNanB (b : Nat) : Bool := decide (f16IsNan b)
def f16IsInfB (b : Nat) : Bool := decide (f16IsInf b)
def f16IsZeroB (b : Nat) : Bool := decide (f16IsZero b)
def f16IsFiniteB (b : Nat) : Bool := decide (f16IsFinite b)

def f16Zero : Nat := 0
def f16NegZero : Nat := 32768
def f16One : Nat := 15360
def f16NegOne : Nat := 48128
def f16Infinity : Nat := 31744
def f16NegInfinity : Nat := 64512
def f16Nan : Nat := 32256
def f16MaxValue : Nat := 31743
def f16MinValue : Nat := 64511
def f16MinPositive : Nat := 1024
def f16Epsilon : Nat := 512
def f16TrueMin : Nat := 1

theorem f16IsNanB_iff (b : Nat) : f16IsNanB b = true ↔ f16IsNan b := by
  unfold f16IsNanB
  exact decide_eq_true_iff

theorem f16Class_pack (s e f : Nat) (hs : s < 2) (he : e < 32) (hf : f < 1024) :
    (f16IsNan (f16Pack s e f) ↔ e = 31 ∧ f ≠ 0) ∧
    (f16IsInf (f16Pack s e f) ↔ e = 31 ∧ f = 0) ∧
    (f16IsNormal (f16Pack s e f) ↔ 0 < e ∧ e < 31) ∧
    (f16IsZero (f16Pack s e f) ↔ e = 0 ∧ f = 0) ∧
    (f16IsSubnormal (f16Pack s e f) ↔ e = 0 ∧ f ≠ 0) := by
  obtain ⟨_, hE, hF⟩ := f16Fields_pack s e f hs he hf
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · unfold f16IsNan
    rw [hE, hF]
  · unfold f16IsInf
    rw [hE, hF]
  · unfold f16IsNormal
    rw [hE]
  · unfold f16IsZero
    rw [hE, hF]
  · unfold f16IsSubnormal
    rw [hE, hF]

theorem f16Finite_classification (b : Nat) :
    f16IsFinite b ↔ f16IsZero b ∨ f16IsSubnormal b ∨ f16IsNormal b := by
  unfold f16IsFinite f16IsZero f16IsSubnormal f16IsNormal
  have hexp : f16Exp b < 32 := by
    unfold f16Exp
    have hm : f16Mag b < 32768 := by
      unfold f16Mag
      exact Nat.mod_lt _ (by decide : 0 < 32768)
    omega
  constructor
  · intro h
    by_cases h0 : f16Exp b = 0
    · by_cases hf : f16Frac b = 0
      · left; exact ⟨h0, hf⟩
      · right; left; exact ⟨h0, hf⟩
    · right; right
      constructor <;> omega
  · rintro (⟨h0, _⟩ | ⟨h0, _⟩ | ⟨hlo, hhi⟩) <;> omega

theorem f16SpecialConstants_classify :
    f16IsZero f16Zero ∧ f16IsZero f16NegZero ∧
    f16IsInf f16Infinity ∧ f16IsInf f16NegInfinity ∧
    f16IsNan f16Nan := by
  unfold f16IsZero f16IsInf f16IsNan f16Zero f16NegZero f16Infinity
    f16NegInfinity f16Nan f16Exp f16Frac f16Mag f16Bits
  decide

theorem f16FiniteConstants_classify :
    f16IsNormal f16One ∧ f16IsNormal f16NegOne ∧
    f16IsNormal f16MaxValue ∧ f16IsNormal f16MinValue ∧
    f16IsNormal f16MinPositive ∧
    f16IsSubnormal f16Epsilon ∧ f16IsSubnormal f16TrueMin := by
  unfold f16IsNormal f16IsSubnormal f16One f16NegOne f16MaxValue f16MinValue
    f16MinPositive f16Epsilon f16TrueMin f16Exp f16Frac f16Mag f16Bits
  decide

def f16Neg (b : Nat) : Nat :=
  if f16Bits b < 32768 then f16Bits b + 32768 else f16Bits b - 32768

/-! ## Exact scaled integer value, units of 2^-24 (lines 70-96) -/

def f16AbsScaled (b : Nat) : Nat :=
  let e := f16Exp b
  if e = 0 then f16Frac b
  else if e < 31 then (1024 + f16Frac b) * 2 ^ (e - 1)
  else 0

def f16Scaled (b : Nat) : Int :=
  if f16Sign b = 1 then - (f16AbsScaled b : Int) else (f16AbsScaled b : Int)

def f16ScaleDen : Nat := 16777216
def f16MaxScaled : Nat := 1098974756864

theorem f16AbsScaled_subnormal (b : Nat) (h : f16Exp b = 0) :
    f16AbsScaled b = f16Frac b := by
  unfold f16AbsScaled
  simp only [h, ↓reduceIte]

theorem f16AbsScaled_normal (b : Nat) (h0 : 0 < f16Exp b) (h31 : f16Exp b < 31) :
    f16AbsScaled b = (1024 + f16Frac b) * 2 ^ (f16Exp b - 1) := by
  unfold f16AbsScaled
  have hne : f16Exp b ≠ 0 := by omega
  have hlt : f16Exp b < 31 := h31
  simp only [hne, hlt, ↓reduceIte]

theorem f16Neg_fields (b : Nat) :
    f16Sign (f16Neg b) = 1 - f16Sign b ∧
    f16Exp (f16Neg b) = f16Exp b ∧
    f16Frac (f16Neg b) = f16Frac b := by
  unfold f16Neg f16Sign f16Exp f16Frac f16Mag f16Bits
  have hb := Nat.mod_lt b (by decide : 0 < 65536)
  by_cases h : b % 65536 < 32768
  · simp only [h, ↓reduceIte]
    have hadd : b % 65536 + 32768 < 65536 := by omega
    rw [Nat.mod_eq_of_lt hadd]
    have hdiv1 : (b % 65536 + 32768) / 32768 = 1 := by
      rw [show b % 65536 + 32768 = 32768 * 1 + b % 65536 by omega]
      rw [Nat.mul_add_div (by decide : 32768 > 0)]
      rw [Nat.div_eq_of_lt h, Nat.add_zero]
    have hdiv0 : b % 65536 / 32768 = 0 := Nat.div_eq_of_lt h
    have hmag1 : (b % 65536 + 32768) % 32768 = b % 65536 % 32768 := by
      rw [show b % 65536 + 32768 = b % 65536 + 1 * 32768 by omega]
      rw [Nat.add_mul_mod_self_right]
    have hmag0 : b % 65536 % 32768 = b % 65536 % 32768 := rfl
    rw [hmag1, hdiv1, hdiv0, hmag0]
    omega
  · simp only [h, ↓reduceIte]
    have hge : 32768 ≤ b % 65536 := by omega
    have hsub : b % 65536 - 32768 < 65536 := by omega
    rw [Nat.mod_eq_of_lt hsub]
    have hdiv1 : (b % 65536 - 32768) / 32768 = 0 := Nat.div_eq_of_lt (by omega)
    have hdiv0 : b % 65536 / 32768 = 1 := by
      rw [show b % 65536 = 32768 * 1 + (b % 65536 - 32768) by omega]
      rw [Nat.mul_add_div (by decide : 32768 > 0)]
      rw [Nat.div_eq_of_lt (by omega), Nat.add_zero]
    have hmag : (b % 65536 - 32768) % 32768 = b % 65536 % 32768 := by
      have := Nat.mod_eq_sub_mod hge
      exact this.symm
    rw [hmag, hdiv1, hdiv0]
    omega

theorem f16Scaled_neg (b : Nat) : f16Scaled (f16Neg b) = - f16Scaled b := by
  have hf := f16Neg_fields b
  have habs : f16AbsScaled (f16Neg b) = f16AbsScaled b := by
    unfold f16AbsScaled
    rw [hf.2.1, hf.2.2]
  unfold f16Scaled
  rw [hf.1, habs]
  have hsign : f16Sign b < 2 := by
    unfold f16Sign f16Bits
    have hb := Nat.mod_lt b (by decide : 0 < 65536)
    exact Nat.div_lt_of_lt_mul (by omega : b % 65536 < 32768 * 2)
  by_cases hs : f16Sign b = 1
  · have h1 : 1 - f16Sign b = 0 := by omega
    rw [ite_eq_left hs, h1]
    exact (Int.neg_neg (f16AbsScaled b : Int)).symm
  · have h0 : 1 - f16Sign b = 1 := by omega
    rw [ite_eq_right hs, h0]
    simp only [↓reduceIte]

theorem f16Scaled_zero_iff (b : Nat) (hfin : f16IsFinite b) :
    f16Scaled b = 0 ↔ f16IsZero b := by
  unfold f16IsFinite at hfin
  unfold f16Scaled f16IsZero
  have hsign : f16Sign b < 2 := by
    unfold f16Sign f16Bits
    have hb := Nat.mod_lt b (by decide : 0 < 65536)
    exact Nat.div_lt_of_lt_mul (by omega : b % 65536 < 32768 * 2)
  have hexp : f16Exp b ≤ 30 := by
    have hexp32 : f16Exp b < 32 := by
      unfold f16Exp
      have hm : f16Mag b < 32768 := by
        unfold f16Mag
        exact Nat.mod_lt _ (by decide : 0 < 32768)
      exact Nat.div_lt_of_lt_mul (by omega : f16Mag b < 1024 * 32)
    omega
  have hfrac : f16Frac b < 1024 := by
    unfold f16Frac
    exact Nat.mod_lt _ (by decide : 0 < 1024)
  have habs : f16AbsScaled b = 0 ↔ f16Exp b = 0 ∧ f16Frac b = 0 := by
    unfold f16AbsScaled
    by_cases h0 : f16Exp b = 0
    · simp [h0]
    · have hpos : 0 < f16Exp b := by omega
      have hlt : f16Exp b < 31 := by omega
      rw [ite_eq_right h0, ite_eq_left hlt]
      constructor
      · intro hmul
        have hp : 2 ^ (f16Exp b - 1) > 0 := Nat.pow_pos (by decide : 0 < 2)
        have hleft : 0 < 1024 + f16Frac b := by omega
        have : 0 < (1024 + f16Frac b) * 2 ^ (f16Exp b - 1) :=
          Nat.mul_pos hleft hp
        omega
      · intro h
        rcases h with ⟨h1, _⟩
        exact False.elim (h0 h1)
  constructor
  · intro hz
    by_cases hs : f16Sign b = 1
    · simp only [hs, ↓reduceIte, Int.neg_eq_zero] at hz
      -- hz : (f16AbsScaled b : Int) = 0
      have hn : f16AbsScaled b = 0 := by exact_mod_cast hz
      exact habs.mp hn
    · simp only [hs, ↓reduceIte] at hz
      have hn : f16AbsScaled b = 0 := by exact_mod_cast hz
      exact habs.mp hn
  · intro hz
    have hn : f16AbsScaled b = 0 := habs.mpr hz
    by_cases hs : f16Sign b = 1
    · rw [ite_eq_left hs, hn]
      exact Int.neg_zero
    · rw [ite_eq_right hs, hn]
      rfl

theorem f16Scaled_bounds (b : Nat) :
    - (f16MaxScaled : Int) ≤ f16Scaled b ∧ f16Scaled b ≤ (f16MaxScaled : Int) := by
  have hle : f16AbsScaled b ≤ f16MaxScaled := by
    unfold f16AbsScaled f16MaxScaled
    have hm : f16Mag b < 32768 := by
      unfold f16Mag
      exact Nat.mod_lt _ (by decide : 0 < 32768)
    have hexp : f16Exp b < 32 := by
      unfold f16Exp
      exact Nat.div_lt_of_lt_mul (by omega : f16Mag b < 1024 * 32)
    have hfrac : f16Frac b < 1024 := by
      unfold f16Frac
      exact Nat.mod_lt _ (by decide : 0 < 1024)
    by_cases h0 : f16Exp b = 0
    · simp only [h0, ↓reduceIte]
      omega
    · by_cases hlt : f16Exp b < 31
      · simp only [h0, hlt, ↓reduceIte]
        have hbase : 1024 + f16Frac b ≤ 2047 := by omega
        have hk : f16Exp b - 1 ≤ 29 := by omega
        have hpow : 2 ^ (f16Exp b - 1) ≤ 2 ^ 29 :=
          Nat.pow_le_pow_right (by decide : 0 < 2) hk
        calc
          (1024 + f16Frac b) * 2 ^ (f16Exp b - 1)
              ≤ 2047 * 2 ^ 29 := Nat.mul_le_mul hbase hpow
          _ = 1098974756864 := by decide
      · simp only [h0, hlt, ↓reduceIte]
        omega

  unfold f16Scaled
  by_cases hs : f16Sign b = 1
  · simp only [hs, ↓reduceIte]
    constructor <;> omega
  · simp only [hs, ↓reduceIte]
    constructor <;> omega

theorem f16Scaled_class_bounds (b : Nat) :
    (f16IsNormal b → 1024 ≤ f16AbsScaled b) ∧
    (f16IsSubnormal b → f16AbsScaled b < 1024) := by
  constructor
  · intro h
    unfold f16IsNormal at h
    rw [f16AbsScaled_normal b h.1 h.2]
    have hp : 1 ≤ 2 ^ (f16Exp b - 1) := Nat.one_le_pow (f16Exp b - 1) 2 (by decide)
    calc
      1024 = 1024 * 1 := by omega
      _ ≤ (1024 + f16Frac b) * 2 ^ (f16Exp b - 1) :=
        Nat.mul_le_mul (by omega) hp
  · intro h
    unfold f16IsSubnormal at h
    rw [f16AbsScaled_subnormal b h.1]
    have hfrac : f16Frac b < 1024 := by
      unfold f16Frac
      exact Nat.mod_lt _ (by decide : 0 < 1024)
    exact hfrac

theorem f16Scaled_examples :
    f16Scaled 15360 = 16777216 ∧
    f16Scaled 48128 = -16777216 ∧
    f16Scaled 31743 = 1098974756864 ∧
    f16Scaled 1024 = 1024 ∧
    f16Scaled 1 = 1 ∧
    f16Scaled 512 = 512 ∧
    f16Scaled 0 = 0 ∧
    f16Scaled 32768 = 0 := by
  unfold f16Scaled f16AbsScaled f16Sign f16Exp f16Frac f16Mag f16Bits
  decide

/-! ## Round-to-nearest-even and scaled-to-bits conversion (lines 98-147) -/

def f16RoundShiftEven (m k : Nat) : Nat :=
  if k = 0 then m
  else
    let unit := 2 ^ k
    let q := m / unit
    let r := m % unit
    let half := unit / 2
    if r > half ∨ (r = half ∧ q % 2 = 1) then q + 1 else q

theorem f16RoundShiftEven_exact_mul (q k : Nat) :
    f16RoundShiftEven (q * 2 ^ k) k = q := by
  unfold f16RoundShiftEven
  by_cases hk : k = 0
  · rw [ite_eq_left hk]
    simp [hk]
  · rw [ite_eq_right hk]
    dsimp only
    have hpos : 0 < 2 ^ k := Nat.pow_pos (by decide : 0 < 2)
    have hdiv : q * 2 ^ k / 2 ^ k = q := Nat.mul_div_cancel q hpos
    have hmod : q * 2 ^ k % 2 ^ k = 0 := by
      rw [Nat.mul_comm q (2 ^ k)]
      exact Nat.mul_mod_right (2 ^ k) q
    have hhalfpos : 0 < 2 ^ k / 2 := by
      have hk1 : 1 ≤ k := by omega
      have h2 : 2 ≤ 2 ^ k := by
        have := Nat.pow_le_pow_right (by decide : 0 < 2) hk1
        simpa using this
      exact Nat.div_pos h2 (by decide : 0 < 2)
    rw [hdiv, hmod]
    have hgt : ¬ (0 > 2 ^ k / 2) := by omega
    have heq : ¬ (0 = 2 ^ k / 2 ∧ q % 2 = 1) := by omega
    rw [ite_eq_right (by intro h; exact h.elim hgt (fun hh => heq hh))]

theorem f16RoundShiftEven_tie_even (q k : Nat) (hk : 1 ≤ k) :
    f16RoundShiftEven (q * 2 ^ k + 2 ^ (k - 1)) k =
      if q % 2 = 0 then q else q + 1 := by
  unfold f16RoundShiftEven
  have hk0 : k ≠ 0 := by omega
  rw [ite_eq_right hk0]
  dsimp only
  have hpos : 0 < 2 ^ k := Nat.pow_pos (by decide : 0 < 2)
  have hhalf : 2 ^ k / 2 = 2 ^ (k - 1) := by
    have hk' : k = (k - 1) + 1 := by omega
    rw [hk', Nat.pow_succ]
    exact Nat.mul_div_cancel (2 ^ (k - 1)) (by decide : 0 < 2)
  have hhalf_lt : 2 ^ (k - 1) < 2 ^ k := by
    rw [← hhalf]
    exact Nat.div_lt_self hpos (by decide : 1 < 2)
  have hqdiv : (q * 2 ^ k + 2 ^ (k - 1)) / 2 ^ k = q := by
    have hre : q * 2 ^ k + 2 ^ (k - 1) = 2 ^ (k - 1) + 2 ^ k * q := by
      rw [Nat.mul_comm q (2 ^ k), Nat.add_comm]
    rw [hre, Nat.add_mul_div_left (2 ^ (k - 1)) q hpos]
    rw [Nat.div_eq_of_lt hhalf_lt, Nat.zero_add]
  have hqmod : (q * 2 ^ k + 2 ^ (k - 1)) % 2 ^ k = 2 ^ (k - 1) := by
    have hre : q * 2 ^ k + 2 ^ (k - 1) = 2 ^ (k - 1) + 2 ^ k * q := by
      rw [Nat.mul_comm q (2 ^ k), Nat.add_comm]
    rw [hre]
    have hmm : (2 ^ (k - 1) + 2 ^ k * q) % 2 ^ k = 2 ^ (k - 1) % 2 ^ k := by
      exact Nat.add_mul_mod_self_left (2 ^ (k - 1)) (2 ^ k) q
    rw [hmm, Nat.mod_eq_of_lt hhalf_lt]
  rw [hqdiv, hqmod, hhalf]
  by_cases hq : q % 2 = 0
  · have hcond : ¬ (2 ^ (k - 1) > 2 ^ (k - 1) ∨
        (2 ^ (k - 1) = 2 ^ (k - 1) ∧ q % 2 = 1)) := by
      intro h
      rcases h with hgt | ⟨_, h1⟩
      · omega
      · omega
    rw [ite_eq_right hcond, ite_eq_left hq]
  · have hq1 : q % 2 = 1 := by
      have := Nat.mod_lt q (by decide : 0 < 2)
      omega
    have hcond : 2 ^ (k - 1) > 2 ^ (k - 1) ∨
        (2 ^ (k - 1) = 2 ^ (k - 1) ∧ q % 2 = 1) :=
      Or.inr ⟨rfl, hq1⟩
    rw [ite_eq_left hcond, ite_eq_right hq]

def f16FindExpKAux (m fuel : Nat) : Nat :=
  match fuel with
  | 0 => 0
  | f + 1 => if m < 2048 then 0 else 1 + f16FindExpKAux (m / 2) f

def f16FindExpK (m : Nat) : Nat := f16FindExpKAux m 64

theorem f16FindExpK_mul (q k : Nat) (hq1 : 1024 ≤ q) (hq2 : q < 2048) (hk : k ≤ 29) :
    f16FindExpK (q * 2 ^ k) = k := by
  revert hk
  unfold f16FindExpK
  have hgen : ∀ (fuel : Nat), k < fuel →
      f16FindExpKAux (q * 2 ^ k) fuel = k := by
    induction k with
    | zero =>
      intro fuel hfuel
      cases fuel with
      | zero => omega
      | succ f =>
        simp only [f16FindExpKAux]
        have hlt : q * 2 ^ 0 < 2048 := by simpa using hq2
        rw [ite_eq_left hlt]
    | succ k ih =>
      intro fuel hfuel
      cases fuel with
      | zero => omega
      | succ f =>
        simp only [f16FindExpKAux]
        have hge : ¬ (q * 2 ^ (k + 1) < 2048) := by
          have h2 : 2 ≤ 2 ^ (k + 1) := by
            have := Nat.pow_le_pow_right (by decide : 0 < 2) (show 1 ≤ k + 1 by omega)
            simpa using this
          have hmul : q * 2 ≤ q * 2 ^ (k + 1) := Nat.mul_le_mul_left q h2
          have hq2' : 1024 * 2 ≤ q * 2 := Nat.mul_le_mul_right 2 hq1
          omega
        rw [ite_eq_right hge]
        have hdiv : q * 2 ^ (k + 1) / 2 = q * 2 ^ k := by
          rw [Nat.pow_succ, ← Nat.mul_assoc]
          exact Nat.mul_div_cancel (q * 2 ^ k) (by decide : 0 < 2)
        rw [hdiv]
        have hih := ih f (by omega : k < f)
        rw [hih]
        omega
  intro hk
  exact hgen 64 (by omega)

def f16FromMagBits (mag : Nat) : Nat :=
  if mag < 1024 then mag
  else
    let k := f16FindExpK mag
    let q := f16RoundShiftEven mag k
    if 2048 ≤ q then
      if k + 2 < 31 then (k + 2) * 1024 else 31744
    else if k + 1 < 31 then (k + 1) * 1024 + (q - 1024) else 31744

def f16FromScaledMag (s m : Nat) : Nat := s * 32768 + f16FromMagBits m

def f16FromScaled (x : Int) : Nat :=
  if x < 0 then f16FromScaledMag 1 (Int.natAbs x)
  else f16FromScaledMag 0 (Int.toNat x)

theorem f16FromMagBits_lt (mag : Nat) : f16FromMagBits mag < 32768 := by
  unfold f16FromMagBits
  by_cases h : mag < 1024
  · rw [ite_eq_left h]; omega
  · rw [ite_eq_right h]
    dsimp only
    by_cases hq : 2048 ≤ f16RoundShiftEven mag (f16FindExpK mag)
    · rw [ite_eq_left hq]
      by_cases he : f16FindExpK mag + 2 < 31
      · rw [ite_eq_left he]; omega
      · rw [ite_eq_right he]; decide
    · rw [ite_eq_right hq]
      have hqlt : f16RoundShiftEven mag (f16FindExpK mag) < 2048 := by omega
      by_cases he : f16FindExpK mag + 1 < 31
      · rw [ite_eq_left he]; omega
      · rw [ite_eq_right he]; decide

theorem f16FromScaledMag_lt (s m : Nat) (hs : s < 2) :
    f16FromScaledMag s m < 65536 := by
  unfold f16FromScaledMag
  have hb := f16FromMagBits_lt m
  omega

theorem f16FromScaledMag_zero (s : Nat) :
    f16FromScaledMag s 0 = s * 32768 := by
  unfold f16FromScaledMag f16FromMagBits
  rw [ite_eq_left (by decide : 0 < 1024)]
  omega

theorem f16FromScaledMag_neg (s m : Nat) (hs : s < 2) :
    f16FromScaledMag (1 - s) m = f16Neg (f16FromScaledMag s m) := by
  have hb := f16FromMagBits_lt m
  by_cases h0 : s = 0
  · subst s
    unfold f16FromScaledMag f16Neg f16Bits
    have h1 : 1 - 0 = 1 := rfl
    rw [h1]
    have hexpr : 0 * 32768 + f16FromMagBits m = f16FromMagBits m := by omega
    rw [hexpr]
    have hmod : f16FromMagBits m % 65536 = f16FromMagBits m :=
      Nat.mod_eq_of_lt (by omega)
    rw [hmod, ite_eq_left hb]
    omega
  · have hs1 : s = 1 := by omega
    subst s
    unfold f16FromScaledMag f16Neg f16Bits
    have hzero : 1 - 1 = 0 := rfl
    rw [hzero]
    have hexpr : 1 * 32768 + f16FromMagBits m = 32768 + f16FromMagBits m := by omega
    rw [hexpr]
    have hmod : (32768 + f16FromMagBits m) % 65536 = 32768 + f16FromMagBits m :=
      Nat.mod_eq_of_lt (by omega)
    have hcond : ¬ (32768 + f16FromMagBits m < 32768) := by omega
    rw [hmod, ite_eq_right hcond]
    omega

theorem f16FromScaledMag_roundtrip (b : Nat) (hfin : f16IsFinite b) :
    f16FromScaledMag (f16Sign b) (f16AbsScaled b) = f16Bits b := by
  unfold f16IsFinite at hfin
  have hbits_lt : f16Bits b < 65536 := Nat.mod_lt _ (by decide)
  have hsign_lt : f16Sign b < 2 := by
    unfold f16Sign
    exact Nat.div_lt_of_lt_mul (by omega : f16Bits b < 32768 * 2)
  have hfrac : f16Frac b < 1024 := by
    unfold f16Frac
    exact Nat.mod_lt _ (by decide : 0 < 1024)
  have hexp_lt : f16Exp b < 32 := by
    unfold f16Exp
    have hm : f16Mag b < 32768 := by
      unfold f16Mag
      exact Nat.mod_lt _ (by decide : 0 < 32768)
    exact Nat.div_lt_of_lt_mul (by omega : f16Mag b < 1024 * 32)
  have hpack : f16Pack (f16Sign b) (f16Exp b) (f16Frac b) = f16Bits b :=
    f16Pack_fields b
  rw [← hpack]
  unfold f16Pack f16FromScaledMag
  by_cases h0 : f16Exp b = 0
  · rw [f16AbsScaled_subnormal b h0]
    unfold f16FromMagBits
    rw [ite_eq_left (by omega : f16Frac b < 1024)]
    rw [h0]
    omega
  · have hpos : 0 < f16Exp b := by omega
    have hlt : f16Exp b < 31 := by omega
    rw [f16AbsScaled_normal b hpos hlt]
    have hk : f16Exp b - 1 ≤ 29 := by omega
    have hq1 : 1024 ≤ 1024 + f16Frac b := by omega
    have hq2 : 1024 + f16Frac b < 2048 := by omega
    have hfind : f16FindExpK ((1024 + f16Frac b) * 2 ^ (f16Exp b - 1)) =
        f16Exp b - 1 := f16FindExpK_mul _ _ hq1 hq2 hk
    have hround : f16RoundShiftEven ((1024 + f16Frac b) * 2 ^ (f16Exp b - 1))
        (f16Exp b - 1) = 1024 + f16Frac b :=
      f16RoundShiftEven_exact_mul (1024 + f16Frac b) (f16Exp b - 1)
    unfold f16FromMagBits
    rw [ite_eq_right (by
      have : ¬ ((1024 + f16Frac b) * 2 ^ (f16Exp b - 1) < 1024) := by
        have hp : 1 ≤ 2 ^ (f16Exp b - 1) := Nat.one_le_pow _ 2 (by decide)
        have : 1024 ≤ (1024 + f16Frac b) * 2 ^ (f16Exp b - 1) := by
          calc 1024 = 1024 * 1 := by omega
            _ ≤ (1024 + f16Frac b) * 2 ^ (f16Exp b - 1) := Nat.mul_le_mul hq1 hp
        omega
      exact this)]
    dsimp only
    rw [hfind, hround]
    rw [ite_eq_right (by omega : ¬ (2048 ≤ 1024 + f16Frac b))]
    rw [ite_eq_left (by omega : f16Exp b - 1 + 1 < 31)]
    omega

theorem f16FromScaled_scaled_nonneg (b : Nat) (hfin : f16IsFinite b)
    (hsign : f16Sign b = 0) :
    f16FromScaled (f16Scaled b) = f16Bits b := by
  have habs_nonneg : 0 ≤ (f16AbsScaled b : Int) := Int.natCast_nonneg _
  have hscaled : f16Scaled b = (f16AbsScaled b : Int) := by
    unfold f16Scaled
    rw [hsign]
    simp only [show ¬ ((0 : Nat) = 1) by decide, ↓reduceIte]
  rw [hscaled]
  unfold f16FromScaled
  rw [ite_eq_right (by omega : ¬ (f16AbsScaled b : Int) < 0)]
  have hto : (f16AbsScaled b : Int).toNat = f16AbsScaled b := by
    have h := Int.toNat_of_nonneg habs_nonneg
    exact_mod_cast h
  rw [hto, ← hsign]
  exact f16FromScaledMag_roundtrip b hfin

theorem f16FromScaled_examples :
    f16FromScaledMag 0 0 = 0 ∧
    f16FromScaledMag 1 0 = 32768 ∧
    f16FromScaledMag 0 1 = 1 ∧
    f16FromScaledMag 0 1024 = 1024 ∧
    f16FromScaledMag 0 16777216 = 15360 ∧
    f16FromScaledMag 1 16777216 = 48128 ∧
    f16FromScaledMag 0 16785408 = 15360 ∧
    f16FromScaledMag 0 16801792 = 15362 ∧
    f16FromScaledMag 0 (65519 * 16777216) = 31743 ∧
    f16FromScaledMag 0 (65520 * 16777216) = 31744 ∧
    f16FromScaledMag 1 (65520 * 16777216) = 64512 ∧
    f16FromScaled 16777216 = 15360 ∧
    f16FromScaled (-16777216) = 48128 := by
  unfold f16FromScaledMag f16FromMagBits f16FromScaled f16RoundShiftEven f16FindExpK
    f16FindExpKAux
  decide

/-! ## Arithmetic: add/sub/mul/div/sqrt (lines 211-311) -/

def f16SignedInf (s : Nat) : Nat := (s % 2) * 32768 + 31744
def f16SignedZero (s : Nat) : Nat := (s % 2) * 32768

def f16Add (a b : Nat) : Nat :=
  if f16IsNanB a || f16IsNanB b then f16Nan
  else if f16IsInfB a || f16IsInfB b then
    if f16IsInfB a && f16IsInfB b && decide (f16Sign a ≠ f16Sign b) then f16Nan
    else if f16IsInfB a then f16SignedInf (f16Sign a)
    else f16SignedInf (f16Sign b)
  else f16FromScaled (f16Scaled a + f16Scaled b)

def f16Sub (a b : Nat) : Nat := f16Add a (f16Neg b)

def f16RoundDivEven (num den : Nat) : Nat :=
  if den = 0 then 0
  else
    let q := num / den
    let r := num % den
    if 2 * r > den ∨ (2 * r = den ∧ q % 2 = 1) then q + 1 else q

def f16Mul (a b : Nat) : Nat :=
  if f16IsNanB a || f16IsNanB b then f16Nan
  else if (f16IsInfB a && f16IsZeroB b) || (f16IsZeroB a && f16IsInfB b) then f16Nan
  else if f16IsInfB a || f16IsInfB b then
    f16SignedInf (f16Sign a + f16Sign b)
  else
    let s := (f16Sign a + f16Sign b) % 2
    let mag := f16RoundDivEven (f16AbsScaled a * f16AbsScaled b) f16ScaleDen
    f16FromScaledMag s mag

def f16Div (a b : Nat) : Nat :=
  if f16IsNanB a || f16IsNanB b then f16Nan
  else if (f16IsInfB a && f16IsInfB b) || (f16IsZeroB a && f16IsZeroB b) then f16Nan
  else if f16IsInfB a then f16SignedInf (f16Sign a + f16Sign b)
  else if f16IsInfB b then f16SignedZero (f16Sign a + f16Sign b)
  else if f16IsZeroB b then f16SignedInf (f16Sign a + f16Sign b)
  else
    let s := (f16Sign a + f16Sign b) % 2
    let mag := f16RoundDivEven (f16ScaleDen * f16AbsScaled a) (f16AbsScaled b)
    f16FromScaledMag s mag

def f16SqrtFloorAux (n lo hi fuel : Nat) : Nat :=
  match fuel with
  | 0 => lo
  | f + 1 =>
    if hi ≤ lo + 1 then lo
    else
      let mid := (lo + hi) / 2
      if mid * mid ≤ n then f16SqrtFloorAux n mid hi f
      else f16SqrtFloorAux n lo mid f

def f16SqrtFloor (n : Nat) : Nat := f16SqrtFloorAux n 0 4294967296 40

def f16RoundSqrtEven (n : Nat) : Nat :=
  let s := f16SqrtFloor n
  if 4 * n > (2 * s + 1) ^ 2 then s + 1 else s

def f16Sqrt (a : Nat) : Nat :=
  if f16IsNanB a then f16Nan
  else if f16IsZeroB a then f16Bits a
  else if f16Sign a = 1 then f16Nan
  else if f16IsInfB a then f16Infinity
  else f16FromScaledMag 0 (f16RoundSqrtEven (f16AbsScaled a * f16ScaleDen))

theorem f16NaN_finite_of (a : Nat) (hfin : f16IsFinite a) :
    f16IsNanB a = false ∧ f16IsInfB a = false := by
  unfold f16IsFinite at hfin
  constructor
  · unfold f16IsNanB
    exact decide_eq_false (fun h => hfin h.1)
  · unfold f16IsInfB
    exact decide_eq_false (fun h => hfin h.1)

theorem f16RoundDivEven_mul (a b : Nat) (hb : 0 < b) :
    f16RoundDivEven (a * b) b = a := by
  unfold f16RoundDivEven
  have hb0 : ¬ b = 0 := by omega
  rw [ite_eq_right hb0]
  dsimp only
  have hq : a * b / b = a := Nat.mul_div_cancel a hb
  have hr : a * b % b = 0 := by
    rw [Nat.mul_comm a b]
    exact Nat.mul_mod_right b a
  rw [hq, hr]
  have hcond : ¬ (2 * 0 > b ∨ (2 * 0 = b ∧ a % 2 = 1)) := by
    intro h
    rcases h with h1 | ⟨h2, _⟩ <;> omega
  rw [ite_eq_right hcond]

theorem f16NaN_propagation (a : Nat) :
    (f16Add f16Nan a = f16Nan ∧ f16Add a f16Nan = f16Nan) ∧
    (f16Mul f16Nan a = f16Nan ∧ f16Mul a f16Nan = f16Nan) ∧
    (f16Div f16Nan a = f16Nan ∧ f16Div a f16Nan = f16Nan) := by
  have hnan : f16IsNanB f16Nan = true := by
    unfold f16IsNanB f16IsNan f16Nan f16Exp f16Frac f16Mag f16Bits
    decide
  refine ⟨?_, ?_, ?_⟩
  · unfold f16Add
    constructor
    · simp only [hnan, Bool.true_or, ↓reduceIte]
    · simp only [hnan, Bool.or_true, ↓reduceIte]
  · unfold f16Mul
    constructor
    · simp only [hnan, Bool.true_or, ↓reduceIte]
    · simp only [hnan, Bool.or_true, ↓reduceIte]
  · unfold f16Div
    constructor
    · simp only [hnan, Bool.true_or, ↓reduceIte]
    · simp only [hnan, Bool.or_true, ↓reduceIte]

theorem f16Add_comm_finite (a b : Nat) (ha : f16IsFinite a) (hb : f16IsFinite b) :
    f16Add a b = f16Add b a := by
  have hna := (f16NaN_finite_of a ha).1
  have hia := (f16NaN_finite_of a ha).2
  have hnb := (f16NaN_finite_of b hb).1
  have hib := (f16NaN_finite_of b hb).2
  unfold f16Add
  simp [hna, hnb, hia, hib]
  rw [Int.add_comm]

theorem f16Add_zero_pos (a : Nat) (hfin : f16IsFinite a) (hsign : f16Sign a = 0) :
    f16Add f16Zero a = f16Bits a := by
  have hnan0 : f16IsNanB f16Zero = false := by
    unfold f16IsNanB f16IsNan f16Zero f16Exp f16Frac f16Mag f16Bits
    decide
  have hinf0 : f16IsInfB f16Zero = false := by
    unfold f16IsInfB f16IsInf f16Zero f16Exp f16Frac f16Mag f16Bits
    decide
  have hna := (f16NaN_finite_of a hfin).1
  have hia := (f16NaN_finite_of a hfin).2
  have hscaled0 : f16Scaled f16Zero = 0 := by
    unfold f16Scaled f16AbsScaled f16Sign f16Zero f16Exp f16Frac f16Mag f16Bits
    decide
  unfold f16Add
  simp [hnan0, hna, hinf0, hia]
  rw [hscaled0, Int.zero_add]
  exact f16FromScaled_scaled_nonneg a hfin hsign

theorem f16Sub_self_zero (a : Nat) (hfin : f16IsFinite a) :
    f16Sub a a = 0 := by
  have hfneg : f16IsFinite (f16Neg a) := by
    unfold f16IsFinite at hfin ⊢
    rw [(f16Neg_fields a).2.1]
    exact hfin
  have hna := (f16NaN_finite_of a hfin).1
  have hia := (f16NaN_finite_of a hfin).2
  have hnn := (f16NaN_finite_of (f16Neg a) hfneg).1
  have hin := (f16NaN_finite_of (f16Neg a) hfneg).2
  unfold f16Sub f16Add
  simp [hna, hia, hnn, hin]
  rw [f16Scaled_neg a]
  have hsum : f16Scaled a + - f16Scaled a = 0 := by omega
  rw [hsum]
  unfold f16FromScaled
  rw [ite_eq_right (by decide : ¬ (0 : Int) < 0)]
  have hto : Int.toNat 0 = 0 := rfl
  rw [hto, f16FromScaledMag_zero 0]

theorem f16Mul_one_left (a : Nat) (hfin : f16IsFinite a) :
    f16Mul f16One a = f16Bits a := by
  have hnanOne : f16IsNanB f16One = false := by
    unfold f16IsNanB f16IsNan f16One f16Exp f16Frac f16Mag f16Bits
    decide
  have hinfOne : f16IsInfB f16One = false := by
    unfold f16IsInfB f16IsInf f16One f16Exp f16Frac f16Mag f16Bits
    decide
  have hzeroOne : f16IsZeroB f16One = false := by
    unfold f16IsZeroB f16IsZero f16One f16Exp f16Frac f16Mag f16Bits
    decide
  have hna := (f16NaN_finite_of a hfin).1
  have hia := (f16NaN_finite_of a hfin).2
  have hsignOne : f16Sign f16One = 0 := by
    unfold f16Sign f16One f16Bits
    decide
  have habsOne : f16AbsScaled f16One = f16ScaleDen := by
    unfold f16AbsScaled f16One f16ScaleDen f16Exp f16Frac f16Mag f16Bits
    decide
  have hslt : f16Sign a < 2 := by
    unfold f16Sign f16Bits
    have hb := Nat.mod_lt a (by decide : 0 < 65536)
    exact Nat.div_lt_of_lt_mul (by omega : a % 65536 < 32768 * 2)
  unfold f16Mul
  simp [hnanOne, hna, hinfOne, hia, hzeroOne]
  rw [hsignOne, Nat.zero_add]
  have hmod : f16Sign a % 2 = f16Sign a := Nat.mod_eq_of_lt hslt
  rw [hmod, habsOne, Nat.mul_comm f16ScaleDen (f16AbsScaled a)]
  rw [f16RoundDivEven_mul (f16AbsScaled a) f16ScaleDen (by decide : 0 < f16ScaleDen)]
  exact f16FromScaledMag_roundtrip a hfin

theorem f16Div_same_one (a : Nat) (hfin : f16IsFinite a) (hnz : ¬ f16IsZero a) :
    f16Div a a = f16One := by
  have hna := (f16NaN_finite_of a hfin).1
  have hia := (f16NaN_finite_of a hfin).2
  have hza : f16IsZeroB a = false := by
    unfold f16IsZeroB
    exact decide_eq_false hnz
  have habs_pos : 0 < f16AbsScaled a := by
    apply Nat.pos_of_ne_zero
    intro h0
    apply hnz
    apply (f16Scaled_zero_iff a hfin).mp
    unfold f16Scaled
    by_cases hs : f16Sign a = 1
    · rw [ite_eq_left hs, h0]
      exact Int.neg_zero
    · rw [ite_eq_right hs, h0]
      rfl
  have hsignzero : (f16Sign a + f16Sign a) % 2 = 0 := by
    have hslt : f16Sign a < 2 := by
      unfold f16Sign f16Bits
      have hb := Nat.mod_lt a (by decide : 0 < 65536)
      exact Nat.div_lt_of_lt_mul (by omega : a % 65536 < 32768 * 2)
    by_cases hs : f16Sign a = 0
    · rw [hs]
    · have hs1 : f16Sign a = 1 := by omega
      rw [hs1]
  have hone : f16FromScaledMag 0 f16ScaleDen = f16One := by
    unfold f16FromScaledMag f16FromMagBits f16FindExpK f16FindExpKAux
      f16RoundShiftEven f16ScaleDen f16One
    decide
  unfold f16Div
  simp [hna, hia, hza]
  rw [hsignzero]
  rw [f16RoundDivEven_mul f16ScaleDen (f16AbsScaled a) habs_pos]
  exact hone

theorem f16Sqrt_examples :
    f16Sqrt f16Zero = f16Zero ∧
    f16Sqrt f16NegZero = f16NegZero ∧
    f16Sqrt f16One = f16One ∧
    f16Sqrt 17408 = 16384 ∧
    f16Sqrt 13312 = 14336 ∧
    f16Sqrt f16Infinity = f16Infinity ∧
    f16Sqrt f16NegOne = f16Nan ∧
    f16Sqrt f16NegInfinity = f16Nan ∧
    f16Sqrt f16Nan = f16Nan := by
  unfold f16Sqrt f16RoundSqrtEven f16SqrtFloor f16SqrtFloorAux
    f16Zero f16NegZero f16One f16Infinity f16NegOne f16NegInfinity f16Nan
    f16IsNanB f16IsInfB f16IsZeroB f16IsNan f16IsInf f16IsZero f16Sign
    f16AbsScaled f16Exp f16Frac f16Mag f16Bits
    f16FromScaledMag f16FromMagBits f16FindExpK f16FindExpKAux f16RoundShiftEven
    f16ScaleDen
  decide

theorem f16Arithmetic_examples :
    f16Add f16One f16One = 16384 ∧
    f16Add f16One f16NegOne = f16Zero ∧
    f16Add f16Infinity f16Infinity = f16Infinity ∧
    f16Add f16Infinity f16NegInfinity = f16Nan ∧
    f16Sub 17408 16384 = 16384 ∧
    f16Mul 16384 16896 = 17920 ∧
    f16Mul f16Zero f16Infinity = f16Nan ∧
    f16Mul f16One f16NegOne = f16NegOne ∧
    f16Div 17920 16384 = 16896 ∧
    f16Div f16One 16384 = 14336 ∧
    f16Div f16One f16Zero = f16Infinity ∧
    f16Div f16NegOne f16Zero = f16NegInfinity ∧
    f16Div f16Zero f16Zero = f16Nan ∧
    f16Div f16Infinity f16Infinity = f16Nan ∧
    f16Div f16Zero f16One = f16Zero := by
  unfold f16Add f16Sub f16Mul f16Div f16SignedInf f16SignedZero
    f16RoundDivEven f16FromScaled f16FromScaledMag f16FromMagBits
    f16FindExpK f16FindExpKAux f16RoundShiftEven
    f16Scaled f16AbsScaled f16IsNanB f16IsInfB f16IsZeroB
    f16IsNan f16IsInf f16IsZero f16Sign f16Exp f16Frac f16Mag f16Bits
    f16Neg f16Zero f16One f16NegOne f16Infinity f16NegInfinity
    f16Nan f16ScaleDen
  decide

/-! ## Comparison, min/max and clamp (lines 245-287, 311) -/

def f16TotalKey (b : Nat) : Nat :=
  if f16IsNanB b then 65536
  else if f16Sign b = 1 then 65535 - f16Bits b
  else f16Bits b + 32768

def f16TotalCmp (a b : Nat) : Int :=
  if f16TotalKey a < f16TotalKey b then -1
  else if f16TotalKey b < f16TotalKey a then 1 else 0

theorem f16TotalKey_injective (a b : Nat)
    (ha : f16Bits a < 65536) (hb : f16Bits b < 65536)
    (hna : f16IsNanB a = false) (hnb : f16IsNanB b = false)
    (h : f16TotalKey a = f16TotalKey b) : f16Bits a = f16Bits b := by
  unfold f16TotalKey at h
  simp only [hna, hnb, Bool.false_eq_true, ↓reduceIte] at h
  have hsignlt : ∀ x : Nat, f16Bits x < 65536 → f16Sign x < 2 := by
    intro x hx
    unfold f16Sign
    exact Nat.div_lt_of_lt_mul (by omega : f16Bits x < 32768 * 2)
  have hage : ∀ x : Nat, f16Bits x < 65536 → f16Sign x = 1 → 32768 ≤ f16Bits x := by
    intro x hx hx1
    unfold f16Sign at hx1
    by_cases hlt : f16Bits x < 32768
    · have hz : f16Bits x / 32768 = 0 := Nat.div_eq_of_lt hlt
      rw [hz] at hx1
      omega
    · omega
  have halt : ∀ x : Nat, f16Bits x < 65536 → f16Sign x = 0 → f16Bits x < 32768 := by
    intro x hx hx0
    unfold f16Sign at hx0
    by_cases hlt : f16Bits x < 32768
    · exact hlt
    · have hpos : 0 < f16Bits x / 32768 :=
        Nat.div_pos (by omega : 32768 ≤ f16Bits x) (by decide : 0 < 32768)
      omega
  by_cases h1 : f16Sign a = 1 <;> by_cases h2 : f16Sign b = 1
  · rw [ite_eq_left h1, ite_eq_left h2] at h
    have hga := hage a ha h1
    have hgb := hage b hb h2
    omega
  · rw [ite_eq_left h1, ite_eq_right h2] at h
    have hga := hage a ha h1
    have h0b : f16Sign b = 0 := by have := hsignlt b hb; omega
    have hlb := halt b hb h0b
    omega
  · rw [ite_eq_right h1, ite_eq_left h2] at h
    have h0a : f16Sign a = 0 := by have := hsignlt a ha; omega
    have hla := halt a ha h0a
    have hgb := hage b hb h2
    omega
  · rw [ite_eq_right h1, ite_eq_right h2] at h
    omega

theorem f16TotalCmp_lt_iff (a b : Nat) :
    f16TotalCmp a b = -1 ↔ f16TotalKey a < f16TotalKey b := by
  unfold f16TotalCmp
  by_cases h1 : f16TotalKey a < f16TotalKey b
  · rw [ite_eq_left h1]
    exact ⟨fun _ => h1, fun _ => rfl⟩
  · rw [ite_eq_right h1]
    by_cases h2 : f16TotalKey b < f16TotalKey a
    · rw [ite_eq_left h2]
      constructor
      · intro h; omega
      · intro hlt; exact absurd hlt h1
    · rw [ite_eq_right h2]
      constructor
      · intro h; omega
      · intro hlt; exact absurd hlt h1

theorem f16TotalCmp_eq_zero_iff (a b : Nat)
    (ha : f16Bits a < 65536) (hb : f16Bits b < 65536)
    (hna : f16IsNanB a = false) (hnb : f16IsNanB b = false) :
    f16TotalCmp a b = 0 ↔ f16Bits a = f16Bits b := by
  constructor
  · intro h0
    unfold f16TotalCmp at h0
    by_cases h1 : f16TotalKey a < f16TotalKey b
    · rw [ite_eq_left h1] at h0
      omega
    · rw [ite_eq_right h1] at h0
      by_cases h2 : f16TotalKey b < f16TotalKey a
      · rw [ite_eq_left h2] at h0
        omega
      · rw [ite_eq_right h2] at h0
        have hkey : f16TotalKey a = f16TotalKey b := by omega
        exact f16TotalKey_injective a b ha hb hna hnb hkey
  · intro hbits
    unfold f16TotalCmp
    have hsigneq : f16Sign a = f16Sign b := by
      unfold f16Sign
      rw [hbits]
    have hkey : f16TotalKey a = f16TotalKey b := by
      unfold f16TotalKey
      simp only [hna, hnb, Bool.false_eq_true, ↓reduceIte]
      rw [hsigneq, hbits]
    rw [hkey]
    have hnlt : ¬ f16TotalKey b < f16TotalKey b := by omega
    rw [ite_eq_right hnlt, ite_eq_right hnlt]

theorem f16TotalCmp_antisym (a b : Nat) :
    f16TotalCmp a b = - f16TotalCmp b a := by
  unfold f16TotalCmp
  by_cases h1 : f16TotalKey a < f16TotalKey b
  · have h2 : ¬ f16TotalKey b < f16TotalKey a := by omega
    rw [ite_eq_left h1, ite_eq_right h2, ite_eq_left h1]
  · by_cases h2 : f16TotalKey b < f16TotalKey a
    · have h1' : ¬ f16TotalKey a < f16TotalKey b := h1
      rw [ite_eq_right h1', ite_eq_left h2, ite_eq_right h1']
      omega
    · rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right h1, ite_eq_right h2]
      omega

theorem f16TotalOrder_examples :
    f16TotalKey 65024 = f16TotalKey 32256 ∧
    f16TotalKey 64512 < f16TotalKey 64511 ∧
    f16TotalKey 64511 < f16TotalKey 48128 ∧
    f16TotalKey 48128 < f16TotalKey 32768 ∧
    f16TotalKey 32768 < f16TotalKey 0 ∧
    f16TotalKey 0 < f16TotalKey 15360 ∧
    f16TotalKey 15360 < f16TotalKey 31743 ∧
    f16TotalKey 31743 < f16TotalKey 31744 ∧
    f16TotalKey 31744 < f16TotalKey 32256 := by
  unfold f16TotalKey f16IsNanB f16IsNan f16Sign f16Exp f16Frac f16Mag f16Bits
  decide

def f16NumericKey (b : Nat) : Nat :=
  if f16Sign b = 1 then 65536 - f16Bits b else f16Bits b + 32768

def f16Lt (a b : Nat) : Bool :=
  if f16IsNanB a || f16IsNanB b then false
  else decide (f16NumericKey a < f16NumericKey b)

def f16Le (a b : Nat) : Bool :=
  if f16IsNanB a || f16IsNanB b then false
  else decide (f16NumericKey a ≤ f16NumericKey b)

def f16Min (a b : Nat) : Nat :=
  if f16IsNanB a then b
  else if f16IsNanB b then a
  else if f16Le a b then a else b

def f16Max (a b : Nat) : Nat :=
  if f16IsNanB a then b
  else if f16IsNanB b then a
  else if f16Le b a then a else b

def f16Minimum (a b : Nat) : Nat :=
  if f16IsNanB a then a
  else if f16IsNanB b then b
  else if f16Lt a b then a else b

def f16Maximum (a b : Nat) : Nat :=
  if f16IsNanB a then a
  else if f16IsNanB b then b
  else if f16Lt b a then a else b

def f16Clamp (v lo hi : Nat) : Nat :=
  if f16Lt v lo then lo
  else if f16Lt hi v then hi else v

def f16ClampMagnitude (v lo hi : Nat) : Nat :=
  f16Clamp v (f16Mag lo) (f16Mag hi)

theorem f16MinMax_nan_ignore (a : Nat) (hna : f16IsNanB a = false) :
    (f16Min f16Nan a = a ∧ f16Min a f16Nan = a) ∧
    (f16Max f16Nan a = a ∧ f16Max a f16Nan = a) := by
  have hnan : f16IsNanB f16Nan = true := by
    unfold f16IsNanB f16IsNan f16Nan f16Exp f16Frac f16Mag f16Bits
    decide
  unfold f16Min f16Max
  simp [hnan, hna]

theorem f16MinimumMaximum_nan (a b : Nat) :
    (f16IsNanB a = true → f16Minimum a b = a ∧ f16Maximum a b = a) ∧
    (f16IsNanB a = false → f16IsNanB b = true →
      f16Minimum a b = b ∧ f16Maximum a b = b) := by
  constructor
  · intro ha
    unfold f16Minimum f16Maximum
    simp [ha]
  · intro ha hb
    unfold f16Minimum f16Maximum
    simp [ha, hb]

theorem f16MinMax_bounds (a b : Nat) (hna : f16IsNanB a = false)
    (hnb : f16IsNanB b = false) :
    (f16Le (f16Min a b) a = true ∧ f16Le (f16Min a b) b = true) ∧
    (f16Le a (f16Max a b) = true ∧ f16Le b (f16Max a b) = true) := by
  have hleAB : f16Le a b = decide (f16NumericKey a ≤ f16NumericKey b) := by
    unfold f16Le
    rw [show (f16IsNanB a || f16IsNanB b) = false by simp [hna, hnb]]
    rw [ite_eq_right (by decide : ¬ false = true)]
  have hleBA : f16Le b a = decide (f16NumericKey b ≤ f16NumericKey a) := by
    unfold f16Le
    rw [show (f16IsNanB b || f16IsNanB a) = false by simp [hnb, hna]]
    rw [ite_eq_right (by decide : ¬ false = true)]
  have hrefl : ∀ x : Nat, f16IsNanB x = false → f16Le x x = true := by
    intro x hx
    unfold f16Le
    rw [show (f16IsNanB x || f16IsNanB x) = false by simp [hx]]
    rw [ite_eq_right (by decide : ¬ false = true)]
    exact decide_eq_true (Nat.le_refl (f16NumericKey x))
  have hmin : f16Min a b = if f16Le a b = true then a else b := by
    unfold f16Min
    simp [hna, hnb]
  have hmax : f16Max a b = if f16Le b a = true then a else b := by
    unfold f16Max
    simp [hna, hnb]
  constructor
  · rw [hmin]
    by_cases h : f16NumericKey a ≤ f16NumericKey b
    · rw [show f16Le a b = true from by rw [hleAB]; exact decide_eq_true h]
      rw [ite_eq_left (by decide : (true:Bool) = true)]
      constructor
      · exact hrefl a hna
      · rw [hleAB]
        exact decide_eq_true h
    · have hlt : f16NumericKey b < f16NumericKey a := by omega
      rw [show f16Le a b = false from by rw [hleAB]; exact decide_eq_false h]
      rw [ite_eq_right (by decide : ¬ false = true)]
      constructor
      · rw [hleBA]
        exact decide_eq_true (Nat.le_of_lt hlt)
      · exact hrefl b hnb
  · rw [hmax]
    by_cases h : f16NumericKey b ≤ f16NumericKey a
    · rw [show f16Le b a = true from by rw [hleBA]; exact decide_eq_true h]
      rw [ite_eq_left (by decide : (true:Bool) = true)]
      constructor
      · exact hrefl a hna
      · rw [hleBA]
        exact decide_eq_true h
    · have hlt : f16NumericKey a < f16NumericKey b := by omega
      rw [show f16Le b a = false from by rw [hleBA]; exact decide_eq_false h]
      rw [ite_eq_right (by decide : ¬ false = true)]
      constructor
      · rw [hleAB]
        exact decide_eq_true (Nat.le_of_lt hlt)
      · exact hrefl b hnb

theorem f16Clamp_laws (v lo hi : Nat) :
    (f16Lt v lo = true → f16Clamp v lo hi = lo) ∧
    (f16Lt v lo = false → f16Lt hi v = true → f16Clamp v lo hi = hi) ∧
    (f16Lt v lo = false → f16Lt hi v = false → f16Clamp v lo hi = v) ∧
    f16Clamp v v v = v := by
  have hself : f16Lt v v = false := by
    unfold f16Lt
    by_cases hn : (f16IsNanB v || f16IsNanB v) = true
    · rw [ite_eq_left hn]
    · rw [ite_eq_right hn]
      exact decide_eq_false (Nat.lt_irrefl (f16NumericKey v))
  constructor
  · intro h1
    unfold f16Clamp
    rw [ite_eq_left h1]
  · constructor
    · intro h1 h2
      unfold f16Clamp
      rw [ite_eq_right (by simp [h1])]
      rw [ite_eq_left h2]
    · constructor
      · intro h1 h2
        unfold f16Clamp
        rw [ite_eq_right (by simp [h1])]
        rw [ite_eq_right (by simp [h2])]
      · unfold f16Clamp
        rw [ite_eq_right (by simp [hself])]
        rw [ite_eq_right (by simp [hself])]

theorem f16MinMaxClamp_examples :
    f16Min f16One 16384 = f16One ∧
    f16Max f16One 16384 = 16384 ∧
    f16Min f16Nan f16One = f16One ∧
    f16Max f16One f16Nan = f16One ∧
    f16Minimum f16Nan f16One = f16Nan ∧
    f16Maximum f16One f16Nan = f16Nan ∧
    f16Min 32768 0 = 32768 ∧
    f16Clamp f16Zero f16One 17408 = f16One ∧
    f16Clamp 17920 f16One 17408 = 17408 ∧
    f16Clamp 16384 f16One 17408 = 16384 ∧
    f16Clamp f16One f16One 17408 = f16One := by
  unfold f16Min f16Max f16Minimum f16Maximum f16Clamp
    f16Lt f16Le f16NumericKey f16IsNanB f16IsNan
    f16Sign f16Exp f16Frac f16Mag f16Bits
    f16Zero f16One f16Nan
  decide

end XDesign.Stdlib.F16More
