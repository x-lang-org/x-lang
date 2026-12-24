/-
  XDesign.Stdlib.Bits
  -------------------
  Lean model and proofs for bit operations in X's `bits` module
  (`stdlib/core/math/bits.x`).

  Model conventions
  * X `integer` bit patterns are signed 64-bit; 64-bit operations are
    modelled as `BitVec 64`, and width-specific operations as `BitVec w`
    (`w = 8, 16, 32`) or `Nat` masks.
  * The explicit `bits_rotate_left_u8/u16/u32` and
    `bits_rotate_right_u8/u16/u32` formulas are modelled by `BitVec`
    rotate operations on `w`-bit vectors.
  * `bits_mask`, `bits_is_power_of_two`, `bits_div_ceil`,
    `bits_next_multiple_of`, `bits_midpoint`, `bits_abs_diff`,
    `bits_is_multiple_of` follow the exact branch structure of the source
    (restricted to non-negative where the 64-bit bitwise ops coincide).
-/
namespace XDesign.Stdlib.Bits

/-- 64-bit rotate left (`bits_rotate_left`, runtime `x_builtin_bits_rotate_left`). -/
def rotateLeft64 (x : BitVec 64) (n : Nat) : BitVec 64 := x.rotateLeft n

def rotateRight64 (x : BitVec 64) (n : Nat) : BitVec 64 := x.rotateRight n

theorem rotateLeft64_def (x : BitVec 64) (n : Nat) :
    rotateLeft64 x n = (x <<< (n % 64)) ||| (x >>> (64 - n % 64)) := by
  unfold rotateLeft64
  exact BitVec.rotateLeft_def

theorem rotateRight64_def (x : BitVec 64) (n : Nat) :
    rotateRight64 x n = (x >>> (n % 64)) ||| (x <<< (64 - n % 64)) := by
  unfold rotateRight64
  exact BitVec.rotateRight_def

theorem shiftRight64_full_zero (x : BitVec 64) : (x >>> 64).toNat = 0 := by
  rw [BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow]
  exact Nat.div_eq_of_lt x.isLt

theorem rotateLeft64_zero (x : BitVec 64) : rotateLeft64 x 0 = x := by
  rw [rotateLeft64_def]
  have h0 : (64 : Nat) - 0 % 64 = 64 := by decide
  rw [h0]
  have hrotr : x >>> 64 = 0#64 := by
    apply BitVec.eq_of_toNat_eq
    have h1 : (x >>> 64).toNat = 0 := shiftRight64_full_zero x
    rw [h1]
    simp
  rw [hrotr]
  simp

theorem rotateLeft64_64 (x : BitVec 64) : rotateLeft64 x 64 = x := by
  rw [rotateLeft64_def]
  have h0 : 64 % 64 = 0 := by decide
  rw [h0]
  have hrotr : x >>> 64 = 0#64 := by
    apply BitVec.eq_of_toNat_eq
    have h1 : (x >>> 64).toNat = 0 := shiftRight64_full_zero x
    rw [h1]
    simp
  rw [hrotr]
  simp

theorem rotateLeft64_mod (x : BitVec 64) (n : Nat) :
    rotateLeft64 x n = rotateLeft64 x (n % 64) := by
  unfold rotateLeft64
  rw [BitVec.rotateLeft_def, BitVec.rotateLeft_def]
  have hmod : n % 64 % 64 = n % 64 := Nat.mod_mod n 64
  rw [hmod]

/-- `bits_mask` (`bits.x:411`). -/
def mask (width : Int) : Int :=
  if width ≤ 0 then 0
  else if width ≥ 64 then -1
  else if width = 63 then 9223372036854775807
  else (2 ^ width.toNat - 1 : Int)

theorem mask_le_zero (w : Int) (h : w ≤ 0) : mask w = 0 := by
  unfold mask; simp [h]

