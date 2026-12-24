/-
  XDesign.Stdlib.ArchMoreC
  ------------------------
  Lean 4 contract model (core/Init only, no Mathlib) for selected pure
  function families in the two largest arch capability layers:

  * `stdlib/ext/arch/arch.x`   (5682 functions, 26709 lines) - shared bit
    helpers, immediate predicate-code decode table (`arch_cmp_code`),
    boolean all/any lane predicates, sign/movemask scan, BMI-style bit
    deposit/extract/field helpers, and bit-field range helpers.
  * `stdlib/ext/arch/loongv.x` (1635 functions, 7224 lines) - LoongArch
    LSX/LASX scalar lane helpers (not/abs/clz/clo/pcnt), unsigned
    saturating add/sub paths, integer opcode dispatch engines
    (`loongv_i_bin` / `i_un` / `i_imm` / `i_shift`), fp32/fp64 and vldi
    immediate encoders, and the byte-list `vldi` extractor.

  The model is deliberately selective: only the families named in
  `formal/ProofLedgerArchMoreC.md` are covered; the generated per-
  instruction wrappers (x86/ARM/WASM/LSX/LASX arithmetic, memory, float)
  are not modelled.

  Conventions
  * Bit patterns are Nat low-bit values (`uxW v w = v % 2^w`,
    `maskW w = 2^w - 1`); signed interpretations use Int (`sxW`, `intBits`).
  * Lane lists are `List Nat`; binary/ternary operations stop at the
    shorter list, matching the source `while i < a.length() and ...` loops.
  * Opcode dispatch is modelled through explicit tables/tags for the
    source constants; only the stated invariants and opcode laws are
    proved, other branches are descriptive.
  * Proofs use core Init only: no `sorry`, no `admit`, no custom axioms,
    no `native_decide`, no `List.set`, no `split_ifs`; condition splits use
    `by_cases` with `ite_eq_left`/`ite_eq_right` and arithmetic uses `omega`.
  * See `formal/ProofLedgerArchMoreC.md`.
-/

import Init

namespace XDesign.Stdlib.ArchMoreC

-- Shared bit-pattern, index and list helpers (model support).

/-- `bits.mask(w)`: all-ones low-`w`-bit pattern (Nat bit-pattern domain). -/
def maskW (w : Nat) : Nat := 2 ^ w - 1

/-- `arch_ux(v, w)`: low-`w`-bit truncation on Nat bit patterns. -/
def uxW (v w : Nat) : Nat := v % 2 ^ w

/-- Signed interpretation of a low-`w`-bit pattern (`arch_sx`). -/
def sxW (v w : Nat) : Int :=
  if w = 0 then 0
  else if v % 2 ^ w < 2 ^ (w - 1) then ((v % 2 ^ w : Nat) : Int)
  else ((v % 2 ^ w : Nat) : Int) - ((2 ^ w : Nat) : Int)

/-- Unsigned right shift model (`arch_ushr` low-`w`-bit contract). -/
def ushrW (v s w : Nat) : Nat :=
  if s = 0 then uxW v w
  else if s ≥ w then 0
  else uxW v w / 2 ^ s

/-- Unsigned left shift model (`arch_ushl` low-`w`-bit contract). -/
def ushlW (v s w : Nat) : Nat :=
  if s = 0 then uxW v w
  else if s ≥ w then 0
  else (uxW v w * 2 ^ s) % 2 ^ w

/-- Unsigned add low-`w`-bit result (`arch_uadd`). -/
def uaddW (a b w : Nat) : Nat := (uxW a w + uxW b w) % 2 ^ w

/-- Unsigned subtract low-`w`-bit result (`arch_usub`). -/
def usubW (a b w : Nat) : Nat := (uxW a w + 2 ^ w - uxW b w) % 2 ^ w

/-- Unsigned multiply low-`w`-bit result (`arch_umul`). -/
def umulW (a b w : Nat) : Nat := (uxW a w * uxW b w) % 2 ^ w

/-- Unsigned less-than (`arch_ult`, `w ≤ 64` domain). -/
def ultW (a b w : Nat) : Bool := decide (uxW a w < uxW b w)

/-- Bit `k` of a Nat bit pattern. -/
def bitAt (x k : Nat) : Nat := (x / 2 ^ k) % 2

/-- Recursive nth element with default (matching source index loops). -/
def nthNat : List Nat → Nat → Nat → Nat
  | [], _, d => d
  | x :: _, 0, _ => x
  | _ :: xs, n + 1, d => nthNat xs n d

/-- Structural binary zip-with map (matches source `while i < a.len and i < b.len`). -/
def zipMap (f : Nat → Nat → Nat) : List Nat → List Nat → List Nat
  | x :: xs, y :: ys => f x y :: zipMap f xs ys
  | _, _ => []

/-- Mask builder scanning lanes left to right with positional weight `2^i`. -/
def maskAux {α : Type} (p : Nat → α → Bool) : Nat → List α → Nat
  | _, [] => 0
  | i, x :: xs =>
      (if p i x then 2 ^ i else 0) + maskAux p (i + 1) xs

theorem zipMap_length (f : Nat → Nat → Nat) (a b : List Nat) :
    (zipMap f a b).length = min a.length b.length := by
  induction a generalizing b with
  | nil => simp [zipMap]
  | cons x xs ih =>
      cases b with
      | nil => simp [zipMap]
      | cons y ys =>
          unfold zipMap
          change (zipMap f xs ys).length + 1 =
            min (Nat.succ xs.length) (Nat.succ ys.length)
          rw [ih ys, Nat.succ_min_succ]

theorem zipMap_elem_lt (f : Nat → Nat → Nat) (a b : List Nat) (w : Nat)
    (hf : ∀ x y, f x y < 2 ^ w) :
    ∀ z ∈ zipMap f a b, z < 2 ^ w := by
  induction a generalizing b with
  | nil => intro z hz; simp [zipMap] at hz
  | cons x xs ih =>
      cases b with
      | nil => intro z hz; simp [zipMap] at hz
      | cons y ys =>
          intro z hz
          unfold zipMap at hz
          rw [List.mem_cons] at hz
          rcases hz with rfl | hz
          · exact hf x y
          · exact ih ys z hz

theorem zipMap_self_const (f : Nat → Nat → Nat) (c : Nat)
    (h : ∀ x, f x x = c) (a : List Nat) :
    zipMap f a a = List.replicate a.length c := by
  induction a with
  | nil => rfl
  | cons x xs ih =>
      unfold zipMap
      rw [h x, ih, List.length_cons, List.replicate_succ]

theorem mapUX_elem_lt (f : Nat → Nat) (a : List Nat) (w : Nat) :
    ∀ z ∈ a.map (fun x => uxW (f x) w), z < 2 ^ w := by
  intro z hz
  rw [List.mem_map] at hz
  rcases hz with ⟨x, _, rfl⟩
  exact Nat.mod_lt (f x) (Nat.two_pow_pos w)

theorem maskAux_lt {α : Type} (p : Nat → α → Bool) (a : List α) :
    maskAux p 0 a < 2 ^ a.length := by
  have hbound : ∀ (l : List α) (i : Nat),
      maskAux p i l ≤ 2 ^ (i + l.length) - 2 ^ i := by
    intro l
    induction l with
    | nil =>
        intro i
        unfold maskAux
        exact Nat.zero_le _
    | cons x xs ih =>
        intro i
        unfold maskAux
        have hterm : (if p i x then 2 ^ i else 0) ≤ 2 ^ i := by
          by_cases h : p i x = true
          · rw [ite_eq_left h]
            exact Nat.le_refl _
          · rw [ite_eq_right h]
            exact Nat.zero_le _
        have hrec := ih (i + 1)
        have hExp1 : i + (xs.length + 1) = (i + 1) + xs.length := by omega
        have hpow2 : 2 ^ (i + 1) = 2 ^ i + 2 ^ i := Nat.two_pow_succ i
        have hmono : 2 ^ (i + 1) ≤ 2 ^ ((i + 1) + xs.length) :=
          Nat.pow_le_pow_right (by decide : 0 < 2) (by omega)
        rw [List.length_cons, hExp1]
        omega
  have h := hbound a 0
  rw [Nat.pow_zero] at h
  have hzero : 0 + a.length = a.length := by omega
  rw [hzero] at h
  have hpos := Nat.two_pow_pos a.length
  omega

