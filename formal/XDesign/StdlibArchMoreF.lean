/-
  XDesign.StdlibArchMoreF
  ------------------------
  Additional Lean 4 contract models (core/Init only, no Mathlib) for selected
  pure function families in X's `stdlib/ext/arch` capability modules that were
  not modelled by `StdlibExtMop.lean`, `StdlibArchMore.lean`,
  `StdlibArchMoreB.lean`, `StdlibArchMoreC.lean`, `StdlibArchMoreD.lean`, or
  `StdlibArchMoreE.lean` (see `formal/ProofLedgerArchMoreF.md`):

  * `arch.x`      -- unsigned rounding average (`arch_e_avg_u`,
                    `arch_k_avg_u_i`), mask merge/zero-mask
                    (`arch_r2_merge_i`, `arch_r2_zerom_i`), and absolute
                    difference (`arch_e_abd`, `arch_k_abd_i`).
  * `loongv.x`    -- cast/pad, concat and half extract/insert, pickve,
                    insgr2vr, splat_lanes, mask_result, q_replve0.
  * `x86half.x`   -- idx_at, permutexvar/permutex2var, cmerge/czero,
                    vec_bytes and bytes_dwords.
  * `aarch64.x`   -- vzip1/2, vuzp1/2, vtrn1/2, clasta/clastb, compact,
                    histcnt/histseg, and bitreduce.
  * `armv.x`      -- dsp_qadd16, dsp_qadd8 and dsp_smuad.
  * `powerpc.x`   -- width, pack/unpack, merge_eo and vec_xxpermdi (the
                    duplicated `powerpc64.x` bodies carry the same contracts).
  * `s390x.x`     -- parity lane scan (support), vec_sel, vec_pack,
                    vec_packs/vec_packsu, vec_avg and vec_popcnt.
  * `riscv32.x` / `riscv64.x` -- scalar saturating halfword add/sub
                    (`kaddh`, `ksubh`, `ukaddh`, `uksubh`).
  * `hexagonv.x`  -- vdeale, vshuff, vsxt/vzxt and vmux/vselect.
  * `amdgpu.x`    -- perm selector, permlane/wrapper helpers, wave ids.

  Conventions
  * Lane/bit patterns are `Nat` low-bit values (`fUxW v w = v % 2^w`);
    signed interpretations use `fSxW`/`ppcSx` into `Int`; masked products use
    `fLowBits`.  Vectors are `List Nat`/`List Int`/`List Bool`; binary and
    triple loops stop at the shortest list, matching source `while` guards.
  * Fixed-count loops are modelled recursively or with `List.range` maps.
    The file stays in core/Init: all proofs are kernel proofs, condition
    splits use `by_cases` with `ite_eq_left`/`ite_eq_right`, arithmetic uses
    `omega`, and `decide` is used only on closed concrete facts; no proof
    escapes or restricted constructs are used.
  * Out-of-range source array accesses use `getD _ 0` fallbacks (or explicit
    guards); negative X integers, negative shifts, panics/traps, FFI, memory
    and hardware state are not modelled.  See the ledger for per-module gaps.
-/
import Init

namespace XDesign.Stdlib.ArchMoreF

-- ===========================================================================
-- 0. Shared low-bit / range-map helpers
-- ===========================================================================

/-- Low-`w`-bit unsigned truncation (`arch.ux`). -/
def fUxW (v w : Nat) : Nat := v % 2 ^ w

theorem fUxW_lt (v w : Nat) : fUxW v w < 2 ^ w := by
  unfold fUxW
  exact Nat.mod_lt v (Nat.two_pow_pos w)

/-- `List.range n` mapped through `f` has the expected `getElem?` result. -/
theorem fRangeMap_get? {α : Type} (f : Nat → α) (n i : Nat) :
    ((List.range n).map f)[i]? = if i < n then some (f i) else none := by
  by_cases h : i < n
  · rw [List.getElem?_map, List.getElem?_range h]
    simp [h]
  · have hnone : ((List.range n).map f)[i]? = none := by
      apply List.getElem?_eq_none
      rw [List.length_map, List.length_range]
      omega
    rw [hnone]
    simp [h]

/-- Signed interpretation of a low-`w`-bit pattern (`arch.sx`). -/
def fSxW (v w : Nat) : Int :=
  if w = 0 then 0
  else
    let u := v % 2 ^ w
    if u < 2 ^ (w - 1) then (u : Int) else (u : Int) - ((2 ^ w : Nat) : Int)

/-- A single bit of a nonnegative mask: `((k >> i) & 1) == 1`. -/
def fBit (k i : Nat) : Bool := (k / 2 ^ i) % 2 == 1

-- ===========================================================================
-- 1. arch.x — unsigned average, mask merge/zero, absolute difference
-- ===========================================================================

/-- `arch_e_avg_u(x, y, w)`: rounding unsigned average of two low-`w` bits. -/
def archAvgU (x y w : Nat) : Nat :=
  (fUxW x w + fUxW y w + 1) / 2

/-- `arch_k_avg_u_i(a, b, w)`: lane-wise rounding unsigned average, stopping at
the shorter input list as the source `while i < a.length() and i < b.length()`
loop does. -/
def archKAvgU (a b : List Nat) (w : Nat) : List Nat :=
  List.zipWith (fun x y => archAvgU x y w) a b

theorem archAvg_laws (x y w : Nat) (a b : List Nat) (i : Nat) :
    archAvgU x y w < 2 ^ w ∧
    archAvgU x y w = archAvgU y x w ∧
    archAvgU x x w = fUxW x w ∧
    (archKAvgU a b w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (archKAvgU a b w)[i]? =
        some (archAvgU (a.getD i 0) (b.getD i 0) w)) ∧
    (∀ z ∈ archKAvgU a b w, z < 2 ^ w) := by
  have havgBound : ∀ u v : Nat, archAvgU u v w < 2 ^ w := by
    intro u v
    unfold archAvgU
    have hx := fUxW_lt u w
    have hy := fUxW_lt v w
    have hp := Nat.two_pow_pos w
    exact Nat.div_lt_of_lt_mul (by omega)
  have hscalar : archAvgU x y w < 2 ^ w ∧
      archAvgU x y w = archAvgU y x w ∧
      archAvgU x x w = fUxW x w := by
    unfold archAvgU
    have hx := fUxW_lt x w
    have hy := fUxW_lt y w
    have hp := Nat.two_pow_pos w
    constructor
    · exact Nat.div_lt_of_lt_mul (by omega)
    constructor
    · have hcomm : fUxW x w + fUxW y w + 1 = fUxW y w + fUxW x w + 1 := by omega
      rw [hcomm]
    · omega
  have hlen : (archKAvgU a b w).length = min a.length b.length := by
    unfold archKAvgU
    rw [List.length_zipWith]
  have hget : ∀ j, j < min a.length b.length →
      (archKAvgU a b w)[j]? =
        some (archAvgU (a.getD j 0) (b.getD j 0) w) := by
    intro j hj
    unfold archKAvgU
    have ha : j < a.length := Nat.lt_of_lt_of_le hj (Nat.min_le_left _ _)
    have hb : j < b.length := Nat.lt_of_lt_of_le hj (Nat.min_le_right _ _)
    rw [List.getElem?_zipWith, List.getElem?_eq_getElem ha, List.getElem?_eq_getElem hb]
    simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem ha,
      List.getElem?_eq_getElem hb]
  have hmem : ∀ z ∈ archKAvgU a b w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < min a.length b.length
    · have ha : j < a.length := Nat.lt_of_lt_of_le h (Nat.min_le_left _ _)
      have hb : j < b.length := Nat.lt_of_lt_of_le h (Nat.min_le_right _ _)
      have hgj := hget j h
      rw [hgj] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact havgBound _ _
    · have hnone : (archKAvgU a b w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlen]
        omega
      rw [hnone] at hj
      contradiction
  exact ⟨hscalar.1, hscalar.2.1, hscalar.2.2, hlen, hget i, hmem⟩

/-- `arch_r2_merge_i(src, k, v)`: per-lane merge selecting `v` where mask bit
set, else `src` (or 0 past `src`).  Only nonnegative mask patterns are
modelled. -/
def archMergeI (src : List Nat) (k : Nat) (v : List Nat) : List Nat :=
  (List.range v.length).map (fun i =>
    if fBit k i then v.getD i 0 else src.getD i 0)

/-- `arch_r2_zerom_i(k, v)`: keep `v` where mask bit set, else 0. -/
def archZeroM (k : Nat) (v : List Nat) : List Nat :=
  (List.range v.length).map (fun i =>
    if fBit k i then v.getD i 0 else 0)

theorem archMergeZero_laws (src v : List Nat) (k0 i : Nat) :
    (archMergeI src k0 v).length = v.length ∧
    (i < v.length →
      (archMergeI src k0 v)[i]? =
        some (if fBit k0 i then v.getD i 0 else src.getD i 0)) ∧
    archMergeI v k0 v = v ∧
    (archZeroM k0 v).length = v.length ∧
    (i < v.length →
      (archZeroM k0 v)[i]? =
        some (if fBit k0 i then v.getD i 0 else 0)) ∧
    archMergeI [] k0 v = archZeroM k0 v := by
  have hmergeLen : (archMergeI src k0 v).length = v.length := by
    unfold archMergeI
    rw [List.length_map, List.length_range]
  have hmergeGet : ∀ (s : List Nat) (j : Nat), (archMergeI s k0 v)[j]? =
      if j < v.length then
        some (if fBit k0 j then v.getD j 0 else s.getD j 0)
      else none := by
    intro s j
    unfold archMergeI
    rw [fRangeMap_get?]
  have hzeroLen : (archZeroM k0 v).length = v.length := by
    unfold archZeroM
    rw [List.length_map, List.length_range]
  have hzeroGet : ∀ (j : Nat), (archZeroM k0 v)[j]? =
      if j < v.length then
        some (if fBit k0 j then v.getD j 0 else 0)
      else none := by
    intro j
    unfold archZeroM
    rw [fRangeMap_get?]
  have hself : archMergeI v k0 v = v := by
    apply List.ext_getElem?
    intro j
    rw [hmergeGet v j]
    by_cases hj : j < v.length
    · rw [ite_eq_left hj, List.getElem?_eq_getElem hj]
      by_cases hb : fBit k0 j = true
      · rw [ite_eq_left hb]
        simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj]
      · rw [ite_eq_right hb]
        simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj]
    · rw [ite_eq_right hj, List.getElem?_eq_none (by omega)]
  have heq : archMergeI [] k0 v = archZeroM k0 v := by
    apply List.ext_getElem?
    intro j
    rw [hmergeGet [] j, hzeroGet j]
    by_cases hj : j < v.length
    · rw [ite_eq_left hj, ite_eq_left hj]
      by_cases hb : fBit k0 j = true
      · rw [ite_eq_left hb, ite_eq_left hb]
      · rw [ite_eq_right hb, ite_eq_right hb]
        simp
    · rw [ite_eq_right hj, ite_eq_right hj]
  constructor
  · exact hmergeLen
  constructor
  · intro hi
    rw [hmergeGet src i, ite_eq_left hi]
  constructor
  · exact hself
  constructor
  · exact hzeroLen
  constructor
  · intro hi
    rw [hzeroGet i, ite_eq_left hi]
  · exact heq

/-- `arch_e_abd(x, y, w, signed)`: low-`w`-bit absolute difference. -/
def archAbdU (x y w : Nat) : Nat :=
  if fUxW y w ≤ fUxW x w then fUxW x w - fUxW y w else fUxW y w - fUxW x w

def archAbdS (x y w : Nat) : Nat :=
  Int.natAbs (fSxW x w - fSxW y w)

theorem archAbd_laws (x y w : Nat) :
    archAbdU x y w < 2 ^ w ∧
    archAbdU x y w = archAbdU y x w ∧
    archAbdU x x w = 0 ∧
    (archAbdU x y w = 0 ↔ fUxW x w = fUxW y w) ∧
    archAbdS x y w < 2 ^ w ∧
    archAbdS x y w = archAbdS y x w ∧
    archAbdS x x w = 0 := by
  have hx := fUxW_lt x w
  have hy := fUxW_lt y w
  have hu1 : archAbdU x y w < 2 ^ w := by
    unfold archAbdU
    by_cases h : fUxW y w ≤ fUxW x w
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  have hu2 : archAbdU x y w = archAbdU y x w := by
    unfold archAbdU
    by_cases h : fUxW y w ≤ fUxW x w
    · have hxle : fUxW x w ≤ fUxW y w ∨ fUxW y w < fUxW x w := by omega
      rcases hxle with hxy | hlt
      · rw [ite_eq_left h, ite_eq_left hxy]
        omega
      · rw [ite_eq_left h, ite_eq_right (by omega)]
    · have hxy : fUxW x w ≤ fUxW y w := by omega
      rw [ite_eq_right h, ite_eq_left hxy]
  have hu3 : archAbdU x x w = 0 := by
    unfold archAbdU
    rw [ite_eq_left (Nat.le_refl _)]
    omega
  have hu4 : archAbdU x y w = 0 ↔ fUxW x w = fUxW y w := by
    constructor
    · intro hz
      unfold archAbdU at hz
      by_cases h : fUxW y w ≤ fUxW x w
      · rw [ite_eq_left h] at hz
        omega
      · rw [ite_eq_right h] at hz
        omega
    · intro heq
      unfold archAbdU
      rw [ite_eq_left (by omega)]
      omega
  have hsxBound : ∀ v : Nat,
      -((((2 ^ (w - 1) : Nat)) : Int)) ≤ fSxW v w ∧
        fSxW v w < ((((2 ^ (w - 1) : Nat)) : Int)) := by
    intro v
    by_cases hw0 : w = 0
    · subst w
      unfold fSxW
      rw [ite_eq_left rfl]
      decide
    · unfold fSxW
      have hwpos : 0 < w := by omega
      rw [ite_eq_right hw0]
      have hu : v % 2 ^ w < 2 ^ w := Nat.mod_lt v (Nat.two_pow_pos w)
      have hpnat : (2 : Nat) ^ w = 2 * 2 ^ (w - 1) := by
        calc (2 : Nat) ^ w = 2 ^ ((w - 1) + 1) := by congr 1; omega
          _ = 2 ^ (w - 1) * 2 := Nat.pow_succ _ _
          _ = 2 * 2 ^ (w - 1) := Nat.mul_comm _ _
      have hpint : (((2 ^ w : Nat)) : Int) =
          2 * ((((2 ^ (w - 1) : Nat)) : Int)) := by exact_mod_cast hpnat
      by_cases h : v % 2 ^ w < 2 ^ (w - 1)
      · rw [ite_eq_left h]
        constructor <;> omega
      · rw [ite_eq_right h]
        constructor <;> omega
  have hs1 : archAbdS x y w < 2 ^ w := by
    unfold archAbdS
    have ha := hsxBound x
    have hb := hsxBound y
    by_cases hw0 : w = 0
    · rw [hw0]
      have h0 : ∀ z, fSxW z 0 = 0 := by
        intro z
        unfold fSxW
        rw [ite_eq_left rfl]
      rw [h0 x, h0 y]
      decide
    · have hwpos : 0 < w := by omega
      have hpnat : (2 : Nat) ^ w = 2 * 2 ^ (w - 1) := by
        calc (2 : Nat) ^ w = 2 ^ ((w - 1) + 1) := by congr 1; omega
          _ = 2 ^ (w - 1) * 2 := Nat.pow_succ _ _
          _ = 2 * 2 ^ (w - 1) := Nat.mul_comm _ _
      have hpint : (((2 ^ w : Nat)) : Int) =
          2 * ((((2 ^ (w - 1) : Nat)) : Int)) := by exact_mod_cast hpnat
      have h1 : -((((2 ^ w : Nat)) : Int)) < fSxW x w - fSxW y w := by omega
      have h2 : fSxW x w - fSxW y w < (((2 ^ w : Nat)) : Int) := by omega
      rcases Int.natAbs_eq (fSxW x w - fSxW y w) with hh | hh
      · rw [← Int.ofNat_lt, ← hh]; exact h2
      · rw [← Int.ofNat_lt]
        have h1' : -((((2 ^ w : Nat)) : Int)) <
            -((((Int.natAbs (fSxW x w - fSxW y w)) : Nat) : Int)) := by
          rwa [hh] at h1
        omega
  have hs2 : archAbdS x y w = archAbdS y x w := by
    unfold archAbdS
    have hneg : fSxW y w - fSxW x w = -(fSxW x w - fSxW y w) := by omega
    rw [hneg, Int.natAbs_neg]
  have hs3 : archAbdS x x w = 0 := by
    unfold archAbdS
    simp
  exact ⟨hu1, hu2, hu3, hu4, hs1, hs2, hs3⟩

-- ===========================================================================
-- 2. loongv.x — cast/pad, concat/half ops, pick/insert, splat, mask result,
--    q_replve0
-- ===========================================================================

/-- `loongv_cast_pad_i(a, total)`: take `a` up to `total` lanes, zero pad. -/
def loongvCastPad (a : List Nat) (total : Nat) : List Nat :=
  (List.range total).map (fun i => a.getD i 0)

theorem loongvCastPad_laws (a : List Nat) (total i : Nat) :
    (loongvCastPad a total).length = total ∧
    ((loongvCastPad a total)[i]? =
      if i < total then some (a.getD i 0) else none) ∧
    loongvCastPad a a.length = a := by
  have hgetT : ∀ (t j : Nat), (loongvCastPad a t)[j]? =
      if j < t then some (a.getD j 0) else none := by
    intro t j
    unfold loongvCastPad
    rw [fRangeMap_get?]
  constructor
  · unfold loongvCastPad
    rw [List.length_map, List.length_range]
  constructor
  · exact hgetT total i
  · apply List.ext_getElem?
    intro j
    rw [hgetT a.length j]
    by_cases hj : j < a.length
    · rw [ite_eq_left hj, List.getElem?_eq_getElem hj]
      simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj]
    · rw [ite_eq_right hj, List.getElem?_eq_none (by omega)]

/-- `loongv_concat_i`: concatenation. -/
def loongvConcat (a b : List Nat) : List Nat := a ++ b

/-- `loongv_extract_half_i(a, hi)`: low or high half (floor length) of `a`. -/
def loongvExtractHalf (a : List Nat) (hi : Bool) : List Nat :=
  if hi then (a.drop (a.length / 2)).take (a.length / 2)
  else a.take (a.length / 2)

/-- `loongv_insert_half_i(a, b, hi)`: insert `b` into the low or high half
slot of `a`; the result always has length `a.length / 2 + b.length`. -/
def loongvInsertHalf (a b : List Nat) (hi : Bool) : List Nat :=
  if hi then a.take (a.length / 2) ++ b
  else b ++ (a.drop (a.length / 2)).take (a.length / 2)

