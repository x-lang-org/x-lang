/-
  XDesign.Stdlib.MathFloat
  -------------------------
  Lean model and machine-checked contracts for the pure-X floating-point
  kernel in `stdlib/core/math/math.x`:

  * unsigned round-to-nearest-even integer shift
    (`math_internal_round_shift_right`, `math.x:2979`),
  * IEEE-754 binary32 / binary64 bit-pattern field decomposition and
    encoding (`math_f32_bits_from_float`, `math_f32_from_bits`,
    `math_to_bits`, `math_from_bits`),
  * rounding-mode models (`math_trunc`, `math_floor`, `math_ceil`,
    `math_round`, `math_roundeven`),
  * Dekker/Veltkamp split terms of `math_internal_two_prod`,
  * bounded-chunk scaling model of `math_ldexp`/`math_frexp`
    (`math_internal_pow2`).

  Model conventions
  * X `integer` is signed 64-bit; non-negative bit patterns are modelled
    as `Nat` (canonical `0 <= bits < 2^32` for binary32, `0 <= bits < 2^64`
    for binary64).  Negative source constants are represented by their
    unsigned magnitude; the sign bit is handled separately.
  * Binary64 / binary32 values are not modelled inside Lean's `Float`;
    the bit-level encodings above are the verified surface.  Arithmetic
    identities are stated on the integer significand / truncation models.
  * No Mathlib: proofs use only Lean core tactics (`omega`, `simp`, `rw`,
    `decide` on concrete instances, `grind`).
-/
import Init

namespace XDesign.Stdlib.MathFloat

/-! ## 1. Unrounded-to-nearest-even integer right shift (`math_internal_round_shift_right`) -/

/-- Model of `math_internal_round_shift_right` (`math.x:2979`) on
non-negative integers.  For `shift = 0` the source's `shift <= 0` branch
returns `m << 0 = m`; for `shift >= 64` the 64-bit source returns `0`
for every non-negative `m < 2^63` (see `roundShiftRight_ge_64`). -/
def roundShiftRight (m shift : Nat) : Nat :=
  if shift = 0 then m
  else
    let q := m / 2 ^ shift
    let rem := m % 2 ^ shift
    let half := 2 ^ (shift - 1)
    if rem > half then q + 1
    else if rem = half then (if q % 2 = 1 then q + 1 else q)
    else q

/-- Bit-operation transcription of the source's `>>`, `&`, `<<` expressions
on non-negative naturals. -/
def roundShiftRightBits (m shift : Nat) : Nat :=
  if shift = 0 then m
  else
    let q := m >>> shift
    let mask := (1 <<< shift) - 1
    let rem := m &&& mask
    let half := 1 <<< (shift - 1)
    if rem > half then q + 1
    else if rem = half then (if q % 2 = 1 then q + 1 else q)
    else q

theorem mul_add_div_lt {a b c : Nat} (hb : 0 < b) (hc : c < b) : (a * b + c) / b = a := by
  rw [Nat.add_comm, Nat.add_mul_div_right c a hb, Nat.div_eq_of_lt hc, Nat.zero_add]

theorem add_mul_div_lt {a b c : Nat} (hb : 0 < b) (hc : c < b) : (c + a * b) / b = a := by
  rw [Nat.add_comm, mul_add_div_lt hb hc]

theorem roundShiftRight_zero_shift (m : Nat) : roundShiftRight m 0 = m := by
  unfold roundShiftRight
  simp

theorem roundShiftRightBits_eq (m shift : Nat) :
    roundShiftRightBits m shift = roundShiftRight m shift := by
  unfold roundShiftRightBits roundShiftRight
  by_cases h0 : shift = 0
  · simp [h0]
  · simp only [h0, ↓reduceIte]
    rw [Nat.shiftRight_eq_div_pow, Nat.shiftLeft_eq, Nat.shiftLeft_eq]
    have hmask : m &&& (1 * 2 ^ shift - 1) = m % 2 ^ shift := by
      rw [Nat.one_mul, Nat.and_two_pow_sub_one_eq_mod]
    rw [hmask]
    simp only [Nat.one_mul]

theorem roundShiftRight_formula (m shift : Nat) (hs : 1 ≤ shift) :
    roundShiftRight m shift =
      (m + 2 ^ (shift - 1) - 1 + (m / 2 ^ shift) % 2) / 2 ^ shift := by
  unfold roundShiftRight
  have h0 : ¬ shift = 0 := by omega
  rw [if_neg h0]
  simp only []
  have hpos : 0 < 2 ^ shift := Nat.two_pow_pos shift
  have hpow : 2 ^ (shift - 1) * 2 = 2 ^ shift := by
    rw [← Nat.pow_succ]; congr 1; omega
  have hdm' : (m / 2 ^ shift) * 2 ^ shift + m % 2 ^ shift = m := by
    rw [Nat.mul_comm]; exact Nat.div_add_mod m (2 ^ shift)
  have hrlt : m % 2 ^ shift < 2 ^ shift := Nat.mod_lt m hpos
  have hpow_gt1 : 1 < 2 ^ shift := by
    have h := Nat.pow_lt_pow_right (a := 2) (by decide) hs
    simpa using h
  have hmod2 : (m / 2 ^ shift) % 2 < 2 := Nat.mod_lt _ (by decide)
  by_cases hgt : m % 2 ^ shift > 2 ^ (shift - 1)
  · rw [if_pos hgt]
    have hrec : m % 2 ^ shift + 2 ^ (shift - 1) - 1 + (m / 2 ^ shift) % 2 - 2 ^ shift < 2 ^ shift := by omega
    have hsum : m + 2 ^ (shift - 1) - 1 + (m / 2 ^ shift) % 2 =
        (m / 2 ^ shift + 1) * 2 ^ shift +
          (m % 2 ^ shift + 2 ^ (shift - 1) - 1 + (m / 2 ^ shift) % 2 - 2 ^ shift) := by
      have h1 : (m / 2 ^ shift + 1) * 2 ^ shift =
          (m / 2 ^ shift) * 2 ^ shift + 2 ^ shift := by rw [Nat.add_mul, Nat.one_mul]
      omega
    rw [hsum, mul_add_div_lt hpos hrec]
  · rw [if_neg hgt]
    by_cases heq : m % 2 ^ shift = 2 ^ (shift - 1)
    · rw [if_pos heq]
      by_cases hodd : (m / 2 ^ shift) % 2 = 1
      · rw [if_pos hodd]
        have hsum : m + 2 ^ (shift - 1) - 1 + (m / 2 ^ shift) % 2 =
            (m / 2 ^ shift + 1) * 2 ^ shift := by
          have h1 : (m / 2 ^ shift + 1) * 2 ^ shift =
              (m / 2 ^ shift) * 2 ^ shift + 2 ^ shift := by rw [Nat.add_mul, Nat.one_mul]
          omega
        rw [hsum, Nat.mul_comm ((_ : Nat)), Nat.mul_div_right _ hpos]
      · rw [if_neg hodd]
        have hsum : m + 2 ^ (shift - 1) - 1 + (m / 2 ^ shift) % 2 =
            (m / 2 ^ shift) * 2 ^ shift + (2 ^ shift - 1) := by omega
        rw [hsum, mul_add_div_lt hpos (by omega)]
    · rw [if_neg heq]
      have hlt : m % 2 ^ shift < 2 ^ (shift - 1) := by omega
      have hsum : m + 2 ^ (shift - 1) - 1 + (m / 2 ^ shift) % 2 =
          (m / 2 ^ shift) * 2 ^ shift +
            (m % 2 ^ shift + 2 ^ (shift - 1) - 1 + (m / 2 ^ shift) % 2) := by omega
      have hrec : m % 2 ^ shift + 2 ^ (shift - 1) - 1 + (m / 2 ^ shift) % 2 < 2 ^ shift := by omega
      rw [hsum, mul_add_div_lt hpos hrec]

theorem roundShiftRight_lt_half (m shift : Nat) (hs : 1 ≤ shift)
    (h : m % 2 ^ shift < 2 ^ (shift - 1)) :
    roundShiftRight m shift = m / 2 ^ shift := by
  unfold roundShiftRight
  have h0 : ¬ shift = 0 := by omega
  rw [if_neg h0]
  simp only []
  have hgt : ¬ m % 2 ^ shift > 2 ^ (shift - 1) := by omega
  have hne : m % 2 ^ shift ≠ 2 ^ (shift - 1) := by omega
  rw [if_neg hgt, if_neg hne]

