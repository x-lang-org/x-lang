/-
  XDesign.Stdlib.ArchMore
  -----------------------
  Additional Lean 4 contract models (core/Init only, no Mathlib) for pure
  function families in five large architecture capability modules that were
  not modelled (or only covered by isolated helpers) in `StdlibExtMop`:

  * `stdlib/ext/arch/aarch64.x`  — SVE predicate construction / predicate
    algebra (`while_lt/le/gt/ge`, `ptest`, `cntp`, `pand/por/pnot/pnand/pnor`),
    bitfield helpers (`bdep`, `bext`), element truncation (`extb/exth/extw`),
    little-endian byte-lane packing (`xlane_from_bytes`, `xbytes_i`).
  * `stdlib/ext/arch/armv.x`     — lane creation (`create_i`), DSP byte-vector
    helpers (`dsp_usub8`, `dsp_usad8`), saturating scalar DSP conversion
    (`dsp_ssat`).
  * `stdlib/ext/arch/powerpc.x`  — big-endian lane/byte encoding
    (`bytes`, `from_bytes`), lane width selection, aggregate compare
    (`all_cmp`, `any_cmp`).
  * `stdlib/ext/arch/powerpc64.x`— the corresponding 64-bit module helpers
    (`bytes`, `from_bytes`, `width/cmp_lane`, `all_cmp`).
  * `stdlib/ext/arch/s390x.x`    — 128-bit byte-lane add/sub/carry/borrow,
    element-index compare (`cmp_idx`), lane width table, byte-16 encode/decode.

  Conventions
  * Lane bit patterns are `Nat` low-bit values (modelled with `uxN`); signed
    interpretations use `Int` via `sxN`.  X `integer` is treated as an
    unbounded mathematical integer for index/compare arithmetic, and bit
    operations are low-`w`-bit modular operations.
  * Vectors are `List Nat` / `List Bool`; lanes are traversed in order and
    binary lane operations stop at `min` length, matching the source `while`
    loops (`List.zip`/recursive structural models).
  * Loops over a fixed lane count or byte count are modelled as structural
    recursion or `List.range` maps; no `List.set`, no `split_ifs`, no `sorry`,
    no `admit`, no custom axioms and no `native_decide`.
  * X's `Result`/panic paths (index out of range) are abstracted with `getD`
    defaults only where the source would read out of bounds; theorems about
    canonical-length inputs do not depend on that default.

  See `formal/ProofLedgerArchMore.md`.
-/

import Init

namespace XDesign.Stdlib.ArchMore

-- ===========================================================================
-- 0. Shared low-bit / list helpers
-- ===========================================================================

/-- `bits.mask(w)`: all-ones low `w`-bit pattern. -/
def maskN (w : Nat) : Nat := 2 ^ w - 1

/-- Unsigned low-`w`-bit truncation (`arch.ux`). -/
def uxN (v w : Nat) : Nat := v % 2 ^ w

/-- Signed two's-complement interpretation of the low `w` bits (`arch.sx`). -/
def sxN (v w : Nat) : Int :=
  if w = 0 then 0
  else if v % 2 ^ w < 2 ^ (w - 1) then ((v % 2 ^ w : Nat) : Int)
  else ((v % 2 ^ w : Nat) : Int) - ((2 ^ w : Nat) : Int)

/-- Saturating signed conversion to a `w`-bit pattern (`arch.sat_s`). -/
def satSN (v : Int) (w : Nat) : Nat :=
  if w = 0 then 0
  else if v > ((2 ^ (w - 1) : Nat) : Int) - 1 then 2 ^ (w - 1) - 1
  else if v < -(((2 ^ (w - 1) : Nat) : Int)) then 2 ^ (w - 1)
  else (v.emod ((2 ^ w : Nat) : Int)).toNat

/-- Saturating unsigned conversion to a `w`-bit pattern (`arch.sat_u`). -/
def satUN (v : Int) (w : Nat) : Nat :=
  if v < 0 then 0
  else if v > ((2 ^ w : Nat) : Int) - 1 then 2 ^ w - 1
  else v.toNat

theorem maskN_lt (w : Nat) : maskN w < 2 ^ w := by
  unfold maskN
  have h : 0 < 2 ^ w := Nat.two_pow_pos w
  omega

theorem uxN_lt (v w : Nat) : uxN v w < 2 ^ w := by
  unfold uxN
  exact Nat.mod_lt v (Nat.two_pow_pos w)

theorem uxN_of_lt (v w : Nat) (h : v < 2 ^ w) : uxN v w = v := by
  unfold uxN
  exact Nat.mod_eq_of_lt h

theorem satSN_lt (v : Int) (w : Nat) (hw : 1 ≤ w) : satSN v w < 2 ^ w := by
  unfold satSN
  have hw0 : w ≠ 0 := by omega
  rw [ite_eq_right hw0]
  have hpow : 2 ^ w = 2 ^ (w - 1) * 2 := by
    calc
      2 ^ w = 2 ^ ((w - 1) + 1) := by
        congr 1
        omega
      _ = 2 ^ (w - 1) * 2 := Nat.pow_succ 2 (w - 1)
  have hpos := Nat.two_pow_pos (w - 1)
  have hlt : 2 ^ (w - 1) < 2 ^ w := by
    rw [hpow, Nat.mul_two]
    omega
  by_cases hhi : v > ((2 ^ (w - 1) : Nat) : Int) - 1
  · rw [ite_eq_left hhi]
    omega
  · rw [ite_eq_right hhi]
    by_cases hlo : v < -(((2 ^ (w - 1) : Nat) : Int))
    · rw [ite_eq_left hlo]
      exact hlt
    · rw [ite_eq_right hlo]
      have hmod : v.emod ((2 ^ w : Nat) : Int) < ((2 ^ w : Nat) : Int) :=
        Int.emod_lt_of_pos v (by exact_mod_cast Nat.two_pow_pos w)
      have hposInt : ((2 ^ w : Nat) : Int) ≠ 0 := by
        have hp := Nat.two_pow_pos w
        omega
      have hnonneg : 0 ≤ v.emod ((2 ^ w : Nat) : Int) := Int.emod_nonneg v hposInt
      exact (Int.toNat_lt hnonneg).mpr hmod

theorem satUN_lt (v : Int) (w : Nat) : satUN v w < 2 ^ w := by
  unfold satUN
  by_cases hlt : v < 0
  · rw [ite_eq_left hlt]
    exact Nat.two_pow_pos w
  · rw [ite_eq_right hlt]
    by_cases hgt : v > ((2 ^ w : Nat) : Int) - 1
    · rw [ite_eq_left hgt]
      have h : 0 < 2 ^ w := Nat.two_pow_pos w
      omega
    · rw [ite_eq_right hgt]
      have h0 : 0 ≤ v := by omega
      have hle : v < ((2 ^ w : Nat) : Int) := by omega
      exact (Int.toNat_lt h0).mpr hle

