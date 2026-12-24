/-
  XDesign.Stdlib.F128More
  -----------------------
  Lean 4 model and machine-checked contracts for the pure numeric helpers of
  `stdlib/ext/compat-rust/f128x.x` (module `f128x`, IEEE binary128-style
  software double-double helpers) not already covered by the F128X section of
  `formal/XDesign/StdlibCompatRust2.lean`.

  Covered here:
  * binary128 bit-field encode/decode over a pair of 64-bit words (`QuadBits`)
    with a four 32-bit limb view matching the source's int128 limbs, including
    the source's 53-bit high / 59-bit low mantissa split;
  * classification (zero / subnormal / normal / infinite / NaN) with exact
    branch characterizations and concrete encodings;
  * sign-bit negation and absolute-value bit laws (well-formedness, sign
    toggle, exponent/mantissa preservation, class invariance, involution);
  * double-double pair conversion/unary/binary wrapper projections;
  * exact dyadic rounding helpers (round-ties-even, trunc, floor, ceil,
    fractional magnitude) matching the rounding family in the source;
  * a 128-bit total-order key, comparison laws, and NaN-aware maximum/minimum;
  * the exponentiation-by-squaring loop `f128x_powi` over Nat multiplication
    and its signed-exponent branch selection.

  Only Lean core (`Init`) is imported. No Mathlib, no `sorry`/`admit`, no
  custom axioms, no `native_decide`. Full floating-point add/sub/mul/div/sqrt
  and ldexp/frexp numeric conversion are outside this bit/field-exact model;
  see `formal/ProofLedgerF128More.md` for conventions and honest gaps.

  This file does not modify or import the existing CompatRust2 model; its
  definitions use fresh names and its laws avoid duplicating the previously
  proved F128X contracts (Int-pair compare/clamp/copysign, mask constants,
  bit-view decoders and sign-bit flip examples).
-/
import Init

namespace XDesign.Stdlib.F128More

def TWO15 : Nat := 32768
def TWO48 : Nat := 281474976710656
def TWO63 : Nat := 9223372036854775808
def TWO64 : Nat := 18446744073709551616
def TWO32 : Nat := 4294967296
def TWO53 : Nat := 9007199254740992
def TWO59 : Nat := 576460752303423488
def TWO112 : Nat := 5192296858534827628530496329220096
def TWO127 : Nat := 170141183460469231731687303715884105728
def TWO128 : Nat := 340282366920938463463374607431768211456

structure QuadBits where
  hi : Nat
  lo : Nat
  deriving DecidableEq

def quadWell (q : QuadBits) : Prop := q.hi < TWO64 ∧ q.lo < TWO64
def quadSignNat (q : QuadBits) : Nat := (q.hi / TWO63) % 2
def quadSign (q : QuadBits) : Bool := decide (quadSignNat q = 1)
def quadExp (q : QuadBits) : Nat := (q.hi / TWO48) % TWO15
def quadMantHi (q : QuadBits) : Nat := q.hi % TWO48
def quadMant (q : QuadBits) : Nat := (q.hi % TWO48) * TWO64 + q.lo
def quadHigh53 (q : QuadBits) : Nat := (q.hi % TWO48) * 32 + q.lo / TWO59
def quadLow59 (q : QuadBits) : Nat := q.lo % TWO59

def signHi : Bool → Nat
  | true => TWO63
  | false => 0

def signExp : Bool → Nat
  | true => TWO15
  | false => 0

def quadEncode (s : Bool) (e m : Nat) : QuadBits :=
  { hi := signHi s + (e % TWO15) * TWO48 + (m / TWO64) % TWO48
    lo := m % TWO64 }

theorem quadExp_lt (q : QuadBits) : quadExp q < TWO15 := by
  unfold quadExp
  exact Nat.mod_lt _ (by decide : 0 < TWO15)

theorem quadExp_encode (s : Bool) (e m : Nat) :
    quadExp (quadEncode s e m) = e % TWO15 := by
  have hmM : (m / TWO64) % TWO48 < TWO48 := Nat.mod_lt _ (by decide : 0 < TWO48)
  have heM : e % TWO15 < TWO15 := Nat.mod_lt _ (by decide : 0 < TWO15)
  have hhi : (quadEncode s e m).hi =
      (signExp s + (e % TWO15)) * TWO48 + (m / TWO64) % TWO48 := by
    unfold quadEncode
    dsimp only
    have hsp : signHi s = signExp s * TWO48 := by
      cases s <;> simp [signHi, signExp] <;> decide
    rw [hsp, ← Nat.add_mul]
  have hdiv : ((signExp s + (e % TWO15)) * TWO48 +
        (m / TWO64) % TWO48) / TWO48 = signExp s + (e % TWO15) := by
    rw [Nat.mul_comm (signExp s + (e % TWO15)) TWO48]
    rw [Nat.add_comm]
    rw [Nat.add_mul_div_left _ _ (by decide : 0 < TWO48)]
    rw [Nat.div_eq_of_lt hmM]
    exact Nat.zero_add _
  unfold quadExp
  rw [hhi, hdiv]
  cases s with
  | false =>
      simp only [signExp, Nat.zero_add]
      exact Nat.mod_eq_of_lt heM
  | true =>
      simp only [signExp]
      rw [Nat.add_comm]
      rw [Nat.add_mod_right]
      exact Nat.mod_eq_of_lt heM

theorem quadMantHi_encode (s : Bool) (e m : Nat) :
    quadMantHi (quadEncode s e m) = (m / TWO64) % TWO48 := by
  have hmM : (m / TWO64) % TWO48 < TWO48 := Nat.mod_lt _ (by decide : 0 < TWO48)
  have hhi : (quadEncode s e m).hi =
      (signExp s + (e % TWO15)) * TWO48 + (m / TWO64) % TWO48 := by
    unfold quadEncode
    dsimp only
    have hsp : signHi s = signExp s * TWO48 := by
      cases s <;> simp [signHi, signExp] <;> decide
    rw [hsp, ← Nat.add_mul]
  unfold quadMantHi
  rw [hhi]
  rw [Nat.mul_comm (signExp s + (e % TWO15)) TWO48]
  rw [Nat.add_comm]
  rw [Nat.add_mul_mod_self_left]
  exact Nat.mod_eq_of_lt hmM

theorem quadMant_encode (s : Bool) (e m : Nat) (h : m < TWO112) :
    quadMant (quadEncode s e m) = m := by
  have hmdiv : m / TWO64 < TWO48 := by
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < TWO64)]
    have hpow : TWO48 * TWO64 = TWO112 := by decide
    rw [hpow]
    exact h
  have hmM : (m / TWO64) % TWO48 = m / TWO64 := Nat.mod_eq_of_lt hmdiv
  have hhi : (quadEncode s e m).hi % TWO48 = (m / TWO64) % TWO48 :=
    quadMantHi_encode s e m
  unfold quadMant
  rw [hhi, hmM]
  unfold quadEncode
  dsimp only
  have hdm := Nat.div_add_mod m TWO64
  rw [Nat.mul_comm] at hdm
  exact hdm

theorem quadSignNat_encode (s : Bool) (e m : Nat) :
    quadSignNat (quadEncode s e m) = (if s then 1 else 0) := by
  have hmM : (m / TWO64) % TWO48 < TWO48 := Nat.mod_lt _ (by decide : 0 < TWO48)
  have heM : e % TWO15 < TWO15 := Nat.mod_lt _ (by decide : 0 < TWO15)
  have h48 : TWO48 < TWO63 := by decide
  have h63_64 : TWO63 < TWO64 := by decide
  have hsum : (e % TWO15) * TWO48 + TWO48 ≤ TWO63 := by
    have h1 := Nat.mul_le_mul_right TWO48 (Nat.le_sub_one_of_lt heM)
    have h2 : (TWO15 - 1) * TWO48 + TWO48 = TWO63 := by decide
    omega
  have hrest : (e % TWO15) * TWO48 + (m / TWO64) % TWO48 < TWO63 := by omega
  unfold quadSignNat
  unfold quadEncode
  dsimp only
  cases s with
  | false =>
      simp only [signHi, Nat.zero_add]
      rw [Nat.div_eq_of_lt hrest]
      decide
  | true =>
      simp only [signHi]
      have hb : TWO63 + (e % TWO15) * TWO48 + (m / TWO64) % TWO48 =
          TWO63 + ((e % TWO15) * TWO48 + (m / TWO64) % TWO48) := by omega
      rw [hb]
      have hd : (TWO63 + ((e % TWO15) * TWO48 + (m / TWO64) % TWO48)) / TWO63 = 1 := by
        apply Nat.div_eq_of_lt_le
        · have h2 : TWO63 * 1 ≤ TWO63 := by decide
          omega
        · have h2 : (1 + 1) * TWO63 = TWO64 := by decide
          omega
      rw [hd]
      decide

