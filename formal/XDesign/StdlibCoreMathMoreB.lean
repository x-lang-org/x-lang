/-
  XDesign.Stdlib.CoreMathMoreB
  ----------------------------
  Lean 4 core-only (`Init`) contract models for a second wave of pure
  surfaces of the X standard library core modules:

  * `stdlib/core/math/math.x`       — integer min/max/clamp, checked
                                      add/sub/negate, saturating, wrapping and
                                      overflowing 64-bit arithmetic;
  * `stdlib/core/math/bits.x`       — 16-bit limb extraction / join4,
                                      unsigned comparison, bit_floor/bit_ceil,
                                      next_power_of_two and single-bit width
                                      counting;
  * `stdlib/core/data/collections.x` — BitSet pointwise algebra (union,
                                      intersection, difference, symmetric
                                      difference, with-variants, subset /
                                      superset checks and to_list);
  * `stdlib/core/lang/ptrx.x`       — alignment-offset minimality, offset-from
                                      algebra and NonNull swap;
  * `stdlib/core/lang/miscx.x`      — xorshift32 draws used by
                                      random_sample / random_fill_bytes,
                                      pointer-mask bitwise laws and full
                                      error-kind mapping.

  See `formal/ProofLedgerCoreMathMoreB.md` for source line references,
  complementarity with the existing ledgers, exact law list and honest gaps.
  The development uses Lean 4 core `Init` only; branching proofs use `by_cases`
  together with `ite_eq_left` / `ite_eq_right` and `omega`.
-/
import Init

namespace XDesign.Stdlib.CoreMathMoreB

/-! ## 1. `math.x` — integer clamp, checked, saturating, wrapping and overflowing -/

/-- Signed 64-bit bounds (`limits.INTEGER_MIN` / `limits.INTEGER_MAX`). -/
abbrev IMIN : Int := -9223372036854775808
abbrev IMAX : Int := 9223372036854775807
abbrev inRange (x : Int) : Prop := IMIN ≤ x ∧ x ≤ IMAX

/-- `math_min` (`math.x:231-236`) on signed integers. -/
def mathMin (a b : Int) : Int := if a ≤ b then a else b

/-- `math_max` (`math.x:238-243`) on signed integers. -/
def mathMax (a b : Int) : Int := if a ≥ b then a else b

theorem math_min_laws (a b : Int) :
    mathMin a b ≤ a ∧ mathMin a b ≤ b ∧ mathMin a b = mathMin b a ∧
    mathMin a a = a := by
  unfold mathMin
  by_cases hab : a ≤ b
  · rw [ite_eq_left hab]
    constructor
    · omega
    constructor
    · omega
    constructor
    · by_cases hba : b ≤ a
      · rw [ite_eq_left hba]
        omega
      · rw [ite_eq_right hba]
    · rw [ite_eq_left (by omega : a ≤ a)]
  · rw [ite_eq_right hab]
    have hba : b ≤ a := by omega
    rw [ite_eq_left hba]
    constructor
    · omega
    constructor
    · omega
    constructor
    · rfl
    · rw [ite_eq_left (by omega : a ≤ a)]

theorem math_max_laws (a b : Int) :
    a ≤ mathMax a b ∧ b ≤ mathMax a b ∧ mathMax a b = mathMax b a ∧
    mathMax a a = a := by
  unfold mathMax
  by_cases hab : a ≥ b
  · rw [ite_eq_left hab]
    constructor
    · omega
    constructor
    · omega
    constructor
    · by_cases hba : b ≥ a
      · rw [ite_eq_left hba]
        omega
      · rw [ite_eq_right hba]
    · rw [ite_eq_left (by omega : a ≥ a)]
  · rw [ite_eq_right hab]
    have hba : b ≥ a := by omega
    rw [ite_eq_left hba]
    constructor
    · omega
    constructor
    · omega
    constructor
    · rfl
    · rw [ite_eq_left (by omega : a ≥ a)]

/-- `math_clamp` (`math.x:245-256`) over signed integers; `none` models the
    `low > high` `_runtime_fail`. -/
def mathClamp (v low high : Int) : Option Int :=
  if low > high then none
  else if v < low then some low
  else if v > high then some high
  else some v

theorem math_clamp_in_range (v low high : Int) (h : low ≤ high) :
    ∃ w, mathClamp v low high = some w ∧ low ≤ w ∧ w ≤ high := by
  unfold mathClamp
  rw [ite_eq_right (by omega : ¬ low > high)]
  by_cases h1 : v < low
  · rw [ite_eq_left h1]
    exact ⟨low, rfl, by omega, h⟩
  · rw [ite_eq_right h1]
    by_cases h2 : v > high
    · rw [ite_eq_left h2]
      exact ⟨high, rfl, by omega, by omega⟩
    · rw [ite_eq_right h2]
      exact ⟨v, rfl, by omega, by omega⟩

theorem math_clamp_contract (v low high : Int) (h : low ≤ high) :
    (low ≤ v → v ≤ high → mathClamp v low high = some v) ∧
    (v < low → mathClamp v low high = some low) ∧
    (v > high → mathClamp v low high = some high) ∧
    (∀ w, mathClamp v low high = some w → low ≤ w ∧ w ≤ high) := by
  unfold mathClamp
  rw [ite_eq_right (by omega : ¬ low > high)]
  constructor
  · intro h1 h2
    rw [ite_eq_right (by omega : ¬ v < low)]
    rw [ite_eq_right (by omega : ¬ v > high)]
  constructor
  · intro h1
    rw [ite_eq_left h1]
  constructor
  · intro h2
    rw [ite_eq_right (by omega : ¬ v < low), ite_eq_left h2]
  · intro w hw
    by_cases h1 : v < low
    · rw [ite_eq_left h1] at hw
      injection hw with hw
      subst hw
      exact ⟨by omega, h⟩
    · rw [ite_eq_right h1] at hw
      by_cases h2 : v > high
      · rw [ite_eq_left h2] at hw
        injection hw with hw
        subst hw
        exact ⟨by omega, by omega⟩
      · rw [ite_eq_right h2] at hw
        injection hw with hw
        subst hw
        exact ⟨by omega, by omega⟩

/-- `math_checked_add` (`math.x:268-277`) transcribed with source guards. -/
def checkedAdd (a b : Int) : Option Int :=
  if b > 0 ∧ a > IMAX - b then none
  else if b < 0 ∧ a < IMIN - b then none
  else some (a + b)

theorem math_checkedAdd_spec (a b : Int) (ha : inRange a) (hb : inRange b) :
    checkedAdd a b = (if inRange (a + b) then some (a + b) else none) := by
  have _ := hb
  unfold inRange at ha hb
  unfold checkedAdd
  by_cases hgt : a + b > IMAX
  · have h1 : b > 0 ∧ a > IMAX - b := by omega
    rw [ite_eq_left h1]
    have hin : ¬ inRange (a + b) := by unfold inRange; omega
    rw [ite_eq_right hin]
  · have h1 : ¬ (b > 0 ∧ a > IMAX - b) := by omega
    rw [ite_eq_right h1]
    by_cases hlt : a + b < IMIN
    · have h2 : b < 0 ∧ a < IMIN - b := by omega
      rw [ite_eq_left h2]
      have hin : ¬ inRange (a + b) := by unfold inRange; omega
      rw [ite_eq_right hin]
    · have h2 : ¬ (b < 0 ∧ a < IMIN - b) := by omega
      rw [ite_eq_right h2]
      have hin : inRange (a + b) := by unfold inRange; omega
      rw [ite_eq_left hin]

/-- `math_checked_sub` (`math.x:278-287`) transcribed with source guards. -/
def checkedSub (a b : Int) : Option Int :=
  if b > 0 ∧ a < IMIN + b then none
  else if b < 0 ∧ a > IMAX + b then none
  else some (a - b)