-- ===========================================================================
-- 1. aarch64.x — SVE predicates, bitfields, truncation, byte lanes
-- ===========================================================================

/-- Bit `k` of a natural number (`(x >> k) & 1` in the source). -/
def bitAt (x k : Nat) : Nat := (x / 2 ^ k) % 2

/-- Unsigned 64-bit logical right shift used by the source `arch.ushr` calls. -/
def ushr64 (v s : Nat) : Nat :=
  if s = 0 then uxN v 64
  else if s ≥ 64 then 0
  else uxN v 64 / 2 ^ s

-- ---- while_* predicate construction ---------------------------------------

def a64WhileLt (lo hi : Int) (lanes : Nat) : List Bool :=
  (List.range lanes).map (fun i => decide (lo + (Int.ofNat i) < hi))

def a64WhileLe (lo hi : Int) (lanes : Nat) : List Bool :=
  (List.range lanes).map (fun i => decide (lo + (Int.ofNat i) ≤ hi))

def a64WhileGt (lo hi : Int) (lanes : Nat) : List Bool :=
  (List.range lanes).map (fun i => decide (lo + (Int.ofNat i) > hi))

def a64WhileGe (lo hi : Int) (lanes : Nat) : List Bool :=
  (List.range lanes).map (fun i => decide (lo + (Int.ofNat i) ≥ hi))

theorem a64WhileLt_length (lo hi : Int) (lanes : Nat) :
    (a64WhileLt lo hi lanes).length = lanes := by
  simp [a64WhileLt]

theorem a64WhileGe_eq_map_not_lt (lo hi : Int) (lanes : Nat) :
    a64WhileGe lo hi lanes = (a64WhileLt lo hi lanes).map (fun b => !b) := by
  unfold a64WhileGe a64WhileLt
  rw [List.map_map]
  apply List.map_congr_left
  intro i _
  simp only [Function.comp]
  by_cases h : lo + (Int.ofNat i) < hi
  · have hge : ¬ (hi ≤ lo + (Int.ofNat i)) := by omega
    have hdt : decide (lo + (Int.ofNat i) < hi) = true := decide_eq_true h
    have hdf : decide (hi ≤ lo + (Int.ofNat i)) = false := decide_eq_false hge
    rw [hdt, hdf]
    rfl
  · have hge : hi ≤ lo + (Int.ofNat i) := by omega
    have hdt : decide (lo + (Int.ofNat i) < hi) = false := decide_eq_false h
    have hdf : decide (hi ≤ lo + (Int.ofNat i)) = true := decide_eq_true hge
    rw [hdt, hdf]
    rfl

theorem a64WhileLe_eq_map_not_gt (lo hi : Int) (lanes : Nat) :
    a64WhileLe lo hi lanes = (a64WhileGt lo hi lanes).map (fun b => !b) := by
  unfold a64WhileLe a64WhileGt
  rw [List.map_map]
  apply List.map_congr_left
  intro i _
  simp only [Function.comp]
  by_cases h : lo + (Int.ofNat i) > hi
  · have hle : ¬ (lo + (Int.ofNat i) ≤ hi) := by omega
    have hdt : decide (lo + (Int.ofNat i) > hi) = true := decide_eq_true h
    have hdf : decide (lo + (Int.ofNat i) ≤ hi) = false := decide_eq_false hle
    rw [hdt, hdf]
    rfl
  · have hle : lo + (Int.ofNat i) ≤ hi := by omega
    have hdt : decide (lo + (Int.ofNat i) > hi) = false := decide_eq_false h
    have hdf : decide (lo + (Int.ofNat i) ≤ hi) = true := decide_eq_true hle
    rw [hdt, hdf]
    rfl

-- ---- SVE predicate algebra -------------------------------------------------

def a64Pnot : List Bool → List Bool
  | [] => []
  | b :: bs => (!b) :: a64Pnot bs

def a64Pand : List Bool → List Bool → List Bool
  | x :: xs, y :: ys => (x && y) :: a64Pand xs ys
  | _, _ => []

def a64Por : List Bool → List Bool → List Bool
  | x :: xs, y :: ys => (x || y) :: a64Por xs ys
  | _, _ => []

def a64Pnand : List Bool → List Bool → List Bool
  | x :: xs, y :: ys => (!(x && y)) :: a64Pnand xs ys
  | _, _ => []

def a64Pnor : List Bool → List Bool → List Bool
  | x :: xs, y :: ys => (!(x || y)) :: a64Pnor xs ys
  | _, _ => []

/-- `aarch64_ptest`; the source's `want_any` argument is never read (always any). -/
def a64PtestAux : List Bool → Bool
  | [] => false
  | b :: bs => if b then true else a64PtestAux bs

def a64Ptest (p : List Bool) (_wantAny : Bool) : Bool := a64PtestAux p

def a64Cntp : List Bool → Nat
  | [] => 0
  | b :: bs => (if b then 1 else 0) + a64Cntp bs

theorem a64Ptest_eq_cntp_ne_zero (p : List Bool) (want : Bool) :
    a64Ptest p want = decide (a64Cntp p ≠ 0) := by
  unfold a64Ptest
  induction p with
  | nil => rfl
  | cons b bs ih =>
      cases b with
      | false =>
          simp [a64PtestAux, a64Cntp, ih]
      | true =>
          simp [a64PtestAux, a64Cntp]

theorem a64Cntp_le_length (p : List Bool) : a64Cntp p ≤ p.length := by
  induction p with
  | nil => simp [a64Cntp]
  | cons b bs ih =>
      cases b <;> simp [a64Cntp] <;> omega

theorem a64Pnot_pnot (p : List Bool) : a64Pnot (a64Pnot p) = p := by
  induction p with
  | nil => rfl
  | cons b bs ih => cases b <;> simp [a64Pnot, ih]

theorem a64Pnot_por (a b : List Bool) :
    a64Pnot (a64Por a b) = a64Pand (a64Pnot a) (a64Pnot b) := by
  induction a generalizing b with
  | nil => rfl
  | cons x xs ih =>
      cases b with
      | nil => rfl
      | cons y ys =>
          cases x <;> cases y <;> simp [a64Por, a64Pnot, a64Pand, ih ys]

theorem a64Pnand_pnor_eq (a b : List Bool) :
    a64Pnand a b = a64Pnot (a64Pand a b) ∧
      a64Pnor a b = a64Pnot (a64Por a b) := by
  constructor
  · induction a generalizing b with
    | nil => rfl
    | cons x xs ih =>
        cases b with
        | nil => rfl
        | cons y ys => cases x <;> cases y <;> simp [a64Pnand, a64Pnot, a64Pand, ih ys]
  · induction a generalizing b with
    | nil => rfl
    | cons x xs ih =>
        cases b with
        | nil => rfl
        | cons y ys => cases x <;> cases y <;> simp [a64Pnor, a64Pnot, a64Por, ih ys]

-- ---- element truncation ----------------------------------------------------

def a64Extb (a : List Nat) (w : Nat) : List Nat :=
  a.map (fun x => uxN x w &&& 255)