theorem quadMantHi_lt (q : QuadBits) : quadMantHi q < TWO48 := by
  unfold quadMantHi
  exact Nat.mod_lt _ (by decide : 0 < TWO48)

theorem quadEncode_well (s : Bool) (e m : Nat) : quadWell (quadEncode s e m) := by
  constructor
  · have hmM : (m / TWO64) % TWO48 < TWO48 := Nat.mod_lt _ (by decide : 0 < TWO48)
    have heM : e % TWO15 < TWO15 := Nat.mod_lt _ (by decide : 0 < TWO15)
    have h63_64 : TWO63 < TWO64 := by decide
    have hsum : (e % TWO15) * TWO48 + TWO48 ≤ TWO63 := by
      have h1 := Nat.mul_le_mul_right TWO48 (Nat.le_sub_one_of_lt heM)
      have h2 : (TWO15 - 1) * TWO48 + TWO48 = TWO63 := by decide
      omega
    have hrest : (e % TWO15) * TWO48 + (m / TWO64) % TWO48 < TWO63 := by omega
    unfold quadEncode
    dsimp only
    cases s <;> simp only [signHi]
    · omega
    · have h2 : TWO63 + TWO63 = TWO64 := by decide
      omega
  · unfold quadEncode
    dsimp only
    exact Nat.mod_lt _ (by decide : 0 < TWO64)


theorem quadEncode_decode (q : QuadBits) (h : quadWell q) :
    quadEncode (quadSign q) (quadExp q) (quadMant q) = q := by
  rcases h with ⟨hhi, hlo⟩
  have hMantHi : quadMant q / TWO64 = quadMantHi q := by
    unfold quadMant quadMantHi
    rw [Nat.add_comm ((q.hi % TWO48) * TWO64) q.lo]
    rw [Nat.mul_comm ((q.hi % TWO48)) TWO64]
    rw [Nat.add_mul_div_left _ _ (by decide : 0 < TWO64)]
    rw [Nat.div_eq_of_lt hlo]
    exact Nat.zero_add _
  have hMantMod : (quadMant q / TWO64) % TWO48 = quadMantHi q := by
    rw [hMantHi]
    exact Nat.mod_eq_of_lt (quadMantHi_lt q)
  have hMantLo : quadMant q % TWO64 = q.lo := by
    unfold quadMant
    rw [Nat.add_comm ((q.hi % TWO48) * TWO64) q.lo]
    rw [Nat.add_mul_mod_self_right]
    exact Nat.mod_eq_of_lt hlo
  have hb16 : q.hi / TWO48 < TWO15 + TWO15 := by
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < TWO48)]
    have h2 : (TWO15 + TWO15) * TWO48 = TWO64 := by decide
    rw [h2]
    exact hhi
  have hsignDiv : q.hi / TWO63 = (q.hi / TWO48) / TWO15 := by
    rw [Nat.div_div_eq_div_mul]
    have h2 : TWO63 = TWO48 * TWO15 := by decide
    rw [h2]
  have hsignLt : (q.hi / TWO48) / TWO15 < 2 := by
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < TWO15)]
    have h2 : 2 * TWO15 = TWO15 + TWO15 := by decide
    rw [h2]
    exact hb16
  have hsignVal : quadSignNat q = (q.hi / TWO48) / TWO15 := by
    unfold quadSignNat
    rw [hsignDiv]
    exact Nat.mod_eq_of_lt hsignLt
  have hbDecomp : q.hi / TWO48 =
      (q.hi / TWO48) / TWO15 * TWO15 + quadExp q := by
    unfold quadExp
    have hdm := Nat.div_add_mod (q.hi / TWO48) TWO15
    rw [Nat.mul_comm] at hdm
    exact hdm.symm
  have hb16' : (q.hi / TWO48) / TWO15 < 2 := hsignLt
  have hsignPart : signHi (quadSign q) =
      ((q.hi / TWO48) / TWO15) * TWO63 := by
    unfold quadSign
    rw [hsignVal]
    by_cases hsn : (q.hi / TWO48) / TWO15 = 1
    · have hdec : decide (((q.hi / TWO48) / TWO15) = 1) = true := by
        simp [hsn]
      rw [hdec]
      simp only [signHi]
      rw [hsn]
      decide
    · have hzero : (q.hi / TWO48) / TWO15 = 0 := by omega
      have hdec : decide (((q.hi / TWO48) / TWO15) = 1) = false := by
        simp [hzero]
      rw [hdec]
      simp only [signHi]
      rw [hzero]
      decide
  have hhiEq : (quadEncode (quadSign q) (quadExp q) (quadMant q)).hi = q.hi := by
    unfold quadEncode
    dsimp only
    rw [hsignPart, hMantMod]
    rw [Nat.mod_eq_of_lt (quadExp_lt q)]
    have hpow : ((q.hi / TWO48) / TWO15) * TWO63 =
        ((q.hi / TWO48) / TWO15) * TWO15 * TWO48 := by
      have h2 : TWO15 * TWO48 = TWO63 := by decide
      rw [← h2, Nat.mul_assoc]
    rw [hpow]
    rw [← Nat.add_mul]
    rw [← hbDecomp]
    have hdm := Nat.div_add_mod q.hi TWO48
    rw [Nat.mul_comm] at hdm
    exact hdm
  have hloEq : (quadEncode (quadSign q) (quadExp q) (quadMant q)).lo = q.lo := by
    unfold quadEncode
    dsimp only
    exact hMantLo
  cases q with
  | mk hi lo =>
      rw [QuadBits.mk.injEq]
      exact ⟨hhiEq, hloEq⟩

theorem quadHigh53_lt (q : QuadBits) (h : quadWell q) : quadHigh53 q < TWO53 := by
  unfold quadHigh53
  rcases h with ⟨hhi, hlo⟩
  have hm : q.hi % TWO48 < TWO48 := quadMantHi_lt q
  have hl : q.lo / TWO59 < 32 := by
    rw [Nat.div_lt_iff_lt_mul (by decide : 0 < TWO59)]
    have h2 : 32 * TWO59 = TWO64 := by decide
    rw [h2]
    exact hlo
  have hdiff : TWO48 - 1 = 281474976710655 := by decide
  have h32 : (TWO48 - 1) * 32 + 31 < TWO53 := by decide
  have hmul : (q.hi % TWO48) * 32 ≤ (TWO48 - 1) * 32 :=
    Nat.mul_le_mul_right 32 (Nat.le_sub_one_of_lt hm)
  omega

theorem quadLow59_lt (q : QuadBits) : quadLow59 q < TWO59 := by
  unfold quadLow59
  exact Nat.mod_lt _ (by decide : 0 < TWO59)

theorem quadMant_split (q : QuadBits) :
    quadMant q = quadHigh53 q * TWO59 + quadLow59 q := by
  unfold quadMant quadHigh53 quadLow59
  have hdm := Nat.div_add_mod q.lo TWO59
  rw [Nat.mul_comm] at hdm
  have h32 : 32 * TWO59 = TWO64 := by decide
  have hmul : ((q.hi % TWO48) * 32 + q.lo / TWO59) * TWO59 =
      (q.hi % TWO48) * 32 * TWO59 + (q.lo / TWO59) * TWO59 := by
    rw [Nat.add_mul]
  rw [hmul, Nat.mul_assoc, h32]
  omega