theorem roundShiftRight_gt_half (m shift : Nat) (hs : 1 ≤ shift)
    (h : 2 ^ (shift - 1) < m % 2 ^ shift) :
    roundShiftRight m shift = m / 2 ^ shift + 1 := by
  unfold roundShiftRight
  have h0 : ¬ shift = 0 := by omega
  rw [if_neg h0]
  simp only []
  rw [if_pos h]

theorem roundShiftRight_eq_half (m shift : Nat) (hs : 1 ≤ shift)
    (h : m % 2 ^ shift = 2 ^ (shift - 1)) :
    roundShiftRight m shift =
      (if (m / 2 ^ shift) % 2 = 1 then m / 2 ^ shift + 1 else m / 2 ^ shift) := by
  unfold roundShiftRight
  have h0 : ¬ shift = 0 := by omega
  rw [if_neg h0]
  simp only []
  have hgt : ¬ m % 2 ^ shift > 2 ^ (shift - 1) := by omega
  rw [if_neg hgt, if_pos h]

theorem roundShiftRight_bounds (m shift : Nat) (hs : 1 ≤ shift) :
    m / 2 ^ shift ≤ roundShiftRight m shift ∧
    roundShiftRight m shift ≤ m / 2 ^ shift + 1 := by
  unfold roundShiftRight
  have h0 : ¬ shift = 0 := by omega
  rw [if_neg h0]
  simp only []
  by_cases hgt : m % 2 ^ shift > 2 ^ (shift - 1)
  · rw [if_pos hgt]; omega
  · rw [if_neg hgt]
    by_cases heq : m % 2 ^ shift = 2 ^ (shift - 1)
    · rw [if_pos heq]
      split <;> omega
    · rw [if_neg heq]; omega

theorem roundShiftRight_ge_half_add_div (m shift : Nat) (hs : 1 ≤ shift) :
    roundShiftRight m shift ≤ (m + 2 ^ (shift - 1)) / 2 ^ shift := by
  unfold roundShiftRight
  have h0 : ¬ shift = 0 := by omega
  rw [if_neg h0]
  simp only []
  have hpos : 0 < 2 ^ shift := Nat.two_pow_pos shift
  have hpow : 2 ^ (shift - 1) * 2 = 2 ^ shift := by
    rw [← Nat.pow_succ]; congr 1; omega
  have hdm : (m / 2 ^ shift) * 2 ^ shift + m % 2 ^ shift = m := by
    rw [Nat.mul_comm]; exact Nat.div_add_mod m (2 ^ shift)
  have hrlt : m % 2 ^ shift < 2 ^ shift := Nat.mod_lt m hpos
  by_cases hgt : m % 2 ^ shift > 2 ^ (shift - 1)
  · rw [if_pos hgt]
    have hsum : m + 2 ^ (shift - 1) =
        (m / 2 ^ shift + 1) * 2 ^ shift + (m % 2 ^ shift + 2 ^ (shift - 1) - 2 ^ shift) := by
      have h1 : (m / 2 ^ shift + 1) * 2 ^ shift =
          (m / 2 ^ shift) * 2 ^ shift + 2 ^ shift := by rw [Nat.add_mul, Nat.one_mul]
      omega
    have hrec : m % 2 ^ shift + 2 ^ (shift - 1) - 2 ^ shift < 2 ^ shift := by omega
    rw [hsum, mul_add_div_lt hpos hrec]; exact Nat.le_refl _
  · rw [if_neg hgt]
    by_cases heq : m % 2 ^ shift = 2 ^ (shift - 1)
    · rw [if_pos heq]
      have hsum : m + 2 ^ (shift - 1) = (m / 2 ^ shift + 1) * 2 ^ shift := by
        have h1 : (m / 2 ^ shift + 1) * 2 ^ shift =
            (m / 2 ^ shift) * 2 ^ shift + 2 ^ shift := by rw [Nat.add_mul, Nat.one_mul]
        omega
      rw [hsum, Nat.mul_comm ((_ : Nat)), Nat.mul_div_right _ hpos]
      by_cases hodd : (m / 2 ^ shift) % 2 = 1
      · rw [if_pos hodd]; omega
      · rw [if_neg hodd]; omega
    · rw [if_neg heq]
      have hlt : m % 2 ^ shift < 2 ^ (shift - 1) := by omega
      have hsum : m + 2 ^ (shift - 1) =
          (m / 2 ^ shift) * 2 ^ shift + (m % 2 ^ shift + 2 ^ (shift - 1)) := by omega
      have hrec : m % 2 ^ shift + 2 ^ (shift - 1) < 2 ^ shift := by omega
      rw [hsum, mul_add_div_lt hpos hrec]; omega

theorem roundShiftRight_tie_result_even (m shift : Nat) (hs : 1 ≤ shift)
    (h : m % 2 ^ shift = 2 ^ (shift - 1)) :
    roundShiftRight m shift % 2 = 0 := by
  rw [roundShiftRight_eq_half m shift hs h]
  by_cases hodd : (m / 2 ^ shift) % 2 = 1
  · rw [if_pos hodd]
    have hmod : m / 2 ^ shift % 2 = 1 := hodd
    rw [Nat.add_mod, hmod]
  · rw [if_neg hodd]
    exact (Nat.mod_two_eq_zero_or_one (m / 2 ^ shift)).resolve_right hodd

theorem roundShiftRight_reconstruct_high (m shift : Nat) (hs : 1 ≤ shift)
    (h : m % 2 ^ shift = 2 ^ (shift - 1)) :
    roundShiftRight m shift = m / 2 ^ shift ∨
      roundShiftRight m shift = m / 2 ^ shift + 1 := by
  rw [roundShiftRight_eq_half m shift hs h]
  by_cases hodd : (m / 2 ^ shift) % 2 = 1
  · rw [if_pos hodd]; exact Or.inr rfl
  · rw [if_neg hodd]; exact Or.inl rfl

theorem roundShiftRight_shift_one (m : Nat) :
    roundShiftRight m 1 =
      (if m % 2 = 1 ∧ (m / 2) % 2 = 1 then m / 2 + 1 else m / 2) := by
  have hs : 1 ≤ 1 := by decide
  rw [roundShiftRight, if_neg (by decide)]
  simp only []
  have hpow : 2 ^ (1 - 1) = 1 := by decide
  have hmask : 2 ^ 1 = 2 := by decide
  rw [hpow, hmask]
  by_cases hgt : m % 2 > 1
  · have hle : m % 2 < 2 := Nat.mod_lt m (by decide)
    omega
  · rw [if_neg hgt]
    by_cases heq : m % 2 = 1
    · rw [if_pos heq]
      by_cases hodd : (m / 2) % 2 = 1
      · simp [hodd, heq]
      · simp [hodd, heq]
    · have hmod : m % 2 = 0 := by omega
      simp [heq, hmod]

theorem roundShiftRight_dist_le_half (m shift : Nat) (hs : 1 ≤ shift) :
    roundShiftRight m shift * 2 ^ shift ≤ m + 2 ^ (shift - 1) ∧
    m ≤ roundShiftRight m shift * 2 ^ shift + 2 ^ (shift - 1) := by
  unfold roundShiftRight
  have h0 : ¬ shift = 0 := by omega
  rw [if_neg h0]
  simp only []
  have hpos : 0 < 2 ^ shift := Nat.two_pow_pos shift
  have hpow : 2 ^ (shift - 1) * 2 = 2 ^ shift := by
    rw [← Nat.pow_succ]; congr 1; omega
  have hdm : (m / 2 ^ shift) * 2 ^ shift + m % 2 ^ shift = m := by
    rw [Nat.mul_comm]; exact Nat.div_add_mod m (2 ^ shift)
  have hrlt : m % 2 ^ shift < 2 ^ shift := Nat.mod_lt m hpos
  have hhalf_le : 2 ^ (shift - 1) ≤ 2 ^ shift := by omega
  by_cases hgt : m % 2 ^ shift > 2 ^ (shift - 1)
  · rw [if_pos hgt]
    have h1 : (m / 2 ^ shift + 1) * 2 ^ shift =
        (m / 2 ^ shift) * 2 ^ shift + 2 ^ shift := by rw [Nat.add_mul, Nat.one_mul]
    constructor <;> omega
  · rw [if_neg hgt]
    by_cases heq : m % 2 ^ shift = 2 ^ (shift - 1)
    · rw [if_pos heq]
      by_cases hodd : (m / 2 ^ shift) % 2 = 1
      · rw [if_pos hodd]
        have h1 : (m / 2 ^ shift + 1) * 2 ^ shift =
            (m / 2 ^ shift) * 2 ^ shift + 2 ^ shift := by rw [Nat.add_mul, Nat.one_mul]
        constructor <;> omega
      · rw [if_neg hodd]
        constructor <;> omega
    · rw [if_neg heq]
      have hlt : m % 2 ^ shift < 2 ^ (shift - 1) := by omega
      constructor <;> omega