theorem loongvConcatHalf_laws (a b : List Nat) (hi : Bool) (i : Nat) :
    (loongvConcat a b).length = a.length + b.length ∧
    (i < a.length → (loongvConcat a b)[i]? = a[i]?) ∧
    (a.length ≤ i → (loongvConcat a b)[i]? = b[i - a.length]?) ∧
    loongvConcat a [] = a ∧
    loongvConcat [] b = b ∧
    (loongvExtractHalf a hi).length = a.length / 2 ∧
    loongvExtractHalf a false = a.take (a.length / 2) ∧
    loongvExtractHalf a true = (a.drop (a.length / 2)).take (a.length / 2) ∧
    (loongvInsertHalf a b hi).length = a.length / 2 + b.length ∧
    loongvInsertHalf a b true = a.take (a.length / 2) ++ b ∧
    loongvInsertHalf a b false =
      b ++ (a.drop (a.length / 2)).take (a.length / 2) ∧
    (a.length % 2 = 0 → loongvInsertHalf a (loongvExtractHalf a hi) hi = a) := by
  constructor
  · unfold loongvConcat
    rw [List.length_append]
  constructor
  · intro hi
    unfold loongvConcat
    exact List.getElem?_append_left hi
  constructor
  · intro hi
    unfold loongvConcat
    rw [List.getElem?_append_right hi]
  constructor
  · unfold loongvConcat
    exact List.append_nil a
  constructor
  · unfold loongvConcat
    rfl
  constructor
  · unfold loongvExtractHalf
    by_cases hhi : hi = true
    · rw [ite_eq_left hhi, List.length_take, List.length_drop]
      exact Nat.min_eq_left (by omega)
    · rw [ite_eq_right hhi, List.length_take]
      exact Nat.min_eq_left (by omega)
  constructor
  · unfold loongvExtractHalf
    rw [ite_eq_right (by decide)]
  constructor
  · unfold loongvExtractHalf
    rw [ite_eq_left rfl]
  constructor
  · unfold loongvInsertHalf
    by_cases hhi : hi = true
    · rw [ite_eq_left hhi, List.length_append, List.length_take]
      have hmin : min (a.length / 2) a.length = a.length / 2 :=
        Nat.min_eq_left (by omega)
      rw [hmin]
    · rw [ite_eq_right hhi, List.length_append, List.length_take, List.length_drop]
      have hmin : min (a.length / 2) (a.length - a.length / 2) = a.length / 2 :=
        Nat.min_eq_left (by omega)
      rw [hmin]
      omega
  constructor
  · unfold loongvInsertHalf
    rw [ite_eq_left rfl]
  constructor
  · unfold loongvInsertHalf
    rw [ite_eq_right (by decide)]
  · intro heven
    have hdropTake : (a.drop (a.length / 2)).take (a.length / 2) =
        a.drop (a.length / 2) := by
      rw [List.take_of_length_le]
      rw [List.length_drop]
      omega
    have hsplit : a.take (a.length / 2) ++ a.drop (a.length / 2) = a :=
      List.take_append_drop (a.length / 2) a
    by_cases hhi : hi = true
    · unfold loongvInsertHalf loongvExtractHalf
      rw [ite_eq_left hhi, ite_eq_left hhi, hdropTake]
      exact hsplit
    · unfold loongvInsertHalf loongvExtractHalf
      rw [ite_eq_right hhi, ite_eq_right hhi, hdropTake]
      exact hsplit

/-- `loongv_pickve_i(a, imm)`: zero vector except lane 0 replaced by
`a[ux(imm, 32) % length]` (when nonempty). -/
def loongvPickve (a : List Nat) (imm : Nat) : List Nat :=
  if a.length = 0 then []
  else a.getD (fUxW imm 32 % a.length) 0 :: List.replicate (a.length - 1) 0

theorem loongvPickve_laws (a : List Nat) (imm : Nat) :
    (loongvPickve a imm).length = a.length ∧
    (a.length ≠ 0 →
      (loongvPickve a imm)[0]? =
          some (a.getD (fUxW imm 32 % a.length) 0) ∧
      (∀ j, 0 < j → j < a.length → (loongvPickve a imm)[j]? = some 0)) ∧
    (a.length = 0 → loongvPickve a imm = []) := by
  have hlen : (loongvPickve a imm).length = a.length := by
    unfold loongvPickve
    by_cases h0 : a.length = 0
    · rw [ite_eq_left h0, h0]
      rfl
    · rw [ite_eq_right h0]
      rw [List.length_cons, List.length_replicate]
      omega
  constructor
  · exact hlen
  constructor
  · intro hnz
    unfold loongvPickve
    rw [ite_eq_right hnz]
    constructor
    · rw [List.getElem?_cons_zero]
    · intro j hj0 hjlt
      cases j with
      | zero => omega
      | succ j' =>
        rw [List.getElem?_cons_succ, List.getElem?_replicate]
        have hlt' : j' < a.length - 1 := by omega
        rw [ite_eq_left hlt']
  · intro h0
    unfold loongvPickve
    rw [ite_eq_left h0]

/-- `loongv_insgr2vr(a, value, imm, w)`: insert `ux(value, w)` at
`ux(imm, 32) % length(a)` and mask every lane to `w` bits. -/
def loongvInsgr2vr (a : List Nat) (value imm w : Nat) : List Nat :=
  if a.length = 0 then []
  else
    let idx := fUxW imm 32 % a.length
    (List.range a.length).map (fun i =>
      if i = idx then fUxW value w else fUxW (a.getD i 0) w)

theorem loongvInsgr2vr_laws (a : List Nat) (value imm w : Nat) :
    (loongvInsgr2vr a value imm w).length = a.length ∧
    (a.length ≠ 0 →
      (loongvInsgr2vr a value imm w)[fUxW imm 32 % a.length]? =
          some (fUxW value w) ∧
      (∀ j, j < a.length → j ≠ fUxW imm 32 % a.length →
          (loongvInsgr2vr a value imm w)[j]? =
            some (fUxW (a.getD j 0) w)) ∧
      (∀ z ∈ loongvInsgr2vr a value imm w, z < 2 ^ w)) ∧
    (a.length = 0 → loongvInsgr2vr a value imm w = []) := by
  have hget : ∀ (hnz : a.length ≠ 0) (j : Nat),
      (loongvInsgr2vr a value imm w)[j]? =
        if j < a.length then
          some (if j = fUxW imm 32 % a.length then fUxW value w
                else fUxW (a.getD j 0) w)
        else none := by
    intro hnz j
    unfold loongvInsgr2vr
    rw [ite_eq_right hnz, fRangeMap_get?]
  have hlen : (loongvInsgr2vr a value imm w).length = a.length := by
    unfold loongvInsgr2vr
    by_cases h0 : a.length = 0
    · rw [ite_eq_left h0, h0]
      rfl
    · rw [ite_eq_right h0]
      rw [List.length_map, List.length_range]
  constructor
  · exact hlen
  constructor
  · intro hnz
    have hidx : fUxW imm 32 % a.length < a.length :=
      Nat.mod_lt _ (Nat.pos_of_ne_zero hnz)
    constructor
    · rw [hget hnz (fUxW imm 32 % a.length)]
      simp [hidx]
    constructor
    · intro j hjlt hjne
      rw [hget hnz j]
      simp [hjlt, hjne]
    · intro z hz
      rw [List.mem_iff_getElem?] at hz
      obtain ⟨j, hj⟩ := hz
      rw [hget hnz j] at hj
      by_cases hjlt : j < a.length
      · rw [ite_eq_left hjlt] at hj
        simp only [Option.some.injEq] at hj
        rw [← hj]
        by_cases heq : j = fUxW imm 32 % a.length
        · rw [ite_eq_left heq]
          exact fUxW_lt value w
        · rw [ite_eq_right heq]
          exact fUxW_lt _ w
      · rw [ite_eq_right hjlt] at hj
        contradiction
  · intro h0
    unfold loongvInsgr2vr
    rw [ite_eq_left h0]

/-- `loongv_splat_lanes(value, n, w)`: `n` copies of `ux(value, w)`. -/
def loongvSplatLanes (value n w : Nat) : List Nat :=
  List.replicate n (fUxW value w)

theorem loongvSplatLanes_laws (value n w i : Nat) :
    (loongvSplatLanes value n w).length = n ∧
    (i < n → (loongvSplatLanes value n w)[i]? = some (fUxW value w)) ∧
    (∀ z ∈ loongvSplatLanes value n w, z < 2 ^ w) ∧
    loongvSplatLanes value 0 w = [] := by
  have hget : ∀ j, (loongvSplatLanes value n w)[j]? =
      if j < n then some (fUxW value w) else none := by
    intro j
    unfold loongvSplatLanes
    rw [List.getElem?_replicate]
  constructor
  · unfold loongvSplatLanes
    rw [List.length_replicate]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  constructor
  · intro z hz
    unfold loongvSplatLanes at hz
    rw [List.mem_replicate] at hz
    obtain ⟨_, hz⟩ := hz
    rw [hz]
    exact fUxW_lt value w
  · unfold loongvSplatLanes
    rfl

/-- `arch_ushr(v, s, 64)` for nonnegative `v` and `s`. -/
def loongvUshr64 (v s : Nat) : Nat :=
  if s = 0 then fUxW v 64
  else if 64 ≤ s then 0
  else (v / 2 ^ s) % 2 ^ (64 - s)

/-- `loongv_mask_result(mask_bits, n_lanes, w)`: extract `w`-bit lane `k`
from bits `k*w` of the mask. -/
def loongvMaskResult (mask_bits n_lanes w : Nat) : List Nat :=
  (List.range n_lanes).map (fun k =>
    fUxW (loongvUshr64 mask_bits (k * w)) w)

theorem loongvMaskResult_laws (mask_bits n_lanes w i : Nat) :
    (loongvMaskResult mask_bits n_lanes w).length = n_lanes ∧
    (i < n_lanes →
      (loongvMaskResult mask_bits n_lanes w)[i]? =
        some (fUxW (loongvUshr64 mask_bits (i * w)) w)) ∧
    (∀ z ∈ loongvMaskResult mask_bits n_lanes w, z < 2 ^ w) := by
  have hget : ∀ j, (loongvMaskResult mask_bits n_lanes w)[j]? =
      if j < n_lanes then
        some (fUxW (loongvUshr64 mask_bits (j * w)) w)
      else none := by
    intro j
    unfold loongvMaskResult
    rw [fRangeMap_get?]
  constructor
  · unfold loongvMaskResult
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hget j] at hj
    by_cases hjlt : j < n_lanes
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact fUxW_lt _ w
    · rw [ite_eq_right hjlt] at hj
      contradiction

/-- Pair-repeat helper for `loongv_q_replve0`. -/
def loongvQReplveAux (x0 x1 : Nat) : Nat → List Nat
  | 0 => []
  | n + 1 => x0 :: x1 :: loongvQReplveAux x0 x1 n

/-- `loongv_q_replve0(a)`: repeat lanes `[a[0], a[1]]` `floor(length/2)`
times (the source reads `a[0]`/`a[1]` twice per loop iteration). -/
def loongvQReplve0 (a : List Nat) : List Nat :=
  loongvQReplveAux (a.getD 0 0) (a.getD 1 0) (a.length / 2)

theorem loongvQReplve0_laws (a : List Nat) (j : Nat) :
    (loongvQReplve0 a).length = 2 * (a.length / 2) ∧
    (j < a.length / 2 →
      (loongvQReplve0 a)[2 * j]? = some (a.getD 0 0) ∧
      (loongvQReplve0 a)[2 * j + 1]? = some (a.getD 1 0)) ∧
    (a.length < 2 → loongvQReplve0 a = []) := by
  have hauxLen : ∀ (n x0 x1 : Nat),
      (loongvQReplveAux x0 x1 n).length = 2 * n := by
    intro n
    induction n with
    | zero =>
      intro x0 x1
      rfl
    | succ n ih =>
      intro x0 x1
      unfold loongvQReplveAux
      simp only [List.length_cons]
      rw [ih x0 x1]
      omega
  have hauxGet : ∀ (n x0 x1 j : Nat), j < n →
      (loongvQReplveAux x0 x1 n)[2 * j]? = some x0 ∧
      (loongvQReplveAux x0 x1 n)[2 * j + 1]? = some x1 := by
    intro n
    induction n with
    | zero =>
      intro x0 x1 j hj
      omega
    | succ n ih =>
      intro x0 x1 j hj
      cases j with
      | zero =>
        unfold loongvQReplveAux
        constructor
        · rw [Nat.mul_zero, List.getElem?_cons_zero]
        · rw [Nat.mul_zero, List.getElem?_cons_succ, List.getElem?_cons_zero]
      | succ j' =>
        have hj' : j' < n := by omega
        have hrec := ih x0 x1 j' hj'
        unfold loongvQReplveAux
        have h1 : 2 * (j' + 1) = (2 * j' + 1) + 1 := by omega
        have h2 : 2 * (j' + 1) + 1 = (2 * j' + 2) + 1 := by omega
        have h3 : 2 * j' + 2 = (2 * j' + 1) + 1 := by omega
        constructor
        · rw [h1, List.getElem?_cons_succ, List.getElem?_cons_succ, hrec.1]
        · rw [h2, List.getElem?_cons_succ, h3, List.getElem?_cons_succ, hrec.2]
  constructor
  · unfold loongvQReplve0
    exact hauxLen (a.length / 2) (a.getD 0 0) (a.getD 1 0)
  constructor
  · intro hj
    unfold loongvQReplve0
    exact hauxGet (a.length / 2) (a.getD 0 0) (a.getD 1 0) j hj
  · intro hlt
    unfold loongvQReplve0
    have hzero : a.length / 2 = 0 := by omega
    rw [hzero]
    rfl

-- ===========================================================================
-- 3. x86half.x — index fetch, masked permutes, complex merge/zero, byte packs
-- ===========================================================================

/-- `x86half_lane16`/`x86half_hget`: direct 16-bit lane when `nlanes` fits in
`v`, otherwise packed two-16-bit lanes in `v[i/2]`; fallback 0. -/
def x86HGet (v : List Nat) (i nlanes : Nat) : Nat :=
  if nlanes ≤ v.length ∧ i < v.length then v.getD i 0 % 65536
  else
    let j := i / 2
    if j < v.length then
      if i % 2 = 0 then v.getD j 0 % 65536
      else (v.getD j 0 / 65536) % 65536
    else 0

/-- `x86half_idx_at(idx, i, n)`: fetch a 16-bit lane from direct or packed
index vector. -/
def x86IdxAt (idx : List Nat) (i n : Nat) : Nat :=
  if n ≤ idx.length then
    if i < idx.length then idx.getD i 0 % 65536 else 0
  else
    let j := i / 2
    if j < idx.length then
      if i % 2 = 0 then idx.getD j 0 % 65536
      else (idx.getD j 0 / 65536) % 65536
    else 0

theorem x86IdxAt_laws (idx : List Nat) (i n : Nat) :
    x86IdxAt idx i n < 65536 ∧
    (n ≤ idx.length → i < idx.length →
      x86IdxAt idx i n = idx.getD i 0 % 65536) ∧
    (n ≤ idx.length → idx.length ≤ i → x86IdxAt idx i n = 0) ∧
    (idx.length < n → i / 2 < idx.length → i % 2 = 0 →
      x86IdxAt idx i n = idx.getD (i / 2) 0 % 65536) ∧
    (idx.length < n → i / 2 < idx.length → i % 2 ≠ 0 →
      x86IdxAt idx i n = (idx.getD (i / 2) 0 / 65536) % 65536) ∧
    (idx.length < n → idx.length ≤ i / 2 → x86IdxAt idx i n = 0) := by
  constructor
  · unfold x86IdxAt
    by_cases h1 : n ≤ idx.length
    · rw [ite_eq_left h1]
      by_cases h2 : i < idx.length
      · rw [ite_eq_left h2]
        exact Nat.mod_lt _ (by decide)
      · rw [ite_eq_right h2]
        decide
    · rw [ite_eq_right h1]
      by_cases h2 : i / 2 < idx.length
      · rw [ite_eq_left h2]
        by_cases h3 : i % 2 = 0
        · rw [ite_eq_left h3]
          exact Nat.mod_lt _ (by decide)
        · rw [ite_eq_right h3]
          exact Nat.mod_lt _ (by decide)
      · rw [ite_eq_right h2]
        decide
  constructor
  · intro h1 h2
    unfold x86IdxAt
    rw [ite_eq_left h1, ite_eq_left h2]
  constructor
  · intro h1 h2
    unfold x86IdxAt
    rw [ite_eq_left h1, ite_eq_right (by omega)]
  constructor
  · intro h1 h2 h3
    unfold x86IdxAt
    have h1' : ¬ n ≤ idx.length := by omega
    rw [ite_eq_right h1', ite_eq_left h2, ite_eq_left h3]
  constructor
  · intro h1 h2 h3
    unfold x86IdxAt
    have h1' : ¬ n ≤ idx.length := by omega
    rw [ite_eq_right h1', ite_eq_left h2, ite_eq_right h3]
  · intro h1 h2
    unfold x86IdxAt
    have h1' : ¬ n ≤ idx.length := by omega
    rw [ite_eq_right h1', ite_eq_right (by omega)]

/-- `x86half_permutexvar(idx, a, n)`: `n` lanes selected from `a` by
`idx_at(idx, i, n) & (n - 1)`. -/
def x86Permutexvar (idx a : List Nat) (n : Nat) : List Nat :=
  (List.range n).map (fun i =>
    x86HGet a (x86IdxAt idx i n &&& (n - 1)) n)

/-- `x86half_permutex2var(a, idx, b, n)`: like `permutexvar` over the
concatenation of `a` and `b`, with mask `2*n - 1`. -/
def x86Permutex2var (idx a b : List Nat) (n : Nat) : List Nat :=
  (List.range n).map (fun i =>
    let k := x86IdxAt idx i n &&& (2 * n - 1)
    if k < n then x86HGet a k n else x86HGet b (k - n) n)

theorem x86Permutex_laws (idx a b : List Nat) (n i : Nat) :
    (x86Permutexvar idx a n).length = n ∧
    (i < n →
      (x86Permutexvar idx a n)[i]? =
        some (x86HGet a (x86IdxAt idx i n &&& (n - 1)) n)) ∧
    (∀ z ∈ x86Permutexvar idx a n, z < 65536) ∧
    (x86Permutex2var idx a b n).length = n ∧
    (i < n →
      (x86Permutex2var idx a b n)[i]? =
        some (if (x86IdxAt idx i n &&& (2 * n - 1)) < n then
          x86HGet a (x86IdxAt idx i n &&& (2 * n - 1)) n
        else
          x86HGet b ((x86IdxAt idx i n &&& (2 * n - 1)) - n) n)) ∧
    (∀ z ∈ x86Permutex2var idx a b n, z < 65536) := by
  have hgetLt : ∀ (v : List Nat) (j nl : Nat), x86HGet v j nl < 65536 := by
    intro v j nl
    unfold x86HGet
    by_cases h1 : nl ≤ v.length ∧ j < v.length
    · rw [ite_eq_left h1]
      exact Nat.mod_lt _ (by decide)
    · rw [ite_eq_right h1]
      by_cases h2 : j / 2 < v.length
      · rw [ite_eq_left h2]
        by_cases h3 : j % 2 = 0
        · rw [ite_eq_left h3]
          exact Nat.mod_lt _ (by decide)
        · rw [ite_eq_right h3]
          exact Nat.mod_lt _ (by decide)
      · rw [ite_eq_right h2]
        decide
  have hvarGet : ∀ j, (x86Permutexvar idx a n)[j]? =
      if j < n then
        some (x86HGet a (x86IdxAt idx j n &&& (n - 1)) n)
      else none := by
    intro j
    unfold x86Permutexvar
    rw [fRangeMap_get?]
  have hvar2Get : ∀ j, (x86Permutex2var idx a b n)[j]? =
      if j < n then
        some (let k := x86IdxAt idx j n &&& (2 * n - 1)
          if k < n then x86HGet a k n else x86HGet b (k - n) n)
      else none := by
    intro j
    unfold x86Permutex2var
    rw [fRangeMap_get?]
  constructor
  · unfold x86Permutexvar
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hvarGet i, ite_eq_left hi]
  constructor
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hvarGet j] at hj
    by_cases hjlt : j < n
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact hgetLt a _ n
    · rw [ite_eq_right hjlt] at hj
      contradiction
  constructor
  · unfold x86Permutex2var
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hvar2Get i, ite_eq_left hi]
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hvar2Get j] at hj
    by_cases hjlt : j < n
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      by_cases hk : (x86IdxAt idx j n &&& (2 * n - 1)) < n
      · rw [ite_eq_left hk]
        exact hgetLt a _ n
      · rw [ite_eq_right hk]
        exact hgetLt b _ n
    · rw [ite_eq_right hjlt] at hj
      contradiction

