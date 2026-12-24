/-
  XDesign.StdlibArchMoreD
  ------------------------
  Lean models and machine-checked contract laws for selected pure helper
  families in X's `stdlib/ext/arch/x86half.x` (1453 functions) and
  `stdlib/ext/arch/hexagonv.x` (330 functions), extending the earlier
  `StdlibExtMop.lean`, `StdlibArchMore.lean`, and `StdlibArchMoreB.lean`
  ledgers with families not covered there (see `formal/ProofLedgerArchMoreD.md`):

  * `x86half.x`: rounding-control selection, f16 tiny/overflow encodings,
    `rshift_round` rounding modes, `fpclass_one` predicates, `word64_u16`
    lane packing, `bit64`, `str_n`/`str_width`, `parity8`, `hsplat`,
    `absdiff_i`, and AMX tile byte/u16/u32 accessors.
  * `hexagonv.x`: `bit_mod`, `cmp_r`/`half_equals_imm`/`p_equals_r`,
    `q_vsetq`, `q_vand`, `v_qmask`, `vadd_clb`, `vpopcount_v`,
    `p_lanes`/`p_pack`, `p_tlbmatch`, and `p_vcmp_any`.

  Conventions
  * Bit patterns are `Nat` low-bit patterns; `uxW v w = v % 2^w` models
    `arch.ux`, `maskW w = 2^w - 1` models `bits.mask`.  Signed 32-bit
    interpretation in `sx32` is `Int`; other models stay in `Nat`.
  * Reasoning uses Lean core only (`import Init`), no Mathlib; branching is
    explicit `by_cases` with `ite_eq_left`/`ite_eq_right` (plus definitional
    `match` reduction), and arithmetic closes with `omega`/`decide`.
  * Coverage is selective: these are semantic models of the listed helpers,
    not a proof of all 1783 functions or of imperative loop execution.
-/
import Init

namespace XDesign.Stdlib.ArchMoreD

def maskW (w : Nat) : Nat := 2 ^ w - 1
def uxW (v w : Nat) : Nat := v % 2 ^ w
def bitAt (v k : Nat) : Nat := (v / 2 ^ k) % 2
def hasBit (v k : Nat) : Bool := decide (bitAt v k = 1)

-- ===== x86half.x: rounding-control extraction =====
def rcModel (mxcsr imm : Nat) : Nat :=
  if (imm / 4) % 2 = 1 then (mxcsr / 2 ^ 13) % 4 else imm % 4

theorem rcModel_lt4 (mxcsr imm : Nat) : rcModel mxcsr imm < 4 := by
  unfold rcModel
  by_cases h : (imm / 4) % 2 = 1
  · rw [ite_eq_left h]
    exact Nat.mod_lt _ (by decide : 0 < 4)
  · rw [ite_eq_right h]
    exact Nat.mod_lt _ (by decide : 0 < 4)

theorem rcModel_spec (mxcsr imm : Nat) :
    ((imm / 4) % 2 = 0 → rcModel mxcsr imm = imm % 4) ∧
      ((imm / 4) % 2 = 1 → rcModel mxcsr imm = (mxcsr / 2 ^ 13) % 4) := by
  constructor
  · intro h
    unfold rcModel
    have hb : ¬ ((imm / 4) % 2 = 1) := by omega
    rw [ite_eq_right hb]
  · intro h
    unfold rcModel
    rw [ite_eq_left h]

-- ===== x86half.x: f2h_tiny / f2h_ovf =====
def f2hTiny (sign rc : Nat) : Nat :=
  if rc = 1 ∧ sign = 1 then 32769
  else if rc = 2 ∧ sign = 0 then 1
  else sign * 32768

theorem f2hTiny_lt (sign rc : Nat) (hs : sign < 2) : f2hTiny sign rc < 65536 := by
  unfold f2hTiny
  by_cases h1 : rc = 1 ∧ sign = 1
  · rw [ite_eq_left h1]; omega
  · rw [ite_eq_right h1]
    by_cases h2 : rc = 2 ∧ sign = 0
    · rw [ite_eq_left h2]; omega
    · rw [ite_eq_right h2]; omega

theorem f2hTiny_spec :
    f2hTiny 1 1 = 32769 ∧ f2hTiny 0 2 = 1 ∧
      f2hTiny 0 0 = 0 ∧ f2hTiny 1 0 = 32768 ∧
      f2hTiny 0 1 = 0 ∧ f2hTiny 1 2 = 32768 ∧
      f2hTiny 1 3 = 32768 := by
  decide

def f2hOvf (sign rc : Nat) : Nat :=
  let inf := rc = 0 ∨ (rc = 1 ∧ sign = 1) ∨ (rc = 2 ∧ sign = 0)
  if inf then sign * 32768 + 31744 else sign * 32768 + 31743

theorem f2hOvf_lt_sign (sign rc : Nat) (hs : sign < 2) :
    f2hOvf sign rc < 65536 ∧ f2hOvf sign rc / 32768 = sign := by
  unfold f2hOvf
  dsimp only
  by_cases hi : rc = 0 ∨ (rc = 1 ∧ sign = 1) ∨ (rc = 2 ∧ sign = 0)
  · rw [ite_eq_left hi]; omega
  · rw [ite_eq_right hi]; omega

theorem f2hOvf_inf_iff (sign rc : Nat) :
    (f2hOvf sign rc % 32768 = 31744 ↔
      rc = 0 ∨ (rc = 1 ∧ sign = 1) ∨ (rc = 2 ∧ sign = 0)) ∧
    (rc = 3 → f2hOvf sign rc % 32768 = 31743) := by
  unfold f2hOvf
  dsimp only
  constructor
  · by_cases hi : rc = 0 ∨ (rc = 1 ∧ sign = 1) ∨ (rc = 2 ∧ sign = 0)
    · rw [ite_eq_left hi]
      constructor
      · intro _; exact hi
      · intro _; omega
    · rw [ite_eq_right hi]
      constructor
      · intro h; omega
      · intro h; exact absurd h hi
  · intro h3
    have hno : ¬ (rc = 0 ∨ (rc = 1 ∧ sign = 1) ∨ (rc = 2 ∧ sign = 0)) := by omega
    rw [ite_eq_right hno]
    omega

-- ===== x86half.x: rshift_round =====
def rshiftQ (sig shift : Nat) : Nat := uxW sig 64 / 2 ^ shift
def rshiftRem (sig shift : Nat) : Nat := uxW sig 64 - rshiftQ sig shift * 2 ^ shift

def rshiftInc (sig shift rc sign : Nat) : Bool :=
  if shift = 0 then false
  else if rc = 0 then
    if rshiftRem sig shift > 2 ^ (shift - 1) ∨
        (rshiftRem sig shift = 2 ^ (shift - 1) ∧ rshiftQ sig shift % 2 = 1)
    then true else false
  else if rc = 1 then
    if sign = 1 ∧ rshiftRem sig shift ≠ 0 then true else false
  else if rc = 2 then
    if sign = 0 ∧ rshiftRem sig shift ≠ 0 then true else false
  else false

def rshiftRound (sig shift rc sign : Nat) : Nat :=
  if shift = 0 then sig
  else if rshiftInc sig shift rc sign then rshiftQ sig shift + 1
  else rshiftQ sig shift

theorem rshiftRound_nonpos (sig shift rc sign : Nat) (h : shift ≤ 0) :
    rshiftRound sig shift rc sign = sig := by
  unfold rshiftRound
  have h0 : shift = 0 := by omega
  rw [ite_eq_left h0]

theorem rshiftRound_bounds (sig shift rc sign : Nat) (hsh : 0 < shift) :
    rshiftQ sig shift ≤ rshiftRound sig shift rc sign ∧
      rshiftRound sig shift rc sign ≤ rshiftQ sig shift + 1 ∧
      (rshiftRound sig shift rc sign = rshiftQ sig shift ∨
        rshiftRound sig shift rc sign = rshiftQ sig shift + 1) := by
  unfold rshiftRound
  have hne : ¬ (shift = 0) := by omega
  rw [ite_eq_right hne]
  by_cases hi : rshiftInc sig shift rc sign = true
  · rw [ite_eq_left hi]
    omega
  · rw [ite_eq_right hi]
    omega

theorem rshiftRound_rc3 (sig shift sign : Nat) (hsh : 0 < shift) :
    rshiftRound sig shift 3 sign = rshiftQ sig shift := by
  have hne : ¬ (shift = 0) := by omega
  have hn0 : ¬ (3 = 0) := by decide
  have hn1 : ¬ (3 = 1) := by decide
  have hn2 : ¬ (3 = 2) := by decide
  have hinc : rshiftInc sig shift 3 sign = false := by
    unfold rshiftInc
    rw [ite_eq_right hne, ite_eq_right hn0, ite_eq_right hn1, ite_eq_right hn2]
  have hnot : ¬ (rshiftInc sig shift 3 sign = true) := by
    rw [hinc]; decide
  unfold rshiftRound
  rw [ite_eq_right hne, ite_eq_right hnot]