theorem roundShiftRight_eq_half_up_of_ne_tie (m shift : Nat) (hs : 1 ≤ shift)
    (hne : m % 2 ^ shift ≠ 2 ^ (shift - 1)) :
    roundShiftRight m shift = (m + 2 ^ (shift - 1)) / 2 ^ shift := by
  unfold roundShiftRight
  have h0 : ¬ shift = 0 := by omega
  rw [if_neg h0]
  simp only []
  have hpos : 0 < 2 ^ shift := Nat.two_pow_pos shift
  have hpow : 2 ^ (shift - 1) * 2 = 2 ^ shift := by
    rw [← Nat.pow_succ]; congr 1; omega
  have hdm : (m / 2 ^ shift) * 2 ^ shift + m % 2 ^ shift = m := by
    rw [Nat.mul_comm]; exact Nat.div_add_mod m (2 ^ shift)
  have hrlt : m % 2 ^ shift < 2 ^ shift := Nat.mod_lt m hpos
  by_cases hgt : m % 2 ^ shift > 2 ^ (shift - 1)
  · rw [if_pos hgt]
    have hsum : m + 2 ^ (shift - 1) =
        (m / 2 ^ shift + 1) * 2 ^ shift + (m % 2 ^ shift + 2 ^ (shift - 1) - 2 ^ shift) := by
      have h1 : (m / 2 ^ shift + 1) * 2 ^ shift =
          (m / 2 ^ shift) * 2 ^ shift + 2 ^ shift := by rw [Nat.add_mul, Nat.one_mul]
      omega
    have hrec : m % 2 ^ shift + 2 ^ (shift - 1) - 2 ^ shift < 2 ^ shift := by omega
    rw [hsum, mul_add_div_lt hpos hrec]
  · rw [if_neg hgt]
    have hne2 : ¬ m % 2 ^ shift = 2 ^ (shift - 1) := hne
    rw [if_neg hne2]
    have hlt : m % 2 ^ shift < 2 ^ (shift - 1) := by omega
    have hsum : m + 2 ^ (shift - 1) =
        (m / 2 ^ shift) * 2 ^ shift + (m % 2 ^ shift + 2 ^ (shift - 1)) := by omega
    have hrec : m % 2 ^ shift + 2 ^ (shift - 1) < 2 ^ shift := by omega
    rw [hsum, mul_add_div_lt hpos hrec]

theorem roundShiftRight_tie_even_half_up (m shift : Nat) (hs : 1 ≤ shift)
    (heq : m % 2 ^ shift = 2 ^ (shift - 1))
    (heven : (m / 2 ^ shift) % 2 = 0) :
    (m + 2 ^ (shift - 1)) / 2 ^ shift = roundShiftRight m shift + 1 := by
  have hpos : 0 < 2 ^ shift := Nat.two_pow_pos shift
  have hpow : 2 ^ (shift - 1) * 2 = 2 ^ shift := by
    rw [← Nat.pow_succ]; congr 1; omega
  have hdm : (m / 2 ^ shift) * 2 ^ shift + m % 2 ^ shift = m := by
    rw [Nat.mul_comm]; exact Nat.div_add_mod m (2 ^ shift)
  have hsum : m + 2 ^ (shift - 1) = (m / 2 ^ shift + 1) * 2 ^ shift := by
    have h1 : (m / 2 ^ shift + 1) * 2 ^ shift =
        (m / 2 ^ shift) * 2 ^ shift + 2 ^ shift := by rw [Nat.add_mul, Nat.one_mul]
    omega
  rw [roundShiftRight_eq_half m shift hs heq]
  rw [if_neg (by omega)]
  rw [hsum, Nat.mul_comm ((_ : Nat)), Nat.mul_div_right _ hpos]

theorem roundShiftRight_tie_odd_half_up (m shift : Nat) (hs : 1 ≤ shift)
    (heq : m % 2 ^ shift = 2 ^ (shift - 1))
    (hodd : (m / 2 ^ shift) % 2 = 1) :
    roundShiftRight m shift = (m + 2 ^ (shift - 1)) / 2 ^ shift := by
  have hpos : 0 < 2 ^ shift := Nat.two_pow_pos shift
  have hpow : 2 ^ (shift - 1) * 2 = 2 ^ shift := by
    rw [← Nat.pow_succ]; congr 1; omega
  have hdm : (m / 2 ^ shift) * 2 ^ shift + m % 2 ^ shift = m := by
    rw [Nat.mul_comm]; exact Nat.div_add_mod m (2 ^ shift)
  have hsum : m + 2 ^ (shift - 1) = (m / 2 ^ shift + 1) * 2 ^ shift := by
    have h1 : (m / 2 ^ shift + 1) * 2 ^ shift =
        (m / 2 ^ shift) * 2 ^ shift + 2 ^ shift := by rw [Nat.add_mul, Nat.one_mul]
    omega
  rw [roundShiftRight_eq_half m shift hs heq, if_pos hodd]
  rw [hsum, Nat.mul_comm ((_ : Nat)), Nat.mul_div_right _ hpos]

theorem roundShiftRight_mul_pow2 (m shift : Nat) (hs : 1 ≤ shift) :
    roundShiftRight (m * 2 ^ shift) shift = m := by
  unfold roundShiftRight
  have h0 : ¬ shift = 0 := by omega
  rw [if_neg h0]
  simp only []
  have hpos : 0 < 2 ^ shift := Nat.two_pow_pos shift
  have hdiv : (m * 2 ^ shift) / 2 ^ shift = m := by
    rw [Nat.mul_comm]; exact Nat.mul_div_right m hpos
  have hmod : (m * 2 ^ shift) % 2 ^ shift = 0 := by
    rw [Nat.mul_comm]; exact Nat.mul_mod_right (2 ^ shift) m
  rw [hdiv, hmod]
  have hgt : ¬ (0 > 2 ^ (shift - 1)) := by
    have := Nat.two_pow_pos (shift - 1); omega
  rw [if_neg hgt]
  have hne : ¬ (0 = 2 ^ (shift - 1)) := by have := Nat.two_pow_pos (shift - 1); omega
  rw [if_neg hne]

theorem roundShiftRight_ge_64 (m shift : Nat) (hs : 64 ≤ shift) (hm : m < 2 ^ 63) :
    roundShiftRight m shift = 0 := by
  have h1 : 1 ≤ shift := by omega
  have hhalf : 2 ^ 63 ≤ 2 ^ (shift - 1) := by
    apply Nat.pow_le_pow_right (by decide)
    omega
  have hpos : 0 < 2 ^ shift := Nat.two_pow_pos shift
  have hq : m / 2 ^ shift = 0 := by
    apply Nat.div_eq_of_lt
    have hle : 2 ^ 64 ≤ 2 ^ shift := Nat.pow_le_pow_right (by decide) (by omega)
    have hbig : 2 ^ 63 < 2 ^ 64 := Nat.pow_lt_pow_right (by decide) (by decide)
    have hpow64 : 2 ^ 64 = 18446744073709551616 := by decide
    omega
  have hlt : m % 2 ^ shift < 2 ^ (shift - 1) := by
    have hmod : m % 2 ^ shift ≤ m := Nat.mod_le m _
    omega
  rw [roundShiftRight_lt_half m shift h1 hlt, hq]

theorem roundShiftRight_examples :
    roundShiftRight 0 0 = 0 ∧ roundShiftRight 7 0 = 7 ∧
    roundShiftRight 2 1 = 1 ∧ roundShiftRight 3 1 = 2 ∧
    roundShiftRight 5 1 = 2 ∧ roundShiftRight 7 1 = 4 ∧
    roundShiftRight 5 2 = 1 ∧ roundShiftRight 6 2 = 2 ∧
    roundShiftRight 7 2 = 2 ∧ roundShiftRight 10 2 = 2 ∧
    roundShiftRight 11 2 = 3 ∧ roundShiftRight 16777219 1 = 8388610 ∧
    roundShiftRight (2 ^ 52) 29 = 8388608 := by
  decide