/-- Pair-processing helper for `x86half_cmerge`. -/
def x86MergeAux (src res : List Nat) (k n : Nat) : Nat → Nat → List Nat
  | 0, _ => []
  | fuel + 1, d =>
      (if fBit k d then x86HGet res (2 * d) n else x86HGet src (2 * d) n) ::
      (if fBit k d then x86HGet res (2 * d + 1) n else x86HGet src (2 * d + 1) n) ::
      x86MergeAux src res k n fuel (d + 1)

/-- `x86half_cmerge(src, k, res, n)`: lane-pair merge controlled by mask `k`. -/
def x86Cmerge (src : List Nat) (k : Nat) (res : List Nat) (n : Nat) : List Nat :=
  x86MergeAux src res k n (n / 2) 0

theorem x86Cmerge_laws (src res : List Nat) (k n j : Nat) :
    (x86Cmerge src k res n).length = 2 * (n / 2) ∧
    (j < n / 2 →
      (x86Cmerge src k res n)[2 * j]? =
          some (if fBit k j then x86HGet res (2 * j) n
                else x86HGet src (2 * j) n) ∧
      (x86Cmerge src k res n)[2 * j + 1]? =
          some (if fBit k j then x86HGet res (2 * j + 1) n
                else x86HGet src (2 * j + 1) n)) ∧
    (∀ z ∈ x86Cmerge src k res n, z < 65536) := by
  have hgetLt : ∀ (v : List Nat) (t nl : Nat), x86HGet v t nl < 65536 := by
    intro v t nl
    unfold x86HGet
    by_cases h1 : nl ≤ v.length ∧ t < v.length
    · rw [ite_eq_left h1]
      exact Nat.mod_lt _ (by decide)
    · rw [ite_eq_right h1]
      by_cases h2 : t / 2 < v.length
      · rw [ite_eq_left h2]
        by_cases h3 : t % 2 = 0
        · rw [ite_eq_left h3]
          exact Nat.mod_lt _ (by decide)
        · rw [ite_eq_right h3]
          exact Nat.mod_lt _ (by decide)
      · rw [ite_eq_right h2]
        decide
  have hauxLen : ∀ (fuel d : Nat),
      (x86MergeAux src res k n fuel d).length = 2 * fuel := by
    intro fuel
    induction fuel with
    | zero =>
      intro d
      rfl
    | succ fuel ih =>
      intro d
      unfold x86MergeAux
      simp only [List.length_cons]
      rw [ih (d + 1)]
      omega
  have hauxGet : ∀ (fuel d j : Nat), j < fuel →
      (x86MergeAux src res k n fuel d)[2 * j]? =
          some (if fBit k (d + j) then x86HGet res (2 * (d + j)) n
                else x86HGet src (2 * (d + j)) n) ∧
      (x86MergeAux src res k n fuel d)[2 * j + 1]? =
          some (if fBit k (d + j) then x86HGet res (2 * (d + j) + 1) n
                else x86HGet src (2 * (d + j) + 1) n) := by
    intro fuel
    induction fuel with
    | zero =>
      intro d j hj
      omega
    | succ fuel ih =>
      intro d j hj
      cases j with
      | zero =>
        unfold x86MergeAux
        constructor
        · rw [Nat.mul_zero, List.getElem?_cons_zero]
          have hd : d + 0 = d := by omega
          rw [hd]
        · rw [Nat.mul_zero, List.getElem?_cons_succ, List.getElem?_cons_zero]
          have hd : d + 0 = d := by omega
          rw [hd]
      | succ j' =>
        have hj' : j' < fuel := by omega
        have hrec := ih (d + 1) j' hj'
        unfold x86MergeAux
        have h1 : 2 * (j' + 1) = (2 * j' + 1) + 1 := by omega
        have h2 : 2 * (j' + 1) + 1 = (2 * j' + 2) + 1 := by omega
        have h3 : 2 * j' + 2 = (2 * j' + 1) + 1 := by omega
        have hoff : d + (j' + 1) = (d + 1) + j' := by omega
        constructor
        · rw [h1, List.getElem?_cons_succ, List.getElem?_cons_succ, hrec.1, hoff]
        · rw [h2, List.getElem?_cons_succ, h3, List.getElem?_cons_succ,
            hrec.2, hoff]
  have hauxMem : ∀ (fuel d : Nat), ∀ z ∈ x86MergeAux src res k n fuel d,
      z < 65536 := by
    intro fuel
    induction fuel with
    | zero =>
      intro d z hz
      cases hz
    | succ fuel ih =>
      intro d z hz
      unfold x86MergeAux at hz
      simp only [List.mem_cons] at hz
      rcases hz with hz | hz | hz
      · rw [hz]
        by_cases hb : fBit k d = true
        · rw [ite_eq_left hb]
          exact hgetLt res _ n
        · rw [ite_eq_right hb]
          exact hgetLt src _ n
      · rw [hz]
        by_cases hb : fBit k d = true
        · rw [ite_eq_left hb]
          exact hgetLt res _ n
        · rw [ite_eq_right hb]
          exact hgetLt src _ n
      · exact ih (d + 1) z hz
  constructor
  · unfold x86Cmerge
    exact hauxLen (n / 2) 0
  constructor
  · intro hj
    have hg := hauxGet (n / 2) 0 j hj
    simp only [Nat.zero_add] at hg
    unfold x86Cmerge
    exact hg
  · intro z hz
    unfold x86Cmerge at hz
    exact hauxMem (n / 2) 0 z hz

/-- Pair-processing helper for `x86half_czero` (masked zeroing). -/
def x86ZeroAux (res : List Nat) (k n : Nat) : Nat → Nat → List Nat
  | 0, _ => []
  | fuel + 1, d =>
      (if fBit k d then x86HGet res (2 * d) n else 0) ::
      (if fBit k d then x86HGet res (2 * d + 1) n else 0) ::
      x86ZeroAux res k n fuel (d + 1)

/-- `x86half_czero(k, res, n)`: keep lane pairs of `res` where mask bit set,
replace other pairs by 0. -/
def x86Czero (k : Nat) (res : List Nat) (n : Nat) : List Nat :=
  x86ZeroAux res k n (n / 2) 0

theorem x86Czero_laws (res : List Nat) (k n j : Nat) :
    (x86Czero k res n).length = 2 * (n / 2) ∧
    (j < n / 2 →
      (x86Czero k res n)[2 * j]? =
          some (if fBit k j then x86HGet res (2 * j) n else 0) ∧
      (x86Czero k res n)[2 * j + 1]? =
          some (if fBit k j then x86HGet res (2 * j + 1) n else 0)) ∧
    (∀ z ∈ x86Czero k res n, z < 65536) := by
  have hgetLt : ∀ (v : List Nat) (t nl : Nat), x86HGet v t nl < 65536 := by
    intro v t nl
    unfold x86HGet
    by_cases h1 : nl ≤ v.length ∧ t < v.length
    · rw [ite_eq_left h1]
      exact Nat.mod_lt _ (by decide)
    · rw [ite_eq_right h1]
      by_cases h2 : t / 2 < v.length
      · rw [ite_eq_left h2]
        by_cases h3 : t % 2 = 0
        · rw [ite_eq_left h3]
          exact Nat.mod_lt _ (by decide)
        · rw [ite_eq_right h3]
          exact Nat.mod_lt _ (by decide)
      · rw [ite_eq_right h2]
        decide
  have hauxLen : ∀ (fuel d : Nat),
      (x86ZeroAux res k n fuel d).length = 2 * fuel := by
    intro fuel
    induction fuel with
    | zero =>
      intro d
      rfl
    | succ fuel ih =>
      intro d
      unfold x86ZeroAux
      simp only [List.length_cons]
      rw [ih (d + 1)]
      omega
  have hauxGet : ∀ (fuel d j : Nat), j < fuel →
      (x86ZeroAux res k n fuel d)[2 * j]? =
          some (if fBit k (d + j) then x86HGet res (2 * (d + j)) n else 0) ∧
      (x86ZeroAux res k n fuel d)[2 * j + 1]? =
          some (if fBit k (d + j) then x86HGet res (2 * (d + j) + 1) n else 0) := by
    intro fuel
    induction fuel with
    | zero =>
      intro d j hj
      omega
    | succ fuel ih =>
      intro d j hj
      cases j with
      | zero =>
        unfold x86ZeroAux
        constructor
        · rw [Nat.mul_zero, List.getElem?_cons_zero]
          have hd : d + 0 = d := by omega
          rw [hd]
        · rw [Nat.mul_zero, List.getElem?_cons_succ, List.getElem?_cons_zero]
          have hd : d + 0 = d := by omega
          rw [hd]
      | succ j' =>
        have hj' : j' < fuel := by omega
        have hrec := ih (d + 1) j' hj'
        unfold x86ZeroAux
        have h1 : 2 * (j' + 1) = (2 * j' + 1) + 1 := by omega
        have h2 : 2 * (j' + 1) + 1 = (2 * j' + 2) + 1 := by omega
        have h3 : 2 * j' + 2 = (2 * j' + 1) + 1 := by omega
        have hoff : d + (j' + 1) = (d + 1) + j' := by omega
        constructor
        · rw [h1, List.getElem?_cons_succ, List.getElem?_cons_succ, hrec.1, hoff]
        · rw [h2, List.getElem?_cons_succ, h3, List.getElem?_cons_succ,
            hrec.2, hoff]
  have hauxMem : ∀ (fuel d : Nat), ∀ z ∈ x86ZeroAux res k n fuel d,
      z < 65536 := by
    intro fuel
    induction fuel with
    | zero =>
      intro d z hz
      cases hz
    | succ fuel ih =>
      intro d z hz
      unfold x86ZeroAux at hz
      simp only [List.mem_cons] at hz
      rcases hz with hz | hz | hz
      · rw [hz]
        by_cases hb : fBit k d = true
        · rw [ite_eq_left hb]
          exact hgetLt res _ n
        · rw [ite_eq_right hb]
          decide
      · rw [hz]
        by_cases hb : fBit k d = true
        · rw [ite_eq_left hb]
          exact hgetLt res _ n
        · rw [ite_eq_right hb]
          decide
      · exact ih (d + 1) z hz
  constructor
  · unfold x86Czero
    exact hauxLen (n / 2) 0
  constructor
  · intro hj
    have hg := hauxGet (n / 2) 0 j hj
    simp only [Nat.zero_add] at hg
    unfold x86Czero
    exact hg
  · intro z hz
    unfold x86Czero at hz
    exact hauxMem (n / 2) 0 z hz

/-- `x86half_vec_bytes(v, nbytes)`: low bytes of `v` when `v` is at least
`nbytes` long, otherwise bytes extracted little-endian from 32-bit words. -/
def x86VecBytes (v : List Nat) (nbytes : Nat) : List Nat :=
  (List.range nbytes).map (fun i =>
    if nbytes ≤ v.length then v.getD i 0 % 256
    else (v.getD (i / 4) 0 / 2 ^ (8 * (i % 4))) % 256)

theorem x86VecBytes_laws (v : List Nat) (nbytes i : Nat) :
    (x86VecBytes v nbytes).length = nbytes ∧
    (i < nbytes →
      (x86VecBytes v nbytes)[i]? =
        some (if nbytes ≤ v.length then v.getD i 0 % 256
              else (v.getD (i / 4) 0 / 2 ^ (8 * (i % 4))) % 256)) ∧
    (∀ z ∈ x86VecBytes v nbytes, z < 256) := by
  have hget : ∀ j, (x86VecBytes v nbytes)[j]? =
      if j < nbytes then
        some (if nbytes ≤ v.length then v.getD j 0 % 256
              else (v.getD (j / 4) 0 / 2 ^ (8 * (j % 4))) % 256)
      else none := by
    intro j
    unfold x86VecBytes
    rw [fRangeMap_get?]
  constructor
  · unfold x86VecBytes
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hget j] at hj
    by_cases hjlt : j < nbytes
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      by_cases hb : nbytes ≤ v.length
      · rw [ite_eq_left hb]
        exact Nat.mod_lt _ (by decide)
      · rw [ite_eq_right hb]
        exact Nat.mod_lt _ (by decide)
    · rw [ite_eq_right hjlt] at hj
      contradiction

/-- `x86half_list_i` byte lookup with nonnegative index and fallback 0. -/
def x86ByteAt (bs : List Nat) (i : Nat) : Nat :=
  bs.getD i 0 % 256

/-- `x86half_bytes_dwords(bs, nbytes)`: pack groups of four bytes
little-endian into 32-bit dwords. -/
def x86BytesDwords (bs : List Nat) (nbytes : Nat) : List Nat :=
  (List.range (nbytes / 4)).map (fun i =>
    (x86ByteAt bs (4 * i) + x86ByteAt bs (4 * i + 1) * 2 ^ 8 +
      x86ByteAt bs (4 * i + 2) * 2 ^ 16 +
      x86ByteAt bs (4 * i + 3) * 2 ^ 24) % 2 ^ 32)

theorem x86BytesDwords_laws (bs : List Nat) (nbytes i : Nat) :
    (x86BytesDwords bs nbytes).length = nbytes / 4 ∧
    (i < nbytes / 4 →
      (x86BytesDwords bs nbytes)[i]? =
        some ((x86ByteAt bs (4 * i) + x86ByteAt bs (4 * i + 1) * 2 ^ 8 +
          x86ByteAt bs (4 * i + 2) * 2 ^ 16 +
          x86ByteAt bs (4 * i + 3) * 2 ^ 24) % 2 ^ 32)) ∧
    (∀ z ∈ x86BytesDwords bs nbytes, z < 2 ^ 32) := by
  have hget : ∀ j, (x86BytesDwords bs nbytes)[j]? =
      if j < nbytes / 4 then
        some ((x86ByteAt bs (4 * j) + x86ByteAt bs (4 * j + 1) * 2 ^ 8 +
          x86ByteAt bs (4 * j + 2) * 2 ^ 16 +
          x86ByteAt bs (4 * j + 3) * 2 ^ 24) % 2 ^ 32)
      else none := by
    intro j
    unfold x86BytesDwords
    rw [fRangeMap_get?]
  constructor
  · unfold x86BytesDwords
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hget j] at hj
    by_cases hjlt : j < nbytes / 4
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact Nat.mod_lt _ (by decide)
    · rw [ite_eq_right hjlt] at hj
      contradiction

-- ===========================================================================
-- 4. aarch64.x — zip/uzp/trn shuffles, clasta/clastb, compact, hist, bitreduce
-- ===========================================================================

/-- Interleaving helper: emits `(a[start+t], b[start+t])` for `t < k`. -/
def a64ZipFrom (a b : List Nat) (w : Nat) (start : Nat) : Nat → List Nat
  | 0 => []
  | k + 1 =>
      fUxW (a.getD start 0) w :: fUxW (b.getD start 0) w ::
      a64ZipFrom a b w (start + 1) k

/-- `aarch64_vzip1_i`: interleave low halves (`min a.len/2 b.len` pairs). -/
def a64Vzip1 (a b : List Nat) (w : Nat) : List Nat :=
  a64ZipFrom a b w 0 (min (a.length / 2) b.length)

/-- `aarch64_vzip2_i`: source starts at `a.length / 2`, stops when
`i < a.length` and `i - half < b.length`, but reads `b[i]` (not
`b[i - half]`); modelled faithfully with `getD` fallback 0. -/
def a64Vzip2 (a b : List Nat) (w : Nat) : List Nat :=
  a64ZipFrom a b w (a.length / 2)
    (min (a.length - a.length / 2) b.length)