theorem mask_ge_64 (w : Int) (h : 64 ≤ w) : mask w = -1 := by
  unfold mask
  have h1 : ¬ w ≤ 0 := by omega
  simp [h, h1]

theorem mask_63 : mask 63 = 9223372036854775807 := by
  unfold mask; decide

theorem mask_positive_lt_64 (w : Int) (h0 : 0 < w) (h64 : w < 64) (h63 : w ≠ 63) :
    mask w = (2 ^ w.toNat - 1 : Int) := by
  unfold mask
  have h1 : ¬ w ≤ 0 := by omega
  have h2 : ¬ w ≥ 64 := by omega
  have h3 : ¬ w = 63 := h63
  simp [h1, h2, h3]

theorem mask_eq_minus_one_or_nonneg (w : Int) :
    mask w = -1 ∨ 0 ≤ mask w := by
  unfold mask
  by_cases h1 : w ≤ 0
  · right; simp [h1]
  · by_cases h2 : w ≥ 64
    · left; simp [h1, h2]
    · by_cases h3 : w = 63
      · right; simp [h1, h2, h3]
      · right
        have h1' : ¬ w ≤ 0 := h1
        have h2' : ¬ w ≥ 64 := h2
        have h3' : ¬ w = 63 := h3
        simp [h1', h2', h3']
        have hpos : 1 ≤ 2 ^ w.toNat := by
          have := Nat.two_pow_pos w.toNat
          omega
        have hcast : (1 : Int) ≤ (2 : Int) ^ w.toNat := by exact_mod_cast hpos
        omega

/-- `bits_is_power_of_two` (`bits.x:279`) on non-negative values
    (for `0 ≤ v < 2^63` the 64-bit `&` equals Nat bitwise AND). -/
def isPowerOfTwo (value : Nat) : Bool :=
  if value = 0 then false
  else decide (value &&& (value - 1) = 0)

theorem isPowerOfTwo_zero : isPowerOfTwo 0 = false := by
  unfold isPowerOfTwo; simp

theorem isPowerOfTwo_one : isPowerOfTwo 1 = true := by
  unfold isPowerOfTwo; decide

/-- `bits_div_ceil` (`bits.x:321`) for positive divisor. -/
def divCeil (a b : Int) : Int := (a + b - 1) / b

theorem divCeil_ge (a b : Int) (hb : 0 < b) : a ≤ b * divCeil a b := by
  unfold divCeil
  have hlt : (a + b - 1) / b < ((a + b - 1) / b) + 1 := by omega
  have h1 := (Int.ediv_lt_iff_lt_mul hb).mp hlt
  have h2 : ((a + b - 1) / b + 1) * b = ((a + b - 1) / b) * b + b := by
    rw [Int.add_mul, Int.one_mul]
  have h3 : b * ((a + b - 1) / b) = ((a + b - 1) / b) * b := Int.mul_comm b _
  omega

/-- `bits_next_multiple_of` (`bits.x:326`) for positive factor. -/
def nextMultipleOf (value factor : Int) : Int :=
  let r := value % factor
  if r = 0 then value else value + (factor - r)

theorem nextMultipleOf_is_multiple (v f : Int) (hf : 0 < f) :
    (nextMultipleOf v f) % f = 0 := by
  unfold nextMultipleOf
  have hmod := Int.emod_nonneg v (by omega : f ≠ 0)
  have hlt := Int.emod_lt_of_pos v hf
  by_cases h : v % f = 0
  · simp [h]
  · have hsum : v % f + (f - v % f) = f := by omega
    have hd : v = (v % f) + f * (v / f) := by
      have := Int.emod_def v f
      omega
    have hv' : v + (f - v % f) = f + f * (v / f) := by omega
    simp only [h, ite_false]
    rw [hv', Int.add_mul_emod_self_left]
    simp

/-- `bits_midpoint` (`bits.x:334`). -/
def midpoint (a b : Int) : Int :=
  if a < b then a + ((b - a) >>> 1) else b + ((a - b) >>> 1)

/-- `bits_abs_diff` (`bits.x:341`). -/
def absDiff (a b : Int) : Int :=
  if a ≥ b then a - b else b - a

theorem absDiff_nonneg (a b : Int) : 0 ≤ absDiff a b := by
  unfold absDiff
  by_cases h : a ≥ b
  · rw [if_pos h]; omega
  · rw [if_neg h]; omega

/-- `bits_is_multiple_of` (`bits.x:347`). -/
def isMultipleOf (value factor : Int) : Bool :=
  if factor = 0 then decide (value = 0) else decide (value % factor = 0)

theorem isMultipleOf_zero_factor (value : Int) :
    isMultipleOf value 0 = decide (value = 0) := by
  unfold isMultipleOf; simp


/-! ### Popcount, bit width, leading/trailing zeros -/

/-- Width-bounded population count of the low `w` bits (`bits_count_ones_width` /
    runtime `_runtime_bits_count_ones`).  The recursion reads only the low `w`
    bits of `v`. -/
def popcountWidth : Nat → Nat → Nat
  | 0, _ => 0
  | n + 1, v => v % 2 + popcountWidth n (v / 2)

theorem popcountWidth_le (w v : Nat) : popcountWidth w v ≤ w := by
  induction w generalizing v with
  | zero => simp [popcountWidth]
  | succ w ih =>
      simp only [popcountWidth]
      have h := ih (v / 2)
      have hb : v % 2 ≤ 1 := by have := Nat.mod_lt v (by decide : 0 < 2); omega
      omega

theorem popcountWidth_mod (w v : Nat) :
    popcountWidth w (v % 2 ^ w) = popcountWidth w v := by
  induction w generalizing v with
  | zero => simp [popcountWidth]
  | succ w ih =>
      have hpow : 2 ^ (w + 1) = 2 * 2 ^ w := by rw [Nat.pow_succ, Nat.mul_comm]
      rw [hpow]
      have hmod2 : v % (2 * 2 ^ w) % 2 = v % 2 := Nat.mod_mul_right_mod v 2 (2 ^ w)
      have hdiv : v % (2 * 2 ^ w) / 2 = v / 2 % 2 ^ w :=
        Nat.mod_mul_right_div_self v 2 (2 ^ w)
      simp only [popcountWidth, hmod2, hdiv]
      rw [ih (v / 2)]

theorem popcountWidth_zero (w : Nat) : popcountWidth w 0 = 0 := by
  induction w with
  | zero => rfl
  | succ w ih => simp [popcountWidth, ih]

theorem popcountWidth_one (w : Nat) : popcountWidth (w + 1) 1 = 1 := by
  simp [popcountWidth, popcountWidth_zero]

/-- `bits_count_ones` (`bits.x:16`) / `bits_popcount_u64`. -/
def popcount (v : Nat) : Nat := popcountWidth 64 v
def popcountU8 (v : Nat) : Nat := popcountWidth 8 v
def popcountU16 (v : Nat) : Nat := popcountWidth 16 v
def popcountU32 (v : Nat) : Nat := popcountWidth 32 v

/-- `bits_count_zeros_width` / `bits_count_zeros_*` (`bits.x:20,88,293,407`). -/
def countZerosWidth (w v : Nat) : Nat := w - popcountWidth w v

theorem countZerosWidth_add_popcount (w v : Nat) :
    countZerosWidth w v + popcountWidth w v = w := by
  unfold countZerosWidth
  have := popcountWidth_le w v
  omega

theorem countZerosWidth_le (w v : Nat) : countZerosWidth w v ≤ w := by
  unfold countZerosWidth; omega

/-- Width-bounded bit width (highest set bit index + 1). -/
def bitWidthAux : Nat → Nat → Nat
  | 0, _ => 0
  | n + 1, v => if v % 2 ^ (n + 1) < 2 ^ n then bitWidthAux n v else n + 1

theorem bitWidthAux_le (n v : Nat) : bitWidthAux n v ≤ n := by
  induction n generalizing v with
  | zero => simp [bitWidthAux]
  | succ n ih =>
      simp only [bitWidthAux]
      split
      · exact Nat.le_trans (ih v) (by omega)
      · omega

theorem bitWidthAux_zero (n : Nat) : bitWidthAux n 0 = 0 := by
  induction n with
  | zero => rfl
  | succ n ih =>
      have h : 0 % 2 ^ (n + 1) < 2 ^ n := by
        rw [Nat.zero_mod]
        exact Nat.two_pow_pos n
      rw [bitWidthAux]
      rw [if_pos h]
      exact ih

theorem bitWidthAux_pos (n : Nat) (v : Nat) (hpos : v % 2 ^ n ≠ 0) :
    0 < bitWidthAux n v := by
  induction n generalizing v with
  | zero =>
      rw [Nat.pow_zero, Nat.mod_one] at hpos
      exact absurd rfl hpos
  | succ n ih =>
      have hpow : 2 ^ (n + 1) = 2 ^ n * 2 := Nat.pow_succ 2 n
      rw [bitWidthAux]
      by_cases h : v % 2 ^ (n + 1) < 2 ^ n
      · rw [if_pos h]
        apply ih
        intro h0
        apply hpos
        rw [hpow]
        rw [hpow] at h
        have hm : v % (2 ^ n * 2) % 2 ^ n = v % 2 ^ n := Nat.mod_mul_right_mod v (2 ^ n) 2
        rw [Nat.mod_eq_of_lt h] at hm
        rw [h0] at hm
        exact hm
      · rw [if_neg h]
        omega

/-- `bits_leading_zeros_width` / `bits_leading_zeros` (`bits.x:8,80`). -/
def leadingZerosWidth (w v : Nat) : Nat := w - bitWidthAux w v

theorem leadingZerosWidth_le (w v : Nat) : leadingZerosWidth w v ≤ w := by
  unfold leadingZerosWidth
  have := bitWidthAux_le w v
  omega

theorem leadingZerosWidth_zero (w : Nat) : leadingZerosWidth w 0 = w := by
  unfold leadingZerosWidth
  rw [bitWidthAux_zero]
  omega

theorem leadingZerosWidth_add_bitWidth (w v : Nat) :
    leadingZerosWidth w v + bitWidthAux w v = w := by
  unfold leadingZerosWidth
  have := bitWidthAux_le w v
  omega

theorem leadingZerosWidth_pos_of_ne_zero (w v : Nat) (h : v % 2 ^ w ≠ 0) :
    leadingZerosWidth w v < w := by
  unfold leadingZerosWidth
  have hpos := bitWidthAux_pos w v h
  have hle := bitWidthAux_le w v
  omega

/-- `bits_trailing_zeros_width` / `bits_trailing_zeros` (`bits.x:12,84`). -/
def ctzAux : Nat → Nat → Nat
  | 0, _ => 0
  | n + 1, v => if v % 2 = 1 then 0 else 1 + ctzAux n (v / 2)

theorem ctzAux_le (n v : Nat) : ctzAux n v ≤ n := by
  induction n generalizing v with
  | zero => simp [ctzAux]
  | succ n ih =>
      simp only [ctzAux]
      split
      · omega
      · have := ih (v / 2); omega

theorem ctzAux_zero (n : Nat) : ctzAux n 0 = n := by
  induction n with
  | zero => rfl
  | succ n ih =>
      simp [ctzAux, ih, Nat.add_comm]

theorem ctzAux_two_mul (n v : Nat) : ctzAux (n + 1) (2 * v) = 1 + ctzAux n v := by
  simp [ctzAux]

theorem ctzAux_odd (n v : Nat) (h : v % 2 = 1) : ctzAux (n + 1) v = 0 := by
  simp [ctzAux, h]

def trailingZerosWidth (w v : Nat) : Nat :=
  if v % 2 ^ w = 0 then w else ctzAux w (v % 2 ^ w)

theorem trailingZerosWidth_le (w v : Nat) : trailingZerosWidth w v ≤ w := by
  unfold trailingZerosWidth
  split
  · omega
  · exact ctzAux_le w _

theorem trailingZerosWidth_zero (w : Nat) : trailingZerosWidth w 0 = w := by
  unfold trailingZerosWidth
  simp

theorem trailingZerosWidth_odd (w v : Nat) (h : v % 2 = 1) :
    trailingZerosWidth (w + 1) v = 0 := by
  unfold trailingZerosWidth
  have hmod : v % 2 ^ (w + 1) % 2 = 1 := by
    have hp : 2 ^ (w + 1) = 2 * 2 ^ w := by rw [Nat.pow_succ, Nat.mul_comm]
    rw [hp, Nat.mod_mul_right_mod]
    exact h
  have hnz : v % 2 ^ (w + 1) ≠ 0 := by
    intro h0
    rw [h0] at hmod
    simp at hmod
  rw [if_neg hnz]
  exact ctzAux_odd w _ hmod

/-- `bits_trailing_zeros` 64-bit wrapper. -/
def trailingZeros (v : Nat) : Nat := trailingZerosWidth 64 v
def leadingZeros (v : Nat) : Nat := leadingZerosWidth 64 v
def bitWidth (v : Nat) : Nat := bitWidthAux 64 v

/-! ### Bit reversal -/

/-- Iterative bit reversal loop from `bits_reverse_u8/u16/u32` (`bits.x:180`). -/
def reverseAux : Nat → Nat → Nat → Nat
  | 0, _, r => r
  | n + 1, v, r => reverseAux n (v / 2) (2 * r + v % 2)

theorem reverseAux_add_r (n v r : Nat) :
    reverseAux n v r = 2 ^ n * r + reverseAux n v 0 := by
  induction n generalizing v r with
  | zero => simp [reverseAux]
  | succ n ih =>
      have hstep : reverseAux (n + 1) v r = reverseAux n (v / 2) (2 * r + v % 2) := rfl
      have hstep0 : reverseAux (n + 1) v 0 = reverseAux n (v / 2) (v % 2) := by
        rw [reverseAux]; simp
      rw [hstep, hstep0, ih (v / 2) (2 * r + v % 2), ih (v / 2) (v % 2)]
      rw [Nat.pow_succ]
      rw [Nat.mul_add]
      rw [Nat.mul_assoc]
      ac_rfl

theorem reverseAux_lt_zero (n v : Nat) : reverseAux n v 0 < 2 ^ n := by
  induction n generalizing v with
  | zero => simp [reverseAux]
  | succ n ih =>
      have hstep : reverseAux (n + 1) v 0 = reverseAux n (v / 2) (v % 2) := by
        rw [reverseAux]; simp
      rw [hstep, reverseAux_add_r]
      have hb : v % 2 ≤ 1 := by have := Nat.mod_lt v (by decide : 0 < 2); omega
      have hn := ih (v / 2)
      have hp : 2 ^ (n + 1) = 2 ^ n * 2 := Nat.pow_succ 2 n
      rw [hp]
      have h1 : 2 ^ n * (v % 2) ≤ 2 ^ n := by
        calc 2 ^ n * (v % 2) ≤ 2 ^ n * 1 := Nat.mul_le_mul_left _ hb
          _ = 2 ^ n := Nat.mul_one _
      omega

/-- Width-`w` bit reversal (`bits_reverse_u8/u16/u32/u64`). -/
def reverseWidth (w v : Nat) : Nat := reverseAux w (v % 2 ^ w) 0

theorem reverseWidth_lt (w v : Nat) : reverseWidth w v < 2 ^ w :=
  reverseAux_lt_zero w _

theorem reverseWidth_zero (w : Nat) : reverseWidth w 0 = 0 := by
  unfold reverseWidth
  rw [Nat.zero_mod]
  induction w with
  | zero => rfl
  | succ w ih =>
      have hstep : reverseAux (w + 1) 0 0 = reverseAux w (0 / 2) (2 * 0 + 0 % 2) := rfl
      rw [hstep]
      simpa using ih

theorem reverseWidth_step (w v : Nat) (hv : v < 2 ^ (w + 1)) :
    reverseWidth (w + 1) v = (v % 2) * 2 ^ w + reverseWidth w (v / 2) := by
  unfold reverseWidth
  have hmod : v % 2 ^ (w + 1) = v := Nat.mod_eq_of_lt hv
  rw [hmod]
  have hdiv : v / 2 < 2 ^ w := by
    have hp : 2 ^ (w + 1) = 2 ^ w * 2 := Nat.pow_succ 2 w
    rw [hp] at hv
    omega
  have hmod2 : v / 2 % 2 ^ w = v / 2 := Nat.mod_eq_of_lt hdiv
  have hstep : reverseAux (w + 1) v 0 = reverseAux w (v / 2) (v % 2) := by
    rw [reverseAux]; simp
  rw [hstep, reverseAux_add_r, hmod2, Nat.mul_comm]

theorem reverseWidth_mod (w v : Nat) :
    reverseWidth w (v % 2 ^ w) = reverseWidth w v := by
  unfold reverseWidth
  rw [Nat.mod_mod]

theorem reverseWidth_high (w b q : Nat) (hb : b < 2) (hq : q < 2 ^ w) :
    reverseWidth (w + 1) (q + b * 2 ^ w) = 2 * reverseWidth w q + b := by
  induction w generalizing b q with
  | zero =>
      have hq0 : q = 0 := by omega
      subst hq0
      have hb01 : b = 0 ∨ b = 1 := by omega
      rcases hb01 with rfl | rfl <;> simp [reverseWidth, reverseAux]
  | succ w ih =>
      have hpow : 2 ^ (w + 2) = 2 ^ (w + 1) * 2 := Nat.pow_succ 2 (w + 1)
      have hlt : q + b * 2 ^ (w + 1) < 2 ^ (w + 2) := by
        have hb1 : b ≤ 1 := by omega
        have hbm : b * 2 ^ (w + 1) ≤ 2 ^ (w + 1) := by
          calc b * 2 ^ (w + 1) ≤ 1 * 2 ^ (w + 1) := Nat.mul_le_mul_right _ hb1
            _ = 2 ^ (w + 1) := Nat.one_mul _
        omega
      have hqlt : q < 2 ^ (w + 1) := hq
      rw [reverseWidth_step (w + 1) (q + b * 2 ^ (w + 1)) hlt]
      have hpar : (q + b * 2 ^ (w + 1)) % 2 = q % 2 := by
        have h2 : 2 ^ (w + 1) = 2 * 2 ^ w := by rw [Nat.pow_succ, Nat.mul_comm]
        rw [h2]
        have heq : q + b * (2 * 2 ^ w) = q + (b * 2 ^ w) * 2 := by ac_rfl
        rw [heq, Nat.add_mul_mod_self_right]
      have hdiv2 : (q + b * 2 ^ (w + 1)) / 2 = q / 2 + b * 2 ^ w := by
        have h2 : 2 ^ (w + 1) = 2 * 2 ^ w := by rw [Nat.pow_succ, Nat.mul_comm]
        rw [h2]
        have heq : q + b * (2 * 2 ^ w) = q + (b * 2 ^ w) * 2 := by ac_rfl
        rw [heq, Nat.add_mul_div_right _ _ (by decide : 0 < 2)]
      have hq2 : q / 2 < 2 ^ w := by
        have hp : 2 ^ (w + 1) = 2 ^ w * 2 := Nat.pow_succ 2 w
        rw [hp] at hq
        omega
      rw [hpar, hdiv2]
      have hih := ih b (q / 2) hb hq2
      rw [hih]
      have hqstep := reverseWidth_step w q hq
      rw [hqstep]
      rw [Nat.pow_succ]
      rw [← Nat.mul_assoc (q % 2) (2 ^ w) 2]
      rw [Nat.mul_comm ((q % 2) * 2 ^ w) 2]
      rw [Nat.mul_add 2 (q % 2 * 2 ^ w) (reverseWidth w (q / 2))]
      ac_rfl

theorem reverseWidth_involutive (w v : Nat) (hv : v < 2 ^ w) :
    reverseWidth w (reverseWidth w v) = v := by
  induction w generalizing v with
  | zero =>
      have hv0 : v = 0 := by omega
      subst hv0
      simp [reverseWidth, reverseAux]
  | succ w ih =>
      have hq : v / 2 < 2 ^ w := by
        have hp : 2 ^ (w + 1) = 2 ^ w * 2 := Nat.pow_succ 2 w
        rw [hp] at hv
        omega
      have hb : v % 2 < 2 := Nat.mod_lt v (by decide)
      rw [reverseWidth_step w v hv]
      have hhigh := reverseWidth_high w (v % 2) (reverseWidth w (v / 2)) hb
        (reverseWidth_lt w (v / 2))
      rw [Nat.add_comm ((v % 2) * 2 ^ w) (reverseWidth w (v / 2))]
      rw [hhigh]
      rw [ih (v / 2) hq]
      have hdecomp := Nat.div_add_mod v 2
      omega

theorem reverseWidth_involutive_mod (w v : Nat) :
    reverseWidth w (reverseWidth w v) = v % 2 ^ w := by
  rw [← reverseWidth_mod w v]
  exact reverseWidth_involutive w (v % 2 ^ w) (Nat.mod_lt _ (Nat.two_pow_pos w))

/-- `bits_reverse_bits` 64-bit wrapper. -/
def reverseBits (v : Nat) : Nat := reverseWidth 64 v
def reverseU8 (v : Nat) : Nat := reverseWidth 8 v
def reverseU16 (v : Nat) : Nat := reverseWidth 16 v
def reverseU32 (v : Nat) : Nat := reverseWidth 32 v

theorem reverseU8_involutive (v : Nat) (hv : v < 256) : reverseU8 (reverseU8 v) = v := by
  unfold reverseU8
  have h := reverseWidth_involutive 8 v (by simpa using hv)
  simpa using h

theorem reverseU8_one : reverseU8 1 = 128 := by decide
theorem reverseU8_128 : reverseU8 128 = 1 := by decide

/-! ### Width-specific rotations (`bits_rotate_left_u8/u16/u32`) -/

def rotateLeftWidth (w : Nat) (x : BitVec w) (n : Nat) : BitVec w := x.rotateLeft n
def rotateRightWidth (w : Nat) (x : BitVec w) (n : Nat) : BitVec w := x.rotateRight n

theorem rotateLeftWidth_def (w : Nat) (x : BitVec w) (n : Nat) :
    rotateLeftWidth w x n = (x <<< (n % w)) ||| (x >>> (w - n % w)) := by
  unfold rotateLeftWidth
  exact BitVec.rotateLeft_def

theorem rotateRightWidth_def (w : Nat) (x : BitVec w) (n : Nat) :
    rotateRightWidth w x n = (x >>> (n % w)) ||| (x <<< (w - n % w)) := by
  unfold rotateRightWidth
  exact BitVec.rotateRight_def

theorem rotateLeftWidth_toNat (w : Nat) (x : BitVec w) (n : Nat) :
    (rotateLeftWidth w x n).toNat =
      (x.toNat <<< (n % w)) % 2 ^ w ||| x.toNat >>> (w - n % w) :=
  BitVec.toNat_rotateLeft

theorem rotateRightWidth_toNat (w : Nat) (x : BitVec w) (n : Nat) :
    (rotateRightWidth w x n).toNat =
      (x.toNat >>> (n % w) ||| x.toNat <<< (w - n % w) % 2 ^ w) :=
  BitVec.toNat_rotateRight

theorem rotateLeftWidth_mod (w : Nat) (x : BitVec w) (n : Nat) :
    rotateLeftWidth w x n = rotateLeftWidth w x (n % w) := by
  unfold rotateLeftWidth
  rw [BitVec.rotateLeft_def, BitVec.rotateLeft_def]
  rw [Nat.mod_mod]

theorem rotateRightWidth_mod (w : Nat) (x : BitVec w) (n : Nat) :
    rotateRightWidth w x n = rotateRightWidth w x (n % w) := by
  unfold rotateRightWidth
  rw [BitVec.rotateRight_def, BitVec.rotateRight_def]
  rw [Nat.mod_mod]

theorem rotateLeftWidth_add_w (w : Nat) (x : BitVec w) (n : Nat) :
    rotateLeftWidth w x (n + w) = rotateLeftWidth w x n := by
  unfold rotateLeftWidth
  rw [BitVec.rotateLeft_def, BitVec.rotateLeft_def]
  have h : (n + w) % w = n % w := by
    rw [Nat.add_mod]
    have h1 : w % w = 0 := Nat.mod_self w
    rw [h1]
    simp
  rw [h]

theorem rotateRightWidth_add_w (w : Nat) (x : BitVec w) (n : Nat) :
    rotateRightWidth w x (n + w) = rotateRightWidth w x n := by
  unfold rotateRightWidth
  rw [BitVec.rotateRight_def, BitVec.rotateRight_def]
  have h : (n + w) % w = n % w := by
    rw [Nat.add_mod]
    have h1 : w % w = 0 := Nat.mod_self w
    rw [h1]
    simp
  rw [h]

/-- Masked width-specific rotations matching `bits_rotate_left_u8/u16/u32`. -/
def rotateLeftU8 (v n : Nat) : Nat :=
  (rotateLeftWidth 8 (BitVec.ofNat 8 v) n).toNat
def rotateLeftU16 (v n : Nat) : Nat :=
  (rotateLeftWidth 16 (BitVec.ofNat 16 v) n).toNat
def rotateLeftU32 (v n : Nat) : Nat :=
  (rotateLeftWidth 32 (BitVec.ofNat 32 v) n).toNat
def rotateRightU8 (v n : Nat) : Nat :=
  (rotateRightWidth 8 (BitVec.ofNat 8 v) n).toNat
def rotateRightU16 (v n : Nat) : Nat :=
  (rotateRightWidth 16 (BitVec.ofNat 16 v) n).toNat
def rotateRightU32 (v n : Nat) : Nat :=
  (rotateRightWidth 32 (BitVec.ofNat 32 v) n).toNat

theorem rotateLeftU8_range (v n : Nat) : rotateLeftU8 v n < 256 := by
  unfold rotateLeftU8
  have := BitVec.isLt (rotateLeftWidth 8 (BitVec.ofNat 8 v) n)
  simpa [Nat.pow_succ] using this

theorem rotateLeftU16_range (v n : Nat) : rotateLeftU16 v n < 65536 := by
  unfold rotateLeftU16
  have := BitVec.isLt (rotateLeftWidth 16 (BitVec.ofNat 16 v) n)
  simpa using this

theorem rotateLeftU32_range (v n : Nat) : rotateLeftU32 v n < 4294967296 := by
  unfold rotateLeftU32
  have := BitVec.isLt (rotateLeftWidth 32 (BitVec.ofNat 32 v) n)
  simpa using this

end XDesign.Stdlib.Bits