theorem div_mul_add {k X D : Nat} (hX : X < D) (hD : 0 < D) : (k * D + X) / D = k := by
  rw [Nat.add_comm, Nat.add_mul_div_right _ _ hD, Nat.div_eq_of_lt hX, Nat.zero_add]

theorem mod_mul_add {k X D : Nat} (hX : X < D) : (k * D + X) % D = X := by
  rw [Nat.add_comm, Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt hX]

def f32SignBit (bits : Nat) : Nat := bits / 2 ^ 31
def f32ExpField (bits : Nat) : Nat := (bits / 2 ^ 23) % 256
def f32Frac (bits : Nat) : Nat := bits % 2 ^ 23
def f32Encode (sign exp frac : Nat) : Nat := (sign * 256 + exp) * 2 ^ 23 + frac

theorem f32Encode_lt (sign exp frac : Nat) (hs : sign < 2) (he : exp < 256) (hf : frac < 2 ^ 23) :
    f32Encode sign exp frac < 2 ^ 32 := by
  unfold f32Encode
  have h1 : sign * 256 + exp ≤ 1 * 256 + 255 := by omega
  have h2 : (sign * 256 + exp) * 2 ^ 23 ≤ 511 * 2 ^ 23 := Nat.mul_le_mul_right _ h1
  have hnum : 511 * 2 ^ 23 + (2 ^ 23 - 1) = 2 ^ 32 - 1 := by decide
  have h3 : (sign * 256 + exp) * 2 ^ 23 + frac ≤ 2 ^ 32 - 1 := by
    have : frac ≤ 2 ^ 23 - 1 := by omega
    exact Nat.le_trans (Nat.add_le_add h2 this) (Nat.le_of_eq hnum)
  have hlt : 2 ^ 32 - 1 < 2 ^ 32 := Nat.sub_lt (by decide) (by decide)
  exact Nat.lt_of_le_of_lt h3 hlt

theorem f32Encode_fields (sign exp frac : Nat) (hs : sign < 2) (he : exp < 256) (hf : frac < 2 ^ 23) :
    f32SignBit (f32Encode sign exp frac) = sign ∧
    f32ExpField (f32Encode sign exp frac) = exp ∧
    f32Frac (f32Encode sign exp frac) = frac := by
  unfold f32SignBit f32ExpField f32Frac f32Encode
  have h1 : ((sign * 256 + exp) * 2 ^ 23 + frac) / 2 ^ 23 = sign * 256 + exp :=
    div_mul_add hf (by decide : 0 < 2 ^ 23)
  have h2 : ((sign * 256 + exp) * 2 ^ 23 + frac) % 2 ^ 23 = frac := mod_mul_add hf
  have h3 : ((sign * 256 + exp) * 2 ^ 23 + frac) / 2 ^ 31 = sign := by
    have hmul : sign * 256 * 2 ^ 23 = sign * 2 ^ 31 := by
      have h : 256 * 2 ^ 23 = 2 ^ 31 := by decide
      rw [Nat.mul_assoc, h]
    have hrep : (sign * 256 + exp) * 2 ^ 23 + frac =
        sign * 2 ^ 31 + (exp * 2 ^ 23 + frac) := by
      rw [Nat.add_mul, hmul]
      exact Nat.add_assoc _ _ _
    rw [hrep]
    have hsmall : exp * 2 ^ 23 + frac < 2 ^ 31 := by
      have hle1 : exp * 2 ^ 23 ≤ 255 * 2 ^ 23 := Nat.mul_le_mul_right _ (by omega)
      have hle2 : frac ≤ 2 ^ 23 - 1 := by omega
      have hsum : exp * 2 ^ 23 + frac ≤ 255 * 2 ^ 23 + (2 ^ 23 - 1) :=
        Nat.add_le_add hle1 hle2
      have hnum : 255 * 2 ^ 23 + (2 ^ 23 - 1) = 2 ^ 31 - 1 := by decide
      rw [hnum] at hsum
      exact Nat.lt_of_le_of_lt hsum (Nat.sub_lt (by decide) (by decide))
    rw [Nat.add_comm, Nat.add_mul_div_right _ _ (by decide : 0 < 2 ^ 31),
        Nat.div_eq_of_lt hsmall, Nat.zero_add]
  have hexp : ((sign * 256 + exp) * 2 ^ 23 + frac) / 2 ^ 23 % 256 = exp := by
    rw [h1]
    have hcomm : sign * 256 + exp = exp + sign * 256 := Nat.add_comm _ _
    rw [hcomm, Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt he]
  exact ⟨h3, hexp, h2⟩

theorem decode32_repr (bits : Nat) :
    bits = bits % 2 ^ 31 + (bits / 2 ^ 31) * 2 ^ 31 := by
  have h := Nat.div_add_mod bits (2 ^ 31)
  rw [Nat.mul_comm] at h
  omega