theorem a64Vzip_laws (a b : List Nat) (w j : Nat) :
    (a64Vzip1 a b w).length = 2 * min (a.length / 2) b.length ∧
    (j < min (a.length / 2) b.length →
      (a64Vzip1 a b w)[2 * j]? =
          some (fUxW (a.getD j 0) w) ∧
      (a64Vzip1 a b w)[2 * j + 1]? =
          some (fUxW (b.getD j 0) w)) ∧
    (∀ z ∈ a64Vzip1 a b w, z < 2 ^ w) ∧
    (a64Vzip2 a b w).length =
      2 * min (a.length - a.length / 2) b.length ∧
    (j < min (a.length - a.length / 2) b.length →
      (a64Vzip2 a b w)[2 * j]? =
          some (fUxW (a.getD (a.length / 2 + j) 0) w) ∧
      (a64Vzip2 a b w)[2 * j + 1]? =
          some (fUxW (b.getD (a.length / 2 + j) 0) w)) ∧
    (∀ z ∈ a64Vzip2 a b w, z < 2 ^ w) := by
  have hlen : ∀ (k start : Nat),
      (a64ZipFrom a b w start k).length = 2 * k := by
    intro k
    induction k with
    | zero =>
      intro start
      rfl
    | succ k ih =>
      intro start
      unfold a64ZipFrom
      simp only [List.length_cons]
      rw [ih (start + 1)]
      omega
  have hget : ∀ (k start j : Nat), j < k →
      (a64ZipFrom a b w start k)[2 * j]? =
          some (fUxW (a.getD (start + j) 0) w) ∧
      (a64ZipFrom a b w start k)[2 * j + 1]? =
          some (fUxW (b.getD (start + j) 0) w) := by
    intro k
    induction k with
    | zero =>
      intro start j hj
      omega
    | succ k ih =>
      intro start j hj
      cases j with
      | zero =>
        unfold a64ZipFrom
        constructor
        · rw [Nat.mul_zero, List.getElem?_cons_zero]
          have hd : start + 0 = start := by omega
          rw [hd]
        · rw [Nat.mul_zero, List.getElem?_cons_succ, List.getElem?_cons_zero]
          have hd : start + 0 = start := by omega
          rw [hd]
      | succ j' =>
        have hj' : j' < k := by omega
        have hrec := ih (start + 1) j' hj'
        unfold a64ZipFrom
        have h1 : 2 * (j' + 1) = (2 * j' + 1) + 1 := by omega
        have h2 : 2 * (j' + 1) + 1 = (2 * j' + 2) + 1 := by omega
        have h3 : 2 * j' + 2 = (2 * j' + 1) + 1 := by omega
        have hoff : start + (j' + 1) = (start + 1) + j' := by omega
        constructor
        · rw [h1, List.getElem?_cons_succ, List.getElem?_cons_succ, hrec.1, hoff]
        · rw [h2, List.getElem?_cons_succ, h3, List.getElem?_cons_succ,
            hrec.2, hoff]
  have hmem : ∀ (k start : Nat), ∀ z ∈ a64ZipFrom a b w start k, z < 2 ^ w := by
    intro k
    induction k with
    | zero =>
      intro start z hz
      cases hz
    | succ k ih =>
      intro start z hz
      unfold a64ZipFrom at hz
      simp only [List.mem_cons] at hz
      rcases hz with hz | hz | hz
      · rw [hz]
        exact fUxW_lt _ w
      · rw [hz]
        exact fUxW_lt _ w
      · exact ih (start + 1) z hz
  have h1get : ∀ (j : Nat), j < min (a.length / 2) b.length →
      (a64Vzip1 a b w)[2 * j]? = some (fUxW (a.getD j 0) w) ∧
      (a64Vzip1 a b w)[2 * j + 1]? = some (fUxW (b.getD j 0) w) := by
    intro j hj
    unfold a64Vzip1
    have hrec := hget (min (a.length / 2) b.length) 0 j hj
    simpa [Nat.zero_add] using hrec
  have h2get : ∀ (j : Nat), j < min (a.length - a.length / 2) b.length →
      (a64Vzip2 a b w)[2 * j]? =
          some (fUxW (a.getD (a.length / 2 + j) 0) w) ∧
      (a64Vzip2 a b w)[2 * j + 1]? =
          some (fUxW (b.getD (a.length / 2 + j) 0) w) := by
    intro j hj
    unfold a64Vzip2
    exact hget (min (a.length - a.length / 2) b.length) (a.length / 2) j hj
  constructor
  · unfold a64Vzip1
    exact hlen _ 0
  constructor
  · intro hj
    exact h1get j hj
  constructor
  · intro z hz
    unfold a64Vzip1 at hz
    exact hmem _ 0 z hz
  constructor
  · unfold a64Vzip2
    exact hlen _ (a.length / 2)
  constructor
  · intro hj
    exact h2get j hj
  · intro z hz
    unfold a64Vzip2 at hz
    exact hmem _ (a.length / 2) z hz

/-- Strided pair helper: emits `(a[i], b[i])` for `i = par, par+2, ...`. -/
def a64StrideGo (a b : List Nat) (w : Nat) (i : Nat) : Nat → List Nat
  | 0 => []
  | k + 1 =>
      fUxW (a.getD i 0) w :: fUxW (b.getD i 0) w ::
      a64StrideGo a b w (i + 2) k

def a64Vuzp1 (a b : List Nat) (w : Nat) : List Nat :=
  a64StrideGo a b w 0 ((min a.length b.length + 1) / 2)

def a64Vuzp2 (a b : List Nat) (w : Nat) : List Nat :=
  a64StrideGo a b w 1 ((min a.length b.length) / 2)

/-- Source `aarch64_vtrn1_i` has the same body as `vuzp1_i` (even lanes). -/
def a64Vtrn1 (a b : List Nat) (w : Nat) : List Nat :=
  a64StrideGo a b w 0 ((min a.length b.length + 1) / 2)

/-- Source `aarch64_vtrn2_i` has the same body as `vuzp2_i` (odd lanes). -/
def a64Vtrn2 (a b : List Nat) (w : Nat) : List Nat :=
  a64StrideGo a b w 1 ((min a.length b.length) / 2)

theorem a64VuzpTrn_laws (a b : List Nat) (w j : Nat) :
    (a64Vuzp1 a b w).length = 2 * ((min a.length b.length + 1) / 2) ∧
    (j < (min a.length b.length + 1) / 2 →
      (a64Vuzp1 a b w)[2 * j]? =
          some (fUxW (a.getD (2 * j) 0) w) ∧
      (a64Vuzp1 a b w)[2 * j + 1]? =
          some (fUxW (b.getD (2 * j) 0) w)) ∧
    (a64Vuzp2 a b w).length = 2 * ((min a.length b.length) / 2) ∧
    (j < (min a.length b.length) / 2 →
      (a64Vuzp2 a b w)[2 * j]? =
          some (fUxW (a.getD (2 * j + 1) 0) w) ∧
      (a64Vuzp2 a b w)[2 * j + 1]? =
          some (fUxW (b.getD (2 * j + 1) 0) w)) ∧
    a64Vtrn1 a b w = a64Vuzp1 a b w ∧
    a64Vtrn2 a b w = a64Vuzp2 a b w ∧
    (∀ z ∈ a64Vuzp1 a b w, z < 2 ^ w) ∧
    (∀ z ∈ a64Vuzp2 a b w, z < 2 ^ w) := by
  have hlen : ∀ (k i : Nat), (a64StrideGo a b w i k).length = 2 * k := by
    intro k
    induction k with
    | zero =>
      intro i
      rfl
    | succ k ih =>
      intro i
      unfold a64StrideGo
      simp only [List.length_cons]
      rw [ih (i + 2)]
      omega
  have hget : ∀ (k i j : Nat), j < k →
      (a64StrideGo a b w i k)[2 * j]? =
          some (fUxW (a.getD (i + 2 * j) 0) w) ∧
      (a64StrideGo a b w i k)[2 * j + 1]? =
          some (fUxW (b.getD (i + 2 * j) 0) w) := by
    intro k
    induction k with
    | zero =>
      intro i j hj
      omega
    | succ k ih =>
      intro i j hj
      cases j with
      | zero =>
        unfold a64StrideGo
        constructor
        · rw [Nat.mul_zero, List.getElem?_cons_zero]
          simp
        · rw [Nat.mul_zero, List.getElem?_cons_succ, List.getElem?_cons_zero]
          simp
      | succ j' =>
        have hj' : j' < k := by omega
        have hrec := ih (i + 2) j' hj'
        unfold a64StrideGo
        have h1 : 2 * (j' + 1) = (2 * j' + 1) + 1 := by omega
        have h2 : 2 * (j' + 1) + 1 = (2 * j' + 2) + 1 := by omega
        have h3 : 2 * j' + 2 = (2 * j' + 1) + 1 := by omega
        have hoff : i + 2 * (j' + 1) = (i + 2) + 2 * j' := by omega
        have hoff' : i + (2 * j' + 1 + 1) = (i + 2) + 2 * j' := by omega
        constructor
        · rw [h1, List.getElem?_cons_succ, List.getElem?_cons_succ,
            hrec.1, hoff']
        · rw [h2, List.getElem?_cons_succ, h3, List.getElem?_cons_succ,
            hrec.2, hoff]
  have hmem : ∀ (k i : Nat), ∀ z ∈ a64StrideGo a b w i k, z < 2 ^ w := by
    intro k
    induction k with
    | zero =>
      intro i z hz
      cases hz
    | succ k ih =>
      intro i z hz
      unfold a64StrideGo at hz
      simp only [List.mem_cons] at hz
      rcases hz with hz | hz | hz
      · rw [hz]
        exact fUxW_lt _ w
      · rw [hz]
        exact fUxW_lt _ w
      · exact ih (i + 2) z hz
  have hget1 : ∀ (j : Nat), j < (min a.length b.length + 1) / 2 →
      (a64Vuzp1 a b w)[2 * j]? = some (fUxW (a.getD (2 * j) 0) w) ∧
      (a64Vuzp1 a b w)[2 * j + 1]? = some (fUxW (b.getD (2 * j) 0) w) := by
    intro j hj
    unfold a64Vuzp1
    have hrec := hget ((min a.length b.length + 1) / 2) 0 j hj
    simpa using hrec
  have hget2 : ∀ (j : Nat), j < (min a.length b.length) / 2 →
      (a64Vuzp2 a b w)[2 * j]? = some (fUxW (a.getD (2 * j + 1) 0) w) ∧
      (a64Vuzp2 a b w)[2 * j + 1]? = some (fUxW (b.getD (2 * j + 1) 0) w) := by
    intro j hj
    unfold a64Vuzp2
    have hrec := hget ((min a.length b.length) / 2) 1 j hj
    have e1 : 1 + 2 * j = 2 * j + 1 := by omega
    have e2 : 1 + 2 * j = 2 * j + 1 := by omega
    rw [e1] at hrec
    exact hrec
  constructor
  · unfold a64Vuzp1
    exact hlen _ 0
  constructor
  · intro hj
    exact hget1 j hj
  constructor
  · unfold a64Vuzp2
    exact hlen _ 1
  constructor
  · intro hj
    exact hget2 j hj
  constructor
  · rfl
  constructor
  · rfl
  constructor
  · intro z hz
    unfold a64Vuzp1 at hz
    exact hmem _ 0 z hz
  · intro z hz
    unfold a64Vuzp2 at hz
    exact hmem _ 1 z hz

/-- `aarch64_clasta` helper: first true predicate lane, else fallback. -/
def a64ClastaAux (fb w : Nat) : List Bool → List Nat → Nat
  | p :: ps, x :: xs =>
      match p with
      | true => fUxW x w
      | false => a64ClastaAux fb w ps xs
  | _, _ => fb

def a64Clasta (p : List Bool) (fb : Nat) (a : List Nat) (w : Nat) : Nat :=
  a64ClastaAux fb w p a

/-- `aarch64_clastb`: last true predicate lane, else fallback.  Modelled as
`clasta` over reversed predicate and lane lists, matching the source's
backward scan over `min p.length a.length`. -/
def a64Clastb (p : List Bool) (fb : Nat) (a : List Nat) (w : Nat) : Nat :=
  a64ClastaAux fb w p.reverse a.reverse

theorem a64Clast_laws (p : List Bool) (fb : Nat) (a : List Nat) (w : Nat) :
    a64Clasta [] fb a w = fb ∧
    a64Clasta p fb [] w = fb ∧
    (∀ (ps : List Bool) (x : Nat) (xs : List Nat),
      a64Clasta (true :: ps) fb (x :: xs) w = fUxW x w ∧
      a64Clasta (false :: ps) fb (x :: xs) w = a64Clasta ps fb xs w) ∧
    (a64Clasta p fb a w = fb ∨
      ∃ x ∈ a, a64Clasta p fb a w = fUxW x w) ∧
    (fb < 2 ^ w → a64Clasta p fb a w < 2 ^ w) ∧
    a64Clastb [] fb a w = fb ∧
    a64Clastb p fb [] w = fb ∧
    (a64Clastb p fb a w = fb ∨
      ∃ x ∈ a, a64Clastb p fb a w = fUxW x w) ∧
    (fb < 2 ^ w → a64Clastb p fb a w < 2 ^ w) ∧
    (∀ (ps : List Bool) (x : Nat) (xs : List Nat),
      a64Clastb (ps ++ [true]) fb (xs ++ [x]) w = fUxW x w) := by
  have hhead : ∀ (ps : List Bool) (x : Nat) (xs : List Nat),
      a64Clasta (true :: ps) fb (x :: xs) w = fUxW x w ∧
      a64Clasta (false :: ps) fb (x :: xs) w = a64Clasta ps fb xs w := by
    intro ps x xs
    constructor <;> rfl
  have hsound : ∀ (q : List Bool) (b : List Nat),
      a64Clasta q fb b w = fb ∨
        ∃ x ∈ b, a64Clasta q fb b w = fUxW x w := by
    intro q
    induction q with
    | nil =>
      intro b
      left
      rfl
    | cons pb ps ih =>
      intro b
      cases b with
      | nil => left; rfl
      | cons x xs =>
        cases pb with
        | true =>
          right
          exact ⟨x, (List.mem_cons.mpr (Or.inl rfl)), rfl⟩
        | false =>
          rcases ih xs with hfb | ⟨y, hy, heq⟩
          · left
            exact hfb
          · right
            exact ⟨y, List.mem_cons_of_mem x hy, heq⟩
  have hleftNil : ∀ (q : List Bool), a64Clasta q fb [] w = fb := by
    intro q
    cases q <;> rfl
  have hbound : ∀ (q : List Bool) (b : List Nat),
      fb < 2 ^ w → a64Clasta q fb b w < 2 ^ w := by
    intro q b hfb
    rcases hsound q b with h | ⟨x, _, hx⟩
    · rw [h]; exact hfb
    · rw [hx]; exact fUxW_lt x w
  constructor
  · rfl
  constructor
  · exact hleftNil p
  constructor
  · exact hhead
  constructor
  · exact hsound p a
  constructor
  · exact hbound p a
  constructor
  · unfold a64Clastb
    rfl
  constructor
  · unfold a64Clastb
    rw [List.reverse_nil]
    exact hleftNil p.reverse
  constructor
  · unfold a64Clastb
    rcases hsound p.reverse a.reverse with h | ⟨x, hx, heq⟩
    · left; exact h
    · right
      exact ⟨x, List.mem_reverse.mp hx, heq⟩
  constructor
  · intro hfb
    unfold a64Clastb
    exact hbound p.reverse a.reverse hfb
  · intro ps x xs
    unfold a64Clastb
    have hrp : (ps ++ [true]).reverse = true :: ps.reverse := by
      rw [List.reverse_append]
      rfl
    have hra : (xs ++ [x]).reverse = x :: xs.reverse := by
      rw [List.reverse_append]
      rfl
    rw [hrp, hra]
    exact (hhead ps.reverse x xs.reverse).1

/-- Count of true predicate lanes in the common prefix of `p` and `a`. -/
def a64TrueCount : List Bool → List Nat → Nat
  | p :: ps, _ :: xs =>
      (match p with | true => 1 | false => 0) + a64TrueCount ps xs
  | _, _ => 0

/-- `aarch64_compact` helper: keep `ux(a[i], w)` where `p[i]` is true. -/
def a64CompactAux (w : Nat) : List Bool → List Nat → List Nat
  | p :: ps, x :: xs =>
      match p with
      | true => fUxW x w :: a64CompactAux w ps xs
      | false => a64CompactAux w ps xs
  | _, _ => []

def a64Compact (p : List Bool) (a : List Nat) (w : Nat) : List Nat :=
  a64CompactAux w p a

theorem a64Compact_laws (p : List Bool) (a : List Nat) (w : Nat) :
    (a64Compact p a w).length = a64TrueCount p a ∧
    (∀ z ∈ a64Compact p a w, z < 2 ^ w) ∧
    (∀ z ∈ a64Compact p a w, ∃ x ∈ a, z = fUxW x w) := by
  have hlen : ∀ (q : List Bool) (b : List Nat),
      (a64CompactAux w q b).length = a64TrueCount q b := by
    intro q
    induction q with
    | nil =>
      intro b
      cases b <;> rfl
    | cons pb ps ih =>
      intro b
      cases b with
      | nil => rfl
      | cons x xs =>
        unfold a64CompactAux a64TrueCount
        cases pb
        · simp [ih xs]
        · simp [ih xs]
          omega
  have hmem : ∀ (q : List Bool) (b : List Nat) (z : Nat),
      z ∈ a64CompactAux w q b → ∃ x ∈ b, z = fUxW x w := by
    intro q
    induction q with
    | nil =>
      intro b z hz
      cases b <;> cases hz
    | cons pb ps ih =>
      intro b z hz
      cases b with
      | nil => cases hz
      | cons x xs =>
        unfold a64CompactAux at hz
        cases pb with
        | true =>
          simp only [List.mem_cons] at hz
          rcases hz with hz | hz
          · exact ⟨x, (List.mem_cons.mpr (Or.inl rfl)), hz⟩
          · obtain ⟨y, hy, heq⟩ := ih xs z hz
            exact ⟨y, List.mem_cons_of_mem x hy, heq⟩
        | false =>
          obtain ⟨y, hy, heq⟩ := ih xs z hz
          exact ⟨y, List.mem_cons_of_mem x hy, heq⟩
  constructor
  · exact hlen p a
  constructor
  · intro z hz
    obtain ⟨x, _, rfl⟩ := hmem p a z hz
    exact fUxW_lt x w
  · exact hmem p a

/-- Number of lanes of `b` equal to `ux(x, w)`. -/
def a64CountMatch (b : List Nat) (x w : Nat) : Nat :=
  match b with
  | [] => 0
  | y :: ys =>
      (if fUxW x w = fUxW y w then 1 else 0) + a64CountMatch ys x w

/-- `aarch64_histcnt`: for each lane of `a`, count matching lanes in `b`. -/
def a64HistCnt (a b : List Nat) (w : Nat) : List Nat :=
  a.map (fun x => a64CountMatch b x w)

/-- Whether any lane of `b` matches `ux(x, 8)`. -/
def a64AnyMatch (b : List Nat) (x : Nat) : Bool :=
  match b with
  | [] => false
  | y :: ys => decide (fUxW x 8 = fUxW y 8) || a64AnyMatch ys x

/-- `aarch64_histseg`: lane is `0xFF` if `ux(a[i],8)` matches any `b` lane. -/
def a64HistSeg (a b : List Nat) : List Nat :=
  a.map (fun x => if a64AnyMatch b x then 255 else 0)

theorem a64Hist_laws (a b : List Nat) (w x i : Nat) :
    (a64HistCnt a b w).length = a.length ∧
    (i < a.length →
      (a64HistCnt a b w)[i]? =
        some (a64CountMatch b (a.getD i 0) w)) ∧
    (∀ z ∈ a64HistCnt a b w, z ≤ b.length) ∧
    (a64HistSeg a b).length = a.length ∧
    (i < a.length →
      (a64HistSeg a b)[i]? =
        some (if a64AnyMatch b (a.getD i 0) then 255 else 0)) ∧
    (∀ z ∈ a64HistSeg a b, z = 0 ∨ z = 255) ∧
    (a64AnyMatch b x = true ↔
      ∃ y ∈ b, fUxW x 8 = fUxW y 8) := by
  have hcountLe : ∀ (bs : List Nat) (y ww : Nat),
      a64CountMatch bs y ww ≤ bs.length := by
    intro bs
    induction bs with
    | nil =>
      intro y ww
      exact Nat.le_refl 0
    | cons z zs ih =>
      intro y ww
      unfold a64CountMatch
      have hrec := ih y ww
      by_cases h : fUxW y ww = fUxW z ww
      · rw [ite_eq_left h]
        simp only [List.length_cons]
        omega
      · rw [ite_eq_right h]
        simp only [List.length_cons]
        omega
  have hcntGet : ∀ j, (a64HistCnt a b w)[j]? =
      if j < a.length then some (a64CountMatch b (a.getD j 0) w) else none := by
    intro j
    unfold a64HistCnt
    rw [List.getElem?_map]
    by_cases hj : j < a.length
    · rw [List.getElem?_eq_getElem hj]
      simp [List.getD_eq_getElem?_getD, hj]
    · rw [List.getElem?_eq_none (by omega)]
      simp [hj]
  have hsegGet : ∀ j, (a64HistSeg a b)[j]? =
      if j < a.length then
        some (if a64AnyMatch b (a.getD j 0) then 255 else 0)
      else none := by
    intro j
    unfold a64HistSeg
    rw [List.getElem?_map]
    by_cases hj : j < a.length
    · rw [List.getElem?_eq_getElem hj]
      simp [List.getD_eq_getElem?_getD, hj]
    · rw [List.getElem?_eq_none (by omega)]
      simp [hj]
  have hany : ∀ (bs : List Nat) (y : Nat),
      a64AnyMatch bs y = true ↔ ∃ z ∈ bs, fUxW y 8 = fUxW z 8 := by
    intro bs
    induction bs with
    | nil =>
      intro y
      simp [a64AnyMatch]
    | cons z zs ih =>
      intro y
      unfold a64AnyMatch
      by_cases h : fUxW y 8 = fUxW z 8
      · have hdec : decide (fUxW y 8 = fUxW z 8) = true := by
          simp [h]
        rw [hdec]
        simp only [Bool.true_or, true_iff]
        exact ⟨z, (List.mem_cons.mpr (Or.inl rfl)), h⟩
      · have hdec : decide (fUxW y 8 = fUxW z 8) = false := by
          simp [h]
        rw [hdec]
        simp only [Bool.false_or, ih y]
        constructor
        · intro hex
          obtain ⟨z', hz', heq⟩ := hex
          exact ⟨z', List.mem_cons_of_mem z hz', heq⟩
        · intro hex
          obtain ⟨z', hz', heq⟩ := hex
          rcases List.mem_cons.mp hz' with rfl | hz''
          · exact False.elim (h heq)
          · exact ⟨z', hz'', heq⟩
  constructor
  · unfold a64HistCnt
    rw [List.length_map]
  constructor
  · intro hi
    rw [hcntGet i, ite_eq_left hi]
  constructor
  · intro z hz
    unfold a64HistCnt at hz
    rw [List.mem_map] at hz
    obtain ⟨y, _, hy⟩ := hz
    rw [← hy]
    exact hcountLe b y w
  constructor
  · unfold a64HistSeg
    rw [List.length_map]
  constructor
  · intro hi
    rw [hsegGet i, ite_eq_left hi]
  constructor
  · intro z hz
    unfold a64HistSeg at hz
    rw [List.mem_map] at hz
    obtain ⟨y, _, hy⟩ := hz
    rw [← hy]
    by_cases hm : a64AnyMatch b y = true
    · rw [ite_eq_left hm]; right; rfl
    · rw [ite_eq_right hm]; left; rfl
  · exact hany b x

/-- Single-step binary op for `aarch64_bitreduce` (op 0 OR, 1 AND, 2 XOR). -/
def a64BitStep (acc xv op : Nat) : Nat :=
  if op = 1 then acc &&& xv
  else if op = 2 then acc ^^^ xv
  else acc ||| xv

def a64BitreduceFold (acc w op : Nat) : List Nat → Nat
  | [] => acc
  | x :: xs =>
      a64BitreduceFold (a64BitStep acc (fUxW x w) op) w op xs

def a64Bitreduce (a : List Nat) (w op : Nat) : Nat :=
  match a with
  | [] => 0
  | x :: xs => a64BitreduceFold (fUxW x w) w op xs

theorem a64Bitreduce_laws (a : List Nat) (w op : Nat) (x0 : Nat) :
    a64Bitreduce [] w op = 0 ∧
    a64Bitreduce [x0] w op = fUxW x0 w ∧
    a64Bitreduce a w op < 2 ^ w ∧
    (a64Bitreduce [1, 2, 4] 4 0 = 7 ∧
      a64Bitreduce [1, 2, 4] 4 1 = 0 ∧
      a64Bitreduce [1, 2, 4] 4 2 = 7) := by
  have hstep : ∀ acc x, acc < 2 ^ w → x < 2 ^ w →
      a64BitStep acc x op < 2 ^ w := by
    intro acc x hacc hx
    unfold a64BitStep
    by_cases h1 : op = 1
    · rw [ite_eq_left h1]
      exact Nat.and_lt_two_pow acc hx
    · rw [ite_eq_right h1]
      by_cases h2 : op = 2
      · rw [ite_eq_left h2]
        exact Nat.xor_lt_two_pow hacc hx
      · rw [ite_eq_right h2]
        exact Nat.or_lt_two_pow hacc hx
  have hfold : ∀ (xs : List Nat) (acc : Nat), acc < 2 ^ w →
      a64BitreduceFold acc w op xs < 2 ^ w := by
    intro xs
    induction xs with
    | nil =>
      intro acc hacc
      exact hacc
    | cons x xs ih =>
      intro acc hacc
      unfold a64BitreduceFold
      exact ih _ (hstep acc (fUxW x w) hacc (fUxW_lt x w))
  constructor
  · rfl
  constructor
  · rfl
  constructor
  · cases a with
    | nil =>
      unfold a64Bitreduce
      exact Nat.two_pow_pos w
    | cons x xs =>
      unfold a64Bitreduce
      exact hfold xs (fUxW x w) (fUxW_lt x w)
  · decide

-- ===========================================================================
-- 5. armv.x — DSP qadd16/qadd8 and dual multiply-add smuad
-- ===========================================================================

/-- Signed 16-bit saturation (`arch.sat_s(_, 16)`). -/
def fSat16 (z : Int) : Int :=
  if z > 32767 then 32767
  else if z < -32768 then -32768
  else z

/-- Signed 8-bit saturation (`arch.sat_s(_, 8)`). -/
def fSat8 (z : Int) : Int :=
  if z > 127 then 127
  else if z < -128 then -128
  else z

/-- Low 32-bit two's-complement pattern of an `Int` (`& 4294967295`). -/
def fLow32 (z : Int) : Nat := (z % (4294967296 : Int)).toNat

/-- `armv_dsp_qadd16`: two signed 16-bit saturating add/sub lanes, optional
exchange of `b` halves.  The source `halfword` parameter is unused. -/
def armvDspQadd16 (a b : List Nat) (_halfword exchange sub : Bool) : List Int :=
  let a0 := fSxW (a.getD 0 0) 16
  let a1 := fSxW (a.getD 1 0) 16
  let b0 := fSxW (if exchange then b.getD 1 0 else b.getD 0 0) 16
  let b1 := fSxW (if exchange then b.getD 0 0 else b.getD 1 0) 16
  let r0 := if sub then fSat16 (a0 - b0) else fSat16 (a0 + b0)
  let r1 := if sub then fSat16 (a1 - b1) else fSat16 (a1 + b1)
  [r0, r1]

theorem armvDspQadd16_laws (a b : List Nat) (hw ex sub : Bool) :
    (armvDspQadd16 a b hw ex sub).length = 2 ∧
    (∀ z ∈ armvDspQadd16 a b hw ex sub, -32768 ≤ z ∧ z ≤ 32767) ∧
    armvDspQadd16 a b true ex sub = armvDspQadd16 a b false ex sub ∧
    (ex = false → sub = false →
      armvDspQadd16 a b hw ex sub = armvDspQadd16 b a hw ex sub) ∧
    ((armvDspQadd16 a b hw false false)[0]? =
      some (fSat16 (fSxW (a.getD 0 0) 16 + fSxW (b.getD 0 0) 16))) ∧
    ((armvDspQadd16 a b hw false false)[1]? =
      some (fSat16 (fSxW (a.getD 1 0) 16 + fSxW (b.getD 1 0) 16))) := by
  have hsat : ∀ z : Int, -32768 ≤ fSat16 z ∧ fSat16 z ≤ 32767 := by
    intro z
    unfold fSat16
    by_cases h1 : z > 32767
    · rw [ite_eq_left h1]; constructor <;> omega
    · rw [ite_eq_right h1]
      by_cases h2 : z < -32768
      · rw [ite_eq_left h2]; constructor <;> omega
      · rw [ite_eq_right h2]; constructor <;> omega
  constructor
  · rfl
  constructor
  · intro z hz
    simp only [armvDspQadd16, List.mem_cons, List.not_mem_nil, or_false] at hz
    rcases hz with rfl | rfl
    · by_cases hs : sub = true
      · rw [ite_eq_left hs]; exact hsat _
      · rw [ite_eq_right hs]; exact hsat _
    · by_cases hs : sub = true
      · rw [ite_eq_left hs]; exact hsat _
      · rw [ite_eq_right hs]; exact hsat _
  constructor
  · rfl
  constructor
  · intro hex hsub
    subst ex
    subst sub
    unfold armvDspQadd16
    simp
    constructor
    · apply congrArg fSat16
      rw [Int.add_comm]
    · apply congrArg fSat16
      rw [Int.add_comm]
  constructor
  · rfl
  · rfl

/-- `armv_dsp_qadd8`: up to four signed 8-bit saturating add/sub lanes,
stopping at the shorter input. -/
def armvDspQadd8 (a b : List Nat) (sub : Bool) : List Int :=
  (List.range (min 4 (min a.length b.length))).map (fun i =>
    if sub then
      fSat8 (fSxW (a.getD i 0) 8 - fSxW (b.getD i 0) 8)
    else
      fSat8 (fSxW (a.getD i 0) 8 + fSxW (b.getD i 0) 8))

theorem armvDspQadd8_laws (a b : List Nat) (sub : Bool) (i : Nat) :
    (armvDspQadd8 a b sub).length = min 4 (min a.length b.length) ∧
    (i < min 4 (min a.length b.length) →
      (armvDspQadd8 a b sub)[i]? =
        some (if sub then
          fSat8 (fSxW (a.getD i 0) 8 - fSxW (b.getD i 0) 8)
        else
          fSat8 (fSxW (a.getD i 0) 8 + fSxW (b.getD i 0) 8))) ∧
    (∀ z ∈ armvDspQadd8 a b sub, -128 ≤ z ∧ z ≤ 127) ∧
    armvDspQadd8 a b false = armvDspQadd8 b a false := by
  have hsat : ∀ z : Int, -128 ≤ fSat8 z ∧ fSat8 z ≤ 127 := by
    intro z
    unfold fSat8
    by_cases h1 : z > 127
    · rw [ite_eq_left h1]; constructor <;> omega
    · rw [ite_eq_right h1]
      by_cases h2 : z < -128
      · rw [ite_eq_left h2]; constructor <;> omega
      · rw [ite_eq_right h2]; constructor <;> omega
  have hget : ∀ j, (armvDspQadd8 a b sub)[j]? =
      if j < min 4 (min a.length b.length) then
        some (if sub then
          fSat8 (fSxW (a.getD j 0) 8 - fSxW (b.getD j 0) 8)
        else
          fSat8 (fSxW (a.getD j 0) 8 + fSxW (b.getD j 0) 8))
      else none := by
    intro j
    unfold armvDspQadd8
    rw [fRangeMap_get?]
  constructor
  · unfold armvDspQadd8
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  constructor
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hget j] at hj
    by_cases hjlt : j < min 4 (min a.length b.length)
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      by_cases hs : sub = true
      · rw [ite_eq_left hs]; exact hsat _
      · rw [ite_eq_right hs]; exact hsat _
    · rw [ite_eq_right hjlt] at hj
      contradiction
  · unfold armvDspQadd8
    apply List.ext_getElem?
    intro j
    rw [fRangeMap_get?, fRangeMap_get?]
    have hlen : min 4 (min a.length b.length) =
        min 4 (min b.length a.length) := by omega
    rw [hlen]
    by_cases hj : j < min 4 (min a.length b.length)
    · have hj' : j < min 4 (min b.length a.length) := by omega
      rw [ite_eq_left hj', ite_eq_left hj']
      simp only [Bool.false_eq_true]
      apply congrArg some
      rw [ite_eq_right (by decide), ite_eq_right (by decide)]
      have hcomm : fSxW (a.getD j 0) 8 + fSxW (b.getD j 0) 8 =
          fSxW (b.getD j 0) 8 + fSxW (a.getD j 0) 8 := by omega
      rw [hcomm]
    · have hj' : ¬ j < min 4 (min b.length a.length) := by omega
      rw [ite_eq_right hj', ite_eq_right hj']