-- ===========================================================================
-- 1. arch.x: shared predicates, modshift, cmp_code table
-- ===========================================================================

/-- `arch_w_modshift(amt, w)`: Euclidean normal form of the shift amount. -/
def wmod (amt : Int) (w : Nat) : Nat := (amt % (w : Int)).toNat

theorem wmod_lt (amt : Int) (w : Nat) (hw : 0 < w) : wmod amt w < w := by
  unfold wmod
  have hwI : 0 < (w : Int) := by omega
  have hnn : 0 ≤ amt % (w : Int) := Int.emod_nonneg amt (by omega)
  have hlt : amt % (w : Int) < (w : Int) := Int.emod_lt_of_pos amt hwI
  exact (Int.toNat_lt hnn).mpr hlt

theorem wmod_of_range (amt : Int) (w : Nat)
    (h0 : 0 ≤ amt) (hlt : amt < (w : Int)) : wmod amt w = amt.toNat := by
  unfold wmod
  rw [Int.emod_eq_of_lt h0 hlt]

theorem wmod_neg_one (w : Nat) (hw : 1 ≤ w) : wmod (-1) w = w - 1 := by
  unfold wmod
  have hwI : 0 < (w : Int) := by omega
  have hwm : (w : Int) % (w : Int) = 0 := Int.emod_self
  have hneg : (-((w : Int))) % (w : Int) = 0 := by
    have he : -((w : Int)) = (-1) * (w : Int) := Int.neg_eq_neg_one_mul (w : Int)
    rw [he, Int.mul_emod, hwm, Int.mul_zero]
    exact Int.emod_eq_of_lt (by omega) hwI
  have hrhs : ((w - 1 : Nat) : Int) % (w : Int) = ((w - 1 : Nat) : Int) := by
    apply Int.emod_eq_of_lt
    · omega
    · omega
  have hmod : (-1 : Int) % (w : Int) = ((w - 1 : Nat) : Int) := by
    rw [← hrhs]
    apply (Int.emod_eq_emod_iff_emod_sub_eq_zero).mpr
    have hsub : (-1 : Int) - ((w - 1 : Nat) : Int) = -((w : Int)) := by omega
    rw [hsub]
    exact hneg
  rw [hmod, Int.toNat_natCast]

/-- `arch_w_all_true_i` model: 1 iff every low-`w` lane is nonzero. -/
def allNonzero : List Nat → Nat → Bool
  | [], _ => true
  | x :: xs, w => if uxW x w = 0 then false else allNonzero xs w

def wAllTrue (a : List Nat) (w : Nat) : Nat :=
  if allNonzero a w then 1 else 0

/-- `arch_w_any_true_i` model: 1 iff some lane is nonzero. -/
def anyNonzero : List Nat → Bool
  | [] => false
  | x :: xs => if x = 0 then anyNonzero xs else true

def wAnyTrue (a : List Nat) : Nat :=
  if anyNonzero a then 1 else 0

theorem wAllTrue_eq_one_iff (a : List Nat) (w : Nat) :
    wAllTrue a w = 1 ↔ ∀ x ∈ a, uxW x w ≠ 0 := by
  have hiff : ∀ l : List Nat,
      allNonzero l w = true ↔ ∀ x ∈ l, uxW x w ≠ 0 := by
    intro l
    induction l with
    | nil =>
        unfold allNonzero
        constructor
        · intro _ x hx; simp at hx
        · intro _; rfl
    | cons x xs ih =>
        unfold allNonzero
        by_cases hz : uxW x w = 0
        · rw [ite_eq_left hz]
          constructor
          · intro h; exact absurd h (by decide)
          · intro hall
            exact absurd hz (hall x List.mem_cons_self)
        · rw [ite_eq_right hz]
          constructor
          · intro h y hy
            rw [List.mem_cons] at hy
            rcases hy with rfl | hy
            · exact hz
            · exact (ih.mp h) y hy
          · intro hall
            exact ih.mpr (fun y hy => hall y (List.mem_cons_of_mem x hy))
  unfold wAllTrue
  by_cases h : allNonzero a w = true
  · rw [ite_eq_left h]
    constructor
    · intro _; exact hiff a |>.mp h
    · intro _; rfl
  · rw [ite_eq_right h]
    constructor
    · intro h1; exact absurd h1 (by decide)
    · intro hall
      exact absurd (hiff a |>.mpr hall) h

theorem wAllTrue_nil (w : Nat) : wAllTrue [] w = 1 := by
  unfold wAllTrue allNonzero
  rw [ite_eq_left rfl]

theorem wAnyTrue_eq_one_iff (a : List Nat) :
    wAnyTrue a = 1 ↔ ∃ x ∈ a, x ≠ 0 := by
  have hiff : ∀ l : List Nat,
      anyNonzero l = true ↔ ∃ x ∈ l, x ≠ 0 := by
    intro l
    induction l with
    | nil =>
        unfold anyNonzero
        constructor
        · intro h; exact absurd h (by decide)
        · intro h; rcases h with ⟨x, hx, _⟩; simp at hx
    | cons x xs ih =>
        unfold anyNonzero
        by_cases hz : x = 0
        · rw [ite_eq_left hz]
          constructor
          · intro h
            rcases ih.mp h with ⟨y, hy, hne⟩
            exact ⟨y, List.mem_cons_of_mem x hy, hne⟩
          · intro h
            rcases h with ⟨y, hy, hne⟩
            rw [List.mem_cons] at hy
            rcases hy with rfl | hy
            · exact absurd hz hne
            · exact ih.mpr ⟨y, hy, hne⟩
        · rw [ite_eq_right hz]
          constructor
          · intro _; exact ⟨x, List.mem_cons_self, hz⟩
          · intro _; rfl
  unfold wAnyTrue
  by_cases h : anyNonzero a = true
  · rw [ite_eq_left h]
    constructor
    · intro _; exact hiff a |>.mp h
    · intro _; rfl
  · rw [ite_eq_right h]
    constructor
    · intro h1; exact absurd h1 (by decide)
    · intro hex
      exact absurd (hiff a |>.mpr hex) h

theorem wAnyTrue_nil : wAnyTrue [] = 0 := by
  unfold wAnyTrue anyNonzero
  rw [ite_eq_right (by decide)]

-- `arch_cmp_code`: 32-entry predicate-code decoder; output depends on low 16
-- bits of the 5-bit masked code (rows 0 and 16..31 repeat 0..15).
def cmpCodeTable : List Nat :=
  [0, 1, 2, 3, 4, 5, 6, 7, 0, 8, 9, 10, 4, 11, 12, 13]

def cmpCode (imm : Nat) : Nat := nthNat cmpCodeTable (imm % 16) 13

theorem cmpCode_le (imm : Nat) : cmpCode imm ≤ 13 := by
  unfold cmpCode
  have hgen : ∀ (l : List Nat) (n d M : Nat), d ≤ M →
      (∀ x ∈ l, x ≤ M) → nthNat l n d ≤ M := by
    intro l
    induction l with
    | nil => intro n d M hd _; exact hd
    | cons x xs ih =>
        intro n d M hd hl
        cases n with
        | zero => exact hl x List.mem_cons_self
        | succ n =>
            exact ih n d M hd (fun y hy => hl y (List.mem_cons_of_mem x hy))
  apply hgen cmpCodeTable (imm % 16) 13 13
  · decide
  · intro x hx
    unfold cmpCodeTable at hx
    simp at hx
    omega

theorem cmpCode_period16 (imm k : Nat) : cmpCode (imm + 16 * k) = cmpCode imm := by
  unfold cmpCode
  have h : (imm + 16 * k) % 16 = imm % 16 := by
    rw [Nat.mul_comm 16 k]
    exact Nat.add_mul_mod_self_right imm k 16
  rw [h]