theorem rshiftRound_rc0_ties_even (sig shift sign : Nat) (hsh : 0 < shift) :
    (rshiftRem sig shift = 2 ^ (shift - 1) →
      rshiftRound sig shift 0 sign = rshiftQ sig shift + rshiftQ sig shift % 2) ∧
    (rshiftRem sig shift < 2 ^ (shift - 1) →
      rshiftRound sig shift 0 sign = rshiftQ sig shift) ∧
    (rshiftRem sig shift > 2 ^ (shift - 1) →
      rshiftRound sig shift 0 sign = rshiftQ sig shift + 1) := by
  have hne : ¬ (shift = 0) := by omega
  constructor
  · intro heq
    unfold rshiftRound
    rw [ite_eq_right hne]
    by_cases hq : rshiftQ sig shift % 2 = 1
    · have hc : rshiftRem sig shift > 2 ^ (shift - 1) ∨
          (rshiftRem sig shift = 2 ^ (shift - 1) ∧ rshiftQ sig shift % 2 = 1) :=
        Or.inr ⟨heq, hq⟩
      have hinc : rshiftInc sig shift 0 sign = true := by
        unfold rshiftInc
        rw [ite_eq_right hne]
        rw [ite_eq_left rfl]
        rw [ite_eq_left hc]
      rw [ite_eq_left hinc]
      omega
    · have hc : ¬ (rshiftRem sig shift > 2 ^ (shift - 1) ∨
          (rshiftRem sig shift = 2 ^ (shift - 1) ∧ rshiftQ sig shift % 2 = 1)) := by
        omega
      have hinc : rshiftInc sig shift 0 sign = false := by
        unfold rshiftInc
        rw [ite_eq_right hne]
        rw [ite_eq_left rfl]
        rw [ite_eq_right hc]
      have hnot : ¬ (rshiftInc sig shift 0 sign = true) := by
        rw [hinc]; decide
      rw [ite_eq_right hnot]
      omega
  constructor
  · intro hlt
    have hc : ¬ (rshiftRem sig shift > 2 ^ (shift - 1) ∨
        (rshiftRem sig shift = 2 ^ (shift - 1) ∧ rshiftQ sig shift % 2 = 1)) := by
      omega
    have hinc : rshiftInc sig shift 0 sign = false := by
      unfold rshiftInc
      rw [ite_eq_right hne]
      rw [ite_eq_left rfl]
      rw [ite_eq_right hc]
    have hnot : ¬ (rshiftInc sig shift 0 sign = true) := by
      rw [hinc]; decide
    unfold rshiftRound
    rw [ite_eq_right hne, ite_eq_right hnot]
  · intro hgt
    have hc : rshiftRem sig shift > 2 ^ (shift - 1) ∨
        (rshiftRem sig shift = 2 ^ (shift - 1) ∧ rshiftQ sig shift % 2 = 1) :=
      Or.inl hgt
    have hinc : rshiftInc sig shift 0 sign = true := by
      unfold rshiftInc
      rw [ite_eq_right hne]
      rw [ite_eq_left rfl]
      rw [ite_eq_left hc]
    unfold rshiftRound
    rw [ite_eq_right hne, ite_eq_left hinc]

-- ===== x86half.x: fpclass_one =====
def fpclassOne (h imm : Nat) : Bool :=
  let b := h % 65536
  let s := b / 32768
  let e := (b / 1024) % 32
  let f := b % 1024
  let isNan := (e == 31) && (f != 0)
  let isSnan := isNan && (f / 512 == 0)
  let isQnan := isNan && (f / 512 != 0)
  let isZero := (e == 0) && (f == 0)
  let isInf := (e == 31) && (f == 0)
  let isDenorm := (e == 0) && (f != 0)
  let isFinite := (!isNan) && (!isInf)
  let isNegFinite := isFinite && (s == 1)
  (hasBit imm 0 && isQnan) ||
  (hasBit imm 1 && isZero && (s == 0)) ||
  (hasBit imm 2 && isZero && (s == 1)) ||
  (hasBit imm 3 && isInf && (s == 0)) ||
  (hasBit imm 4 && isInf && (s == 1)) ||
  (hasBit imm 5 && isDenorm) ||
  (hasBit imm 6 && isNegFinite) ||
  (hasBit imm 7 && isSnan)

theorem fpclassOne_imm0 (h : Nat) : fpclassOne h 0 = false := by
  unfold fpclassOne hasBit bitAt
  simp

theorem fpclassOne_upper_bits_ignored (h imm k : Nat) :
    fpclassOne h (imm + 256 * k) = fpclassOne h imm := by
  have hbit : ∀ j, j < 8 → hasBit (imm + 256 * k) j = hasBit imm j := by
    intro j hj
    unfold hasBit bitAt
    have hpow : (2 : Nat) ^ 8 = 256 := by decide
    have hjle : j ≤ 8 := by omega
    have hsplit : (2 : Nat) ^ 8 = 2 ^ j * 2 ^ (8 - j) := by
      rw [← Nat.pow_add]
      congr 1
      omega
    have hmul : 256 * k = 2 ^ j * (2 ^ (8 - j) * k) := by
      rw [← hpow, hsplit, Nat.mul_assoc]
    have hdiv : (imm + 256 * k) / 2 ^ j = imm / 2 ^ j + (2 ^ (8 - j) * k) := by
      rw [hmul, Nat.add_mul_div_left imm _ (Nat.two_pow_pos j)]
    rw [hdiv]
    have heven : (2 ^ (8 - j) * k) % 2 = 0 := by
      have hpos : 1 ≤ 8 - j := by omega
      obtain ⟨m, hm⟩ : ∃ m, 8 - j = m + 1 := ⟨8 - j - 1, by omega⟩
      have hfact : 2 ^ (m + 1) * k = 2 * (2 ^ m * k) := by
        rw [Nat.pow_succ, Nat.mul_comm (2 ^ m) 2, Nat.mul_assoc]
      rw [hm, hfact]
      exact Nat.mul_mod_right 2 (2 ^ m * k)
    rw [Nat.add_mod, heven, Nat.add_zero]
    have hmm : imm / 2 ^ j % 2 % 2 = imm / 2 ^ j % 2 := Nat.mod_mod _ 2
    rw [hmm]
  unfold fpclassOne
  have h0 := hbit 0 (by decide)
  have h1 := hbit 1 (by decide)
  have h2 := hbit 2 (by decide)
  have h3 := hbit 3 (by decide)
  have h4 := hbit 4 (by decide)
  have h5 := hbit 5 (by decide)
  have h6 := hbit 6 (by decide)
  have h7 := hbit 7 (by decide)
  rw [h0, h1, h2, h3, h4, h5, h6, h7]

theorem fpclassOne_zero_iff (imm : Nat) :
    fpclassOne 0 imm = true ↔ hasBit imm 1 = true := by
  unfold fpclassOne
  simp [hasBit, bitAt]

theorem fpclassOne_examples :
    fpclassOne 0x7E00 1 = true ∧ fpclassOne 0x7D00 1 = false ∧
      fpclassOne 0x7E00 128 = false ∧ fpclassOne 0x7D00 128 = true ∧
      fpclassOne 0 2 = true ∧ fpclassOne 0 4 = false ∧
      fpclassOne 32768 4 = true ∧ fpclassOne 32768 2 = false ∧
      fpclassOne 0x7C00 8 = true ∧ fpclassOne 0xFC00 16 = true ∧
      fpclassOne 0x3C00 64 = false ∧ fpclassOne 0xBC00 64 = true ∧
      fpclassOne 0x0001 32 = true ∧ fpclassOne 0x3C00 32 = false := by
  decide

-- ===== x86half.x: word64_u16 =====
def word64U16 (l0 l1 l2 l3 : Nat) : Nat :=
  l0 % 65536 + (l1 % 65536) * 65536 +
    (l2 % 65536) * 2 ^ 32 + (l3 % 65536) * 2 ^ 48

theorem word64U16_lt (l0 l1 l2 l3 : Nat) : word64U16 l0 l1 l2 l3 < 2 ^ 64 := by
  unfold word64U16
  have h0 := Nat.mod_lt l0 (by decide : 0 < 65536)
  have h1 := Nat.mod_lt l1 (by decide : 0 < 65536)
  have h2 := Nat.mod_lt l2 (by decide : 0 < 65536)
  have h3 := Nat.mod_lt l3 (by decide : 0 < 65536)
  have h32 : (2 : Nat) ^ 32 = 4294967296 := by decide
  have h48 : (2 : Nat) ^ 48 = 281474976710656 := by decide
  have h64 : (2 : Nat) ^ 64 = 18446744073709551616 := by decide
  omega

theorem word64U16_lanes (l0 l1 l2 l3 : Nat) :
    word64U16 l0 l1 l2 l3 % 65536 = l0 % 65536 ∧
    (word64U16 l0 l1 l2 l3 / 65536) % 65536 = l1 % 65536 ∧
    (word64U16 l0 l1 l2 l3 / 2 ^ 32) % 65536 = l2 % 65536 ∧
    (word64U16 l0 l1 l2 l3 / 2 ^ 48) % 65536 = l3 % 65536 := by
  have h0 := Nat.mod_lt l0 (by decide : 0 < 65536)
  have h1 := Nat.mod_lt l1 (by decide : 0 < 65536)
  have h2 := Nat.mod_lt l2 (by decide : 0 < 65536)
  have h3 := Nat.mod_lt l3 (by decide : 0 < 65536)
  have h32 : (2 : Nat) ^ 32 = 4294967296 := by decide
  have h48 : (2 : Nat) ^ 48 = 281474976710656 := by decide
  constructor
  · have hR : word64U16 l0 l1 l2 l3 =
        l0 % 65536 + ((l1 % 65536) + (l2 % 65536) * 65536 +
          (l3 % 65536) * 4294967296) * 65536 := by
      unfold word64U16
      rw [h32, h48]
      omega
    rw [hR, Nat.add_mul_mod_self_right, Nat.mod_mod]
  constructor
  · have hR : word64U16 l0 l1 l2 l3 =
        l0 % 65536 + ((l1 % 65536) + (l2 % 65536) * 65536 +
          (l3 % 65536) * 4294967296) * 65536 := by
      unfold word64U16
      rw [h32, h48]
      omega
    rw [hR, Nat.add_mul_div_right _ _ (by decide : 0 < 65536)]
    have hdiv0 : l0 % 65536 / 65536 = 0 := Nat.div_eq_of_lt h0
    rw [hdiv0, Nat.zero_add]
    have hX : l1 % 65536 + l2 % 65536 * 65536 + l3 % 65536 * 4294967296 =
        l1 % 65536 + (l2 % 65536 + l3 % 65536 * 65536) * 65536 := by omega
    rw [hX, Nat.add_mul_mod_self_right, Nat.mod_mod]
  constructor
  · have hR : word64U16 l0 l1 l2 l3 =
        (l0 % 65536 + (l1 % 65536) * 65536) +
          ((l2 % 65536) + (l3 % 65536) * 65536) * 4294967296 := by
      unfold word64U16
      rw [h32, h48]
      omega
    have hlow : l0 % 65536 + (l1 % 65536) * 65536 < 4294967296 := by omega
    rw [hR, h32, Nat.add_mul_div_right _ _ (by decide : 0 < 4294967296)]
    have hdiv0 : (l0 % 65536 + (l1 % 65536) * 65536) / 4294967296 = 0 :=
      Nat.div_eq_of_lt hlow
    rw [hdiv0, Nat.zero_add]
    rw [Nat.add_mul_mod_self_right, Nat.mod_mod]
  · have hR : word64U16 l0 l1 l2 l3 =
        (l0 % 65536 + (l1 % 65536) * 65536 +
          (l2 % 65536) * 4294967296) + (l3 % 65536) * 2 ^ 48 := by
      unfold word64U16
      rw [h32]
    have hlow : l0 % 65536 + (l1 % 65536) * 65536 +
        (l2 % 65536) * 4294967296 < 2 ^ 48 := by
      rw [h48]
      omega
    rw [hR, Nat.add_mul_div_right _ _ (Nat.two_pow_pos 48)]
    have hdiv0 : (l0 % 65536 + (l1 % 65536) * 65536 +
        (l2 % 65536) * 4294967296) / 2 ^ 48 = 0 := Nat.div_eq_of_lt hlow
    rw [hdiv0, Nat.zero_add, Nat.mod_mod]