/-- `armv_dsp_smuad`: dual signed 16x16 multiply-add, low 32-bit pattern;
`mode = 1` swaps the two `b` halves. -/
def armvDspSmuad (a b : List Nat) (mode : Nat) : Nat :=
  let a0 := fSxW (a.getD 0 0) 16
  let a1 := fSxW (a.getD 1 0) 16
  let b0 := fSxW (b.getD 0 0) 16
  let b1 := fSxW (b.getD 1 0) 16
  if mode = 1 then fLow32 (a0 * b1 + a1 * b0)
  else fLow32 (a0 * b0 + a1 * b1)

theorem armvDspSmuad_laws (a b : List Nat) (mode : Nat) :
    armvDspSmuad a b mode < 2 ^ 32 ∧
    (mode = 1 → armvDspSmuad a b mode =
      fLow32 (fSxW (a.getD 0 0) 16 * fSxW (b.getD 1 0) 16 +
              fSxW (a.getD 1 0) 16 * fSxW (b.getD 0 0) 16)) ∧
    (mode ≠ 1 → armvDspSmuad a b mode =
      fLow32 (fSxW (a.getD 0 0) 16 * fSxW (b.getD 0 0) 16 +
              fSxW (a.getD 1 0) 16 * fSxW (b.getD 1 0) 16)) ∧
    armvDspSmuad a b 0 = armvDspSmuad b a 0 ∧
    armvDspSmuad a b 1 = armvDspSmuad b a 1 := by
  have hlow : ∀ z : Int, fLow32 z < 2 ^ 32 := by
    intro z
    unfold fLow32
    have h0 : 0 ≤ z % (4294967296 : Int) :=
      Int.emod_nonneg z (by decide)
    have h1 : z % (4294967296 : Int) < 4294967296 :=
      Int.emod_lt_of_pos z (by decide)
    have h2 := (Int.toNat_lt (n := 4294967296) h0).mpr h1
    exact h2
  constructor
  · unfold armvDspSmuad
    by_cases hm : mode = 1
    · rw [ite_eq_left hm]; exact hlow _
    · rw [ite_eq_right hm]; exact hlow _
  constructor
  · intro hm
    unfold armvDspSmuad
    rw [ite_eq_left hm]
  constructor
  · intro hm
    unfold armvDspSmuad
    rw [ite_eq_right hm]
  constructor
  · unfold armvDspSmuad
    have hm0 : ¬ (0 = 1) := by decide
    rw [ite_eq_right hm0, ite_eq_right hm0]
    have heq : fSxW (a.getD 0 0) 16 * fSxW (b.getD 0 0) 16 +
        fSxW (a.getD 1 0) 16 * fSxW (b.getD 1 0) 16 =
      fSxW (b.getD 0 0) 16 * fSxW (a.getD 0 0) 16 +
        fSxW (b.getD 1 0) 16 * fSxW (a.getD 1 0) 16 := by
      rw [Int.mul_comm (fSxW (a.getD 0 0) 16) (fSxW (b.getD 0 0) 16),
          Int.mul_comm (fSxW (a.getD 1 0) 16) (fSxW (b.getD 1 0) 16)]
    rw [heq]
  · unfold armvDspSmuad
    rw [ite_eq_left rfl, ite_eq_left rfl]
    have heq : fSxW (a.getD 0 0) 16 * fSxW (b.getD 1 0) 16 +
        fSxW (a.getD 1 0) 16 * fSxW (b.getD 0 0) 16 =
      fSxW (b.getD 0 0) 16 * fSxW (a.getD 1 0) 16 +
        fSxW (b.getD 1 0) 16 * fSxW (a.getD 0 0) 16 := by
      rw [Int.mul_comm (fSxW (a.getD 0 0) 16) (fSxW (b.getD 1 0) 16),
          Int.mul_comm (fSxW (a.getD 1 0) 16) (fSxW (b.getD 0 0) 16),
          Int.add_comm]
    rw [heq]

-- ===========================================================================
-- 6. powerpc.x — lane width, pack/unpack, merge_eo, vec_xxpermdi
-- ===========================================================================

/-- Lane width inference `powerpc_width` (mirrors `powerpc64_width`). -/
def ppcWidth (a : List Nat) : Nat :=
  if 16 ≤ a.length then 8
  else if 8 ≤ a.length then 16
  else if 4 ≤ a.length then 32
  else if 2 ≤ a.length then 64
  else if a.length = 1 then 64
  else 32

/-- Source-faithful `arch.sx(v, w)` for nonnegative lane patterns: `w >= 64`
returns `v` unchanged in the source, smaller widths sign-extend. -/
def ppcSx (v w : Nat) : Int :=
  if 64 ≤ w then (v : Int) else fSxW v w

/-- Low `bits`-bit two's-complement pattern of an `Int` (`& bits.mask`). -/
def fLowBits (z : Int) (bits : Nat) : Nat :=
  (z % (((2 ^ bits : Nat)) : Int)).toNat

/-- `powerpc_pack` lane: sign-extend to lane width `w`, optionally saturate
(modes 1 signed, 2 unsigned), then keep low `w/2` bits. -/
def ppcPackLane (src mode w : Nat) : Nat :=
  let dw := w / 2
  let v0 := ppcSx src w
  let smax : Int := (((2 ^ (dw - 1) : Nat)) : Int) - 1
  let smin : Int := -(((2 ^ (dw - 1) : Nat)) : Int)
  let umax : Int := (((2 ^ dw : Nat)) : Int) - 1
  let v : Int :=
    if mode = 1 then
      (if v0 > smax then smax else if v0 < smin then smin else v0)
    else if mode = 2 then
      (if v0 < 0 then 0 else if v0 > umax then umax else v0)
    else v0
  fLowBits v dw

/-- `powerpc_pack(a, b, mode)`: pack lanes of `a` then `b` into half-width
lanes (mode 0 truncating, 1 signed saturating, 2 unsigned saturating). -/
def ppcPack (a b : List Nat) (mode : Nat) : List Nat :=
  (List.range (a.length + b.length)).map (fun i =>
    ppcPackLane
      (if i < a.length then a.getD i 0 else b.getD (i - a.length) 0)
      mode (ppcWidth a))

theorem ppcPack_laws (a b : List Nat) (mode i : Nat) :
    (ppcPack a b mode).length = a.length + b.length ∧
    (i < a.length + b.length →
      (ppcPack a b mode)[i]? =
        some (ppcPackLane
          (if i < a.length then a.getD i 0 else b.getD (i - a.length) 0)
          mode (ppcWidth a))) ∧
    (∀ z ∈ ppcPack a b mode, z < 2 ^ (ppcWidth a / 2)) := by
  have hlow : ∀ (z : Int) (bits : Nat), fLowBits z bits < 2 ^ bits := by
    intro z bits
    unfold fLowBits
    have hpnat : 0 < 2 ^ bits := Nat.two_pow_pos bits
    have hne : (((2 ^ bits : Nat)) : Int) ≠ 0 := by
      exact_mod_cast (Nat.ne_of_gt hpnat)
    have hpos : (0 : Int) < (((2 ^ bits : Nat)) : Int) := by
      exact_mod_cast hpnat
    have h0 : 0 ≤ z % (((2 ^ bits : Nat)) : Int) := Int.emod_nonneg z hne
    have h1 : z % (((2 ^ bits : Nat)) : Int) < (((2 ^ bits : Nat)) : Int) :=
      Int.emod_lt_of_pos z hpos
    exact (Int.toNat_lt (n := 2 ^ bits) h0).mpr h1
  have hget : ∀ j, (ppcPack a b mode)[j]? =
      if j < a.length + b.length then
        some (ppcPackLane
          (if j < a.length then a.getD j 0 else b.getD (j - a.length) 0)
          mode (ppcWidth a))
      else none := by
    intro j
    unfold ppcPack
    rw [fRangeMap_get?]
  constructor
  · unfold ppcPack
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hget j] at hj
    by_cases hjlt : j < a.length + b.length
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      unfold ppcPackLane
      exact hlow _ _
    · rw [ite_eq_right hjlt] at hj
      contradiction

