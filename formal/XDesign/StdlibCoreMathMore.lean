/-
  XDesign.Stdlib.CoreMathMore
  ---------------------------
  Lean 4 core-only (`Init`) contract models for additional pure surfaces of
  X standard library core modules that are not covered by the existing
  `StdlibMath2`, `StdlibMathFloat`, `StdlibBits`, `StdlibCollections`,
  `StdlibCompatLang` and `StdlibExtMop` developments:

  * `stdlib/core/math/math.x`       — float classification partition and
                                      `math_fpclassify` code table, sign
                                      predicates, `math_round_mode` dispatch,
                                      `math_internal_atan_small` threshold and
                                      reduced-argument bound, `math_internal_pow2`
                                      saturation, and the dyadic integer /
                                      odd-integer helpers used by `math_exec_pow`.
  * `stdlib/core/math/bits.x`       — width-bounded first-leading/trailing
                                      one/zero searches, leading/trailing ones
                                      counts, and the low-bit decomposition law
                                      behind them.
  * `stdlib/core/data/collections.x` — sorted-map/sorted-set first/last/pop
                                      helpers, comparator split-off, range
                                      filter, retain filtering and BitSet
                                      first/last set-bit searches.
  * `stdlib/core/lang/ptrx.x`       — alignment offset minimality/alignment
                                      contract, aligned iff zero offset, NonNull
                                      offset aliases and address round-trips.
  * `stdlib/core/lang/miscx.x`      — include_str/include_bytes/include
                                      success/error contracts and runtime
                                      feature-detection membership laws.

  See `formal/ProofLedgerCoreMathMore.md` for source line references, the
  complementarity analysis, exact law list and honest gaps.  The development
  uses Lean 4 core `Init` only; branching proofs use `by_cases` together with
  `ite_eq_left` / `ite_eq_right` and `omega`.
-/
import Init

namespace XDesign.Stdlib.CoreMathMore

/-! ## 1. `math.x` — classification, rounding dispatch, atan/exp and parity helpers -/

/-- The finite classification used to model the pure predicates in
    `math.x`: NaN, signed infinity/zero, subnormal and normal values. -/
inductive FloatClass
  | nan
  | posInf
  | negInf
  | posZero
  | negZero
  | posSubnormal
  | negSubnormal
  | posNormal
  | negNormal
  deriving DecidableEq

/-- `math_internal_is_nan` / `math_is_nan` (`math.x:58-60,219-221`). -/
def isNan : FloatClass → Bool
  | .nan => true
  | _ => false

/-- `math_internal_is_infinite` / `math_is_infinite` (`math.x:62-67,227-229`). -/
def isInfinite : FloatClass → Bool
  | .posInf => true
  | .negInf => true
  | _ => false

/-- `math_internal_is_finite` / `math_is_finite` (`math.x:69-71,223-225`). -/
def isFinite (c : FloatClass) : Bool :=
  !isNan c && !isInfinite c

/-- Zero test used by `math_fpclassify` (`math.x:1270-1284`). -/
def isZero : FloatClass → Bool
  | .posZero => true
  | .negZero => true
  | _ => false

/-- `math_is_normal` (`math.x:1846-1852`). -/
def isNormal : FloatClass → Bool
  | .posNormal => true
  | .negNormal => true
  | _ => false

/-- `math_is_subnormal` (`math.x:2720-2723`). -/
def isSubnormal : FloatClass → Bool
  | .posSubnormal => true
  | .negSubnormal => true
  | _ => false

/-- `math_internal_negative` (`math.x:73-81`): NaN is not negative and zero
    uses the sign bit (`-0.0` is negative). -/
def isNegative : FloatClass → Bool
  | .negInf => true
  | .negZero => true
  | .negSubnormal => true
  | .negNormal => true
  | _ => false

/-- `math_is_sign_positive` (`math.x:2712-2714`). -/
def isSignPositive (c : FloatClass) : Bool := !isNegative c

/-- `math_is_sign_negative` (`math.x:2716-2718`). -/
def isSignNegative (c : FloatClass) : Bool := isNegative c

/-- `math_fpclassify` (`math.x:1270-1284`) with the raw host C library codes
    from the source: NaN 256, infinite 1280, zero 16384, subnormal 17408,
    normal 1024. -/
def fpclassify : FloatClass → Int
  | .nan => 256
  | .posInf => 1280
  | .negInf => 1280
  | .posZero => 16384
  | .negZero => 16384
  | .posSubnormal => 17408
  | .negSubnormal => 17408
  | .posNormal => 1024
  | .negNormal => 1024

theorem math_classification_partition (c : FloatClass) :
    (isNan c = true ∧ isInfinite c = false ∧ isFinite c = false) ∨
    (isNan c = false ∧ isInfinite c = true ∧ isFinite c = false) ∨
    (isNan c = false ∧ isInfinite c = false ∧ isFinite c = true) := by
  cases c <;> decide

theorem math_normal_subnormal_zero_exclusive (c : FloatClass) :
    (isNormal c = true → isFinite c = true ∧ isSubnormal c = false ∧ isZero c = false) ∧
    (isSubnormal c = true → isFinite c = true ∧ isNormal c = false ∧ isZero c = false) ∧
    (isZero c = true → isFinite c = true ∧ isNormal c = false ∧ isSubnormal c = false) := by
  cases c <;> decide

theorem math_fpclassify_table (c : FloatClass) :
    (fpclassify c = 256 ↔ isNan c = true) ∧
    (fpclassify c = 1280 ↔ isInfinite c = true) ∧
    (fpclassify c = 16384 ↔ isZero c = true) ∧
    (fpclassify c = 17408 ↔ isSubnormal c = true) ∧
    (fpclassify c = 1024 ↔ isNormal c = true) := by
  cases c <;> decide

theorem math_sign_predicates_contract (c : FloatClass) :
    isSignPositive c = !isNegative c ∧
    isSignNegative c = isNegative c ∧
    (isNan c = true → isNegative c = false) ∧
    isNegative .posZero = false ∧ isNegative .negZero = true := by
  cases c <;> decide

/-- `math_round_mode` (`math.x:1096-1113`): selector 0 = roundeven,
    1 = floor, 2 = ceil, 3 = trunc, 4 = round; every other selector returns the
    input unchanged. -/
def roundMode {α : Type} (rEven floor ceil trunc round : α → α)
    (x : α) (mode : Int) : α :=
  if mode = 0 then rEven x
  else if mode = 1 then floor x
  else if mode = 2 then ceil x
  else if mode = 3 then trunc x
  else if mode = 4 then round x
  else x