theorem math_checkedSub_spec (a b : Int) (ha : inRange a) (hb : inRange b) :
    checkedSub a b = (if inRange (a - b) then some (a - b) else none) := by
  have _ := hb
  unfold inRange at ha hb
  unfold checkedSub
  by_cases hlt : a - b < IMIN
  · have h1 : b > 0 ∧ a < IMIN + b := by omega
    rw [ite_eq_left h1]
    have hin : ¬ inRange (a - b) := by unfold inRange; omega
    rw [ite_eq_right hin]
  · have h1 : ¬ (b > 0 ∧ a < IMIN + b) := by omega
    rw [ite_eq_right h1]
    by_cases hgt : a - b > IMAX
    · have h2 : b < 0 ∧ a > IMAX + b := by omega
      rw [ite_eq_left h2]
      have hin : ¬ inRange (a - b) := by unfold inRange; omega
      rw [ite_eq_right hin]
    · have h2 : ¬ (b < 0 ∧ a > IMAX + b) := by omega
      rw [ite_eq_right h2]
      have hin : inRange (a - b) := by unfold inRange; omega
      rw [ite_eq_left hin]

/-- `math_checked_negate` (`math.x:288-293`). -/
def checkedNegate (a : Int) : Option Int :=
  if a = IMIN then none else some (-a)

theorem math_checkedNegate_spec (a : Int) (ha : inRange a) :
    checkedNegate a = (if a = IMIN then none else some (-a)) ∧
    (a ≠ IMIN → inRange (-a)) := by
  constructor
  · rfl
  · intro hne
    unfold inRange at ha ⊢
    unfold IMIN IMAX at *
    omega

/-- `math_saturating_add` (`math.x:354-365`). -/
def saturatingAdd (a b : Int) : Int :=
  match checkedAdd a b with
  | some v => v
  | none => if b > 0 then IMAX else IMIN

theorem math_saturatingAdd_contract (a b : Int) (ha : inRange a) (hb : inRange b) :
    inRange (saturatingAdd a b) ∧
    saturatingAdd a b =
      (if inRange (a + b) then a + b else if b > 0 then IMAX else IMIN) := by
  have hspec := math_checkedAdd_spec a b ha hb
  unfold saturatingAdd
  rw [hspec]
  by_cases hin : inRange (a + b)
  · rw [ite_eq_left hin]
    dsimp only
    rw [ite_eq_left hin]
    constructor
    · exact hin
    · rfl
  · rw [ite_eq_right hin]
    dsimp only
    rw [ite_eq_right hin]
    constructor
    · by_cases hbpos : b > 0
      · rw [ite_eq_left hbpos]
        simp only [inRange, IMIN, IMAX]
        omega
      · rw [ite_eq_right hbpos]
        simp only [inRange, IMIN, IMAX]
        omega
    · rfl

/-- `math_saturating_sub` (`math.x:367-378`). -/
def saturatingSub (a b : Int) : Int :=
  match checkedSub a b with
  | some v => v
  | none => if b > 0 then IMIN else IMAX

theorem math_saturatingSub_contract (a b : Int) (ha : inRange a) (hb : inRange b) :
    inRange (saturatingSub a b) ∧
    saturatingSub a b =
      (if inRange (a - b) then a - b else if b > 0 then IMIN else IMAX) := by
  have hspec := math_checkedSub_spec a b ha hb
  unfold saturatingSub
  rw [hspec]
  by_cases hin : inRange (a - b)
  · rw [ite_eq_left hin]
    dsimp only
    rw [ite_eq_left hin]
    constructor
    · exact hin
    · rfl
  · rw [ite_eq_right hin]
    dsimp only
    rw [ite_eq_right hin]
    constructor
    · by_cases hbpos : b > 0
      · rw [ite_eq_left hbpos]
        simp only [inRange, IMIN, IMAX]
        omega
      · rw [ite_eq_right hbpos]
        simp only [inRange, IMIN, IMAX]
        omega
    · rfl

/-- `math_saturating_negate` (`math.x:393-398`). -/
def saturatingNegate (a : Int) : Int :=
  if a = IMIN then IMAX else -a

theorem math_saturatingNegate_contract (a : Int) (ha : inRange a) :
    inRange (saturatingNegate a) ∧
    (a = IMIN → saturatingNegate a = IMAX) ∧
    (a ≠ IMIN → saturatingNegate a = -a) := by
  unfold saturatingNegate
  by_cases h : a = IMIN
  · rw [ite_eq_left h]
    refine ⟨?_, fun _ => rfl, fun hne => absurd h hne⟩
    unfold inRange IMIN IMAX
    omega
  · rw [ite_eq_right h]
    refine ⟨?_, fun heq => absurd heq h, fun _ => rfl⟩
    unfold inRange at ha ⊢
    unfold IMIN IMAX at *
    omega

/-- 64-bit wrapping arithmetic: map through the non-negative residue modulo
    `2^64` and interpret residues in `[2^63, 2^64)` as negative. -/
abbrev TWO63 : Int := 9223372036854775808
abbrev TWO64 : Int := 18446744073709551616
def fromBits (r : Int) : Int := if r < TWO63 then r else r - TWO64
def wrapSigned (x : Int) : Int := fromBits (x % TWO64)

theorem math_wrapSigned_range (x : Int) : inRange (wrapSigned x) := by
  unfold wrapSigned fromBits
  have hnn : 0 ≤ x % TWO64 := Int.emod_nonneg x (by decide : TWO64 ≠ 0)
  have hlt : x % TWO64 < TWO64 := Int.emod_lt_of_pos x (by decide : 0 < TWO64)
  by_cases hc : x % TWO64 < TWO63
  · rw [ite_eq_left hc]
    simp only [inRange, IMIN, IMAX, TWO63, TWO64] at *
    omega
  · rw [ite_eq_right hc]
    simp only [inRange, IMIN, IMAX, TWO63, TWO64] at *
    omega

theorem math_wrapSigned_eq_of_inRange (x : Int) (h : inRange x) : wrapSigned x = x := by
  unfold wrapSigned fromBits
  have hx := h
  simp only [inRange, IMIN, IMAX] at hx
  by_cases hpos : 0 ≤ x
  · have hlt : x < TWO64 := by
      simp only [TWO64]; omega
    have hmod : x % TWO64 = x := Int.emod_eq_of_lt hpos hlt
    rw [hmod]
    have hlt63 : x < TWO63 := by
      simp only [TWO63]; omega
    rw [ite_eq_left hlt63]
  · have hneg : x < 0 := by omega
    have hmod : x % TWO64 = x + TWO64 := by
      have hnn : 0 ≤ x + TWO64 := by
        simp only [TWO64]; omega
      have hlt : x + TWO64 < TWO64 := by
        simp only [TWO64]; omega
      have h0 : (x + TWO64) % TWO64 = x + TWO64 := Int.emod_eq_of_lt hnn hlt
      have hstep : (x + TWO64 * 1) % TWO64 = x % TWO64 :=
        Int.add_mul_emod_self_left x TWO64 1
      have hsimp : x + TWO64 * 1 = x + TWO64 := by omega
      rw [hsimp] at hstep
      exact hstep.symm.trans h0
    rw [hmod]
    have hnot : ¬ x + TWO64 < TWO63 := by
      simp only [TWO63, TWO64]; omega
    rw [ite_eq_right hnot]
    simp only [TWO64]; omega

def wrappingAdd (a b : Int) : Int := wrapSigned (a + b)
def wrappingSub (a b : Int) : Int := wrapSigned (a - b)
def wrappingNegate (a : Int) : Int := wrapSigned (-a)

theorem math_wrappingAdd_contract (a b : Int) :
    inRange (wrappingAdd a b) ∧
    (inRange (a + b) → wrappingAdd a b = a + b) ∧
    wrappingAdd a b = wrappingAdd b a := by
  unfold wrappingAdd
  constructor
  · exact math_wrapSigned_range (a + b)
  constructor
  · intro h
    exact math_wrapSigned_eq_of_inRange (a + b) h
  · rw [Int.add_comm a b]