/-- `powerpc_unpack` lane: truncate input to `w` bits, optionally sign-extend,
then keep low `2*w` bits. -/
def ppcUnpackLane (x w : Nat) (signed : Bool) : Nat :=
  let raw := fUxW x w
  let v : Int := if signed then ppcSx raw w else (raw : Int)
  fLowBits v (2 * w)

/-- `powerpc_unpack(a, high, signed)`: widen low or high half lanes to double
width. -/
def ppcUnpack (a : List Nat) (high signed : Bool) : List Nat :=
  (List.range (a.length / 2)).map (fun i =>
    ppcUnpackLane
      (a.getD (if high then i else a.length / 2 + i) 0)
      (ppcWidth a) signed)

theorem ppcUnpack_laws (a : List Nat) (high signed : Bool) (i : Nat) :
    (ppcUnpack a high signed).length = a.length / 2 ∧
    (i < a.length / 2 →
      (ppcUnpack a high signed)[i]? =
        some (ppcUnpackLane
          (a.getD (if high then i else a.length / 2 + i) 0)
          (ppcWidth a) signed)) ∧
    (∀ z ∈ ppcUnpack a high signed, z < 2 ^ (2 * ppcWidth a)) := by
  have hlow : ∀ (z : Int) (bits : Nat), fLowBits z bits < 2 ^ bits := by
    intro z bits
    unfold fLowBits
    have hpnat : 0 < 2 ^ bits := Nat.two_pow_pos bits
    have hne : (((2 ^ bits : Nat)) : Int) ≠ 0 := by
      exact_mod_cast (Nat.ne_of_gt hpnat)
    have hpos : (0 : Int) < (((2 ^ bits : Nat)) : Int) := by
      exact_mod_cast hpnat
    have h0 : 0 ≤ z % (((2 ^ bits : Nat)) : Int) := Int.emod_nonneg z hne
    have h1 : z % (((2 ^ bits : Nat)) : Int) < (((2 ^ bits : Nat)) : Int) :=
      Int.emod_lt_of_pos z hpos
    exact (Int.toNat_lt (n := 2 ^ bits) h0).mpr h1
  have hget : ∀ j, (ppcUnpack a high signed)[j]? =
      if j < a.length / 2 then
        some (ppcUnpackLane
          (a.getD (if high then j else a.length / 2 + j) 0)
          (ppcWidth a) signed)
      else none := by
    intro j
    unfold ppcUnpack
    rw [fRangeMap_get?]
  constructor
  · unfold ppcUnpack
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hget j] at hj
    by_cases hjlt : j < a.length / 2
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      unfold ppcUnpackLane
      exact hlow _ _
    · rw [ite_eq_right hjlt] at hj
      contradiction

/-- Even/odd lane merge helper for `powerpc_merge_eo`. -/
def ppcMergeEoAux (a b : List Nat) (n : Nat) : Nat → Nat → List Nat
  | 0, _ => []
  | k + 1, p =>
      a.getD p 0 ::
      (if p + 1 < n then b.getD (p + 1) 0 else b.getD p 0) ::
      ppcMergeEoAux a b n k (p + 2)

/-- `powerpc_merge_eo(a, b, odd)`: merge a with shifted b on the common
`min a.length b.length` window (duplicate `b[p]` at the final unmatched
position). -/
def ppcMergeEo (a b : List Nat) (odd : Bool) : List Nat :=
  let n := min a.length b.length
  let par := if odd then 1 else 0
  ppcMergeEoAux a b n ((n - par + 1) / 2) par

theorem ppcMergeEo_laws (a b : List Nat) (odd : Bool) (j : Nat) :
    (ppcMergeEo a b odd).length =
        2 * ((min a.length b.length - (if odd then 1 else 0) + 1) / 2) ∧
    (j < (min a.length b.length - (if odd then 1 else 0) + 1) / 2 →
      (ppcMergeEo a b odd)[2 * j]? =
          some (a.getD ((if odd then 1 else 0) + 2 * j) 0) ∧
      (ppcMergeEo a b odd)[2 * j + 1]? =
          some (if (if odd then 1 else 0) + 2 * j + 1 <
                  min a.length b.length then
                  b.getD ((if odd then 1 else 0) + 2 * j + 1) 0
                else b.getD ((if odd then 1 else 0) + 2 * j) 0)) := by
  have hlen : ∀ (k p n : Nat),
      (ppcMergeEoAux a b n k p).length = 2 * k := by
    intro k
    induction k with
    | zero =>
      intro p n
      rfl
    | succ k ih =>
      intro p n
      unfold ppcMergeEoAux
      simp only [List.length_cons]
      rw [ih (p + 2) n]
      omega
  have hget : ∀ (k p n j : Nat), j < k →
      (ppcMergeEoAux a b n k p)[2 * j]? =
          some (a.getD (p + 2 * j) 0) ∧
      (ppcMergeEoAux a b n k p)[2 * j + 1]? =
          some (if p + 2 * j + 1 < n then b.getD (p + 2 * j + 1) 0
                else b.getD (p + 2 * j) 0) := by
    intro k
    induction k with
    | zero =>
      intro p n j hj
      omega
    | succ k ih =>
      intro p n j hj
      cases j with
      | zero =>
        unfold ppcMergeEoAux
        constructor
        · rw [Nat.mul_zero, List.getElem?_cons_zero]
          simp
        · rw [Nat.mul_zero, List.getElem?_cons_succ, List.getElem?_cons_zero]
          simp
      | succ j' =>
        have hj' : j' < k := by omega
        have hrec := ih (p + 2) n j' hj'
        unfold ppcMergeEoAux
        have h1 : 2 * (j' + 1) = (2 * j' + 1) + 1 := by omega
        have h2 : 2 * (j' + 1) + 1 = (2 * j' + 2) + 1 := by omega
        have h3 : 2 * j' + 2 = (2 * j' + 1) + 1 := by omega
        have e1' : p + (2 * j' + 1 + 1) = (p + 2) + 2 * j' := by omega
        constructor
        · rw [h1, List.getElem?_cons_succ, List.getElem?_cons_succ,
            hrec.1, e1']
        · rw [h2, List.getElem?_cons_succ, h3, List.getElem?_cons_succ,
            hrec.2]
          have e3 : p + 2 * (j' + 1) = (p + 2) + 2 * j' := by omega
          rw [e3]
  constructor
  · unfold ppcMergeEo
    exact hlen _ _ _
  · intro hj
    unfold ppcMergeEo
    have hrec := hget
      ((min a.length b.length - (if odd then 1 else 0) + 1) / 2)
      (if odd then 1 else 0) (min a.length b.length) j hj
    simpa using hrec

/-- Half-lane count `128 / w / 2` used by `powerpc_vec_xxpermdi`. -/
def ppcXxHalf (a : List Nat) : Nat := 128 / ppcWidth a / 2

/-- `powerpc_vec_xxpermdi` helper emitting pairs per lane `i`. -/
def ppcXxpermdiAux (a b : List Nat) (half sel : Nat) : Nat → Nat → List Nat
  | 0, _ => []
  | k + 1, i =>
      (if sel < 2 then a.getD i 0 else a.getD (half + i) 0) ::
      (if sel % 2 = 0 then b.getD i 0 else b.getD (half + i) 0) ::
      ppcXxpermdiAux a b half sel k (i + 1)

/-- `powerpc_vec_xxpermdi(a, b, dm)`: `dm & 3` selects low/high halves of
`a` and `b` (`dm % 4` on nonnegative masks). -/
def ppcXxpermdi (a b : List Nat) (dm : Nat) : List Nat :=
  ppcXxpermdiAux a b (ppcXxHalf a) (dm % 4) (ppcXxHalf a) 0

theorem ppcXxpermdi_laws (a b : List Nat) (dm j : Nat) :
    (ppcXxpermdi a b dm).length = 2 * ppcXxHalf a ∧
    (j < ppcXxHalf a →
      (ppcXxpermdi a b dm)[2 * j]? =
          some (if dm % 4 < 2 then a.getD j 0
                else a.getD (ppcXxHalf a + j) 0) ∧
      (ppcXxpermdi a b dm)[2 * j + 1]? =
          some (if (dm % 4) % 2 = 0 then b.getD j 0
                else b.getD (ppcXxHalf a + j) 0)) ∧
    dm % 4 < 4 := by
  have hlen : ∀ (k i half sel : Nat),
      (ppcXxpermdiAux a b half sel k i).length = 2 * k := by
    intro k
    induction k with
    | zero =>
      intro i half sel
      rfl
    | succ k ih =>
      intro i half sel
      unfold ppcXxpermdiAux
      simp only [List.length_cons]
      rw [ih (i + 1) half sel]
      omega
  have hget : ∀ (k i half sel j : Nat), j < k →
      (ppcXxpermdiAux a b half sel k i)[2 * j]? =
          some (if sel < 2 then a.getD (i + j) 0
                else a.getD (half + (i + j)) 0) ∧
      (ppcXxpermdiAux a b half sel k i)[2 * j + 1]? =
          some (if sel % 2 = 0 then b.getD (i + j) 0
                else b.getD (half + (i + j)) 0) := by
    intro k
    induction k with
    | zero =>
      intro i half sel j hj
      omega
    | succ k ih =>
      intro i half sel j hj
      cases j with
      | zero =>
        unfold ppcXxpermdiAux
        constructor
        · rw [Nat.mul_zero, List.getElem?_cons_zero]
          simp
        · rw [Nat.mul_zero, List.getElem?_cons_succ, List.getElem?_cons_zero]
          simp
      | succ j' =>
        have hj' : j' < k := by omega
        have hrec := ih (i + 1) half sel j' hj'
        unfold ppcXxpermdiAux
        have h1 : 2 * (j' + 1) = (2 * j' + 1) + 1 := by omega
        have h2 : 2 * (j' + 1) + 1 = (2 * j' + 2) + 1 := by omega
        have h3 : 2 * j' + 2 = (2 * j' + 1) + 1 := by omega
        have e : i + (j' + 1) = (i + 1) + j' := by omega
        constructor
        · rw [h1, List.getElem?_cons_succ, List.getElem?_cons_succ,
            hrec.1, e]
        · rw [h2, List.getElem?_cons_succ, h3, List.getElem?_cons_succ,
            hrec.2, e]
  constructor
  · unfold ppcXxpermdi
    exact hlen _ _ _ _
  constructor
  · intro hj
    unfold ppcXxpermdi
    have hrec := hget (ppcXxHalf a) 0 (ppcXxHalf a) (dm % 4) j hj
    simpa using hrec
  · exact Nat.mod_lt dm (by decide)

-- ===========================================================================
-- 7. s390x.x — parity lanes, vec_sel, vec_pack, vec_packs/packsu, vec_avg,
--    vec_popcnt
-- ===========================================================================

/-- `true` selects even lanes (0,2,...); `false` selects odd lanes (1,3,...). -/
def s390ParityLanes {α : Type} : Bool → List α → List α
  | _, [] => []
  | true, x :: xs => x :: s390ParityLanes false xs
  | false, _ :: xs => s390ParityLanes true xs

theorem s390ParityLanes_laws {α : Type} (xs : List α) (j : Nat) :
    (s390ParityLanes true xs).length = (xs.length + 1) / 2 ∧
    ((s390ParityLanes true xs)[j]? = xs[2 * j]?) ∧
    (s390ParityLanes false xs).length = xs.length / 2 ∧
    ((s390ParityLanes false xs)[j]? = xs[2 * j + 1]?) := by
  have hmain : ∀ (ys : List α),
      (s390ParityLanes true ys).length = (ys.length + 1) / 2 ∧
      (∀ k, (s390ParityLanes true ys)[k]? = ys[2 * k]?) ∧
      (s390ParityLanes false ys).length = ys.length / 2 ∧
      (∀ k, (s390ParityLanes false ys)[k]? = ys[2 * k + 1]?) := by
    intro ys
    induction ys with
    | nil =>
      simp [s390ParityLanes]
    | cons x xs ih =>
      obtain ⟨ihEL, ihEG, ihOL, ihOG⟩ := ih
      constructor
      · unfold s390ParityLanes
        simp only [List.length_cons]
        rw [ihOL]
        omega
      constructor
      · intro k
        cases k with
        | zero =>
          unfold s390ParityLanes
          rw [Nat.mul_zero, List.getElem?_cons_zero, List.getElem?_cons_zero]
        | succ k' =>
          unfold s390ParityLanes
          rw [List.getElem?_cons_succ]
          have h1 : 2 * (k' + 1) = (2 * k' + 1) + 1 := by omega
          rw [h1, List.getElem?_cons_succ, ihOG k']
      constructor
      · unfold s390ParityLanes
        simpa only [List.length_cons] using ihEL
      · intro k
        unfold s390ParityLanes
        have h1 : 2 * k + 1 = (2 * k) + 1 := rfl
        rw [h1, List.getElem?_cons_succ]
        exact ihEG k
  obtain ⟨hEL, hEG, hOL, hOG⟩ := hmain xs
  exact ⟨hEL, hEG j, hOL, hOG j⟩

/-- `s390x_vec_sel`: per-lane select `a[i]` when `c[i] ≠ 0`, else `b[i]`,
stopping at the shortest of `a`, `b`, `c`. -/
def s390VecSel (a b c : List Nat) : List Nat :=
  (List.range (min (min a.length b.length) c.length)).map (fun i =>
    if c.getD i 0 ≠ 0 then a.getD i 0 else b.getD i 0)

theorem s390VecSel_laws (a b c : List Nat) (i : Nat) :
    (s390VecSel a b c).length = min (min a.length b.length) c.length ∧
    (i < min (min a.length b.length) c.length →
      (s390VecSel a b c)[i]? =
        some (if c.getD i 0 ≠ 0 then a.getD i 0 else b.getD i 0)) ∧
    (∀ z ∈ s390VecSel a b c, z ∈ a ∨ z ∈ b) := by
  have hget : ∀ j, (s390VecSel a b c)[j]? =
      if j < min (min a.length b.length) c.length then
        some (if c.getD j 0 ≠ 0 then a.getD j 0 else b.getD j 0)
      else none := by
    intro j
    unfold s390VecSel
    rw [fRangeMap_get?]
  constructor
  · unfold s390VecSel
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hget j] at hj
    by_cases hjlt : j < min (min a.length b.length) c.length
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      have ha : j < a.length := by
        have := Nat.lt_of_lt_of_le hjlt (Nat.min_le_left _ _)
        exact Nat.lt_of_lt_of_le this (Nat.min_le_left _ _)
      have hb : j < b.length := by
        have := Nat.lt_of_lt_of_le hjlt (Nat.min_le_left _ _)
        exact Nat.lt_of_lt_of_le this (Nat.min_le_right _ _)
      by_cases hc : c.getD j 0 ≠ 0
      · rw [ite_eq_left hc]
        left
        have hgd : a.getD j 0 = a[j] := by
          simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem ha]
        rw [hgd]
        exact List.getElem_mem ha
      · rw [ite_eq_right hc]
        right
        have hgd : b.getD j 0 = b[j] := by
          simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hb]
        rw [hgd]
        exact List.getElem_mem hb
    · rw [ite_eq_right hjlt] at hj
      contradiction

/-- `s390x_vec_pack`: even lanes of `a` followed by odd lanes of `b`. -/
def s390VecPack (a b : List Nat) : List Nat :=
  s390ParityLanes true a ++ s390ParityLanes false b

theorem s390VecPack_laws (a b : List Nat) (j : Nat) :
    (s390VecPack a b).length = (a.length + 1) / 2 + b.length / 2 ∧
    (j < (a.length + 1) / 2 →
      (s390VecPack a b)[j]? = a[2 * j]?) ∧
    ((a.length + 1) / 2 ≤ j →
      j < (a.length + 1) / 2 + b.length / 2 →
      (s390VecPack a b)[j]? =
        b[2 * (j - (a.length + 1) / 2) + 1]?) := by
  obtain ⟨hEL, hEG, hOL, hOG⟩ := s390ParityLanes_laws a j
  obtain ⟨hELb, hEGb, hOLb, hOGb⟩ := s390ParityLanes_laws b (j - (a.length + 1) / 2)
  constructor
  · unfold s390VecPack
    rw [List.length_append, hEL, hOLb]
  constructor
  · intro hj
    unfold s390VecPack
    rw [List.getElem?_append_left (by rw [hEL]; exact hj)]
    exact hEG
  · intro hge hlt
    unfold s390VecPack
    have hlena : (s390ParityLanes true a).length = (a.length + 1) / 2 := hEL
    rw [List.getElem?_append_right (by rw [hlena]; exact hge)]
    rw [hlena]
    exact hOGb

/-- Signed 16-bit saturation clamp used by `s390x_vec_packs`. -/
def s390ClampS16 (z : Int) : Int :=
  if z > 32767 then 32767
  else if z < -32768 then -32768
  else z

/-- `s390x_vec_packs`: saturate even lanes of `a` and odd lanes of `b` to
signed 16-bit range. -/
def s390VecPacks (a b : List Int) : List Int :=
  (s390ParityLanes true a).map s390ClampS16 ++
    (s390ParityLanes false b).map s390ClampS16