-- ===== x86half.x: bit64 =====
def bit64 (lo hi : Nat) (pos : Int) : Nat :=
  if pos < 0 ∨ pos ≥ 64 then 0
  else if pos < 32 then (uxW lo 32 / 2 ^ pos.toNat) % 2
  else (uxW hi 32 / 2 ^ (pos - 32).toNat) % 2

theorem bit64_lt2 (lo hi : Nat) (pos : Int) : bit64 lo hi pos < 2 := by
  unfold bit64
  by_cases h : pos < 0 ∨ pos ≥ 64
  · rw [ite_eq_left h]; decide
  · rw [ite_eq_right h]
    by_cases h32 : pos < 32
    · rw [ite_eq_left h32]
      exact Nat.mod_lt _ (by decide : 0 < 2)
    · rw [ite_eq_right h32]
      exact Nat.mod_lt _ (by decide : 0 < 2)

theorem bit64_spec (lo hi : Nat) (pos : Int) :
    (pos < 0 → bit64 lo hi pos = 0) ∧
    (64 ≤ pos → bit64 lo hi pos = 0) ∧
    (0 ≤ pos → pos < 32 →
      bit64 lo hi pos = (uxW lo 32 / 2 ^ pos.toNat) % 2) ∧
    (32 ≤ pos → pos < 64 →
      bit64 lo hi pos = (uxW hi 32 / 2 ^ (pos - 32).toNat) % 2) := by
  unfold bit64
  constructor
  · intro h
    have hc : pos < 0 ∨ pos ≥ 64 := Or.inl h
    rw [ite_eq_left hc]
  constructor
  · intro h
    have hc : pos < 0 ∨ pos ≥ 64 := Or.inr h
    rw [ite_eq_left hc]
  constructor
  · intro h0 h32
    have hc : ¬ (pos < 0 ∨ pos ≥ 64) := by omega
    rw [ite_eq_right hc]
    rw [ite_eq_left h32]
  · intro h32 h64
    have hc : ¬ (pos < 0 ∨ pos ≥ 64) := by omega
    have hn32 : ¬ (pos < 32) := by omega
    rw [ite_eq_right hc, ite_eq_right hn32]

-- ===== x86half.x: str_n / str_width =====
def strN (imm : Nat) : Nat := if imm % 2 = 1 then 8 else 16
def strWidth (imm : Nat) : Nat := if imm % 2 = 0 then 8 else 16

theorem strN_width_laws (imm : Nat) :
    (imm % 2 = 1 → strN imm = 8) ∧
    (imm % 2 = 0 → strN imm = 16) ∧
    (imm % 2 = 0 → strWidth imm = 8) ∧
    (imm % 2 = 1 → strWidth imm = 16) ∧
    strN imm + strWidth imm = 24 := by
  unfold strN strWidth
  by_cases h : imm % 2 = 1
  · have h0 : ¬ (imm % 2 = 0) := by omega
    rw [ite_eq_left h, ite_eq_right h0]
    simp [h]
  · have h0 : imm % 2 = 0 := by
      have := Nat.mod_lt imm (by decide : 0 < 2)
      omega
    rw [ite_eq_right h, ite_eq_left h0]
    simp [h0]