theorem math_wrappingNegate_contract (a : Int) (ha : inRange a) :
    inRange (wrappingNegate a) ∧ wrappingNegate IMIN = IMIN ∧
    (a ≠ IMIN → wrappingNegate a = -a) ∧
    wrappingNegate (wrappingNegate a) = a := by
  have hbound : wrappingNegate IMIN = IMIN := by
    unfold wrappingNegate wrapSigned fromBits
    have hneg : -IMIN = TWO63 := by unfold IMIN TWO63; omega
    have hmod : TWO63 % TWO64 = TWO63 := by
      apply Int.emod_eq_of_lt
      · unfold TWO63; omega
      · unfold TWO63 TWO64; omega
    rw [hneg, hmod]
    rw [ite_eq_right (by unfold TWO63; omega : ¬ TWO63 < TWO63)]
    unfold TWO63 TWO64 IMIN
    omega
  constructor
  · exact math_wrapSigned_range (-a)
  constructor
  · exact hbound
  constructor
  · intro hne
    have hran : inRange (-a) := by
      unfold inRange at ha ⊢
      unfold IMIN IMAX at *
      omega
    exact math_wrapSigned_eq_of_inRange (-a) hran
  · by_cases h : a = IMIN
    · subst h
      rw [hbound]
      exact hbound
    · have hran : inRange (-a) := by
        unfold inRange at ha ⊢
        unfold IMIN IMAX at *
        omega
      have hneg : wrappingNegate a = -a := math_wrapSigned_eq_of_inRange (-a) hran
      have hne2 : -a ≠ IMIN := by
        unfold inRange at ha
        unfold IMIN IMAX at *
        omega
      have hneg2 : wrappingNegate (-a) = -(-a) := by
        have := math_wrapSigned_eq_of_inRange (-(-a)) ?_
        · exact this
        · -- -(-a) = a and ha gives inRange a
          rw [Int.neg_neg]
          exact ha
      rw [hneg, hneg2, Int.neg_neg]

def overflowingAdd (a b : Int) : Int × Bool :=
  match checkedAdd a b with
  | some v => (v, false)
  | none => (wrappingAdd a b, true)

def overflowingNegate (a : Int) : Int × Bool :=
  match checkedNegate a with
  | some v => (v, false)
  | none => (wrappingNegate a, true)

theorem math_overflowingAdd_contract (a b : Int) (ha : inRange a) (hb : inRange b) :
    inRange (overflowingAdd a b).1 ∧
    (inRange (a + b) → overflowingAdd a b = (a + b, false)) ∧
    (¬ inRange (a + b) → overflowingAdd a b = (wrapSigned (a + b), true)) ∧
    ((overflowingAdd a b).2 = true ↔ ¬ inRange (a + b)) := by
  have hspec := math_checkedAdd_spec a b ha hb
  unfold overflowingAdd wrappingAdd
  rw [hspec]
  by_cases hin : inRange (a + b)
  · rw [ite_eq_left hin]
    dsimp only
    constructor
    · exact hin
    constructor
    · intro _; rfl
    constructor
    · intro hnot; exact absurd hin hnot
    · constructor
      · intro h; cases h
      · intro hnot; exact absurd hin hnot
  · rw [ite_eq_right hin]
    dsimp only
    constructor
    · exact math_wrapSigned_range (a + b)
    constructor
    · intro h; exact absurd h hin
    constructor
    · intro _; rfl
    · constructor
      · intro _; exact hin
      · intro _; rfl

theorem math_overflowingNegate_contract (a : Int) (ha : inRange a) :
    inRange (overflowingNegate a).1 ∧
    (a ≠ IMIN → overflowingNegate a = (-a, false)) ∧
    (a = IMIN → overflowingNegate a = (IMIN, true)) ∧
    ((overflowingNegate a).2 = true ↔ a = IMIN) := by
  have hw := math_wrappingNegate_contract a ha
  have hbound : wrappingNegate IMIN = IMIN := hw.2.1
  unfold overflowingNegate checkedNegate
  by_cases h : a = IMIN
  · subst a
    rw [ite_eq_left rfl]
    dsimp only
    rw [hbound]
    refine ⟨?_, ?_, ?_, ?_⟩
    · unfold inRange
      simp only [IMIN, IMAX]
      omega
    · intro hne; exact absurd rfl hne
    · intro _; rfl
    · constructor
      · intro _; rfl
      · intro _; rfl
  · rw [ite_eq_right h]
    dsimp only
    have hrag : wrappingNegate a = -a := hw.2.2.1 h
    have hran : inRange (-a) := (math_checkedNegate_spec a ha).2 h
    refine ⟨?_, ?_, ?_, ?_⟩
    · exact hran
    · intro _; rfl
    · intro heq; exact absurd heq h
    · constructor
      · intro htrue; cases htrue
      · intro heq; exact absurd heq h

/-! ## 2. `bits.x` — limb assembly, unsigned comparison, bit floor/ceil and single-bit width -/

/-- 16-bit limb field `bits_internal_limb` (`bits.x:63-65`) on natural bit
    patterns: `(value >> (16*i)) & 65535 = (value / 65536^i) % 65536`. -/
def limb16 (v i : Nat) : Nat := (v / 65536 ^ i) % 65536

/-- `bits_internal_join4` (`bits.x:67-69`) for bounded limbs: bitwise OR/shift
    equals the base-`65536` positional sum. -/
def join4 (l0 l1 l2 l3 : Nat) : Nat :=
  l0 % 65536 + (l1 % 65536) * 65536 + (l2 % 65536) * 65536 ^ 2 +
    (l3 % 65536) * 65536 ^ 3

theorem bits_join4_limb_roundtrip (v : Nat) (hv : v < 2 ^ 64) :
    join4 (limb16 v 0) (limb16 v 1) (limb16 v 2) (limb16 v 3) = v := by
  unfold join4 limb16
  have hpow2 : (65536 : Nat) ^ 2 = 65536 * 65536 := by decide
  have hpow3 : (65536 : Nat) ^ 3 = 65536 * (65536 * 65536) := by decide
  have hq1 : v / 65536 / 65536 = v / 65536 ^ 2 := by
    rw [Nat.div_div_eq_div_mul, hpow2]
  have hq2 : v / 65536 / 65536 / 65536 = v / 65536 ^ 3 := by
    rw [hq1, Nat.div_div_eq_div_mul, hpow3]
  have h4 : (65536 : Nat) ^ 3 * 65536 = 65536 ^ 4 := by
    rw [← Nat.pow_succ]
  have hconst : (2 : Nat) ^ 64 = 65536 ^ 4 := by decide
  have hq3 : v / 65536 / 65536 / 65536 / 65536 = 0 := by
    rw [hq2, Nat.div_div_eq_div_mul, h4]
    have hlt : v < 65536 ^ 4 := by rw [← hconst]; exact hv
    exact Nat.div_eq_of_lt (by omega)
  have h0 := Nat.div_add_mod v 65536
  have h1 := Nat.div_add_mod (v / 65536) 65536
  have h2 := Nat.div_add_mod (v / 65536 / 65536) 65536
  have h3 := Nat.div_add_mod (v / 65536 / 65536 / 65536) 65536
  simp only [Nat.pow_zero, Nat.div_one, Nat.pow_one]
  omega

theorem bits_join4_lt (l0 l1 l2 l3 : Nat) :
    join4 l0 l1 l2 l3 < 2 ^ 64 := by
  unfold join4
  have m0 := Nat.mod_lt l0 (by decide : 0 < 65536)
  have m1 := Nat.mod_lt l1 (by decide : 0 < 65536)
  have m2 := Nat.mod_lt l2 (by decide : 0 < 65536)
  have m3 := Nat.mod_lt l3 (by decide : 0 < 65536)
  have p2 : (65536 : Nat) ^ 2 = 4294967296 := by decide
  have p3 : (65536 : Nat) ^ 3 = 281474976710656 := by decide
  have p64 : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
  rw [p2, p3, p64]
  omega

/-- Unsigned 64-bit reading of a signed bit pattern (`bits.x:297-301`). -/
def uintVal (x : Int) : Int := x % TWO64

/-- `bits_internal_uint_ge` (`bits.x:297-301`): signed values compared as
    unsigned 64-bit bit patterns. -/
def uintGe (a b : Int) : Bool :=
  if a < 0 ∧ b ≥ 0 then true
  else if a ≥ 0 ∧ b < 0 then false
  else decide (a ≥ b)