/-- `s390x_vec_packsu`: `s390x_vec_packs` followed by clamping negatives to 0
(matching the source's extra `if v < 0 then v = 0`). -/
def s390VecPacksu (a b : List Int) : List Int :=
  (s390VecPacks a b).map (fun z => if z < 0 then 0 else z)

theorem s390VecPacks_laws (a b : List Int) :
    (s390VecPacks a b).length = (a.length + 1) / 2 + b.length / 2 ∧
    (s390VecPacksu a b).length = (a.length + 1) / 2 + b.length / 2 ∧
    (∀ z ∈ s390VecPacks a b, -32768 ≤ z ∧ z ≤ 32767) ∧
    (∀ z ∈ s390VecPacksu a b, 0 ≤ z ∧ z ≤ 32767) := by
  obtain ⟨hELa, _, hOLa, _⟩ := s390ParityLanes_laws (α := Int) a 0
  obtain ⟨hELb, _, hOLb, _⟩ := s390ParityLanes_laws (α := Int) b 0
  have hpackLen : (s390VecPacks a b).length =
      (a.length + 1) / 2 + b.length / 2 := by
    unfold s390VecPacks
    rw [List.length_append, List.length_map, List.length_map, hELa, hOLb]
  have hclamp : ∀ z : Int,
      -32768 ≤ s390ClampS16 z ∧ s390ClampS16 z ≤ 32767 := by
    intro z
    unfold s390ClampS16
    by_cases h1 : z > 32767
    · rw [ite_eq_left h1]; constructor <;> omega
    · rw [ite_eq_right h1]
      by_cases h2 : z < -32768
      · rw [ite_eq_left h2]; constructor <;> omega
      · rw [ite_eq_right h2]; constructor <;> omega
  have hpackBound : ∀ z ∈ s390VecPacks a b,
      -32768 ≤ z ∧ z ≤ 32767 := by
    intro z hz
    unfold s390VecPacks at hz
    rw [List.mem_append] at hz
    rcases hz with hz | hz
    · rw [List.mem_map] at hz
      obtain ⟨x, _, rfl⟩ := hz
      exact hclamp x
    · rw [List.mem_map] at hz
      obtain ⟨x, _, rfl⟩ := hz
      exact hclamp x
  constructor
  · exact hpackLen
  constructor
  · unfold s390VecPacksu
    rw [List.length_map]
    exact hpackLen
  constructor
  · exact hpackBound
  · intro z hz
    unfold s390VecPacksu at hz
    rw [List.mem_map] at hz
    obtain ⟨w, hw, rfl⟩ := hz
    have hwb := hpackBound w hw
    by_cases hneg : w < 0
    · rw [ite_eq_left hneg]
      constructor <;> omega
    · rw [ite_eq_right hneg]
      constructor <;> omega

/-- Lane width inference `s390x_lane_w`. -/
def s390LaneW (a : List Nat) : Nat :=
  if a.length = 16 then 8
  else if a.length = 8 then 16
  else if a.length = 4 then 32
  else if a.length = 2 then 64
  else 32

/-- `s390x_vec_avg`: per-lane unsigned rounding average (`s390x_iop` op 16). -/
def s390VecAvg (a b : List Nat) : List Nat :=
  (List.range (min a.length b.length)).map (fun i =>
    archAvgU (a.getD i 0) (b.getD i 0) (s390LaneW a))

theorem s390VecAvg_laws (a b : List Nat) (i : Nat) :
    (s390VecAvg a b).length = min a.length b.length ∧
    (i < min a.length b.length →
      (s390VecAvg a b)[i]? =
        some (archAvgU (a.getD i 0) (b.getD i 0) (s390LaneW a))) ∧
    (∀ z ∈ s390VecAvg a b, z < 2 ^ (s390LaneW a)) ∧
    s390VecAvg a a = a.map (fun x => fUxW x (s390LaneW a)) := by
  have hget : ∀ j, (s390VecAvg a b)[j]? =
      if j < min a.length b.length then
        some (archAvgU (a.getD j 0) (b.getD j 0) (s390LaneW a))
      else none := by
    intro j
    unfold s390VecAvg
    rw [fRangeMap_get?]
  constructor
  · unfold s390VecAvg
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  constructor
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hget j] at hj
    by_cases hjlt : j < min a.length b.length
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      have hx := fUxW_lt (a.getD j 0) (s390LaneW a)
      have hy := fUxW_lt (b.getD j 0) (s390LaneW a)
      unfold archAvgU
      have hp := Nat.two_pow_pos (s390LaneW a)
      exact Nat.div_lt_of_lt_mul (by omega)
    · rw [ite_eq_right hjlt] at hj
      contradiction
  · apply List.ext_getElem?
    intro j
    unfold s390VecAvg
    rw [fRangeMap_get?]
    have hmap : (a.map (fun x => fUxW x (s390LaneW a)))[j]? =
        if j < a.length then some (fUxW (a.getD j 0) (s390LaneW a)) else none := by
      rw [List.getElem?_map]
      by_cases hj : j < a.length
      · rw [List.getElem?_eq_getElem hj]
        simp [List.getD_eq_getElem?_getD, hj]
      · rw [List.getElem?_eq_none (by omega)]
        simp [hj]
    rw [hmap]
    have hmin : min a.length a.length = a.length := Nat.min_self _
    rw [hmin]
    by_cases hj : j < a.length
    · rw [ite_eq_left hj, ite_eq_left hj]
      have hx := fUxW_lt (a.getD j 0) (s390LaneW a)
      have hp := Nat.two_pow_pos (s390LaneW a)
      have havg : archAvgU (a.getD j 0) (a.getD j 0) (s390LaneW a) =
          fUxW (a.getD j 0) (s390LaneW a) := by
        unfold archAvgU
        omega
      rw [havg]
    · rw [ite_eq_right hj, ite_eq_right hj]

/-- Popcount of the low `w` bits of `x`, by repeated halving. -/
def s390PopBits : Nat → Nat → Nat
  | _, 0 => 0
  | x, w + 1 => (x % 2) + s390PopBits (x / 2) w

/-- `s390x_vec_popcnt`: per-lane popcount (`s390x_iunop` op 21). -/
def s390VecPopcnt (a : List Nat) : List Nat :=
  a.map (fun x => s390PopBits x (s390LaneW a))

theorem s390VecPopcnt_laws (a : List Nat) (i : Nat) :
    (s390VecPopcnt a).length = a.length ∧
    (i < a.length →
      (s390VecPopcnt a)[i]? =
        some (s390PopBits (a.getD i 0) (s390LaneW a))) ∧
    (∀ z ∈ s390VecPopcnt a, z ≤ s390LaneW a) := by
  have hle : ∀ (x w : Nat), s390PopBits x w ≤ w := by
    intro x w
    induction w generalizing x with
    | zero =>
      unfold s390PopBits
      exact Nat.le_refl 0
    | succ w ih =>
      unfold s390PopBits
      have hmod : x % 2 ≤ 1 := Nat.le_of_lt_succ (Nat.mod_lt x (by decide))
      have hrec := ih (x / 2)
      omega
  have hget : ∀ j, (s390VecPopcnt a)[j]? =
      if j < a.length then
        some (s390PopBits (a.getD j 0) (s390LaneW a))
      else none := by
    intro j
    unfold s390VecPopcnt
    rw [List.getElem?_map]
    by_cases hj : j < a.length
    · rw [List.getElem?_eq_getElem hj]
      simp [List.getD_eq_getElem?_getD, hj]
    · rw [List.getElem?_eq_none (by omega)]
      simp [hj]
  constructor
  · unfold s390VecPopcnt
    rw [List.length_map]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  · intro z hz
    unfold s390VecPopcnt at hz
    rw [List.mem_map] at hz
    obtain ⟨x, _, rfl⟩ := hz
    exact hle x (s390LaneW a)

-- ===========================================================================
-- 8. riscv32.x / riscv64.x — scalar saturating halfword add/sub
-- ===========================================================================

/-- Signed 16-bit saturation (`arch.sat_s(_, 16)`). -/
def rvClampS16 (z : Int) : Int :=
  if z > 32767 then 32767
  else if z < -32768 then -32768
  else z

/-- Clamp a signed sum into the unsigned 16-bit range `0..65535` (matching
the source's clamp after signed `arch.sx` inputs). -/
def rvClampU16S (z : Int) : Int :=
  if z < 0 then 0
  else if z > 65535 then 65535
  else z

/-- `riscv32_kaddh`: signed 16-bit saturating add. -/
def rv32Kaddh (a b : Nat) : Nat :=
  fLowBits (rvClampS16 (fSxW a 16 + fSxW b 16)) 16

/-- `riscv32_ksubh`: signed 16-bit saturating subtract. -/
def rv32Ksubh (a b : Nat) : Nat :=
  fLowBits (rvClampS16 (fSxW a 16 - fSxW b 16)) 16

/-- `riscv32_ukaddh`: signed inputs clamped to unsigned range. -/
def rv32Ukaddh (a b : Nat) : Nat :=
  fLowBits (rvClampU16S (fSxW a 16 + fSxW b 16)) 16

/-- `riscv32_uksubh`: signed inputs clamped to unsigned range. -/
def rv32Uksubh (a b : Nat) : Nat :=
  fLowBits (rvClampU16S (fSxW a 16 - fSxW b 16)) 16

theorem rv32KHalfSat_laws (a b : Nat) :
    rv32Kaddh a b < 65536 ∧
    rv32Ksubh a b < 65536 ∧
    (fSxW a 16 + fSxW b 16 > 32767 → rv32Kaddh a b = 32767) ∧
    (fSxW a 16 + fSxW b 16 < -32768 → rv32Kaddh a b = 32768) ∧
    (fSxW a 16 - fSxW b 16 > 32767 → rv32Ksubh a b = 32767) ∧
    (fSxW a 16 - fSxW b 16 < -32768 → rv32Ksubh a b = 32768) ∧
    (rv32Kaddh 32767 1 = 32767 ∧ rv32Kaddh 32768 0 = 32768 ∧
      rv32Ksubh 0 1 = 65535 ∧ rv32Ksubh 32768 32768 = 0) := by
  have hlow : ∀ (z : Int) (bits : Nat), fLowBits z bits < 2 ^ bits := by
    intro z bits
    unfold fLowBits
    have hpnat : 0 < 2 ^ bits := Nat.two_pow_pos bits
    have hne : (((2 ^ bits : Nat)) : Int) ≠ 0 := by
      exact_mod_cast (Nat.ne_of_gt hpnat)
    have hpos : (0 : Int) < (((2 ^ bits : Nat)) : Int) := by
      exact_mod_cast hpnat
    have h0 : 0 ≤ z % (((2 ^ bits : Nat)) : Int) := Int.emod_nonneg z hne
    have h1 : z % (((2 ^ bits : Nat)) : Int) < (((2 ^ bits : Nat)) : Int) :=
      Int.emod_lt_of_pos z hpos
    exact (Int.toNat_lt (n := 2 ^ bits) h0).mpr h1
  have hsatHi : ∀ z : Int, z > 32767 → rvClampS16 z = 32767 := by
    intro z hz
    unfold rvClampS16
    rw [ite_eq_left hz]
  have hsatLo : ∀ z : Int, z < -32768 → rvClampS16 z = -32768 := by
    intro z hz
    unfold rvClampS16
    rw [ite_eq_right (by omega), ite_eq_left hz]
  constructor
  · unfold rv32Kaddh
    exact hlow _ 16
  constructor
  · unfold rv32Ksubh
    exact hlow _ 16
  constructor
  · intro h
    unfold rv32Kaddh
    rw [hsatHi _ h]
    decide
  constructor
  · intro h
    unfold rv32Kaddh
    rw [hsatLo _ h]
    decide
  constructor
  · intro h
    unfold rv32Ksubh
    rw [hsatHi _ h]
    decide
  constructor
  · intro h
    unfold rv32Ksubh
    rw [hsatLo _ h]
    decide
  · decide

theorem rv32UkHalfSat_laws (a b : Nat) :
    rv32Ukaddh a b < 65536 ∧
    rv32Uksubh a b < 65536 ∧
    (fSxW a 16 + fSxW b 16 < 0 → rv32Ukaddh a b = 0) ∧
    (fSxW a 16 + fSxW b 16 > 65535 → rv32Ukaddh a b = 65535) ∧
    (fSxW a 16 - fSxW b 16 < 0 → rv32Uksubh a b = 0) ∧
    (fSxW a 16 - fSxW b 16 > 65535 → rv32Uksubh a b = 65535) ∧
    (rv32Ukaddh 65535 0 = 0 ∧ rv32Ukaddh 32767 1 = 32768 ∧
      rv32Ukaddh 0 0 = 0 ∧ rv32Uksubh 0 32768 = 32768 ∧
      rv32Uksubh 32767 32767 = 0) := by
  have hlow : ∀ (z : Int) (bits : Nat), fLowBits z bits < 2 ^ bits := by
    intro z bits
    unfold fLowBits
    have hpnat : 0 < 2 ^ bits := Nat.two_pow_pos bits
    have hne : (((2 ^ bits : Nat)) : Int) ≠ 0 := by
      exact_mod_cast (Nat.ne_of_gt hpnat)
    have hpos : (0 : Int) < (((2 ^ bits : Nat)) : Int) := by
      exact_mod_cast hpnat
    have h0 : 0 ≤ z % (((2 ^ bits : Nat)) : Int) := Int.emod_nonneg z hne
    have h1 : z % (((2 ^ bits : Nat)) : Int) < (((2 ^ bits : Nat)) : Int) :=
      Int.emod_lt_of_pos z hpos
    exact (Int.toNat_lt (n := 2 ^ bits) h0).mpr h1
  have hsatLo : ∀ z : Int, z < 0 → rvClampU16S z = 0 := by
    intro z hz
    unfold rvClampU16S
    rw [ite_eq_left hz]
  have hsatHi : ∀ z : Int, z > 65535 → rvClampU16S z = 65535 := by
    intro z hz
    unfold rvClampU16S
    rw [ite_eq_right (by omega), ite_eq_left hz]
  constructor
  · unfold rv32Ukaddh
    exact hlow _ 16
  constructor
  · unfold rv32Uksubh
    exact hlow _ 16
  constructor
  · intro h
    unfold rv32Ukaddh
    rw [hsatLo _ h]
    decide
  constructor
  · intro h
    unfold rv32Ukaddh
    rw [hsatHi _ h]
    decide
  constructor
  · intro h
    unfold rv32Uksubh
    rw [hsatLo _ h]
    decide
  constructor
  · intro h
    unfold rv32Uksubh
    rw [hsatHi _ h]
    decide
  · decide

/-- `riscv64_kaddh` (body duplicated from `riscv32_kaddh`). -/
def rv64Kaddh (a b : Nat) : Nat :=
  fLowBits (rvClampS16 (fSxW a 16 + fSxW b 16)) 16

/-- `riscv64_ksubh` (body duplicated from `riscv32_ksubh`). -/
def rv64Ksubh (a b : Nat) : Nat :=
  fLowBits (rvClampS16 (fSxW a 16 - fSxW b 16)) 16

/-- `riscv64_ukaddh` (body duplicated from `riscv32_ukaddh`). -/
def rv64Ukaddh (a b : Nat) : Nat :=
  fLowBits (rvClampU16S (fSxW a 16 + fSxW b 16)) 16

/-- `riscv64_uksubh` (body duplicated from `riscv32_uksubh`). -/
def rv64Uksubh (a b : Nat) : Nat :=
  fLowBits (rvClampU16S (fSxW a 16 - fSxW b 16)) 16

theorem rv64HalfSat_laws (a b : Nat) :
    rv64Kaddh a b = rv32Kaddh a b ∧
    rv64Ksubh a b = rv32Ksubh a b ∧
    rv64Ukaddh a b = rv32Ukaddh a b ∧
    rv64Uksubh a b = rv32Uksubh a b ∧
    rv64Kaddh a b < 65536 ∧
    rv64Ksubh a b < 65536 ∧
    rv64Ukaddh a b < 65536 ∧
    rv64Uksubh a b < 65536 := by
  have h1 := rv32KHalfSat_laws a b
  have h2 := rv32UkHalfSat_laws a b
  exact ⟨rfl, rfl, rfl, rfl, h1.1, h1.2.1, h2.1, h2.2.1⟩

-- ===========================================================================
-- 9. hexagonv.x — vdeale, vshuff, vsxt/vzxt, vmux
-- ===========================================================================

/-- `hexagonv_vdeale`: first half of `a` followed by the first
`min(a.length/2, b.length/2)` lanes of `b`. -/
def hxVdeale (a b : List Nat) (_lane_w : Nat) : List Nat :=
  a.take (a.length / 2) ++
    b.take (min (a.length / 2) (b.length / 2))

theorem hxVdeale_laws (a b : List Nat) (lane_w j : Nat) :
    (hxVdeale a b lane_w).length =
        a.length / 2 + min (a.length / 2) (b.length / 2) ∧
    (j < a.length / 2 →
      (hxVdeale a b lane_w)[j]? = a[j]?) ∧
    (a.length / 2 ≤ j →
      j < a.length / 2 + min (a.length / 2) (b.length / 2) →
      (hxVdeale a b lane_w)[j]? = b[j - a.length / 2]?) := by
  have htakeLen : (a.take (a.length / 2)).length = a.length / 2 := by
    rw [List.length_take]
    exact Nat.min_eq_left (by omega)
  have hbtakeLen : (b.take (min (a.length / 2) (b.length / 2))).length =
      min (a.length / 2) (b.length / 2) := by
    rw [List.length_take]
    apply Nat.min_eq_left
    exact Nat.le_trans (Nat.min_le_right _ _) (Nat.div_le_self b.length 2)
  have hlen : (hxVdeale a b lane_w).length =
      a.length / 2 + min (a.length / 2) (b.length / 2) := by
    unfold hxVdeale
    rw [List.length_append, htakeLen, hbtakeLen]
  constructor
  · exact hlen
  constructor
  · intro hj
    unfold hxVdeale
    rw [List.getElem?_append_left (by rw [htakeLen]; exact hj)]
    rw [List.getElem?_take]
    rw [ite_eq_left hj]
  · intro hge hlt
    unfold hxVdeale
    rw [List.getElem?_append_right (by rw [htakeLen]; exact hge)]
    rw [htakeLen, List.getElem?_take]
    have hsub : j - a.length / 2 <
        min (a.length / 2) (b.length / 2) := by omega
    rw [ite_eq_left hsub]

/-- Pair-swap index: `0 ↦ 1`, `1 ↦ 0`, `2 ↦ 3`, ... -/
def hxSwapPair (i : Nat) : Nat :=
  if i % 2 = 0 then i + 1 else i - 1

/-- `hexagonv_vshuff`: `merge = true` is identity; otherwise swap each adjacent
pair (`i ^ 1`), leaving the final odd lane unchanged.  The source `even`
parameter is unused. -/
def hxVshuff (a : List Nat) (_lane_w : Nat) (_even merge : Bool) : List Nat :=
  if merge then a
  else
    (List.range a.length).map (fun i =>
      if hxSwapPair i < a.length then a.getD (hxSwapPair i) 0
      else a.getD i 0)

theorem hxVshuff_laws (a : List Nat) (lane_w : Nat) (e1 e2 merge : Bool) :
    (hxVshuff a lane_w e1 merge).length = a.length ∧
    hxVshuff a lane_w e1 true = a ∧
    hxVshuff a lane_w e1 merge = hxVshuff a lane_w e2 merge ∧
    (∀ z ∈ hxVshuff a lane_w e1 merge, z ∈ a) ∧
    (2 ≤ a.length →
      (hxVshuff a lane_w e1 false)[0]? = a[1]? ∧
      (hxVshuff a lane_w e1 false)[1]? = a[0]?) := by
  have hbody : ∀ m : Bool, m = false → ∀ j,
      (hxVshuff a lane_w e1 m)[j]? =
        if j < a.length then
          some (if hxSwapPair j < a.length then a.getD (hxSwapPair j) 0
                else a.getD j 0)
        else none := by
    intro m hm j
    subst m
    unfold hxVshuff
    rw [ite_eq_right (by decide)]
    rw [fRangeMap_get?]
  have hlen : ∀ m, (hxVshuff a lane_w e1 m).length = a.length := by
    intro m
    unfold hxVshuff
    by_cases hm : m = true
    · rw [ite_eq_left hm]
    · rw [ite_eq_right hm, List.length_map, List.length_range]
  have hmerge : hxVshuff a lane_w e1 true = a := by
    unfold hxVshuff
    rfl
  have hindep : hxVshuff a lane_w e1 merge = hxVshuff a lane_w e2 merge := by
    unfold hxVshuff
    by_cases hm : merge = true <;> simp [hm]
  have hmem : ∀ z ∈ hxVshuff a lane_w e1 merge, z ∈ a := by
    intro z hz
    by_cases hm : merge = true
    · have hout : hxVshuff a lane_w e1 merge = a := by
        unfold hxVshuff; rw [ite_eq_left hm]
      rw [hout] at hz
      exact hz
    · have hmf : merge = false := by
        cases merge with
        | false => rfl
        | true => exact False.elim (hm rfl)
      subst merge
      rw [List.mem_iff_getElem?] at hz
      obtain ⟨j, hj⟩ := hz
      rw [hbody false rfl j] at hj
      by_cases hjlt : j < a.length
      · rw [ite_eq_left hjlt] at hj
        simp only [Option.some.injEq] at hj
        rw [← hj]
        by_cases hs : hxSwapPair j < a.length
        · rw [ite_eq_left hs]
          have hgd : a.getD (hxSwapPair j) 0 = a[hxSwapPair j] := by
            simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hs]
          rw [hgd]
          exact List.getElem_mem hs
        · rw [ite_eq_right hs]
          have hgd : a.getD j 0 = a[j] := by
            simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hjlt]
          rw [hgd]
          exact List.getElem_mem hjlt
      · rw [ite_eq_right hjlt] at hj
        contradiction
  constructor
  · exact hlen merge
  constructor
  · exact hmerge
  constructor
  · exact hindep
  constructor
  · exact hmem
  · intro h2
    have hlen0 : 0 < a.length := by omega
    have hlen1 : 1 < a.length := by omega
    have h00 : hxSwapPair 0 = 1 := by decide
    have h01 : hxSwapPair 1 = 0 := by decide
    constructor
    · rw [hbody false rfl 0, ite_eq_left hlen0, h00, ite_eq_left hlen1]
      simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hlen1]
    · rw [hbody false rfl 1, ite_eq_left hlen1, h01, ite_eq_left hlen0]
      simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hlen0]