structure QuadLimbs where
  l0 : Nat
  l1 : Nat
  l2 : Nat
  l3 : Nat
  deriving DecidableEq

def quadLimbsWell (l : QuadLimbs) : Prop :=
  l.l0 < TWO32 ∧ l.l1 < TWO32 ∧ l.l2 < TWO32 ∧ l.l3 < TWO32

def quadLimbsOf (q : QuadBits) : QuadLimbs :=
  { l0 := q.lo % TWO32, l1 := q.lo / TWO32,
    l2 := q.hi % TWO32, l3 := q.hi / TWO32 }

def quadBitsOfLimbs (l : QuadLimbs) : QuadBits :=
  { hi := l.l3 * TWO32 + l.l2, lo := l.l1 * TWO32 + l.l0 }

theorem quadLimbsOf_bitsOfLimbs (l : QuadLimbs) (h : quadLimbsWell l) :
    quadLimbsOf (quadBitsOfLimbs l) = l := by
  rcases h with ⟨h0, _, h2, _⟩
  cases l with
  | mk l0 l1 l2 l3 =>
    unfold quadLimbsOf quadBitsOfLimbs
    dsimp only
    rw [QuadLimbs.mk.injEq]
    constructor
    · rw [Nat.add_comm (l1 * TWO32) l0]
      rw [Nat.add_mul_mod_self_right]
      exact Nat.mod_eq_of_lt h0
    · constructor
      · rw [Nat.add_comm (l1 * TWO32) l0]
        rw [Nat.mul_comm l1 TWO32]
        rw [Nat.add_mul_div_left _ _ (by decide : 0 < TWO32)]
        rw [Nat.div_eq_of_lt h0]
        exact Nat.zero_add _
      · constructor
        · rw [Nat.add_comm (l3 * TWO32) l2]
          rw [Nat.add_mul_mod_self_right]
          exact Nat.mod_eq_of_lt h2
        · rw [Nat.add_comm (l3 * TWO32) l2]
          rw [Nat.mul_comm l3 TWO32]
          rw [Nat.add_mul_div_left _ _ (by decide : 0 < TWO32)]
          rw [Nat.div_eq_of_lt h2]
          exact Nat.zero_add _

theorem quadBitsOf_limbsOf (q : QuadBits) (h : quadWell q) :
    quadBitsOfLimbs (quadLimbsOf q) = q := by
  rcases h with ⟨hhi, hlo⟩
  cases q with
  | mk hi lo =>
    unfold quadBitsOfLimbs quadLimbsOf
    dsimp only
    rw [QuadBits.mk.injEq]
    constructor
    · have hdm := Nat.div_add_mod hi TWO32
      rw [Nat.mul_comm] at hdm
      exact hdm
    · have hdm := Nat.div_add_mod lo TWO32
      rw [Nat.mul_comm] at hdm
      exact hdm


/-! ## Classification -/

inductive QuadClass where
  | zero
  | subnormal
  | normal
  | infinite
  | nan
  deriving DecidableEq

def quadClass (q : QuadBits) : QuadClass :=
  if quadExp q = 32767 then
    (if quadMant q = 0 then QuadClass.infinite else QuadClass.nan)
  else if quadExp q = 0 then
    (if quadMant q = 0 then QuadClass.zero else QuadClass.subnormal)
  else QuadClass.normal

theorem quadClass_zero_iff (q : QuadBits) :
    quadClass q = QuadClass.zero ↔ quadExp q = 0 ∧ quadMant q = 0 := by
  unfold quadClass
  by_cases htop : quadExp q = 32767
  · rw [ite_eq_left htop]
    constructor
    · intro h
      by_cases hm : quadMant q = 0
      · rw [ite_eq_left hm] at h
        cases h
      · rw [ite_eq_right hm] at h
        cases h
    · intro h
      rcases h with ⟨he, _⟩
      omega
  · rw [ite_eq_right htop]
    by_cases hzero : quadExp q = 0
    · rw [ite_eq_left hzero]
      by_cases hm : quadMant q = 0
      · rw [ite_eq_left hm]
        constructor
        · intro _
          exact ⟨hzero, hm⟩
        · intro _
          rfl
      · rw [ite_eq_right hm]
        constructor
        · intro h
          cases h
        · intro h
          exact absurd h.2 hm
    · rw [ite_eq_right hzero]
      constructor
      · intro h
        cases h
      · intro h
        exact absurd h.1 hzero

theorem quadClass_subnormal_iff (q : QuadBits) :
    quadClass q = QuadClass.subnormal ↔ quadExp q = 0 ∧ quadMant q ≠ 0 := by
  unfold quadClass
  by_cases htop : quadExp q = 32767
  · rw [ite_eq_left htop]
    constructor
    · intro h
      by_cases hm : quadMant q = 0
      · rw [ite_eq_left hm] at h
        cases h
      · rw [ite_eq_right hm] at h
        cases h
    · intro h
      rcases h with ⟨he, _⟩
      omega
  · rw [ite_eq_right htop]
    by_cases hzero : quadExp q = 0
    · rw [ite_eq_left hzero]
      by_cases hm : quadMant q = 0
      · rw [ite_eq_left hm]
        constructor
        · intro h
          cases h
        · intro h
          exact absurd hm h.2
      · rw [ite_eq_right hm]
        constructor
        · intro _
          exact ⟨hzero, hm⟩
        · intro _
          rfl
    · rw [ite_eq_right hzero]
      constructor
      · intro h
        cases h
      · intro h
        exact absurd h.1 hzero

theorem quadClass_infinite_iff (q : QuadBits) :
    quadClass q = QuadClass.infinite ↔ quadExp q = 32767 ∧ quadMant q = 0 := by
  unfold quadClass
  by_cases htop : quadExp q = 32767
  · rw [ite_eq_left htop]
    by_cases hm : quadMant q = 0
    · rw [ite_eq_left hm]
      constructor
      · intro _
        exact ⟨htop, hm⟩
      · intro _
        rfl
    · rw [ite_eq_right hm]
      constructor
      · intro h
        cases h
      · intro h
        exact absurd h.2 hm
  · rw [ite_eq_right htop]
    constructor
    · intro h
      by_cases hzero : quadExp q = 0
      · rw [ite_eq_left hzero] at h
        by_cases hm : quadMant q = 0
        · rw [ite_eq_left hm] at h
          cases h
        · rw [ite_eq_right hm] at h
          cases h
      · rw [ite_eq_right hzero] at h
        cases h
    · intro h
      rcases h with ⟨he, _⟩
      omega

theorem quadClass_nan_iff (q : QuadBits) :
    quadClass q = QuadClass.nan ↔ quadExp q = 32767 ∧ quadMant q ≠ 0 := by
  unfold quadClass
  by_cases htop : quadExp q = 32767
  · rw [ite_eq_left htop]
    by_cases hm : quadMant q = 0
    · rw [ite_eq_left hm]
      constructor
      · intro h
        cases h
      · intro h
        exact absurd hm h.2
    · rw [ite_eq_right hm]
      constructor
      · intro _
        exact ⟨htop, hm⟩
      · intro _
        rfl
  · rw [ite_eq_right htop]
    constructor
    · intro h
      by_cases hzero : quadExp q = 0
      · rw [ite_eq_left hzero] at h
        by_cases hm : quadMant q = 0
        · rw [ite_eq_left hm] at h
          cases h
        · rw [ite_eq_right hm] at h
          cases h
      · rw [ite_eq_right hzero] at h
        cases h
    · intro h
      rcases h with ⟨he, _⟩
      omega

theorem quadClass_normal_iff (q : QuadBits) :
    quadClass q = QuadClass.normal ↔ quadExp q ≠ 0 ∧ quadExp q ≠ 32767 := by
  unfold quadClass
  by_cases htop : quadExp q = 32767
  · rw [ite_eq_left htop]
    constructor
    · intro h
      by_cases hm : quadMant q = 0
      · rw [ite_eq_left hm] at h
        cases h
      · rw [ite_eq_right hm] at h
        cases h
    · intro h
      exact absurd htop h.2
  · rw [ite_eq_right htop]
    by_cases hzero : quadExp q = 0
    · rw [ite_eq_left hzero]
      constructor
      · intro h
        by_cases hm : quadMant q = 0
        · rw [ite_eq_left hm] at h
          cases h
        · rw [ite_eq_right hm] at h
          cases h
      · intro h
        exact absurd hzero h.1
    · rw [ite_eq_right hzero]
      constructor
      · intro _
        exact ⟨hzero, htop⟩
      · intro _
        rfl