theorem decode32_split (bits : Nat) :
    bits = ((bits / 2 ^ 31) * 256 + (bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23
      + (bits % 2 ^ 31) % 2 ^ 23 := by
  have hB : bits % 2 ^ 31 =
      (bits % 2 ^ 31) % 2 ^ 23 + ((bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23 := by
    have h := Nat.div_add_mod (bits % 2 ^ 31) (2 ^ 23)
    rw [Nat.mul_comm] at h
    omega
  have hpow : (2 ^ 31 : Nat) = 256 * 2 ^ 23 := by decide
  have hC : (bits / 2 ^ 31) * 2 ^ 31 = (bits / 2 ^ 31) * 256 * 2 ^ 23 := by
    rw [hpow, ← Nat.mul_assoc]
  have hstep1 : bits % 2 ^ 31 + (bits / 2 ^ 31) * 2 ^ 31 =
      ((bits % 2 ^ 31) % 2 ^ 23 + ((bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23)
        + (bits / 2 ^ 31) * 2 ^ 31 :=
    congrArg (fun x => x + (bits / 2 ^ 31) * 2 ^ 31) hB
  have hstep2 : ((bits % 2 ^ 31) % 2 ^ 23 + ((bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23)
        + (bits / 2 ^ 31) * 2 ^ 31 =
      ((bits % 2 ^ 31) % 2 ^ 23 + ((bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23)
        + (bits / 2 ^ 31) * 256 * 2 ^ 23 :=
    congrArg (fun x => ((bits % 2 ^ 31) % 2 ^ 23 + ((bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23) + x) hC
  calc bits = bits % 2 ^ 31 + (bits / 2 ^ 31) * 2 ^ 31 := decode32_repr bits
    _ = ((bits % 2 ^ 31) % 2 ^ 23 + ((bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23)
          + (bits / 2 ^ 31) * 2 ^ 31 := hstep1
    _ = ((bits % 2 ^ 31) % 2 ^ 23 + ((bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23)
          + (bits / 2 ^ 31) * 256 * 2 ^ 23 := hstep2
    _ = (bits % 2 ^ 31) % 2 ^ 23
          + (((bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23 + (bits / 2 ^ 31) * 256 * 2 ^ 23) := by
          rw [Nat.add_assoc]
    _ = (bits % 2 ^ 31) % 2 ^ 23
          + ((bits % 2 ^ 31) / 2 ^ 23 + (bits / 2 ^ 31) * 256) * 2 ^ 23 := by
          rw [Nat.add_mul]
    _ = (bits % 2 ^ 31) % 2 ^ 23
          + ((bits / 2 ^ 31) * 256 + (bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23 := by
          rw [Nat.add_comm ((bits % 2 ^ 31) / 2 ^ 23) ((bits / 2 ^ 31) * 256)]
    _ = ((bits / 2 ^ 31) * 256 + (bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23
          + (bits % 2 ^ 31) % 2 ^ 23 := Nat.add_comm _ _

theorem f32Encode_fields_decode (bits : Nat) (hb : bits < 2 ^ 32) :
    f32Encode (f32SignBit bits) (f32ExpField bits) (f32Frac bits) = bits := by
  unfold f32Encode f32SignBit f32ExpField f32Frac
  have hrep : bits =
      ((bits / 2 ^ 31) * 256 + (bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23
        + (bits % 2 ^ 31) % 2 ^ 23 := decode32_split bits
  have hr31 : bits % 2 ^ 31 < 2 ^ 31 := Nat.mod_lt bits (by decide)
  have he : (bits % 2 ^ 31) / 2 ^ 23 < 256 := by
    apply Nat.div_lt_of_lt_mul
    have h : 256 * 2 ^ 23 = 2 ^ 31 := by decide
    rw [← h]; exact hr31
  have hdiv23 : bits / 2 ^ 23 = (bits / 2 ^ 31) * 256 + (bits % 2 ^ 31) / 2 ^ 23 := by
    have hcongr : bits / 2 ^ 23 =
        (((bits / 2 ^ 31) * 256 + (bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23
          + (bits % 2 ^ 31) % 2 ^ 23) / 2 ^ 23 := congrArg (fun x => x / 2 ^ 23) hrep
    rw [hcongr]
    exact div_mul_add (Nat.mod_lt _ (by decide : 0 < 2 ^ 23)) (by decide : 0 < 2 ^ 23)
  have hexp : bits / 2 ^ 23 % 256 = (bits % 2 ^ 31) / 2 ^ 23 := by
    rw [hdiv23, Nat.add_comm ((bits / 2 ^ 31) * 256) ((bits % 2 ^ 31) / 2 ^ 23),
        Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt he]
  have hfrac : bits % 2 ^ 23 = (bits % 2 ^ 31) % 2 ^ 23 := by
    have hcongr : bits % 2 ^ 23 =
        (((bits / 2 ^ 31) * 256 + (bits % 2 ^ 31) / 2 ^ 23) * 2 ^ 23
          + (bits % 2 ^ 31) % 2 ^ 23) % 2 ^ 23 := congrArg (fun x => x % 2 ^ 23) hrep
    rw [hcongr, mod_mul_add (Nat.mod_lt _ (by decide : 0 < 2 ^ 23))]
  rw [hexp, hfrac]
  exact hrep.symm

def roundEvenUp (m s : Nat) : Bool :=
  if s = 0 then false
  else
    let rem := m % 2 ^ s
    let half := 2 ^ (s - 1)
    if rem > half then true
    else if rem = half then decide ((m / 2 ^ s) % 2 = 1)
    else false

def floorModel (m s : Nat) (neg : Bool) : Int :=
  if neg = true then
    (if m % 2 ^ s > 0 then -((m / 2 ^ s : Nat) : Int) - 1 else -((m / 2 ^ s : Nat) : Int))
  else ((m / 2 ^ s : Nat) : Int)

def ceilModel (m s : Nat) (neg : Bool) : Int :=
  if neg = true then -((m / 2 ^ s : Nat) : Int)
  else (if m % 2 ^ s > 0 then ((m / 2 ^ s : Nat) : Int) + 1 else ((m / 2 ^ s : Nat) : Int))

def truncModel (m s : Nat) (neg : Bool) : Int :=
  if neg = true then -((m / 2 ^ s : Nat) : Int) else ((m / 2 ^ s : Nat) : Int)

def roundEvenModel (m s : Nat) (neg : Bool) : Int :=
  if neg = true then
    -(if roundEvenUp m s then ((m / 2 ^ s : Nat) : Int) + 1 else ((m / 2 ^ s : Nat) : Int))
  else
    (if roundEvenUp m s then ((m / 2 ^ s : Nat) : Int) + 1 else ((m / 2 ^ s : Nat) : Int))

def roundUpHalf (m s : Nat) : Bool :=
  if s = 0 then false else decide (m % 2 ^ s ≥ 2 ^ (s - 1))

def roundModel (m s : Nat) (neg : Bool) : Int :=
  if neg = true then
    -(if roundUpHalf m s then ((m / 2 ^ s : Nat) : Int) + 1 else ((m / 2 ^ s : Nat) : Int))
  else
    (if roundUpHalf m s then ((m / 2 ^ s : Nat) : Int) + 1 else ((m / 2 ^ s : Nat) : Int))

theorem bool_eq_false_of_ne_true (b : Bool) (h : ¬ b = true) : b = false := by
  cases b <;> simp_all

theorem floorModel_le_ceilModel (m s : Nat) (neg : Bool) :
    floorModel m s neg ≤ ceilModel m s neg := by
  unfold floorModel ceilModel
  cases neg with
  | true =>
      simp only [↓reduceIte]
      by_cases hrem : m % 2 ^ s > 0
      · simp only [hrem, ↓reduceIte]; omega
      · simp only [hrem, ↓reduceIte, Bool.false_eq_true]; exact Int.le_refl _
  | false =>
      simp only [Bool.false_eq_true, ↓reduceIte, Bool.false_eq_true]
      by_cases hrem : m % 2 ^ s > 0
      · simp only [hrem, ↓reduceIte]; exact Int.le_add_one (Int.le_refl _)
      · simp only [hrem, ↓reduceIte, Bool.false_eq_true]; exact Int.le_refl _

theorem floorModel_le_truncModel (m s : Nat) (neg : Bool) :
    floorModel m s neg ≤ truncModel m s neg := by
  unfold floorModel truncModel
  cases neg with
  | true =>
      simp only [↓reduceIte]
      by_cases hrem : m % 2 ^ s > 0
      · simp only [hrem, ↓reduceIte]; omega
      · simp only [hrem, ↓reduceIte, Bool.false_eq_true]; exact Int.le_refl _
  | false =>
      simp only [↓reduceIte, Bool.false_eq_true]; exact Int.le_refl _

theorem truncModel_le_ceilModel (m s : Nat) (neg : Bool) :
    truncModel m s neg ≤ ceilModel m s neg := by
  unfold truncModel ceilModel
  cases neg with
  | true =>
      simp only [↓reduceIte]; exact Int.le_refl _
  | false =>
      simp only [↓reduceIte, Bool.false_eq_true]
      by_cases hrem : m % 2 ^ s > 0
      · simp only [hrem, ↓reduceIte]; exact Int.le_add_one (Int.le_refl _)
      · simp only [hrem, ↓reduceIte, Bool.false_eq_true]; exact Int.le_refl _

theorem truncModel_neg (m s : Nat) :
    truncModel m s true = -truncModel m s false := by
  unfold truncModel; simp

theorem floorModel_neg_eq_neg_ceil (m s : Nat) :
    floorModel m s true = -ceilModel m s false := by
  unfold floorModel ceilModel
  by_cases hrem : m % 2 ^ s > 0
  · simp only [hrem, ↓reduceIte, Bool.false_eq_true]
    rw [Int.neg_add]
    congr 1
  · simp only [hrem, ↓reduceIte, Bool.false_eq_true]

theorem ceilModel_neg_eq_neg_floor (m s : Nat) :
    ceilModel m s true = -floorModel m s false := by
  unfold ceilModel floorModel
  by_cases hrem : m % 2 ^ s > 0
  · simp only [hrem, ↓reduceIte, Bool.false_eq_true, Bool.false_eq_true]
  · simp only [hrem, ↓reduceIte, Bool.false_eq_true, Bool.false_eq_true]

theorem roundEvenUp_zero (m : Nat) : roundEvenUp m 0 = false := by
  unfold roundEvenUp; simp

theorem roundUpHalf_zero (m : Nat) : roundUpHalf m 0 = false := by
  unfold roundUpHalf; simp

theorem integral_models_agree (m : Nat) (neg : Bool) :
    floorModel m 0 neg = truncModel m 0 neg ∧
    ceilModel m 0 neg = truncModel m 0 neg ∧
    roundEvenModel m 0 neg = truncModel m 0 neg ∧
    roundModel m 0 neg = truncModel m 0 neg := by
  unfold floorModel ceilModel truncModel roundEvenModel roundModel
  have hmod : m % 2 ^ 0 = 0 := by rw [Nat.pow_zero]; exact Nat.mod_one m
  have hdiv : m / 2 ^ 0 = m := by rw [Nat.pow_zero]; exact Nat.div_one m
  rw [hmod, hdiv, roundEvenUp_zero, roundUpHalf_zero]
  cases neg <;> simp

theorem roundEvenUp_rem_gt (m s : Nat) (hs : 1 ≤ s)
    (h : m % 2 ^ s > 2 ^ (s - 1)) : roundEvenUp m s = true := by
  unfold roundEvenUp
  rw [if_neg (by omega)]
  simp only []
  rw [if_pos h]

theorem roundEvenUp_rem_lt (m s : Nat) (hs : 1 ≤ s)
    (h : m % 2 ^ s < 2 ^ (s - 1)) : roundEvenUp m s = false := by
  unfold roundEvenUp
  rw [if_neg (by omega)]
  simp only []
  have hgt : ¬ m % 2 ^ s > 2 ^ (s - 1) := by omega
  have hne : ¬ m % 2 ^ s = 2 ^ (s - 1) := by omega
  rw [if_neg hgt, if_neg hne]

theorem roundEvenUp_tie_even (m s : Nat) (hs : 1 ≤ s)
    (h : m % 2 ^ s = 2 ^ (s - 1)) (heven : (m / 2 ^ s) % 2 = 0) :
    roundEvenUp m s = false := by
  unfold roundEvenUp
  rw [if_neg (by omega)]
  simp only []
  have hgt : ¬ m % 2 ^ s > 2 ^ (s - 1) := by omega
  rw [if_neg hgt, if_pos h]
  have hdec : ¬ ((m / 2 ^ s) % 2 = 1) := by omega
  rw [decide_eq_false hdec]

theorem roundEvenUp_tie_odd (m s : Nat) (hs : 1 ≤ s)
    (h : m % 2 ^ s = 2 ^ (s - 1)) (hodd : (m / 2 ^ s) % 2 = 1) :
    roundEvenUp m s = true := by
  unfold roundEvenUp
  rw [if_neg (by omega)]
  simp only []
  have hgt : ¬ m % 2 ^ s > 2 ^ (s - 1) := by omega
  rw [if_neg hgt, if_pos h]
  rw [decide_eq_true hodd]

theorem roundUpHalf_ge (m s : Nat) (hs : 1 ≤ s)
    (h : m % 2 ^ s ≥ 2 ^ (s - 1)) : roundUpHalf m s = true := by
  unfold roundUpHalf
  rw [if_neg (by omega), decide_eq_true h]

theorem roundUpHalf_lt (m s : Nat) (hs : 1 ≤ s)
    (h : m % 2 ^ s < 2 ^ (s - 1)) : roundUpHalf m s = false := by
  unfold roundUpHalf
  have hdec : ¬ (m % 2 ^ s ≥ 2 ^ (s - 1)) := by omega
  rw [if_neg (by omega), decide_eq_false hdec]

theorem roundEvenModel_tie_even (m s : Nat) (hs : 1 ≤ s)
    (h : m % 2 ^ s = 2 ^ (s - 1)) (heven : (m / 2 ^ s) % 2 = 0) :
    roundEvenModel m s false = ((m / 2 ^ s : Nat) : Int) := by
  unfold roundEvenModel
  rw [roundEvenUp_tie_even m s hs h heven]
  simp

theorem roundEvenModel_tie_odd (m s : Nat) (hs : 1 ≤ s)
    (h : m % 2 ^ s = 2 ^ (s - 1)) (hodd : (m / 2 ^ s) % 2 = 1) :
    roundEvenModel m s false = ((m / 2 ^ s : Nat) : Int) + 1 := by
  unfold roundEvenModel
  rw [roundEvenUp_tie_odd m s hs h hodd]
  simp

theorem roundModel_tie (m s : Nat) (hs : 1 ≤ s)
    (h : m % 2 ^ s = 2 ^ (s - 1)) :
    roundModel m s false = ((m / 2 ^ s : Nat) : Int) + 1 := by
  unfold roundModel
  have hge : m % 2 ^ s ≥ 2 ^ (s - 1) := by omega
  rw [roundUpHalf_ge m s hs hge]
  simp

theorem roundEvenModel_eq_roundModel_no_tie (m s : Nat) (hs : 1 ≤ s)
    (hne : m % 2 ^ s ≠ 2 ^ (s - 1)) :
    roundEvenModel m s false = roundModel m s false := by
  unfold roundEvenModel roundModel
  have hcases : m % 2 ^ s > 2 ^ (s - 1) ∨ m % 2 ^ s < 2 ^ (s - 1) := by omega
  rcases hcases with hgt | hlt
  · rw [roundEvenUp_rem_gt m s hs hgt]
    have hge : m % 2 ^ s ≥ 2 ^ (s - 1) := by omega
    rw [roundUpHalf_ge m s hs hge]
  · rw [roundEvenUp_rem_lt m s hs hlt]
    rw [roundUpHalf_lt m s hs hlt]

theorem roundEvenModel_neg (m s : Nat) :
    roundEvenModel m s true = -roundEvenModel m s false := by
  unfold roundEvenModel
  cases roundEvenUp m s <;> simp

theorem roundModel_neg (m s : Nat) :
    roundModel m s true = -roundModel m s false := by
  unfold roundModel
  cases roundUpHalf m s <;> simp

theorem f32Encode_neg_zero : f32Encode 1 0 0 = 2147483648 := by decide
theorem f32Encode_pos_zero : f32Encode 0 0 0 = 0 := by decide
theorem f32Encode_smallest_normal : f32Encode 0 1 0 = 8388608 := by decide
theorem f32Encode_smallest_subnormal : f32Encode 0 0 1 = 1 := by decide
theorem f32Encode_inf : f32Encode 0 255 0 = 2139095040 := by decide
theorem f32Encode_nan_q : f32Encode 0 255 4194304 = 2143289344 := by decide
def F32_MAX_BITS : Nat := 4294967295
theorem f32MaxBits_fields :
    f32ExpField F32_MAX_BITS = 255 ∧
    f32Frac F32_MAX_BITS = 8388607 ∧
    f32SignBit F32_MAX_BITS = 1 := by decide

def f64SignBit (bits : Nat) : Nat := bits / 2 ^ 63
def f64ExpField (bits : Nat) : Nat := (bits / 2 ^ 52) % 2048
def f64Frac (bits : Nat) : Nat := bits % 2 ^ 52
def f64Encode (sign exp frac : Nat) : Nat := (sign * 2048 + exp) * 2 ^ 52 + frac

def F32_NAN_BITS : Nat := 2143289344
def F32_INF_BITS : Nat := 2139095040
def F32_SIGN_BIT : Nat := 2147483648
def F32_SMALLEST_NORMAL : Nat := 8388608
def F64_NAN_BITS : Nat := 9221120237041090560
def F64_INF_BITS : Nat := 9218868437227405312
def F64_SIGN_BIT : Nat := 9223372036854775808

theorem source_constant_identities :
    F32_NAN_BITS = 0x7FC00000 ∧
    F32_INF_BITS = 0x7F800000 ∧
    F32_SIGN_BIT = 0x80000000 ∧
    F32_SMALLEST_NORMAL = 2 ^ 23 ∧
    F32_MAX_BITS = 2 ^ 32 - 1 ∧
    F64_NAN_BITS = 0x7FF8000000000000 ∧
    F64_INF_BITS = (2047 : Nat) * 2 ^ 52 ∧
    F64_SIGN_BIT = 2 ^ 63 ∧
    (2047 : Nat) <<< 52 = 9218868437227405312 ∧
    (4503599627370496 : Nat) = 2 ^ 52 ∧
    (4503599627370495 : Nat) = 2 ^ 52 - 1 ∧
    (16777216 : Nat) = 2 ^ 24 ∧
    (8388608 : Nat) = 2 ^ 23 ∧
    (8388607 : Nat) = 2 ^ 23 - 1 := by
  decide

theorem special_constant_fields :
    f32ExpField F32_NAN_BITS = 255 ∧ f32Frac F32_NAN_BITS = 4194304 ∧
    f32SignBit F32_NAN_BITS = 0 ∧
    f32ExpField F32_INF_BITS = 255 ∧ f32Frac F32_INF_BITS = 0 ∧
    f32SignBit F32_INF_BITS = 0 ∧
    f32SignBit F32_SIGN_BIT = 1 ∧ f32ExpField F32_SIGN_BIT = 0 ∧
    f32Frac F32_SIGN_BIT = 0 ∧
    f32ExpField 0 = 0 ∧ f32Frac 0 = 0 ∧ f32SignBit 0 = 0 ∧
    f32ExpField F32_SMALLEST_NORMAL = 1 ∧ f32Frac F32_SMALLEST_NORMAL = 0 ∧
    f32ExpField F32_MAX_BITS = 255 ∧ f32Frac F32_MAX_BITS = 8388607 ∧
    f32SignBit F32_MAX_BITS = 1 ∧
    f64ExpField F64_NAN_BITS = 2047 ∧ f64Frac F64_NAN_BITS = 2251799813685248 ∧
    f64SignBit F64_NAN_BITS = 0 ∧
    f64ExpField F64_INF_BITS = 2047 ∧ f64Frac F64_INF_BITS = 0 ∧
    f64SignBit F64_INF_BITS = 0 ∧
    f64SignBit F64_SIGN_BIT = 1 ∧ f64ExpField F64_SIGN_BIT = 0 ∧
    f64Frac F64_SIGN_BIT = 0 := by
  decide


/-! ## 4. Binary64 bit-pattern fields and encoding -/


theorem f64Encode_lt (sign exp frac : Nat) (hs : sign < 2) (he : exp < 2048)
    (hf : frac < 2 ^ 52) :
    f64Encode sign exp frac < 2 ^ 64 := by
  unfold f64Encode
  have h1 : sign * 2048 + exp ≤ 4095 := by omega
  have h2 : (sign * 2048 + exp) * 2 ^ 52 ≤ 4095 * 2 ^ 52 := Nat.mul_le_mul_right _ h1
  have hle : frac ≤ 2 ^ 52 - 1 := by omega
  have hnum : 4095 * 2 ^ 52 + (2 ^ 52 - 1) = 2 ^ 64 - 1 := by decide
  have h3 : (sign * 2048 + exp) * 2 ^ 52 + frac ≤ 2 ^ 64 - 1 :=
    Nat.le_trans (Nat.add_le_add h2 hle) (Nat.le_of_eq hnum)
  exact Nat.lt_of_le_of_lt h3 (Nat.sub_lt (by decide) (by decide))

theorem f64Encode_fields (sign exp frac : Nat) (hs : sign < 2) (he : exp < 2048)
    (hf : frac < 2 ^ 52) :
    f64SignBit (f64Encode sign exp frac) = sign ∧
    f64ExpField (f64Encode sign exp frac) = exp ∧
    f64Frac (f64Encode sign exp frac) = frac := by
  unfold f64SignBit f64ExpField f64Frac f64Encode
  have h1 : ((sign * 2048 + exp) * 2 ^ 52 + frac) / 2 ^ 52 = sign * 2048 + exp :=
    div_mul_add hf (by decide : 0 < 2 ^ 52)
  have h2 : ((sign * 2048 + exp) * 2 ^ 52 + frac) % 2 ^ 52 = frac := mod_mul_add hf
  have h3 : ((sign * 2048 + exp) * 2 ^ 52 + frac) / 2 ^ 63 = sign := by
    have hmul : sign * 2048 * 2 ^ 52 = sign * 2 ^ 63 := by
      have h : 2048 * 2 ^ 52 = 2 ^ 63 := by decide
      rw [Nat.mul_assoc, h]
    have hrep : (sign * 2048 + exp) * 2 ^ 52 + frac =
        sign * 2 ^ 63 + (exp * 2 ^ 52 + frac) := by
      rw [Nat.add_mul, hmul]
      exact Nat.add_assoc _ _ _
    rw [hrep]
    have hle1 : exp * 2 ^ 52 ≤ 2047 * 2 ^ 52 := Nat.mul_le_mul_right _ (by omega)
    have hle2 : frac ≤ 2 ^ 52 - 1 := by omega
    have hsum : exp * 2 ^ 52 + frac ≤ 2047 * 2 ^ 52 + (2 ^ 52 - 1) :=
      Nat.add_le_add hle1 hle2
    have hnum : 2047 * 2 ^ 52 + (2 ^ 52 - 1) = 2 ^ 63 - 1 := by decide
    rw [hnum] at hsum
    have hsmall : exp * 2 ^ 52 + frac < 2 ^ 63 :=
      Nat.lt_of_le_of_lt hsum (Nat.sub_lt (by decide) (by decide))
    rw [Nat.add_comm, Nat.add_mul_div_right _ _ (by decide : 0 < 2 ^ 63),
        Nat.div_eq_of_lt hsmall, Nat.zero_add]
  have hexp : ((sign * 2048 + exp) * 2 ^ 52 + frac) / 2 ^ 52 % 2048 = exp := by
    rw [h1]
    rw [Nat.add_comm (sign * 2048) exp, Nat.add_mul_mod_self_right, Nat.mod_eq_of_lt he]
  exact ⟨h3, hexp, h2⟩

theorem f64_encode_examples :
    f64Encode 1 0 0 = F64_SIGN_BIT ∧
    f64Encode 0 2047 0 = F64_INF_BITS ∧
    f64Encode 0 0 1 = 1 ∧
    f64Encode 0 1 0 = 2 ^ 52 := by decide

/-! ## 5. Dekker split and two-product error bound -/

def splitHi (m : Nat) : Nat := (m / 2 ^ 26) * 2 ^ 26
def splitLo (m : Nat) : Nat := m % 2 ^ 26

theorem splitHi_add_lo (m : Nat) : splitHi m + splitLo m = m := by
  unfold splitHi splitLo
  rw [Nat.mul_comm]
  exact Nat.div_add_mod m (2 ^ 26)

theorem splitLo_lt (m : Nat) : splitLo m < 2 ^ 26 := by
  unfold splitLo
  exact Nat.mod_lt m (Nat.two_pow_pos 26)

theorem splitHi_le (m : Nat) : splitHi m ≤ m := by
  unfold splitHi
  exact Nat.div_mul_le_self m (2 ^ 26)

theorem splitHi_decompose (m : Nat) : m = splitHi m + splitLo m :=
  (splitHi_add_lo m).symm

theorem split_product_identity (a b : Nat) :
    a * b = splitHi a * splitHi b + splitHi a * splitLo b
        + splitLo a * splitHi b + splitLo a * splitLo b := by
  have ha := splitHi_add_lo a
  have hb := splitHi_add_lo b
  have hprod : a * b = (splitHi a + splitLo a) * (splitHi b + splitLo b) := by
    rw [ha, hb]
  rw [hprod, Nat.add_mul, Nat.mul_add, Nat.mul_add]
  simp only [Nat.add_assoc]

theorem splitHi_lt_of_lt_52 (m : Nat) (hm : m < 2 ^ 52) : splitHi m < 2 ^ 52 := by
  unfold splitHi
  have hpow : (2 ^ 26 : Nat) * 2 ^ 26 = 2 ^ 52 := by decide
  have hq : m / 2 ^ 26 < 2 ^ 26 := by
    have h1 : m < 2 ^ 26 * 2 ^ 26 := by rw [hpow]; exact hm
    exact Nat.div_lt_of_lt_mul h1
  have hqle : m / 2 ^ 26 ≤ 2 ^ 26 - 1 := by omega
  have hmul : (m / 2 ^ 26) * 2 ^ 26 ≤ (2 ^ 26 - 1) * 2 ^ 26 :=
    Nat.mul_le_mul_right _ hqle
  have hnum : (2 ^ 26 - 1) * 2 ^ 26 = 2 ^ 52 - 2 ^ 26 := by decide
  rw [hnum] at hmul
  exact Nat.lt_of_le_of_lt hmul (Nat.sub_lt (by decide) (by decide))

theorem splitHi_lt_of_lt_53 (m : Nat) (hm : m < 2 ^ 53) : splitHi m < 2 ^ 53 :=
  Nat.lt_of_le_of_lt (splitHi_le m) hm

def twoProdErrInt (m shift : Nat) : Int :=
  (m : Int) - (roundShiftRight m shift : Int) * (2 ^ shift : Int)

theorem roundShiftRight_dist_le_half_int (m shift : Nat) (hs : 1 ≤ shift) :
    (roundShiftRight m shift : Int) * (2 ^ shift : Int) ≤ (m : Int) + (2 ^ (shift - 1) : Int) ∧
    (m : Int) ≤ (roundShiftRight m shift : Int) * (2 ^ shift : Int) + (2 ^ (shift - 1) : Int) := by
  have h := roundShiftRight_dist_le_half m shift hs
  constructor
  · have hcast : ((roundShiftRight m shift * 2 ^ shift : Nat) : Int) ≤
        ((m + 2 ^ (shift - 1) : Nat) : Int) := Int.ofNat_le.mpr h.1
    rw [Int.natCast_mul] at hcast
    exact hcast
  · have hcast : (m : Int) ≤ ((roundShiftRight m shift * 2 ^ shift + 2 ^ (shift - 1) : Nat) : Int) :=
      Int.ofNat_le.mpr h.2
    rw [Int.natCast_add, Int.natCast_mul] at hcast
    exact hcast

theorem twoProdErr_abs_le (m shift : Nat) (hs : 1 ≤ shift) :
    -(2 ^ (shift - 1) : Int) ≤ twoProdErrInt m shift ∧
    twoProdErrInt m shift ≤ (2 ^ (shift - 1) : Int) := by
  unfold twoProdErrInt
  have h := roundShiftRight_dist_le_half_int m shift hs
  constructor <;> omega

theorem twoProdErr_lt_ulp (m shift : Nat) (hs : 1 ≤ shift) :
    twoProdErrInt m shift < (2 ^ shift : Int) ∧
    -(2 ^ shift : Int) < twoProdErrInt m shift := by
  have h := twoProdErr_abs_le m shift hs
  have hpow : (0 : Int) < (2 ^ (shift - 1) : Int) := by
    have : 0 < 2 ^ (shift - 1) := Nat.two_pow_pos (shift - 1)
    exact_mod_cast this
  have hlt : (2 ^ (shift - 1) : Int) < (2 ^ shift : Int) := by
    have : 2 ^ (shift - 1) < 2 ^ shift := Nat.pow_lt_pow_right (by decide) (by omega)
    exact_mod_cast this
  constructor <;> omega

/-! ## 6. Rounding models agree with `roundShiftRight` -/

theorem roundEvenModel_eq_roundShiftRight (m s : Nat) (hs : 1 ≤ s) :
    roundShiftRight m s = m / 2 ^ s + (if roundEvenUp m s then 1 else 0) := by
  by_cases hgt : m % 2 ^ s > 2 ^ (s - 1)
  · have hreu : roundEvenUp m s = true := roundEvenUp_rem_gt m s hs hgt
    rw [hreu, roundShiftRight_gt_half m s hs hgt]; simp
  · by_cases heq : m % 2 ^ s = 2 ^ (s - 1)
    · by_cases hodd : (m / 2 ^ s) % 2 = 1
      · have hreu : roundEvenUp m s = true := roundEvenUp_tie_odd m s hs heq hodd
        rw [hreu, roundShiftRight_eq_half m s hs heq, if_pos hodd]; simp
      · have heven : (m / 2 ^ s) % 2 = 0 := by
          have h := Nat.mod_two_eq_zero_or_one (m / 2 ^ s)
          omega
        have hreu : roundEvenUp m s = false := roundEvenUp_tie_even m s hs heq heven
        rw [hreu, roundShiftRight_eq_half m s hs heq, if_neg hodd]; simp
    · have hlt : m % 2 ^ s < 2 ^ (s - 1) := by omega
      have hreu : roundEvenUp m s = false := roundEvenUp_rem_lt m s hs hlt
      rw [hreu, roundShiftRight_lt_half m s hs hlt]; simp

theorem roundShiftRight_tie_even_roundeven (m s : Nat) (hs : 1 ≤ s)
    (heq : m % 2 ^ s = 2 ^ (s - 1)) (heven : (m / 2 ^ s) % 2 = 0) :
    roundShiftRight m s = m / 2 ^ s := by
  rw [roundShiftRight_eq_half m s hs heq]
  have hodd : ¬ (m / 2 ^ s) % 2 = 1 := by omega
  rw [if_neg hodd]

theorem roundShiftRight_tie_odd_roundeven (m s : Nat) (hs : 1 ≤ s)
    (heq : m % 2 ^ s = 2 ^ (s - 1)) (hodd : (m / 2 ^ s) % 2 = 1) :
    roundShiftRight m s = m / 2 ^ s + 1 := by
  rw [roundShiftRight_eq_half m s hs heq, if_pos hodd]

/-! ## 7. Decimal scaling chunks (`math_internal_pow2`, `math_ldexp`) -/

/-- `math_ldexp` chunked-loop iteration count: number of `1000`-sized chunks
needed to consume a non-negative exponent. -/
def ldexpChunks (e : Nat) : Nat := (e + 999) / 1000

theorem ldexpChunks_small (e : Nat) (he : e ≤ 1000) : ldexpChunks e = 1 ∨ ldexpChunks e = 0 := by
  unfold ldexpChunks
  by_cases h : e = 0
  · right; subst h; decide
  · left; omega

theorem ldexpChunks_lt_1001 (e : Nat) (he : e ≤ 1000) : ldexpChunks e ≤ 1 := by
  unfold ldexpChunks
  have hlt : e + 999 < 1000 * 2 := by omega
  have hq : (e + 999) / 1000 < 2 := Nat.div_lt_of_lt_mul hlt
  omega

theorem ldexpChunks_grow (e : Nat) : ldexpChunks e ≤ ldexpChunks (e + 1000) := by
  unfold ldexpChunks
  have heq : e + 1000 + 999 = (e + 999) + 1000 := by omega
  rw [heq]
  rw [Nat.add_mul_div_right (e + 999) 1 (by decide : 0 < 1000)]
  have h : (e + 999) / 1000 ≤ (e + 999) / 1000 + 1 := Nat.le_add_right _ _
  exact h

/-- Chunk schedule invariant: total exponent consumed by `k` full chunks is
`1000 * k`. -/
theorem ldexpChunks_exact_total (k : Nat) : 1000 * k / 1000 = k := by
  exact Nat.mul_div_right k (by decide : 0 < 1000)

/-! ## 8. Half-quadrant reduction (`math_internal_reduce_half_pi`) -/

/-- Range-reduced quadrant `q = ((ki % 4) + 4) % 4` in `math.x:415`. -/
def quadrant (k : Int) : Int := (k.tmod 4 + 4).tmod 4

theorem quadrant_nonneg (k : Int) : 0 ≤ quadrant k := by
  unfold quadrant
  have hpos : 0 ≤ k.tmod 4 + 4 := by
    have h1 := Int.lt_tmod_of_pos k (show (0 : Int) < 4 by decide)
    omega
  exact Int.tmod_nonneg 4 hpos

theorem quadrant_lt (k : Int) : quadrant k < 4 := by
  unfold quadrant
  exact Int.tmod_lt_of_pos _ (show (0 : Int) < 4 by decide)

theorem emod_add_four (k : Int) : (k % 4 + 4) % 4 = k % 4 := by
  rw [Int.emod_add_emod]
  rw [Int.emod_eq_emod_iff_emod_sub_eq_zero (m := k + 4) (k := k)]
  have : (k + 4) - k = 4 := by omega
  rw [this, Int.emod_self]

theorem quadrant_eq_emod_of_nonneg (k : Int) (hk : 0 ≤ k) : quadrant k = k % 4 := by
  unfold quadrant
  have h1 : k.tmod 4 = k % 4 := Int.tmod_eq_emod_of_nonneg hk
  have hlow := Int.emod_nonneg k (show (4 : Int) ≠ 0 by decide)
  have hpos : 0 ≤ k % 4 + 4 := by omega
  rw [h1, Int.tmod_eq_emod_of_nonneg hpos]
  exact emod_add_four k

theorem quadrant_eq_emod (k : Int) : quadrant k = k % 4 := by
  unfold quadrant
  have hpos : 0 ≤ k.tmod 4 + 4 := by
    have h1 := Int.lt_tmod_of_pos k (show (0 : Int) < 4 by decide)
    have h2 := Int.tmod_lt_of_pos k (show (0 : Int) < 4 by decide)
    omega
  rw [Int.tmod_eq_emod_of_nonneg hpos]
  rw [Int.tmod_eq_emod (a := k) (b := 4)]
  by_cases h : 0 ≤ k ∨ (4 : Int) ∣ k
  · rw [if_pos h]
    have h0 : ((0 : Nat) : Int) = 0 := by decide
    rw [h0, Int.sub_zero]
    exact emod_add_four k
  · rw [if_neg h]
    have h4 : Int.natAbs 4 = 4 := by decide
    rw [h4]
    have h44 : ((4 : Nat) : Int) = 4 := by decide
    rw [h44]
    have hval : k % 4 - 4 + 4 = k % 4 := by omega
    exact (congrArg (fun x : Int => x % 4) hval).trans (Int.emod_emod k 4)

theorem quadrant_value_of_small (k : Int) (hk : 0 ≤ k ∧ k < 4) : quadrant k = k := by
  rw [quadrant_eq_emod_of_nonneg k hk.1, Int.emod_eq_of_lt hk.1 hk.2]

theorem quadrant_periodic_mod4 (k : Int) : quadrant (k + 4) = quadrant k := by
  rw [quadrant_eq_emod, quadrant_eq_emod]
  rw [Int.emod_eq_emod_iff_emod_sub_eq_zero (m := k + 4) (k := k)]
  have : (k + 4) - k = 4 := by omega
  rw [this, Int.emod_self]

theorem quadrant_range (k : Int) :
    quadrant k = 0 ∨ quadrant k = 1 ∨ quadrant k = 2 ∨ quadrant k = 3 := by
  have hnonneg := quadrant_nonneg k
  have hlt := quadrant_lt k
  omega

theorem quadrant_examples :
    quadrant 0 = 0 ∧ quadrant 1 = 1 ∧ quadrant (-1) = 3 ∧
    quadrant (-4) = 0 ∧ quadrant 5 = 1 ∧ quadrant (-5) = 3 := by decide

end XDesign.Stdlib.MathFloat