theorem cmpCode_examples :
    cmpCode 0 = 0 ∧ cmpCode 8 = 0 ∧ cmpCode 9 = 8 ∧
      cmpCode 12 = 4 ∧ cmpCode 15 = 13 ∧ cmpCode 31 = 13 := by
  decide

-- ===========================================================================
-- 2. arch.x: sign/bit mask scan (`signmask_i`, `w_bitmask_i`, `movemask_epi8`)
-- ===========================================================================

def bitSetB (x k : Nat) : Bool := decide (bitAt x k = 1)

def signMask (a : List Nat) (w : Nat) : Nat :=
  maskAux (fun _ x => bitSetB x (w - 1)) 0 a

def wBitmask (a : List Nat) (w : Nat) : Nat :=
  maskAux (fun _ x => bitSetB x (w - 1)) 0 a

def movemaskEpi8 (a : List Nat) : Nat :=
  maskAux (fun _ x => bitSetB x 7) 0 a

theorem signMask_lt (a : List Nat) (w : Nat) :
    signMask a w < 2 ^ a.length :=
  maskAux_lt (fun _ x => bitSetB x (w - 1)) a

theorem signMask_source_agreement (a : List Nat) (w : Nat) :
    movemaskEpi8 a = signMask a 8 ∧ (1 ≤ w → wBitmask a w = signMask a w) := by
  constructor
  · rfl
  · intro _
    rfl

theorem signMask_singleton (x w : Nat) :
    signMask [x] w = (if bitSetB x (w - 1) then 1 else 0) := by
  unfold signMask maskAux
  by_cases h : bitSetB x (w - 1) = true
  · rw [ite_eq_left h]
    have hm : maskAux (fun _ y => bitSetB y (w - 1)) (0 + 1) [] = 0 := rfl
    rw [hm, Nat.pow_zero]
  · rw [ite_eq_right h]
    have hm : maskAux (fun _ y => bitSetB y (w - 1)) (0 + 1) [] = 0 := rfl
    rw [hm]

-- ===========================================================================
-- 3. arch.x: BMI-style bit deposit/extract/field helpers
-- ===========================================================================

def pdepAux (a mask : Nat) : Nat → Nat → Nat → Nat
  | 0, _, _ => 0
  | n + 1, i, src =>
      (if bitAt mask i = 1 ∧ bitAt a src = 1 then 2 ^ i else 0) +
        pdepAux a mask n (i + 1)
          (if bitAt mask i = 1 then src + 1 else src)

def pdep (a mask : Nat) : Nat := pdepAux a mask 64 0 0

def pextAux (a mask : Nat) : Nat → Nat → Nat → Nat
  | 0, _, _ => 0
  | n + 1, i, dst =>
      (if bitAt mask i = 1 ∧ bitAt a i = 1 then 2 ^ dst else 0) +
        pextAux a mask n (i + 1)
          (if bitAt mask i = 1 then dst + 1 else dst)

def pext (a mask : Nat) : Nat := pextAux a mask 64 0 0

theorem pdep_lt (a mask : Nat) : pdep a mask < 2 ^ 64 := by
  unfold pdep
  have hbound : ∀ (n i src : Nat),
      pdepAux a mask n i src ≤ 2 ^ (i + n) - 2 ^ i := by
    intro n
    induction n with
    | zero =>
        intro i src
        unfold pdepAux
        exact Nat.zero_le _
    | succ n ih =>
        intro i src
        unfold pdepAux
        have hterm : (if (bitAt mask i = 1) ∧ (bitAt a src = 1) then 2 ^ i else 0)
            ≤ 2 ^ i := by
          by_cases h : (bitAt mask i = 1 ∧ bitAt a src = 1)
          · rw [ite_eq_left h]
            exact Nat.le_refl _
          · rw [ite_eq_right h]
            exact Nat.zero_le _
        have hrec := ih (i + 1) (if bitAt mask i = 1 then src + 1 else src)
        have hExp : i + (n + 1) = (i + 1) + n := by omega
        have hpow2 : 2 ^ (i + 1) = 2 ^ i + 2 ^ i := Nat.two_pow_succ i
        have hle : 2 ^ i + 2 ^ i ≤ 2 ^ ((i + 1) + n) := by
          have h := Nat.pow_le_pow_right (by decide : 0 < 2)
            (show i + 1 ≤ (i + 1) + n by omega)
          rw [hpow2] at h
          exact h
        rw [hExp]
        let P := 2 ^ ((i + 1) + n)
        have hP : (P - (2 ^ i + 2 ^ i)) + (2 ^ i + 2 ^ i) = P :=
          Nat.sub_add_cancel hle
        have hstep : 2 ^ i + (P - (2 ^ i + 2 ^ i)) = P - 2 ^ i := by
          calc
            2 ^ i + (P - (2 ^ i + 2 ^ i))
                = (P - (2 ^ i + 2 ^ i)) + 2 ^ i := Nat.add_comm _ _
            _ = ((P - (2 ^ i + 2 ^ i)) + 2 ^ i + 2 ^ i) - 2 ^ i := by
                  rw [Nat.add_sub_cancel]
            _ = ((P - (2 ^ i + 2 ^ i)) + (2 ^ i + 2 ^ i)) - 2 ^ i := by
                  rw [Nat.add_assoc]
            _ = P - 2 ^ i := by rw [hP]
        omega
  have h := hbound 64 0 0
  rw [Nat.zero_add, Nat.pow_zero] at h
  have hpos := Nat.two_pow_pos 64
  omega

theorem pdep_zero_mask (a : Nat) : pdep a 0 = 0 := by
  unfold pdep
  have hz : ∀ k, bitAt 0 k = 0 := by
    intro k
    unfold bitAt
    rw [Nat.zero_div, Nat.zero_mod]
  have h : ∀ (n i src : Nat), pdepAux a 0 n i src = 0 := by
    intro n
    induction n with
    | zero => intro i src; rfl
    | succ n ih =>
        intro i src
        unfold pdepAux
        have ht : bitAt 0 i = 1 → False := by
          intro h1; rw [hz i] at h1; exact absurd h1 (by decide)
        have hcond : ¬ ((bitAt 0 i = 1) ∧ (bitAt a src = 1)) := by
          intro hc; exact ht hc.1
        rw [ite_eq_right hcond]
        rw [ite_eq_right ht]
        rw [ih]
  exact h 64 0 0

theorem pext_lt (a mask : Nat) : pext a mask < 2 ^ 64 := by
  unfold pext
  have hbound : ∀ (n i dst : Nat),
      pextAux a mask n i dst ≤ 2 ^ (dst + n) - 2 ^ dst := by
    intro n
    induction n with
    | zero =>
        intro i dst
        unfold pextAux
        exact Nat.zero_le _
    | succ n ih =>
        intro i dst
        unfold pextAux
        by_cases htake : bitAt mask i = 1
        · rw [ite_eq_left htake]
          have hterm : (if (bitAt mask i = 1) ∧ (bitAt a i = 1) then 2 ^ dst else 0)
              ≤ 2 ^ dst := by
            by_cases h : (bitAt mask i = 1 ∧ bitAt a i = 1)
            · rw [ite_eq_left h]
              exact Nat.le_refl _
            · rw [ite_eq_right h]
              exact Nat.zero_le _
          have hrec := ih (i + 1) (dst + 1)
          have hExp : dst + (n + 1) = (dst + 1) + n := by omega
          have hpow2 : 2 ^ (dst + 1) = 2 ^ dst + 2 ^ dst := Nat.two_pow_succ dst
          have hle : 2 ^ dst + 2 ^ dst ≤ 2 ^ ((dst + 1) + n) := by
            have h := Nat.pow_le_pow_right (by decide : 0 < 2)
              (show dst + 1 ≤ (dst + 1) + n by omega)
            rw [hpow2] at h
            exact h
          rw [hExp]
          let P := 2 ^ ((dst + 1) + n)
          have hP : (P - (2 ^ dst + 2 ^ dst)) + (2 ^ dst + 2 ^ dst) = P :=
            Nat.sub_add_cancel hle
          have hstep : 2 ^ dst + (P - (2 ^ dst + 2 ^ dst)) = P - 2 ^ dst := by
            calc
              2 ^ dst + (P - (2 ^ dst + 2 ^ dst))
                  = (P - (2 ^ dst + 2 ^ dst)) + 2 ^ dst := Nat.add_comm _ _
              _ = ((P - (2 ^ dst + 2 ^ dst)) + 2 ^ dst + 2 ^ dst) - 2 ^ dst := by
                    rw [Nat.add_sub_cancel]
              _ = ((P - (2 ^ dst + 2 ^ dst)) + (2 ^ dst + 2 ^ dst)) - 2 ^ dst := by
                    rw [Nat.add_assoc]
              _ = P - 2 ^ dst := by rw [hP]
          omega
        · rw [ite_eq_right htake]
          have hcond : ¬ ((bitAt mask i = 1) ∧ (bitAt a i = 1)) := by
            intro hc; exact htake hc.1
          rw [ite_eq_right hcond]
          have hrec := ih (i + 1) dst
          have hExp : dst + (n + 1) = (dst + n) + 1 := by omega
          rw [hExp]
          have hmono : 2 ^ (dst + n) ≤ 2 ^ (dst + n + 1) :=
            Nat.pow_le_pow_right (by decide : 0 < 2) (by omega)
          omega
  have h := hbound 64 0 0
  rw [Nat.zero_add, Nat.pow_zero] at h
  have hpos := Nat.two_pow_pos 64
  omega