theorem bits_uintGe_iff_unsigned (a b : Int) (ha : inRange a) (hb : inRange b) :
    uintGe a b = true ↔ uintVal a ≥ uintVal b := by
  have ha' := ha
  have hb' := hb
  simp only [inRange, IMIN, IMAX] at ha' hb'
  have hnonneg : ∀ x, inRange x → 0 ≤ x → uintVal x = x := by
    intro x hx hpos
    unfold uintVal
    have hx' := hx
    simp only [inRange, IMIN, IMAX] at hx'
    apply Int.emod_eq_of_lt hpos
    simp only [TWO64]
    omega
  have hvalneg : ∀ x, inRange x → x < 0 → uintVal x = x + TWO64 := by
    intro x hx hneg
    unfold uintVal
    have hx' := hx
    simp only [inRange, IMIN, IMAX] at hx'
    have hnn : 0 ≤ x + TWO64 := by simp only [TWO64]; omega
    have hlt : x + TWO64 < TWO64 := by simp only [TWO64]; omega
    have h0 : (x + TWO64) % TWO64 = x + TWO64 := Int.emod_eq_of_lt hnn hlt
    have hstep : (x + TWO64 * 1) % TWO64 = x % TWO64 :=
      Int.add_mul_emod_self_left x TWO64 1
    have hsimp : x + TWO64 * 1 = x + TWO64 := by omega
    rw [hsimp] at hstep
    exact hstep.symm.trans h0
  unfold uintGe
  by_cases hna : a < 0 <;> by_cases hnb : b < 0
  · have ha0 : ¬ (a < 0 ∧ b ≥ 0) := by omega
    have hb0 : ¬ (a ≥ 0 ∧ b < 0) := by omega
    rw [ite_eq_right ha0, ite_eq_right hb0]
    rw [hvalneg a ha hna, hvalneg b hb hnb, decide_eq_true_eq]
    simp only [TWO64]
    omega
  · have ha0 : a < 0 ∧ b ≥ 0 := by omega
    rw [ite_eq_left ha0]
    constructor
    · intro _
      rw [hvalneg a ha hna, hnonneg b hb (by omega)]
      simp only [TWO64]
      omega
    · intro _; rfl
  · have ha0 : ¬ (a < 0 ∧ b ≥ 0) := by omega
    have hb0 : a ≥ 0 ∧ b < 0 := by omega
    rw [ite_eq_right ha0, ite_eq_left hb0]
    constructor
    · intro h; cases h
    · intro hval
      rw [hnonneg a ha (by omega), hvalneg b hb hnb] at hval
      simp only [TWO64] at hval
      omega
  · have ha0 : ¬ (a < 0 ∧ b ≥ 0) := by omega
    have hb0 : ¬ (a ≥ 0 ∧ b < 0) := by omega
    rw [ite_eq_right ha0, ite_eq_right hb0]
    rw [hnonneg a ha (by omega), hnonneg b hb (by omega), decide_eq_true_eq]

theorem bits_uintGe_total (a b : Int) (ha : inRange a) (hb : inRange b) :
    uintGe a b = true ∨ uintGe b a = true := by
  by_cases h : uintGe a b = true
  · exact Or.inl h
  · right
    rw [bits_uintGe_iff_unsigned b a hb ha]
    have h' : ¬ uintVal a ≥ uintVal b := by
      intro hh
      exact h ((bits_uintGe_iff_unsigned a b ha hb).mpr hh)
    omega

/-- `bits_bit_floor` (`bits.x:363-372`) on non-negative input: highest power
    of two not exceeding the value (0 for 0). -/
def bitFloor (v : Nat) : Nat := if v = 0 then 0 else 2 ^ Nat.log2 v

/-- `bits_bit_ceil` / `bits_next_power_of_two` (`bits.x:374-381,627-630`) on
    non-negative input in the signed 63-bit range. -/
def bitCeil (v : Nat) : Nat := if v ≤ 1 then 1 else 2 ^ (Nat.log2 (v - 1) + 1)

theorem bits_bitFloor_spec (v : Nat) (hv : 0 < v) :
    bitFloor v = 2 ^ Nat.log2 v ∧ bitFloor v ≤ v ∧ v < 2 * bitFloor v := by
  unfold bitFloor
  rw [ite_eq_right (by omega : ¬ v = 0)]
  have hlog := (Nat.log2_eq_iff (n := v) (by omega)).mp rfl
  refine ⟨rfl, hlog.1, ?_⟩
  have hp : 2 ^ (Nat.log2 v + 1) = 2 * 2 ^ Nat.log2 v := by
    rw [Nat.pow_succ, Nat.mul_comm (2 ^ Nat.log2 v) 2]
  rw [hp] at hlog
  exact hlog.2

theorem bits_bitCeil_spec (v : Nat) (hv : 0 < v) (h64 : v ≤ 2 ^ 63) :
    v ≤ bitCeil v ∧
    (∀ k, v ≤ 2 ^ k → bitCeil v ≤ 2 ^ k) ∧
    (bitCeil v = 1 ∨ ∃ k, bitCeil v = 2 ^ k) := by
  unfold bitCeil
  by_cases hv1 : v ≤ 1
  · rw [ite_eq_left hv1]
    exact ⟨by omega, fun k _ => Nat.one_le_two_pow, Or.inl rfl⟩
  · rw [ite_eq_right hv1]
    have hpos : v - 1 ≠ 0 := by omega
    have hlog := (Nat.log2_eq_iff (n := v - 1) hpos).mp rfl
    constructor
    · omega
    constructor
    · intro k hk
      have hklt : v - 1 < 2 ^ k := by omega
      have hlogk : Nat.log2 (v - 1) < k := (Nat.log2_lt (n := v - 1) hpos).mpr hklt
      apply Nat.pow_le_pow_right (by decide : 0 < 2)
      omega
    · exact Or.inr ⟨Nat.log2 (v - 1) + 1, rfl⟩

/-- `bits_next_power_of_two` (`bits.x:627-630`) coincides with `bits_bit_ceil`. -/
def nextPowerOfTwo (v : Nat) : Nat := if v ≤ 1 then 1 else bitCeil v

theorem bits_nextPowerOfTwo_eq_bitCeil (v : Nat) : nextPowerOfTwo v = bitCeil v := by
  unfold nextPowerOfTwo bitCeil
  by_cases h : v ≤ 1
  · rw [ite_eq_left h, ite_eq_left h]
  · rw [ite_eq_right h, ite_eq_right h]

/-- Width-counted population count matching `bits_internal_pop_width`
    (`bits.x:180-184`): the sum of the low `w` bits of `v`. -/
def popCountW : Nat → Nat → Nat
  | 0, _ => 0
  | n + 1, v => (if v % 2 = 1 then 1 else 0) + popCountW n (v / 2)

/-- `bits_has_single_bit_width` (`bits.x:797-799`). -/
def hasSingleBitWidth (w v : Nat) : Bool := decide (popCountW w v = 1)