-- ===== x86half.x: parity8 =====
def popAux (x : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => x % 2 + popAux (x / 2) n

def parity8 (x : Nat) : Nat := popAux (uxW x 8) 8 % 2

theorem parity8_laws (x k : Nat) :
    parity8 x < 2 ∧
    parity8 (x + 256 * k) = parity8 x ∧
    parity8 0 = 0 ∧ parity8 1 = 1 ∧ parity8 3 = 0 ∧
    parity8 7 = 1 ∧ parity8 255 = 0 := by
  have hlt : parity8 x < 2 := Nat.mod_lt _ (by decide : 0 < 2)
  have hmod : parity8 (x + 256 * k) = parity8 x := by
    unfold parity8 uxW
    have hpow : (2 : Nat) ^ 8 = 256 := by decide
    rw [hpow]
    rw [Nat.mul_comm 256 k, Nat.add_mul_mod_self_right]
  refine ⟨hlt, hmod, ?_, ?_, ?_, ?_, ?_⟩ <;> decide

-- ===== x86half.x: hsplat =====
def hsplat (bits n : Nat) : List Nat := List.replicate n (uxW bits 16)

theorem hsplat_laws (bits n x : Nat) :
    (hsplat bits n).length = n ∧
    (x ∈ hsplat bits n → x = uxW bits 16) ∧
    (x ∈ hsplat bits n → x < 2 ^ 16) := by
  unfold hsplat
  refine ⟨List.length_replicate, ?_, ?_⟩
  · intro hx
    exact List.eq_of_mem_replicate hx
  · intro hx
    rw [List.eq_of_mem_replicate hx]
    exact Nat.mod_lt _ (Nat.two_pow_pos 16)

-- ===== x86half.x: absdiff_i =====
def absdiffI (a b : Nat) : Nat := if a ≥ b then a - b else b - a

theorem absdiffI_laws (a b : Nat) :
    absdiffI a b = absdiffI b a ∧
    (absdiffI a b = 0 ↔ a = b) ∧
    absdiffI a a = 0 ∧
    absdiffI a b ≤ Nat.max a b := by
  unfold absdiffI
  constructor
  · by_cases h : a ≥ b
    · by_cases h2 : b ≥ a
      · rw [ite_eq_left h, ite_eq_left h2]; omega
      · rw [ite_eq_left h, ite_eq_right h2]
    · by_cases h2 : b ≥ a
      · rw [ite_eq_right h, ite_eq_left h2]
      · rw [ite_eq_right h, ite_eq_right h2]; omega
  constructor
  · by_cases h : a ≥ b
    · rw [ite_eq_left h]
      constructor
      · intro h0; omega
      · intro he; subst he; omega
    · rw [ite_eq_right h]
      constructor
      · intro h0; omega
      · intro he; subst he; omega
  constructor
  · have h : a ≥ a := by omega
    rw [ite_eq_left h]; omega
  · by_cases h : a ≥ b
    · rw [ite_eq_left h]
      exact Nat.le_trans (Nat.sub_le a b) (Nat.le_max_left a b)
    · rw [ite_eq_right h]
      exact Nat.le_trans (Nat.sub_le b a) (Nat.le_max_right a b)

-- ===== x86half.x: AMX tile byte/word accessors =====
def listI (v : List Nat) (i : Nat) (fb : Nat) : Nat :=
  match v[i]? with
  | some x => x
  | none => fb

def tileByte (t : List Nat) (row col : Nat) : Nat :=
  if row < 16 ∧ col < 64 then listI t (row * 64 + col) 0 % 256 else 0

def tileU16 (t : List Nat) (row col : Nat) : Nat :=
  tileByte t row col + tileByte t row (col + 1) * 256

def tileU32 (t : List Nat) (row col : Nat) : Nat :=
  (tileByte t row col + tileByte t row (col + 1) * 256 +
    tileByte t row (col + 2) * 65536 +
    tileByte t row (col + 3) * 16777216) % 4294967296

theorem tileByte_laws (t : List Nat) (row col : Nat) :
    tileByte t row col < 256 ∧
    ((row < 16 ∧ col < 64) → tileByte t row col = listI t (row * 64 + col) 0 % 256) ∧
    ((row < 16 ∧ col < 64) → ∀ (hidx : row * 64 + col < t.length),
      tileByte t row col = t[row * 64 + col] % 256) ∧
    ((row < 16 ∧ col < 64) → t.length ≤ row * 64 + col →
      tileByte t row col = 0) ∧
    (¬ (row < 16 ∧ col < 64) → tileByte t row col = 0) := by
  unfold tileByte
  by_cases h : row < 16 ∧ col < 64
  · rw [ite_eq_left h]
    refine ⟨?_, ?_, ?_, ?_, ?_⟩
    · exact Nat.mod_lt _ (by decide : 0 < 256)
    · intro _; rfl
    · intro _ hidx
      have hget : t[row * 64 + col]? = some t[row * 64 + col] :=
        List.getElem?_eq_getElem hidx
      have hlist : listI t (row * 64 + col) 0 = t[row * 64 + col] := by
        unfold listI
        rw [hget]
      rw [hlist]
    · intro _ hlen
      have hnone : t[row * 64 + col]? = none := List.getElem?_eq_none hlen
      have hlist : listI t (row * 64 + col) 0 = 0 := by
        unfold listI
        rw [hnone]
      rw [hlist, Nat.zero_mod]
    · intro hh; exact absurd h hh
  · rw [ite_eq_right h]
    refine ⟨?_, ?_, ?_, ?_, ?_⟩
    · decide
    · intro hh; exact absurd hh h
    · intro hh; exact absurd hh h
    · intro hh; exact absurd hh h
    · intro _; rfl

theorem tileU16_U32_laws (t : List Nat) (row col : Nat) :
    tileU16 t row col < 65536 ∧
    tileU16 t row col % 256 = tileByte t row col ∧
    tileU16 t row col / 256 = tileByte t row (col + 1) ∧
    tileU32 t row col < 2 ^ 32 ∧
    tileU32 t row col % 256 = tileByte t row col ∧
    (tileU32 t row col / 256) % 256 = tileByte t row (col + 1) ∧
    (tileU32 t row col / 65536) % 256 = tileByte t row (col + 2) ∧
    (tileU32 t row col / 16777216) % 256 = tileByte t row (col + 3) := by
  have hb0 : tileByte t row col < 256 := (tileByte_laws t row col).1
  have hb1 : tileByte t row (col + 1) < 256 := (tileByte_laws t row (col + 1)).1
  have hb2 : tileByte t row (col + 2) < 256 := (tileByte_laws t row (col + 2)).1
  have hb3 : tileByte t row (col + 3) < 256 := (tileByte_laws t row (col + 3)).1
  have hU16lt : tileU16 t row col < 65536 := by
    unfold tileU16; omega
  have hSlt : tileByte t row col + tileByte t row (col + 1) * 256 +
      tileByte t row (col + 2) * 65536 +
      tileByte t row (col + 3) * 16777216 < 2 ^ 32 := by
    have h32 : (2 : Nat) ^ 32 = 4294967296 := by decide
    rw [h32]; omega
  have hU32eq : tileU32 t row col =
      tileByte t row col + tileByte t row (col + 1) * 256 +
        tileByte t row (col + 2) * 65536 +
        tileByte t row (col + 3) * 16777216 := by
    unfold tileU32
    exact Nat.mod_eq_of_lt hSlt
  have hU32lt : tileU32 t row col < 2 ^ 32 := by
    rw [hU32eq]; exact hSlt
  constructor
  · exact hU16lt
  constructor
  · unfold tileU16
    rw [Nat.add_mul_mod_self_right]; exact Nat.mod_eq_of_lt hb0
  constructor
  · unfold tileU16
    rw [Nat.add_mul_div_right _ _ (by decide : 0 < 256)]
    have hdiv0 : tileByte t row col / 256 = 0 := Nat.div_eq_of_lt hb0
    rw [hdiv0, Nat.zero_add]
  constructor
  · exact hU32lt
  constructor
  · rw [hU32eq]
    have hX : tileByte t row col + tileByte t row (col + 1) * 256 +
        tileByte t row (col + 2) * 65536 + tileByte t row (col + 3) * 16777216 =
        tileByte t row col + (tileByte t row (col + 1) +
          tileByte t row (col + 2) * 256 +
          tileByte t row (col + 3) * 65536) * 256 := by omega
    rw [hX, Nat.add_mul_mod_self_right]; exact Nat.mod_eq_of_lt hb0
  constructor
  · rw [hU32eq]
    have hX : tileByte t row col + tileByte t row (col + 1) * 256 +
        tileByte t row (col + 2) * 65536 + tileByte t row (col + 3) * 16777216 =
        tileByte t row col + (tileByte t row (col + 1) +
          tileByte t row (col + 2) * 256 +
          tileByte t row (col + 3) * 65536) * 256 := by omega
    rw [hX, Nat.add_mul_div_right _ _ (by decide : 0 < 256)]
    have hdiv0 : tileByte t row col / 256 = 0 := Nat.div_eq_of_lt hb0
    rw [hdiv0, Nat.zero_add]
    have hY : tileByte t row (col + 1) + tileByte t row (col + 2) * 256 +
        tileByte t row (col + 3) * 65536 =
        tileByte t row (col + 1) +
          (tileByte t row (col + 2) + tileByte t row (col + 3) * 256) * 256 := by omega
    rw [hY, Nat.add_mul_mod_self_right]; exact Nat.mod_eq_of_lt hb1
  constructor
  · rw [hU32eq]
    have hX : tileByte t row col + tileByte t row (col + 1) * 256 +
        tileByte t row (col + 2) * 65536 + tileByte t row (col + 3) * 16777216 =
        (tileByte t row col + tileByte t row (col + 1) * 256) +
          (tileByte t row (col + 2) +
            tileByte t row (col + 3) * 256) * 65536 := by omega
    have hlow : tileByte t row col + tileByte t row (col + 1) * 256 < 65536 := by omega
    rw [hX, Nat.add_mul_div_right _ _ (by decide : 0 < 65536)]
    have hdiv0 : (tileByte t row col + tileByte t row (col + 1) * 256) / 65536 = 0 :=
      Nat.div_eq_of_lt hlow
    rw [hdiv0, Nat.zero_add, Nat.add_mul_mod_self_right]; exact Nat.mod_eq_of_lt hb2
  · rw [hU32eq]
    have hX : tileByte t row col + tileByte t row (col + 1) * 256 +
        tileByte t row (col + 2) * 65536 + tileByte t row (col + 3) * 16777216 =
        (tileByte t row col + tileByte t row (col + 1) * 256 +
          tileByte t row (col + 2) * 65536) +
          tileByte t row (col + 3) * 16777216 := by omega
    have hlow : tileByte t row col + tileByte t row (col + 1) * 256 +
        tileByte t row (col + 2) * 65536 < 16777216 := by omega
    rw [hX, Nat.add_mul_div_right _ _ (by decide : 0 < 16777216)]
    have hdiv0 : (tileByte t row col + tileByte t row (col + 1) * 256 +
        tileByte t row (col + 2) * 65536) / 16777216 = 0 := Nat.div_eq_of_lt hlow
    rw [hdiv0, Nat.zero_add]; exact Nat.mod_eq_of_lt hb3

def wOf (is64 : Bool) : Nat := if is64 then 64 else 32
def hxBitMod (a bit : Nat) (is64 : Bool) (kind : Nat) : Nat :=
  let w := wOf is64
  let idx := bit % w
  let x := uxW a w
  let m := 2 ^ idx
  let r := match kind with
    | 0 => x ||| m
    | 1 => x &&& (maskW w ^^^ m)
    | _ => x ^^^ m
  r % 2 ^ 32

theorem hxBitMod_lt32 (a bit : Nat) (is64 : Bool) (kind : Nat) :
    hxBitMod a bit is64 kind < 2 ^ 32 := by
  unfold hxBitMod
  exact Nat.mod_lt _ (Nat.two_pow_pos 32)

theorem hxBitMod_spec (a bit : Nat) (is64 : Bool) :
    (hxBitMod a bit is64 0 =
      uxW (uxW a (if is64 then 64 else 32) ||| 2 ^ (bit % (if is64 then 64 else 32))) 32) ∧
    (hxBitMod a bit is64 1 =
      uxW (uxW a (if is64 then 64 else 32) &&&
        (maskW (if is64 then 64 else 32) ^^^
          2 ^ (bit % (if is64 then 64 else 32)))) 32) ∧
    (hxBitMod a bit is64 2 =
      uxW (uxW a (if is64 then 64 else 32) ^^^
        2 ^ (bit % (if is64 then 64 else 32))) 32) := by
  cases is64 <;> simp only [Bool.false_eq_true, ite_false, ite_true]
  · unfold hxBitMod uxW wOf
    simp
  · unfold hxBitMod uxW wOf
    simp

theorem hxBitMod_toggle_twice (a bit : Nat) :
    hxBitMod (hxBitMod a bit false 2) bit false 2 = uxW a 32 := by
  have hidxlt : bit % 32 < 32 := Nat.mod_lt bit (by decide : 0 < 32)
  have hmlt : 2 ^ (bit % 32) < 2 ^ 32 :=
    Nat.pow_lt_pow_right (by decide : 1 < 2) hidxlt
  have hxlt : uxW a 32 < 2 ^ 32 := Nat.mod_lt _ (Nat.two_pow_pos 32)
  have hxor : uxW a 32 ^^^ 2 ^ (bit % 32) < 2 ^ 32 := Nat.xor_lt_two_pow hxlt hmlt
  have houter : ∀ x : Nat, hxBitMod x bit false 2 =
      (uxW x 32 ^^^ 2 ^ (bit % 32)) % 2 ^ 32 := by
    intro x
    unfold hxBitMod
    simp only [wOf, Bool.false_eq_true, ite_false]
  have hred : hxBitMod a bit false 2 = uxW a 32 ^^^ 2 ^ (bit % 32) := by
    rw [houter a]
    exact Nat.mod_eq_of_lt hxor
  have hux : uxW (hxBitMod a bit false 2) 32 = uxW a 32 ^^^ 2 ^ (bit % 32) := by
    unfold uxW
    rw [hred]
    exact Nat.mod_eq_of_lt hxor
  rw [houter (hxBitMod a bit false 2), hux, Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]
  exact Nat.mod_mod a (2 ^ 32)

theorem hxBitMod_idempotent (a bit : Nat) :
    hxBitMod (hxBitMod a bit false 0) bit false 0 = hxBitMod a bit false 0 ∧
    hxBitMod (hxBitMod a bit false 1) bit false 1 = hxBitMod a bit false 1 := by
  have hidxlt : bit % 32 < 32 := Nat.mod_lt bit (by decide : 0 < 32)
  have hmlt : 2 ^ (bit % 32) < 2 ^ 32 :=
    Nat.pow_lt_pow_right (by decide : 1 < 2) hidxlt
  have hxlt : uxW a 32 < 2 ^ 32 := Nat.mod_lt _ (Nat.two_pow_pos 32)
  constructor
  · have hor : uxW a 32 ||| 2 ^ (bit % 32) < 2 ^ 32 := Nat.or_lt_two_pow hxlt hmlt
    have houter : ∀ x : Nat, hxBitMod x bit false 0 =
        (uxW x 32 ||| 2 ^ (bit % 32)) % 2 ^ 32 := by
      intro x
      unfold hxBitMod
      simp only [wOf, Bool.false_eq_true, ite_false]
    have hred : hxBitMod a bit false 0 = uxW a 32 ||| 2 ^ (bit % 32) := by
      rw [houter a]; exact Nat.mod_eq_of_lt hor
    rw [hred]
    rw [houter (uxW a 32 ||| 2 ^ (bit % 32))]
    have huxm : uxW (uxW a 32 ||| 2 ^ (bit % 32)) 32 = uxW a 32 ||| 2 ^ (bit % 32) := by
      unfold uxW; exact Nat.mod_eq_of_lt hor
    rw [huxm, Nat.or_assoc, Nat.or_self]
    exact Nat.mod_eq_of_lt hor
  · have hm : (maskW 32 ^^^ 2 ^ (bit % 32)) < 2 ^ 32 := by
      apply Nat.xor_lt_two_pow
      · unfold maskW; decide
      · exact Nat.pow_lt_pow_right (by decide : 1 < 2) hidxlt
    have hand : uxW a 32 &&& (maskW 32 ^^^ 2 ^ (bit % 32)) < 2 ^ 32 := by
      apply Nat.and_lt_two_pow; exact hm
    have houter : ∀ x : Nat, hxBitMod x bit false 1 =
        (uxW x 32 &&& (maskW 32 ^^^ 2 ^ (bit % 32))) % 2 ^ 32 := by
      intro x
      unfold hxBitMod
      simp only [wOf, Bool.false_eq_true, ite_false]
    have hred : hxBitMod a bit false 1 =
        uxW a 32 &&& (maskW 32 ^^^ 2 ^ (bit % 32)) := by
      rw [houter a]; exact Nat.mod_eq_of_lt hand
    rw [hred]
    rw [houter (uxW a 32 &&& (maskW 32 ^^^ 2 ^ (bit % 32)))]
    have huxm : uxW (uxW a 32 &&& (maskW 32 ^^^ 2 ^ (bit % 32))) 32 =
        uxW a 32 &&& (maskW 32 ^^^ 2 ^ (bit % 32)) := by
      unfold uxW; exact Nat.mod_eq_of_lt hand
    rw [huxm, Nat.and_assoc, Nat.and_self]
    exact Nat.mod_eq_of_lt hand

-- compare / immediate helpers
def sx32 (v : Nat) : Int :=
  let u : Nat := v % 2 ^ 32
  if u / 2 ^ 31 = 1 then (u : Int) - 4294967296 else (u : Int)

def hxCmpCond (a b imm : Nat) (isImm : Bool) (kind : Nat) : Bool :=
  let y := if isImm then imm else b
  match kind with
  | 0 => decide (a = y)
  | _ => decide (sx32 a > sx32 y)

def hxCmpR (a b imm : Nat) (isImm : Bool) (kind : Nat) (notFlag : Bool) : Nat :=
  let cond := hxCmpCond a b imm isImm kind
  let c := if notFlag then !cond else cond
  if c then 1 else 0

theorem hxCmpR_laws (a b imm : Nat) (isImm : Bool) (kind : Nat) (notFlag : Bool) :
    hxCmpR a b imm isImm kind notFlag ≤ 1 ∧
    hxCmpR a b imm isImm kind true = 1 - hxCmpR a b imm isImm kind false ∧
    (hxCmpR a imm imm true 0 false = 1 ↔ a = imm) ∧
    hxCmpR a b imm true kind notFlag = hxCmpR a 0 imm true kind notFlag := by
  have hle : ∀ c : Bool, (if c then (1 : Nat) else 0) ≤ 1 := by
    intro c; cases c <;> simp
  unfold hxCmpR
  refine ⟨?_, ?_, ?_, ?_⟩
  · apply hle
  · have hcond : ∀ (c : Bool) (nf : Bool),
        (if (if nf then !c else c) then (1 : Nat) else 0) =
          (if nf then (if !c then 1 else 0) else (if c then 1 else 0)) := by
      intro c nf
      cases nf with
      | false => rfl
      | true => rfl
    rw [hcond (hxCmpCond a b imm isImm kind) true, hcond (hxCmpCond a b imm isImm kind) false]
    cases hxCmpCond a b imm isImm kind <;> decide
  · simp only [Bool.false_eq_true, ite_false]
    -- reduce hxCmpCond for kind 0, isImm true
    have hcond0 : hxCmpCond a imm imm true 0 = decide (a = imm) := by
      unfold hxCmpCond; simp
    rw [hcond0]
    by_cases h : a = imm
    · simp [h]
    · simp [h]
  · have hcond : hxCmpCond a b imm true kind = hxCmpCond a 0 imm true kind := by
      unfold hxCmpCond
      cases kind <;> simp
    rw [hcond]

def hxHalfEqualsImm (imm : Nat) (high : Bool) : Nat :=
  if high then uxW ((imm % 65536) * 65536) 32 else imm % 65536

theorem hxHalfEqualsImm_laws (imm : Nat) :
    (hxHalfEqualsImm imm false = imm % 65536 ∧ hxHalfEqualsImm imm false < 65536) ∧
    (hxHalfEqualsImm imm true < 2 ^ 32 ∧
      hxHalfEqualsImm imm true % 65536 = 0 ∧
      hxHalfEqualsImm imm true / 65536 = imm % 65536) := by
  unfold hxHalfEqualsImm
  have hf : (if false = true then uxW ((imm % 65536) * 65536) 32 else imm % 65536) =
      imm % 65536 := by simp
  have ht : (if true = true then uxW ((imm % 65536) * 65536) 32 else imm % 65536) =
      uxW ((imm % 65536) * 65536) 32 := by simp
  rw [hf, ht]
  have hb := Nat.mod_lt imm (by decide : 0 < 65536)
  constructor
  · constructor
    · rfl
    · exact hb
  · have hlt : (imm % 65536) * 65536 < 2 ^ 32 := by
      have h32 : (2 : Nat) ^ 32 = 4294967296 := by decide
      rw [h32]; omega
    have hred : uxW ((imm % 65536) * 65536) 32 = (imm % 65536) * 65536 := by
      unfold uxW; exact Nat.mod_eq_of_lt hlt
    rw [hred]
    constructor
    · exact hlt
    constructor
    · rw [Nat.mul_comm, Nat.mul_mod_right]
    · rw [Nat.mul_comm, Nat.mul_div_right _ (by decide : 0 < 65536)]

def hxPEqualsR (rs : Nat) (_isPair _immMode : Bool) : Nat := rs % 256

theorem hxPEqualsR_laws (rs : Nat) (isPair immMode : Bool) :
    hxPEqualsR rs isPair immMode = rs % 256 ∧
    hxPEqualsR rs isPair immMode < 256 ∧
    hxPEqualsR rs isPair immMode = hxPEqualsR rs false false ∧
    hxPEqualsR rs isPair immMode = hxPEqualsR rs (!isPair) (!immMode) := by
  unfold hxPEqualsR
  refine ⟨rfl, Nat.mod_lt _ (by decide : 0 < 256), rfl, rfl⟩

-- ===== hexagonv.x: q_vsetq =====
def qVsetqLim (rt : Nat) (doubled : Bool) (n : Nat) : Nat :=
  let base := uxW rt 32 % 128
  let cnt := if doubled then base * 2 else base
  Nat.min cnt n

def qVsetqFrom (lim : Nat) : Nat → Nat → List Bool
  | _, 0 => []
  | i, k + 1 => decide (i < lim) :: qVsetqFrom lim (i + 1) k

def qVsetq (rt : Nat) (doubled : Bool) (n : Nat) : List Bool :=
  qVsetqFrom (qVsetqLim rt doubled n) 0 n

theorem qVsetq_laws (rt : Nat) (doubled : Bool) (n : Nat) :
    (qVsetq rt doubled n).length = n ∧
    (∀ i, i < n →
      (qVsetq rt doubled n)[i]? = some (decide (i < qVsetqLim rt doubled n))) ∧
    qVsetq 0 doubled n = List.replicate n false := by
  have hspec : ∀ (lim i k : Nat),
      (qVsetqFrom lim i k).length = k ∧
      (∀ j, j < k → (qVsetqFrom lim i k)[j]? = some (decide (i + j < lim))) := by
    intro lim i k
    induction k generalizing i with
    | zero =>
        constructor
        · rfl
        · intro j hj; omega
    | succ k ih =>
        have hprev := ih (i + 1)
        constructor
        · simp only [qVsetqFrom, List.length_cons]
          rw [hprev.1]
        · intro j hj
          cases j with
          | zero =>
              simp only [qVsetqFrom, List.getElem?_cons_zero]
              have hz : i + 0 = i := by omega
              rw [hz]
          | succ j =>
              simp only [qVsetqFrom, List.getElem?_cons_succ]
              have hlt : j < k := by omega
              have h := hprev.2 j hlt
              rw [h]
              have hadd : i + 1 + j = i + (j + 1) := by omega
              rw [hadd]
  have hmain := hspec (qVsetqLim rt doubled n) 0 n
  constructor
  · exact hmain.1
  constructor
  · intro i hi
    have h := hmain.2 i hi
    have hz : 0 + i = i := by omega
    rw [hz] at h
    exact h
  · have hzero : ∀ (i k : Nat), qVsetqFrom 0 i k = List.replicate k false := by
      intro i k
      induction k generalizing i with
      | zero => rfl
      | succ k ih =>
          simp only [qVsetqFrom, List.replicate_succ]
          have hnot : ¬ (i < 0) := by omega
          have hdec : decide (i < 0) = false := by simp
          rw [hdec]
          congr 1
          exact ih (i + 1)
    have hlim0 : qVsetqLim 0 doubled n = 0 := by
      unfold qVsetqLim uxW
      have h0 : (0 : Nat) % 2 ^ 32 = 0 := Nat.zero_mod _
      rw [h0]
      simp
    unfold qVsetq
    rw [hlim0]
    exact hzero 0 n

-- ===== hexagonv.x: q_vand =====
def qVandGo (rv laneW : Nat) (useAcc : Bool) : List Nat → List Bool → List Bool
  | [], _ => []
  | x :: xs, accs =>
      let p : Bool := decide ((uxW x laneW &&& rv) ≠ 0)
      let q : Bool := match useAcc, accs with
        | true, a :: _ => p || a
        | _, _ => p
      q :: qVandGo rv laneW useAcc xs (match accs with | [] => [] | _ :: t => t)

def qVand (v : List Nat) (rt laneW : Nat) (acc : List Bool) (useAcc : Bool) : List Bool :=
  qVandGo (uxW rt laneW) laneW useAcc v (if useAcc then acc else [])

theorem qVand_laws (v : List Nat) (rt laneW : Nat) (acc : List Bool) :
    (qVand v rt laneW acc false).length = v.length ∧
    (qVand v rt laneW acc true).length = v.length ∧
    (qVand v rt laneW acc false = qVand v rt laneW [] false) ∧
    (∀ x xs, qVand (x :: xs) rt laneW acc false =
      decide ((uxW x laneW &&& uxW rt laneW) ≠ 0) ::
        qVand xs rt laneW [] false) ∧
    (∀ x xs, qVand (x :: xs) rt laneW acc true =
      (match acc with
        | a :: _ => decide ((uxW x laneW &&& uxW rt laneW) ≠ 0) || a
        | [] => decide ((uxW x laneW &&& uxW rt laneW) ≠ 0)) ::
      qVand xs rt laneW (match acc with | [] => [] | _ :: t => t) true) ∧
    (qVand v 0 laneW acc false = List.replicate v.length false) := by
  have hlen : ∀ (rv : Nat) (useAcc : Bool) (xs : List Nat) (as : List Bool),
      (qVandGo rv laneW useAcc xs as).length = xs.length := by
    intro rv useAcc xs
    induction xs with
    | nil => intro as; rfl
    | cons x xs ih =>
        intro as
        simp only [qVandGo, List.length_cons]
        rw [ih]
  constructor
  · unfold qVand
    exact hlen (uxW rt laneW) false v []
  constructor
  · unfold qVand
    simp only [ite_true]
    exact hlen (uxW rt laneW) true v acc
  constructor
  · unfold qVand
    simp only [Bool.false_eq_true, ite_false]
  constructor
  · intro x xs
    unfold qVand
    simp only [Bool.false_eq_true, ite_false, qVandGo]
  constructor
  · intro x xs
    unfold qVand
    cases acc with
    | nil =>
        simp only [ite_true, qVandGo]
    | cons a as =>
        simp only [ite_true, qVandGo]
  · have hux0 : uxW 0 laneW = 0 := by
      unfold uxW
      exact Nat.zero_mod _
    unfold qVand
    simp only [Bool.false_eq_true, ite_false]
    rw [hux0]
    induction v with
    | nil => rfl
    | cons x xs ih =>
        simp only [qVandGo, List.replicate_succ, List.length_cons]
        have hp : decide ((uxW x laneW &&& 0) ≠ 0) = false := by
          rw [Nat.and_zero]
          decide
        rw [hp, ih]

-- ===== hexagonv.x: v_qmask =====
def vQmask : List Bool → List Nat → Nat → Bool → List Nat → Bool → List Nat
  | _, [], _, _, _, _ => []
  | preds, x :: xs, laneW, inv, accs, useAcc =>
      let p0 : Bool := match preds with | b :: _ => b | [] => false
      let p := if inv then !p0 else p0
      let a : Nat := match accs with | y :: _ => y &&& maskW laneW | [] => 0
      let xv := uxW x laneW
      let r := (if p then xv else 0) ||| (if useAcc then a else 0)
      uxW r laneW :: vQmask (match preds with | [] => [] | _ :: t => t) xs
        laneW inv (match accs with | [] => [] | _ :: t => t) useAcc

theorem vQmask_laws (pred : List Bool) (v : List Nat) (laneW : Nat)
    (inv : Bool) (acc : List Nat) (useAcc : Bool) :
    (vQmask pred v laneW inv acc useAcc).length = v.length ∧
    (∀ x ∈ vQmask pred v laneW inv acc useAcc, x < 2 ^ laneW) ∧
    (vQmask (List.replicate v.length true) v laneW false [] false =
      v.map (fun x => uxW x laneW)) ∧
    (vQmask (List.replicate v.length false) v laneW false [] false =
      List.replicate v.length 0) ∧
    (vQmask (List.replicate v.length false) v laneW true [] false =
      v.map (fun x => uxW x laneW)) := by
  have hlen : ∀ (xs : List Nat) (ps : List Bool) (as : List Nat),
      (vQmask ps xs laneW inv as useAcc).length = xs.length := by
    intro xs
    induction xs with
    | nil => intro ps as; rfl
    | cons x xs ih =>
        intro ps as
        simp only [vQmask, List.length_cons]
        rw [ih]
  have hmem : ∀ (xs : List Nat) (ps : List Bool) (as : List Nat) (x : Nat),
      x ∈ vQmask ps xs laneW inv as useAcc → x < 2 ^ laneW := by
    intro xs
    induction xs with
    | nil => intro ps as x hx; simp [vQmask] at hx
    | cons x0 xs ih =>
        intro ps as x hx
        simp only [vQmask, List.mem_cons] at hx
        rcases hx with rfl | htail
        · exact Nat.mod_lt _ (Nat.two_pow_pos laneW)
        · exact ih _ _ x htail
  have htrue : ∀ (xs : List Nat),
      vQmask (List.replicate xs.length true) xs laneW false [] false =
        xs.map (fun x => uxW x laneW) := by
    intro xs
    induction xs with
    | nil => rfl
    | cons x xs ih =>
        simp only [List.length_cons, List.replicate_succ, vQmask, List.map_cons,
          Bool.false_eq_true, ite_false]
        rw [Nat.or_zero, ite_eq_left (show True from trivial)]
        congr 1
        unfold uxW
        rw [Nat.mod_mod]
  have hfalse : ∀ (xs : List Nat),
      vQmask (List.replicate xs.length false) xs laneW false [] false =
        List.replicate xs.length 0 := by
    intro xs
    induction xs with
    | nil => rfl
    | cons x xs ih =>
        simp only [List.length_cons, List.replicate_succ, vQmask,
          Bool.false_eq_true, ite_false]
        rw [Nat.or_self]
        have hzero : uxW 0 laneW = 0 := by
          unfold uxW
          exact Nat.zero_mod _
        rw [hzero, ih]
  have hinv : ∀ (xs : List Nat),
      vQmask (List.replicate xs.length false) xs laneW true [] false =
        xs.map (fun x => uxW x laneW) := by
    intro xs
    induction xs with
    | nil => rfl
    | cons x xs ih =>
        simp only [List.length_cons, List.replicate_succ, vQmask, List.map_cons,
          Bool.false_eq_true, ite_false, ite_true, Bool.not_false]
        rw [Nat.or_zero]
        congr 1
        unfold uxW
        rw [Nat.mod_mod]
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · exact hlen v pred acc
  · intro x hx
    exact hmem v pred acc x hx
  · exact htrue v
  · exact hfalse v
  · exact hinv v

-- ===== hexagonv.x: vadd_clb =====
def vaddClb : List Nat → List Nat → Nat → List Nat
  | x :: xs, y :: ys, w => uxW (uxW x w + uxW y w) w :: vaddClb xs ys w
  | _, _, _ => []

theorem vaddClb_laws (a b : List Nat) (w : Nat) (hw : 1 ≤ w) :
    (vaddClb a b w).length = Nat.min a.length b.length ∧
    (∀ x ∈ vaddClb a b w, x < 2 ^ w) ∧
    vaddClb a b w = vaddClb b a w ∧
    vaddClb [maskW w] [1] w = [0] ∧
    (∀ x y, vaddClb [x] [y] w = [uxW (uxW x w + uxW y w) w]) := by
  have hlenlt : ∀ (xs ys : List Nat) (ww : Nat),
      (vaddClb xs ys ww).length = Nat.min xs.length ys.length ∧
      (∀ x ∈ vaddClb xs ys ww, x < 2 ^ ww) := by
    intro xs
    induction xs with
    | nil =>
        intro ys ww
        constructor
        · cases ys <;> rfl
        · intro x hx; cases ys <;> simp [vaddClb] at hx
    | cons x xs ih =>
        intro ys ww
        cases ys with
        | nil =>
            constructor
            · rfl
            · intro z hz; simp [vaddClb] at hz
        | cons y ys =>
            have hprev := ih ys ww
            constructor
            · simp only [vaddClb, List.length_cons]
              rw [hprev.1]
              exact (Nat.succ_min_succ (x := xs.length) (y := ys.length)).symm
            · intro z hz
              simp only [vaddClb, List.mem_cons] at hz
              rcases hz with rfl | ht
              · exact Nat.mod_lt _ (Nat.two_pow_pos ww)
              · exact hprev.2 z ht
  have hcomm : ∀ (xs ys : List Nat), vaddClb xs ys w = vaddClb ys xs w := by
    intro xs
    induction xs with
    | nil => intro ys; cases ys <;> rfl
    | cons x xs ih =>
        intro ys
        cases ys with
        | nil => rfl
        | cons y ys =>
            simp only [vaddClb]
            rw [ih ys, Nat.add_comm (uxW x w) (uxW y w)]
  have hmain := hlenlt a b w
  refine ⟨hmain.1, hmain.2, hcomm a b, ?_, ?_⟩
  · have hpow : (2 : Nat) ^ w = maskW w + 1 := by
      unfold maskW
      have := Nat.two_pow_pos w
      omega
    have hmasklt : maskW w < 2 ^ w := by
      unfold maskW
      have := Nat.two_pow_pos w
      omega
    have huxm : uxW (maskW w) w = maskW w := by
      unfold uxW; exact Nat.mod_eq_of_lt hmasklt
    have hux1 : uxW 1 w = 1 := by
      unfold uxW
      have h1 : 1 < 2 ^ w := by
        have := Nat.one_lt_two_pow (by omega : w ≠ 0)
        exact this
      exact Nat.mod_eq_of_lt h1
    simp only [vaddClb, huxm, hux1]
    have hsum : maskW w + 1 = 2 ^ w := by omega
    rw [hsum]
    unfold uxW
    rw [Nat.mod_self]
  · intro x y
    rfl

-- ===== hexagonv.x: vpopcount_v =====
def vPopcount (v : List Nat) (laneW : Nat) : List Nat :=
  v.map (fun x => popAux (uxW x laneW) laneW % 2 ^ laneW)

theorem vPopcount_laws (v : List Nat) (laneW : Nat) :
    (vPopcount v laneW).length = v.length ∧
    (∀ x ∈ vPopcount v laneW, x < 2 ^ laneW) ∧
    (∀ w : Nat, popAux 0 w = 0) ∧
    (∀ k w : Nat, k < w → popAux (2 ^ k) w = 1) ∧
    (∀ n : Nat, vPopcount (List.replicate n 0) laneW =
      List.replicate n 0) ∧
    (∀ k : Nat, k < laneW → vPopcount [2 ^ k] laneW = [1]) := by
  have hpzero : ∀ w : Nat, popAux 0 w = 0 := by
    intro w
    induction w with
    | zero => rfl
    | succ w ih =>
        unfold popAux
        rw [Nat.zero_mod, Nat.zero_div, ih]
  have hppow : ∀ (k w : Nat), k < w → popAux (2 ^ k) w = 1 := by
    intro k w
    induction w generalizing k with
    | zero => intro hk; omega
    | succ w ih =>
        intro hk
        cases k with
        | zero =>
            unfold popAux
            simp only [Nat.pow_zero]
            have h1 : (1 : Nat) / 2 = 0 := by decide
            have h2 : (1 : Nat) % 2 = 1 := by decide
            rw [h2, h1, hpzero]
        | succ k =>
            have hk' : k < w := by omega
            have hpow : (2 : Nat) ^ (k + 1) = 2 ^ k * 2 := by
              rw [Nat.pow_succ, Nat.mul_comm]
            unfold popAux
            rw [hpow]
            have hmod : (2 ^ k * 2) % 2 = 0 := by
              rw [Nat.mul_comm (2 ^ k) 2]
              exact Nat.mul_mod_right 2 (2 ^ k)
            have hdiv : (2 ^ k * 2) / 2 = 2 ^ k :=
              Nat.mul_div_left (2 ^ k) (by decide : 0 < 2)
            rw [hmod, hdiv, ih k hk']
  constructor
  · unfold vPopcount
    exact List.length_map _
  constructor
  · intro x hx
    unfold vPopcount at hx
    rw [List.mem_map] at hx
    obtain ⟨y, _hy, rfl⟩ := hx
    exact Nat.mod_lt _ (Nat.two_pow_pos laneW)
  constructor
  · exact hpzero
  constructor
  · exact hppow
  constructor
  · intro n
    have hmap0 : List.map (fun x => popAux (uxW x laneW) laneW % 2 ^ laneW)
        (List.replicate n 0) = List.replicate n 0 := by
      induction n with
      | zero => rfl
      | succ n ih =>
          simp only [List.replicate_succ, List.map_cons]
          have hux0 : uxW 0 laneW = 0 := by
            unfold uxW; exact Nat.zero_mod _
          have hhead : popAux (uxW 0 laneW) laneW % 2 ^ laneW = 0 := by
            rw [hux0, hpzero]
            exact Nat.zero_mod _
          rw [hhead, ih]
    exact hmap0
  · intro k hk
    unfold vPopcount
    have hpowlt : 2 ^ k < 2 ^ laneW :=
      Nat.pow_lt_pow_right (by decide : 1 < 2) hk
    have hux : uxW (2 ^ k) laneW = 2 ^ k := by
      unfold uxW; exact Nat.mod_eq_of_lt hpowlt
    have h1lt : 1 < 2 ^ laneW := Nat.one_lt_two_pow (by omega)
    have hf : popAux (uxW (2 ^ k) laneW) laneW % 2 ^ laneW = 1 := by
      rw [hux, hppow k laneW hk]
      exact Nat.mod_eq_of_lt h1lt
    simp only [List.map_cons, List.map_nil]
    rw [hf]

-- ===== hexagonv.x: p_lanes / p_pack =====
def pLanesElem (a : Nat) (is64 : Bool) (laneW i : Nat) : Nat :=
  let raw := match laneW with
    | 8 => uxW (a / 2 ^ (8 * i)) 8
    | 16 => uxW (a / 2 ^ (16 * i)) 16
    | _ =>
        if is64 then
          (if i = 0 then uxW a 32 else uxW (a / 2 ^ 32) 32)
        else uxW a 32
  uxW raw laneW

def pLanesFrom (a : Nat) (is64 : Bool) (laneW : Nat) : Nat → Nat → List Nat
  | _, 0 => []
  | i, n + 1 => pLanesElem a is64 laneW i :: pLanesFrom a is64 laneW (i + 1) n

def pLanes (a : Nat) (is64 : Bool) (laneW : Nat) : List Nat :=
  let nbytes := if is64 then 8 else 4
  pLanesFrom a is64 laneW 0 (nbytes * 8 / laneW)

def pPackAux (w : Nat) : Nat → List Nat → Nat
  | _, [] => 0
  | sh, x :: xs => uxW x w * 2 ^ sh + pPackAux w (sh + w) xs

def pPack (lanes : List Nat) (is64 : Bool) (laneW : Nat) : Nat :=
  uxW (pPackAux laneW 0 lanes) (if is64 then 64 else 32)

theorem u32_split16 (a : Nat) :
    uxW a 16 + (a / 2 ^ 16 % 2 ^ 16) * 2 ^ 16 = uxW a 32 := by
  have h32 : (2 : Nat) ^ 32 = 2 ^ 16 * 2 ^ 16 := by decide
  have hdiv : a / 2 ^ 32 = (a / 2 ^ 16) / 2 ^ 16 := by
    rw [Nat.div_div_eq_div_mul, h32]
  have hq : a / 2 ^ 16 = (a / 2 ^ 16 % 2 ^ 16) + 2 ^ 16 * (a / 2 ^ 32) := by
    rw [hdiv]
    exact (Nat.mod_add_div (a / 2 ^ 16) (2 ^ 16)).symm
  have h0 : a = (a % 2 ^ 16) + 2 ^ 16 * (a / 2 ^ 16) :=
    (Nat.mod_add_div a (2 ^ 16)).symm
  have ha : a = (a % 2 ^ 16 + (a / 2 ^ 16 % 2 ^ 16) * 2 ^ 16) +
      2 ^ 32 * (a / 2 ^ 32) := by
    rw [h0, hq, h32]
    omega
  have hlow : a % 2 ^ 16 + (a / 2 ^ 16 % 2 ^ 16) * 2 ^ 16 < 2 ^ 32 := by
    have h1 := Nat.mod_lt a (Nat.two_pow_pos 16)
    have h2 := Nat.mod_lt (a / 2 ^ 16) (Nat.two_pow_pos 16)
    rw [h32]
    omega
  unfold uxW
  have hmod : a % 2 ^ 32 =
      a % 2 ^ 16 + (a / 2 ^ 16 % 2 ^ 16) * 2 ^ 16 := by
    have hc := congrArg (fun t => t % 2 ^ 32) ha
    rw [Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hlow] at hc
    exact hc
  exact hmod.symm


theorem pLanes_pPack_laws (a : Nat) (is64 : Bool) (laneW : Nat) :
    (pLanes a is64 laneW).length = (if is64 then 8 else 4) * 8 / laneW ∧
    (∀ x ∈ pLanes a is64 laneW, x < 2 ^ laneW) ∧
    pPack (pLanes a false 16) false 16 = uxW a 32 ∧
    pPack [uxW a 16, uxW (a / 2 ^ 16) 16] false 16 = uxW a 32 ∧
    pPack [] is64 laneW = 0 := by
  have hlen : ∀ (i n : Nat), (pLanesFrom a is64 laneW i n).length = n := by
    intro i n
    induction n generalizing i with
    | zero => rfl
    | succ n ih =>
        simp only [pLanesFrom, List.length_cons]
        rw [ih (i + 1)]
  have hmem : ∀ (i n : Nat) (x : Nat),
      x ∈ pLanesFrom a is64 laneW i n → x < 2 ^ laneW := by
    intro i n
    induction n generalizing i with
    | zero => intro x hx; simp [pLanesFrom] at hx
    | succ n ih =>
        intro x hx
        simp only [pLanesFrom, List.mem_cons] at hx
        rcases hx with rfl | ht
        · exact Nat.mod_lt _ (Nat.two_pow_pos laneW)
        · exact ih (i + 1) x ht
  have hlanes16 : pLanes a false 16 = [uxW a 16, uxW (a / 2 ^ 16) 16] := by
    unfold pLanes
    simp only [Bool.false_eq_true, ite_false]
    rw [show (4 : Nat) * 8 / 16 = 2 by decide]
    simp only [pLanesFrom, pLanesElem]
    have h0 : uxW (uxW (a / 2 ^ (16 * 0)) 16) 16 = uxW a 16 := by
      unfold uxW
      rw [show 16 * 0 = 0 by decide, Nat.pow_zero, Nat.div_one]
      exact Nat.mod_mod a (2 ^ 16)
    have h1 : uxW (uxW (a / 2 ^ (16 * (0 + 1))) 16) 16 =
        uxW (a / 2 ^ 16) 16 := by
      unfold uxW
      rw [show 16 * (0 + 1) = 16 by decide]
      exact Nat.mod_mod (a / 2 ^ 16) (2 ^ 16)
    rw [h0, h1]
  have hpack16 : pPack [uxW a 16, uxW (a / 2 ^ 16) 16] false 16 = uxW a 32 := by
    unfold pPack
    simp only [Bool.false_eq_true, ite_false]
    have hpaux : pPackAux 16 0 [uxW a 16, uxW (a / 2 ^ 16) 16] =
        uxW (uxW a 16) 16 * 2 ^ 0 +
          (uxW (uxW (a / 2 ^ 16) 16) 16 * 2 ^ 16 + 0) := by
      unfold pPackAux
      rfl
    rw [hpaux]
    have hm0 : uxW (uxW a 16) 16 = uxW a 16 := by
      unfold uxW; exact Nat.mod_mod a (2 ^ 16)
    have hm1 : uxW (uxW (a / 2 ^ 16) 16) 16 = uxW (a / 2 ^ 16) 16 := by
      unfold uxW; exact Nat.mod_mod (a / 2 ^ 16) (2 ^ 16)
    rw [hm0, hm1]
    simp only [Nat.pow_zero, Nat.mul_one, Nat.add_zero]
    rw [← u32_split16 a]
    unfold uxW
    have hlow : a % 2 ^ 16 + (a / 2 ^ 16 % 2 ^ 16) * 2 ^ 16 < 2 ^ 32 := by
      have h1 := Nat.mod_lt a (Nat.two_pow_pos 16)
      have h2 := Nat.mod_lt (a / 2 ^ 16) (Nat.two_pow_pos 16)
      have h32 : (2 : Nat) ^ 32 = 2 ^ 16 * 2 ^ 16 := by decide
      rw [h32]
      omega
    exact Nat.mod_eq_of_lt hlow
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · unfold pLanes
    exact hlen 0 _
  · intro x hx
    unfold pLanes at hx
    exact hmem 0 _ x hx
  · rw [hlanes16, hpack16]
  · exact hpack16
  · unfold pPack pPackAux uxW
    exact Nat.zero_mod _

-- ===== hexagonv.x: p_tlbmatch =====
def vpn64 (a : Nat) : Nat := (uxW a 64 / 2 ^ 12) % 2 ^ 20
def vpn32 (a : Nat) : Nat := (uxW a 32 / 2 ^ 12) % 2 ^ 20

def pTlbmatch (rss rt : Nat) : Nat :=
  if vpn64 rss = vpn32 rt then 1 else 0

theorem pTlbmatch_laws (rss rt k : Nat) :
    pTlbmatch rss rt ≤ 1 ∧
    (pTlbmatch rss rt = 1 ↔ vpn64 rss = vpn32 rt) ∧
    pTlbmatch rss rss = 1 ∧
    pTlbmatch (rss + k * 2 ^ 32) rt = pTlbmatch rss rt ∧
    pTlbmatch rss (rt + k * 2 ^ 32) = pTlbmatch rss rt := by
  have hvpn : ∀ a : Nat, vpn64 a = vpn32 a := by
    intro a
    unfold vpn64 vpn32
    let x := uxW a 64
    have hmod32 : x % 2 ^ 32 = uxW a 32 := by
      unfold x uxW
      exact Nat.mod_mod_of_dvd a (by decide : 2 ^ 32 ∣ 2 ^ 64)
    have hdecomp : x = uxW a 32 + 2 ^ 32 * (x / 2 ^ 32) := by
      rw [← hmod32]
      exact (Nat.mod_add_div x (2 ^ 32)).symm
    have hterm : 2 ^ 32 * (x / 2 ^ 32) = ((x / 2 ^ 32) * 2 ^ 20) * 2 ^ 12 := by
      calc 2 ^ 32 * (x / 2 ^ 32)
          = (2 ^ 12 * 2 ^ 20) * (x / 2 ^ 32) := by
              rw [show (2 : Nat) ^ 32 = 2 ^ 12 * 2 ^ 20 by decide]
        _ = 2 ^ 12 * (2 ^ 20 * (x / 2 ^ 32)) := by rw [Nat.mul_assoc]
        _ = 2 ^ 12 * ((x / 2 ^ 32) * 2 ^ 20) := by rw [Nat.mul_comm (2 ^ 20) (x / 2 ^ 32)]
        _ = ((x / 2 ^ 32) * 2 ^ 20) * 2 ^ 12 := by rw [Nat.mul_comm]
    have hdiv : x / 2 ^ 12 = uxW a 32 / 2 ^ 12 + ((x / 2 ^ 32) * 2 ^ 20) := by
      calc x / 2 ^ 12
          = (uxW a 32 + 2 ^ 32 * (x / 2 ^ 32)) / 2 ^ 12 :=
              congrArg (fun t => t / 2 ^ 12) hdecomp
        _ = (uxW a 32 + ((x / 2 ^ 32) * 2 ^ 20) * 2 ^ 12) / 2 ^ 12 :=
              congrArg (fun t => (uxW a 32 + t) / 2 ^ 12) hterm
        _ = uxW a 32 / 2 ^ 12 + ((x / 2 ^ 32) * 2 ^ 20) :=
              @Nat.add_mul_div_right (uxW a 32) ((x / 2 ^ 32) * 2 ^ 20)
                (2 ^ 12) (by decide : 0 < 2 ^ 12)
    rw [hdiv]
    exact Nat.add_mul_mod_self_right (uxW a 32 / 2 ^ 12) (x / 2 ^ 32) (2 ^ 20)
  have hvpnadd : ∀ (a : Nat), vpn64 (a + k * 2 ^ 32) = vpn64 a := by
    intro a
    rw [hvpn (a + k * 2 ^ 32), hvpn a]
    unfold vpn32 uxW
    have h32 : (2 : Nat) ^ 32 = 4294967296 := by decide
    rw [h32]
    rw [Nat.add_mul_mod_self_right]
  have hvpnadd32 : ∀ a : Nat, vpn32 (a + k * 2 ^ 32) = vpn32 a := by
    intro a
    unfold vpn32 uxW
    have h32 : (2 : Nat) ^ 32 = 4294967296 := by decide
    rw [h32, Nat.add_mul_mod_self_right]
  unfold pTlbmatch
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · by_cases h : vpn64 rss = vpn32 rt <;> simp [h]
  · by_cases h : vpn64 rss = vpn32 rt <;> simp [h]
  · rw [hvpn rss]
    simp
  · rw [hvpnadd rss]
  · rw [hvpnadd32 rt]

-- ===== hexagonv.x: p_vcmp_any =====
def byteAt8 (v i : Nat) : Nat := (uxW v 64 / 2 ^ (8 * i)) % 256

def byteEqAny (a b : Nat) : Nat → Bool
  | 0 => false
  | n + 1 => decide (byteAt8 a n = byteAt8 b n) || byteEqAny a b n

def pVcmpAny (a b : Nat) (notFlag : Bool) : Nat :=
  let m := match byteEqAny a b 8 with | true => 1 | false => 0
  match notFlag with
  | true => 1 - m
  | false => m

theorem pVcmpAny_laws (a b : Nat) :
    (∀ nf : Bool, pVcmpAny a b nf ≤ 1) ∧
    pVcmpAny a b true = 1 - pVcmpAny a b false ∧
    (pVcmpAny a b false = 1 ↔
      ∃ i, i < 8 ∧ byteAt8 a i = byteAt8 b i) ∧
    pVcmpAny a b false = pVcmpAny b a false ∧
    pVcmpAny a a false = 1 ∧ pVcmpAny a a true = 0 := by
  have hany : ∀ n (x y : Nat),
      byteEqAny x y n = true ↔ ∃ i, i < n ∧ byteAt8 x i = byteAt8 y i := by
    intro n
    induction n with
    | zero =>
        intro x y
        unfold byteEqAny
        constructor
        · intro h; exact absurd h (by decide)
        · intro h; obtain ⟨i, hi, _⟩ := h; omega
    | succ n ih =>
        intro x y
        unfold byteEqAny
        rw [Bool.or_eq_true, decide_eq_true_iff, ih x y]
        constructor
        · intro h
          rcases h with h | h
          · exact ⟨n, by omega, h⟩
          · obtain ⟨i, hi, he⟩ := h
            exact ⟨i, by omega, he⟩
        · intro h
          obtain ⟨i, hi, he⟩ := h
          by_cases hin : i = n
          · left; rw [hin] at he; exact he
          · right; exact ⟨i, by omega, he⟩
  have hsymm : ∀ n (x y : Nat), byteEqAny x y n = byteEqAny y x n := by
    intro n
    induction n with
    | zero => intro x y; rfl
    | succ n ih =>
        intro x y
        unfold byteEqAny
        have hdec : decide (byteAt8 x n = byteAt8 y n) =
            decide (byteAt8 y n = byteAt8 x n) := by
          by_cases h : byteAt8 x n = byteAt8 y n
          · rw [decide_eq_true h, decide_eq_true h.symm]
          · have h2 : ¬ byteAt8 y n = byteAt8 x n := by
              intro hh; exact h hh.symm
            rw [decide_eq_false h, decide_eq_false h2]
        rw [hdec, ih x y]
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro nf
    unfold pVcmpAny
    cases nf with
    | false =>
        cases byteEqAny a b 8 <;> decide
    | true =>
        cases byteEqAny a b 8 <;> decide
  · unfold pVcmpAny
    cases byteEqAny a b 8 <;> decide
  · unfold pVcmpAny
    cases hb : byteEqAny a b 8 with
    | true =>
        constructor
        · intro _; exact (hany 8 a b).mp hb
        · intro _; rfl
    | false =>
        constructor
        · intro h; exact absurd h (by decide)
        · intro hex
          have ht : byteEqAny a b 8 = true := (hany 8 a b).mpr hex
          rw [hb] at ht
          exact absurd ht (by decide)
  · unfold pVcmpAny
    rw [hsymm 8 a b]
  · unfold pVcmpAny
    have htrue : byteEqAny a a 8 = true := by
      apply (hany 8 a a).mpr
      exact ⟨0, by decide, rfl⟩
    simp only [htrue]
  · unfold pVcmpAny
    have htrue : byteEqAny a a 8 = true := by
      apply (hany 8 a a).mpr
      exact ⟨0, by decide, rfl⟩
    simp only [htrue]


end XDesign.Stdlib.ArchMoreD