theorem math_round_mode_dispatch {α : Type} (rEven floor ceil trunc round : α → α)
    (x : α) :
    roundMode rEven floor ceil trunc round x 0 = rEven x ∧
    roundMode rEven floor ceil trunc round x 1 = floor x ∧
    roundMode rEven floor ceil trunc round x 2 = ceil x ∧
    roundMode rEven floor ceil trunc round x 3 = trunc x ∧
    roundMode rEven floor ceil trunc round x 4 = round x := by
  unfold roundMode
  simp

theorem math_round_mode_fallback {α : Type} (rEven floor ceil trunc round : α → α)
    (x : α) (mode : Int) (h0 : mode ≠ 0) (h1 : mode ≠ 1) (h2 : mode ≠ 2)
    (h3 : mode ≠ 3) (h4 : mode ≠ 4) :
    roundMode rEven floor ceil trunc round x mode = x := by
  unfold roundMode
  rw [ite_eq_right h0, ite_eq_right h1, ite_eq_right h2, ite_eq_right h3,
    ite_eq_right h4]

/-- Branch selector of `math_internal_atan_small` (`math.x:508-515`) on a
    sixteenths grid: `u = n/16`, reduced when `u > 7/16`, i.e. `n > 7`. -/
inductive AtanRoute
  | direct
  | reduced
  deriving DecidableEq

def atanSmallRoute (n : Int) : AtanRoute :=
  if n > 7 then .reduced else .direct

theorem math_atan_small_route_contract (n : Int) :
    (atanSmallRoute n = .reduced ↔ n > 7) ∧
    (atanSmallRoute n = .direct ↔ n ≤ 7) := by
  unfold atanSmallRoute
  by_cases h : n > 7
  · rw [ite_eq_left h]
    constructor
    · constructor
      · intro _; exact h
      · intro _; rfl
    · constructor
      · intro hc; cases hc
      · intro hle; omega
  · rw [ite_eq_right h]
    have hle : n ≤ 7 := by omega
    constructor
    · constructor
      · intro hc; cases hc
      · intro hgt; omega
    · constructor
      · intro _; exact hle
      · intro _; rfl

/-- Reduced-argument numerator/denominator of
    `t = (u - 1)/(u + 1)` when `u = n/16`. -/
def atanReducedNum (n : Nat) : Nat := if 16 ≤ n then n - 16 else 16 - n
def atanReducedDen (n : Nat) : Nat := n + 16

/-- For `u = n/16` in the reduced branch (`u > 7/16`, `u ≤ 1`), the magnitude
    of the reduced argument `|t| = |n - 16| / (n + 16)` is strictly below the
    `7/16` threshold, so the recursive kernel call is in its direct band. -/
theorem math_atan_small_reduction_below_threshold (k : Nat) (hk : k ≤ 8) :
    16 * atanReducedNum (8 + k) < 7 * atanReducedDen (8 + k) := by
  unfold atanReducedNum atanReducedDen
  by_cases h : 16 ≤ 8 + k
  · rw [ite_eq_left h]
    omega
  · rw [ite_eq_right h]
    omega

/-- Result category of `math_internal_pow2` (`math.x:1762-1782`): saturates
    to infinity above exponent 1023 and to zero below -1074. -/
inductive Pow2Result
  | infinite
  | zero
  | finite (exp : Int)
  deriving DecidableEq

def pow2Result (e : Int) : Pow2Result :=
  if e > 1023 then .infinite
  else if e < -1074 then .zero
  else .finite e

theorem math_pow2_result_cases (e : Int) :
    (e > 1023 ∧ pow2Result e = .infinite) ∨
    (e < -1074 ∧ pow2Result e = .zero) ∨
    (-1074 ≤ e ∧ e ≤ 1023 ∧ pow2Result e = .finite e) := by
  unfold pow2Result
  by_cases h1 : e > 1023
  · rw [ite_eq_left h1]
    exact Or.inl ⟨h1, rfl⟩
  · rw [ite_eq_right h1]
    by_cases h2 : e < -1074
    · rw [ite_eq_left h2]
      exact Or.inr (Or.inl ⟨h2, rfl⟩)
    · rw [ite_eq_right h2]
      exact Or.inr (Or.inr ⟨by omega, by omega, rfl⟩)

theorem math_pow2_boundary_examples :
    pow2Result 1023 = .finite 1023 ∧
    pow2Result 1024 = .infinite ∧
    pow2Result (-1074) = .finite (-1074) ∧
    pow2Result (-1075) = .zero := by decide

/-- `math_internal_is_integer` (`math.x:1387-1392`) on exact dyadic values
    `m / 2^s` (the representation behind finite binary64 values): integral iff
    the divisibility condition holds. -/
def isIntegerDyadic (m s : Nat) : Bool := decide (m % 2 ^ s = 0)

/-- Truncated integer part of the exact dyadic `m / 2^s`. -/
def dyadicInt (m s : Nat) : Nat := m / 2 ^ s

/-- `math_internal_is_odd_integer` (`math.x:1394-1400`) on exact dyadics. -/
def isOddIntegerDyadic (m s : Nat) : Bool :=
  isIntegerDyadic m s && decide (dyadicInt m s % 2 = 1)

theorem math_is_integer_dyadic_iff (m s : Nat) :
    isIntegerDyadic m s = true ↔ m % 2 ^ s = 0 := by
  unfold isIntegerDyadic
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem math_is_odd_integer_dyadic_contract (m s : Nat) :
    isOddIntegerDyadic m s = true ↔
      m % 2 ^ s = 0 ∧ (m / 2 ^ s) % 2 = 1 := by
  unfold isOddIntegerDyadic isIntegerDyadic dyadicInt
  rw [Bool.and_eq_true]
  constructor
  · rintro ⟨h1, h2⟩
    exact ⟨of_decide_eq_true h1, of_decide_eq_true h2⟩
  · rintro ⟨h1, h2⟩
    exact ⟨decide_eq_true h1, decide_eq_true h2⟩

theorem math_odd_implies_integer_dyadic (m s : Nat)
    (h : isOddIntegerDyadic m s = true) :
    isIntegerDyadic m s = true := by
  rw [math_is_odd_integer_dyadic_contract] at h
  rw [math_is_integer_dyadic_iff]
  exact h.1

theorem math_is_odd_integer_examples :
    isOddIntegerDyadic 6 1 = true ∧
    isOddIntegerDyadic 4 1 = false ∧
    isOddIntegerDyadic 3 1 = false ∧
    isOddIntegerDyadic 10 2 = false ∧
    isOddIntegerDyadic 12 2 = true := by decide

/-! ## 2. `bits.x` — width-bounded first-bit searches and one counts -/