theorem bits_mod_two_pow_succ (w v : Nat) :
    v % 2 ^ (w + 1) = 2 * ((v / 2) % 2 ^ w) + v % 2 := by
  have hdm := Nat.div_add_mod v 2
  have hrlt : v % 2 < 2 := Nat.mod_lt v (by decide)
  have hq := Nat.div_add_mod (v / 2) (2 ^ w)
  have hqlt : (v / 2) % 2 ^ w < 2 ^ w := Nat.mod_lt _ (Nat.two_pow_pos w)
  let q := (v / 2) / 2 ^ w
  let r := (v / 2) % 2 ^ w
  let r2 := v % 2
  have hq' : 2 ^ w * q + r = v / 2 := hq
  have hdm' : 2 * (v / 2) + r2 = v := hdm
  have hrewrite : v = 2 ^ (w + 1) * q + (2 * r + r2) := by
    calc
      v = 2 * (v / 2) + r2 := hdm'.symm
      _ = 2 * (2 ^ w * q + r) + r2 := by rw [hq']
      _ = 2 ^ (w + 1) * q + (2 * r + r2) := by
            rw [Nat.mul_add]
            rw [← Nat.mul_assoc 2 (2 ^ w) q]
            rw [Nat.pow_succ, Nat.mul_comm (2 ^ w) 2]
            omega
  have hbound : 2 * r + r2 < 2 ^ (w + 1) := by
    rw [Nat.pow_succ]
    omega
  have hcongr := congrArg (fun x => x % 2 ^ (w + 1)) hrewrite
  have hred : (2 ^ (w + 1) * q + (2 * r + r2)) % 2 ^ (w + 1) = 2 * r + r2 := by
    rw [Nat.add_comm (2 ^ (w + 1) * q) (2 * r + r2)]
    rw [Nat.mul_comm (2 ^ (w + 1)) q]
    rw [Nat.add_mul_mod_self_right]
    exact Nat.mod_eq_of_lt hbound
  exact hcongr.trans hred

theorem bits_popCountW_zero_iff (w v : Nat) :
    popCountW w v = 0 ↔ v % 2 ^ w = 0 := by
  induction w generalizing v with
  | zero => simp [popCountW, Nat.mod_one]
  | succ w ih =>
      rw [popCountW]
      have hmod := bits_mod_two_pow_succ w v
      have hrlt : v % 2 < 2 := Nat.mod_lt v (by decide)
      by_cases hodd : v % 2 = 1
      · have h1 : (if v % 2 = 1 then 1 else 0) = 1 := by rw [ite_eq_left hodd]
        rw [h1]
        have hnonzero : v % 2 ^ (w + 1) ≠ 0 := by
          rw [hmod, hodd]; omega
        constructor
        · intro h; omega
        · intro hz; exact absurd hz hnonzero
      · have hzero : v % 2 = 0 := by omega
        have h0 : (if v % 2 = 1 then 1 else 0) = 0 := by rw [ite_eq_right hodd]
        rw [h0, Nat.zero_add, ih, hmod, hzero]
        omega

theorem bits_hasSingleBitWidth_iff (w v : Nat) :
    hasSingleBitWidth w v = true ↔ ∃ k, k < w ∧ v % 2 ^ w = 2 ^ k := by
  induction w generalizing v with
  | zero =>
      unfold hasSingleBitWidth popCountW
      simp
  | succ w ih =>
      unfold hasSingleBitWidth
      have hmod := bits_mod_two_pow_succ w v
      have hrlt : v % 2 < 2 := Nat.mod_lt v (by decide)
      rw [popCountW]
      by_cases hodd : v % 2 = 1
      · have h1 : (if v % 2 = 1 then 1 else 0) = 1 := by rw [ite_eq_left hodd]
        rw [h1]
        have hsum : (1 + popCountW w (v / 2) = 1) ↔ popCountW w (v / 2) = 0 := by omega
        rw [decide_eq_true_eq, hsum, bits_popCountW_zero_iff]
        constructor
        · intro hq
          refine ⟨0, by omega, ?_⟩
          rw [hmod, hodd, hq]
        · intro hk
          rcases hk with ⟨k, hklt, hkeq⟩
          cases k with
          | zero =>
              rw [hmod, hodd] at hkeq
              omega
          | succ k' =>
              exfalso
              have hp : 2 ^ (k' + 1) = 2 * 2 ^ k' := by
                rw [Nat.pow_succ, Nat.mul_comm (2 ^ k') 2]
              rw [hmod, hodd, hp] at hkeq
              omega
      · have hzero : v % 2 = 0 := by omega
        have h0 : (if v % 2 = 1 then 1 else 0) = 0 := by rw [ite_eq_right hodd]
        rw [h0, Nat.zero_add, decide_eq_true_eq]
        have ih' : popCountW w (v / 2) = 1 ↔ ∃ k, k < w ∧ (v / 2) % 2 ^ w = 2 ^ k := by
          have h := ih (v / 2)
          unfold hasSingleBitWidth at h
          rwa [decide_eq_true_eq] at h
        rw [ih']
        constructor
        · intro hk
          rcases hk with ⟨k, hklt, hkeq⟩
          refine ⟨k + 1, by omega, ?_⟩
          rw [hmod, hzero, hkeq, Nat.pow_succ]
          omega
        · intro hk
          rcases hk with ⟨k, hklt, hkeq⟩
          cases k with
          | zero =>
              rw [hmod, hzero] at hkeq
              omega
          | succ k' =>
              have hp : 2 ^ (k' + 1) = 2 * 2 ^ k' := by
                rw [Nat.pow_succ, Nat.mul_comm (2 ^ k') 2]
              rw [hmod, hzero, hp] at hkeq
              refine ⟨k', by omega, ?_⟩
              omega

/-! ## 3. `collections.x` — BitSet pointwise algebra, subset/superset and equality -/

/-- Effective bit value of a `BitSet` flags list; out-of-range tests are
    `false` like `collections_bit_set_test` (`collections.x:516-521`). -/
def bsBitGet : List Bool → Nat → Bool
  | [], _ => false
  | b :: _, 0 => b
  | _ :: bs, i + 1 => bsBitGet bs i

/-- `collections_bit_set_union` (`collections.x:930-939`) effective flags. -/
def bsZipOr : List Bool → List Bool → List Bool
  | [], [] => []
  | [], b :: bs => b :: bsZipOr [] bs
  | a :: as, [] => a :: bsZipOr as []
  | a :: as, b :: bs => (a || b) :: bsZipOr as bs

/-- `collections_bit_set_intersection` (`collections.x:941-952`) effective flags. -/
def bsZipAnd : List Bool → List Bool → List Bool
  | [], [] => []
  | [], _ :: bs => false :: bsZipAnd [] bs
  | _ :: as, [] => false :: bsZipAnd as []
  | a :: as, b :: bs => (a && b) :: bsZipAnd as bs

/-- `collections_bit_set_difference` (`collections.x:954-965`) effective flags. -/
def bsZipDiff : List Bool → List Bool → List Bool
  | [], [] => []
  | [], _ :: bs => false :: bsZipDiff [] bs
  | a :: as, [] => a :: bsZipDiff as []
  | a :: as, b :: bs => (a && !b) :: bsZipDiff as bs

/-- `collections_bit_set_symmetric_difference` (`collections.x:967-969`) effective
    flags (`(a ∪ b) \ (a ∩ b)`). -/
def bsZipXor : List Bool → List Bool → List Bool
  | [], [] => []
  | [], b :: bs => b :: bsZipXor [] bs
  | a :: as, [] => a :: bsZipXor as []
  | a :: as, b :: bs => (a != b) :: bsZipXor as bs

theorem collections_bitGet_zipOr (a b : List Bool) (i : Nat) :
    bsBitGet (bsZipOr a b) i = (bsBitGet a i || bsBitGet b i) := by
  induction i generalizing a b with
  | zero => cases a <;> cases b <;> simp [bsBitGet, bsZipOr]
  | succ i ih => cases a <;> cases b <;> simp [bsBitGet, bsZipOr, ih]

theorem collections_bitGet_zipAnd (a b : List Bool) (i : Nat) :
    bsBitGet (bsZipAnd a b) i = (bsBitGet a i && bsBitGet b i) := by
  induction i generalizing a b with
  | zero => cases a <;> cases b <;> simp [bsBitGet, bsZipAnd]
  | succ i ih => cases a <;> cases b <;> simp [bsBitGet, bsZipAnd, ih]

theorem collections_bitGet_zipDiff (a b : List Bool) (i : Nat) :
    bsBitGet (bsZipDiff a b) i = (bsBitGet a i && !bsBitGet b i) := by
  induction i generalizing a b with
  | zero => cases a <;> cases b <;> simp [bsBitGet, bsZipDiff]
  | succ i ih => cases a <;> cases b <;> simp [bsBitGet, bsZipDiff, ih]

theorem collections_bitGet_zipXor (a b : List Bool) (i : Nat) :
    bsBitGet (bsZipXor a b) i = (bsBitGet a i != bsBitGet b i) := by
  induction i generalizing a b with
  | zero => cases a <;> cases b <;> simp [bsBitGet, bsZipXor]
  | succ i ih => cases a <;> cases b <;> simp [bsBitGet, bsZipXor, ih]

/-- `collections_bit_set_to_list` (`collections.x:857-867`) as an ascending
    index scan over the flags. -/
def bsToIndexList : List Bool → Nat → List Nat
  | [], _ => []
  | b :: bs, i => if b then i :: bsToIndexList bs (i + 1) else bsToIndexList bs (i + 1)

def bsToList (l : List Bool) : List Nat := bsToIndexList l 0

theorem collections_toIndexList_mem_iff (l : List Bool) (start j : Nat) :
    j ∈ bsToIndexList l start ↔ start ≤ j ∧ bsBitGet l (j - start) = true := by
  induction l generalizing start j with
  | nil => simp [bsToIndexList, bsBitGet]
  | cons b bs ih =>
      unfold bsToIndexList
      by_cases hb : b = true
      · rw [ite_eq_left hb]
        simp only [List.mem_cons]
        constructor
        · intro h
          cases h with
          | inl hj =>
              subst hj
              simp [bsBitGet, hb]
          | inr hmem =>
              have hh := (ih (start + 1) j).mp hmem
              obtain ⟨hle, hbit⟩ := hh
              refine ⟨by omega, ?_⟩
              have hsub : j - start = (j - (start + 1)) + 1 := by omega
              rw [hsub]
              simpa [bsBitGet] using hbit
        · intro h
          obtain ⟨hle, hbit⟩ := h
          by_cases hjeq : j = start
          · subst hjeq
            left; rfl
          · right
            apply (ih (start + 1) j).mpr
            refine ⟨by omega, ?_⟩
            have hsub : j - start = (j - (start + 1)) + 1 := by omega
            rw [hsub] at hbit
            simpa [bsBitGet] using hbit
      · rw [ite_eq_right hb]
        have hbfalse : b = false := by cases b <;> simp_all
        constructor
        · intro hmem
          have hh := (ih (start + 1) j).mp hmem
          obtain ⟨hle, hbit⟩ := hh
          refine ⟨by omega, ?_⟩
          have hsub : j - start = (j - (start + 1)) + 1 := by omega
          rw [hsub]
          simpa [bsBitGet, hbfalse] using hbit
        · intro h
          obtain ⟨hle, hbit⟩ := h
          by_cases hjeq : j = start
          · subst hjeq
            have hbit0 : bsBitGet (b :: bs) 0 = true := by simpa using hbit
            simp [bsBitGet, hbfalse] at hbit0
          · apply (ih (start + 1) j).mpr
            refine ⟨by omega, ?_⟩
            have hsub : j - start = (j - (start + 1)) + 1 := by omega
            rw [hsub] at hbit
            simpa [bsBitGet, hbfalse] using hbit

theorem collections_bsToList_mem_iff (l : List Bool) (j : Nat) :
    j ∈ bsToList l ↔ bsBitGet l j = true := by
  unfold bsToList
  simpa using collections_toIndexList_mem_iff l 0 j

theorem collections_bs_algebra_mem_iff (a b : List Bool) (j : Nat) :
    (j ∈ bsToList (bsZipOr a b) ↔ bsBitGet a j = true ∨ bsBitGet b j = true) ∧
    (j ∈ bsToList (bsZipAnd a b) ↔ bsBitGet a j = true ∧ bsBitGet b j = true) ∧
    (j ∈ bsToList (bsZipDiff a b) ↔ bsBitGet a j = true ∧ bsBitGet b j = false) ∧
    (j ∈ bsToList (bsZipXor a b) ↔ bsBitGet a j ≠ bsBitGet b j) := by
  rw [collections_bsToList_mem_iff, collections_bsToList_mem_iff,
    collections_bsToList_mem_iff, collections_bsToList_mem_iff]
  rw [collections_bitGet_zipOr, collections_bitGet_zipAnd,
    collections_bitGet_zipDiff, collections_bitGet_zipXor]
  constructor
  · cases bsBitGet a j <;> cases bsBitGet b j <;> simp
  constructor
  · cases bsBitGet a j <;> cases bsBitGet b j <;> simp
  constructor
  · cases bsBitGet a j <;> cases bsBitGet b j <;> simp
  · cases bsBitGet a j <;> cases bsBitGet b j <;> simp

/-- `collections_bit_set_subset_of` (`collections.x:915-924`): every set bit of
    the left set is set in the right set. -/
def bsSubset (a b : List Bool) : Bool := (bsToList a).all (fun i => bsBitGet b i)

/-- `collections_bit_set_superset_of` (`collections.x:926-928`). -/
def bsSuperset (a b : List Bool) : Bool := bsSubset b a

theorem collections_bsSubset_superset_iff (a b : List Bool) :
    (bsSubset a b = true ↔ ∀ j, bsBitGet a j = true → bsBitGet b j = true) ∧
    (bsSuperset a b = true ↔ ∀ j, bsBitGet b j = true → bsBitGet a j = true) := by
  have hsub : ∀ x y, bsSubset x y = true ↔
      ∀ j, bsBitGet x j = true → bsBitGet y j = true := by
    intro x y
    unfold bsSubset
    rw [List.all_eq_true]
    constructor
    · intro h j hj
      exact h j ((collections_bsToList_mem_iff x j).mpr hj)
    · intro h i hi
      exact h i ((collections_bsToList_mem_iff x i).mp hi)
  exact ⟨hsub a b, hsub b a⟩

/-- `collections_bit_set_equal` (`collections.x:900-913`): compares effective
    bits over the larger flags length. -/
def bsEqual (a b : List Bool) : Bool :=
  (List.range (Nat.max a.length b.length)).all
    (fun i => bsBitGet a i == bsBitGet b i)

theorem collections_bsEqual_iff (a b : List Bool) :
    (bsEqual a b = true ↔ ∀ j, bsBitGet a j = bsBitGet b j) ∧
    bsEqual a b = bsEqual b a := by
  have hfalse : ∀ (l : List Bool) (i : Nat), l.length ≤ i → bsBitGet l i = false := by
    intro l
    induction l with
    | nil => intro i _; simp [bsBitGet]
    | cons x xs ih =>
        intro i hi
        cases i with
        | zero =>
            simp at hi
        | succ i' =>
            simp only [bsBitGet]
            apply ih i'
            simp at hi ⊢
            omega
  have hmain : ∀ x y, bsEqual x y = true ↔ ∀ j, bsBitGet x j = bsBitGet y j := by
    intro x y
    unfold bsEqual
    rw [List.all_eq_true]
    constructor
    · intro h j
      by_cases hj : j < Nat.max x.length y.length
      · exact beq_iff_eq.mp (h j (List.mem_range.mpr hj))
      · have hmaxle : Nat.max x.length y.length ≤ j := by omega
        have hja : x.length ≤ j := Nat.le_trans (Nat.le_max_left _ _) hmaxle
        have hjb : y.length ≤ j := Nat.le_trans (Nat.le_max_right _ _) hmaxle
        rw [hfalse x j hja, hfalse y j hjb]
    · intro h i hi
      rw [beq_iff_eq]
      have hix : i < Nat.max x.length y.length := List.mem_range.mp hi
      exact h i
  constructor
  · exact hmain a b
  · apply Bool.eq_iff_iff.mpr
    rw [hmain a b, hmain b a]
    constructor
    · intro h j; exact (h j).symm
    · intro h j; exact (h j).symm

/-! ## 4. `ptrx.x` — alignment minimality, offset-from algebra and NonNull swap -/

/-- Pointer pair `(items, pos)` used by the ptrx contracts (shared `items`
    list, integer element position). -/
structure PtrW (α : Type) where
  items : List α
  pos : Int

/-- `ptrx_offset` (`ptrx.x:89-91`). -/
def ptrOffset {α : Type} (p : PtrW α) (count : Int) : PtrW α :=
  { p with pos := p.pos + count }

/-- `ptrx_offset_from` (`ptrx.x:137-142`): `none` models the runtime failure
    when the two pointers refer to different allocations. -/
def ptrOffsetFrom {α : Type} [DecidableEq α]
    (origin ptr : PtrW α) : Option Int :=
  if origin.items = ptr.items then some (ptr.pos - origin.pos) else none

theorem ptrx_offsetFrom_offset_right {α : Type} [DecidableEq α]
    (p : PtrW α) (n : Int) :
    ptrOffsetFrom p (ptrOffset p n) = some n := by
  unfold ptrOffsetFrom ptrOffset
  simp
  omega

theorem ptrx_offsetFrom_offset_left {α : Type} [DecidableEq α]
    (p : PtrW α) (n : Int) :
    ptrOffsetFrom (ptrOffset p n) p = some (-n) := by
  unfold ptrOffsetFrom ptrOffset
  simp
  omega

theorem ptrx_offsetFrom_offset_both {α : Type} [DecidableEq α]
    (p : PtrW α) (a b : Int) :
    ptrOffsetFrom (ptrOffset p a) (ptrOffset p b) = some (b - a) := by
  unfold ptrOffsetFrom ptrOffset
  simp
  omega

theorem ptrx_offsetFrom_additive {α : Type} [DecidableEq α]
    (p q r : PtrW α) {d e : Int}
    (hd : ptrOffsetFrom p q = some d)
    (he : ptrOffsetFrom q r = some e) :
    ptrOffsetFrom p r = some (d + e) := by
  unfold ptrOffsetFrom at hd he ⊢
  by_cases hpq : p.items = q.items
  · rw [ite_eq_left hpq] at hd
    injection hd with hd'
    by_cases hqr : q.items = r.items
    · rw [ite_eq_left hqr] at he
      injection he with he'
      have hpr : p.items = r.items := hpq.trans hqr
      rw [ite_eq_left hpr]
      simp only [Option.some.injEq]
      omega
    · rw [ite_eq_right hqr] at he
      cases he
  · rw [ite_eq_right hpq] at hd
    cases hd

/-- `ptrx_align_offset` (`ptrx.x:187-193`); with positive `align` the source's
    signed-remainder normalization equals Lean's Euclidean `%`. -/
def ptrAlignOffset (pos align : Int) : Option Int :=
  if align ≤ 0 then none
  else
    let rem := (pos * 8) % align
    if rem = 0 then some 0 else some (align - rem)

theorem ptrx_align_offset_minimal (pos align off : Int) (halign : 0 < align)
    (h : ptrAlignOffset pos align = some off) :
    0 ≤ off ∧ off < align ∧ (pos * 8 + off) % align = 0 ∧
    (∀ d, 0 ≤ d → d < off → (pos * 8 + d) % align ≠ 0) := by
  unfold ptrAlignOffset at h
  rw [ite_eq_right (by omega : ¬ align ≤ 0)] at h
  by_cases hrem : (pos * 8) % align = 0
  · rw [ite_eq_left hrem] at h
    injection h with hoff
    subst hoff
    refine ⟨by omega, halign, ?_, ?_⟩
    · rw [Int.add_zero]
      exact hrem
    · intro d hd hlt; omega
  · rw [ite_eq_right hrem] at h
    injection h with hoff
    subst hoff
    have hnn : 0 ≤ (pos * 8) % align := Int.emod_nonneg (pos * 8) (by omega)
    have hlt := Int.emod_lt_of_pos (pos * 8) halign
    refine ⟨by omega, by omega, ?_, ?_⟩
    · have hdef := Int.emod_def (pos * 8) align
      have hmul : align * ((pos * 8) / align + 1) =
          align * ((pos * 8) / align) + align := by
        rw [Int.mul_add, Int.mul_one]
      have hrew : pos * 8 + (align - (pos * 8) % align) =
          0 + align * ((pos * 8) / align + 1) := by
        rw [hmul]; omega
      rw [hrew]
      rw [Int.add_mul_emod_self_left]
      exact Int.zero_emod align
    · intro d hd hdlt
      have hsumlt : (pos * 8) % align + d < align := by omega
      have hsumpos : 0 < (pos * 8) % align + d := by omega
      have hdef := Int.emod_def (pos * 8) align
      have hrew : pos * 8 + d =
          ((pos * 8) % align + d) + align * ((pos * 8) / align) := by
        rw [hdef]; omega
      rw [hrew]
      rw [Int.add_mul_emod_self_left]
      rw [Int.emod_eq_of_lt (by omega) hsumlt]
      omega

/-- Bounds-checked list read helper for the NonNull swap model. -/
def listGetAt {α : Type} : List α → Nat → Option α
  | [], _ => none
  | x :: _, 0 => some x
  | _ :: xs, i + 1 => listGetAt xs i

/-- Structural list update helper used instead of the core indexed update. -/
def listSetAt {α : Type} : List α → Nat → α → List α
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | x :: xs, i + 1, v => x :: listSetAt xs i v

theorem ptrx_listSetAt_laws {α : Type} (l : List α) (i : Nat) (v : α) :
    (listSetAt l i v).length = l.length ∧
    listGetAt (listSetAt l i v) i =
      (match listGetAt l i with | some _ => some v | none => none) ∧
    (∀ j, j ≠ i → listGetAt (listSetAt l i v) j = listGetAt l j) := by
  induction l generalizing i with
  | nil =>
      cases i <;> simp [listSetAt, listGetAt]
  | cons x xs ih =>
      cases i with
      | zero =>
          constructor
          · simp [listSetAt]
          constructor
          · simp [listSetAt, listGetAt]
          · intro j hj
            cases j with
            | zero => omega
            | succ j' => simp [listSetAt, listGetAt]
      | succ i' =>
          obtain ⟨hlen, hself, hne⟩ := ih i'
          simp only [listSetAt, listGetAt, List.length_cons]
          constructor
          · exact congrArg (fun n => n + 1) hlen
          constructor
          · exact hself
          · intro j hj
            cases j with
            | zero => simp [listGetAt]
            | succ j' =>
                simp only [listGetAt]
                apply hne j'
                omega

/-- Functional shared-cell model of `ptrx_nonnull_swap` (`ptrx.x:379-381`):
    both positions valid swap their cells, otherwise the list is unchanged. -/
def nnSwap {α : Type} (cells : List α) (i j : Nat) : List α :=
  match listGetAt cells i, listGetAt cells j with
  | some vi, some vj => listSetAt (listSetAt cells i vj) j vi
  | _, _ => cells

theorem ptrx_nonnull_swap_spec {α : Type} (cells : List α) (i j : Nat) (vi vj : α)
    (hi : listGetAt cells i = some vi) (hj : listGetAt cells j = some vj)
    (hne : i ≠ j) :
    (nnSwap cells i j).length = cells.length ∧
    listGetAt (nnSwap cells i j) i = some vj ∧
    listGetAt (nnSwap cells i j) j = some vi := by
  unfold nnSwap
  rw [hi, hj]
  simp only
  obtain ⟨hlen1, hself1, hne1⟩ := ptrx_listSetAt_laws cells i vj
  obtain ⟨hlen2, hself2, hne2⟩ := ptrx_listSetAt_laws (listSetAt cells i vj) j vi
  have hget_j_mid : listGetAt (listSetAt cells i vj) j = some vj := by
    rw [hne1 j (Ne.symm hne)]
    exact hj
  have hself1' : listGetAt (listSetAt cells i vj) i = some vj := by
    rw [hself1]
    simp [hi]
  have hself2' : listGetAt (listSetAt (listSetAt cells i vj) j vi) j = some vi := by
    rw [hself2]
    simp [hget_j_mid]
  constructor
  · rw [hlen2, hlen1]
  constructor
  · rw [hne2 i hne]
    exact hself1'
  · exact hself2'

/-! ## 5. `miscx.x` — xorshift32 draws, pointer mask and error-kind mapping -/

/-- xorshift32 steps of `random_next_u32` (`random.x:25-37`) used by
    `miscx_random_sample` / `miscx_random_fill_bytes` (`miscx.x:386-391,375-384`). -/
def miscxXsStep1 (x : Nat) : Nat := x ^^^ ((x <<< 13) % 2 ^ 32)
def miscxXsStep2 (x : Nat) : Nat := x ^^^ (x >>> 17)
def miscxXsStep3 (x : Nat) : Nat := x ^^^ ((x <<< 5) % 2 ^ 32)
def miscxXsFinal (x : Nat) : Nat := if x = 0 then 2654435769 else x
def miscxXs32 (s : Nat) : Nat :=
  miscxXsFinal (miscxXsStep3 (miscxXsStep2 (miscxXsStep1 (s % 2 ^ 32))) % 2 ^ 32)

theorem miscx_xorshift32_invariant (s : Nat) :
    0 < miscxXs32 s ∧ miscxXs32 s < 2 ^ 32 := by
  have h0 : s % 2 ^ 32 < 2 ^ 32 := Nat.mod_lt s (Nat.two_pow_pos 32)
  have hs1 : ∀ x, x < 2 ^ 32 → miscxXsStep1 x < 2 ^ 32 := by
    intro x hx
    unfold miscxXsStep1
    exact Nat.xor_lt_two_pow hx (Nat.mod_lt _ (Nat.two_pow_pos 32))
  have hs2 : ∀ x, x < 2 ^ 32 → miscxXsStep2 x < 2 ^ 32 := by
    intro x hx
    unfold miscxXsStep2
    apply Nat.xor_lt_two_pow hx
    rw [Nat.shiftRight_eq_div_pow]
    exact Nat.lt_of_le_of_lt (Nat.div_le_self _ _) hx
  have hs3 : ∀ x, x < 2 ^ 32 → miscxXsStep3 x < 2 ^ 32 := by
    intro x hx
    unfold miscxXsStep3
    exact Nat.xor_lt_two_pow hx (Nat.mod_lt _ (Nat.two_pow_pos 32))
  have h1 := hs1 _ h0
  have h2 := hs2 _ h1
  have h3 := hs3 _ h2
  have h4 : miscxXsStep3 (miscxXsStep2 (miscxXsStep1 (s % 2 ^ 32))) % 2 ^ 32 < 2 ^ 32 :=
    Nat.mod_lt _ (Nat.two_pow_pos 32)
  unfold miscxXs32 miscxXsFinal
  by_cases hz : miscxXsStep3 (miscxXsStep2 (miscxXsStep1 (s % 2 ^ 32))) % 2 ^ 32 = 0
  · rw [ite_eq_left hz]
    decide
  · rw [ite_eq_right hz]
    exact ⟨Nat.pos_of_ne_zero hz, h4⟩

/-- `random_next_u64` (`random.x:108-112`) as two xorshift32 draws combined into
    a non-negative 64-bit pattern. -/
def miscxXs64 (s : Nat) : Nat := miscxXs32 s * 2 ^ 32 + miscxXs32 (miscxXs32 s)

/-- `miscx_random_sample` (`miscx.x:386-391`): one 64-bit draw from golden seed. -/
def miscxRandomSample : Nat := miscxXs64 2654435769

theorem miscx_randomSample_contract :
    miscxRandomSample < 2 ^ 64 ∧ miscxRandomSample ≠ 0 ∧
    miscxRandomSample % 2 ^ 32 = miscxXs32 (miscxXs32 2654435769) := by
  unfold miscxRandomSample miscxXs64
  have hhi := miscx_xorshift32_invariant (2654435769 : Nat)
  have hlo := miscx_xorshift32_invariant (miscxXs32 2654435769)
  constructor
  · have h1 : miscxXs32 2654435769 * 2 ^ 32 + miscxXs32 (miscxXs32 2654435769) <
        (miscxXs32 2654435769 + 1) * 2 ^ 32 := by
      rw [Nat.add_mul, Nat.one_mul]
      exact Nat.add_lt_add_left hlo.2 _
    have h2 : miscxXs32 2654435769 + 1 ≤ 2 ^ 32 := by omega
    have h3 : (miscxXs32 2654435769 + 1) * 2 ^ 32 ≤ 2 ^ 32 * 2 ^ 32 :=
      Nat.mul_le_mul_right (2 ^ 32) h2
    have h4 : (2 : Nat) ^ 32 * 2 ^ 32 = 2 ^ 64 := by
      rw [← Nat.pow_add]
    rw [Nat.add_mul, Nat.one_mul] at h3
    rw [h4] at h3
    exact Nat.lt_of_lt_of_le h1 h3
  constructor
  · omega
  · rw [Nat.add_comm (miscxXs32 2654435769 * 2 ^ 32) (miscxXs32 (miscxXs32 2654435769))]
    rw [Nat.mul_comm (miscxXs32 2654435769) (2 ^ 32)]
    rw [Nat.add_mul_mod_self_left]
    exact Nat.mod_eq_of_lt hlo.2

/-- Loop model of `miscx_random_fill_bytes` (`miscx.x:375-384`): each iteration
    consumes one 64-bit draw (two xorshift steps) and appends the low byte of the
    low 32-bit word. -/
def miscxFillLoop (n s : Nat) : List Nat × Nat :=
  match n with
  | 0 => ([], s)
  | k + 1 =>
      let s' := miscxXs32 (miscxXs32 s)
      let byte := s' % 256
      let rest := miscxFillLoop k s'
      (byte :: rest.1, rest.2)

theorem miscx_randomFill_length (n s : Nat) :
    (miscxFillLoop n s).1.length = n := by
  induction n generalizing s with
  | zero => rfl
  | succ k ih => simp [miscxFillLoop, ih]

theorem miscx_randomFill_bytes_lt (n s : Nat) :
    ∀ b ∈ (miscxFillLoop n s).1, b < 256 := by
  induction n generalizing s with
  | zero =>
      intro b hb
      simp [miscxFillLoop] at hb
  | succ k ih =>
      intro b hb
      simp only [miscxFillLoop, List.mem_cons] at hb
      rcases hb with h | h
      · rw [h]
        exact Nat.mod_lt _ (by decide)
      · exact ih (miscxXs32 (miscxXs32 s)) b h

theorem miscx_randomFill_state_invariant (n s : Nat)
    (hs : 0 < s ∧ s < 2 ^ 32) :
    0 < (miscxFillLoop n s).2 ∧ (miscxFillLoop n s).2 < 2 ^ 32 := by
  induction n generalizing s with
  | zero => simpa [miscxFillLoop] using hs
  | succ k ih =>
      simp only [miscxFillLoop]
      exact ih (miscxXs32 (miscxXs32 s)) (miscx_xorshift32_invariant (miscxXs32 s))

/-- `miscx_pointer_mask` (`miscx.x:477`) on 64-bit natural bit patterns. -/
def miscxPointerMask (v m : Nat) : Nat := v &&& m

theorem miscx_pointerMask_laws (v m : Nat) :
    miscxPointerMask v v = v ∧ miscxPointerMask v 0 = 0 ∧
    miscxPointerMask v m = miscxPointerMask m v ∧
    miscxPointerMask v (2 ^ 64 - 1) = v % 2 ^ 64 ∧
    miscxPointerMask (miscxPointerMask v m) m = miscxPointerMask v m := by
  unfold miscxPointerMask
  constructor
  · exact Nat.and_self v
  constructor
  · exact Nat.and_zero v
  constructor
  · exact Nat.and_comm v m
  constructor
  · exact Nat.and_two_pow_sub_one_eq_mod v 64
  · rw [Nat.and_assoc, Nat.and_self]

/-- Mirror of `IntErrorKindValue` (`miscx.x:110-118`). -/
inductive MiscxIEK
  | empty | invalidDigit | negOverflow | notAPowerOfTwo | posOverflow | zero
  deriving DecidableEq

/-- `miscx_parse_int_error_kind` (`miscx.x:359-368`). -/
def miscxParseIntKind (k : Int) : MiscxIEK :=
  if k = 0 then .empty
  else if k = 1 then .invalidDigit
  else if k = 2 then .posOverflow
  else if k = 3 then .negOverflow
  else if k = 4 then .zero
  else .notAPowerOfTwo

/-- `miscx_try_from_int_error_kind` (`miscx.x:368-371`). -/
def miscxTryFromKind (k : Int) : MiscxIEK :=
  if k = 0 then .posOverflow else .negOverflow

theorem miscx_error_kind_mapping :
    miscxParseIntKind 0 = .empty ∧ miscxParseIntKind 1 = .invalidDigit ∧
    miscxParseIntKind 2 = .posOverflow ∧ miscxParseIntKind 3 = .negOverflow ∧
    miscxParseIntKind 4 = .zero ∧
    (∀ k, k ≠ 0 → k ≠ 1 → k ≠ 2 → k ≠ 3 → k ≠ 4 →
      miscxParseIntKind k = .notAPowerOfTwo) ∧
    miscxTryFromKind 0 = .posOverflow ∧
    (∀ k, k ≠ 0 → miscxTryFromKind k = .negOverflow) := by
  have hparse_default : ∀ k, k ≠ 0 → k ≠ 1 → k ≠ 2 → k ≠ 3 → k ≠ 4 →
      miscxParseIntKind k = .notAPowerOfTwo := by
    intro k h0 h1 h2 h3 h4
    unfold miscxParseIntKind
    rw [ite_eq_right h0, ite_eq_right h1, ite_eq_right h2, ite_eq_right h3,
      ite_eq_right h4]
  have htry_default : ∀ k, k ≠ 0 → miscxTryFromKind k = .negOverflow := by
    intro k h0
    unfold miscxTryFromKind
    rw [ite_eq_right h0]
  refine ⟨?_, ?_, ?_, ?_, ?_, hparse_default, ?_, htry_default⟩
  · unfold miscxParseIntKind; decide
  · unfold miscxParseIntKind; decide
  · unfold miscxParseIntKind; decide
  · unfold miscxParseIntKind; decide
  · unfold miscxParseIntKind; decide
  · unfold miscxTryFromKind; decide