theorem pext_zero_mask (a : Nat) : pext a 0 = 0 := by
  unfold pext
  have hz : ∀ k, bitAt 0 k = 0 := by
    intro k
    unfold bitAt
    rw [Nat.zero_div, Nat.zero_mod]
  have h : ∀ (n i dst : Nat), pextAux a 0 n i dst = 0 := by
    intro n
    induction n with
    | zero => intro i dst; rfl
    | succ n ih =>
        intro i dst
        unfold pextAux
        have ht : bitAt 0 i = 1 → False := by
          intro h1; rw [hz i] at h1; exact absurd h1 (by decide)
        have hcond : ¬ ((bitAt 0 i = 1) ∧ (bitAt a i = 1)) := by
          intro hc; exact ht hc.1
        rw [ite_eq_right hcond]
        rw [ite_eq_right ht]
        rw [ih]
  exact h 64 0 0

def bextr (a start len : Nat) : Nat :=
  if start % 256 ≥ 64 ∨ len % 256 = 0 then 0
  else
    (uxW a 64 / 2 ^ (start % 256)) %
      2 ^ min (len % 256) (64 - start % 256)

theorem bextr_lt_pow (a start len : Nat) :
    bextr a start len < 2 ^ (len % 256) := by
  unfold bextr
  by_cases h : start % 256 ≥ 64 ∨ len % 256 = 0
  · rw [ite_eq_left h]
    exact Nat.two_pow_pos (len % 256)
  · rw [ite_eq_right h]
    have hlt : start % 256 < 64 := by
      have hnot := h
      omega
    have hlne : len % 256 ≠ 0 := by
      intro hl; exact h (Or.inr hl)
    have hpos : 0 < 2 ^ min (len % 256) (64 - start % 256) := Nat.two_pow_pos _
    have hmod := Nat.mod_lt (uxW a 64 / 2 ^ (start % 256))
      (Nat.two_pow_pos (min (len % 256) (64 - start % 256)))
    have hle : min (len % 256) (64 - start % 256) ≤ len % 256 :=
      Nat.min_le_left _ _
    have hp := Nat.pow_le_pow_right (by decide : 0 < 2) hle
    exact Nat.lt_of_lt_of_le hmod hp

theorem bextr_zero_len (a start : Nat) : bextr a start 0 = 0 := by
  unfold bextr
  have hz : (0 : Nat) % 256 = 0 := Nat.zero_mod 256
  rw [hz]
  rw [ite_eq_left (Or.inr rfl)]

theorem bextr_start_zero_full (a : Nat) : bextr a 0 64 = uxW a 64 := by
  unfold bextr uxW
  have hs : (0 : Nat) % 256 = 0 := Nat.zero_mod 256
  rw [hs]
  have hnot : ¬ ((0 : Nat) ≥ 64 ∨ (64 : Nat) % 256 = 0) := by
    have := Nat.mod_lt 64 (by decide : 0 < 256)
    omega
  rw [ite_eq_right hnot]
  have hmin : min ((64 : Nat) % 256) (64 - 0) = 64 := by
    have := Nat.mod_lt 64 (by decide : 0 < 256)
    rw [Nat.min_eq_left]
    omega
  rw [hmin]
  rw [Nat.pow_zero, Nat.div_one]
  exact Nat.mod_mod a (2 ^ 64)

def bzhi (a idx : Nat) : Nat :=
  if idx % 256 ≥ 64 then a else a &&& maskW (idx % 256)

theorem bzhi_lt (a idx : Nat) (h : idx % 256 < 64) :
    bzhi a idx < 2 ^ (idx % 256) := by
  unfold bzhi
  have hnot : ¬ (idx % 256 ≥ 64) := by omega
  rw [ite_eq_right hnot]
  have hm : maskW (idx % 256) < 2 ^ (idx % 256) := by
    unfold maskW
    have := Nat.two_pow_pos (idx % 256)
    omega
  exact Nat.and_lt_two_pow a hm

theorem bzhi_self_ge64 (a idx : Nat) (h : idx % 256 ≥ 64) :
    bzhi a idx = a := by
  unfold bzhi
  rw [ite_eq_left h]

theorem bzhi_zero (a : Nat) : bzhi a 0 = 0 := by
  unfold bzhi
  have hz : (0 : Nat) % 256 = 0 := Nat.zero_mod 256
  rw [hz]
  have hnot : ¬ ((0 : Nat) ≥ 64) := by decide
  rw [ite_eq_right hnot]
  have hm : maskW 0 = 0 := by
    unfold maskW
    decide
  rw [hm]
  exact Nat.and_zero a
-- ===========================================================================
-- 4. loongv.x: scalar lane helpers, saturation and vldi immediate decode
-- ===========================================================================

def notbB (b : Bool) : Bool := if b then false else true

theorem loongvNotb_involutive (b : Bool) : notbB (notbB b) = b := by
  cases b with
  | false => rfl
  | true => rfl

def absS (v : Int) : Int := if v < 0 then -v else v