/-- Low `w` bits of a non-negative bit pattern (`value & bits_mask(width)`
    for non-negative values below `2^64`). -/
def lowBits (w v : Nat) : Nat := v % 2 ^ w

/-- Bit at position `k` of a non-negative bit pattern. -/
def bitAt (v k : Nat) : Nat := v / 2 ^ k % 2

/-- Width mask `2^w - 1`. -/
def maskW (w : Nat) : Nat := 2 ^ w - 1

/-- Bit decomposition law: the low `w+1` bits split into the low `w` bits and
    bit `w` shifted back into place. -/
theorem bits_lowBits_succ (w v : Nat) :
    lowBits (w + 1) v = lowBits w v + bitAt v w * 2 ^ w := by
  let q := v / 2 ^ w
  let r := v % 2 ^ w
  have hv : 2 ^ w * q + r = v := Nat.div_add_mod v (2 ^ w)
  have hq : 2 * (q / 2) + q % 2 = q := Nat.div_add_mod q 2
  have hmod2 : q % 2 ≤ 1 := by
    have := Nat.mod_lt q (by decide : 0 < 2); omega
  have hpow : 2 ^ (w + 1) = 2 ^ w * 2 := Nat.pow_succ 2 w
  have hTlt : r + q % 2 * 2 ^ w < 2 ^ (w + 1) := by
    rw [hpow]
    have hle : q % 2 * 2 ^ w ≤ 2 ^ w := by
      calc q % 2 * 2 ^ w ≤ 1 * 2 ^ w := Nat.mul_le_mul_right _ hmod2
        _ = 2 ^ w := Nat.one_mul _
    omega
  have hv' : v = 2 ^ (w + 1) * (q / 2) + (r + q % 2 * 2 ^ w) := by
    rw [hpow]
    calc v = 2 ^ w * q + r := hv.symm
      _ = 2 ^ w * (2 * (q / 2) + q % 2) + r := by rw [hq]
      _ = 2 ^ w * 2 * (q / 2) + (q % 2 * 2 ^ w + r) := by
          rw [Nat.mul_add, Nat.mul_assoc]
          have hcomm : 2 ^ w * (q % 2) = q % 2 * 2 ^ w := Nat.mul_comm _ _
          rw [hcomm]
          ac_rfl
      _ = 2 ^ w * 2 * (q / 2) + (r + q % 2 * 2 ^ w) := by
          rw [Nat.add_comm (q % 2 * 2 ^ w) r]
  have hvmod : v % 2 ^ (w + 1) =
      (2 ^ (w + 1) * (q / 2) + (r + q % 2 * 2 ^ w)) % 2 ^ (w + 1) := by rw [hv']
  have hsplit : lowBits (w + 1) v = r + q % 2 * 2 ^ w := by
    unfold lowBits
    rw [hvmod, Nat.mul_add_mod, Nat.mod_eq_of_lt hTlt]
  have hrfl : r = lowBits w v := rfl
  have hqfl : q % 2 = bitAt v w := rfl
  rw [hsplit, hrfl, hqfl]

/-- `bits_first_leading_one_width` (`bits.x:923-937`): 1-based position of the
    first set bit from the most significant end of a `w`-bit pattern, or 0 when
    no bit is set. -/
def firstLeadingOneWidth : Nat → Nat → Nat
  | 0, _ => 0
  | w + 1, v =>
      if bitAt v w = 1 then 1
      else if lowBits w v = 0 then 0
      else 1 + firstLeadingOneWidth w v

/-- `bits_first_trailing_one_width` (`bits.x:956-969`): 1-based position of
    the first set bit from the least significant end, or 0 when no bit is set. -/
def firstTrailingOneWidth : Nat → Nat → Nat
  | 0, _ => 0
  | w + 1, v =>
      if lowBits (w + 1) v = 0 then 0
      else if v % 2 = 1 then 1
      else 1 + firstTrailingOneWidth w (v / 2)

/-- `bits_first_leading_zero_width` (`bits.x:939-954`): scanning zero bits is
    scanning one bits of the complemented low `w` bits. -/
def firstLeadingZeroWidth (w v : Nat) : Nat :=
  firstLeadingOneWidth w (maskW w - lowBits w v)

/-- `bits_first_trailing_zero_width` (`bits.x:971-985`): complement model of
    the trailing zero search. -/
def firstTrailingZeroWidth (w v : Nat) : Nat :=
  firstTrailingOneWidth w (maskW w - lowBits w v)

/-- `bits_leading_ones_width` (`bits.x:833-835`): number of consecutive set
    bits from the most significant end of the masked width. -/
def leadingOnesWidth : Nat → Nat → Nat
  | 0, _ => 0
  | w + 1, v =>
      if bitAt v w = 1 then 1 + leadingOnesWidth w v else 0

/-- `bits_trailing_ones_width` (`bits.x:837-839`): number of consecutive set
    bits from the least significant end. -/
def trailingOnesWidth : Nat → Nat → Nat
  | 0, _ => 0
  | w + 1, v =>
      if v % 2 = 1 then 1 + trailingOnesWidth w (v / 2) else 0

theorem bits_firstLeadingOneWidth_zero_iff (w v : Nat) :
    firstLeadingOneWidth w v = 0 ↔ lowBits w v = 0 := by
  induction w generalizing v with
  | zero =>
      simp [firstLeadingOneWidth, lowBits, Nat.mod_one]
  | succ w ih =>
      show (if bitAt v w = 1 then 1
            else if lowBits w v = 0 then 0
            else 1 + firstLeadingOneWidth w v) = 0 ↔ lowBits (w + 1) v = 0
      by_cases hb : bitAt v w = 1
      · rw [ite_eq_left hb]
        constructor
        · intro h; omega
        · intro hzero
          have hs := bits_lowBits_succ w v
          rw [hzero] at hs
          have h2 : bitAt v w * 2 ^ w = 0 := by omega
          have hpos : 0 < 2 ^ w := Nat.two_pow_pos w
          have hb0 : bitAt v w = 0 := by
            by_cases h : bitAt v w = 0
            · exact h
            · have : 1 ≤ bitAt v w := by omega
              have : 0 < bitAt v w * 2 ^ w := Nat.mul_pos (by omega) hpos
              omega
          omega
      · rw [ite_eq_right hb]
        have hb0 : bitAt v w = 0 := by
          unfold bitAt at hb ⊢
          have hlt := Nat.mod_lt (v / 2 ^ w) (by decide : 0 < 2)
          omega
        by_cases hl : lowBits w v = 0
        · rw [ite_eq_left hl]
          constructor
          · intro _; rw [bits_lowBits_succ, hl, hb0]; simp
          · intro _; rfl
        · rw [ite_eq_right hl]
          have hs := bits_lowBits_succ w v
          constructor
          · intro h
            have hrec : firstLeadingOneWidth w v = 0 := by omega
            have hz := (ih v).mp hrec
            exact absurd hz hl
          · intro hzero
            have hs2 : lowBits w v + bitAt v w * 2 ^ w = 0 := by
              rw [← hs]; exact hzero
            have hz : lowBits w v = 0 := by omega
            exact absurd hz hl

theorem bits_firstLeadingOneWidth_le (w v : Nat) :
    firstLeadingOneWidth w v ≤ w := by
  induction w generalizing v with
  | zero => simp [firstLeadingOneWidth]
  | succ w ih =>
      show (if bitAt v w = 1 then 1
            else if lowBits w v = 0 then 0
            else 1 + firstLeadingOneWidth w v) ≤ w + 1
      by_cases hb : bitAt v w = 1
      · rw [ite_eq_left hb]; omega
      · rw [ite_eq_right hb]
        by_cases hl : lowBits w v = 0
        · rw [ite_eq_left hl]; omega
        · rw [ite_eq_right hl]; have := ih v; omega

theorem bits_firstLeadingOneWidth_pos_iff (w v : Nat) :
    0 < firstLeadingOneWidth w v ↔ lowBits w v ≠ 0 := by
  have hz := bits_firstLeadingOneWidth_zero_iff w v
  constructor
  · intro h h0
    have hz0 := hz.mpr h0
    rw [hz0] at h
    exact Nat.lt_irrefl 0 h
  · intro hne
    cases h : firstLeadingOneWidth w v with
    | zero => exact absurd (hz.mp h) hne
    | succ n => exact Nat.succ_pos n

theorem bits_firstTrailingOneWidth_zero_iff (w v : Nat) :
    firstTrailingOneWidth w v = 0 ↔ lowBits w v = 0 := by
  induction w generalizing v with
  | zero => simp [firstTrailingOneWidth, lowBits, Nat.mod_one]
  | succ w ih =>
      show (if lowBits (w + 1) v = 0 then 0
            else if v % 2 = 1 then 1
            else 1 + firstTrailingOneWidth w (v / 2)) = 0 ↔
          lowBits (w + 1) v = 0
      by_cases hz : lowBits (w + 1) v = 0
      · rw [ite_eq_left hz]
        exact ⟨fun _ => hz, fun _ => rfl⟩
      · rw [ite_eq_right hz]
        by_cases ho : v % 2 = 1
        · rw [ite_eq_left ho]
          constructor
          · intro h; omega
          · intro h; exact absurd h hz
        · rw [ite_eq_right ho]
          have hpos : 1 + firstTrailingOneWidth w (v / 2) ≠ 0 := by omega
          constructor
          · intro h; exact absurd h hpos
          · intro h; exact absurd h hz

theorem bits_firstTrailingOneWidth_le (w v : Nat) :
    firstTrailingOneWidth w v ≤ w := by
  induction w generalizing v with
  | zero => simp [firstTrailingOneWidth]
  | succ w ih =>
      show (if lowBits (w + 1) v = 0 then 0
            else if v % 2 = 1 then 1
            else 1 + firstTrailingOneWidth w (v / 2)) ≤ w + 1
      by_cases hz : lowBits (w + 1) v = 0
      · rw [ite_eq_left hz]; omega
      · rw [ite_eq_right hz]
        by_cases ho : v % 2 = 1
        · rw [ite_eq_left ho]; omega
        · rw [ite_eq_right ho]; have := ih (v / 2); omega

theorem bits_firstLeadingZeroWidth_zero_iff (w v : Nat) :
    firstLeadingZeroWidth w v = 0 ↔ lowBits w v = maskW w := by
  unfold firstLeadingZeroWidth
  rw [bits_firstLeadingOneWidth_zero_iff]
  have hle := Nat.mod_lt v (Nat.two_pow_pos w)
  have hmask : maskW w = 2 ^ w - 1 := rfl
  have hlt : maskW w - lowBits w v < 2 ^ w := by
    rw [hmask]; omega
  have hcomp : lowBits w (maskW w - lowBits w v) =
      maskW w - lowBits w v := Nat.mod_eq_of_lt hlt
  rw [hcomp]
  have hle' : lowBits w v ≤ maskW w := by
    unfold lowBits
    rw [hmask]
    have hlt' := Nat.mod_lt v (Nat.two_pow_pos w)
    omega
  omega

theorem bits_firstLeadingZeroWidth_le (w v : Nat) :
    firstLeadingZeroWidth w v ≤ w :=
  bits_firstLeadingOneWidth_le w _

theorem bits_firstTrailingZeroWidth_zero_iff (w v : Nat) :
    firstTrailingZeroWidth w v = 0 ↔ lowBits w v = maskW w := by
  unfold firstTrailingZeroWidth
  rw [bits_firstTrailingOneWidth_zero_iff]
  have hle := Nat.mod_lt v (Nat.two_pow_pos w)
  have hmask : maskW w = 2 ^ w - 1 := rfl
  have hlt : maskW w - lowBits w v < 2 ^ w := by
    rw [hmask]; omega
  have hcomp : lowBits w (maskW w - lowBits w v) =
      maskW w - lowBits w v := Nat.mod_eq_of_lt hlt
  rw [hcomp]
  have hle' : lowBits w v ≤ maskW w := by
    unfold lowBits
    rw [hmask]
    have hlt' := Nat.mod_lt v (Nat.two_pow_pos w)
    omega
  omega

theorem bits_firstTrailingZeroWidth_le (w v : Nat) :
    firstTrailingZeroWidth w v ≤ w :=
  bits_firstTrailingOneWidth_le w _

theorem bits_leadingOnesWidth_le (w v : Nat) : leadingOnesWidth w v ≤ w := by
  induction w generalizing v with
  | zero => simp [leadingOnesWidth]
  | succ w ih =>
      show (if bitAt v w = 1 then 1 + leadingOnesWidth w v else 0) ≤ w + 1
      by_cases hb : bitAt v w = 1
      · rw [ite_eq_left hb]; have := ih v; omega
      · rw [ite_eq_right hb]; omega

theorem bits_trailingOnesWidth_le (w v : Nat) : trailingOnesWidth w v ≤ w := by
  induction w generalizing v with
  | zero => simp [trailingOnesWidth]
  | succ w ih =>
      show (if v % 2 = 1 then 1 + trailingOnesWidth w (v / 2) else 0) ≤ w + 1
      by_cases ho : v % 2 = 1
      · rw [ite_eq_left ho]; have := ih (v / 2); omega
      · rw [ite_eq_right ho]; omega

/-! ## 3. `collections.x` — sorted-container search, comparator split/range, BitSet search -/

/-- First element of a list (`collections_sorted_map_first_entry` /
    `collections_sorted_set_first`, `collections.x:764-786,1091-1096`). -/
def optFirst {α : Type} : List α → Option α
  | [] => none
  | x :: _ => some x

/-- Last element of a list (`collections_sorted_map_last_entry` /
    `collections_sorted_set_last`, `collections.x:772-800,1098-1104`). -/
def optLast {α : Type} : List α → Option α
  | [] => none
  | [x] => some x
  | _ :: rest => optLast rest

/-- Pop first element (`collections_sorted_map_pop_first` /
    `collections_sorted_set_pop_first`, `collections.x:811-819,1106-1119`). -/
def popFirstOpt {α : Type} : List α → Option α × List α
  | [] => (none, [])
  | x :: rest => (some x, rest)

/-- Pop last element (`collections_sorted_map_pop_last` /
    `collections_sorted_set_pop_last`, `collections.x:821-829,1121-1135`). -/
def popLastOpt {α : Type} : List α → Option α × List α
  | [] => (none, [])
  | [x] => (some x, [])
  | x :: rest =>
      let r := popLastOpt rest
      (r.1, x :: r.2)

/-- `collections_sorted_set_split_off` (`collections.x:1289-1304`): comparator
    partition into items `< pivot` (left) and the rest (right). -/
def splitOffList {α : Type} (lt : α → α → Bool) (pivot : α) : List α → List α × List α
  | [] => ([], [])
  | x :: xs =>
      let r := splitOffList lt pivot xs
      if lt x pivot = true then (x :: r.1, r.2) else (r.1, x :: r.2)

/-- `collections_sorted_set_range` (`collections.x:1306-1319`): items in the
    half-open comparator interval `[low, high)`. -/
def rangeList {α : Type} (lt : α → α → Bool) (low high : α) : List α → List α
  | [] => []
  | x :: xs =>
      if lt x low = true then rangeList lt low high xs
      else if lt x high = true then x :: rangeList lt low high xs
      else rangeList lt low high xs

/-- `collections_sorted_map_retain` / `collections_sorted_set_retain` filter
    loop (`collections.x:831-843,1214-1225`, also `deque_retain`). -/
def retainList {α : Type} (p : α → Bool) : List α → List α
  | [] => []
  | x :: xs => if p x = true then x :: retainList p xs else retainList p xs

theorem collections_first_last_contract {α : Type} :
    (∀ l : List α, optFirst l = none ↔ l = []) ∧
    (∀ (pre : List α) (x : α), optLast (pre ++ [x]) = some x) := by
  constructor
  · intro l
    cases l with
    | nil => simp [optFirst]
    | cons x xs => simp [optFirst]
  · intro pre x
    induction pre with
    | nil => rfl
    | cons y ys ih =>
        cases ys with
        | nil => rfl
        | cons z zs =>
            show optLast ((z :: zs) ++ [x]) = some x
            exact ih

theorem collections_pop_contract {α : Type} :
    popFirstOpt ([] : List α) = (none, []) ∧
    (∀ (x : α) (xs : List α), popFirstOpt (x :: xs) = (some x, xs)) ∧
    (∀ (pre : List α) (x : α), popLastOpt (pre ++ [x]) = (some x, pre)) := by
  refine ⟨rfl, ?_, ?_⟩
  · intro x xs; rfl
  · intro pre x
    induction pre with
    | nil => rfl
    | cons y ys ih =>
        cases ys with
        | nil => rfl
        | cons z zs =>
            show (let r := popLastOpt ((z :: zs) ++ [x]); (r.1, y :: r.2)) =
              (some x, y :: z :: zs)
            rw [ih]

theorem collections_splitOff_mem_iff {α : Type} (lt : α → α → Bool)
    (pivot : α) (l : List α) (z : α) :
    (z ∈ (splitOffList lt pivot l).1 ↔ z ∈ l ∧ lt z pivot = true) ∧
    (z ∈ (splitOffList lt pivot l).2 ↔ z ∈ l ∧ lt z pivot = false) := by
  induction l with
  | nil => simp [splitOffList]
  | cons x xs ih =>
      unfold splitOffList
      by_cases h : lt x pivot = true
      · rw [ite_eq_left h]
        constructor
        · constructor
          · intro hz
            rw [List.mem_cons] at hz
            rcases hz with hzx | hzxs
            · rw [hzx]; exact ⟨List.mem_cons.mpr (Or.inl rfl), h⟩
            · have hx := (ih.1).mp hzxs
              exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2⟩
          · rintro ⟨hz, hlt⟩
            rw [List.mem_cons] at hz
            rcases hz with hzx | hzxs
            · rw [hzx]; exact List.mem_cons.mpr (Or.inl rfl)
            · exact List.mem_cons.mpr (Or.inr ((ih.1).mpr ⟨hzxs, hlt⟩))
        · constructor
          · intro hz
            have hx := (ih.2).mp hz
            exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2⟩
          · rintro ⟨hz, hlt⟩
            rw [List.mem_cons] at hz
            rcases hz with hzx | hzxs
            · rw [hzx] at hlt
              rw [h] at hlt
              exact absurd hlt (by decide)
            · exact (ih.2).mpr ⟨hzxs, hlt⟩
      · rw [ite_eq_right h]
        have hf : lt x pivot = false := by
          cases hb : lt x pivot <;> simp_all
        constructor
        · constructor
          · intro hz
            have hx := (ih.1).mp hz
            exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2⟩
          · rintro ⟨hz, hlt⟩
            rw [List.mem_cons] at hz
            rcases hz with hzx | hzxs
            · rw [hzx] at hlt
              exact absurd hlt h
            · exact (ih.1).mpr ⟨hzxs, hlt⟩
        · constructor
          · intro hz
            rw [List.mem_cons] at hz
            rcases hz with hzx | hzxs
            · rw [hzx]; exact ⟨List.mem_cons.mpr (Or.inl rfl), hf⟩
            · have hx := (ih.2).mp hzxs
              exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2⟩
          · rintro ⟨hz, hlt⟩
            rw [List.mem_cons] at hz
            rcases hz with hzx | hzxs
            · rw [hzx]; exact List.mem_cons.mpr (Or.inl rfl)
            · exact List.mem_cons.mpr (Or.inr ((ih.2).mpr ⟨hzxs, hlt⟩))

theorem collections_splitOff_lengths {α : Type} (lt : α → α → Bool)
    (pivot : α) (l : List α) :
    (splitOffList lt pivot l).1.length + (splitOffList lt pivot l).2.length = l.length := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
      unfold splitOffList
      by_cases h : lt x pivot = true
      · rw [ite_eq_left h]
        show (x :: (splitOffList lt pivot xs).1).length +
          (splitOffList lt pivot xs).2.length = (x :: xs).length
        simp only [List.length_cons]
        omega
      · rw [ite_eq_right h]
        show (splitOffList lt pivot xs).1.length +
          (x :: (splitOffList lt pivot xs).2).length = (x :: xs).length
        simp only [List.length_cons]
        omega

theorem collections_rangeList_mem_iff {α : Type} (lt : α → α → Bool)
    (low high : α) (l : List α) (z : α) :
    z ∈ rangeList lt low high l ↔
      z ∈ l ∧ lt z low = false ∧ lt z high = true := by
  induction l with
  | nil => simp [rangeList]
  | cons x xs ih =>
      unfold rangeList
      by_cases hl : lt x low = true
      · rw [ite_eq_left hl]
        constructor
        · intro hz
          have hx := ih.mp hz
          exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2.1, hx.2.2⟩
        · rintro ⟨hz, hlo, hhi⟩
          rw [List.mem_cons] at hz
          rcases hz with hzx | hzxs
          · rw [hzx] at hlo
            rw [hl] at hlo
            exact absurd hlo (by decide)
          · exact ih.mpr ⟨hzxs, hlo, hhi⟩
      · rw [ite_eq_right hl]
        have hlf : lt x low = false := by cases hb : lt x low <;> simp_all
        by_cases hh : lt x high = true
        · rw [ite_eq_left hh]
          constructor
          · intro hz
            rw [List.mem_cons] at hz
            rcases hz with hzx | hzxs
            · rw [hzx]; exact ⟨List.mem_cons.mpr (Or.inl rfl), hlf, hh⟩
            · have hx := ih.mp hzxs
              exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2.1, hx.2.2⟩
          · rintro ⟨hz, hlo, hhi⟩
            rw [List.mem_cons] at hz
            rcases hz with hzx | hzxs
            · rw [hzx]; exact List.mem_cons.mpr (Or.inl rfl)
            · exact List.mem_cons.mpr (Or.inr (ih.mpr ⟨hzxs, hlo, hhi⟩))
        · rw [ite_eq_right hh]
          constructor
          · intro hz
            have hx := ih.mp hz
            exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2.1, hx.2.2⟩
          · rintro ⟨hz, hlo, hhi⟩
            rw [List.mem_cons] at hz
            rcases hz with hzx | hzxs
            · rw [hzx] at hhi
              exact absurd hhi hh
            · exact ih.mpr ⟨hzxs, hlo, hhi⟩

theorem collections_retainList_mem_iff {α : Type} (p : α → Bool)
    (l : List α) (z : α) :
    z ∈ retainList p l ↔ z ∈ l ∧ p z = true := by
  induction l with
  | nil => simp [retainList]
  | cons x xs ih =>
      unfold retainList
      by_cases hp : p x = true
      · rw [ite_eq_left hp]
        constructor
        · intro hz
          rw [List.mem_cons] at hz
          rcases hz with hzx | hzxs
          · rw [hzx]; exact ⟨List.mem_cons.mpr (Or.inl rfl), hp⟩
          · have hx := ih.mp hzxs
            exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2⟩
        · rintro ⟨hz, hpz⟩
          rw [List.mem_cons] at hz
          rcases hz with hzx | hzxs
          · rw [hzx]; exact List.mem_cons.mpr (Or.inl rfl)
          · exact List.mem_cons.mpr (Or.inr (ih.mpr ⟨hzxs, hpz⟩))
      · rw [ite_eq_right hp]
        constructor
        · intro hz
          have hx := ih.mp hz
          exact ⟨List.mem_cons.mpr (Or.inr hx.1), hx.2⟩
        · rintro ⟨hz, hpz⟩
          rw [List.mem_cons] at hz
          rcases hz with hzx | hzxs
          · rw [hzx] at hpz
            exact absurd hpz hp
          · exact ih.mpr ⟨hzxs, hpz⟩

theorem collections_retainList_length_le {α : Type} (p : α → Bool)
    (l : List α) :
    (retainList p l).length ≤ l.length := by
  induction l with
  | nil => simp [retainList]
  | cons x xs ih =>
      unfold retainList
      by_cases hp : p x = true
      · rw [ite_eq_left hp]; simp only [List.length_cons]; omega
      · rw [ite_eq_right hp]; simp only [List.length_cons]; omega

/-- Forward search for the first set flag
    (`collections_bit_set_find_first`, `collections.x:869-878`), carrying the
    current index. -/
def bitFindFirstFrom (i : Nat) : List Bool → Option Nat
  | [] => none
  | b :: bs => if b = true then some i else bitFindFirstFrom (i + 1) bs

def bitFindFirst (flags : List Bool) : Option Nat := bitFindFirstFrom 0 flags

/-- Backward search for the last set flag
    (`collections_bit_set_find_last`, `collections.x:880-889`), expressed via
    the forward search on the reversed flag list. -/
def bitFindLast (flags : List Bool) : Option Nat :=
  match bitFindFirst flags.reverse with
  | some j => some (flags.length - 1 - j)
  | none => none

theorem collections_bitFindFirstFrom_none_iff (i : Nat) (flags : List Bool) :
    bitFindFirstFrom i flags = none ↔ ∀ b, b ∈ flags → b = false := by
  induction flags generalizing i with
  | nil => simp [bitFindFirstFrom]
  | cons a as ih =>
      unfold bitFindFirstFrom
      by_cases ha : a = true
      · rw [ite_eq_left ha]
        constructor
        · intro h
          exact absurd h (Option.some_ne_none i)
        · intro Hall
          have hmem : a ∈ a :: as := List.mem_cons.mpr (Or.inl rfl)
          have := Hall a hmem
          rw [ha] at this
          exact absurd this (by decide)
      · rw [ite_eq_right ha]
        have haf : a = false := by cases hb : a <;> simp_all
        constructor
        · intro h b hb
          rw [List.mem_cons] at hb
          rcases hb with rfl | hb
          · exact haf
          · exact (ih (i + 1)).mp h b hb
        · intro Hall
          exact (ih (i + 1)).mpr
            (fun b hb => Hall b (List.mem_cons.mpr (Or.inr hb)))

theorem collections_bitFindFirst_none_iff (flags : List Bool) :
    bitFindFirst flags = none ↔ ∀ b, b ∈ flags → b = false :=
  collections_bitFindFirstFrom_none_iff 0 flags

theorem collections_bitFindFirstFrom_some_spec (i : Nat) (flags : List Bool)
    {j : Nat} (h : bitFindFirstFrom i flags = some j) :
    i ≤ j ∧ j < i + flags.length ∧ flags[j - i]? = some true := by
  induction flags generalizing i j with
  | nil => simp [bitFindFirstFrom] at h
  | cons a as ih =>
      unfold bitFindFirstFrom at h
      by_cases ha : a = true
      · rw [ite_eq_left ha] at h
        have hj : j = i := (Option.some.inj h).symm
        subst hj
        refine ⟨by omega, by simp, ?_⟩
        simp [ha]
      · rw [ite_eq_right ha] at h
        have hrec := ih (i + 1) h
        rcases hrec with ⟨hle, hlt, hget⟩
        refine ⟨by omega, by simp only [List.length_cons]; omega, ?_⟩
        have hsub : j - i = (j - (i + 1)) + 1 := by omega
        rw [hsub, List.getElem?_cons_succ]
        exact hget

theorem collections_bitFindFirst_some_spec (flags : List Bool) {j : Nat}
    (h : bitFindFirst flags = some j) :
    j < flags.length ∧ flags[j]? = some true := by
  have hrec := collections_bitFindFirstFrom_some_spec 0 flags h
  rcases hrec with ⟨_, hlt, hget⟩
  exact ⟨by simpa using hlt, by simpa using hget⟩

theorem collections_bitFindLast_none_iff (flags : List Bool) :
    bitFindLast flags = none ↔ ∀ b, b ∈ flags → b = false := by
  unfold bitFindLast
  cases h : bitFindFirst flags.reverse with
  | none =>
      dsimp only
      constructor
      · intro _ b hb
        have h1 := (collections_bitFindFirst_none_iff flags.reverse).mp h
        exact h1 b (List.mem_reverse.mpr hb)
      · intro _
        rfl
  | some j =>
      dsimp only
      constructor
      · intro hne
        exact absurd hne (Option.some_ne_none _)
      · intro Hall
        have h1 : bitFindFirst flags.reverse = none :=
          (collections_bitFindFirst_none_iff _).mpr
            (fun b hb => Hall b (List.mem_reverse.mp hb))
        rw [h] at h1
        exact absurd h1 (Option.some_ne_none j)

theorem collections_bitFindLast_some_spec (flags : List Bool) {j : Nat}
    (h : bitFindLast flags = some j) :
    j < flags.length ∧ flags[j]? = some true := by
  unfold bitFindLast at h
  cases hfirst : bitFindFirst flags.reverse with
  | none =>
      rw [hfirst] at h
      dsimp only at h
      exact absurd h.symm (Option.some_ne_none j)
  | some k =>
      rw [hfirst] at h
      dsimp only at h
      have hjk : j = flags.length - 1 - k := (Option.some.inj h).symm
      have hspec := collections_bitFindFirst_some_spec flags.reverse hfirst
      rcases hspec with ⟨hklt, hkget⟩
      have hklt' : k < flags.length := by simpa using hklt
      have hgetrev : flags.reverse[k]? = some true := hkget
      rw [List.getElem?_reverse hklt'] at hgetrev
      subst hjk
      refine ⟨?_, hgetrev⟩
      omega

/-! ## 4. `ptrx.x` — alignment-offset and address-helper contracts -/

/-- `ptrx_align_offset` (`ptrx.x:187-193`) over a byte address `pos * 8`.
    Normalising the signed remainder into `[0, align)` before computing the
    offset is exactly the Euclidean remainder used here for positive `align`. -/
def alignOffset (pos align : Int) : Option Int :=
  if align ≤ 0 then none
  else if pos * 8 % align = 0 then some 0
  else some (align - pos * 8 % align)

/-- `ptrx_is_aligned_to` (`ptrx.x:182-185`): `none` models the positive
    alignment guard; positive alignment checks `(pos * 8) % align == 0`. -/
def isAlignedTo (pos align : Int) : Option Bool :=
  if align ≤ 0 then none
  else some (decide (pos * 8 % align = 0))

theorem ptrx_align_offset_aligns (pos align off : Int) (halign : 0 < align)
    (hoff : alignOffset pos align = some off) :
    (pos * 8 + off) % align = 0 := by
  unfold alignOffset at hoff
  have hnot : ¬ align ≤ 0 := by omega
  rw [ite_eq_right hnot] at hoff
  by_cases hrem : pos * 8 % align = 0
  · rw [ite_eq_left hrem] at hoff
    have hook : off = 0 := (Option.some.inj hoff).symm
    subst hook
    simpa using hrem
  · rw [ite_eq_right hrem] at hoff
    have hook : off = align - pos * 8 % align := (Option.some.inj hoff).symm
    subst hook
    let q := pos * 8 / align
    have hnonneg : 0 ≤ pos * 8 % align := Int.emod_nonneg _ (by omega : align ≠ 0)
    have hlt : pos * 8 % align < align := Int.emod_lt_of_pos _ halign
    have hdecomp : pos * 8 = align * q + pos * 8 % align := by
      have hdef := Int.emod_def (pos * 8) align
      rw [hdef]
      simp only [q]
      omega
    have hsum : pos * 8 + (align - pos * 8 % align) = align * (q + 1) := by
      have hrr : pos * 8 % align + (align - pos * 8 % align) = align := by omega
      have hmul : align * (q + 1) = align * q + align := by
        rw [Int.mul_add, Int.mul_one]
      rw [hmul]
      omega
    rw [hsum, Int.emod_eq_zero_of_dvd]
    exact ⟨q + 1, by rw [Int.mul_comm]⟩

theorem ptrx_aligned_iff_offset_zero (pos align : Int) (halign : 0 < align) :
    isAlignedTo pos align = some true ↔ alignOffset pos align = some 0 := by
  unfold isAlignedTo alignOffset
  have hnot : ¬ align ≤ 0 := by omega
  rw [ite_eq_right hnot, ite_eq_right hnot]
  by_cases hrem : pos * 8 % align = 0
  · rw [ite_eq_left hrem]
    constructor
    · intro _; rfl
    · intro _; simp [hrem]
  · rw [ite_eq_right hrem]
    constructor
    · intro h
      have htrue : decide (pos * 8 % align = 0) = true := Option.some.inj h
      exact absurd (of_decide_eq_true htrue) hrem
    · intro h
      have heq : align - pos * 8 % align = 0 := Option.some.inj h
      exfalso
      have hnonneg : 0 ≤ pos * 8 % align := Int.emod_nonneg _ (by omega : align ≠ 0)
      have hlt : pos * 8 % align < align := Int.emod_lt_of_pos _ halign
      omega

/-- Minimal `NonNull<T>` model carrying the shared item list and position. -/
structure NNPtr (α : Type) where
  items : List α
  pos : Int

def nnOffset {α : Type} (p : NNPtr α) (c : Int) : NNPtr α :=
  { p with pos := p.pos + c }

def nnWrappingAdd {α : Type} (p : NNPtr α) (c : Int) : NNPtr α := nnOffset p c
def nnWrappingSub {α : Type} (p : NNPtr α) (c : Int) : NNPtr α := nnOffset p (-c)
def nnByteAdd {α : Type} (p : NNPtr α) (c : Int) : NNPtr α := nnOffset p c
def nnByteSub {α : Type} (p : NNPtr α) (c : Int) : NNPtr α := nnOffset p (-c)
def nnByteOffset {α : Type} (p : NNPtr α) (c : Int) : NNPtr α := nnOffset p c
def nnWrappingByteAdd {α : Type} (p : NNPtr α) (c : Int) : NNPtr α := nnOffset p c
def nnWrappingByteSub {α : Type} (p : NNPtr α) (c : Int) : NNPtr α := nnOffset p (-c)
def nnWrappingByteOffset {α : Type} (p : NNPtr α) (c : Int) : NNPtr α := nnOffset p c
def nnWrappingOffset {α : Type} (p : NNPtr α) (c : Int) : NNPtr α := nnOffset p c

/-- Uncovered NonNull offset aliases (`ptrx.x:395-429`) all delegate to
    `ptrx_nonnull_offset` with the corresponding signed count. -/
theorem ptrx_nonnull_offset_aliases {α : Type} (p : NNPtr α) (c : Int) :
    nnWrappingAdd p c = nnOffset p c ∧
    nnWrappingSub p c = nnOffset p (-c) ∧
    nnByteAdd p c = nnOffset p c ∧
    nnByteSub p c = nnOffset p (-c) ∧
    nnByteOffset p c = nnOffset p c ∧
    nnWrappingByteAdd p c = nnOffset p c ∧
    nnWrappingByteSub p c = nnOffset p (-c) ∧
    nnWrappingByteOffset p c = nnOffset p c ∧
    nnWrappingOffset p c = nnOffset p c := by
  simp [nnWrappingAdd, nnWrappingSub, nnByteAdd, nnByteSub, nnByteOffset,
    nnWrappingByteAdd, nnWrappingByteSub, nnWrappingByteOffset, nnWrappingOffset]

/-- Minimal `Ptr<T>` model for address-helper round-trips. -/
structure PtrM (α : Type) where
  items : List α
  pos : Int

def mapAddr {α : Type} (p : PtrM α) (a : Int) : PtrM α := { p with pos := a }
def withAddr {α : Type} (p : PtrM α) (a : Int) : PtrM α := mapAddr p a
def exposeProv {α : Type} (p : PtrM α) : Int := p.pos


def nnMapAddr {α : Type} (p : NNPtr α) (a : Int) : NNPtr α := { p with pos := a }
def nnWithAddr {α : Type} (p : NNPtr α) (a : Int) : NNPtr α := nnMapAddr p a
def nnExpose {α : Type} (p : NNPtr α) : Int := p.pos


theorem ptrx_addr_roundtrip_contract {α : Type} (p : PtrM α) (a b : Int) :
    mapAddr (mapAddr p a) b = mapAddr p b ∧
    exposeProv (withAddr p a) = a ∧
    mapAddr p (exposeProv p) = p := by
  simp [mapAddr, withAddr, exposeProv]

theorem ptrx_nonnull_addr_roundtrip_contract {α : Type} (p : NNPtr α) (a b : Int) :
    nnMapAddr (nnMapAddr p a) b = nnMapAddr p b ∧
    nnExpose (nnWithAddr p a) = a ∧
    nnMapAddr p (nnExpose p) = p := by
  simp [nnMapAddr, nnWithAddr, nnExpose]

/-! ## 5. `miscx.x` — include intrinsics and feature-detection checks -/

/-- Abstract filesystem read result used by the include intrinsics. -/
inductive ReadResult (α : Type)
  | ok (value : α)
  | error (message : List Char)

/-- `miscx_include_str` (`miscx.x:432-437`): success yields the file text;
    the error branch models `_runtime_fail` as `none`. -/
def includeStr : ReadResult (List Char) → Option (List Char)
  | .ok text => some text
  | .error _ => none

/-- `miscx_include_bytes` (`miscx.x:438-443`): success yields the file bytes;
    the error branch models `_runtime_fail` as `none`. -/
def includeBytes : ReadResult (List Nat) → Option (List Nat)
  | .ok data => some data
  | .error _ => none

/-- `miscx_include` (`miscx.x:444`) delegates to `miscx_include_str`. -/
def includeModel (r : ReadResult (List Char)) : Option (List Char) := includeStr r

theorem miscx_include_contract (text : List Char) (data : List Nat)
    (msg : List Char) :
    includeStr (.ok text) = some text ∧
    includeStr (.error msg) = none ∧
    includeBytes (.ok data) = some data ∧
    includeBytes (.error msg) = none ∧
    includeModel (.ok text) = some text ∧
    includeModel (.error msg) = none := by
  simp [includeStr, includeBytes, includeModel]

/-- `miscx_is_x86_feature_detected` (`miscx.x:469`) abstracted as membership
    in the runtime-reported feature set. -/
def featureDetected (features : List String) (name : String) : Bool :=
  decide (name ∈ features)

theorem miscx_feature_detected_iff (features : List String) (name : String) :
    featureDetected features name = true ↔ name ∈ features := by
  unfold featureDetected
  exact ⟨of_decide_eq_true, decide_eq_true⟩

theorem miscx_feature_detected_cons (f : String) (fs : List String) (name : String) :
    featureDetected [] name = false ∧
    (featureDetected (f :: fs) name = true ↔ name = f ∨ name ∈ fs) := by
  constructor
  · simp [featureDetected]
  · unfold featureDetected
    constructor
    · intro h
      exact List.mem_cons.mp (of_decide_eq_true h)
    · intro h
      exact decide_eq_true (List.mem_cons.mpr h)

theorem miscx_feature_detected_append (a b : List String) (name : String) :
    featureDetected (a ++ b) name = true ↔
      featureDetected a name = true ∨ featureDetected b name = true := by
  rw [miscx_feature_detected_iff, miscx_feature_detected_iff,
    miscx_feature_detected_iff]
  exact List.mem_append

end XDesign.Stdlib.CoreMathMore