theorem quadClass_exhaustive (q : QuadBits) :
    quadClass q = QuadClass.zero ∨ quadClass q = QuadClass.subnormal ∨
    quadClass q = QuadClass.normal ∨ quadClass q = QuadClass.infinite ∨
    quadClass q = QuadClass.nan := by
  unfold quadClass
  by_cases htop : quadExp q = 32767
  · rw [ite_eq_left htop]
    by_cases hm : quadMant q = 0
    · rw [ite_eq_left hm]
      exact Or.inr (Or.inr (Or.inr (Or.inl rfl)))
    · rw [ite_eq_right hm]
      exact Or.inr (Or.inr (Or.inr (Or.inr rfl)))
  · rw [ite_eq_right htop]
    by_cases hzero : quadExp q = 0
    · rw [ite_eq_left hzero]
      by_cases hm : quadMant q = 0
      · rw [ite_eq_left hm]
        exact Or.inl rfl
      · rw [ite_eq_right hm]
        exact Or.inr (Or.inl rfl)
    · rw [ite_eq_right hzero]
      exact Or.inr (Or.inr (Or.inl rfl))

def quadZeroBits : QuadBits := ⟨0, 0⟩
def quadNegZeroBits : QuadBits := ⟨TWO63, 0⟩
def quadOneBits : QuadBits := quadEncode false 16383 0
def quadMinNormalBits : QuadBits := quadEncode false 1 0
def quadMaxFiniteBits : QuadBits := quadEncode false 32766 (TWO112 - 1)
def quadSubnormalBits : QuadBits := quadEncode false 0 1
def quadInfBits : QuadBits := quadEncode false 32767 0
def quadNegInfBits : QuadBits := quadEncode true 32767 0
def quadNanBits : QuadBits := quadEncode false 32767 (TWO112 / 2)

theorem quadClass_examples :
    quadClass quadZeroBits = QuadClass.zero ∧
    quadClass quadNegZeroBits = QuadClass.zero ∧
    quadClass quadOneBits = QuadClass.normal ∧
    quadClass quadMinNormalBits = QuadClass.normal ∧
    quadClass quadMaxFiniteBits = QuadClass.normal ∧
    quadClass quadSubnormalBits = QuadClass.subnormal ∧
    quadClass quadInfBits = QuadClass.infinite ∧
    quadClass quadNegInfBits = QuadClass.infinite ∧
    quadClass quadNanBits = QuadClass.nan := by
  constructor
  · rw [quadClass_zero_iff]
    unfold quadZeroBits quadExp quadMant
    constructor <;> decide
  · constructor
    · rw [quadClass_zero_iff]
      unfold quadNegZeroBits quadExp quadMant
      constructor <;> decide
    · constructor
      · rw [quadClass_normal_iff]
        unfold quadOneBits
        rw [quadExp_encode]
        decide
      · constructor
        · rw [quadClass_normal_iff]
          unfold quadMinNormalBits
          rw [quadExp_encode]
          decide
        · constructor
          · rw [quadClass_normal_iff]
            unfold quadMaxFiniteBits
            rw [quadExp_encode]
            decide
          · constructor
            · rw [quadClass_subnormal_iff]
              unfold quadSubnormalBits
              constructor
              · rw [quadExp_encode]
                decide
              · rw [quadMant_encode _ _ _ (by decide : (1 : Nat) < TWO112)]
                decide
            · constructor
              · rw [quadClass_infinite_iff]
                unfold quadInfBits
                constructor
                · rw [quadExp_encode]
                  decide
                · rw [quadMant_encode _ _ _ (by decide : (0 : Nat) < TWO112)]
              · constructor
                · rw [quadClass_infinite_iff]
                  unfold quadNegInfBits
                  constructor
                  · rw [quadExp_encode]
                    decide
                  · rw [quadMant_encode _ _ _ (by decide : (0 : Nat) < TWO112)]
                · rw [quadClass_nan_iff]
                  unfold quadNanBits
                  constructor
                  · rw [quadExp_encode]
                    decide
                  · rw [quadMant_encode _ _ _ (by decide : TWO112 / 2 < TWO112)]
                    decide


/-! ## Sign bit flip and absolute value -/

theorem quadSignNat_eq_one_iff (q : QuadBits) (h : quadWell q) :
    quadSignNat q = 1 ↔ TWO63 ≤ q.hi := by
  rcases h with ⟨hhi, _⟩
  unfold quadSignNat
  constructor
  · intro h1
    by_cases hge : TWO63 ≤ q.hi
    · exact hge
    · have hlt : q.hi < TWO63 := by omega
      have hd : q.hi / TWO63 = 0 := Nat.div_eq_of_lt hlt
      rw [hd] at h1
      exact absurd h1 (by decide)
  · intro hge
    have hd : q.hi / TWO63 = 1 := by
      apply Nat.div_eq_of_lt_le
      · have : (1 : Nat) * TWO63 = TWO63 := by decide
        omega
      · have h2 : (1 + 1) * TWO63 = TWO64 := by decide
        omega
    rw [hd]

def quadNegBits (q : QuadBits) : QuadBits :=
  if TWO63 ≤ q.hi then { q with hi := q.hi - TWO63 }
  else { q with hi := q.hi + TWO63 }

def quadAbsBits (q : QuadBits) : QuadBits :=
  if TWO63 ≤ q.hi then quadNegBits q else q