theorem loongvAbs_s_idem (v : Int) : absS (absS v) = absS v := by
  unfold absS
  by_cases h : v < 0
  · rw [ite_eq_left h]
    have h' : ¬ (-v < 0) := by omega
    rw [ite_eq_right h']
  · rw [ite_eq_right h]
    rw [ite_eq_right h]

def clzAux (x : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => if bitAt x n = 1 then 0 else 1 + clzAux x n

def clzLane (v w : Nat) : Nat := clzAux (uxW v w) w

def cloAux (x : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => if bitAt x n = 1 then 1 + cloAux x n else 0

def cloLane (v w : Nat) : Nat := cloAux (uxW v w) w

def pcntAux (x : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => bitAt x n + pcntAux x n

def pcntLane (v w : Nat) : Nat := pcntAux (uxW v w) w

theorem loongvClz_le (v w : Nat) : clzLane v w ≤ w := by
  unfold clzLane
  have h : ∀ (x n : Nat), clzAux x n ≤ n := by
    intro x n
    induction n generalizing x with
    | zero => unfold clzAux; exact Nat.le_refl 0
    | succ n ih =>
        unfold clzAux
        by_cases hb : bitAt x n = 1
        · rw [ite_eq_left hb]
          omega
        · rw [ite_eq_right hb]
          have := ih x
          omega
  exact h (uxW v w) w

theorem loongvClo_le (v w : Nat) : cloLane v w ≤ w := by
  unfold cloLane
  have h : ∀ (x n : Nat), cloAux x n ≤ n := by
    intro x n
    induction n generalizing x with
    | zero => unfold cloAux; exact Nat.le_refl 0
    | succ n ih =>
        unfold cloAux
        by_cases hb : bitAt x n = 1
        · rw [ite_eq_left hb]
          have := ih x
          omega
        · rw [ite_eq_right hb]
          omega
  exact h (uxW v w) w

theorem loongvClz_mask (w : Nat) : clzLane (maskW w) w = 0 := by
  unfold clzLane
  have hux : uxW (maskW w) w = maskW w := by
    unfold uxW maskW
    apply Nat.mod_eq_of_lt
    have := Nat.two_pow_pos w
    omega
  rw [hux]
  cases w with
  | zero => rfl
  | succ n =>
      unfold clzAux
      have hb : bitAt (maskW (n + 1)) n = 1 := by
        have htb : (maskW (n + 1)).testBit n = true := by
          unfold maskW
          rw [Nat.testBit_two_pow_sub_one]
          exact decide_eq_true (Nat.lt_succ_self n)
        have heq : bitAt (maskW (n + 1)) n = 1 ↔
            (maskW (n + 1)).testBit n = true := by
          unfold bitAt
          rw [Nat.testBit_eq_decide_div_mod_eq, decide_eq_true_iff]
        exact heq.mpr htb
      rw [hb]
      rw [ite_eq_left rfl]

theorem loongvPcnt_le (v w : Nat) : pcntLane v w ≤ w := by
  unfold pcntLane
  have h : ∀ (x n : Nat), pcntAux x n ≤ n := by
    intro x n
    induction n generalizing x with
    | zero => unfold pcntAux; exact Nat.le_refl 0
    | succ n ih =>
        unfold pcntAux
        have hbit : bitAt x n ≤ 1 := by
          unfold bitAt
          have := Nat.mod_lt (x / 2 ^ n) (by decide : 0 < 2)
          omega
        have := ih x
        omega
  exact h (uxW v w) w

theorem loongvPcnt_zero (w : Nat) : pcntLane 0 w = 0 := by
  unfold pcntLane
  have hux : uxW 0 w = 0 := by
    unfold uxW
    rw [Nat.zero_mod]
  rw [hux]
  have h : ∀ n : Nat, pcntAux 0 n = 0 := by
    intro n
    induction n with
    | zero => rfl
    | succ n ih =>
        unfold pcntAux
        have hb : bitAt 0 n = 0 := by
          unfold bitAt
          rw [Nat.zero_div, Nat.zero_mod]
        rw [hb, ih, Nat.zero_add]
  exact h w

-- Unsigned `w < 64` paths of `loongv_sat_add_lane` / `loongv_sat_sub_lane`.

def satAddU (a b w : Nat) : Nat :=
  let s := uxW a w + uxW b w
  if s > maskW w then maskW w else s

def satSubU (a b w : Nat) : Nat :=
  if uxW a w < uxW b w then 0 else usubW a b w

theorem loongvSatAddU_le_mask (a b w : Nat) : satAddU a b w ≤ maskW w := by
  unfold satAddU
  dsimp only
  by_cases h : uxW a w + uxW b w > maskW w
  · rw [ite_eq_left h]
    exact Nat.le_refl _
  · rw [ite_eq_right h]
    omega

theorem loongvSatSubU_le_left (a b w : Nat) : satSubU a b w ≤ uxW a w := by
  unfold satSubU
  by_cases h : uxW a w < uxW b w
  · rw [ite_eq_left h]
    exact Nat.zero_le _
  · rw [ite_eq_right h]
    unfold usubW
    have hge : uxW b w ≤ uxW a w := by omega
    have ha : uxW a w < 2 ^ w := Nat.mod_lt a (Nat.two_pow_pos w)
    have hrew : uxW a w + 2 ^ w - uxW b w = (uxW a w - uxW b w) + 1 * 2 ^ w := by
      omega
    rw [hrew, Nat.add_mul_mod_self_right]
    rw [Nat.mod_eq_of_lt]
    · omega
    · omega

-- `loongv_fp32_imm` / `loongv_fp64_imm`: IEEE immediate field encoders.
-- The four source fields occupy disjoint bit ranges (31 | 30/25..29 | 19..24
-- for f32; 63 | 62/54..61 | 48..53 for f64), so OR is modelled as their sum.

def maskBitVal (x k v : Nat) : Nat := if bitAt x k = 1 then v else 0

def fp32Imm (imm : Nat) : Nat :=
  let i := imm % 256
  maskBitVal i 7 128 * 2 ^ 24 +
    (64 - maskBitVal i 6 64) * 2 ^ 24 +
    maskBitVal i 6 1 * 31 * 2 ^ 25 +
    (i % 64) * 2 ^ 19

def fp64Inner (imm : Nat) : Nat :=
  let i := imm % 256
  maskBitVal i 7 128 * 2 ^ 24 +
    (64 - maskBitVal i 6 64) * 2 ^ 24 +
    maskBitVal i 6 1 * 255 * 2 ^ 22 +
    (i % 64) * 2 ^ 16

def fp64Imm (imm : Nat) : Nat := fp64Inner imm * 2 ^ 32

theorem loongvFp32Imm_lt (imm : Nat) : fp32Imm imm < 2 ^ 32 := by
  unfold fp32Imm
  dsimp only
  have hb : ∀ (x k v : Nat), maskBitVal x k v ≤ v := by
    intro x k v
    unfold maskBitVal
    by_cases h : bitAt x k = 1
    · rw [ite_eq_left h]
      exact Nat.le_refl _
    · rw [ite_eq_right h]
      omega
  have h7 := hb (imm % 256) 7 128
  have h6 := hb (imm % 256) 6 64
  have h6one := hb (imm % 256) 6 1
  have hrem := Nat.mod_lt imm (by decide : 0 < 256)
  have hrem64 := Nat.mod_lt (imm % 256) (by decide : 0 < 64)
  have h24 : (2 : Nat) ^ 24 = 16777216 := by decide
  have h25 : (2 : Nat) ^ 25 = 33554432 := by decide
  have h19 : (2 : Nat) ^ 19 = 524288 := by decide
  have h32 : (2 : Nat) ^ 32 = 4294967296 := by decide
  rw [h24, h25, h19, h32]
  omega

theorem loongvFp64Imm_lt (imm : Nat) : fp64Imm imm < 2 ^ 64 := by
  unfold fp64Imm fp64Inner
  dsimp only
  have hb : ∀ (x k v : Nat), maskBitVal x k v ≤ v := by
    intro x k v
    unfold maskBitVal
    by_cases h : bitAt x k = 1
    · rw [ite_eq_left h]
      exact Nat.le_refl _
    · rw [ite_eq_right h]
      omega
  have h7 := hb (imm % 256) 7 128
  have h6 := hb (imm % 256) 6 64
  have h6one := hb (imm % 256) 6 1
  have hrem64 := Nat.mod_lt (imm % 256) (by decide : 0 < 64)
  have h24 : (2 : Nat) ^ 24 = 16777216 := by decide
  have h22 : (2 : Nat) ^ 22 = 4194304 := by decide
  have h16 : (2 : Nat) ^ 16 = 65536 := by decide
  have h32 : (2 : Nat) ^ 32 = 4294967296 := by decide
  rw [h24, h22, h16, h32]
  have hbound : maskBitVal (imm % 256) 7 128 * 16777216 +
      (64 - maskBitVal (imm % 256) 6 64) * 16777216 +
      maskBitVal (imm % 256) 6 1 * 255 * 4194304 +
      (imm % 256 % 64) * 65536 < 4294967296 := by omega
  have hmul : (maskBitVal (imm % 256) 7 128 * 16777216 +
      (64 - maskBitVal (imm % 256) 6 64) * 16777216 +
      maskBitVal (imm % 256) 6 1 * 255 * 4194304 +
      (imm % 256 % 64) * 65536) * 4294967296 <
      4294967296 * 4294967296 :=
    Nat.mul_lt_mul_of_pos_right hbound (by decide)
  have hp : (4294967296 : Nat) * 4294967296 = 2 ^ 64 := by decide
  rw [hp] at hmul
  exact hmul

-- Repetition helpers for `loongv_repeat_low` / `_u16` / `_u32`.
def repeatBase (base b : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => b % base + base * repeatBase base b n

def repeatLow (pat bits : Nat) : Nat := repeatBase 256 pat (bits / 8)
def repeatU16 (pat bits : Nat) : Nat := repeatBase 65536 pat (bits / 16)
def repeatU32 (pat bits : Nat) : Nat := repeatBase (2 ^ 32) pat (bits / 32)

-- `loongv_expand_u8` closed form: bit k of the low byte becomes byte 0xff.
def expandU8Aux (v : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 =>
      (if bitAt v n = 1 then 255 * 2 ^ (8 * n) else 0) + expandU8Aux v n

def expandU8 (v : Nat) : Nat := expandU8Aux (v % 256) 8

-- 10-bit signed immediate as a 64-bit two's-complement pattern.
def sext10 (v : Nat) : Nat :=
  let x := v % 1024
  if bitAt x 9 = 1 then x + (2 ^ 64 - 1024) else x

def vldiLow (imm : Nat) : Nat :=
  let imm8 := imm % 256
  let imm10 := imm % 1024
  if (imm / 1024) % 4 = 0 then repeatLow imm8 64
  else if (imm / 1024) % 4 = 1 then repeatU16 imm10 64
  else if (imm / 1024) % 4 = 2 then repeatU32 imm10 64
  else sext10 imm10

def vldiHigh (imm : Nat) : Nat :=
  let imm8 := imm % 256
  let sel := (imm / 256) % 16
  if sel ≤ 3 then repeatU32 ((imm8 * 2 ^ (8 * sel)) % 2 ^ 32) 64
  else if sel ≤ 5 then repeatU16 ((imm8 * 2 ^ (8 * (sel % 2))) % 2 ^ 16) 64
  else if sel = 6 then repeatU32 ((imm8 * 256 + 255) % 2 ^ 32) 64
  else if sel = 7 then repeatU32 ((imm8 * 65536 + 65535) % 2 ^ 32) 64
  else if sel = 8 then repeatLow imm8 64
  else if sel = 9 then expandU8 imm8
  else if sel = 10 then repeatU32 (fp32Imm imm) 64
  else if sel = 11 then fp32Imm imm % 2 ^ 32
  else if sel = 12 then fp64Imm imm
  else 0

def vldiLimb (imm : Nat) : Nat :=
  if bitAt imm 12 = 0 then vldiLow imm else vldiHigh imm

theorem loongvVldiLimb_lt (imm : Nat) : vldiLimb imm < 2 ^ 64 := by
  have repeat_lt : ∀ (base b n : Nat), 2 ≤ base →
      repeatBase base b n < base ^ n := by
    intro base b n hbase
    induction n with
    | zero =>
        unfold repeatBase
        rw [Nat.pow_zero]
        omega
    | succ n ih =>
        unfold repeatBase
        have hbmod : b % base < base := Nat.mod_lt b (by omega)
        have hpow : base ^ (n + 1) = base ^ n * base := Nat.pow_succ base n
        have hle : repeatBase base b n + 1 ≤ base ^ n := Nat.succ_le_of_lt ih
        have hmul := Nat.mul_le_mul_left base hle
        rw [Nat.mul_add, Nat.mul_one] at hmul
        rw [hpow, Nat.mul_comm (base ^ n) base]
        omega
  have hLow : ∀ pat : Nat, repeatLow pat 64 < 2 ^ 64 := by
    intro pat
    unfold repeatLow
    have h := repeat_lt 256 pat 8 (by decide)
    have hp : (256 : Nat) ^ 8 = 2 ^ 64 := by decide
    rwa [hp] at h
  have hU16 : ∀ pat : Nat, repeatU16 pat 64 < 2 ^ 64 := by
    intro pat
    unfold repeatU16
    have h := repeat_lt 65536 pat 4 (by decide)
    have hp : (65536 : Nat) ^ 4 = 2 ^ 64 := by decide
    rwa [hp] at h
  have hU32 : ∀ pat : Nat, repeatU32 pat 64 < 2 ^ 64 := by
    intro pat
    unfold repeatU32
    have h := repeat_lt (2 ^ 32) pat 2 (by decide)
    have hp : ((2 ^ 32 : Nat)) ^ 2 = 2 ^ 64 := by decide
    rwa [hp] at h
  have hExp : ∀ v : Nat, expandU8 v < 2 ^ 64 := by
    intro v
    have hbound : ∀ (n x : Nat), expandU8Aux x n ≤ 2 ^ (8 * n) - 1 := by
      intro n
      induction n with
      | zero =>
          intro x
          unfold expandU8Aux
          omega
      | succ n ih =>
          intro x
          unfold expandU8Aux
          have hterm : (if bitAt x n = 1 then 255 * 2 ^ (8 * n) else 0)
              ≤ 255 * 2 ^ (8 * n) := by
            by_cases h : bitAt x n = 1
            · rw [ite_eq_left h]
              exact Nat.le_refl _
            · rw [ite_eq_right h]
              omega
          have hrec := ih x
          have hpow : 2 ^ (8 * (n + 1)) = 256 * 2 ^ (8 * n) := by
            have hExp : 8 * (n + 1) = 8 * n + 8 := by omega
            rw [hExp, Nat.pow_add]
            have h8 : (2 : Nat) ^ 8 = 256 := by decide
            rw [h8, Nat.mul_comm]
          have hpos := Nat.two_pow_pos (8 * n)
          rw [hpow]
          omega
    unfold expandU8
    have h := hbound 8 (v % 256)
    have hpow : 2 ^ (8 * 8) = 2 ^ 64 := by decide
    rw [hpow] at h
    omega
  have hSext : ∀ v : Nat, sext10 v < 2 ^ 64 := by
    intro v
    unfold sext10
    dsimp only
    have hx := Nat.mod_lt v (by decide : 0 < 1024)
    have hbig : (1024 : Nat) ≤ 2 ^ 64 := by decide
    by_cases h : bitAt (v % 1024) 9 = 1
    · rw [ite_eq_left h]
      omega
    · rw [ite_eq_right h]
      omega
  have hFp32mod : ∀ imm : Nat, fp32Imm imm % 2 ^ 32 < 2 ^ 64 := by
    intro imm
    have hmod := Nat.mod_lt (fp32Imm imm) (Nat.two_pow_pos 32)
    have hlt : (2 : Nat) ^ 32 < 2 ^ 64 := by decide
    exact Nat.lt_trans hmod hlt
  have hFp32lt : ∀ imm : Nat, fp32Imm imm < 2 ^ 64 := by
    intro imm
    exact Nat.lt_trans (loongvFp32Imm_lt imm) (by decide : (2 : Nat) ^ 32 < 2 ^ 64)
  have iteLt : ∀ (P : Prop) [Decidable P] (t e : Nat),
      t < 2 ^ 64 → e < 2 ^ 64 → (if P then t else e) < 2 ^ 64 := by
    intro P _ t e ht he
    by_cases h : P
    · rw [ite_eq_left h]
      exact ht
    · rw [ite_eq_right h]
      exact he
  have hLowBranch : vldiLow imm < 2 ^ 64 := by
    unfold vldiLow
    dsimp only
    apply iteLt
    · exact hLow _
    · apply iteLt
      · exact hU16 _
      · apply iteLt
        · exact hU32 _
        · exact hSext _
  have hHighBranch : vldiHigh imm < 2 ^ 64 := by
    unfold vldiHigh
    dsimp only
    apply iteLt
    · exact hU32 _
    · apply iteLt
      · exact hU16 _
      · apply iteLt
        · exact hU32 _
        · apply iteLt
          · exact hU32 _
          · apply iteLt
            · exact hLow _
            · apply iteLt
              · exact hExp _
              · apply iteLt
                · exact hU32 _
                · apply iteLt
                  · exact hFp32mod imm
                  · apply iteLt
                    · exact loongvFp64Imm_lt imm
                    · exact Nat.two_pow_pos 64
  unfold vldiLimb
  apply iteLt
  · exact hLowBranch
  · exact hHighBranch

def vldi (imm vecbits : Nat) : List Nat :=
  (List.range (vecbits / 8)).map
    (fun k => (vldiLimb imm / 2 ^ (8 * (k % 8))) % 256)

theorem loongvVldi_invariants (imm vecbits : Nat) :
    (vldi imm vecbits).length = vecbits / 8 ∧
      ∀ b ∈ vldi imm vecbits, b < 256 := by
  constructor
  · unfold vldi
    rw [List.length_map, List.length_range]
  · intro b hb
    unfold vldi at hb
    rw [List.mem_map] at hb
    rcases hb with ⟨k, _, rfl⟩
    exact Nat.mod_lt _ (by decide : 0 < 256)
-- ===========================================================================
-- 5. loongv.x: integer lane opcode dispatch engines
-- ===========================================================================

/-- Wrap an arbitrary-precision signed value as a low-`w`-bit Nat pattern. -/
def intBits (v : Int) (w : Nat) : Nat := (v % (2 ^ w : Int)).toNat

inductive BinOp where
  | opAdd | opSub | opMul | opDiv | opMod | opMax | opMin | opAvg | opAvgr
  | opAbsd | opAdda | opMuh | opSigncov | opSadd | opSsub | opSeq
  | opSlt | opSle | opBitclr | opBitset | opBitrev | opAnd | opOr | opXor
  | opAndn | opOrn | opNor | opNop

/-- Dispatch table for `LOONGV_BIN_*` opcode values (1..27). -/
def binOpOf : Nat → BinOp
  | 1 => .opAdd
  | 2 => .opSub
  | 3 => .opMul
  | 4 => .opDiv
  | 5 => .opMod
  | 6 => .opMax
  | 7 => .opMin
  | 8 => .opAvg
  | 9 => .opAvgr
  | 10 => .opAbsd
  | 11 => .opAdda
  | 12 => .opMuh
  | 13 => .opSigncov
  | 14 => .opSadd
  | 15 => .opSsub
  | 16 => .opSeq
  | 17 => .opSlt
  | 18 => .opSle
  | 19 => .opBitclr
  | 20 => .opBitset
  | 21 => .opBitrev
  | 22 => .opAnd
  | 23 => .opOr
  | 24 => .opXor
  | 25 => .opAndn
  | 26 => .opOrn
  | 27 => .opNor
  | _ => .opNop

/-- Per-lane evaluator for `loongv_i_bin` (outer `arch.ux(r,w)` applied by caller). -/
def binLane (op : BinOp) (av bv w : Nat) (sg : Bool) : Nat :=
  match op with
  | .opAdd => uaddW av bv w
  | .opSub => usubW av bv w
  | .opMul => umulW av bv w
  | .opDiv =>
      if sg then
        if sxW bv w = 0 then 0
        else intBits (sxW av w / sxW bv w) w
      else if uxW bv w = 0 then 0 else uxW av w / uxW bv w
  | .opMod =>
      if sg then
        if sxW bv w = 0 then 0
        else intBits (sxW av w % sxW bv w) w
      else if uxW bv w = 0 then 0 else uxW av w % uxW bv w
  | .opMax =>
      if sg then
        if sxW av w ≥ sxW bv w then uxW av w else uxW bv w
      else if uxW av w ≥ uxW bv w then uxW av w else uxW bv w
  | .opMin =>
      if sg then
        if sxW av w ≤ sxW bv w then uxW av w else uxW bv w
      else if uxW av w ≤ uxW bv w then uxW av w else uxW bv w
  | .opAvg =>
      (uxW av w / 2 + uxW bv w / 2 + ((uxW av w &&& uxW bv w) &&& 1)) % 2 ^ w
  | .opAvgr =>
      (uxW av w / 2 + uxW bv w / 2 + ((uxW av w ||| uxW bv w) &&& 1)) % 2 ^ w
  | .opAbsd =>
      if sg then
        (if sxW av w - sxW bv w < 0 then intBits (-(sxW av w - sxW bv w)) w
         else intBits (sxW av w - sxW bv w) w)
      else if uxW av w < uxW bv w then uxW bv w - uxW av w
      else uxW av w - uxW bv w
  | .opAdda =>
      uaddW (intBits (absS (sxW av w)) w) (intBits (absS (sxW bv w)) w) w
  | .opMuh =>
      if sg then intBits ((sxW av w * sxW bv w) / ((2 ^ w : Nat) : Int)) w
      else uxW (uxW av w * uxW bv w / 2 ^ w) w
  | .opSigncov =>
      if sxW av w = 0 then 0
      else if sxW av w > 0 then uxW bv w
      else usubW 0 (uxW bv w) w
  | .opSadd =>
      if sg then
        let s := sxW av w + sxW bv w
        let hi := ((2 ^ (w - 1) : Nat) : Int) - 1
        let lo := -((2 ^ (w - 1) : Nat) : Int)
        intBits (if s > hi then hi else if s < lo then lo else s) w
      else satAddU av bv w
  | .opSsub =>
      if sg then
        let s := sxW av w - sxW bv w
        let hi := ((2 ^ (w - 1) : Nat) : Int) - 1
        let lo := -((2 ^ (w - 1) : Nat) : Int)
        intBits (if s > hi then hi else if s < lo then lo else s) w
      else satSubU av bv w
  | .opSeq => if uxW av w = uxW bv w then maskW w else 0
  | .opSlt =>
      if sg then (if sxW av w < sxW bv w then maskW w else 0)
      else (if uxW av w < uxW bv w then maskW w else 0)
  | .opSle =>
      if sg then (if sxW av w ≤ sxW bv w then maskW w else 0)
      else (if uxW av w ≤ uxW bv w then maskW w else 0)
  | .opBitclr =>
      let m := ushlW 1 (uxW bv w &&& (w - 1)) w
      uxW av w &&& (m ^^^ maskW w)
  | .opBitset =>
      let m := ushlW 1 (uxW bv w &&& (w - 1)) w
      uxW av w ||| m
  | .opBitrev =>
      let m := ushlW 1 (uxW bv w &&& (w - 1)) w
      uxW av w ^^^ m
  | .opAnd => uxW av w &&& uxW bv w
  | .opOr => uxW av w ||| uxW bv w
  | .opXor => uxW av w ^^^ uxW bv w
  | .opAndn => (uxW av w ^^^ maskW w) &&& uxW bv w
  | .opOrn => uxW av w ||| (uxW bv w ^^^ maskW w)
  | .opNor => maskW w ^^^ (uxW av w ||| uxW bv w)
  | .opNop => 0

def iBin (a b : List Nat) (op w : Nat) (sg : Bool) : List Nat :=
  zipMap (fun x y => uxW (binLane (binOpOf op) x y w sg) w) a b

theorem iBin_invariants (a b : List Nat) (op w : Nat) (sg : Bool) :
    (iBin a b op w sg).length = min a.length b.length ∧
      ∀ z ∈ iBin a b op w sg, z < 2 ^ w := by
  constructor
  · unfold iBin
    exact zipMap_length _ a b
  · unfold iBin
    apply zipMap_elem_lt
    intro x y
    exact Nat.mod_lt _ (Nat.two_pow_pos w)

theorem iBin_xor_self (a : List Nat) (w : Nat) (sg : Bool) :
    iBin a a 24 w sg = List.replicate a.length 0 := by
  unfold iBin
  apply zipMap_self_const
  intro x
  have hop : binOpOf 24 = BinOp.opXor := rfl
  rw [hop]
  change uxW (uxW x w ^^^ uxW x w) w = 0
  rw [Nat.xor_self]
  unfold uxW
  rw [Nat.zero_mod]

theorem iBin_seq_self (a : List Nat) (w : Nat) (sg : Bool) :
    iBin a a 16 w sg = List.replicate a.length (maskW w) := by
  unfold iBin
  apply zipMap_self_const
  intro x
  have hop : binOpOf 16 = BinOp.opSeq := rfl
  rw [hop]
  change uxW (if uxW x w = uxW x w then maskW w else 0) w = maskW w
  rw [ite_eq_left rfl]
  unfold uxW maskW
  apply Nat.mod_eq_of_lt
  have := Nat.two_pow_pos w
  omega

def immScalar (imm w : Nat) (sg : Bool) : Nat :=
  if sg then intBits (sxW imm 5) w else uxW (uxW imm 5) w

def immLane (op av imm w : Nat) (sg : Bool) : Nat :=
  if op = 1 then uaddW av (immScalar imm w sg) w
  else if op = 2 then usubW av (immScalar imm w sg) w
  else if op = 3 then
    if sg then (if sxW av w ≥ sxW imm 5 then uxW av w else immScalar imm w sg)
    else (if uxW av w ≥ immScalar imm w sg then uxW av w else immScalar imm w sg)
  else if op = 4 then
    if sg then (if sxW av w ≤ sxW imm 5 then uxW av w else immScalar imm w sg)
    else (if uxW av w ≤ immScalar imm w sg then uxW av w else immScalar imm w sg)
  else if op = 5 then
    (if uxW av w = immScalar imm w sg then maskW w else 0)
  else if op = 6 then
    (if (if sg then sxW av w < sxW imm 5 else uxW av w < immScalar imm w sg)
      then maskW w else 0)
  else if op = 7 then
    (if (if sg then sxW av w ≤ sxW imm 5 else uxW av w ≤ immScalar imm w sg)
      then maskW w else 0)
  else if op = 8 then
    uxW av w &&& (ushlW 1 (imm &&& (w - 1)) w ^^^ maskW w)
  else if op = 9 then
    uxW av w ||| ushlW 1 (imm &&& (w - 1)) w
  else if op = 10 then
    uxW av w ^^^ ushlW 1 (imm &&& (w - 1)) w
  else if op = 11 then
    if sg then
      (if sxW av w > ((2 ^ imm : Nat) : Int) - 1 then
          intBits (((2 ^ imm : Nat) : Int) - 1) w
       else if sxW av w < -((2 ^ imm : Nat) : Int) then
          intBits (-((2 ^ imm : Nat) : Int)) w
       else uxW av w)
    else
      (if uxW av w > 2 ^ (imm + 1) - 1 then 2 ^ (imm + 1) - 1 else uxW av w)
  else if op = 12 then uxW av 8 &&& uxW imm 8
  else if op = 13 then uxW av 8 ||| uxW imm 8
  else if op = 14 then uxW av 8 ^^^ uxW imm 8
  else if op = 15 then 255 ^^^ (uxW av 8 ||| uxW imm 8)
  else 0

def iImm (a : List Nat) (imm op w : Nat) (sg : Bool) : List Nat :=
  a.map (fun av => uxW (immLane op av imm w sg) w)

theorem iImm_invariants (a : List Nat) (imm op w : Nat) (sg : Bool) :
    (iImm a imm op w sg).length = a.length ∧
      ∀ z ∈ iImm a imm op w sg, z < 2 ^ w := by
  constructor
  · unfold iImm
    rw [List.length_map]
  · unfold iImm
    apply mapUX_elem_lt

def unLane (op av w : Nat) (_sg : Bool) : Nat :=
  if op = 1 then usubW 0 av w
  else if op = 2 then cloLane av w
  else if op = 3 then clzLane av w
  else if op = 4 then pcntLane av w
  else 0

def iUn (a : List Nat) (op w : Nat) (sg : Bool) : List Nat :=
  a.map (fun av => uxW (unLane op av w sg) w)

theorem iUn_invariants (a : List Nat) (op w : Nat) (sg : Bool) :
    (iUn a op w sg).length = a.length ∧
      ∀ z ∈ iUn a op w sg, z < 2 ^ w := by
  constructor
  · unfold iUn
    rw [List.length_map]
  · unfold iUn
    apply mapUX_elem_lt

theorem iUn_clz (a : List Nat) (w : Nat) (sg : Bool) :
    iUn a 3 w sg = a.map (fun av => uxW (clzLane av w) w) := by
  unfold iUn
  have hfun : (fun av => uxW (unLane 3 av w sg) w) =
      (fun av => uxW (clzLane av w) w) := by
    funext av
    have h : unLane 3 av w sg = clzLane av w := by
      unfold unLane
      rw [ite_eq_right (by decide : ¬ (3 : Nat) = 1)]
      rw [ite_eq_right (by decide : ¬ (3 : Nat) = 2)]
      rw [ite_eq_left rfl]
    rw [h]
  rw [hfun]

def rotrW (v s w : Nat) : Nat :=
  if w = 0 then 0
  else
    let s2 := s % w
    ((uxW v w / 2 ^ s2) + (uxW v w % 2 ^ s2) * 2 ^ (w - s2)) % 2 ^ w

def shiftRoundW (sg : Bool) (x s w : Nat) : Nat :=
  if s = 0 then uxW x w
  else if sg then
    intBits (((sxW x w) + ((2 ^ (s - 1) : Nat) : Int)) /
      ((2 ^ s : Nat) : Int)) w
  else (uxW x w + 2 ^ (s - 1)) / 2 ^ s % 2 ^ w

def shiftLane (op av cnt w : Nat) (_sg : Bool) : Nat :=
  if op = 1 then ushlW av cnt w
  else if op = 2 then ushrW av cnt w
  else if op = 3 then intBits (sxW av w / ((2 ^ cnt : Nat) : Int)) w
  else if op = 4 then rotrW av cnt w
  else if op = 5 then shiftRoundW true av cnt w
  else if op = 6 then shiftRoundW false av cnt w
  else 0

def shiftCount (b : List Nat) (isImm : Bool) (imm i w : Nat) : Nat :=
  (uxW (if isImm then imm else nthNat b i 0) w) &&& (w - 1)

def iShiftAux (b : List Nat) (isImm : Bool) (imm op w : Nat) (sg : Bool) :
    Nat → List Nat → List Nat
  | _, [] => []
  | i, av :: rest =>
      uxW (shiftLane op av (shiftCount b isImm imm i w) w sg) w ::
        iShiftAux b isImm imm op w sg (i + 1) rest

def iShift (a b : List Nat) (isImm : Bool) (imm op w : Nat)
    (sg : Bool) : List Nat :=
  iShiftAux b isImm imm op w sg 0 a

theorem iShift_invariants (a b : List Nat) (isImm : Bool) (imm op w : Nat)
    (sg : Bool) :
    (iShift a b isImm imm op w sg).length = a.length ∧
      ∀ z ∈ iShift a b isImm imm op w sg, z < 2 ^ w := by
  unfold iShift
  have h : ∀ (l : List Nat) (i : Nat),
      (iShiftAux b isImm imm op w sg i l).length = l.length ∧
        ∀ z ∈ iShiftAux b isImm imm op w sg i l, z < 2 ^ w := by
    intro l
    induction l with
    | nil =>
        intro i
        constructor
        · rfl
        · intro z hz
          change z ∈ ([] : List Nat) at hz
          cases hz
    | cons av rest ih =>
        intro i
        unfold iShiftAux
        constructor
        · show (iShiftAux b isImm imm op w sg (i + 1) rest).length + 1 =
            rest.length + 1
          rw [(ih (i + 1)).1]
        · intro z hz
          rw [List.mem_cons] at hz
          rcases hz with rfl | hz
          · exact Nat.mod_lt _ (Nat.two_pow_pos w)
          · exact (ih (i + 1)).2 z hz
  exact h a 0

theorem iShift_imm_ignores_b (a b b' : List Nat) (imm op w : Nat)
    (sg : Bool) :
    iShift a b true imm op w sg = iShift a b' true imm op w sg := by
  unfold iShift
  have hsc : ∀ (i : Nat), shiftCount b true imm i w = shiftCount b' true imm i w := by
    intro i
    unfold shiftCount
    rfl
  have h : ∀ (l : List Nat) (i : Nat),
      iShiftAux b true imm op w sg i l = iShiftAux b' true imm op w sg i l := by
    intro l
    induction l with
    | nil => intro i; rfl
    | cons av rest ih =>
        intro i
        unfold iShiftAux
        rw [hsc i, ih (i + 1)]
  exact h a 0
end XDesign.Stdlib.ArchMoreC