def a64Exth (a : List Nat) (w : Nat) : List Nat :=
  a.map (fun x => uxN x w &&& 65535)

def a64Extw (a : List Nat) (_w : Nat) : List Nat :=
  a.map (fun x => uxN x 32)

theorem a64Ext_bounds (a : List Nat) (w : Nat) :
    (∀ x ∈ a64Extb a w, x < 256) ∧
      (∀ x ∈ a64Exth a w, x < 65536) ∧
      (∀ x ∈ a64Extw a w, x < 2 ^ 32) := by
  constructor
  · intro x hx
    unfold a64Extb at hx
    rw [List.mem_map] at hx
    rcases hx with ⟨y, _, rfl⟩
    have h := Nat.and_lt_two_pow (uxN y w) (y := 255) (n := 8) (by decide)
    have hpow : (2 : Nat) ^ 8 = 256 := by decide
    rw [hpow] at h
    exact h
  · constructor
    · intro x hx
      unfold a64Exth at hx
      rw [List.mem_map] at hx
      rcases hx with ⟨y, _, rfl⟩
      have h := Nat.and_lt_two_pow (uxN y w) (y := 65535) (n := 16) (by decide)
      have hpow : (2 : Nat) ^ 16 = 65536 := by decide
      rw [hpow] at h
      exact h
    · intro x hx
      unfold a64Extw at hx
      rw [List.mem_map] at hx
      rcases hx with ⟨y, _, rfl⟩
      exact uxN_lt y 32

-- ---- bit deposit / extract (BDEP / BEXT) ----------------------------------