theorem quadNegBits_laws (q : QuadBits) (h : quadWell q) :
    quadWell (quadNegBits q) ∧
    quadSignNat (quadNegBits q) = 1 - quadSignNat q ∧
    quadExp (quadNegBits q) = quadExp q ∧
    quadMantHi (quadNegBits q) = quadMantHi q ∧
    quadMant (quadNegBits q) = quadMant q ∧
    quadNegBits (quadNegBits q) = q := by
  have hsign01 : quadSignNat q < 2 := Nat.mod_lt _ (by decide : 0 < 2)
  have hsignIff := quadSignNat_eq_one_iff q h
  have hTWO63 : TWO63 = TWO48 * TWO15 := by decide
  have hTWO64 : TWO64 = TWO63 + TWO63 := by decide
  have hdivAdd : ∀ x : Nat, (x + TWO63) / TWO48 = x / TWO48 + TWO15 := by
    intro x
    rw [hTWO63]
    exact Nat.add_mul_div_left x TWO15 (by decide : 0 < TWO48)
  have hmodAdd : ∀ x : Nat, (x + TWO63) % TWO48 = x % TWO48 := by
    intro x
    rw [hTWO63]
    exact Nat.add_mul_mod_self_left x TWO48 TWO15
  rcases h with ⟨hhi, hlo⟩
  by_cases hge : TWO63 ≤ q.hi
  · have hneg : quadNegBits q = { hi := q.hi - TWO63, lo := q.lo } := by
      unfold quadNegBits
      rw [ite_eq_left hge]
    have hrlt : q.hi - TWO63 < TWO63 := by omega
    have hsign1 : quadSignNat q = 1 := hsignIff.mpr hge
    have hdivr : q.hi / TWO48 = (q.hi - TWO63) / TWO48 + TWO15 := by
      calc q.hi / TWO48 = ((q.hi - TWO63) + TWO63) / TWO48 := by
            rw [Nat.sub_add_cancel hge]
        _ = (q.hi - TWO63) / TWO48 + TWO15 := hdivAdd (q.hi - TWO63)
    have hmodr : q.hi % TWO48 = (q.hi - TWO63) % TWO48 := by
      calc q.hi % TWO48 = ((q.hi - TWO63) + TWO63) % TWO48 := by
            rw [Nat.sub_add_cancel hge]
        _ = (q.hi - TWO63) % TWO48 := hmodAdd (q.hi - TWO63)
    constructor
    · rw [hneg]
      constructor
      · dsimp only; omega
      · exact hlo
    · constructor
      · rw [hneg]
        change ((q.hi - TWO63) / TWO63) % 2 = 1 - quadSignNat q
        rw [Nat.div_eq_of_lt hrlt, hsign1]
      · constructor
        · rw [hneg]
          unfold quadExp
          rw [hdivr]
          rw [Nat.add_mod_right]
        · constructor
          · rw [hneg]
            unfold quadMantHi
            exact hmodr.symm
          · constructor
            · rw [hneg]
              unfold quadMant
              rw [show ({ hi := q.hi - TWO63, lo := q.lo } : QuadBits).hi % TWO48 =
                  (q.hi - TWO63) % TWO48 from rfl]
              rw [hmodr]
            · rw [hneg]
              unfold quadNegBits
              dsimp only
              rw [ite_eq_right (by omega : ¬ TWO63 ≤ q.hi - TWO63)]
              rw [QuadBits.mk.injEq]
              constructor
              · omega
              · rfl
  · have hlt : q.hi < TWO63 := by omega
    have hneg : quadNegBits q = { hi := q.hi + TWO63, lo := q.lo } := by
      unfold quadNegBits
      rw [ite_eq_right hge]
    have hsumge : TWO63 ≤ q.hi + TWO63 := by omega
    have hsign0 : quadSignNat q = 0 := by
      unfold quadSignNat
      rw [Nat.div_eq_of_lt hlt]
    have hdivr : (q.hi + TWO63) / TWO48 = q.hi / TWO48 + TWO15 := hdivAdd q.hi
    have hmodr : (q.hi + TWO63) % TWO48 = q.hi % TWO48 := hmodAdd q.hi
    constructor
    · rw [hneg]
      constructor
      · dsimp only; omega
      · exact hlo
    · constructor
      · rw [hneg]
        change ((q.hi + TWO63) / TWO63) % 2 = 1 - quadSignNat q
        have hd : (q.hi + TWO63) / TWO63 = 1 := by
          apply Nat.div_eq_of_lt_le
          · have : (1 : Nat) * TWO63 = TWO63 := by decide
            omega
          · have h2 : (1 + 1) * TWO63 = TWO64 := by decide
            omega
        rw [hd, hsign0]
      · constructor
        · rw [hneg]
          unfold quadExp
          rw [hdivr]
          rw [Nat.add_mod_right]
        · constructor
          · rw [hneg]
            unfold quadMantHi
            exact hmodr
          · constructor
            · rw [hneg]
              unfold quadMant
              rw [show ({ hi := q.hi + TWO63, lo := q.lo } : QuadBits).hi % TWO48 =
                  (q.hi + TWO63) % TWO48 from rfl]
              rw [hmodr]
            · rw [hneg]
              unfold quadNegBits
              dsimp only
              rw [ite_eq_left hsumge]
              rw [QuadBits.mk.injEq]
              constructor
              · omega
              · rfl

theorem quadNegBits_class (q : QuadBits) (h : quadWell q) :
    quadClass (quadNegBits q) = quadClass q := by
  have hl := quadNegBits_laws q h
  rcases hl with ⟨_, _, hexp, _, hmant, _⟩
  unfold quadClass
  rw [hexp, hmant]

theorem quadAbsBits_laws (q : QuadBits) (h : quadWell q) :
    quadWell (quadAbsBits q) ∧
    quadSignNat (quadAbsBits q) = 0 ∧
    quadExp (quadAbsBits q) = quadExp q ∧
    quadMant (quadAbsBits q) = quadMant q ∧
    quadAbsBits (quadAbsBits q) = quadAbsBits q ∧
    quadAbsBits (quadNegBits q) = quadAbsBits q := by
  have hl := quadNegBits_laws q h
  rcases hl with ⟨hwellN, hsignN, hexpN, hmantHiN, hmantN, hinvN⟩
  have hsign01 : quadSignNat q < 2 := Nat.mod_lt _ (by decide : 0 < 2)
  have hsignIff := quadSignNat_eq_one_iff q h
  by_cases hge : TWO63 ≤ q.hi
  · have habs : quadAbsBits q = quadNegBits q := by
      unfold quadAbsBits
      rw [ite_eq_left hge]
    have hsign1 : quadSignNat q = 1 := hsignIff.mpr hge
    have hsignNeg : quadSignNat (quadNegBits q) = 0 := by
      rw [hsignN, hsign1]
    have hnegLt : ¬ TWO63 ≤ (quadNegBits q).hi := by
      rw [← quadSignNat_eq_one_iff (quadNegBits q) hwellN, hsignNeg]
      decide
    have habsNeg : quadAbsBits (quadNegBits q) = quadNegBits q := by
      unfold quadAbsBits
      rw [ite_eq_right hnegLt]
    have habsNeg2 : quadAbsBits (quadAbsBits q) = quadAbsBits q := by
      rw [habs, habsNeg]
    constructor
    · rw [habs]; exact hwellN
    · constructor
      · rw [habs]; exact hsignNeg
      · constructor
        · rw [habs]; exact hexpN
        · constructor
          · rw [habs]; exact hmantN
          · constructor
            · exact habsNeg2
            · rw [habs, habsNeg]
  · have habs : quadAbsBits q = q := by
      unfold quadAbsBits
      rw [ite_eq_right hge]
    have hsign0 : quadSignNat q = 0 := by
      have hne : quadSignNat q ≠ 1 := fun h1 => hge (hsignIff.mp h1)
      omega
    have hgeN : TWO63 ≤ (quadNegBits q).hi := by
      rw [← quadSignNat_eq_one_iff (quadNegBits q) hwellN]
      rw [hsignN, hsign0]
    have habsNeg : quadAbsBits (quadNegBits q) = q := by
      have hneg : quadNegBits q = { hi := q.hi + TWO63, lo := q.lo } := by
        unfold quadNegBits
        rw [ite_eq_right hge]
      rw [hneg]
      unfold quadAbsBits
      dsimp only
      rw [ite_eq_left (by omega : TWO63 ≤ q.hi + TWO63)]
      unfold quadNegBits
      dsimp only
      rw [ite_eq_left (by omega : TWO63 ≤ q.hi + TWO63)]
      rw [QuadBits.mk.injEq]
      constructor
      · omega
      · rfl
    constructor
    · rw [habs]; exact h
    · constructor
      · rw [habs]; exact hsign0
      · constructor
        · rw [habs]
        · constructor
          · rw [habs]
          · constructor
            · rw [habs, habs]
            · rw [habsNeg, habs]

theorem quadNegBits_examples :
    quadNegBits quadZeroBits = quadNegZeroBits ∧
    quadNegBits quadNegZeroBits = quadZeroBits ∧
    quadAbsBits quadNegZeroBits = quadZeroBits ∧
    quadNegBits quadInfBits = quadNegInfBits ∧
    quadNegBits quadNegInfBits = quadInfBits := by
  decide


/-! ## Conversion helpers (double-double pair projections) -/

structure F128Pair where
  hi : Int
  lo : Int
  deriving DecidableEq

def f128FromFloat (x : Int) : F128Pair := ⟨x, 0⟩
def f128ToFloat (p : F128Pair) : Int := p.hi
def f128FromF64 (x : Int) : F128Pair := f128FromFloat x
def f128ToF64 (p : F128Pair) : Int := p.hi
def f128FromF32 (x : Int) : F128Pair := f128FromFloat x
def f128ToF32 (p : F128Pair) : Int := p.hi

def f128Unary (op : Int → Int) (a : F128Pair) : F128Pair := ⟨op a.hi, 0⟩
def f128Binary (op : Int → Int → Int) (a b : F128Pair) : F128Pair :=
  ⟨op a.hi b.hi, 0⟩

theorem f128FromFloat_fields (x : Int) :
    (f128FromFloat x).hi = x ∧ (f128FromFloat x).lo = 0 ∧
    f128FromF64 x = f128FromFloat x ∧ f128FromF32 x = f128FromFloat x := by
  simp [f128FromFloat, f128FromF64, f128FromF32]