/-- Signed-extended vector lane (`hexagonv_vsxt` lane). -/
def hxSxtLane (x src_w dst_w : Nat) : Nat :=
  fLowBits (ppcSx x src_w) dst_w

/-- Zero-extended vector lane (`hexagonv_vzxt` lane). -/
def hxZxtLane (x src_w dst_w : Nat) : Nat :=
  fLowBits ((fUxW x src_w : Int)) dst_w

def hxVsxtLo (a : List Nat) (src_w dst_w : Nat) : List Nat :=
  (a.take (a.length / 2)).map (fun x => hxSxtLane x src_w dst_w)

def hxVsxtHi (a : List Nat) (src_w dst_w : Nat) : List Nat :=
  (a.drop (a.length / 2)).map (fun x => hxSxtLane x src_w dst_w)

def hxVsxt (a : List Nat) (src_w dst_w : Nat) : List (List Nat) :=
  [hxVsxtLo a src_w dst_w, hxVsxtHi a src_w dst_w]

def hxVzxtLo (a : List Nat) (src_w dst_w : Nat) : List Nat :=
  (a.take (a.length / 2)).map (fun x => hxZxtLane x src_w dst_w)

def hxVzxtHi (a : List Nat) (src_w dst_w : Nat) : List Nat :=
  (a.drop (a.length / 2)).map (fun x => hxZxtLane x src_w dst_w)

def hxVzxt (a : List Nat) (src_w dst_w : Nat) : List (List Nat) :=
  [hxVzxtLo a src_w dst_w, hxVzxtHi a src_w dst_w]

theorem hxVsxtZxt_laws (a : List Nat) (src_w dst_w j : Nat) :
    (hxVsxtLo a src_w dst_w).length = a.length / 2 ∧
    (hxVsxtHi a src_w dst_w).length = a.length - a.length / 2 ∧
    (j < a.length / 2 →
      (hxVsxtLo a src_w dst_w)[j]? =
        some (hxSxtLane (a.getD j 0) src_w dst_w)) ∧
    (j < a.length - a.length / 2 →
      (hxVsxtHi a src_w dst_w)[j]? =
        some (hxSxtLane (a.getD (a.length / 2 + j) 0) src_w dst_w)) ∧
    (∀ z ∈ hxVsxtLo a src_w dst_w, z < 2 ^ dst_w) ∧
    (∀ z ∈ hxVsxtHi a src_w dst_w, z < 2 ^ dst_w) ∧
    (hxVsxt a src_w dst_w).length = 2 ∧
    ((hxVsxt a src_w dst_w)[0]? = some (hxVsxtLo a src_w dst_w)) ∧
    ((hxVsxt a src_w dst_w)[1]? = some (hxVsxtHi a src_w dst_w)) ∧
    (hxVzxtLo a src_w dst_w).length = a.length / 2 ∧
    (hxVzxtHi a src_w dst_w).length = a.length - a.length / 2 ∧
    (j < a.length / 2 →
      (hxVzxtLo a src_w dst_w)[j]? =
        some (hxZxtLane (a.getD j 0) src_w dst_w)) ∧
    (j < a.length - a.length / 2 →
      (hxVzxtHi a src_w dst_w)[j]? =
        some (hxZxtLane (a.getD (a.length / 2 + j) 0) src_w dst_w)) ∧
    (∀ z ∈ hxVzxtLo a src_w dst_w, z < 2 ^ dst_w) ∧
    (∀ z ∈ hxVzxtHi a src_w dst_w, z < 2 ^ dst_w) ∧
    (hxVzxt a src_w dst_w).length = 2 ∧
    ((hxVzxt a src_w dst_w)[0]? = some (hxVzxtLo a src_w dst_w)) ∧
    ((hxVzxt a src_w dst_w)[1]? = some (hxVzxtHi a src_w dst_w)) := by
  have hlow : ∀ (z : Int) (bits : Nat), fLowBits z bits < 2 ^ bits := by
    intro z bits
    unfold fLowBits
    have hpnat : 0 < 2 ^ bits := Nat.two_pow_pos bits
    have hne : (((2 ^ bits : Nat)) : Int) ≠ 0 := by
      exact_mod_cast (Nat.ne_of_gt hpnat)
    have hpos : (0 : Int) < (((2 ^ bits : Nat)) : Int) := by
      exact_mod_cast hpnat
    have h0 : 0 ≤ z % (((2 ^ bits : Nat)) : Int) := Int.emod_nonneg z hne
    have h1 : z % (((2 ^ bits : Nat)) : Int) < (((2 ^ bits : Nat)) : Int) :=
      Int.emod_lt_of_pos z hpos
    exact (Int.toNat_lt (n := 2 ^ bits) h0).mpr h1
  have htakeLen : (a.take (a.length / 2)).length = a.length / 2 := by
    rw [List.length_take]
    exact Nat.min_eq_left (by omega)
  have hdropLen : (a.drop (a.length / 2)).length =
      a.length - a.length / 2 := by
    rw [List.length_drop]
  have htakeGet : ∀ (f : Nat → Nat) (k : Nat), k < a.length / 2 →
      ((a.take (a.length / 2)).map f)[k]? = some (f (a.getD k 0)) := by
    intro f k hk
    rw [List.getElem?_map, List.getElem?_take, ite_eq_left hk]
    have hlt : k < a.length := by omega
    rw [List.getElem?_eq_getElem hlt]
    simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hlt]
  have hdropGet : ∀ (f : Nat → Nat) (k : Nat),
      k < a.length - a.length / 2 →
      ((a.drop (a.length / 2)).map f)[k]? =
        some (f (a.getD (a.length / 2 + k) 0)) := by
    intro f k hk
    rw [List.getElem?_map, List.getElem?_drop]
    have hlt : a.length / 2 + k < a.length := by omega
    rw [List.getElem?_eq_getElem hlt]
    simp [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hlt]
  have hsxtLoBound : ∀ z ∈ hxVsxtLo a src_w dst_w, z < 2 ^ dst_w := by
    intro z hz
    unfold hxVsxtLo at hz
    rw [List.mem_map] at hz
    obtain ⟨x, _, rfl⟩ := hz
    unfold hxSxtLane
    exact hlow _ _
  have hsxtHiBound : ∀ z ∈ hxVsxtHi a src_w dst_w, z < 2 ^ dst_w := by
    intro z hz
    unfold hxVsxtHi at hz
    rw [List.mem_map] at hz
    obtain ⟨x, _, rfl⟩ := hz
    unfold hxSxtLane
    exact hlow _ _
  have hzxtLoBound : ∀ z ∈ hxVzxtLo a src_w dst_w, z < 2 ^ dst_w := by
    intro z hz
    unfold hxVzxtLo at hz
    rw [List.mem_map] at hz
    obtain ⟨x, _, rfl⟩ := hz
    unfold hxZxtLane
    exact hlow _ _
  have hzxtHiBound : ∀ z ∈ hxVzxtHi a src_w dst_w, z < 2 ^ dst_w := by
    intro z hz
    unfold hxVzxtHi at hz
    rw [List.mem_map] at hz
    obtain ⟨x, _, rfl⟩ := hz
    unfold hxZxtLane
    exact hlow _ _
  constructor
  · unfold hxVsxtLo
    rw [List.length_map, htakeLen]
  constructor
  · unfold hxVsxtHi
    rw [List.length_map, hdropLen]
  constructor
  · intro hj
    exact htakeGet (fun x => hxSxtLane x src_w dst_w) j hj
  constructor
  · intro hj
    exact hdropGet (fun x => hxSxtLane x src_w dst_w) j hj
  constructor
  · exact hsxtLoBound
  constructor
  · exact hsxtHiBound
  constructor
  · unfold hxVsxt
    rfl
  constructor
  · unfold hxVsxt
    rfl
  constructor
  · unfold hxVsxt
    rfl
  constructor
  · unfold hxVzxtLo
    rw [List.length_map, htakeLen]
  constructor
  · unfold hxVzxtHi
    rw [List.length_map, hdropLen]
  constructor
  · intro hj
    exact htakeGet (fun x => hxZxtLane x src_w dst_w) j hj
  constructor
  · intro hj
    exact hdropGet (fun x => hxZxtLane x src_w dst_w) j hj
  constructor
  · exact hzxtLoBound
  constructor
  · exact hzxtHiBound
  constructor
  · unfold hxVzxt
    rfl
  constructor
  · unfold hxVzxt
    rfl
  · unfold hxVzxt
    rfl

/-- `hexagonv_vmux`: select `ux(a[i], lane_w)` where predicate true, else
`ux(b[i], lane_w)`; a missing predicate lane behaves as false. -/
def hxVmux (pred : List Bool) (a b : List Nat) (lane_w : Nat) : List Nat :=
  (List.range (min a.length b.length)).map (fun i =>
    if pred.getD i false then fUxW (a.getD i 0) lane_w
    else fUxW (b.getD i 0) lane_w)

/-- `hexagonv_vselect` is an alias of `hexagonv_vmux` in the source. -/
def hxVselect (pred : List Bool) (a b : List Nat) (lane_w : Nat) : List Nat :=
  hxVmux pred a b lane_w

theorem hxVmux_laws (pred : List Bool) (a b : List Nat) (lane_w i : Nat) :
    (hxVmux pred a b lane_w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (hxVmux pred a b lane_w)[i]? =
        some (if pred.getD i false then fUxW (a.getD i 0) lane_w
              else fUxW (b.getD i 0) lane_w)) ∧
    (∀ z ∈ hxVmux pred a b lane_w, z < 2 ^ lane_w) ∧
    hxVselect pred a b lane_w = hxVmux pred a b lane_w := by
  have hget : ∀ j, (hxVmux pred a b lane_w)[j]? =
      if j < min a.length b.length then
        some (if pred.getD j false then fUxW (a.getD j 0) lane_w
              else fUxW (b.getD j 0) lane_w)
      else none := by
    intro j
    unfold hxVmux
    rw [fRangeMap_get?]
  constructor
  · unfold hxVmux
    rw [List.length_map, List.length_range]
  constructor
  · intro hi
    rw [hget i, ite_eq_left hi]
  constructor
  · intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    rw [hget j] at hj
    by_cases hjlt : j < min a.length b.length
    · rw [ite_eq_left hjlt] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      by_cases hp : pred.getD j false = true
      · rw [ite_eq_left hp]
        exact fUxW_lt _ lane_w
      · rw [ite_eq_right hp]
        exact fUxW_lt _ lane_w
    · rw [ite_eq_right hjlt] at hj
      contradiction
  · rfl

-- ===========================================================================
-- 10. amdgpu.x — perm selector, permlane/wrapper bundle, wave ids
-- ===========================================================================

/-- 2-bit selector per lane: `(selector >> (2*lane)) & 3` on nonnegative
`selector`. -/
def amdgpuPermSel (selector lane : Nat) : Nat :=
  (selector / 2 ^ (2 * lane)) % 4

/-- `amdgpu_perm`: select `src0`/`src1` by the 2-bit lane selector (even
selector bits pick `src0`, odd pick `src1`), masked to 32 bits. -/
def amdgpuPerm (src0 src1 selector lane : Nat) : Nat :=
  fUxW (if amdgpuPermSel selector lane % 2 = 0 then src0 else src1) 32

theorem amdgpuPerm_laws (src0 src1 selector lane : Nat) :
    amdgpuPermSel selector lane < 4 ∧
    amdgpuPerm src0 src1 selector lane < 2 ^ 32 ∧
    (amdgpuPermSel selector lane % 2 = 0 →
      amdgpuPerm src0 src1 selector lane = fUxW src0 32) ∧
    (amdgpuPermSel selector lane % 2 ≠ 0 →
      amdgpuPerm src0 src1 selector lane = fUxW src1 32) ∧
    amdgpuPerm src0 src0 selector lane = fUxW src0 32 ∧
    (amdgpuPerm 7 9 0 0 = 7 ∧ amdgpuPerm 7 9 1 0 = 9 ∧
      amdgpuPerm 7 9 4 1 = 9 ∧ amdgpuPerm 7 9 4 0 = 7) := by
  constructor
  · unfold amdgpuPermSel
    exact Nat.mod_lt _ (by decide)
  constructor
  · unfold amdgpuPerm
    exact fUxW_lt _ 32
  constructor
  · intro h
    unfold amdgpuPerm
    rw [ite_eq_left h]
  constructor
  · intro h
    unfold amdgpuPerm
    rw [ite_eq_right h]
  constructor
  · unfold amdgpuPerm
    by_cases h : amdgpuPermSel selector lane % 2 = 0
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]
  · decide

/-- `amdgpu_permlane16_u32` / `amdgpu_permlanex16_u32`: XOR combine
(`src2`/`src3` are unused in the source body). -/
def amdgpuPerlaneXor (old src0 src1 : Nat) : Nat :=
  fUxW (src0 ^^^ src1 ^^^ old) 32

/-- `amdgpu_permlane16_var` / `amdgpu_permlanex16_var`: identity on `old`. -/
def amdgpuPerlaneVar (old : Nat) : Nat := fUxW old 32

/-- `amdgpu_permlane64_u32`: 32-bit truncation. -/
def amdgpuPerlane64 (value : Nat) : Nat := fUxW value 32

/-- `amdgpu_permlane16_swap` / `amdgpu_permlane32_swap`: swap the pair. -/
def amdgpuSwapPair (a b : Nat) : Nat × Nat := (b, a)

/-- `amdgpu_update_dpp`: 32-bit truncation of `src` (other arguments unused). -/
def amdgpuUpdateDpp (src : Nat) : Nat := fUxW src 32

/-- `amdgpu_ds_permute` / `amdgpu_ds_bpermute`: 32-bit truncation. -/
def amdgpuDsPermute (value : Nat) : Nat := fUxW value 32
def amdgpuDsBpermute (value : Nat) : Nat := fUxW value 32

theorem amdgpuPerlane_laws (old src0 src1 value a b : Nat) :
    amdgpuPerlaneXor old src0 src1 < 2 ^ 32 ∧
    amdgpuPerlaneXor old src0 src1 = amdgpuPerlaneXor old src1 src0 ∧
    amdgpuPerlaneXor old src0 src0 = fUxW old 32 ∧
    amdgpuPerlaneVar old < 2 ^ 32 ∧
    amdgpuPerlane64 value < 2 ^ 32 ∧
    amdgpuUpdateDpp value < 2 ^ 32 ∧
    amdgpuDsPermute value < 2 ^ 32 ∧
    amdgpuDsBpermute value < 2 ^ 32 ∧
    (amdgpuSwapPair a b).1 = b ∧
    (amdgpuSwapPair a b).2 = a ∧
    amdgpuSwapPair (amdgpuSwapPair a b).1 (amdgpuSwapPair a b).2 = (a, b) := by
  constructor
  · unfold amdgpuPerlaneXor
    exact fUxW_lt _ 32
  constructor
  · unfold amdgpuPerlaneXor
    rw [Nat.xor_comm src0 src1]
  constructor
  · unfold amdgpuPerlaneXor
    rw [Nat.xor_self, Nat.zero_xor]
  constructor
  · unfold amdgpuPerlaneVar
    exact fUxW_lt _ 32
  constructor
  · unfold amdgpuPerlane64
    exact fUxW_lt _ 32
  constructor
  · unfold amdgpuUpdateDpp
    exact fUxW_lt _ 32
  constructor
  · unfold amdgpuDsPermute
    exact fUxW_lt _ 32
  constructor
  · unfold amdgpuDsBpermute
    exact fUxW_lt _ 32
  constructor
  · rfl
  constructor
  · rfl
  · rfl

/-- Wavefront size model (`amdgpu_wavefrontsize`). -/
def amdgpuWavefrontSize (w : List Nat) : Nat := w.length

/-- `amdgpu_wave_id`: `workitem / wave_size` (source default `wave_size = 64`). -/
def amdgpuWaveId (workitem wave_size : Nat) : Nat :=
  workitem / wave_size

/-- `amdgpu_s_get_waveid_in_workgroup`: `(workitem / wave_size) % 16`. -/
def amdgpuWaveIdInWorkgroup (workitem wave_size : Nat) : Nat :=
  (workitem / wave_size) % 16

theorem amdgpuWave_laws (workitem wave_size : Nat) (wave : List Nat) :
    amdgpuWavefrontSize wave = wave.length ∧
    amdgpuWaveIdInWorkgroup workitem wave_size < 16 ∧
    amdgpuWaveIdInWorkgroup workitem wave_size =
      amdgpuWaveId workitem wave_size % 16 ∧
    (0 < wave_size → workitem < wave_size →
      amdgpuWaveId workitem wave_size = 0) ∧
    (0 < wave_size →
      amdgpuWaveId (workitem * wave_size) wave_size = workitem) ∧
    (wave_size = 0 → amdgpuWaveId workitem wave_size = 0) := by
  constructor
  · rfl
  constructor
  · unfold amdgpuWaveIdInWorkgroup
    exact Nat.mod_lt _ (by decide)
  constructor
  · rfl
  constructor
  · intro hpos hlt
    unfold amdgpuWaveId
    exact Nat.div_eq_of_lt hlt
  constructor
  · intro hpos
    unfold amdgpuWaveId
    exact Nat.mul_div_left workitem hpos
  · intro hz
    unfold amdgpuWaveId
    rw [hz]
    exact Nat.div_zero workitem

end XDesign.Stdlib.ArchMoreF