/-- Number of set bits of `mask` in bit positions `< n`. -/
def countBitsBelow (mask : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => countBitsBelow mask n + (if bitAt mask n = 1 then 1 else 0)

theorem a64CountBitsBelow_le (mask n : Nat) : countBitsBelow mask n ≤ n := by
  induction n with
  | zero => simp [countBitsBelow]
  | succ n ih =>
      unfold countBitsBelow
      by_cases h : bitAt mask n = 1
      · rw [ite_eq_left h]
        omega
      · rw [ite_eq_right h]
        omega

/-- Single-lane bit deposit: bits of `src` placed at set-bit positions of `mask`. -/
def a64BdepOne (src mask : Nat) : Nat → Nat
  | 0 => 0
  | w + 1 =>
      let prev := a64BdepOne src mask w
      if bitAt mask w = 1 then
        prev + bitAt src (countBitsBelow mask w) * 2 ^ w
      else prev

/-- Single-lane bit extract: bits of `src` at set-bit positions of `mask`, packed low. -/
def a64BextOne (src mask : Nat) : Nat → Nat
  | 0 => 0
  | w + 1 =>
      let prev := a64BextOne src mask w
      if bitAt mask w = 1 then
        prev + bitAt src w * 2 ^ countBitsBelow mask w
      else prev

theorem a64BdepOne_lt (src mask w : Nat) : a64BdepOne src mask w < 2 ^ w := by
  induction w with
  | zero => simp [a64BdepOne]
  | succ w ih =>
      unfold a64BdepOne
      dsimp only
      have hpos : 0 < 2 ^ w := Nat.two_pow_pos w
      have hpow2 : 2 ^ (w + 1) = 2 ^ w + 2 ^ w := by
        rw [Nat.pow_succ, Nat.mul_two]
      by_cases h : bitAt mask w = 1
      · rw [ite_eq_left h]
        have hb01 : bitAt src (countBitsBelow mask w) = 0 ∨
            bitAt src (countBitsBelow mask w) = 1 := by
          unfold bitAt
          have hlt := Nat.mod_lt (src / 2 ^ countBitsBelow mask w) (by decide : 0 < 2)
          omega
        rcases hb01 with h0 | h1
        · rw [h0, Nat.zero_mul, Nat.add_zero]
          rw [hpow2]
          omega
        · rw [h1, Nat.one_mul]
          rw [hpow2]
          omega
      · rw [ite_eq_right h]
        rw [hpow2]
        omega

theorem a64BextOne_lt_count (src mask w : Nat) :
    a64BextOne src mask w < 2 ^ countBitsBelow mask w := by
  induction w with
  | zero => simp [a64BextOne, countBitsBelow]
  | succ w ih =>
      unfold a64BextOne
      dsimp only
      have hcb : countBitsBelow mask (w + 1) =
          countBitsBelow mask w + (if bitAt mask w = 1 then 1 else 0) := rfl
      rw [hcb]
      have hpow2 : 2 ^ (countBitsBelow mask w + 1) =
          2 ^ countBitsBelow mask w + 2 ^ countBitsBelow mask w := by
        rw [Nat.pow_succ, Nat.mul_two]
      by_cases h : bitAt mask w = 1
      · rw [ite_eq_left h]
        rw [ite_eq_left h]
        have hb01 : bitAt src w = 0 ∨ bitAt src w = 1 := by
          unfold bitAt
          have hlt := Nat.mod_lt (src / 2 ^ w) (by decide : 0 < 2)
          omega
        rcases hb01 with h0 | h1
        · rw [h0, Nat.zero_mul, Nat.add_zero]
          rw [hpow2]
          omega
        · rw [h1, Nat.one_mul]
          rw [hpow2]
          omega
      · rw [ite_eq_right h]
        rw [ite_eq_right h]
        rw [Nat.add_zero]
        exact ih

theorem a64BextOne_lt_pow (src mask w : Nat) : a64BextOne src mask w < 2 ^ w :=
  Nat.lt_of_lt_of_le (a64BextOne_lt_count src mask w)
    (Nat.pow_le_pow_right (by decide) (a64CountBitsBelow_le mask w))

def a64Bdep (a b : List Nat) (w : Nat) : List Nat :=
  (List.zip a b).map (fun p => a64BdepOne p.1 p.2 w)

def a64Bext (a b : List Nat) (w : Nat) : List Nat :=
  (List.zip a b).map (fun p => a64BextOne p.1 p.2 w)

theorem a64Bdep_lt (a b : List Nat) (w x : Nat) (hx : x ∈ a64Bdep a b w) :
    x < 2 ^ w := by
  unfold a64Bdep at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨p, _, rfl⟩
  exact a64BdepOne_lt p.1 p.2 w

theorem a64Bext_lt (a b : List Nat) (w x : Nat) (hx : x ∈ a64Bext a b w) :
    x < 2 ^ w := by
  unfold a64Bext at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨p, _, rfl⟩
  exact a64BextOne_lt_pow p.1 p.2 w

theorem a64Bdep_bext_example :
    a64Bext (a64Bdep [9, 6] [5, 10] 4) [5, 10] 4 = [1, 2] := by decide

-- ---- byte-lane packing -----------------------------------------------------

def a64ByteAt (b : List Nat) (pos : Nat) : Nat :=
  if pos < b.length then uxN (b.getD pos 0) 8 else 0

/-- Little-endian lane assembly from bytes starting at `pos` (`xlane_from_bytes`). -/
def a64XlaneFromBytes (b : List Nat) (pos : Nat) : Nat → Nat
  | 0 => 0
  | nb + 1 => a64XlaneFromBytes b pos nb + a64ByteAt b (pos + nb) * 2 ^ (8 * nb)

theorem a64XlaneFromBytes_lt (b : List Nat) (pos nb : Nat) :
    a64XlaneFromBytes b pos nb < 2 ^ (8 * nb) := by
  induction nb with
  | zero => simp [a64XlaneFromBytes]
  | succ nb ih =>
      unfold a64XlaneFromBytes
      have hbyte : a64ByteAt b (pos + nb) ≤ 255 := by
        unfold a64ByteAt
        by_cases h : pos + nb < b.length
        · rw [ite_eq_left h]
          have hlt := uxN_lt (b.getD (pos + nb) 0) 8
          have hpow : (2 : Nat) ^ 8 = 256 := by decide
          rw [hpow] at hlt
          omega
        · rw [ite_eq_right h]
          omega
      have hpow : 2 ^ (8 * (nb + 1)) = 2 ^ (8 * nb) * 256 := by
        have hexp : 8 * (nb + 1) = 8 * nb + 8 := by omega
        rw [hexp, Nat.pow_add]
      rw [hpow]
      let P := 2 ^ (8 * nb)
      have hbP : a64ByteAt b (pos + nb) * P ≤ 255 * P :=
        Nat.mul_le_mul_right P hbyte
      have hsum : P + 255 * P = 256 * P := by
        calc
          P + 255 * P = 1 * P + 255 * P := by rw [Nat.one_mul]
          _ = (1 + 255) * P := by rw [Nat.add_mul]
          _ = 256 * P := rfl
      have hmul : 256 * P = P * 256 := Nat.mul_comm 256 P
      have hih : a64XlaneFromBytes b pos nb < P := ih
      calc
        a64XlaneFromBytes b pos nb + a64ByteAt b (pos + nb) * P
            < P + a64ByteAt b (pos + nb) * P := Nat.add_lt_add_right hih _
        _ ≤ P + 255 * P := Nat.add_le_add_left hbP P
        _ = 256 * P := hsum
        _ = P * 256 := hmul

theorem a64XlaneFromBytes_example :
    a64XlaneFromBytes [120, 86, 52, 18] 0 4 = 305419896 := by decide

def a64XbytesI (a : List Nat) (w : Nat) : List Nat :=
  a.flatMap (fun x =>
    (List.range (w / 8)).map (fun k => ushr64 x (k * 8) &&& 255))

theorem a64XbytesI_length (a : List Nat) (w : Nat) :
    (a64XbytesI a w).length = a.length * (w / 8) := by
  unfold a64XbytesI
  rw [List.length_flatMap]
  simp only [List.length_map, List.length_range]
  induction a with
  | nil => simp
  | cons x xs ih =>
      simp only [List.map_cons, List.sum_cons, List.length_cons]
      rw [ih, Nat.add_mul, Nat.one_mul, Nat.add_comm]


-- ===========================================================================
-- 2. armv.x — lane creation, DSP byte helpers, saturating conversion
-- ===========================================================================

/-- `armv_create_i`: pack the scalar into `n` `w`-bit lanes, low lane first. -/
def armvCreateI (scalar w n : Nat) : List Nat :=
  (List.range n).map (fun i => ushr64 scalar (i * w) &&& maskN w)

theorem armvCreateI_length (scalar w n : Nat) :
    (armvCreateI scalar w n).length = n := by
  simp [armvCreateI]

theorem armvCreateI_lt (scalar w n x : Nat)
    (hx : x ∈ armvCreateI scalar w n) : x < 2 ^ w := by
  unfold armvCreateI at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, _, rfl⟩
  exact Nat.and_lt_two_pow (ushr64 scalar (i * w)) (maskN_lt w)

/-- Single byte lane of `armv_dsp_usub8`: unsigned saturating subtract. -/
def armvUsub8Lane (x y : Nat) : Nat :=
  if uxN x 8 > uxN y 8 then uxN x 8 - uxN y 8 else 0

/-- `armv_dsp_usub8`: up to four unsigned saturating byte subtractions. -/
def armvDspUsub8 (a b : List Nat) : List Nat :=
  ((List.zip a b).take 4).map (fun p => armvUsub8Lane p.1 p.2)

theorem armvDspUsub8_lt (a b : List Nat) (x : Nat)
    (hx : x ∈ armvDspUsub8 a b) : x < 256 := by
  unfold armvDspUsub8 at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨p, _, rfl⟩
  unfold armvUsub8Lane
  by_cases h : uxN p.1 8 > uxN p.2 8
  · rw [ite_eq_left h]
    have hlt := uxN_lt p.1 8
    have hpow : (2 : Nat) ^ 8 = 256 := by decide
    rw [hpow] at hlt
    omega
  · rw [ite_eq_right h]
    decide

theorem armvZipSame_fst_eq_snd (a : List Nat) :
    ∀ (p : Nat × Nat), p ∈ List.zip a a → p.1 = p.2 := by
  induction a with
  | nil =>
      intro p hp
      simp at hp
  | cons v vs ih =>
      intro p hp
      rw [List.zip_cons_cons, List.mem_cons] at hp
      rcases hp with hp | hp
      · rw [hp]
      · exact ih p hp

theorem armvDspUsub8_self_zero (a : List Nat) (x : Nat)
    (hx : x ∈ armvDspUsub8 a a) : x = 0 := by
  unfold armvDspUsub8 at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨p, hp, rfl⟩
  have hpmem : p ∈ List.zip a a := List.mem_of_mem_take hp
  have heq : p.1 = p.2 := armvZipSame_fst_eq_snd a p hpmem
  unfold armvUsub8Lane
  rw [heq]
  have hnot : ¬ (uxN p.2 8 > uxN p.2 8) := by omega
  rw [ite_eq_right hnot]

/-- Absolute difference of two 8-bit bytes. -/
def armvAbsDiff8 (x y : Nat) : Nat :=
  if uxN x 8 > uxN y 8 then uxN x 8 - uxN y 8 else uxN y 8 - uxN x 8

def armvUsad8Sum : List (Nat × Nat) → Nat
  | [] => 0
  | p :: ps => armvAbsDiff8 p.1 p.2 + armvUsad8Sum ps

/-- `armv_dsp_usad8`: sum of absolute byte differences, modulo 2^32. -/
def armvDspUsad8 (a b : List Nat) (acc : Nat) (accumulate : Bool) : Nat :=
  ((if accumulate then uxN acc 32 else 0) +
    armvUsad8Sum ((List.zip a b).take 4)) % 2 ^ 32

theorem armvDspUsad8_lt (a b : List Nat) (acc : Nat) (accumulate : Bool) :
    armvDspUsad8 a b acc accumulate < 2 ^ 32 := by
  unfold armvDspUsad8
  exact Nat.mod_lt _ (Nat.two_pow_pos 32)

theorem armvDspUsad8_self_zero (a : List Nat) :
    armvDspUsad8 a a 0 false = 0 := by
  have hsum0 : ∀ l : List (Nat × Nat),
      (∀ p ∈ l, p.1 = p.2) → armvUsad8Sum l = 0 := by
    intro l
    induction l with
    | nil => intro _; simp [armvUsad8Sum]
    | cons p ps ih =>
        intro hp
        have hpeq : p.1 = p.2 := hp p (by simp)
        have hrest : ∀ q ∈ ps, q.1 = q.2 := by
          intro q hq
          exact hp q (by simp [hq])
        have hd : armvAbsDiff8 p.1 p.2 = 0 := by
          unfold armvAbsDiff8
          rw [hpeq]
          have hnot : ¬ (uxN p.2 8 > uxN p.2 8) := by omega
          rw [ite_eq_right hnot]
          simp
        simp [armvUsad8Sum, hd, ih hrest]
  have hz : armvUsad8Sum ((List.zip a a).take 4) = 0 := by
    apply hsum0
    intro p hp
    exact armvZipSame_fst_eq_snd a p (List.mem_of_mem_take hp)
  unfold armvDspUsad8
  simp only [Bool.false_eq_true, ite_false, Nat.zero_add, hz]

/-- `armv_dsp_ssat`: signed or unsigned saturation of a 32-bit signed value. -/
def armvDspSsat (x width : Nat) (unsigned : Bool) : Nat :=
  if unsigned then
    (if sxN x 32 < 0 then 0 else satUN (sxN x 32) width)
  else satSN (sxN x 32) width

theorem armvDspSsat_lt (x width : Nat) (unsigned : Bool) (hw : 1 ≤ width) :
    armvDspSsat x width unsigned < 2 ^ width := by
  unfold armvDspSsat
  cases unsigned with
  | false =>
      simp only [Bool.false_eq_true, ite_false]
      exact satSN_lt (sxN x 32) width hw
  | true =>
      simp only [ite_true]
      by_cases hneg : sxN x 32 < 0
      · rw [ite_eq_left hneg]
        exact Nat.two_pow_pos width
      · rw [ite_eq_right hneg]
        exact satUN_lt (sxN x 32) width


-- ===========================================================================
-- 3. Shared big-endian lane/byte helpers (powerpc.x, powerpc64.x, s390x.x)
-- ===========================================================================

/-- Byte `idx` of a byte list, missing bytes treated as 0 (`ux(..., 8)`). -/
def beByteAt (b : List Nat) (idx : Nat) : Nat :=
  if idx < b.length then uxN (b.getD idx 0) 8 else 0

/-- Big-endian bytes of one lane of width `w` bits. -/
def beLaneBytes (x w : Nat) : List Nat :=
  (List.range (w / 8)).map (fun j =>
    uxN (ushr64 x (8 * (w / 8 - 1 - j))) 8)

def beBytesRaw (a : List Nat) (w : Nat) : List Nat :=
  a.flatMap (fun x => beLaneBytes x w)

/-- Big-endian lane assembled from `nb` bytes starting at `start`. -/
def beLaneFromBytes (b : List Nat) (start : Nat) : Nat → Nat
  | 0 => 0
  | nb + 1 => beLaneFromBytes b start nb * 256 + beByteAt b (start + nb)

/-- `n` big-endian `w`-bit lanes decoded from `b`. -/
def beLanesFromBytes (b : List Nat) (n w : Nat) : List Nat :=
  (List.range n).map (fun i =>
    uxN (beLaneFromBytes b (i * (w / 8)) (w / 8)) w)

-- ===========================================================================
-- 3a. powerpc.x — bytes/from_bytes, aggregate compare
-- ===========================================================================

def ppcWidth (n : Nat) : Nat :=
  if n ≥ 16 then 8
  else if n ≥ 8 then 16
  else if n ≥ 4 then 32
  else if n ≥ 2 then 64
  else if n = 1 then 64
  else 32

/-- `powerpc_bytes`: big-endian bytes of all lanes, zero-padded to 16 bytes. -/
def ppcBytes (a : List Nat) (w : Nat) : List Nat :=
  beBytesRaw a w ++ List.replicate (16 - (beBytesRaw a w).length) 0

theorem ppcBytes_length (a : List Nat) (w : Nat) :
    (ppcBytes a w).length = max 16 (a.length * (w / 8)) := by
  have hlane : ∀ y, (beLaneBytes y w).length = w / 8 := by
    intro y
    simp [beLaneBytes]
  have hraw : (beBytesRaw a w).length = a.length * (w / 8) := by
    unfold beBytesRaw
    induction a with
    | nil => simp
    | cons y ys ih =>
        rw [List.flatMap_cons, List.length_append, hlane y, ih, List.length_cons]
        rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
  unfold ppcBytes
  rw [List.length_append, List.length_replicate, hraw]
  by_cases h : a.length * (w / 8) ≤ 16
  · have hsum : a.length * (w / 8) + (16 - a.length * (w / 8)) = 16 :=
      Nat.add_sub_of_le h
    rw [hsum, Nat.max_eq_left h]
  · have hge : 16 ≤ a.length * (w / 8) := by omega
    have hzero : 16 - a.length * (w / 8) = 0 := Nat.sub_eq_zero_of_le hge
    rw [hzero, Nat.add_zero, Nat.max_eq_right hge]

theorem ppcBytes_mem_lt (a : List Nat) (w x : Nat)
    (hx : x ∈ ppcBytes a w) : x < 256 := by
  unfold ppcBytes at hx
  rw [List.mem_append] at hx
  rcases hx with hraw | hrep
  · unfold beBytesRaw at hraw
    rw [List.mem_flatMap] at hraw
    rcases hraw with ⟨y, _, hy⟩
    unfold beLaneBytes at hy
    rw [List.mem_map] at hy
    rcases hy with ⟨j, _, rfl⟩
    have h := uxN_lt (ushr64 y (8 * (w / 8 - 1 - j))) 8
    have hpow : (2 : Nat) ^ 8 = 256 := by decide
    rw [hpow] at h
    exact h
  · have heq : x = 0 := List.eq_of_mem_replicate hrep
    rw [heq]
    decide

/-- `powerpc_from_bytes`: decode `n` big-endian lanes of width `w`. -/
def ppcFromBytes (b : List Nat) (n w : Nat) : List Nat :=
  beLanesFromBytes b n w

theorem ppcFromBytes_length (b : List Nat) (n w : Nat) :
    (ppcFromBytes b n w).length = n := by
  simp [ppcFromBytes, beLanesFromBytes]

theorem ppcFromBytes_lt (b : List Nat) (n w x : Nat)
    (hx : x ∈ ppcFromBytes b n w) : x < 2 ^ w := by
  unfold ppcFromBytes beLanesFromBytes at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, _, rfl⟩
  exact uxN_lt (beLaneFromBytes b (i * (w / 8)) (w / 8)) w

theorem ppcFromBytes_bytes_roundtrip :
    ppcFromBytes (ppcBytes [0x11223344, 0x55667788] 32) 2 32 =
      [0x11223344, 0x55667788] := by
  decide

/-- `powerpc_cmp_lane` (signed lane comparison). -/
def ppcCmpLane (a b w mode : Nat) : Bool :=
  let x := sxN a w
  let y := sxN b w
  if mode = 0 then decide (x = y)
  else if mode = 1 then decide (x ≠ y)
  else if mode = 2 then decide (x ≥ y)
  else if mode = 3 then decide (x > y)
  else if mode = 4 then decide (x ≤ y)
  else decide (x < y)

def ppcAllCmpAux (a b : List Nat) (w mode : Nat) : Bool :=
  match a, b with
  | x :: xs, y :: ys =>
      ppcCmpLane x y w mode && ppcAllCmpAux xs ys w mode
  | _, _ => true

def ppcAllCmp (a b : List Nat) (mode : Nat) : Bool :=
  ppcAllCmpAux a b (ppcWidth a.length) mode

def ppcAnyCmpAux (a b : List Nat) (w mode : Nat) : Bool :=
  match a, b with
  | x :: xs, y :: ys =>
      ppcCmpLane x y w mode || ppcAnyCmpAux xs ys w mode
  | _, _ => false

def ppcAnyCmp (a b : List Nat) (mode : Nat) : Bool :=
  ppcAnyCmpAux a b (ppcWidth a.length) mode

theorem ppcAllCmp_true_iff (a b : List Nat) (mode : Nat) :
    ppcAllCmp a b mode = true ↔
      ∀ p ∈ List.zip a b,
        ppcCmpLane p.1 p.2 (ppcWidth a.length) mode = true := by
  have aux : ∀ (l1 l2 : List Nat) (w : Nat),
      ppcAllCmpAux l1 l2 w mode = true ↔
        ∀ p ∈ List.zip l1 l2, ppcCmpLane p.1 p.2 w mode = true := by
    intro l1
    induction l1 with
    | nil =>
        intro l2 w
        simp [ppcAllCmpAux]
    | cons x xs ih =>
        intro l2 w
        cases l2 with
        | nil => simp [ppcAllCmpAux]
        | cons y ys =>
            rw [ppcAllCmpAux, List.zip_cons_cons]
            constructor
            · intro h p hp
              rw [List.mem_cons] at hp
              rw [Bool.and_eq_true] at h
              rcases hp with rfl | hp
              · exact h.1
              · exact (ih ys w).mp h.2 p hp
            · intro h
              rw [Bool.and_eq_true]
              constructor
              · exact h (x, y) (by rw [List.mem_cons]; exact Or.inl rfl)
              · exact (ih ys w).mpr (fun p hp =>
                  h p (by rw [List.mem_cons]; exact Or.inr hp))
  unfold ppcAllCmp
  exact aux a b (ppcWidth a.length)

theorem ppcAnyCmp_true_iff (a b : List Nat) (mode : Nat) :
    ppcAnyCmp a b mode = true ↔
      ∃ p, p ∈ List.zip a b ∧
        ppcCmpLane p.1 p.2 (ppcWidth a.length) mode = true := by
  have aux : ∀ (l1 l2 : List Nat) (w : Nat),
      ppcAnyCmpAux l1 l2 w mode = true ↔
        ∃ p, p ∈ List.zip l1 l2 ∧ ppcCmpLane p.1 p.2 w mode = true := by
    intro l1
    induction l1 with
    | nil =>
        intro l2 w
        simp [ppcAnyCmpAux]
    | cons x xs ih =>
        intro l2 w
        cases l2 with
        | nil => simp [ppcAnyCmpAux]
        | cons y ys =>
            rw [ppcAnyCmpAux, List.zip_cons_cons, Bool.or_eq_true]
            constructor
            · intro h
              rcases h with h | h
              · exact ⟨(x, y), by rw [List.mem_cons]; exact Or.inl rfl, h⟩
              · rcases (ih ys w).mp h with ⟨p, hp, hcmp⟩
                exact ⟨p, by rw [List.mem_cons]; exact Or.inr hp, hcmp⟩
            · intro h
              rcases h with ⟨p, hp, hcmp⟩
              rw [List.mem_cons] at hp
              rcases hp with rfl | hp
              · exact Or.inl hcmp
              · exact Or.inr ((ih ys w).mpr ⟨p, hp, hcmp⟩)
  unfold ppcAnyCmp
  exact aux a b (ppcWidth a.length)


-- ===========================================================================
-- 4. powerpc64.x — big-endian bytes/from_bytes, aggregate compare
-- ===========================================================================

def p64Width (n : Nat) : Nat := ppcWidth n

/-- `powerpc64_bytes`: big-endian lane bytes, zero-padded to 16 bytes. -/
def p64Bytes (a : List Nat) (w : Nat) : List Nat :=
  beBytesRaw a w ++ List.replicate (16 - (beBytesRaw a w).length) 0

def p64FromBytes (b : List Nat) (n w : Nat) : List Nat :=
  beLanesFromBytes b n w

theorem p64FromBytes_length (b : List Nat) (n w : Nat) :
    (p64FromBytes b n w).length = n := by
  simp [p64FromBytes, beLanesFromBytes]

theorem p64FromBytes_lt (b : List Nat) (n w x : Nat)
    (hx : x ∈ p64FromBytes b n w) : x < 2 ^ w := by
  unfold p64FromBytes beLanesFromBytes at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, _, rfl⟩
  exact uxN_lt (beLaneFromBytes b (i * (w / 8)) (w / 8)) w

theorem p64FromBytes_bytes_roundtrip :
    p64FromBytes (p64Bytes [0x11223344, 0x55667788] 32) 2 32 =
      [0x11223344, 0x55667788] := by
  decide

def p64CmpLane (a b w mode : Nat) : Bool := ppcCmpLane a b w mode

def p64AllCmpAux (a b : List Nat) (w mode : Nat) : Bool :=
  ppcAllCmpAux a b w mode

def p64AllCmp (a b : List Nat) (mode : Nat) : Bool :=
  p64AllCmpAux a b (p64Width a.length) mode

theorem p64AllCmp_true_iff (a b : List Nat) (mode : Nat) :
    p64AllCmp a b mode = true ↔
      ∀ p ∈ List.zip a b,
        p64CmpLane p.1 p.2 (p64Width a.length) mode = true := by
  unfold p64AllCmp p64AllCmpAux p64CmpLane p64Width
  exact ppcAllCmp_true_iff a b mode

-- ===========================================================================
-- 5. s390x.x — 128-bit byte arithmetic, cmp_idx, lane width, bytes16
-- ===========================================================================

/-- Sequential byte add with carry, processing bytes at index `j` downward. -/
def s390U128AddAux (a b : List Nat) : Nat → Nat → Nat → Nat × List Nat
  | 0, _, c => (c, [])
  | k + 1, j, c =>
      let s := beByteAt a j + beByteAt b j + c
      let r := s390U128AddAux a b k (j - 1) (s / 256)
      (r.1, s % 256 :: r.2)

def s390U128Add (a b : List Nat) (cin : Nat) : List Nat :=
  (s390U128AddAux a b 16 15 cin).2.reverse

def s390U128Carry (a b : List Nat) : Nat :=
  (s390U128AddAux a b 16 15 0).1

/-- Single byte subtraction step with borrow (`d = x - y - c`). -/
def s390SubStep (x y c : Nat) : Nat × Nat :=
  if y + c ≤ x then (x - y - c, 0)
  else ((x + 256 - y - c) % 256, 1)

def s390U128SubAux (a b : List Nat) : Nat → Nat → Nat → Nat × List Nat
  | 0, _, c => (c, [])
  | k + 1, j, c =>
      let st := s390SubStep (beByteAt a j) (beByteAt b j) c
      let r := s390U128SubAux a b k (j - 1) st.2
      (r.1, st.1 :: r.2)

def s390U128Sub (a b : List Nat) (bin : Nat) : List Nat :=
  (s390U128SubAux a b 16 15 bin).2.reverse

def s390U128Borrow (a b : List Nat) (bin : Nat) : Nat :=
  (s390U128SubAux a b 16 15 bin).1

theorem s390U128Add_contract (a b : List Nat) (cin : Nat) :
    (s390U128Add a b cin).length = 16 ∧
      (∀ x ∈ s390U128Add a b cin, x < 256) ∧
      s390U128Carry a b ≤ 1 := by
  have byteAt_lt : ∀ (l : List Nat) (j : Nat), beByteAt l j < 256 := by
    intro l j
    unfold beByteAt
    by_cases h : j < l.length
    · rw [ite_eq_left h]
      have hlt := uxN_lt (l.getD j 0) 8
      have hpow : (2 : Nat) ^ 8 = 256 := by decide
      rw [hpow] at hlt
      exact hlt
    · rw [ite_eq_right h]
      decide
  have aux_len : ∀ (k j c : Nat),
      (s390U128AddAux a b k j c).2.length = k := by
    intro k
    induction k with
    | zero =>
        intro j c
        simp [s390U128AddAux]
    | succ k ih =>
        intro j c
        unfold s390U128AddAux
        dsimp only
        simp only [List.length_cons, ih]
  have aux_bytes : ∀ (k j c : Nat),
      ∀ x ∈ (s390U128AddAux a b k j c).2, x < 256 := by
    intro k
    induction k with
    | zero =>
        intro j c x hx
        simp [s390U128AddAux] at hx
    | succ k ih =>
        intro j c x hx
        unfold s390U128AddAux at hx
        dsimp only at hx
        rw [List.mem_cons] at hx
        rcases hx with rfl | hx
        · exact Nat.mod_lt _ (by decide : 0 < 256)
        · exact ih (j - 1) ((beByteAt a j + beByteAt b j + c) / 256) x hx
  have aux_carry : ∀ (k j c : Nat), c ≤ 1 →
      (s390U128AddAux a b k j c).1 ≤ 1 := by
    intro k
    induction k with
    | zero =>
        intro j c hc
        simpa [s390U128AddAux] using hc
    | succ k ih =>
        intro j c hc
        unfold s390U128AddAux
        dsimp only
        have h1 := byteAt_lt a j
        have h2 := byteAt_lt b j
        have hs : (beByteAt a j + beByteAt b j + c) / 256 ≤ 1 := by omega
        exact ih (j - 1) ((beByteAt a j + beByteAt b j + c) / 256) hs
  refine ⟨?_, ?_, ?_⟩
  · unfold s390U128Add
    rw [List.length_reverse]
    exact aux_len 16 15 cin
  · intro x hx
    unfold s390U128Add at hx
    rw [List.mem_reverse] at hx
    exact aux_bytes 16 15 cin x hx
  · unfold s390U128Carry
    exact aux_carry 16 15 0 (by decide)

theorem s390U128Sub_contract (a b : List Nat) (bin : Nat) :
    (s390U128Sub a b bin).length = 16 ∧
      (∀ x ∈ s390U128Sub a b bin, x < 256) ∧
      s390U128Borrow a b bin ≤ 1 := by
  have byteAt_lt : ∀ (l : List Nat) (j : Nat), beByteAt l j < 256 := by
    intro l j
    unfold beByteAt
    by_cases h : j < l.length
    · rw [ite_eq_left h]
      have hlt := uxN_lt (l.getD j 0) 8
      have hpow : (2 : Nat) ^ 8 = 256 := by decide
      rw [hpow] at hlt
      exact hlt
    · rw [ite_eq_right h]
      decide
  have step_lt : ∀ x y c, x < 256 → (s390SubStep x y c).1 < 256 := by
    intro x y c hx
    unfold s390SubStep
    by_cases h : y + c ≤ x
    · rw [ite_eq_left h]
      omega
    · rw [ite_eq_right h]
      exact Nat.mod_lt _ (by decide : 0 < 256)
  have step_borrow : ∀ x y c, (s390SubStep x y c).2 ≤ 1 := by
    intro x y c
    unfold s390SubStep
    by_cases h : y + c ≤ x
    · rw [ite_eq_left h]
      exact Nat.zero_le 1
    · rw [ite_eq_right h]
      exact Nat.le_refl 1
  have aux_len : ∀ (k j c : Nat),
      (s390U128SubAux a b k j c).2.length = k := by
    intro k
    induction k with
    | zero =>
        intro j c
        simp [s390U128SubAux]
    | succ k ih =>
        intro j c
        unfold s390U128SubAux
        dsimp only
        simp only [List.length_cons, ih]
  have aux_bytes : ∀ (k j c : Nat),
      ∀ x ∈ (s390U128SubAux a b k j c).2, x < 256 := by
    intro k
    induction k with
    | zero =>
        intro j c x hx
        simp [s390U128SubAux] at hx
    | succ k ih =>
        intro j c x hx
        unfold s390U128SubAux at hx
        dsimp only at hx
        rw [List.mem_cons] at hx
        rcases hx with rfl | hx
        · exact step_lt _ _ _ (byteAt_lt a j)
        · exact ih (j - 1) (s390SubStep (beByteAt a j) (beByteAt b j) c).2 x hx
  have aux_borrow : ∀ (k j c : Nat),
      (s390U128SubAux a b (k + 1) j c).1 ≤ 1 := by
    intro k
    induction k with
    | zero =>
        intro j c
        unfold s390U128SubAux
        dsimp only
        exact step_borrow _ _ _
    | succ k ih =>
        intro j c
        unfold s390U128SubAux
        dsimp only
        exact ih (j - 1) (s390SubStep (beByteAt a j) (beByteAt b j) c).2
  refine ⟨?_, ?_, ?_⟩
  · unfold s390U128Sub
    rw [List.length_reverse]
    exact aux_len 16 15 bin
  · intro x hx
    unfold s390U128Sub at hx
    rw [List.mem_reverse] at hx
    exact aux_bytes 16 15 bin x hx
  · unfold s390U128Borrow
    exact aux_borrow 15 15 bin

theorem s390U128_example :
    s390U128Add (List.replicate 15 0 ++ [250]) (List.replicate 15 0 ++ [10]) 0 =
      (List.replicate 14 0 ++ [1, 4]) ∧
    s390U128Carry (List.replicate 15 0 ++ [250]) (List.replicate 15 0 ++ [10]) = 0 ∧
    s390U128Add (List.replicate 16 255) (List.replicate 15 0 ++ [1]) 0 =
      List.replicate 16 0 ∧
    s390U128Carry (List.replicate 16 255) (List.replicate 15 0 ++ [1]) = 1 ∧
    s390U128Sub (List.replicate 15 0 ++ [5]) (List.replicate 15 0 ++ [10]) 0 =
      (List.replicate 15 255 ++ [251]) ∧
    s390U128Borrow (List.replicate 15 0 ++ [5]) (List.replicate 15 0 ++ [10]) 0 = 1 := by
  decide

-- ---- cmp_idx ---------------------------------------------------------------

def s390CmpLane (x y w mode : Nat) (signed : Bool) : Bool :=
  let vx : Int := if signed then sxN x w else ((uxN x w : Nat) : Int)
  let vy : Int := if signed then sxN y w else ((uxN y w : Nat) : Int)
  if mode = 0 then decide (vx = vy)
  else if mode = 1 then decide (vx ≠ vy)
  else if mode = 2 then decide (vx ≥ vy)
  else if mode = 3 then decide (vx > vy)
  else if mode = 4 then decide (vx ≤ vy)
  else decide (vx < vy)

def s390CmpIdxAux (w mode : Nat) (signed : Bool) :
    List Nat → List Nat → Nat → Int
  | x :: xs, y :: ys, i =>
      if s390CmpLane x y w mode signed then (i : Int)
      else s390CmpIdxAux w mode signed xs ys (i + 1)
  | _, _, _ => -1

def s390CmpIdx (a b : List Nat) (w mode : Nat) (signed : Bool) : Int :=
  s390CmpIdxAux w mode signed a b 0

theorem s390CmpIdx_bounds (a b : List Nat) (w mode : Nat) (signed : Bool) :
    s390CmpIdx a b w mode signed = -1 ∨
      (0 ≤ s390CmpIdx a b w mode signed ∧
        s390CmpIdx a b w mode signed < (a.length : Int) ∧
        s390CmpIdx a b w mode signed < (b.length : Int)) := by
  have aux : ∀ (l1 l2 : List Nat) (i : Nat),
      let r := s390CmpIdxAux w mode signed l1 l2 i
      r = -1 ∨ ((i : Int) ≤ r ∧
        r < ((i + l1.length : Nat) : Int) ∧
        r < ((i + l2.length : Nat) : Int)) := by
    intro l1
    induction l1 with
    | nil =>
        intro l2 i
        simp [s390CmpIdxAux]
    | cons x xs ih =>
        intro l2 i
        cases l2 with
        | nil => simp [s390CmpIdxAux]
        | cons y ys =>
            unfold s390CmpIdxAux
            dsimp only
            by_cases h : s390CmpLane x y w mode signed = true
            · rw [ite_eq_left h]
              right
              constructor
              · omega
              constructor
              · have hpos : 0 < (x :: xs).length := Nat.succ_pos _
                have : i < i + (x :: xs).length := Nat.lt_add_of_pos_right hpos
                exact_mod_cast this
              · have hpos : 0 < (y :: ys).length := Nat.succ_pos _
                have : i < i + (y :: ys).length := Nat.lt_add_of_pos_right hpos
                exact_mod_cast this
            · rw [ite_eq_right h]
              rcases ih ys (i + 1) with hneg | hpos
              · exact Or.inl hneg
              · right
                refine ⟨?_, ?_, ?_⟩
                · omega
                · have hlt := hpos.2.1
                  have hlen : i + 1 + xs.length = i + (x :: xs).length := by
                    simp only [List.length_cons]
                    omega
                  rw [hlen] at hlt
                  exact hlt
                · have hlt := hpos.2.2
                  have hlen : i + 1 + ys.length = i + (y :: ys).length := by
                    simp only [List.length_cons]
                    omega
                  rw [hlen] at hlt
                  exact hlt
  unfold s390CmpIdx
  rcases aux a b 0 with hneg | hpos
  · exact Or.inl hneg
  · right
    refine ⟨?_, ?_, ?_⟩
    · have := hpos.1
      exact this
    · have hlt := hpos.2.1
      simpa using hlt
    · have hlt := hpos.2.2
      simpa using hlt

-- ---- lane width and bytes16 ------------------------------------------------

def s390LaneW (n : Nat) : Nat :=
  if n = 16 then 8
  else if n = 8 then 16
  else if n = 4 then 32
  else if n = 2 then 64
  else 32

theorem s390LaneW_range_examples (n : Nat) :
    (s390LaneW n = 8 ∨ s390LaneW n = 16 ∨
      s390LaneW n = 32 ∨ s390LaneW n = 64) ∧
    s390LaneW 16 = 8 ∧ s390LaneW 8 = 16 ∧ s390LaneW 4 = 32 ∧
      s390LaneW 2 = 64 ∧ s390LaneW 0 = 32 ∧ s390LaneW 3 = 32 := by
  unfold s390LaneW
  constructor
  · by_cases h16 : n = 16
    · rw [ite_eq_left h16]
      exact Or.inl rfl
    · rw [ite_eq_right h16]
      by_cases h8 : n = 8
      · rw [ite_eq_left h8]
        exact Or.inr (Or.inl rfl)
      · rw [ite_eq_right h8]
        by_cases h4 : n = 4
        · rw [ite_eq_left h4]
          exact Or.inr (Or.inr (Or.inl rfl))
        · rw [ite_eq_right h4]
          by_cases h2 : n = 2
          · rw [ite_eq_left h2]
            exact Or.inr (Or.inr (Or.inr rfl))
          · rw [ite_eq_right h2]
            exact Or.inr (Or.inr (Or.inl rfl))
  · decide

def s390ToBytes16 (a : List Nat) : List Nat :=
  let w := s390LaneW a.length
  beBytesRaw a w ++ List.replicate (16 - (beBytesRaw a w).length) 0

def s390FromBytes16 (b : List Nat) (lanes w : Nat) : List Nat :=
  beLanesFromBytes b lanes w

theorem s390Bytes16_roundtrip_example :
    (s390ToBytes16 [0x11223344, 0x55667788]).length = 16 ∧
      s390FromBytes16 (s390ToBytes16 [0x11223344, 0x55667788]) 2 64 =
        [0x11223344, 0x55667788] := by
  decide

end XDesign.Stdlib.ArchMore