theorem f128Conversions_roundtrip (x : Int) :
    f128ToFloat (f128FromFloat x) = x ∧
    f128ToF64 (f128FromF64 x) = x ∧
    f128ToF32 (f128FromF32 x) = x := by
  simp [f128ToFloat, f128FromFloat, f128ToF64, f128FromF64,
        f128ToF32, f128FromF32]

theorem f128Unary_binary_fields (op1 : Int → Int) (op2 : Int → Int → Int)
    (a b : F128Pair) :
    (f128Unary op1 a).hi = op1 a.hi ∧ (f128Unary op1 a).lo = 0 ∧
    (f128Binary op2 a b).hi = op2 a.hi b.hi ∧
    (f128Binary op2 a b).lo = 0 := by
  simp [f128Unary, f128Binary]

/-! ## Euclidean-style rounding of exact dyadic magnitudes -/

/-- Round `mag / 2^k` to a `Nat`, ties to even (for `k = 0` the value is exact). -/
def roundTiesEvenMag (mag k : Nat) : Nat :=
  if k = 0 then mag
  else if mag % 2 ^ k < 2 ^ (k - 1) then mag / 2 ^ k
  else if 2 ^ (k - 1) < mag % 2 ^ k then mag / 2 ^ k + 1
  else if (mag / 2 ^ k) % 2 = 0 then mag / 2 ^ k
  else mag / 2 ^ k + 1

structure Dyadic where
  neg : Bool
  mag : Nat
  k : Nat

def dyadicNeg (d : Dyadic) : Dyadic := { d with neg := !d.neg }

def dyadicRoundTiesEven (d : Dyadic) : Int :=
  match d.neg with
  | true => -((roundTiesEvenMag d.mag d.k : Nat) : Int)
  | false => ((roundTiesEvenMag d.mag d.k : Nat) : Int)

theorem roundTiesEvenMag_zero_shift (mag : Nat) :
    roundTiesEvenMag mag 0 = mag := by
  unfold roundTiesEvenMag
  rfl

theorem roundTiesEvenMag_bounds (mag k : Nat) (hk : 1 ≤ k) :
    mag / 2 ^ k ≤ roundTiesEvenMag mag k ∧
    roundTiesEvenMag mag k ≤ mag / 2 ^ k + 1 := by
  have hk0 : ¬ k = 0 := by omega
  unfold roundTiesEvenMag
  rw [ite_eq_right hk0]
  by_cases hlt : mag % 2 ^ k < 2 ^ (k - 1)
  · rw [ite_eq_left hlt]
    omega
  · rw [ite_eq_right hlt]
    by_cases hgt : 2 ^ (k - 1) < mag % 2 ^ k
    · rw [ite_eq_left hgt]
      omega
    · rw [ite_eq_right hgt]
      by_cases hev : (mag / 2 ^ k) % 2 = 0
      · rw [ite_eq_left hev]
        omega
      · rw [ite_eq_right hev]
        omega

theorem roundTiesEvenMag_tie_even (mag k : Nat) (hk : 1 ≤ k)
    (htie : mag % 2 ^ k = 2 ^ (k - 1))
    (heven : (mag / 2 ^ k) % 2 = 0) :
    roundTiesEvenMag mag k = mag / 2 ^ k := by
  have hk0 : ¬ k = 0 := by omega
  have hpow : 2 ^ k = 2 ^ (k - 1) * 2 := by
    calc 2 ^ k = 2 ^ ((k - 1) + 1) :=
          congrArg (fun n => 2 ^ n) (by omega : k = (k - 1) + 1)
      _ = 2 ^ (k - 1) * 2 := Nat.pow_succ 2 (k - 1)
  have hpos : 0 < 2 ^ (k - 1) := Nat.two_pow_pos (k - 1)
  have hlt : ¬ mag % 2 ^ k < 2 ^ (k - 1) := by omega
  have hgt : ¬ 2 ^ (k - 1) < mag % 2 ^ k := by omega
  unfold roundTiesEvenMag
  rw [ite_eq_right hk0, ite_eq_right hlt, ite_eq_right hgt, ite_eq_left heven]

theorem dyadicRoundTiesEven_neg (d : Dyadic) :
    dyadicRoundTiesEven (dyadicNeg d) = - dyadicRoundTiesEven d := by
  cases d with
  | mk neg mag k =>
      cases neg <;> simp [dyadicRoundTiesEven, dyadicNeg]

def truncMag (mag k : Nat) : Nat := mag / 2 ^ k

def dyadicTrunc (d : Dyadic) : Int :=
  match d.neg with
  | true => -((truncMag d.mag d.k : Nat) : Int)
  | false => ((truncMag d.mag d.k : Nat) : Int)

theorem dyadicTrunc_laws (d : Dyadic) :
    dyadicTrunc (dyadicNeg d) = - dyadicTrunc d ∧
    dyadicTrunc { d with k := 0 } =
      (match d.neg with
       | true => -((d.mag : Nat) : Int)
       | false => ((d.mag : Nat) : Int)) ∧
    (d.mag < 2 ^ d.k → dyadicTrunc d = 0) := by
  constructor
  · cases d with
    | mk neg mag k => cases neg <;> simp [dyadicTrunc, dyadicNeg]
  · constructor
    · cases d with
      | mk neg mag k => cases neg <;> simp [dyadicTrunc, truncMag]
    · intro h
      unfold dyadicTrunc truncMag
      cases hneg : d.neg <;> simp [Nat.div_eq_of_lt h]

def floorMag (mag k : Nat) : Nat := mag / 2 ^ k

def ceilMag (mag k : Nat) : Nat :=
  if mag % 2 ^ k = 0 then mag / 2 ^ k else mag / 2 ^ k + 1

def dyadicFloor (d : Dyadic) : Int :=
  match d.neg with
  | true => -((ceilMag d.mag d.k : Nat) : Int)
  | false => ((floorMag d.mag d.k : Nat) : Int)

def dyadicCeil (d : Dyadic) : Int :=
  match d.neg with
  | true => -((floorMag d.mag d.k : Nat) : Int)
  | false => ((ceilMag d.mag d.k : Nat) : Int)

theorem dyadicFloor_le_ceil (d : Dyadic) :
    dyadicFloor d ≤ dyadicCeil d := by
  have hle : floorMag d.mag d.k ≤ ceilMag d.mag d.k := by
    unfold floorMag ceilMag
    by_cases hr : d.mag % 2 ^ d.k = 0
    · rw [ite_eq_left hr]
      omega
    · rw [ite_eq_right hr]
      omega
  have hleInt : ((floorMag d.mag d.k : Nat) : Int) ≤
      ((ceilMag d.mag d.k : Nat) : Int) := Int.ofNat_le.mpr hle
  cases d with
  | mk neg mag k =>
      cases neg <;> simp [dyadicFloor, dyadicCeil] <;> omega

theorem dyadicFloor_ceil_neg (d : Dyadic) :
    dyadicFloor (dyadicNeg d) = - dyadicCeil d ∧
    dyadicCeil (dyadicNeg d) = - dyadicFloor d := by
  cases d with
  | mk neg mag k =>
      cases neg <;> simp [dyadicFloor, dyadicCeil, dyadicNeg]

def fractMag (mag k : Nat) : Nat := mag % 2 ^ k

theorem dyadicFractMag_lt (mag k : Nat) :
    fractMag mag k < 2 ^ k ∧ fractMag mag k + truncMag mag k * 2 ^ k = mag := by
  constructor
  · unfold fractMag
    exact Nat.mod_lt _ (Nat.two_pow_pos k)
  · unfold fractMag truncMag
    have hdm := Nat.div_add_mod mag (2 ^ k)
    rw [Nat.mul_comm] at hdm
    omega

theorem dyadicFloor_ceil_examples :
    dyadicFloor ⟨false, 3, 1⟩ = 1 ∧ dyadicCeil ⟨false, 3, 1⟩ = 2 ∧
    dyadicTrunc ⟨false, 3, 1⟩ = 1 ∧ dyadicRoundTiesEven ⟨false, 3, 1⟩ = 2 ∧
    dyadicFloor ⟨true, 3, 1⟩ = -2 ∧ dyadicCeil ⟨true, 3, 1⟩ = -1 ∧
    dyadicTrunc ⟨true, 3, 1⟩ = -1 ∧ dyadicRoundTiesEven ⟨true, 3, 1⟩ = -2 ∧
    dyadicRoundTiesEven ⟨false, 1, 1⟩ = 0 ∧
    dyadicRoundTiesEven ⟨false, 5, 1⟩ = 2 ∧
    dyadicRoundTiesEven ⟨false, 7, 2⟩ = 2 ∧
    dyadicRoundTiesEven ⟨false, 5, 2⟩ = 1 ∧
    dyadicFloor ⟨true, 7, 2⟩ = -2 ∧ dyadicCeil ⟨true, 7, 2⟩ = -1 ∧
    dyadicTrunc ⟨true, 7, 2⟩ = -1 := by
  decide


/-! ## Total order key, max/min and NaN-aware maximum/minimum -/

def quadRaw (q : QuadBits) : Nat := q.hi * TWO64 + q.lo

def quadKeyBy (s : Bool) (raw : Nat) : Nat :=
  match s with
  | true => TWO128 - 1 - raw
  | false => raw + TWO127

def quadKey (q : QuadBits) : Nat := quadKeyBy (quadSign q) (quadRaw q)

def quadTotalCmp (a b : QuadBits) : Int :=
  if quadKey a < quadKey b then -1
  else if quadKey b < quadKey a then 1
  else 0

def quadMax (a b : QuadBits) : QuadBits :=
  if 0 ≤ quadTotalCmp a b then a else b

def quadMin (a b : QuadBits) : QuadBits :=
  if quadTotalCmp a b ≤ 0 then a else b

abbrev quadIsNan (q : QuadBits) : Prop := quadClass q = QuadClass.nan

def quadMaximum (a b : QuadBits) : QuadBits :=
  if quadIsNan a then b
  else if quadIsNan b then a
  else quadMax a b

def quadMinimum (a b : QuadBits) : QuadBits :=
  if quadIsNan a then b
  else if quadIsNan b then a
  else quadMin a b

theorem quadTotalCmp_refl (a : QuadBits) : quadTotalCmp a a = 0 := by
  unfold quadTotalCmp
  have h1 : ¬ quadKey a < quadKey a := by omega
  rw [ite_eq_right h1, ite_eq_right h1]

theorem quadTotalCmp_antisym (a b : QuadBits) :
    quadTotalCmp a b = - quadTotalCmp b a := by
  unfold quadTotalCmp
  by_cases h1 : quadKey a < quadKey b
  · have h2 : ¬ quadKey b < quadKey a := by omega
    simp [h1, h2]
  · by_cases h2 : quadKey b < quadKey a
    · simp [h1, h2]
    · simp [h1, h2]

theorem quadTotalCmp_trichotomy (a b : QuadBits) :
    quadTotalCmp a b = -1 ∨ quadTotalCmp a b = 0 ∨ quadTotalCmp a b = 1 := by
  unfold quadTotalCmp
  by_cases h1 : quadKey a < quadKey b
  · rw [ite_eq_left h1]
    exact Or.inl rfl
  · rw [ite_eq_right h1]
    by_cases h2 : quadKey b < quadKey a
    · rw [ite_eq_left h2]
      exact Or.inr (Or.inr rfl)
    · rw [ite_eq_right h2]
      exact Or.inr (Or.inl rfl)

theorem quadTotalCmp_eq_zero_iff (a b : QuadBits) (ha : quadWell a) (hb : quadWell b) :
    quadTotalCmp a b = 0 ↔ a = b := by
  have hcmp : quadTotalCmp a b = 0 ↔ quadKey a = quadKey b := by
    unfold quadTotalCmp
    by_cases h1 : quadKey a < quadKey b
    · rw [ite_eq_left h1]
      constructor
      · intro h
        exact absurd h (by decide)
      · intro heq
        omega
    · rw [ite_eq_right h1]
      by_cases h2 : quadKey b < quadKey a
      · rw [ite_eq_left h2]
        constructor
        · intro h
          exact absurd h (by decide)
        · intro heq
          omega
      · rw [ite_eq_right h2]
        constructor
        · intro _
          omega
        · intro _
          rfl
  rw [hcmp]
  constructor
  · intro hkey
    have hmod : ∀ (hi lo : Nat), lo < TWO64 → (hi * TWO64 + lo) % TWO64 = lo := by
      intro hi lo hlo
      rw [Nat.add_comm (hi * TWO64) lo]
      rw [Nat.add_mul_mod_self_right]
      exact Nat.mod_eq_of_lt hlo
    have hdiv : ∀ (hi lo : Nat), lo < TWO64 → (hi * TWO64 + lo) / TWO64 = hi := by
      intro hi lo hlo
      rw [Nat.add_comm (hi * TWO64) lo]
      rw [Nat.mul_comm hi TWO64]
      rw [Nat.add_mul_div_left _ _ (by decide : 0 < TWO64)]
      rw [Nat.div_eq_of_lt hlo]
      exact Nat.zero_add _
    have rawInj : ∀ x y : QuadBits, quadWell x → quadWell y →
        quadRaw x = quadRaw y → x = y := by
      intro x y hx hy heq
      rcases hx with ⟨hxhi, hxlo⟩
      rcases hy with ⟨hyhi, hylo⟩
      unfold quadRaw at heq
      have hloEq : x.lo = y.lo := by
        have h1 := congrArg (fun n => n % TWO64) heq
        rw [hmod x.hi x.lo hxlo, hmod y.hi y.lo hylo] at h1
        exact h1
      have hhiEq : x.hi = y.hi := by
        have h1 := congrArg (fun n => n / TWO64) heq
        rw [hdiv x.hi x.lo hxlo, hdiv y.hi y.lo hylo] at h1
        exact h1
      rw [QuadBits.mk.injEq]
      exact ⟨hhiEq, hloEq⟩
    have rawLt : ∀ q, quadWell q → quadRaw q < TWO128 := by
      intro q hq
      rcases hq with ⟨hqhi, hqlo⟩
      unfold quadRaw
      have him : q.hi ≤ TWO64 - 1 := Nat.le_sub_one_of_lt hqhi
      have hlo : q.lo ≤ TWO64 - 1 := Nat.le_sub_one_of_lt hqlo
      have h1 : q.hi * TWO64 ≤ (TWO64 - 1) * TWO64 :=
        Nat.mul_le_mul_right TWO64 him
      have h2 : (TWO64 - 1) * TWO64 + (TWO64 - 1) < TWO128 := by decide
      omega
    have signTrueRaw : ∀ q, quadWell q → quadSign q = true →
        TWO127 ≤ quadRaw q := by
      intro q hq hs
      have hs1 : quadSignNat q = 1 := by
        unfold quadSign at hs
        exact of_decide_eq_true hs
      have hge := (quadSignNat_eq_one_iff q hq).mp hs1
      have hmul : TWO63 * TWO64 ≤ q.hi * TWO64 :=
        Nat.mul_le_mul_right TWO64 hge
      have hpow : TWO63 * TWO64 = TWO127 := by decide
      have hlo := Nat.zero_le q.lo
      unfold quadRaw
      omega
    have signFalseRaw : ∀ q, quadWell q → quadSign q = false →
        quadRaw q < TWO127 := by
      intro q hq hs
      have hs0 : quadSignNat q ≠ 1 := by
        intro h1
        unfold quadSign at hs
        rw [h1] at hs
        exact absurd hs (by decide)
      have hgeNot : ¬ TWO63 ≤ q.hi :=
        fun hge => hs0 ((quadSignNat_eq_one_iff q hq).mpr hge)
      have hlt : q.hi < TWO63 := by omega
      rcases hq with ⟨hqhi, hqlo⟩
      have him : q.hi ≤ TWO63 - 1 := Nat.le_sub_one_of_lt hlt
      have h1 : q.hi * TWO64 ≤ (TWO63 - 1) * TWO64 :=
        Nat.mul_le_mul_right TWO64 him
      have hlo := Nat.le_sub_one_of_lt hqlo
      have hbound : (TWO63 - 1) * TWO64 + (TWO64 - 1) < TWO127 := by decide
      unfold quadRaw
      omega
    have keyTrueLt : ∀ q, quadWell q → quadSign q = true → quadKey q < TWO127 := by
      intro q hq hs
      have hraw := signTrueRaw q hq hs
      have hrlt := rawLt q hq
      have h2 : TWO128 = TWO127 + TWO127 := by decide
      unfold quadKey quadKeyBy
      rw [hs]
      dsimp only
      omega
    have keyFalseGe : ∀ q, quadWell q → quadSign q = false → TWO127 ≤ quadKey q := by
      intro q hq hs
      have hraw := signFalseRaw q hq hs
      unfold quadKey quadKeyBy
      rw [hs]
      dsimp only
      omega
    have hsign : quadSign a = quadSign b := by
      cases hsa : quadSign a <;> cases hsb : quadSign b
      · rfl
      · exfalso
        have h1 := keyFalseGe a ha hsa
        have h2 := keyTrueLt b hb hsb
        omega
      · exfalso
        have h1 := keyTrueLt a ha hsa
        have h2 := keyFalseGe b hb hsb
        omega
      · rfl
    have hrawEq : quadRaw a = quadRaw b := by
      unfold quadKey at hkey
      rw [hsign] at hkey
      cases hs : quadSign b with
      | false =>
          unfold quadKeyBy at hkey
          rw [hs] at hkey
          dsimp only at hkey
          omega
      | true =>
          unfold quadKeyBy at hkey
          rw [hs] at hkey
          dsimp only at hkey
          have h1 := rawLt a ha
          have h2 := rawLt b hb
          omega
    exact rawInj a b ha hb hrawEq
  · intro heq
    rw [heq]

theorem quadTotalCmp_examples :
    quadTotalCmp quadNegInfBits quadNegZeroBits = -1 ∧
    quadTotalCmp quadNegZeroBits quadZeroBits = -1 ∧
    quadTotalCmp quadZeroBits quadOneBits = -1 ∧
    quadTotalCmp quadOneBits quadInfBits = -1 ∧
    quadTotalCmp quadInfBits quadNanBits = -1 ∧
    quadTotalCmp quadNanBits quadZeroBits = 1 ∧
    quadTotalCmp quadZeroBits quadZeroBits = 0 := by
  decide

theorem quadMaximum_nan_left (a b : QuadBits) (h : quadIsNan a) :
    quadMaximum a b = b := by
  unfold quadMaximum
  rw [ite_eq_left h]

theorem quadMaximum_nan_right (a b : QuadBits)
    (ha : ¬ quadIsNan a) (hb : quadIsNan b) :
    quadMaximum a b = a := by
  unfold quadMaximum
  rw [ite_eq_right ha, ite_eq_left hb]

theorem quadMaximum_not_nan (a b : QuadBits)
    (ha : ¬ quadIsNan a) (hb : ¬ quadIsNan b) :
    quadMaximum a b = quadMax a b := by
  unfold quadMaximum
  rw [ite_eq_right ha, ite_eq_right hb]

theorem quadMinimum_laws (a b : QuadBits) :
    (quadIsNan a → quadMinimum a b = b) ∧
    (¬ quadIsNan a → quadIsNan b → quadMinimum a b = a) ∧
    (¬ quadIsNan a → ¬ quadIsNan b → quadMinimum a b = quadMin a b) := by
  constructor
  · intro h
    unfold quadMinimum
    rw [ite_eq_left h]
  · constructor
    · intro ha hb
      unfold quadMinimum
      rw [ite_eq_right ha, ite_eq_left hb]
    · intro ha hb
      unfold quadMinimum
      rw [ite_eq_right ha, ite_eq_right hb]


/-! ## Exponentiation-by-squaring loop contract (`f128x_powi`) -/

def powiAux (fuel result base e : Nat) : Nat :=
  match fuel with
  | 0 => result
  | fuel + 1 =>
      if e = 0 then result
      else
        let result' := if e % 2 = 1 then result * base else result
        let e' := e / 2
        let base' := if e' = 0 then base else base * base
        powiAux fuel result' base' e'

def powiNat (base e : Nat) : Nat := powiAux e 1 base e

def powiSigned (recip : Nat → Nat) (a : Nat) (n : Int) : Nat :=
  if n < 0 then powiNat (recip a) n.natAbs else powiNat a n.natAbs

theorem powiNat_zero_one (a : Nat) :
    powiNat a 0 = 1 ∧ powiNat a 1 = a := by
  constructor
  · rfl
  · simp [powiNat, powiAux]

theorem powiNat_examples :
    powiNat 2 10 = 1024 ∧ powiNat 3 5 = 243 ∧
    powiNat 5 0 = 1 ∧ powiNat 7 1 = 7 ∧ powiNat 0 0 = 1 := by
  decide

theorem powiNat_spec (base : Nat) : ∀ e, powiNat base e = base ^ e := by
  have mulpow : ∀ (b : Nat) (q : Nat), (b * b) ^ q = b ^ (2 * q) := by
    intro b q
    rw [Nat.mul_pow]
    rw [← Nat.pow_add]
    have h : q + q = 2 * q := by omega
    rw [h]
  have hspec : ∀ fuel (r b e : Nat), e ≤ fuel →
      powiAux fuel r b e = r * b ^ e := by
    intro fuel
    induction fuel with
    | zero =>
        intro r b e he
        have he0 : e = 0 := by omega
        rw [he0]
        simp [powiAux]
    | succ f ih =>
        intro r b e he
        by_cases he0 : e = 0
        · rw [he0]
          simp [powiAux]
        · have hstep : powiAux (f + 1) r b e =
              powiAux f (if e % 2 = 1 then r * b else r)
                (if e / 2 = 0 then b else b * b) (e / 2) := by
            simp only [powiAux]
            rw [ite_eq_right he0]
          rw [hstep]
          have hle : e / 2 ≤ f := by
            rw [Nat.div_le_iff_le_mul (by decide : 0 < 2)]
            omega
          rw [ih _ _ _ hle]
          have hmod : e % 2 < 2 := Nat.mod_lt _ (by decide : 0 < 2)
          by_cases hq0 : e / 2 = 0
          · have he1 : e = 1 := by
              have hdm := Nat.div_add_mod e 2
              rw [hq0] at hdm
              omega
            subst he1
            simp
          · rw [ite_eq_right hq0]
            have hdm := Nat.div_add_mod e 2
            rw [Nat.mul_comm] at hdm
            by_cases hodd : e % 2 = 1
            · rw [ite_eq_left hodd]
              have he_e : e = 2 * (e / 2) + 1 := by omega
              have hpe : b ^ e = b ^ (2 * (e / 2)) * b := by
                calc b ^ e = b ^ (2 * (e / 2) + 1) :=
                      congrArg (fun n => b ^ n) he_e
                  _ = b ^ (2 * (e / 2)) * b := Nat.pow_succ b (2 * (e / 2))
              have hmp := mulpow b (e / 2)
              rw [hmp, hpe, Nat.mul_assoc, Nat.mul_comm b (b ^ (2 * (e / 2)))]
            · have heven : e % 2 = 0 := by omega
              rw [ite_eq_right hodd]
              have he_e : e = 2 * (e / 2) := by omega
              have hpe : b ^ e = b ^ (2 * (e / 2)) :=
                congrArg (fun n => b ^ n) he_e
              rw [hpe, mulpow]
  intro e
  have h := hspec e 1 base e (by omega)
  unfold powiNat
  rw [h, Nat.one_mul]

theorem powiSigned_branches (recip : Nat → Nat) (a : Nat) (n : Int) :
    (n < 0 → powiSigned recip a n = powiNat (recip a) n.natAbs) ∧
    (¬ n < 0 → powiSigned recip a n = powiNat a n.natAbs) := by
  constructor
  · intro h
    unfold powiSigned
    rw [ite_eq_left h]
  · intro h
    unfold powiSigned
    rw [ite_eq_right h]

end XDesign.Stdlib.F128More
