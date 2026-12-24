/-
  XDesign.StdlibArchMoreG
  -----------------------
  Additional Lean 4 contract models (core/Init only, no Mathlib) for selected
  pure function families in X's `stdlib/ext/arch` capability modules that were
  not modelled by `StdlibExtMop.lean` or `StdlibArchMore.lean` through
  `StdlibArchMoreF.lean` (see `formal/ProofLedgerArchMoreG.md`):

  * `arch.x`      -- element/vector bitwise, min/max, saturating and compare
                    helpers (`arch_e_*`, `arch_k_*`), lane insert/extract,
                    concat/half and vector-extract helpers.
  * `loongv.x`    -- predicate test helpers (`testnz`), unsigned lane division,
                    signed saturating lane add/sub, byte shuffle, CRC bit step,
                    lane replication, shuffle-lane and mask-lane helpers.
  * `x86half.x`   -- bf16 conversion (`f32_to_bf16_bits`), scalar merge/zero-mask
                    wrappers, PCMPSTR element/null search helpers, DBSAD.
  * `aarch64.x`   -- per-lane bit reverse, saturating abs/neg and compare
                    wrapper.
  * `armv.x`      -- DSP saturating 32-bit add/sub/double and P128 xor wrapper.
  * `powerpc.x` / `powerpc64.x` -- `vec_sel`, `vec_sum2s` and the 64-bit
                    `vec_sel` duplicate.
  * `s390x.x`     -- vector count-leading/trailing zeros, `vec_sum2/4`,
                    `vec_revb`.
  * `riscv32.x` / `riscv64.x` -- carry-less multiply family (`clmul*`).
  * `hexagonv.x`  -- leading/transition bit scans, bit reverse and signed
                    clipping/saturation.
  * `amdgpu.x`    -- unmodelled lane read/write and unsigned reduce wrappers.

  Conventions
  * Lane/bit patterns are `Nat` low-bit values (`uxW v w = v % 2^w`); signed
    interpretations use `sxW` into `Int` (the `w < 64` branch matches the
    source; wider widths are handled by branch-qualified contracts).
  * Vectors are `List Nat`; binary vector loops stop at the shorter list
    (modelled with `List.zipWith`), matching the source guards.
  * All proofs are kernel proofs: condition splits use `by_cases` with
    `ite_eq_left`/`ite_eq_right`, arithmetic uses `omega`, and `decide` is
    used only on closed concrete facts.  No proof escapes or restricted
    list/condition-split constructs are used.
  * Negative X integers, negative shifts, out-of-range source array accesses,
    panics, FFI, memory and hardware state are not modelled; see the ledger
    for per-module gaps.
-/
import Init

namespace XDesign.Stdlib.ArchMoreG

-- ===========================================================================
-- 0. Shared helpers
-- ===========================================================================

/-- Low-`w`-bit unsigned truncation (`arch.ux` / `bits.mask`). -/
def uxW (v w : Nat) : Nat := v % 2 ^ w

/-- `bits.mask w = 2^w - 1`. -/
def maskW (w : Nat) : Nat := 2 ^ w - 1

/-- Signed value of an unsigned `w`-bit pattern. -/
def sxVal (u w : Nat) : Int :=
  if u < 2 ^ (w - 1) then (u : Int) else (u : Int) - ((2 ^ w : Nat) : Int)

/-- Signed interpretation of a low-`w`-bit pattern (`arch.sx` for `w < 64`). -/
def sxW (v w : Nat) : Int :=
  if w = 0 then 0 else sxVal (v % 2 ^ w) w

theorem maskW_lt (w : Nat) : maskW w < 2 ^ w := by
  unfold maskW
  have hp := Nat.two_pow_pos w
  omega

theorem uxW_lt (v w : Nat) : uxW v w < 2 ^ w := by
  unfold uxW
  exact Nat.mod_lt v (Nat.two_pow_pos w)

theorem rangeMap_get? {α : Type} (f : Nat → α) (n i : Nat) :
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

/-- `sxW` is injective on low-`w`-bit patterns. -/
theorem sxW_eq_iff (x y w : Nat) : sxW x w = sxW y w ↔ uxW x w = uxW y w := by
  unfold sxW uxW
  by_cases hw : w = 0
  · subst hw
    simp [Nat.mod_one]
  · rw [ite_eq_right hw, ite_eq_right hw]
    have h2w : 2 ^ w = 2 * 2 ^ (w - 1) := by
      have hh : w = (w - 1) + 1 := by omega
      have h1 : 2 ^ w = 2 ^ ((w - 1) + 1) := congrArg (fun k : Nat => 2 ^ k) hh
      calc 2 ^ w = 2 ^ ((w - 1) + 1) := h1
        _ = 2 ^ (w - 1) * 2 := by rw [Nat.pow_succ]
        _ = 2 * 2 ^ (w - 1) := by rw [Nat.mul_comm]
    have hHle : 2 ^ (w - 1) ≤ 2 ^ w := by omega
    unfold sxVal
    by_cases hx : x % 2 ^ w < 2 ^ (w - 1)
    · by_cases hy : y % 2 ^ w < 2 ^ (w - 1)
      · rw [ite_eq_left hx, ite_eq_left hy]
        constructor
        · intro h; exact_mod_cast h
        · intro h; rw [h]
      · rw [ite_eq_left hx, ite_eq_right hy]
        constructor
        · intro h
          have hxI : (0 : Int) ≤ (x % 2 ^ w : Int) := by exact_mod_cast Nat.zero_le _
          have hyI : (2 ^ (w - 1) : Int) ≤ (y % 2 ^ w : Int) := by
            exact_mod_cast Nat.le_of_not_lt hy
          have hH : (2 ^ (w - 1) : Int) ≤ ((2 ^ w : Nat) : Int) := by
            exact_mod_cast hHle
          omega
        · intro h; omega
    · by_cases hy : y % 2 ^ w < 2 ^ (w - 1)
      · rw [ite_eq_right hx, ite_eq_left hy]
        constructor
        · intro h
          have hxI : (2 ^ (w - 1) : Int) ≤ (x % 2 ^ w : Int) := by
            exact_mod_cast Nat.le_of_not_lt hx
          have hyI : (y % 2 ^ w : Int) < 2 ^ (w - 1) := by exact_mod_cast hy
          have hH : (2 ^ (w - 1) : Int) ≤ ((2 ^ w : Nat) : Int) := by
            exact_mod_cast hHle
          omega
        · intro h; omega
      · rw [ite_eq_right hx, ite_eq_right hy]
        constructor
        · intro h; omega
        · intro h; rw [h]

-- ===========================================================================
-- 1. arch.x — element and vector integer helpers
-- ===========================================================================

/-- `arch_ux` model with the source's `& bits.mask(w)`. -/
def aUx (v w : Nat) : Nat := uxW v w

/-- `arch_sx` model (the `w < 64` branch; wider lanes return the input). -/
def aSx (v w : Nat) : Int := sxW v w

/-- `arch_e_and(x, y, w)`. -/
def eAnd (x y w : Nat) : Nat := aUx x w &&& aUx y w

/-- `arch_e_or(x, y, w)`. -/
def eOr (x y w : Nat) : Nat := aUx x w ||| aUx y w

/-- `arch_e_xor(x, y, w)`. -/
def eXor (x y w : Nat) : Nat := aUx x w ^^^ aUx y w

/-- `arch_e_andnot(x, y, w)`: `(~x) & y`. -/
def eAndnot (x y w : Nat) : Nat := (aUx x w ^^^ maskW w) &&& aUx y w

/-- `arch_k_and_i(a, b, w)`. -/
def kAnd (a b : List Nat) (w : Nat) : List Nat :=
  List.zipWith (fun x y => eAnd x y w) a b

/-- `arch_k_or_i(a, b, w)`. -/
def kOr (a b : List Nat) (w : Nat) : List Nat :=
  List.zipWith (fun x y => eOr x y w) a b

/-- `arch_k_xor_i(a, b, w)`. -/
def kXor (a b : List Nat) (w : Nat) : List Nat :=
  List.zipWith (fun x y => eXor x y w) a b

/-- `arch_k_andnot_i(a, b, w)`. -/
def kAndnot (a b : List Nat) (w : Nat) : List Nat :=
  List.zipWith (fun x y => eAndnot x y w) a b

theorem archBitwiseScalar_laws (x y w : Nat) :
    eAnd x y w < 2 ^ w ∧
    eAnd x y w = eAnd y x w ∧
    eAnd x x w = aUx x w ∧
    eOr x y w < 2 ^ w ∧
    eOr x y w = eOr y x w ∧
    eOr x x w = aUx x w ∧
    eXor x y w < 2 ^ w ∧
    eXor x y w = eXor y x w ∧
    eXor x x w = 0 ∧
    eXor x 0 w = aUx x w ∧
    eAndnot x y w < 2 ^ w ∧
    eAndnot x x w = 0 ∧
    eAndnot x 0 w = 0 ∧
    eAndnot 0 y w = aUx y w := by
  have hx := uxW_lt x w
  have hy := uxW_lt y w
  constructor
  · unfold eAnd; exact Nat.and_lt_two_pow _ hy
  constructor
  · unfold eAnd; exact Nat.and_comm _ _
  constructor
  · unfold eAnd; exact Nat.and_self _
  constructor
  · unfold eOr; exact Nat.or_lt_two_pow hx hy
  constructor
  · unfold eOr; exact Nat.or_comm _ _
  constructor
  · unfold eOr; exact Nat.or_self _
  constructor
  · unfold eXor; exact Nat.xor_lt_two_pow hx hy
  constructor
  · unfold eXor; exact Nat.xor_comm _ _
  constructor
  · unfold eXor; exact Nat.xor_self _
  constructor
  · change (x % 2 ^ w ^^^ (0 % 2 ^ w)) = x % 2 ^ w
    rw [Nat.zero_mod, Nat.xor_zero]
  constructor
  · unfold eAndnot; exact Nat.and_lt_two_pow _ hy
  constructor
  · apply Nat.eq_of_testBit_eq
    intro k
    unfold eAndnot aUx
    rw [Nat.testBit_and, Nat.testBit_xor]
    unfold uxW
    rw [Nat.testBit_mod_two_pow]
    have hm : Nat.testBit (maskW w) k = decide (k < w) := by
      unfold maskW
      exact Nat.testBit_two_pow_sub_one w k
    rw [hm]
    by_cases hk : k < w
    · rw [decide_eq_true hk]
      cases Nat.testBit x k <;> simp
    · rw [decide_eq_false hk]
      simp
  constructor
  · unfold eAndnot aUx
    change (x % 2 ^ w ^^^ maskW w) &&& (0 % 2 ^ w) = 0
    rw [Nat.zero_mod, Nat.and_zero]
  · unfold eAndnot aUx
    change (0 % 2 ^ w ^^^ maskW w) &&& (y % 2 ^ w) = y % 2 ^ w
    rw [Nat.zero_mod, Nat.zero_xor]
    unfold maskW
    rw [Nat.and_comm, Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_mod y (2 ^ w)

theorem archBitwiseVec_laws (a b : List Nat) (w i : Nat) :
    (kAnd a b w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (kAnd a b w)[i]? = some (eAnd (a.getD i 0) (b.getD i 0) w)) ∧
    (∀ z ∈ kAnd a b w, z < 2 ^ w) ∧
    (kOr a b w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (kOr a b w)[i]? = some (eOr (a.getD i 0) (b.getD i 0) w)) ∧
    (∀ z ∈ kOr a b w, z < 2 ^ w) ∧
    (kXor a b w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (kXor a b w)[i]? = some (eXor (a.getD i 0) (b.getD i 0) w)) ∧
    (∀ z ∈ kXor a b w, z < 2 ^ w) ∧
    (kAndnot a b w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (kAndnot a b w)[i]? = some (eAndnot (a.getD i 0) (b.getD i 0) w)) ∧
    (∀ z ∈ kAndnot a b w, z < 2 ^ w) ∧
    kAnd a a w = a.map (fun x => aUx x w) ∧
    kXor a a w = a.map (fun _ => 0) := by
  have hlenAnd : (kAnd a b w).length = min a.length b.length := by
    unfold kAnd; rw [List.length_zipWith]
  have hgetAnd : ∀ j, j < min a.length b.length →
      (kAnd a b w)[j]? = some (eAnd (a.getD j 0) (b.getD j 0) w) := by
    intro j hj
    have ha : j < a.length := Nat.lt_of_lt_of_le hj (Nat.min_le_left _ _)
    have hb : j < b.length := Nat.lt_of_lt_of_le hj (Nat.min_le_right _ _)
    unfold kAnd
    rw [List.getElem?_zipWith, List.getElem?_eq_getElem ha, List.getElem?_eq_getElem hb]
    simp only [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem ha,
      List.getElem?_eq_getElem hb, Option.getD_some]
  have hmemAnd : ∀ z ∈ kAnd a b w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < min a.length b.length
    · have hgj := hgetAnd j h
      rw [hgj] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact (archBitwiseScalar_laws (a.getD j 0) (b.getD j 0) w).1
    · have hnone : (kAnd a b w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlenAnd]
        omega
      rw [hnone] at hj
      contradiction
  have hlenOr : (kOr a b w).length = min a.length b.length := by
    unfold kOr; rw [List.length_zipWith]
  have hgetOr : ∀ j, j < min a.length b.length →
      (kOr a b w)[j]? = some (eOr (a.getD j 0) (b.getD j 0) w) := by
    intro j hj
    have ha : j < a.length := Nat.lt_of_lt_of_le hj (Nat.min_le_left _ _)
    have hb : j < b.length := Nat.lt_of_lt_of_le hj (Nat.min_le_right _ _)
    unfold kOr
    rw [List.getElem?_zipWith, List.getElem?_eq_getElem ha, List.getElem?_eq_getElem hb]
    simp only [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem ha,
      List.getElem?_eq_getElem hb, Option.getD_some]
  have hmemOr : ∀ z ∈ kOr a b w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < min a.length b.length
    · have hgj := hgetOr j h
      rw [hgj] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact (archBitwiseScalar_laws (a.getD j 0) (b.getD j 0) w).2.2.2.1
    · have hnone : (kOr a b w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlenOr]
        omega
      rw [hnone] at hj
      contradiction
  have hlenXor : (kXor a b w).length = min a.length b.length := by
    unfold kXor; rw [List.length_zipWith]
  have hgetXor : ∀ j, j < min a.length b.length →
      (kXor a b w)[j]? = some (eXor (a.getD j 0) (b.getD j 0) w) := by
    intro j hj
    have ha : j < a.length := Nat.lt_of_lt_of_le hj (Nat.min_le_left _ _)
    have hb : j < b.length := Nat.lt_of_lt_of_le hj (Nat.min_le_right _ _)
    unfold kXor
    rw [List.getElem?_zipWith, List.getElem?_eq_getElem ha, List.getElem?_eq_getElem hb]
    simp only [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem ha,
      List.getElem?_eq_getElem hb, Option.getD_some]
  have hmemXor : ∀ z ∈ kXor a b w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < min a.length b.length
    · have hgj := hgetXor j h
      rw [hgj] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact (archBitwiseScalar_laws (a.getD j 0) (b.getD j 0) w).2.2.2.2.2.2.1
    · have hnone : (kXor a b w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlenXor]
        omega
      rw [hnone] at hj
      contradiction
  have hlenAn : (kAndnot a b w).length = min a.length b.length := by
    unfold kAndnot; rw [List.length_zipWith]
  have hgetAn : ∀ j, j < min a.length b.length →
      (kAndnot a b w)[j]? = some (eAndnot (a.getD j 0) (b.getD j 0) w) := by
    intro j hj
    have ha : j < a.length := Nat.lt_of_lt_of_le hj (Nat.min_le_left _ _)
    have hb : j < b.length := Nat.lt_of_lt_of_le hj (Nat.min_le_right _ _)
    unfold kAndnot
    rw [List.getElem?_zipWith, List.getElem?_eq_getElem ha, List.getElem?_eq_getElem hb]
    simp only [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem ha,
      List.getElem?_eq_getElem hb, Option.getD_some]
  have hmemAn : ∀ z ∈ kAndnot a b w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < min a.length b.length
    · have hgj := hgetAn j h
      rw [hgj] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact (archBitwiseScalar_laws (a.getD j 0) (b.getD j 0) w).2.2.2.2.2.2.2.2.2.2.1
    · have hnone : (kAndnot a b w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlenAn]
        omega
      rw [hnone] at hj
      contradiction
  have hselfAnd : kAnd a a w = a.map (fun x => aUx x w) := by
    apply List.ext_getElem?
    intro j
    unfold kAnd
    rw [List.getElem?_zipWith, List.getElem?_map]
    by_cases hj : j < a.length
    · simp only [List.getElem?_eq_getElem hj]
      simp only [Option.some.injEq, Option.map_some]
      unfold eAnd
      rw [Nat.and_self]
    · have hnone : a[j]? = none := List.getElem?_eq_none (by omega)
      rw [hnone]
      simp
  have hselfXor : kXor a a w = a.map (fun _ => 0) := by
    apply List.ext_getElem?
    intro j
    unfold kXor
    rw [List.getElem?_zipWith, List.getElem?_map]
    by_cases hj : j < a.length
    · simp only [List.getElem?_eq_getElem hj]
      simp only [Option.some.injEq, Option.map_some]
      unfold eXor
      rw [Nat.xor_self]
    · have hnone : a[j]? = none := List.getElem?_eq_none (by omega)
      rw [hnone]
      simp
  exact ⟨hlenAnd, hgetAnd i, hmemAnd, hlenOr, hgetOr i, hmemOr,
    hlenXor, hgetXor i, hmemXor, hlenAn, hgetAn i, hmemAn, hselfAnd, hselfXor⟩


-- ---------------------------------------------------------------------------
-- arch.x: min/max element and vector helpers
-- ---------------------------------------------------------------------------

/-- `arch_ult(x, y, w)` in the `w < 64` masked-compare branch. -/
def aUlt (x y w : Nat) : Bool := decide (uxW x w < uxW y w)

/-- `arch_e_min_u(x, y, w)`. -/
def eMinU (x y w : Nat) : Nat :=
  if uxW x w < uxW y w then uxW x w else uxW y w

/-- `arch_e_max_u(x, y, w)`. -/
def eMaxU (x y w : Nat) : Nat :=
  if uxW y w < uxW x w then uxW x w else uxW y w

/-- `arch_e_min_s(x, y, w)`. -/
def eMinS (x y w : Nat) : Nat :=
  if sxW x w < sxW y w then uxW x w else uxW y w

/-- `arch_e_max_s(x, y, w)`. -/
def eMaxS (x y w : Nat) : Nat :=
  if sxW y w < sxW x w then uxW x w else uxW y w

/-- `arch_k_min_u_i(a, b, w)`. -/
def kMinU (a b : List Nat) (w : Nat) : List Nat :=
  List.zipWith (fun x y => eMinU x y w) a b

/-- `arch_k_max_u_i(a, b, w)`. -/
def kMaxU (a b : List Nat) (w : Nat) : List Nat :=
  List.zipWith (fun x y => eMaxU x y w) a b

/-- `arch_k_min_s_i(a, b, w)`. -/
def kMinS (a b : List Nat) (w : Nat) : List Nat :=
  List.zipWith (fun x y => eMinS x y w) a b

/-- `arch_k_max_s_i(a, b, w)`. -/
def kMaxS (a b : List Nat) (w : Nat) : List Nat :=
  List.zipWith (fun x y => eMaxS x y w) a b

theorem archMinMaxScalar_laws (x y w : Nat) :
    eMinU x y w < 2 ^ w ∧
    eMaxU x y w < 2 ^ w ∧
    eMinU x y w ≤ eMaxU x y w ∧
    eMinU x y w = eMinU y x w ∧
    eMaxU x y w = eMaxU y x w ∧
    eMinU x x w = uxW x w ∧
    eMaxU x x w = uxW x w ∧
    eMinS x y w < 2 ^ w ∧
    eMaxS x y w < 2 ^ w ∧
    (sxW x w ≤ sxW y w →
      eMinS x y w = uxW x w ∧ eMaxS x y w = uxW y w) ∧
    (sxW y w ≤ sxW x w →
      eMinS x y w = uxW y w ∧ eMaxS x y w = uxW x w) ∧
    eMinS x y w = eMinS y x w ∧
    eMaxS x y w = eMaxS y x w ∧
    eMinS x x w = uxW x w ∧
    eMaxS x x w = uxW x w := by
  have hx := uxW_lt x w
  have hy := uxW_lt y w
  have hup : eMinU x y w < 2 ^ w ∧ eMaxU x y w < 2 ^ w ∧
      eMinU x y w ≤ eMaxU x y w ∧ eMinU x y w = eMinU y x w ∧
      eMaxU x y w = eMaxU y x w ∧ eMinU x x w = uxW x w ∧
      eMaxU x x w = uxW x w := by
    have hminlt : eMinU x y w < 2 ^ w := by
      unfold eMinU
      by_cases h : uxW x w < uxW y w
      · rw [ite_eq_left h]; exact hx
      · rw [ite_eq_right h]; exact hy
    have hmaxlt : eMaxU x y w < 2 ^ w := by
      unfold eMaxU
      by_cases h : uxW y w < uxW x w
      · rw [ite_eq_left h]; exact hx
      · rw [ite_eq_right h]; exact hy
    have hle : eMinU x y w ≤ eMaxU x y w := by
      unfold eMinU eMaxU
      by_cases h1 : uxW x w < uxW y w
      · rw [ite_eq_left h1]
        by_cases h2 : uxW y w < uxW x w
        · rw [ite_eq_left h2]; omega
        · rw [ite_eq_right h2]; omega
      · rw [ite_eq_right h1]
        by_cases h2 : uxW y w < uxW x w
        · rw [ite_eq_left h2]; omega
        · rw [ite_eq_right h2]; omega
    have hmincomm : eMinU x y w = eMinU y x w := by
      unfold eMinU
      by_cases h : uxW x w < uxW y w
      · have h' : ¬ uxW y w < uxW x w := by omega
        rw [ite_eq_left h, ite_eq_right h']
      · by_cases h2 : uxW y w < uxW x w
        · rw [ite_eq_right h, ite_eq_left h2]
        · have heq : uxW x w = uxW y w := by omega
          rw [ite_eq_right h, ite_eq_right h2, heq]
    have hmaxcomm : eMaxU x y w = eMaxU y x w := by
      unfold eMaxU
      by_cases h : uxW y w < uxW x w
      · have h' : ¬ uxW x w < uxW y w := by omega
        rw [ite_eq_left h, ite_eq_right h']
      · by_cases h2 : uxW x w < uxW y w
        · rw [ite_eq_right h, ite_eq_left h2]
        · have heq : uxW x w = uxW y w := by omega
          rw [ite_eq_right h, ite_eq_right h2, heq]
    have hminid : eMinU x x w = uxW x w := by
      unfold eMinU
      have h : ¬ uxW x w < uxW x w := by omega
      rw [ite_eq_right h]
    have hmaxid : eMaxU x x w = uxW x w := by
      unfold eMaxU
      have h : ¬ uxW x w < uxW x w := by omega
      rw [ite_eq_right h]
    exact ⟨hminlt, hmaxlt, hle, hmincomm, hmaxcomm, hminid, hmaxid⟩
  have hdown : eMinS x y w < 2 ^ w ∧ eMaxS x y w < 2 ^ w ∧
      (sxW x w ≤ sxW y w →
        eMinS x y w = uxW x w ∧ eMaxS x y w = uxW y w) ∧
      (sxW y w ≤ sxW x w →
        eMinS x y w = uxW y w ∧ eMaxS x y w = uxW x w) ∧
      eMinS x y w = eMinS y x w ∧ eMaxS x y w = eMaxS y x w ∧
      eMinS x x w = uxW x w ∧ eMaxS x x w = uxW x w := by
    have hminslt : eMinS x y w < 2 ^ w := by
      unfold eMinS
      by_cases h : sxW x w < sxW y w
      · rw [ite_eq_left h]; exact hx
      · rw [ite_eq_right h]; exact hy
    have hmaxslt : eMaxS x y w < 2 ^ w := by
      unfold eMaxS
      by_cases h : sxW y w < sxW x w
      · rw [ite_eq_left h]; exact hx
      · rw [ite_eq_right h]; exact hy
    have hminImp : sxW x w ≤ sxW y w →
        eMinS x y w = uxW x w ∧ eMaxS x y w = uxW y w := by
      intro hle
      constructor
      · unfold eMinS
        by_cases h : sxW x w < sxW y w
        · rw [ite_eq_left h]
        · rw [ite_eq_right h]
          have heq : sxW x w = sxW y w := by omega
          exact ((sxW_eq_iff x y w).1 heq).symm
      · unfold eMaxS
        by_cases h : sxW y w < sxW x w
        · exfalso; omega
        · rw [ite_eq_right h]
    have hmaxImp : sxW y w ≤ sxW x w →
        eMinS x y w = uxW y w ∧ eMaxS x y w = uxW x w := by
      intro hle
      constructor
      · unfold eMinS
        by_cases h : sxW x w < sxW y w
        · exfalso; omega
        · rw [ite_eq_right h]
      · unfold eMaxS
        by_cases h : sxW y w < sxW x w
        · rw [ite_eq_left h]
        · rw [ite_eq_right h]
          have heq : sxW x w = sxW y w := by omega
          exact ((sxW_eq_iff x y w).1 heq).symm
    have hmincomm : eMinS x y w = eMinS y x w := by
      unfold eMinS
      by_cases h : sxW x w < sxW y w
      · have h' : ¬ sxW y w < sxW x w := by omega
        rw [ite_eq_left h, ite_eq_right h']
      · by_cases h2 : sxW y w < sxW x w
        · rw [ite_eq_right h, ite_eq_left h2]
        · have heq : sxW x w = sxW y w := by omega
          have hux := (sxW_eq_iff x y w).1 heq
          rw [ite_eq_right h, ite_eq_right h2, hux]
    have hmaxcomm : eMaxS x y w = eMaxS y x w := by
      unfold eMaxS
      by_cases h : sxW x w < sxW y w
      · have h' : ¬ sxW y w < sxW x w := by omega
        rw [ite_eq_right h', ite_eq_left h]
      · by_cases h2 : sxW y w < sxW x w
        · rw [ite_eq_left h2, ite_eq_right h]
        · have heq : sxW x w = sxW y w := by omega
          have hux := (sxW_eq_iff x y w).1 heq
          rw [ite_eq_right h2, ite_eq_right h, hux]
    have hminid : eMinS x x w = uxW x w := by
      unfold eMinS
      have h : ¬ sxW x w < sxW x w := by omega
      rw [ite_eq_right h]
    have hmaxid : eMaxS x x w = uxW x w := by
      unfold eMaxS
      have h : ¬ sxW x w < sxW x w := by omega
      rw [ite_eq_right h]
    exact ⟨hminslt, hmaxslt, hminImp, hmaxImp, hmincomm, hmaxcomm, hminid, hmaxid⟩
  exact ⟨hup.1, hup.2.1, hup.2.2.1, hup.2.2.2.1, hup.2.2.2.2.1,
    hup.2.2.2.2.2.1, hup.2.2.2.2.2.2, hdown.1, hdown.2.1, hdown.2.2.1,
    hdown.2.2.2.1, hdown.2.2.2.2.1, hdown.2.2.2.2.2.1,
    hdown.2.2.2.2.2.2.1, hdown.2.2.2.2.2.2.2⟩

theorem archMinMaxVec_laws (a b : List Nat) (w i : Nat) :
    (kMinU a b w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (kMinU a b w)[i]? = some (eMinU (a.getD i 0) (b.getD i 0) w)) ∧
    (∀ z ∈ kMinU a b w, z < 2 ^ w) ∧
    (kMaxU a b w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (kMaxU a b w)[i]? = some (eMaxU (a.getD i 0) (b.getD i 0) w)) ∧
    (∀ z ∈ kMaxU a b w, z < 2 ^ w) ∧
    (kMinS a b w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (kMinS a b w)[i]? = some (eMinS (a.getD i 0) (b.getD i 0) w)) ∧
    (∀ z ∈ kMinS a b w, z < 2 ^ w) ∧
    (kMaxS a b w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (kMaxS a b w)[i]? = some (eMaxS (a.getD i 0) (b.getD i 0) w)) ∧
    (∀ z ∈ kMaxS a b w, z < 2 ^ w) ∧
    (i < a.length → (kMinU a a w)[i]? = some (uxW (a.getD i 0) w)) ∧
    (i < a.length → (kMaxS a a w)[i]? = some (uxW (a.getD i 0) w)) := by
  have hShape : ∀ (f : Nat → Nat → Nat → Nat), (∀ x y, f x y w < 2 ^ w) →
      ∀ (a' b' : List Nat),
      (List.zipWith (fun x y => f x y w) a' b').length = min a'.length b'.length ∧
      (i < min a'.length b'.length →
        (List.zipWith (fun x y => f x y w) a' b')[i]? =
          some (f (a'.getD i 0) (b'.getD i 0) w)) ∧
      (∀ z ∈ List.zipWith (fun x y => f x y w) a' b', z < 2 ^ w) := by
    intro f hf a' b'
    have hlen : (List.zipWith (fun x y => f x y w) a' b').length =
        min a'.length b'.length := by
      rw [List.length_zipWith]
    have hget : ∀ j, j < min a'.length b'.length →
        (List.zipWith (fun x y => f x y w) a' b')[j]? =
          some (f (a'.getD j 0) (b'.getD j 0) w) := by
      intro j hj
      have ha : j < a'.length := Nat.lt_of_lt_of_le hj (Nat.min_le_left _ _)
      have hb : j < b'.length := Nat.lt_of_lt_of_le hj (Nat.min_le_right _ _)
      rw [List.getElem?_zipWith, List.getElem?_eq_getElem ha,
        List.getElem?_eq_getElem hb]
      simp only [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem ha,
        List.getElem?_eq_getElem hb, Option.getD_some]
    have hmem : ∀ z ∈ List.zipWith (fun x y => f x y w) a' b', z < 2 ^ w := by
      intro z hz
      rw [List.mem_iff_getElem?] at hz
      obtain ⟨j, hj⟩ := hz
      by_cases h : j < min a'.length b'.length
      · have hgj := hget j h
        rw [hgj] at hj
        simp only [Option.some.injEq] at hj
        rw [← hj]
        exact hf _ _
      · have hnone : (List.zipWith (fun x y => f x y w) a' b')[j]? = none := by
          apply List.getElem?_eq_none
          rw [hlen]
          omega
        rw [hnone] at hj
        contradiction
    exact ⟨hlen, hget i, hmem⟩
  have hMinU := hShape eMinU (fun x y =>
    (archMinMaxScalar_laws x y w).1) a b
  have hMaxU := hShape eMaxU (fun x y =>
    (archMinMaxScalar_laws x y w).2.1) a b
  have hMinS := hShape eMinS (fun x y =>
    (archMinMaxScalar_laws x y w).2.2.2.2.2.2.2.1) a b
  have hMaxS := hShape eMaxS (fun x y =>
    (archMinMaxScalar_laws x y w).2.2.2.2.2.2.2.2.1) a b
  constructor
  · exact hMinU.1
  constructor
  · exact hMinU.2.1
  constructor
  · exact hMinU.2.2
  constructor
  · exact hMaxU.1
  constructor
  · exact hMaxU.2.1
  constructor
  · exact hMaxU.2.2
  constructor
  · exact hMinS.1
  constructor
  · exact hMinS.2.1
  constructor
  · exact hMinS.2.2
  constructor
  · exact hMaxS.1
  constructor
  · exact hMaxS.2.1
  constructor
  · exact hMaxS.2.2
  constructor
  · intro hi
    have hself := (hShape eMinU (fun x y =>
      (archMinMaxScalar_laws x y w).1) a a).2.1
    have hlen : min a.length a.length = a.length := Nat.min_self _
    have hlt : i < min a.length a.length := by omega
    have hget := hself hlt
    unfold kMinU
    rw [hget]
    unfold eMinU
    have h : ¬ uxW (a.getD i 0) w < uxW (a.getD i 0) w := by omega
    rw [ite_eq_right h]
  · intro hi
    have hself := (hShape eMaxS (fun x y =>
      (archMinMaxScalar_laws x y w).2.2.2.2.2.2.2.2.1) a a).2.1
    have hlen : min a.length a.length = a.length := Nat.min_self _
    have hlt : i < min a.length a.length := by omega
    have hget := hself hlt
    unfold kMaxS
    rw [hget]
    unfold eMaxS
    have h : ¬ sxW (a.getD i 0) w < sxW (a.getD i 0) w := by omega
    rw [ite_eq_right h]


-- ---------------------------------------------------------------------------
-- arch.x: saturating element arithmetic
-- ---------------------------------------------------------------------------

/-- `arch_sat_u(v, w)` on nonnegative values. -/
def satUW (v w : Nat) : Nat :=
  if w < 64 then min v (maskW w) else v

/-- `arch_e_adds_u(x, y, w)`. -/
def eAddsU (x y w : Nat) : Nat := satUW (uxW x w + uxW y w) w

/-- `arch_e_subs_u(x, y, w)`. -/
def eSubsU (x y w : Nat) : Nat :=
  if uxW x w < uxW y w then 0 else uxW x w - uxW y w

/-- Signed `w`-bit saturation of an integer to its two's-complement pattern. -/
def satSW (v : Int) (w : Nat) : Nat :=
  if w = 0 then 0
  else
    let hiN : Nat := 2 ^ (w - 1) - 1
    let lo : Int := -((2 ^ (w - 1) : Nat) : Int)
    if ((hiN : Nat) : Int) < v then hiN
    else if v < lo then 2 ^ (w - 1) % 2 ^ w
    else if v < 0 then (v + ((2 ^ w : Nat) : Int)).toNat % 2 ^ w
    else v.toNat % 2 ^ w

/-- `arch_e_adds_s(x, y, w)`. -/
def eAddsS (x y w : Nat) : Nat := satSW (sxW x w + sxW y w) w

/-- `arch_e_subs_s(x, y, w)`. -/
def eSubsS (x y w : Nat) : Nat := satSW (sxW x w - sxW y w) w

theorem satSW_lt (v : Int) (w : Nat) : satSW v w < 2 ^ w := by
  unfold satSW
  by_cases hw : w = 0
  · subst hw
    rw [ite_eq_left rfl]
    exact Nat.zero_lt_one
  · rw [ite_eq_right hw]
    have hle : 2 ^ (w - 1) ≤ 2 ^ w :=
      Nat.pow_le_pow_right (by decide) (by omega)
    have hpos : 0 < 2 ^ (w - 1) := Nat.two_pow_pos _
    dsimp only
    by_cases h1 : (((2 ^ (w - 1) - 1 : Nat) : Int) < v)
    · rw [ite_eq_left h1]; omega
    · rw [ite_eq_right h1]
      by_cases h2 : v < -((2 ^ (w - 1) : Nat) : Int)
      · rw [ite_eq_left h2]
        exact Nat.mod_lt _ (Nat.two_pow_pos w)
      · rw [ite_eq_right h2]
        by_cases h3 : v < 0
        · rw [ite_eq_left h3]
          exact Nat.mod_lt _ (Nat.two_pow_pos w)
        · rw [ite_eq_right h3]
          exact Nat.mod_lt _ (Nat.two_pow_pos w)

theorem satSW_zero (w : Nat) : satSW 0 w = 0 := by
  unfold satSW
  by_cases hw : w = 0
  · subst hw; rfl
  · rw [ite_eq_right hw]
    dsimp only
    have hnonneg : (0 : Int) ≤ ((2 ^ (w - 1) - 1 : Nat) : Int) := by
      exact_mod_cast Nat.zero_le _
    have h1 : ¬ (((2 ^ (w - 1) - 1 : Nat) : Int) < (0 : Int)) := by omega
    rw [ite_eq_right h1]
    have hpos : (0 : Int) < ((2 ^ (w - 1) : Nat) : Int) := by
      exact_mod_cast Nat.two_pow_pos (w - 1)
    have h2 : ¬ (0 : Int) < -((2 ^ (w - 1) : Nat) : Int) := by omega
    rw [ite_eq_right h2]
    have h3 : ¬ (0 : Int) < 0 := by omega
    rw [ite_eq_right h3]
    exact Nat.zero_mod _

theorem archSatUnsigned_laws (x y w : Nat) (hw : w < 64) :
    eAddsU x y w < 2 ^ w ∧
    eAddsU x y w = eAddsU y x w ∧
    eAddsU x 0 w = uxW x w ∧
    eSubsU x y w < 2 ^ w ∧
    eSubsU x 0 w = uxW x w ∧
    eSubsU x x w = 0 ∧
    eSubsU 0 y w = 0 ∧
    (eSubsU x y w = 0 ↔ uxW x w ≤ uxW y w) ∧
    (maskW w ≤ uxW x w + uxW y w → eAddsU x y w = maskW w) := by
  have hx := uxW_lt x w
  have hy := uxW_lt y w
  have hm := maskW_lt w
  have haddlt : eAddsU x y w < 2 ^ w := by
    unfold eAddsU satUW
    rw [ite_eq_left hw]
    have hle := Nat.min_le_right (uxW x w + uxW y w) (maskW w)
    omega
  have haddcomm : eAddsU x y w = eAddsU y x w := by
    unfold eAddsU satUW
    rw [ite_eq_left hw, ite_eq_left hw]
    rw [Nat.add_comm (uxW x w) (uxW y w)]
  have haddzero : eAddsU x 0 w = uxW x w := by
    unfold eAddsU satUW
    rw [ite_eq_left hw]
    have hzero : uxW 0 w = 0 := by
      unfold uxW; exact Nat.zero_mod _
    rw [hzero, Nat.add_zero]
    have hle : uxW x w ≤ maskW w := by unfold maskW; omega
    exact Nat.min_eq_left hle
  have hsublt : eSubsU x y w < 2 ^ w := by
    unfold eSubsU
    by_cases h : uxW x w < uxW y w
    · rw [ite_eq_left h]; exact Nat.two_pow_pos w
    · rw [ite_eq_right h]; omega
  have hsubzero : eSubsU x 0 w = uxW x w := by
    unfold eSubsU
    have hzero : uxW 0 w = 0 := by unfold uxW; exact Nat.zero_mod _
    have hnot : ¬ uxW x w < uxW 0 w := by rw [hzero]; omega
    rw [ite_eq_right hnot]
    exact Nat.sub_zero _
  have hsubself : eSubsU x x w = 0 := by
    unfold eSubsU
    have hnot : ¬ uxW x w < uxW x w := by omega
    rw [ite_eq_right hnot]
    exact Nat.sub_self _
  have hsubleft : eSubsU 0 y w = 0 := by
    unfold eSubsU
    have hzero : uxW 0 w = 0 := by unfold uxW; exact Nat.zero_mod _
    by_cases h : uxW y w = 0
    · have hnot : ¬ 0 < uxW y w := by omega
      rw [hzero, ite_eq_right hnot]
      exact Nat.sub_eq_zero_of_le (by omega)
    · have hpos : 0 < uxW y w := by omega
      rw [hzero, ite_eq_left hpos]
  have hsubiff : (eSubsU x y w = 0 ↔ uxW x w ≤ uxW y w) := by
    unfold eSubsU
    by_cases h : uxW x w < uxW y w
    · rw [ite_eq_left h]
      constructor
      · intro _; omega
      · intro _; rfl
    · rw [ite_eq_right h]
      constructor
      · intro hz
        have : uxW x w = uxW y w := by omega
        omega
      · intro hle
        omega
  have hsatsum : maskW w ≤ uxW x w + uxW y w → eAddsU x y w = maskW w := by
    intro hle
    unfold eAddsU satUW
    rw [ite_eq_left hw]
    exact Nat.min_eq_right hle
  exact ⟨haddlt, haddcomm, haddzero, hsublt, hsubzero, hsubself, hsubleft,
    hsubiff, hsatsum⟩

theorem archSatSigned_laws (x y w : Nat) :
    eAddsS x y w < 2 ^ w ∧
    eSubsS x y w < 2 ^ w ∧
    eAddsS x y w = eAddsS y x w ∧
    eAddsS 0 0 w = 0 ∧
    eSubsS x x w = 0 ∧
    (w ≠ 0 → ((2 ^ (w - 1) - 1 : Nat) : Int) < sxW x w + sxW y w →
      eAddsS x y w = 2 ^ (w - 1) - 1) ∧
    (w ≠ 0 → sxW x w + sxW y w < -((2 ^ (w - 1) : Nat) : Int) →
      eAddsS x y w = 2 ^ (w - 1) % 2 ^ w) ∧
    (w ≠ 0 → ((2 ^ (w - 1) - 1 : Nat) : Int) < sxW x w - sxW y w →
      eSubsS x y w = 2 ^ (w - 1) - 1) ∧
    (w ≠ 0 → sxW x w - sxW y w < -((2 ^ (w - 1) : Nat) : Int) →
      eSubsS x y w = 2 ^ (w - 1) % 2 ^ w) := by
  have hsx0 : sxW 0 w = 0 := by
    unfold sxW
    by_cases hw : w = 0
    · rw [ite_eq_left hw]
    · rw [ite_eq_right hw]
      unfold sxVal
      have hpos : 0 % 2 ^ w < 2 ^ (w - 1) := by
        rw [Nat.zero_mod]
        exact Nat.two_pow_pos _
      rw [ite_eq_left hpos]
      exact Int.ofNat_zero
  have haddlt := satSW_lt (sxW x w + sxW y w) w
  have hsublt := satSW_lt (sxW x w - sxW y w) w
  have haddcomm : eAddsS x y w = eAddsS y x w := by
    unfold eAddsS
    rw [Int.add_comm]
  have hadd00 : eAddsS 0 0 w = 0 := by
    unfold eAddsS
    rw [hsx0]
    have : (0 : Int) + 0 = 0 := rfl
    rw [this]
    exact satSW_zero w
  have hsubself : eSubsS x x w = 0 := by
    unfold eSubsS
    have hz : sxW x w - sxW x w = 0 := by omega
    rw [hz]
    exact satSW_zero w
  have hsathi : w ≠ 0 → ((2 ^ (w - 1) - 1 : Nat) : Int) <
      sxW x w + sxW y w → eAddsS x y w = 2 ^ (w - 1) - 1 := by
    intro hw hgt
    unfold eAddsS satSW
    rw [ite_eq_right hw]
    dsimp only
    rw [ite_eq_left hgt]
  have hsatlo : w ≠ 0 → sxW x w + sxW y w <
      -((2 ^ (w - 1) : Nat) : Int) →
      eAddsS x y w = 2 ^ (w - 1) % 2 ^ w := by
    intro hw hlt
    unfold eAddsS satSW
    rw [ite_eq_right hw]
    dsimp only
    have hnonneg : (0 : Int) ≤ ((2 ^ (w - 1) - 1 : Nat) : Int) := by
      exact_mod_cast Nat.zero_le _
    have hpos : (0 : Int) < ((2 ^ (w - 1) : Nat) : Int) := by
      exact_mod_cast Nat.two_pow_pos (w - 1)
    have hnot : ¬ (((2 ^ (w - 1) - 1 : Nat) : Int) < sxW x w + sxW y w) := by
      omega
    rw [ite_eq_right hnot]
    rw [ite_eq_left hlt]
  have hsubhi : w ≠ 0 → ((2 ^ (w - 1) - 1 : Nat) : Int) <
      sxW x w - sxW y w → eSubsS x y w = 2 ^ (w - 1) - 1 := by
    intro hw hgt
    unfold eSubsS satSW
    rw [ite_eq_right hw]
    dsimp only
    rw [ite_eq_left hgt]
  have hsublo : w ≠ 0 → sxW x w - sxW y w <
      -((2 ^ (w - 1) : Nat) : Int) →
      eSubsS x y w = 2 ^ (w - 1) % 2 ^ w := by
    intro hw hlt
    unfold eSubsS satSW
    rw [ite_eq_right hw]
    dsimp only
    have hnonneg : (0 : Int) ≤ ((2 ^ (w - 1) - 1 : Nat) : Int) := by
      exact_mod_cast Nat.zero_le _
    have hpos : (0 : Int) < ((2 ^ (w - 1) : Nat) : Int) := by
      exact_mod_cast Nat.two_pow_pos (w - 1)
    have hnot : ¬ (((2 ^ (w - 1) - 1 : Nat) : Int) < sxW x w - sxW y w) := by
      omega
    rw [ite_eq_right hnot]
    rw [ite_eq_left hlt]
  exact ⟨haddlt, hsublt, haddcomm, hadd00, hsubself, hsathi, hsatlo,
    hsubhi, hsublo⟩


-- ---------------------------------------------------------------------------
-- arch.x: element and vector comparisons
-- ---------------------------------------------------------------------------

/-- `arch_e_cmpeq(x, y, w)`. -/
def eCmpeq (x y w : Nat) : Nat :=
  if uxW x w = uxW y w then maskW w else 0

/-- `arch_e_cmpne(x, y, w)`. -/
def eCmpne (x y w : Nat) : Nat :=
  if uxW x w = uxW y w then 0 else maskW w

/-- `arch_e_cmplt_s(x, y, w)`. -/
def eCmpltS (x y w : Nat) : Nat :=
  if sxW x w < sxW y w then maskW w else 0

/-- `arch_e_cmpgt_s(x, y, w)`. -/
def eCmpgtS (x y w : Nat) : Nat :=
  if sxW y w < sxW x w then maskW w else 0

/-- `arch_e_cmple_s(x, y, w)`. -/
def eCmpleS (x y w : Nat) : Nat :=
  if sxW x w ≤ sxW y w then maskW w else 0

/-- `arch_e_cmpge_s(x, y, w)`. -/
def eCmpgeS (x y w : Nat) : Nat :=
  if sxW y w ≤ sxW x w then maskW w else 0

/-- `arch_e_cmplt_u(x, y, w)` (masked-compare branch). -/
def eCmpltU (x y w : Nat) : Nat :=
  if uxW x w < uxW y w then maskW w else 0

/-- `arch_e_cmpgt_u(x, y, w)` (masked-compare branch). -/
def eCmpgtU (x y w : Nat) : Nat :=
  if uxW y w < uxW x w then maskW w else 0

/-- `arch_e_cmple_u(x, y, w)` (masked-compare branch). -/
def eCmpleU (x y w : Nat) : Nat :=
  if uxW x w ≤ uxW y w then maskW w else 0

/-- `arch_e_cmpge_u(x, y, w)` (masked-compare branch). -/
def eCmpgeU (x y w : Nat) : Nat :=
  if uxW y w ≤ uxW x w then maskW w else 0

/-- Generic lane-wise comparison list model (stops at the shorter list). -/
def cmpVec (f : Nat → Nat → Nat → Nat) (a b : List Nat) (w : Nat) : List Nat :=
  List.zipWith (fun x y => f x y w) a b

/-- `arch_k_cmpeq_i(a, b, w)`. -/
def kCmpeq (a b : List Nat) (w : Nat) : List Nat := cmpVec eCmpeq a b w
/-- `arch_k_cmpne_i(a, b, w)`. -/
def kCmpne (a b : List Nat) (w : Nat) : List Nat := cmpVec eCmpne a b w
/-- `arch_k_cmplt_s_i(a, b, w)`. -/
def kCmpltS (a b : List Nat) (w : Nat) : List Nat := cmpVec eCmpltS a b w
/-- `arch_k_cmpgt_s_i(a, b, w)`. -/
def kCmpgtS (a b : List Nat) (w : Nat) : List Nat := cmpVec eCmpgtS a b w
/-- `arch_k_cmple_s_i(a, b, w)`. -/
def kCmpleS (a b : List Nat) (w : Nat) : List Nat := cmpVec eCmpleS a b w
/-- `arch_k_cmpge_s_i(a, b, w)`. -/
def kCmpgeS (a b : List Nat) (w : Nat) : List Nat := cmpVec eCmpgeS a b w
/-- `arch_k_cmplt_u_i(a, b, w)`. -/
def kCmpltU (a b : List Nat) (w : Nat) : List Nat := cmpVec eCmpltU a b w
/-- `arch_k_cmpgt_u_i(a, b, w)`. -/
def kCmpgtU (a b : List Nat) (w : Nat) : List Nat := cmpVec eCmpgtU a b w
/-- `arch_k_cmple_u_i(a, b, w)`. -/
def kCmpleU (a b : List Nat) (w : Nat) : List Nat := cmpVec eCmpleU a b w
/-- `arch_k_cmpge_u_i(a, b, w)`. -/
def kCmpgeU (a b : List Nat) (w : Nat) : List Nat := cmpVec eCmpgeU a b w

theorem archCompareScalar_laws (x y w : Nat) :
    (uxW x w = uxW y w → eCmpeq x y w = maskW w) ∧
    (uxW x w ≠ uxW y w → eCmpeq x y w = 0) ∧
    eCmpeq x y w = eCmpeq y x w ∧
    eCmpeq x x w = maskW w ∧
    (uxW x w = uxW y w → eCmpne x y w = 0) ∧
    (uxW x w ≠ uxW y w → eCmpne x y w = maskW w) ∧
    eCmpne x y w = eCmpne y x w ∧
    eCmpne x x w = 0 ∧
    (sxW x w < sxW y w → eCmpltS x y w = maskW w) ∧
    (¬ sxW x w < sxW y w → eCmpltS x y w = 0) ∧
    eCmpltS x y w = eCmpgtS y x w ∧
    eCmpgtS x y w = eCmpltS y x w ∧
    (sxW x w ≤ sxW y w → eCmpleS x y w = maskW w) ∧
    (¬ sxW x w ≤ sxW y w → eCmpleS x y w = 0) ∧
    eCmpleS x y w = eCmpgeS y x w ∧
    eCmpgeS x y w = eCmpleS y x w ∧
    (uxW x w < uxW y w → eCmpltU x y w = maskW w) ∧
    (¬ uxW x w < uxW y w → eCmpltU x y w = 0) ∧
    eCmpltU x y w = eCmpgtU y x w ∧
    eCmpgtU x y w = eCmpltU y x w ∧
    (uxW x w ≤ uxW y w → eCmpleU x y w = maskW w) ∧
    (¬ uxW x w ≤ uxW y w → eCmpleU x y w = 0) ∧
    eCmpleU x y w = eCmpgeU y x w ∧
    eCmpgeU x y w = eCmpleU y x w ∧
    eCmpltS x x w = 0 ∧
    eCmpgtS x x w = 0 ∧
    eCmpleS x x w = maskW w ∧
    eCmpgeS x x w = maskW w ∧
    eCmpltU x x w = 0 ∧
    eCmpgtU x x w = 0 ∧
    eCmpleU x x w = maskW w ∧
    eCmpgeU x x w = maskW w := by
  constructor
  · intro h; unfold eCmpeq; rw [ite_eq_left h]
  constructor
  · intro h; unfold eCmpeq; rw [ite_eq_right h]
  constructor
  · unfold eCmpeq
    by_cases h : uxW x w = uxW y w
    · have h' := h.symm
      rw [ite_eq_left h, ite_eq_left h']
    · have h' : uxW y w ≠ uxW x w := by omega
      rw [ite_eq_right h, ite_eq_right h']
  constructor
  · unfold eCmpeq; rw [ite_eq_left (rfl : uxW x w = uxW x w)]
  constructor
  · intro h; unfold eCmpne; rw [ite_eq_left h]
  constructor
  · intro h; unfold eCmpne; rw [ite_eq_right h]
  constructor
  · unfold eCmpne
    by_cases h : uxW x w = uxW y w
    · have h' := h.symm
      rw [ite_eq_left h, ite_eq_left h']
    · have h' : uxW y w ≠ uxW x w := by omega
      rw [ite_eq_right h, ite_eq_right h']
  constructor
  · unfold eCmpne; rw [ite_eq_left (rfl : uxW x w = uxW x w)]
  constructor
  · intro h; unfold eCmpltS; rw [ite_eq_left h]
  constructor
  · intro h; unfold eCmpltS; rw [ite_eq_right h]
  constructor
  · unfold eCmpltS eCmpgtS; rfl
  constructor
  · unfold eCmpgtS eCmpltS; rfl
  constructor
  · intro h; unfold eCmpleS; rw [ite_eq_left h]
  constructor
  · intro h; unfold eCmpleS; rw [ite_eq_right h]
  constructor
  · unfold eCmpleS eCmpgeS; rfl
  constructor
  · unfold eCmpgeS eCmpleS; rfl
  constructor
  · intro h; unfold eCmpltU; rw [ite_eq_left h]
  constructor
  · intro h; unfold eCmpltU; rw [ite_eq_right h]
  constructor
  · unfold eCmpltU eCmpgtU; rfl
  constructor
  · unfold eCmpgtU eCmpltU; rfl
  constructor
  · intro h; unfold eCmpleU; rw [ite_eq_left h]
  constructor
  · intro h; unfold eCmpleU; rw [ite_eq_right h]
  constructor
  · unfold eCmpleU eCmpgeU; rfl
  constructor
  · unfold eCmpgeU eCmpleU; rfl
  constructor
  · unfold eCmpltS
    have h : ¬ sxW x w < sxW x w := by omega
    rw [ite_eq_right h]
  constructor
  · unfold eCmpgtS
    have h : ¬ sxW x w < sxW x w := by omega
    rw [ite_eq_right h]
  constructor
  · unfold eCmpleS; rw [ite_eq_left (by omega : sxW x w ≤ sxW x w)]
  constructor
  · unfold eCmpgeS; rw [ite_eq_left (by omega : sxW x w ≤ sxW x w)]
  constructor
  · unfold eCmpltU
    have h : ¬ uxW x w < uxW x w := by omega
    rw [ite_eq_right h]
  constructor
  · unfold eCmpgtU
    have h : ¬ uxW x w < uxW x w := by omega
    rw [ite_eq_right h]
  constructor
  · unfold eCmpleU; rw [ite_eq_left (by omega : uxW x w ≤ uxW x w)]
  · unfold eCmpgeU; rw [ite_eq_left (by omega : uxW x w ≤ uxW x w)]

/-- Shape contract for any lane-wise comparison bundle. -/
def cmpVecSpec (f : Nat → Nat → Nat → Nat) (a b : List Nat) (w i : Nat) : Prop :=
  (cmpVec f a b w).length = min a.length b.length ∧
  (i < min a.length b.length →
    (cmpVec f a b w)[i]? = some (f (a.getD i 0) (b.getD i 0) w))

theorem archCompareVec_laws (a b : List Nat) (w i : Nat) :
    cmpVecSpec eCmpeq a b w i ∧
    cmpVecSpec eCmpne a b w i ∧
    cmpVecSpec eCmpltS a b w i ∧
    cmpVecSpec eCmpgtS a b w i ∧
    cmpVecSpec eCmpleS a b w i ∧
    cmpVecSpec eCmpgeS a b w i ∧
    cmpVecSpec eCmpltU a b w i ∧
    cmpVecSpec eCmpgtU a b w i ∧
    cmpVecSpec eCmpleU a b w i ∧
    cmpVecSpec eCmpgeU a b w i := by
  have hSpec : ∀ f : Nat → Nat → Nat → Nat, cmpVecSpec f a b w i := by
    intro f
    constructor
    · unfold cmpVec; rw [List.length_zipWith]
    · intro hi
      have ha : i < a.length := Nat.lt_of_lt_of_le hi (Nat.min_le_left _ _)
      have hb : i < b.length := Nat.lt_of_lt_of_le hi (Nat.min_le_right _ _)
      unfold cmpVec
      rw [List.getElem?_zipWith, List.getElem?_eq_getElem ha,
        List.getElem?_eq_getElem hb]
      simp only [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem ha,
        List.getElem?_eq_getElem hb, Option.getD_some]
  exact ⟨hSpec eCmpeq, hSpec eCmpne, hSpec eCmpltS, hSpec eCmpgtS,
    hSpec eCmpleS, hSpec eCmpgeS, hSpec eCmpltU, hSpec eCmpgtU,
    hSpec eCmpleU, hSpec eCmpgeU⟩


-- ---------------------------------------------------------------------------
-- arch.x: test/select and insert/extract helpers
-- ---------------------------------------------------------------------------

/-- `arch_e_tst(x, y, w)`. -/
def eTst (x y w : Nat) : Nat :=
  if (uxW x w &&& uxW y w) = 0 then 0 else maskW w

/-- `arch_e_vbic(x, y, w)`. -/
def eVbic (x y w : Nat) : Nat := uxW x w &&& (uxW y w ^^^ maskW w)

/-- `arch_e_vorn(x, y, w)`. -/
def eVorn (x y w : Nat) : Nat := uxW x w ||| (uxW y w ^^^ maskW w)

/-- `arch_k_bsl_i` per-lane body. -/
def bslLane (m x y w : Nat) : Nat :=
  (uxW m w &&& uxW x w) ||| ((uxW m w ^^^ maskW w) &&& uxW y w)

/-- `arch_k_tst_i(a, b, w)`. -/
def kTst (a b : List Nat) (w : Nat) : List Nat :=
  (List.range (min a.length b.length)).map
    (fun i => eTst (a.getD i 0) (b.getD i 0) w)

/-- `arch_k_bsl_i(a, b, c, w)`. -/
def kBsl (a b c : List Nat) (w : Nat) : List Nat :=
  (List.range (min (min a.length b.length) c.length)).map
    (fun i => bslLane (a.getD i 0) (b.getD i 0) (c.getD i 0) w)

theorem archTstSelectScalar_laws (x y b1 c1 w : Nat) :
    eTst x y w < 2 ^ w ∧
    ((uxW x w &&& uxW y w) = 0 → eTst x y w = 0) ∧
    ((uxW x w &&& uxW y w) ≠ 0 → eTst x y w = maskW w) ∧
    eTst x y w = eTst y x w ∧
    eTst x 0 w = 0 ∧
    eVbic x y w < 2 ^ w ∧
    eVbic x 0 w = uxW x w ∧
    eVbic x x w = 0 ∧
    eVbic 0 y w = 0 ∧
    eVorn x y w < 2 ^ w ∧
    eVorn x (maskW w) w = uxW x w ∧
    eVorn 0 y w = uxW y w ^^^ maskW w ∧
    bslLane 0 b1 c1 w = uxW c1 w ∧
    bslLane (maskW w) b1 c1 w = uxW b1 w := by
  have hx := uxW_lt x w
  have hy := uxW_lt y w
  have hm := maskW_lt w
  have hzeroW : uxW 0 w = 0 := by unfold uxW; exact Nat.zero_mod _
  have hmaskux : uxW (maskW w) w = maskW w := by
    unfold uxW; exact Nat.mod_eq_of_lt (maskW_lt w)
  have hxormask_lt : ∀ u : Nat, u < 2 ^ w → (u ^^^ maskW w) < 2 ^ w := by
    intro u hu
    exact Nat.xor_lt_two_pow hu (maskW_lt w)
  have hTstLt : eTst x y w < 2 ^ w := by
    unfold eTst
    by_cases h : (uxW x w &&& uxW y w) = 0
    · rw [ite_eq_left h]; exact Nat.two_pow_pos w
    · rw [ite_eq_right h]; exact hm
  have hTstEq : (uxW x w &&& uxW y w) = 0 → eTst x y w = 0 := by
    intro h; unfold eTst; rw [ite_eq_left h]
  have hTstNe : (uxW x w &&& uxW y w) ≠ 0 → eTst x y w = maskW w := by
    intro h; unfold eTst; rw [ite_eq_right h]
  have hTstComm : eTst x y w = eTst y x w := by
    unfold eTst; rw [Nat.and_comm]
  have hTstZero : eTst x 0 w = 0 := by
    unfold eTst
    have h : (uxW x w &&& uxW 0 w) = 0 := by
      rw [hzeroW, Nat.and_zero]
    rw [ite_eq_left h]
  have hVbicLt : eVbic x y w < 2 ^ w := by
    unfold eVbic
    exact Nat.and_lt_two_pow _ (hxormask_lt (uxW y w) hy)
  have hVbicZero : eVbic x 0 w = uxW x w := by
    unfold eVbic
    rw [hzeroW, Nat.zero_xor]
    unfold maskW uxW
    rw [Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_mod x (2 ^ w)
  have hVbicSelf : eVbic x x w = 0 := by
    apply Nat.eq_of_testBit_eq
    intro k
    unfold eVbic
    rw [Nat.testBit_and, Nat.testBit_xor]
    unfold uxW
    rw [Nat.testBit_mod_two_pow]
    have hmk : Nat.testBit (maskW w) k = decide (k < w) := by
      unfold maskW
      exact Nat.testBit_two_pow_sub_one w k
    rw [hmk]
    by_cases hk : k < w
    · rw [decide_eq_true hk]
      cases Nat.testBit x k <;> simp
    · rw [decide_eq_false hk]
      simp
  have hVbicLeft : eVbic 0 y w = 0 := by
    unfold eVbic
    rw [hzeroW, Nat.zero_and]
  have hVornLt : eVorn x y w < 2 ^ w := by
    unfold eVorn
    exact Nat.or_lt_two_pow hx (hxormask_lt (uxW y w) hy)
  have hVornMask : eVorn x (maskW w) w = uxW x w := by
    unfold eVorn
    rw [hmaskux, Nat.xor_self, Nat.or_zero]
  have hVornZero : eVorn 0 y w = uxW y w ^^^ maskW w := by
    unfold eVorn
    rw [hzeroW, Nat.zero_or]
  have hBslZero : bslLane 0 b1 c1 w = uxW c1 w := by
    unfold bslLane
    rw [hzeroW, Nat.zero_and, Nat.zero_xor, Nat.zero_or, Nat.and_comm]
    unfold maskW uxW
    rw [Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_mod c1 (2 ^ w)
  have hBslMask : bslLane (maskW w) b1 c1 w = uxW b1 w := by
    unfold bslLane
    rw [hmaskux, Nat.xor_self, Nat.zero_and, Nat.or_zero, Nat.and_comm]
    unfold maskW uxW
    rw [Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_mod b1 (2 ^ w)
  exact ⟨hTstLt, hTstEq, hTstNe, hTstComm, hTstZero, hVbicLt,
    hVbicZero, hVbicSelf, hVbicLeft, hVornLt, hVornMask, hVornZero,
    hBslZero, hBslMask⟩

theorem archTstSelectVec_laws (a b c : List Nat) (w i : Nat) :
    (kTst a b w).length = min a.length b.length ∧
    (i < min a.length b.length →
      (kTst a b w)[i]? = some (eTst (a.getD i 0) (b.getD i 0) w)) ∧
    (∀ z ∈ kTst a b w, z < 2 ^ w) ∧
    (kBsl a b c w).length = min (min a.length b.length) c.length ∧
    (i < min (min a.length b.length) c.length →
      (kBsl a b c w)[i]? =
        some (bslLane (a.getD i 0) (b.getD i 0) (c.getD i 0) w)) ∧
    (∀ z ∈ kBsl a b c w, z < 2 ^ w) := by
  have hTstLen : (kTst a b w).length = min a.length b.length := by
    unfold kTst
    rw [List.length_map, List.length_range]
  have hTstGet : ∀ j, j < min a.length b.length →
      (kTst a b w)[j]? = some (eTst (a.getD j 0) (b.getD j 0) w) := by
    intro j hj
    unfold kTst
    rw [rangeMap_get?]
    rw [ite_eq_left hj]
  have hTstMem : ∀ z ∈ kTst a b w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < min a.length b.length
    · have hg := hTstGet j h
      rw [hg] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact (archTstSelectScalar_laws (a.getD j 0) (b.getD j 0) 0 0 w).1
    · have hnone : (kTst a b w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hTstLen]
        omega
      rw [hnone] at hj
      contradiction
  have hBslLen : (kBsl a b c w).length = min (min a.length b.length) c.length := by
    unfold kBsl
    rw [List.length_map, List.length_range]
  have hBslGet : ∀ j, j < min (min a.length b.length) c.length →
      (kBsl a b c w)[j]? =
        some (bslLane (a.getD j 0) (b.getD j 0) (c.getD j 0) w) := by
    intro j hj
    unfold kBsl
    rw [rangeMap_get?]
    rw [ite_eq_left hj]
  have hBslLt : ∀ m x' y' : Nat, bslLane m x' y' w < 2 ^ w := by
    intro m x' y'
    unfold bslLane
    apply Nat.or_lt_two_pow
    · exact Nat.and_lt_two_pow _ (uxW_lt x' w)
    · exact Nat.and_lt_two_pow _ (uxW_lt y' w)
  have hBslMem : ∀ z ∈ kBsl a b c w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < min (min a.length b.length) c.length
    · have hg := hBslGet j h
      rw [hg] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact hBslLt _ _ _
    · have hnone : (kBsl a b c w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hBslLen]
        omega
      rw [hnone] at hj
      contradiction
  exact ⟨hTstLen, hTstGet i, hTstMem, hBslLen, hBslGet i, hBslMem⟩

/-- `arch_k_insert_i` (out-of-range `lane` is a no-op). -/
def kInsert (a : List Nat) (val lane w : Nat) : List Nat :=
  (List.range a.length).map
    (fun i => if i = lane then uxW val w else a.getD i 0)

/-- `arch_k_extract_i` (out-of-range read uses 0). -/
def kExtract (a : List Nat) (lane w : Nat) : Nat := uxW (a.getD lane 0) w

theorem archInsertExtract_laws (a : List Nat) (val lane w i : Nat) :
    (kInsert a val lane w).length = a.length ∧
    (i < a.length →
      (kInsert a val lane w)[i]? =
        some (if i = lane then uxW val w else a.getD i 0)) ∧
    (i < a.length → i ≠ lane →
      (kInsert a val lane w)[i]? = some (a.getD i 0)) ∧
    (lane < a.length →
      (kInsert a val lane w)[lane]? = some (uxW val w)) ∧
    (a.length ≤ lane → kInsert a val lane w = a) ∧
    kExtract a lane w < 2 ^ w ∧
    (lane < a.length → kExtract a lane w = uxW (a.getD lane 0) w) ∧
    (a.length ≤ lane → kExtract a lane w = 0) := by
  have hInsLen : (kInsert a val lane w).length = a.length := by
    unfold kInsert
    rw [List.length_map, List.length_range]
  have hInsGet : ∀ j, j < a.length →
      (kInsert a val lane w)[j]? =
        some (if j = lane then uxW val w else a.getD j 0) := by
    intro j hj
    unfold kInsert
    rw [rangeMap_get?, ite_eq_left hj]
  have hInsGetNe : ∀ j, j < a.length → j ≠ lane →
      (kInsert a val lane w)[j]? = some (a.getD j 0) := by
    intro j hj hne
    rw [hInsGet j hj]
    rw [ite_eq_right hne]
  have hInsGetLane : ∀ j, j < a.length →
      (kInsert a val lane w)[j]? =
        some (if j = lane then uxW val w else a.getD j 0) := hInsGet
  have hExtLt : kExtract a lane w < 2 ^ w := by
    unfold kExtract; exact uxW_lt _ w
  constructor
  · exact hInsLen
  constructor
  · exact hInsGet i
  constructor
  · exact hInsGetNe i
  constructor
  · intro hl
    have hg := hInsGet lane hl
    rw [hg]
    rw [ite_eq_left rfl]
  constructor
  · intro hle
    apply List.ext_getElem?
    intro j
    unfold kInsert
    rw [rangeMap_get?]
    by_cases hj : j < a.length
    · rw [ite_eq_left hj]
      have hne : j ≠ lane := by omega
      rw [ite_eq_right hne]
      have hgd : a.getD j 0 = a[j] := by
        rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj]
        rfl
      rw [hgd, List.getElem?_eq_getElem hj]
    · rw [ite_eq_right hj]
      exact (List.getElem?_eq_none (by omega)).symm
  constructor
  · exact hExtLt
  constructor
  · intro hl
    rfl
  · intro hle
    unfold kExtract
    have hnone : a[lane]? = none := List.getElem?_eq_none hle
    have hgd : a.getD lane 0 = 0 := by
      rw [List.getD_eq_getElem?_getD, hnone]
      rfl
    rw [hgd]
    exact Nat.zero_mod _


-- ---------------------------------------------------------------------------
-- arch.x: concat, half extraction and vector extract
-- ---------------------------------------------------------------------------

/-- `arch_w_concat_i(a, b, w)`. -/
def kConcat (a b : List Nat) (w : Nat) : List Nat :=
  a.map (fun x => uxW x w) ++ b.map (fun x => uxW x w)

/-- `arch_w_half_i(a, high, w)`. -/
def kHalf (a : List Nat) (high : Bool) (w : Nat) : List Nat :=
  let half := a.length / 2
  let start := if high then half else 0
  (List.range half).map (fun k => uxW (a.getD (start + k) 0) w)

theorem archConcatHalf_laws (a b : List Nat) (w i : Nat) :
    (kConcat a b w).length = a.length + b.length ∧
    (i < a.length + b.length →
      (kConcat a b w)[i]? =
        some (if i < a.length then uxW (a.getD i 0) w
              else uxW (b.getD (i - a.length) 0) w)) ∧
    (∀ z ∈ kConcat a b w, z < 2 ^ w) ∧
    (kHalf a false w).length = a.length / 2 ∧
    (i < a.length / 2 →
      (kHalf a false w)[i]? = some (uxW (a.getD i 0) w)) ∧
    (∀ z ∈ kHalf a false w, z < 2 ^ w) ∧
    (kHalf a true w).length = a.length / 2 ∧
    (i < a.length / 2 →
      (kHalf a true w)[i]? =
        some (uxW (a.getD (a.length / 2 + i) 0) w)) ∧
    (∀ z ∈ kHalf a true w, z < 2 ^ w) := by
  have hConcatLen : (kConcat a b w).length = a.length + b.length := by
    unfold kConcat
    rw [List.length_append, List.length_map, List.length_map]
  have hConcatGet : ∀ j, j < a.length + b.length →
      (kConcat a b w)[j]? =
        some (if j < a.length then uxW (a.getD j 0) w
              else uxW (b.getD (j - a.length) 0) w) := by
    intro j hj
    unfold kConcat
    rw [List.getElem?_append, List.length_map]
    by_cases ha : j < a.length
    · rw [ite_eq_left ha, ite_eq_left ha]
      rw [List.getElem?_map, List.getElem?_eq_getElem ha]
      simp only [Option.map_some]
      have hgd : a.getD j 0 = a[j] := by
        rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem ha]
        rfl
      rw [hgd]
    · rw [ite_eq_right ha, ite_eq_right ha]
      have hjb : j - a.length < b.length := by omega
      rw [List.getElem?_map, List.getElem?_eq_getElem hjb]
      simp only [Option.map_some]
      have hgd : b.getD (j - a.length) 0 = b[j - a.length] := by
        rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hjb]
        rfl
      rw [hgd]
  have hConcatMem : ∀ z ∈ kConcat a b w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < a.length + b.length
    · have hg := hConcatGet j h
      rw [hg] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      by_cases ha : j < a.length
      · rw [ite_eq_left ha]; exact uxW_lt _ w
      · rw [ite_eq_right ha]; exact uxW_lt _ w
    · have hnone : (kConcat a b w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hConcatLen]
        omega
      rw [hnone] at hj
      contradiction
  have hHalfLen : ∀ high : Bool, (kHalf a high w).length = a.length / 2 := by
    intro high
    unfold kHalf
    dsimp only
    rw [List.length_map, List.length_range]
  have hHalfGet : ∀ (high : Bool) (j : Nat), j < a.length / 2 →
      (kHalf a high w)[j]? =
        some (uxW (a.getD ((if high then a.length / 2 else 0) + j) 0) w) := by
    intro high j hj
    unfold kHalf
    dsimp only
    rw [rangeMap_get?, ite_eq_left hj]
  have hHalfMem : ∀ (high : Bool) (z : Nat), z ∈ kHalf a high w → z < 2 ^ w := by
    intro high z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < a.length / 2
    · have hg := hHalfGet high j h
      rw [hg] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact uxW_lt _ w
    · have hnone : (kHalf a high w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hHalfLen]
        omega
      rw [hnone] at hj
      contradiction
  constructor
  · exact hConcatLen
  constructor
  · exact hConcatGet i
  constructor
  · exact hConcatMem
  constructor
  · exact hHalfLen false
  constructor
  · intro hi
    have hg := hHalfGet false i hi
    rw [hg]
    have hf : ¬ ((false : Bool) = true) := by decide
    rw [ite_eq_right hf, Nat.zero_add]
  constructor
  · exact hHalfMem false
  constructor
  · exact hHalfLen true
  constructor
  · intro hi
    have hg := hHalfGet true i hi
    rw [hg]
    rw [ite_eq_left rfl]
  · exact hHalfMem true

/-- `arch_w_vext_i` per-lane value. -/
def vextLane (a b : List Nat) (n w i : Nat) : Nat :=
  let idx := i + n
  if idx < a.length then uxW (a.getD idx 0) w
  else if idx - a.length < b.length then uxW (b.getD (idx - a.length) 0) w
  else 0

/-- `arch_w_vext_i(a, b, n, w)`. -/
def kVext (a b : List Nat) (n w : Nat) : List Nat :=
  (List.range a.length).map (fun i => vextLane a b n w i)

theorem archVext_laws (a b : List Nat) (n w i : Nat) :
    (kVext a b n w).length = a.length ∧
    (i < a.length → (kVext a b n w)[i]? = some (vextLane a b n w i)) ∧
    (∀ z ∈ kVext a b n w, z < 2 ^ w) := by
  have hlen : (kVext a b n w).length = a.length := by
    unfold kVext
    rw [List.length_map, List.length_range]
  have hget : ∀ j, j < a.length →
      (kVext a b n w)[j]? = some (vextLane a b n w j) := by
    intro j hj
    unfold kVext
    rw [rangeMap_get?, ite_eq_left hj]
  have hmem : ∀ z ∈ kVext a b n w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < a.length
    · have hg := hget j h
      rw [hg] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      unfold vextLane
      dsimp only
      by_cases h1 : j + n < a.length
      · rw [ite_eq_left h1]; exact uxW_lt _ w
      · rw [ite_eq_right h1]
        by_cases h2 : j + n - a.length < b.length
        · rw [ite_eq_left h2]; exact uxW_lt _ w
        · rw [ite_eq_right h2]; exact Nat.two_pow_pos w
    · have hnone : (kVext a b n w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlen]
        omega
      rw [hnone] at hj
      contradiction
  exact ⟨hlen, hget i, hmem⟩


-- ===========================================================================
-- 2. loongv.x
-- ===========================================================================

/-- Predicate: some lane is zero (`loongv_testnz` accumulation). -/
def hasZero (a : List Nat) (w : Nat) : Bool :=
  a.any (fun x => uxW x w == 0)

/-- Predicate: some lane is nonzero. -/
def hasNz (a : List Nat) (w : Nat) : Bool :=
  a.any (fun x => uxW x w != 0)

/-- `loongv_testnz(a, w, is_zero, is_v)`. -/
def loongvTestnz (a : List Nat) (w : Nat) (isZero isV : Bool) : Nat :=
  if isV then
    (if isZero then (if hasNz a w then 0 else 1)
     else (if hasNz a w then 1 else 0))
  else
    (if isZero then (if hasZero a w then 1 else 0)
     else (if hasZero a w then 0 else 1))

/-- Semantic predicate asserted by `loongv_testnz` returning 1. -/
def testnzCond (a : List Nat) (w : Nat) (isZero isV : Bool) : Prop :=
  if isV then
    (if isZero then ∀ x, x ∈ a → uxW x w = 0
     else ∃ x, x ∈ a ∧ uxW x w ≠ 0)
  else
    (if isZero then ∃ x, x ∈ a ∧ uxW x w = 0
     else ∀ x, x ∈ a → uxW x w ≠ 0)

theorem loongvTestnz_range (a : List Nat) (w : Nat) (isZero isV : Bool) :
    loongvTestnz a w isZero isV = 0 ∨ loongvTestnz a w isZero isV = 1 := by
  unfold loongvTestnz
  cases isV <;> cases isZero <;>
    by_cases h : hasNz a w = true <;> by_cases h2 : hasZero a w = true <;>
    simp [h, h2]

theorem loongvTestnz_spec (a : List Nat) (w : Nat) (isZero isV : Bool) :
    (loongvTestnz a w isZero isV = 1 ↔ testnzCond a w isZero isV) ∧
    (loongvTestnz a w isZero isV = 0 ↔ ¬ testnzCond a w isZero isV) := by
  have hZtrue : hasZero a w = true ↔ ∃ x, x ∈ a ∧ uxW x w = 0 := by
    unfold hasZero
    rw [List.any_eq_true]
    constructor
    · intro ⟨x, hx, hb⟩
      exact ⟨x, hx, (beq_iff_eq).1 hb⟩
    · intro ⟨x, hx, h⟩
      exact ⟨x, hx, (beq_iff_eq).2 h⟩
  have hZfalse : hasZero a w = false ↔ ∀ x, x ∈ a → uxW x w ≠ 0 := by
    constructor
    · intro hf x hx hx0
      have ht : hasZero a w = true := hZtrue.2 ⟨x, hx, hx0⟩
      rw [hf] at ht
      exact Bool.noConfusion ht
    · intro hall
      cases h : hasZero a w with
      | false => rfl
      | true =>
          obtain ⟨x, hx, h0⟩ := hZtrue.1 h
          exact absurd h0 (hall x hx)
  have hNtrue : hasNz a w = true ↔ ∃ x, x ∈ a ∧ uxW x w ≠ 0 := by
    unfold hasNz
    rw [List.any_eq_true]
    constructor
    · intro ⟨x, hx, hb⟩
      exact ⟨x, hx, (bne_iff_ne).1 hb⟩
    · intro ⟨x, hx, h⟩
      exact ⟨x, hx, (bne_iff_ne).2 h⟩
  have hNfalse : hasNz a w = false ↔ ∀ x, x ∈ a → uxW x w = 0 := by
    constructor
    · intro hf x hx
      cases h0 : uxW x w == 0 with
      | true => exact (beq_iff_eq).1 h0
      | false =>
          have hne : uxW x w ≠ 0 := by
            intro hz
            have : (uxW x w == 0) = true := (beq_iff_eq).2 hz
            rw [h0] at this
            exact Bool.noConfusion this
          have ht : hasNz a w = true := hNtrue.2 ⟨x, hx, hne⟩
          rw [hf] at ht
          exact Bool.noConfusion ht
    · intro hall
      cases h : hasNz a w with
      | false => rfl
      | true =>
          obtain ⟨x, hx, hne⟩ := hNtrue.1 h
          exact absurd (hall x hx) hne
  have hmain : loongvTestnz a w isZero isV = 1 ↔ testnzCond a w isZero isV := by
    unfold loongvTestnz testnzCond
    cases isV <;> cases isZero <;>
      simp only [Bool.false_eq_true, ite_false, ite_true]
    · constructor
      · intro h
        by_cases hb : hasZero a w = true
        · rw [ite_eq_left hb] at h
          exact absurd h (by decide)
        · have hf : hasZero a w = false := by
            cases hb' : hasZero a w with
            | false => rfl
            | true => exact absurd hb' hb
          exact hZfalse.1 hf
      · intro hall
        have hf := hZfalse.2 hall
        rw [hf]
        rfl
    · constructor
      · intro h
        by_cases hb : hasZero a w = true
        · exact hZtrue.1 hb
        · rw [ite_eq_right hb] at h
          exact absurd h (by decide)
      · intro hex
        have hb := hZtrue.2 hex
        rw [hb]
        rfl
    · constructor
      · intro h
        by_cases hb : hasNz a w = true
        · exact hNtrue.1 hb
        · rw [ite_eq_right hb] at h
          exact absurd h (by decide)
      · intro hex
        have hb := hNtrue.2 hex
        rw [hb]
        rfl
    · constructor
      · intro h
        by_cases hb : hasNz a w = true
        · rw [ite_eq_left hb] at h
          exact absurd h (by decide)
        · have hf : hasNz a w = false := by
            cases hb' : hasNz a w with
            | false => rfl
            | true => exact absurd hb' hb
          exact hNfalse.1 hf
      · intro hall
        have hf := hNfalse.2 hall
        rw [hf]
        rfl
  constructor
  · exact hmain
  · constructor
    · intro h0 hc
      have h1 := hmain.2 hc
      rw [h0] at h1
      exact absurd h1 (by decide)
    · intro hnc
      have hrange := loongvTestnz_range a w isZero isV
      cases hrange with
      | inl h0 => exact h0
      | inr h1 => exact absurd (hmain.1 h1) hnc

/-- `arch_ushl(v, s, 64)` for nonnegative values. -/
def ushl64 (v s : Nat) : Nat :=
  if s ≥ 64 then 0 else (v % 2 ^ 64 * 2 ^ s) % 2 ^ 64

/-- Left-associated OR of `f 0, …, f (n-1)`. -/
def orUpto (f : Nat → Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => orUpto f n ||| f n

-- ---------------------------------------------------------------------------
-- loongv.x: division, saturating lane arithmetic, byte shuffle, CRC step
-- ---------------------------------------------------------------------------

/-- `loongv_divmod_lane` in the unsigned `w < 64` branch operating on a
`w`-bit lane pattern. -/
def loongvDivmodU (a b w : Nat) (isMod : Bool) : Nat :=
  if uxW b w = 0 then 0
  else if isMod then uxW (uxW a w % uxW b w) w
  else uxW (uxW a w / uxW b w) w

theorem loongvDivmodUnsigned_laws (a b w : Nat) (isMod : Bool) :
    loongvDivmodU a b w isMod < 2 ^ w ∧
    (uxW b w = 0 → loongvDivmodU a b w isMod = 0) ∧
    (uxW b w ≠ 0 → isMod = true →
      loongvDivmodU a b w isMod = uxW a w % uxW b w) ∧
    (uxW b w ≠ 0 → isMod = false →
      loongvDivmodU a b w isMod = uxW a w / uxW b w) ∧
    loongvDivmodU 100 7 8 true = 2 ∧
    loongvDivmodU 100 7 8 false = 14 ∧
    loongvDivmodU 100 0 8 true = 0 := by
  have hlt : loongvDivmodU a b w isMod < 2 ^ w := by
    unfold loongvDivmodU
    by_cases hz : uxW b w = 0
    · rw [ite_eq_left hz]; exact Nat.two_pow_pos w
    · rw [ite_eq_right hz]
      by_cases hm : isMod = true
      · rw [ite_eq_left hm]
        exact uxW_lt _ w
      · rw [ite_eq_right hm]
        exact uxW_lt _ w
  have hzero : uxW b w = 0 → loongvDivmodU a b w isMod = 0 := by
    intro hz; unfold loongvDivmodU; rw [ite_eq_left hz]
  have hmod : uxW b w ≠ 0 → isMod = true →
      loongvDivmodU a b w isMod = uxW a w % uxW b w := by
    intro hz hm
    unfold loongvDivmodU
    rw [ite_eq_right hz]
    rw [hm]
    rw [ite_eq_left rfl]
    have hbpos : 0 < uxW b w := Nat.pos_of_ne_zero hz
    have hremlt : uxW a w % uxW b w < 2 ^ w := by
      have h1 := Nat.mod_lt (uxW a w) hbpos
      have h2 := uxW_lt b w
      omega
    have hremlt' : a % 2 ^ w % (b % 2 ^ w) < 2 ^ w := by
      simpa [uxW] using hremlt
    unfold uxW
    rw [Nat.mod_eq_of_lt hremlt']
  have hdiv : uxW b w ≠ 0 → isMod = false →
      loongvDivmodU a b w isMod = uxW a w / uxW b w := by
    intro hz hm
    unfold loongvDivmodU
    rw [ite_eq_right hz]
    rw [hm]
    have hnot : ¬ (false = true) := by decide
    rw [ite_eq_right hnot]
    have hqle : a % 2 ^ w / (b % 2 ^ w) ≤ a % 2 ^ w :=
      Nat.div_le_self (a % 2 ^ w) (b % 2 ^ w)
    have hxa : a % 2 ^ w < 2 ^ w := by
      simpa [uxW] using uxW_lt a w
    unfold uxW
    rw [Nat.mod_eq_of_lt (by omega)]
  exact ⟨hlt, hzero, hmod, hdiv, by decide, by decide, by decide⟩

/-- `loongv_sat_add_lane` (unsigned branch `w < 64` and signed branch). -/
def loongvSatAddLane (a b w : Nat) (sg : Bool) : Nat :=
  if sg then satSW (sxW a w + sxW b w) w
  else satUW (uxW a w + uxW b w) w

/-- `loongv_sat_sub_lane`. -/
def loongvSatSubLane (a b w : Nat) (sg : Bool) : Nat :=
  if sg then satSW (sxW a w - sxW b w) w
  else if uxW a w < uxW b w then 0 else uxW a w - uxW b w

theorem loongvSatSigned_laws (a b w : Nat) :
    loongvSatAddLane a b w true < 2 ^ w ∧
    loongvSatSubLane a b w true < 2 ^ w ∧
    loongvSatAddLane a b w true = loongvSatAddLane b a w true ∧
    loongvSatAddLane 0 0 w true = 0 ∧
    loongvSatSubLane a a w true = 0 ∧
    (w ≠ 0 → ((2 ^ (w - 1) - 1 : Nat) : Int) < sxW a w + sxW b w →
      loongvSatAddLane a b w true = 2 ^ (w - 1) - 1) ∧
    (w ≠ 0 → sxW a w + sxW b w < -((2 ^ (w - 1) : Nat) : Int) →
      loongvSatAddLane a b w true = 2 ^ (w - 1) % 2 ^ w) ∧
    (w ≠ 0 → ((2 ^ (w - 1) - 1 : Nat) : Int) < sxW a w - sxW b w →
      loongvSatSubLane a b w true = 2 ^ (w - 1) - 1) ∧
    (w ≠ 0 → sxW a w - sxW b w < -((2 ^ (w - 1) : Nat) : Int) →
      loongvSatSubLane a b w true = 2 ^ (w - 1) % 2 ^ w) := by
  have hadd : loongvSatAddLane a b w true = eAddsS a b w := by
    unfold loongvSatAddLane eAddsS; rfl
  have hadd2 : loongvSatAddLane b a w true = eAddsS b a w := by
    unfold loongvSatAddLane eAddsS; rfl
  have hadd00 : loongvSatAddLane 0 0 w true = eAddsS 0 0 w := by
    unfold loongvSatAddLane eAddsS; rfl
  have hsub : loongvSatSubLane a b w true = eSubsS a b w := by
    unfold loongvSatSubLane eSubsS; rfl
  have hsubs : loongvSatSubLane a a w true = eSubsS a a w := by
    unfold loongvSatSubLane eSubsS; rfl
  have h := archSatSigned_laws a b w
  rcases h with ⟨h1, h2, h3, h4, h5, h6, h7, h8, h9⟩
  constructor
  · rw [hadd]; exact h1
  constructor
  · rw [hsub]; exact h2
  constructor
  · rw [hadd, hadd2]; exact h3
  constructor
  · rw [hadd00]; exact h4
  constructor
  · rw [hsubs]; exact h5
  constructor
  · intro hw hgt; rw [hadd]; exact h6 hw hgt
  constructor
  · intro hw hlt; rw [hadd]; exact h7 hw hlt
  constructor
  · intro hw hgt; rw [hsub]; exact h8 hw hgt
  · intro hw hlt; rw [hsub]; exact h9 hw hlt

/-- `loongv_shuf_b` per-output lane. -/
def shufBLane (a b c : List Nat) (idx : Nat) : Nat :=
  let base := (idx / 16) * 16
  let sel := c.getD (base + idx % 16) 0 % 32
  if sel < 16 then b.getD (base + sel) 0
  else a.getD (base + sel - 16) 0

/-- `loongv_shuf_b(a, b, c, halves)`. -/
def loongvShufB (a b c : List Nat) (halves : Nat) : List Nat :=
  (List.range (16 * halves)).map (fun idx => shufBLane a b c idx)

theorem loongvShufB_laws (a b c : List Nat) (halves idx : Nat) :
    (loongvShufB a b c halves).length = 16 * halves ∧
    (idx < 16 * halves →
      (loongvShufB a b c halves)[idx]? = some (shufBLane a b c idx)) ∧
    loongvShufB a b c 0 = [] := by
  have hlen : (loongvShufB a b c halves).length = 16 * halves := by
    unfold loongvShufB
    rw [List.length_map, List.length_range]
  have hget : idx < 16 * halves →
      (loongvShufB a b c halves)[idx]? = some (shufBLane a b c idx) := by
    intro hi
    unfold loongvShufB
    rw [rangeMap_get?, ite_eq_left hi]
  have hnil : loongvShufB a b c 0 = [] := by
    unfold loongvShufB
    show (List.range (16 * 0)).map _ = []
    rw [Nat.mul_zero]
    rfl
  exact ⟨hlen, hget, hnil⟩

/-- Byte `i` of a 64-bit pattern as read by `arch_ushr(value, 8*i, 64) & 255`. -/
def byteAt64 (value i : Nat) : Nat :=
  let s := 8 * i
  if s ≥ 64 then 0 else ((value % 2 ^ 64) / 2 ^ s) % 256

/-- One CRC bit step (`nxt = c >> 1; if c & 1 then nxt ^= poly; c = ux(nxt,32)`). -/
def crcBitStep (c poly : Nat) : Nat :=
  let c' := uxW c 32 / 2
  if c % 2 = 1 then uxW (c' ^^^ poly) 32 else uxW c' 32

/-- Eight CRC bit steps over a 32-bit value. -/
def crcBits (c poly : Nat) : Nat → Nat
  | 0 => uxW c 32
  | k + 1 => crcBits (crcBitStep c poly) poly k

/-- Byte-wise CRC loop (`loongv_crc_step`): processes `n` bytes starting at `i`. -/
def crcBytes (crc value poly i : Nat) : Nat → Nat
  | 0 => uxW crc 32
  | n + 1 =>
      let c0 := uxW (crc ^^^ byteAt64 value i) 32
      let c1 := crcBits c0 poly 8
      crcBytes c1 value poly (i + 1) n

/-- `loongv_crc_step(crc, value, nbytes, poly)`. -/
def loongvCrcStep (crc value nbytes poly : Nat) : Nat :=
  uxW (crcBytes (uxW crc 32) value poly 0 nbytes) 32

theorem loongvCrcStep_laws (crc value nbytes poly : Nat) :
    loongvCrcStep crc value nbytes poly < 2 ^ 32 ∧
    loongvCrcStep crc value 0 poly = uxW crc 32 ∧
    loongvCrcStep 0 0 nbytes poly = 0 ∧
    byteAt64 value 8 = 0 := by
  have hstep0 : crcBitStep 0 poly = 0 := by
    unfold crcBitStep
    dsimp only
    have hz : (0 : Nat) % 2 ^ 32 = 0 := Nat.zero_mod _
    rw [hz]
    have hnot : ¬ ((0 : Nat) = 1) := by decide
    rw [ite_eq_right hnot]
    unfold uxW
    show ((0 : Nat) / 2) % 2 ^ 32 = 0
    rw [Nat.zero_div]
  have hbits0 : ∀ k : Nat, crcBits 0 poly k = 0 := by
    intro k
    induction k with
    | zero => unfold crcBits; unfold uxW; exact Nat.zero_mod _
    | succ m ih =>
        show crcBits (crcBitStep 0 poly) poly m = 0
        rw [hstep0]
        exact ih
  have hbyte0 : ∀ i : Nat, byteAt64 0 i = 0 := by
    intro i
    unfold byteAt64
    dsimp only
    by_cases h : 8 * i ≥ 64
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]
      have hz : 0 % 2 ^ 64 = 0 := Nat.zero_mod _
      rw [hz, Nat.zero_div]
  have hbytes0 : ∀ (n i : Nat), crcBytes 0 0 poly i n = 0 := by
    intro n
    induction n with
    | zero =>
        intro i
        show uxW 0 32 = 0
        unfold uxW; exact Nat.zero_mod _
    | succ m ih =>
        intro i
        show crcBytes (crcBits (uxW (0 ^^^ byteAt64 0 i) 32) poly 8) 0 poly (i + 1) m = 0
        rw [hbyte0 i]
        have hx : (0 : Nat) ^^^ 0 = 0 := Nat.xor_self _
        rw [hx]
        have hux0 : uxW 0 32 = 0 := by unfold uxW; exact Nat.zero_mod _
        rw [hux0, hbits0 8]
        exact ih (i + 1)
  have hbound : loongvCrcStep crc value nbytes poly < 2 ^ 32 := by
    unfold loongvCrcStep; exact uxW_lt _ 32
  have hzeroN : loongvCrcStep crc value 0 poly = uxW crc 32 := by
    unfold loongvCrcStep crcBytes uxW
    rw [Nat.mod_mod, Nat.mod_mod]
  have hzeroVal : loongvCrcStep 0 0 nbytes poly = 0 := by
    unfold loongvCrcStep
    have hux0 : uxW 0 32 = 0 := by unfold uxW; exact Nat.zero_mod _
    rw [hux0, hbytes0 nbytes 0]
    unfold uxW; exact Nat.zero_mod _
  have hbyte8 : byteAt64 value 8 = 0 := by
    unfold byteAt64
    dsimp only
    have h : 8 * 8 ≥ 64 := by decide
    rw [ite_eq_left h]
  exact ⟨hbound, hzeroN, hzeroVal, hbyte8⟩



-- ---------------------------------------------------------------------------
-- loongv.x: replacement, shuffle and mask-result helpers
-- ---------------------------------------------------------------------------

/-- `loongv_repl_lane(a, idx, mode)` (mode 0 whole vector, 1 per half,
otherwise lane 0). -/
def loongvReplLane (a : List Nat) (idx mode : Nat) : List Nat :=
  if a.length = 0 then []
  else if mode = 0 then
    let j := uxW idx 32 % a.length
    List.replicate a.length (a.getD j 0)
  else if mode = 1 then
    let halfLanes := a.length / 2
    if halfLanes = 0 then []
    else
      let j := uxW idx 32 % halfLanes
      List.replicate halfLanes (a.getD j 0) ++
        List.replicate halfLanes (a.getD (halfLanes + j) 0)
  else List.replicate a.length (a.getD 0 0)

theorem loongvReplLane_laws (a : List Nat) (idx i : Nat) :
    (loongvReplLane a idx 0).length = a.length ∧
    (i < a.length →
      (loongvReplLane a idx 0)[i]? =
        some (a.getD (uxW idx 32 % a.length) 0)) ∧
    (loongvReplLane a idx 2).length = a.length ∧
    (i < a.length →
      (loongvReplLane a idx 2)[i]? = some (a.getD 0 0)) ∧
    (loongvReplLane a idx 1).length = 2 * (a.length / 2) ∧
    (i < 2 * (a.length / 2) →
      (loongvReplLane a idx 1)[i]? =
        some (if i < a.length / 2
              then a.getD (uxW idx 32 % (a.length / 2)) 0
              else a.getD (a.length / 2 + (uxW idx 32 % (a.length / 2))) 0)) ∧
    loongvReplLane [10, 20, 30] 0 0 = [10, 10, 10] ∧
    loongvReplLane [10, 20, 30] 1 0 = [20, 20, 20] ∧
    loongvReplLane [10, 20, 30] 0 1 = [10, 20] ∧
    loongvReplLane [] 5 2 = [] := by
  have hmode0len : (loongvReplLane a idx 0).length = a.length := by
    unfold loongvReplLane
    by_cases h0 : a.length = 0
    · rw [ite_eq_left h0]; exact h0.symm
    · rw [ite_eq_right h0]
      rw [ite_eq_left rfl]
      dsimp only
      rw [List.length_replicate]
  have hmode0get : i < a.length →
      (loongvReplLane a idx 0)[i]? =
        some (a.getD (uxW idx 32 % a.length) 0) := by
    intro hi
    have h0 : a.length ≠ 0 := by omega
    unfold loongvReplLane
    rw [ite_eq_right h0]
    rw [ite_eq_left rfl]
    dsimp only
    rw [List.getElem?_replicate, ite_eq_left hi]
  have hmode2len : (loongvReplLane a idx 2).length = a.length := by
    unfold loongvReplLane
    by_cases h0 : a.length = 0
    · rw [ite_eq_left h0]; exact h0.symm
    · rw [ite_eq_right h0]
      have hm0 : ¬ (2 : Nat) = 0 := by decide
      rw [ite_eq_right hm0]
      have hm1 : ¬ (2 : Nat) = 1 := by decide
      rw [ite_eq_right hm1]
      rw [List.length_replicate]
  have hmode2get : i < a.length →
      (loongvReplLane a idx 2)[i]? = some (a.getD 0 0) := by
    intro hi
    have h0 : a.length ≠ 0 := by omega
    unfold loongvReplLane
    rw [ite_eq_right h0]
    have hm0 : ¬ (2 : Nat) = 0 := by decide
    rw [ite_eq_right hm0]
    have hm1 : ¬ (2 : Nat) = 1 := by decide
    rw [ite_eq_right hm1]
    rw [List.getElem?_replicate, ite_eq_left hi]
  have hmode1len : (loongvReplLane a idx 1).length = 2 * (a.length / 2) := by
    unfold loongvReplLane
    by_cases h0 : a.length = 0
    · rw [h0, ite_eq_left rfl]
      decide
    · rw [ite_eq_right h0]
      have hm0 : ¬ (1 : Nat) = 0 := by decide
      rw [ite_eq_right hm0]
      rw [ite_eq_left rfl]
      dsimp only
      by_cases hh : a.length / 2 = 0
      · rw [ite_eq_left hh, hh]
        rfl
      · rw [ite_eq_right hh]
        rw [List.length_append, List.length_replicate, List.length_replicate]
        omega
  have hmode1get : i < 2 * (a.length / 2) →
      (loongvReplLane a idx 1)[i]? =
        some (if i < a.length / 2
              then a.getD (uxW idx 32 % (a.length / 2)) 0
              else a.getD (a.length / 2 + (uxW idx 32 % (a.length / 2))) 0) := by
    intro hi
    have h0 : a.length ≠ 0 := by
      intro hz; rw [hz] at hi; omega
    unfold loongvReplLane
    rw [ite_eq_right h0]
    have hm0 : ¬ (1 : Nat) = 0 := by decide
    rw [ite_eq_right hm0]
    rw [ite_eq_left rfl]
    dsimp only
    by_cases hh : a.length / 2 = 0
    · exfalso
      rw [hh, Nat.mul_zero] at hi
      omega
    · rw [ite_eq_right hh]
      rw [List.getElem?_append]
      rw [List.length_replicate]
      by_cases hi1 : i < a.length / 2
      · rw [ite_eq_left hi1, ite_eq_left hi1]
        rw [List.getElem?_replicate, ite_eq_left hi1]
      · rw [ite_eq_right hi1, ite_eq_right hi1]
        have hidx : i - a.length / 2 < a.length / 2 := by omega
        rw [List.getElem?_replicate, ite_eq_left hidx]
  exact ⟨hmode0len, fun hi => hmode0get hi, hmode2len,
    fun hi => hmode2get hi, hmode1len, fun hi => hmode1get hi,
    by decide, by decide, by decide, by decide⟩

/-- `loongv_shuf_lanes` per-output lane. -/
def shufLanesLane (index_v dx dy : List Nat) (w halves idx : Nat) : Nat :=
  let halfLanes := index_v.length / halves
  if halfLanes = 0 then 0
  else
    let h := idx / halfLanes
    let j := idx % halfLanes
    let base := h * halfLanes
    let selmask := 2 * halfLanes - 1
    let sel := uxW (index_v.getD (base + j) 0) w &&& selmask
    if sel < halfLanes then uxW (dy.getD (base + sel) 0) w
    else uxW (dx.getD (base + sel - halfLanes) 0) w

/-- `loongv_shuf_lanes(index_v, dx, dy, w, halves)`. -/
def loongvShufLanes (index_v dx dy : List Nat) (w halves : Nat) : List Nat :=
  if halves = 0 then []
  else
    (List.range (halves * (index_v.length / halves))).map
      (fun idx => shufLanesLane index_v dx dy w halves idx)

theorem loongvShufLanes_laws (index_v dx dy : List Nat) (w halves i : Nat) :
    (loongvShufLanes index_v dx dy w 0 = []) ∧
    (halves ≠ 0 →
      (loongvShufLanes index_v dx dy w halves).length =
        halves * (index_v.length / halves)) ∧
    (halves ≠ 0 → i < halves * (index_v.length / halves) →
      (loongvShufLanes index_v dx dy w halves)[i]? =
        some (shufLanesLane index_v dx dy w halves i)) ∧
    (∀ z ∈ loongvShufLanes index_v dx dy w halves, z < 2 ^ w) := by
  have hnil : loongvShufLanes index_v dx dy w 0 = [] := by
    unfold loongvShufLanes; rw [ite_eq_left rfl]
  have hlen : halves ≠ 0 →
      (loongvShufLanes index_v dx dy w halves).length =
        halves * (index_v.length / halves) := by
    intro hh
    unfold loongvShufLanes
    rw [ite_eq_right hh]
    rw [List.length_map, List.length_range]
  have hget : ∀ j, halves ≠ 0 → j < halves * (index_v.length / halves) →
      (loongvShufLanes index_v dx dy w halves)[j]? =
        some (shufLanesLane index_v dx dy w halves j) := by
    intro j hh hj
    unfold loongvShufLanes
    rw [ite_eq_right hh]
    rw [rangeMap_get?, ite_eq_left hj]
  have hLaneLt : ∀ idx : Nat, shufLanesLane index_v dx dy w halves idx < 2 ^ w := by
    intro idx
    unfold shufLanesLane
    dsimp only
    by_cases hh : index_v.length / halves = 0
    · rw [ite_eq_left hh]; exact Nat.two_pow_pos w
    · rw [ite_eq_right hh]
      by_cases hs : (uxW (index_v.getD
          (idx / (index_v.length / halves) * (index_v.length / halves) +
            idx % (index_v.length / halves)) 0) w &&&
          (2 * (index_v.length / halves) - 1)) < index_v.length / halves
      · rw [ite_eq_left hs]; exact uxW_lt _ w
      · rw [ite_eq_right hs]; exact uxW_lt _ w
  have hmem : ∀ z ∈ loongvShufLanes index_v dx dy w halves, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases hh : halves = 0
    · subst hh
      rw [hnil] at hj
      simp at hj
    · have hlen' := hlen hh
      by_cases hlt : j < halves * (index_v.length / halves)
      · have hg := hget j hh hlt
        rw [hg] at hj
        simp only [Option.some.injEq] at hj
        rw [← hj]
        exact hLaneLt j
      · have hnone : (loongvShufLanes index_v dx dy w halves)[j]? = none := by
          apply List.getElem?_eq_none
          rw [hlen']
          omega
        rw [hnone] at hj
        contradiction
  exact ⟨hnil, hlen, hget i, hmem⟩

/-- Per-lane hit predicate of `loongv_mask_lanes`. -/
def maskLaneHit (val w kind : Nat) : Bool :=
  if kind = 0 then decide (sxW val w < 0)
  else if kind = 1 then decide (0 ≤ sxW val w)
  else decide (uxW val w ≠ 0)

/-- Bitmask of the lanes of one 128-bit half matching `kind`. -/
def maskLanesBits (a : List Nat) (w kind base lanes : Nat) : Nat :=
  orUpto (fun k =>
    if maskLaneHit (a.getD (base + k) 0) w kind
    then 2 ^ k % 2 ^ 64 else 0) lanes

/-- `loongv_mask_lanes` per-output lane (captures the source's
`shift < lanes_per_half` condition). -/
def maskLanesLane (a : List Nat) (w kind _halves idx : Nat) : Nat :=
  let lanes := 128 / w
  if lanes = 0 then 0
  else
    let h := idx / lanes
    let j := idx % lanes
    let base := h * lanes
    let bits := maskLanesBits a w kind base lanes
    let shift := j * w
    if shift < lanes then uxW (bits / 2 ^ shift) w else 0

/-- `loongv_mask_lanes(a, w, kind, halves)`. -/
def loongvMaskLanes (a : List Nat) (w kind halves : Nat) : List Nat :=
  (List.range (halves * (128 / w))).map
    (fun idx => maskLanesLane a w kind halves idx)

theorem loongvMaskLanes_laws (a : List Nat) (w kind halves i : Nat) :
    (loongvMaskLanes a w kind halves).length = halves * (128 / w) ∧
    (i < halves * (128 / w) →
      (loongvMaskLanes a w kind halves)[i]? =
        some (maskLanesLane a w kind halves i)) ∧
    (∀ z ∈ loongvMaskLanes a w kind halves, z < 2 ^ w) ∧
    loongvMaskLanes [1, 2, 3, 4] 32 2 1 = [15, 0, 0, 0] := by
  have hlen : (loongvMaskLanes a w kind halves).length =
      halves * (128 / w) := by
    unfold loongvMaskLanes
    rw [List.length_map, List.length_range]
  have hget : ∀ j, j < halves * (128 / w) →
      (loongvMaskLanes a w kind halves)[j]? =
        some (maskLanesLane a w kind halves j) := by
    intro j hj
    unfold loongvMaskLanes
    rw [rangeMap_get?, ite_eq_left hj]
  have hLaneLt : ∀ idx : Nat, maskLanesLane a w kind halves idx < 2 ^ w := by
    intro idx
    unfold maskLanesLane
    dsimp only
    by_cases h0 : 128 / w = 0
    · rw [ite_eq_left h0]; exact Nat.two_pow_pos w
    · rw [ite_eq_right h0]
      by_cases hshift : idx % (128 / w) * w < 128 / w
      · rw [ite_eq_left hshift]; exact uxW_lt _ w
      · rw [ite_eq_right hshift]; exact Nat.two_pow_pos w
  have hmem : ∀ z ∈ loongvMaskLanes a w kind halves, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < halves * (128 / w)
    · have hg := hget j h
      rw [hg] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact hLaneLt j
    · have hnone : (loongvMaskLanes a w kind halves)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlen]
        omega
      rw [hnone] at hj
      contradiction
  exact ⟨hlen, hget i, hmem, by decide⟩

-- ===========================================================================
-- 3. x86half.x
-- ===========================================================================

/-- `x86half_bf16_ovf(sign, rc)`. -/
def x86Bf16Ovf (sign rc : Nat) : Nat :=
  let inf := rc = 0 ∨ (rc = 1 ∧ sign = 1) ∨ (rc = 2 ∧ sign = 0)
  if inf then (sign * 32768) ||| 32640 else (sign * 32768) ||| 32639

/-- `x86half_f32_to_bf16_bits` bit-level helpers. -/
def bf16Sign (b : Nat) : Nat := (uxW b 32 / 2 ^ 31) % 2
def bf16Exp (b : Nat) : Nat := (uxW b 32 / 2 ^ 23) % 256
def bf16Frac (b : Nat) : Nat := uxW b 32 % 2 ^ 23
def bf16Q0 (b : Nat) : Nat := (uxW b 32 / 2 ^ 16) % 32768
def bf16Rem (b : Nat) : Nat := uxW b 32 % 65536

/-- Rounding-increment decision of `x86half_f32_to_bf16_bits`. -/
def bf16IncCheck (b rc : Nat) : Bool :=
  if rc = 0 then
    decide (bf16Rem b > 32768 ∨ (bf16Rem b = 32768 ∧ bf16Q0 b % 2 = 1))
  else if rc = 1 then
    decide (bf16Sign b = 1 ∧ bf16Rem b ≠ 0)
  else if rc = 2 then
    decide (bf16Sign b = 0 ∧ bf16Rem b ≠ 0)
  else false

/-- `x86half_f32_to_bf16_bits` on a 32-bit float bit pattern. -/
def x86F32ToBf16Bits (b rc : Nat) : Nat :=
  if bf16Exp b = 255 then
    if bf16Frac b ≠ 0 then
      (bf16Sign b * 32768) ||| (((uxW b 32 / 65536) % 32768) ||| 64)
    else (bf16Sign b * 32768) ||| 32640
  else
    let q0 := bf16Q0 b
    let sign := bf16Sign b
    let q := q0 + (if bf16IncCheck b rc then 1 else 0)
    if q ≥ 32640 then x86Bf16Ovf sign rc
    else (sign * 32768) ||| q

/-- `x86half_bf16_to_f32` modelled on the resulting float32 bit pattern. -/
def x86Bf16ToF32Bits (h : Nat) : Nat := (h % 65536) * 65536

theorem x86Bf16FromF32_laws (b rc : Nat) :
    x86F32ToBf16Bits b rc < 65536 ∧
    (bf16Exp b = 255 → bf16Frac b = 0 →
      x86F32ToBf16Bits b rc = (bf16Sign b * 32768) ||| 32640) ∧
    (bf16Exp b = 255 → bf16Frac b ≠ 0 →
      x86F32ToBf16Bits b rc =
        (bf16Sign b * 32768) ||| (((uxW b 32 / 65536) % 32768) ||| 64)) ∧
    x86F32ToBf16Bits 0 0 = 0 ∧
    x86F32ToBf16Bits 2147483648 0 = 32768 ∧
    x86F32ToBf16Bits 1065353216 0 = 16256 ∧
    x86F32ToBf16Bits 2139095040 0 = 32640 ∧
    x86F32ToBf16Bits 4286578688 0 = 65408 ∧
    x86F32ToBf16Bits 2143289344 0 = 32704 := by
  have hsign : ∀ b : Nat, bf16Sign b < 2 := by
    intro b
    unfold bf16Sign
    exact Nat.mod_lt _ (by decide)
  have hp15 : (2 : Nat) ^ 15 = 32768 := by decide
  have hp16 : (2 : Nat) ^ 16 = 65536 := by decide
  have horLt : ∀ s l : Nat, s < 2 → l < 32768 → (s * 32768) ||| l < 65536 := by
    intro s l hs hl
    have h1 : s * 32768 < 2 ^ 16 := by rw [hp16]; omega
    have h2 : l < 2 ^ 16 := by rw [hp16]; omega
    have h := Nat.or_lt_two_pow (n := 16) h1 h2
    simpa [hp16] using h
  have hOrLt15 : ∀ s l : Nat, s < 32768 → l < 32768 →
      s ||| l < 32768 := by
    intro s l hs hl
    have h1 : s < 2 ^ 15 := by rw [hp15]; exact hs
    have h2 : l < 2 ^ 15 := by rw [hp15]; exact hl
    have h := Nat.or_lt_two_pow (n := 15) h1 h2
    simpa [hp15] using h
  have hbound : x86F32ToBf16Bits b rc < 65536 := by
    unfold x86F32ToBf16Bits
    by_cases he : bf16Exp b = 255
    · rw [ite_eq_left he]
      by_cases hf : bf16Frac b ≠ 0
      · rw [ite_eq_left hf]
        apply horLt
        · exact hsign b
        · have hlo : ((uxW b 32 / 65536) % 32768) < 32768 := Nat.mod_lt _ (by decide)
          have h64 : (64 : Nat) < 32768 := by decide
          exact hOrLt15 _ _ hlo h64
      · rw [ite_eq_right hf]
        apply horLt
        · exact hsign b
        · decide
    · rw [ite_eq_right he]
      dsimp only
      by_cases hge : bf16Q0 b + (if bf16IncCheck b rc then 1 else 0) ≥ 32640
      · rw [ite_eq_left hge]
        unfold x86Bf16Ovf
        by_cases hinf : rc = 0 ∨ (rc = 1 ∧ bf16Sign b = 1) ∨
            (rc = 2 ∧ bf16Sign b = 0)
        · rw [ite_eq_left hinf]
          apply horLt
          · exact hsign b
          · decide
        · rw [ite_eq_right hinf]
          apply horLt
          · exact hsign b
          · decide
      · rw [ite_eq_right hge]
        apply horLt
        · exact hsign b
        · omega
  constructor
  · exact hbound
  constructor
  · intro he hf
    unfold x86F32ToBf16Bits
    rw [ite_eq_left he]
    have hn : ¬ bf16Frac b ≠ 0 := by intro h; exact h hf
    rw [ite_eq_right hn]
  constructor
  · intro he hf
    unfold x86F32ToBf16Bits
    rw [ite_eq_left he]
    rw [ite_eq_left hf]
  constructor
  · decide
  constructor
  · decide
  constructor
  · decide
  constructor
  · decide
  constructor
  · decide
  · decide

theorem x86Bf16Round_laws (b rc : Nat) :
    (bf16IncCheck b 0 =
      decide (bf16Rem b > 32768 ∨ (bf16Rem b = 32768 ∧ bf16Q0 b % 2 = 1))) ∧
    (bf16IncCheck b 1 = decide (bf16Sign b = 1 ∧ bf16Rem b ≠ 0)) ∧
    (bf16IncCheck b 2 = decide (bf16Sign b = 0 ∧ bf16Rem b ≠ 0)) ∧
    (3 ≤ rc → bf16IncCheck b rc = false) ∧
    (bf16Exp b ≠ 255 →
      bf16Q0 b + (if bf16IncCheck b rc then 1 else 0) < 32640 →
      x86F32ToBf16Bits b rc =
        (bf16Sign b * 32768) |||
          (bf16Q0 b + (if bf16IncCheck b rc then 1 else 0))) ∧
    x86F32ToBf16Bits 1065353216 0 = 16256 ∧
    x86F32ToBf16Bits 1065385984 0 = 16256 ∧
    x86F32ToBf16Bits 1065451520 0 = 16258 ∧
    x86F32ToBf16Bits 1065451520 3 = 16257 ∧
    x86F32ToBf16Bits 2139095039 0 = 32640 ∧
    x86F32ToBf16Bits 2139095039 1 = 32639 := by
  have hinc0 : bf16IncCheck b 0 = decide (bf16Rem b > 32768 ∨
      (bf16Rem b = 32768 ∧ bf16Q0 b % 2 = 1)) := by
    unfold bf16IncCheck; rw [ite_eq_left rfl]
  have hinc1 : bf16IncCheck b 1 = decide (bf16Sign b = 1 ∧ bf16Rem b ≠ 0) := by
    unfold bf16IncCheck
    have h0 : ¬ ((1 : Nat) = 0) := by decide
    rw [ite_eq_right h0, ite_eq_left rfl]
  have hinc2 : bf16IncCheck b 2 = decide (bf16Sign b = 0 ∧ bf16Rem b ≠ 0) := by
    unfold bf16IncCheck
    have h0 : ¬ ((2 : Nat) = 0) := by decide
    have h1 : ¬ ((2 : Nat) = 1) := by decide
    rw [ite_eq_right h0, ite_eq_right h1, ite_eq_left rfl]
  have hinc3 : ∀ rc : Nat, 3 ≤ rc → bf16IncCheck b rc = false := by
    intro r hr
    unfold bf16IncCheck
    have h0 : ¬ (r = 0) := by omega
    have h1 : ¬ (r = 1) := by omega
    have h2 : ¬ (r = 2) := by omega
    rw [ite_eq_right h0, ite_eq_right h1, ite_eq_right h2]
  have hround : bf16Exp b ≠ 255 →
      bf16Q0 b + (if bf16IncCheck b rc then 1 else 0) < 32640 →
      x86F32ToBf16Bits b rc =
        (bf16Sign b * 32768) |||
          (bf16Q0 b + (if bf16IncCheck b rc then 1 else 0)) := by
    intro he hlt
    unfold x86F32ToBf16Bits
    rw [ite_eq_right he]
    dsimp only
    have hnotge : ¬ (bf16Q0 b + (if bf16IncCheck b rc then 1 else 0) ≥ 32640) := by
      omega
    rw [ite_eq_right hnotge]
  constructor
  · exact hinc0
  constructor
  · exact hinc1
  constructor
  · exact hinc2
  constructor
  · exact hinc3 rc
  constructor
  · exact hround
  constructor
  · decide
  constructor
  · decide
  constructor
  · decide
  constructor
  · decide
  constructor
  · decide
  · decide


/-- `x86half_byte_at(v, i)`. -/
def x86ByteAt (v : List Nat) (i : Nat) : Nat :=
  if i < v.length then v.getD i 0 % 256 else 0

/-- `x86half_lane16(v, i, nlanes)`. -/
def x86Lane16 (v : List Nat) (i nlanes : Nat) : Nat :=
  if nlanes ≤ v.length ∧ i < v.length then v.getD i 0 % 65536
  else
    let j := i / 2
    if j < v.length then
      if i % 2 = 0 then v.getD j 0 % 65536
      else (v.getD j 0 / 65536) % 65536
    else 0

/-- `x86half_hget(v, i, 8)`. -/
def x86HGet (v : List Nat) (i : Nat) : Nat := x86Lane16 v i 8

/-- `x86half_scalar_merge_bin` with the arithmetic `hbin` result abstracted as `f`. -/
def x86ScalarMergeBin (src : List Nat) (k : Nat) (a b : List Nat)
    (f : Nat → Nat → Nat) : List Nat :=
  (if k % 2 = 1 then f (x86HGet a 0) (x86HGet b 0) else x86HGet src 0) ::
    (List.range 7).map (fun j => x86HGet a (j + 1))

/-- `x86half_scalar_zerom_bin` (zero-masked variant). -/
def x86ScalarZeroBin (k : Nat) (a b : List Nat)
    (f : Nat → Nat → Nat) : List Nat :=
  (if k % 2 = 1 then f (x86HGet a 0) (x86HGet b 0) else 0) ::
    (List.range 7).map (fun j => x86HGet a (j + 1))

/-- `x86half_scalar_unary_merge` with the arithmetic `hun` result abstracted as `g`. -/
def x86ScalarMergeUn (src : List Nat) (k : Nat) (a b : List Nat)
    (g : Nat → Nat) : List Nat :=
  (if k % 2 = 1 then g (x86HGet b 0) else x86HGet src 0) ::
    (List.range 7).map (fun j => x86HGet a (j + 1))

/-- `x86half_scalar_unary_zerom` (zero-masked variant). -/
def x86ScalarZeroUn (k : Nat) (a b : List Nat)
    (g : Nat → Nat) : List Nat :=
  (if k % 2 = 1 then g (x86HGet b 0) else 0) ::
    (List.range 7).map (fun j => x86HGet a (j + 1))

theorem x86ScalarMerge_laws (src a b : List Nat) (k : Nat)
    (f : Nat → Nat → Nat) (g : Nat → Nat) (i : Nat) :
    (x86ScalarMergeBin src k a b f).length = 8 ∧
    (x86ScalarZeroBin k a b f).length = 8 ∧
    (x86ScalarMergeUn src k a b g).length = 8 ∧
    (x86ScalarZeroUn k a b g).length = 8 ∧
    (x86ScalarMergeBin src k a b f)[0]? =
      some (if k % 2 = 1 then f (x86HGet a 0) (x86HGet b 0) else x86HGet src 0) ∧
    (x86ScalarZeroBin k a b f)[0]? =
      some (if k % 2 = 1 then f (x86HGet a 0) (x86HGet b 0) else 0) ∧
    (x86ScalarMergeUn src k a b g)[0]? =
      some (if k % 2 = 1 then g (x86HGet b 0) else x86HGet src 0) ∧
    (x86ScalarZeroUn k a b g)[0]? =
      some (if k % 2 = 1 then g (x86HGet b 0) else 0) ∧
    (1 ≤ i → i < 8 →
      (x86ScalarMergeBin src k a b f)[i]? = some (x86HGet a i) ∧
      (x86ScalarZeroBin k a b f)[i]? = some (x86HGet a i) ∧
      (x86ScalarMergeUn src k a b g)[i]? = some (x86HGet a i) ∧
      (x86ScalarZeroUn k a b g)[i]? = some (x86HGet a i)) := by
  have hlen1 : (x86ScalarMergeBin src k a b f).length = 8 := by
    unfold x86ScalarMergeBin
    rw [List.length_cons, List.length_map, List.length_range]
  have hlen2 : (x86ScalarZeroBin k a b f).length = 8 := by
    unfold x86ScalarZeroBin
    rw [List.length_cons, List.length_map, List.length_range]
  have hlen3 : (x86ScalarMergeUn src k a b g).length = 8 := by
    unfold x86ScalarMergeUn
    rw [List.length_cons, List.length_map, List.length_range]
  have hlen4 : (x86ScalarZeroUn k a b g).length = 8 := by
    unfold x86ScalarZeroUn
    rw [List.length_cons, List.length_map, List.length_range]
  have h0a : (x86ScalarMergeBin src k a b f)[0]? =
      some (if k % 2 = 1 then f (x86HGet a 0) (x86HGet b 0) else x86HGet src 0) := by
    unfold x86ScalarMergeBin
    rw [List.getElem?_cons_zero]
  have h0b : (x86ScalarZeroBin k a b f)[0]? =
      some (if k % 2 = 1 then f (x86HGet a 0) (x86HGet b 0) else 0) := by
    unfold x86ScalarZeroBin
    rw [List.getElem?_cons_zero]
  have h0c : (x86ScalarMergeUn src k a b g)[0]? =
      some (if k % 2 = 1 then g (x86HGet b 0) else x86HGet src 0) := by
    unfold x86ScalarMergeUn
    rw [List.getElem?_cons_zero]
  have h0d : (x86ScalarZeroUn k a b g)[0]? =
      some (if k % 2 = 1 then g (x86HGet b 0) else 0) := by
    unfold x86ScalarZeroUn
    rw [List.getElem?_cons_zero]
  have htail : ∀ (x : Nat), 1 ≤ i → i < 8 →
      (x :: (List.range 7).map (fun j => x86HGet a (j + 1)))[i]? =
        some (x86HGet a i) := by
    intro x hi1 hi2
    have hi' : i = (i - 1) + 1 := by omega
    rw [hi', List.getElem?_cons_succ]
    rw [rangeMap_get?]
    have hlt : i - 1 < 7 := by omega
    rw [ite_eq_left hlt]
  have hta : 1 ≤ i → i < 8 →
      (x86ScalarMergeBin src k a b f)[i]? = some (x86HGet a i) := by
    intro h1 h2
    unfold x86ScalarMergeBin
    exact htail _ h1 h2
  have htb : 1 ≤ i → i < 8 →
      (x86ScalarZeroBin k a b f)[i]? = some (x86HGet a i) := by
    intro h1 h2
    unfold x86ScalarZeroBin
    exact htail _ h1 h2
  have htc : 1 ≤ i → i < 8 →
      (x86ScalarMergeUn src k a b g)[i]? = some (x86HGet a i) := by
    intro h1 h2
    unfold x86ScalarMergeUn
    exact htail _ h1 h2
  have htd : 1 ≤ i → i < 8 →
      (x86ScalarZeroUn k a b g)[i]? = some (x86HGet a i) := by
    intro h1 h2
    unfold x86ScalarZeroUn
    exact htail _ h1 h2
  exact ⟨hlen1, hlen2, hlen3, hlen4, h0a, h0b, h0c, h0d,
    fun h1 h2 => ⟨hta h1 h2, htb h1 h2, htc h1 h2, htd h1 h2⟩⟩

/-- `x86half_str_n(imm)`. -/
def x86StrN (imm : Nat) : Nat :=
  if imm % 2 = 1 then 8 else 16

/-- `x86half_str_width(imm)`. -/
def x86StrWidth (imm : Nat) : Nat :=
  if imm % 2 = 0 then 8 else 16

/-- `x86half_str_elem(v, i, imm)`. -/
def x86StrElem (v : List Nat) (i imm : Nat) : Nat :=
  if i ≥ x86StrN imm then 0
  else if imm % 2 = 0 then x86ByteAt v i
  else if v.length ≤ 8 then
    (if i < v.length then v.getD i 0 % 65536 else 0)
  else
    let lo := x86ByteAt v (2 * i)
    let hi := x86ByteAt v (2 * i + 1)
    lo ||| (hi * 2 ^ 8)

theorem x86StrElem_laws (v : List Nat) (imm i : Nat) :
    x86StrElem v i imm < 2 ^ x86StrWidth imm ∧
    (i ≥ x86StrN imm → x86StrElem v i imm = 0) ∧
    (imm % 2 = 0 → i < x86StrN imm → x86StrElem v i imm = x86ByteAt v i) ∧
    (imm % 2 = 1 → i < x86StrN imm → v.length ≤ 8 →
      x86StrElem v i imm = (if i < v.length then v.getD i 0 % 65536 else 0)) ∧
    (imm % 2 = 1 → i < x86StrN imm → 8 < v.length →
      x86StrElem v i imm =
        x86ByteAt v (2 * i) ||| (x86ByteAt v (2 * i + 1) * 2 ^ 8)) ∧
    x86StrElem [65, 66, 0] 0 0 = 65 ∧
    x86StrElem [65, 66, 0] 2 0 = 0 ∧
    x86StrElem [65, 66, 0] 16 0 = 0 := by
  have hbyte : ∀ (v : List Nat) (i : Nat), x86ByteAt v i < 256 := by
    intro v i
    unfold x86ByteAt
    by_cases h : i < v.length
    · rw [ite_eq_left h]
      exact Nat.mod_lt _ (by decide)
    · rw [ite_eq_right h]
      decide
  have hp16 : (2 : Nat) ^ 16 = 65536 := by decide
  have hN8 : ∀ imm : Nat, imm % 2 = 1 → x86StrN imm = 8 := by
    intro imm h; unfold x86StrN; rw [ite_eq_left h]
  have hN16 : ∀ imm : Nat, imm % 2 = 0 → x86StrN imm = 16 := by
    intro imm h; unfold x86StrN
    have h1 : ¬ imm % 2 = 1 := by omega
    rw [ite_eq_right h1]
  have hW8 : ∀ imm : Nat, imm % 2 = 0 → x86StrWidth imm = 8 := by
    intro imm h; unfold x86StrWidth; rw [ite_eq_left h]
  have hW16 : ∀ imm : Nat, imm % 2 = 1 → x86StrWidth imm = 16 := by
    intro imm h; unfold x86StrWidth
    have h0 : ¬ imm % 2 = 0 := by omega
    rw [ite_eq_right h0]
  have hbound : x86StrElem v i imm < 2 ^ x86StrWidth imm := by
    by_cases hpar : imm % 2 = 0
    · rw [hW8 imm hpar]
      unfold x86StrElem
      rw [hN16 imm hpar]
      by_cases hi : i ≥ 16
      · rw [ite_eq_left hi]
        exact Nat.two_pow_pos 8
      · rw [ite_eq_right hi]
        rw [ite_eq_left hpar]
        have hb := hbyte v i
        have hb8 : x86ByteAt v i < 2 ^ 8 := by
          have h8 : (2 : Nat) ^ 8 = 256 := by decide
          rw [h8]; exact hb
        exact hb8
    · have hpar1 : imm % 2 = 1 := by omega
      rw [hW16 imm hpar1]
      unfold x86StrElem
      rw [hN8 imm hpar1]
      by_cases hi : i ≥ 8
      · rw [ite_eq_left hi]
        exact Nat.two_pow_pos 16
      · rw [ite_eq_right hi]
        rw [ite_eq_right hpar]
        by_cases hl : v.length ≤ 8
        · rw [ite_eq_left hl]
          by_cases hiv : i < v.length
          · rw [ite_eq_left hiv]
            have hlt : v.getD i 0 % 65536 < 65536 := Nat.mod_lt _ (by decide)
            simpa [hp16] using hlt
          · rw [ite_eq_right hiv]
            exact Nat.two_pow_pos 16
        · rw [ite_eq_right hl]
          have hlo := hbyte v (2 * i)
          have hhi := hbyte v (2 * i + 1)
          have hhi2 : x86ByteAt v (2 * i + 1) * 2 ^ 8 < 2 ^ 16 := by
            have h8 : (2 : Nat) ^ 8 = 256 := by decide
            rw [h8]; omega
          have hlo2 : x86ByteAt v (2 * i) < 2 ^ 16 := by omega
          have hor := Nat.or_lt_two_pow (n := 16) hlo2 hhi2
          simpa [hp16] using hor
  constructor
  · exact hbound
  constructor
  · intro hi
    by_cases hpar : imm % 2 = 1
    · rw [hN8 imm hpar] at hi
      unfold x86StrElem
      rw [hN8 imm hpar]
      rw [ite_eq_left hi]
    · have hpar0 : imm % 2 = 0 := by omega
      rw [hN16 imm hpar0] at hi
      unfold x86StrElem
      rw [hN16 imm hpar0]
      rw [ite_eq_left hi]
  constructor
  · intro hpar hi
    rw [hN16 imm hpar] at hi
    unfold x86StrElem
    rw [hN16 imm hpar]
    have hnot : ¬ i ≥ 16 := by omega
    rw [ite_eq_right hnot, ite_eq_left hpar]
  constructor
  · intro hpar1 hi hl
    have hpar0 : ¬ imm % 2 = 0 := by omega
    rw [hN8 imm hpar1] at hi
    unfold x86StrElem
    rw [hN8 imm hpar1]
    have hnot : ¬ i ≥ 8 := by omega
    rw [ite_eq_right hnot, ite_eq_right hpar0, ite_eq_left hl]
  constructor
  · intro hpar1 hi hl
    have hpar0 : ¬ imm % 2 = 0 := by omega
    rw [hN8 imm hpar1] at hi
    unfold x86StrElem
    rw [hN8 imm hpar1]
    have hnot : ¬ i ≥ 8 := by omega
    rw [ite_eq_right hnot, ite_eq_right hpar0]
    have hl' : ¬ v.length ≤ 8 := by omega
    rw [ite_eq_right hl']
  constructor
  · decide
  constructor
  · decide
  · decide

/-- `x86half_str_nullpos` search (returns `none` for source `-1`). -/
def x86StrNullPosFrom (v : List Nat) (imm : Nat) : Nat → Nat → Option Nat
  | _, 0 => none
  | i, k + 1 =>
      if x86StrElem v i imm = 0 then some i
      else x86StrNullPosFrom v imm (i + 1) k

def x86StrNullPos (v : List Nat) (imm : Nat) : Option Nat :=
  x86StrNullPosFrom v imm 0 (x86StrN imm)

theorem x86StrNullpos_laws (v : List Nat) (imm : Nat) :
    (∀ r, x86StrNullPos v imm = some r →
      r < x86StrN imm ∧ x86StrElem v r imm = 0 ∧
      ∀ j, j < r → x86StrElem v j imm ≠ 0) ∧
    (x86StrNullPos v imm = none →
      ∀ j, j < x86StrN imm → x86StrElem v j imm ≠ 0) := by
  have hSpec : ∀ (k i : Nat),
      (∀ r, x86StrNullPosFrom v imm i k = some r →
        i ≤ r ∧ r < i + k ∧ x86StrElem v r imm = 0 ∧
        ∀ j, i ≤ j → j < r → x86StrElem v j imm ≠ 0) ∧
      (x86StrNullPosFrom v imm i k = none →
        ∀ j, i ≤ j → j < i + k → x86StrElem v j imm ≠ 0) := by
    intro k
    induction k with
    | zero =>
        intro i
        constructor
        · intro r hr
          unfold x86StrNullPosFrom at hr
          cases hr
        · intro _ j hj1 hj2
          omega
    | succ m ih =>
        intro i
        unfold x86StrNullPosFrom
        by_cases h : x86StrElem v i imm = 0
        · rw [ite_eq_left h]
          constructor
          · intro r hr
            simp only [Option.some.injEq] at hr
            subst hr
            refine ⟨by omega, by omega, h, ?_⟩
            intro j hj1 hj2
            omega
          · intro hn
            cases hn
        · rw [ite_eq_right h]
          constructor
          · intro r hr
            obtain ⟨h1, h2, h3, h4⟩ := (ih (i + 1)).1 r hr
            refine ⟨by omega, by omega, h3, ?_⟩
            intro j hj1 hj2
            by_cases hji : j = i
            · subst j; exact h
            · exact h4 j (by omega) hj2
          · intro hn j hj1 hj2
            by_cases hji : j = i
            · subst j; exact h
            · exact (ih (i + 1)).2 hn j (by omega) (by omega)
  have h0 := hSpec (x86StrN imm) 0
  unfold x86StrNullPos
  constructor
  · intro r hr
    obtain ⟨_, hlt, he, hprev⟩ := h0.1 r hr
    exact ⟨by omega, he, fun j hj => hprev j (by omega) hj⟩
  · intro hn j hj
    have hj' : j < 0 + x86StrN imm := by omega
    exact h0.2 hn j (by omega) hj' 

/-- `x86half_str_null_flag` (nonnegative `la`). -/
def x86StrNullFlag (v : List Nat) (imm : Nat) (la : Nat) (explicit : Bool) : Nat :=
  if explicit then (if la < x86StrN imm then 1 else 0)
  else
    match x86StrNullPos v imm with
    | some _ => 1
    | none => 0

theorem x86StrNullFlag_laws (v : List Nat) (imm : Nat) (la : Nat) :
    x86StrNullFlag v imm la true =
      (if la < x86StrN imm then 1 else 0) ∧
    (x86StrNullFlag v imm la false = 1 ↔
      ∃ r, x86StrNullPos v imm = some r) ∧
    (x86StrNullFlag v imm la false = 0 ↔ x86StrNullPos v imm = none) ∧
    x86StrNullFlag v imm la true < 2 ∧
    x86StrNullFlag v imm la false < 2 := by
  have htrue : x86StrNullFlag v imm la true =
      (if la < x86StrN imm then 1 else 0) := by
    unfold x86StrNullFlag; rfl
  have hfalse : x86StrNullFlag v imm la false =
      (match x86StrNullPos v imm with
       | some _ => 1
       | none => 0) := by
    unfold x86StrNullFlag; rfl
  constructor
  · exact htrue
  constructor
  · constructor
    · intro h1
      by_cases hex : ∃ r, x86StrNullPos v imm = some r
      · exact hex
      · exfalso
        cases h : x86StrNullPos v imm with
        | none =>
            rw [hfalse] at h1
            simp [h] at h1
        | some r =>
            exact hex ⟨r, h⟩
    · intro hex
      obtain ⟨r, hr⟩ := hex
      rw [hfalse]
      rw [hr]
  constructor
  · constructor
    · intro h0
      cases h : x86StrNullPos v imm with
      | none => rfl
      | some r =>
          rw [hfalse] at h0
          rw [h] at h0
          simp at h0
    · intro hn
      rw [hfalse]
      rw [hn]
  constructor
  · rw [htrue]
    by_cases h : la < x86StrN imm
    · rw [ite_eq_left h]; decide
    · rw [ite_eq_right h]; decide
  · rw [hfalse]
    cases x86StrNullPos v imm with
    | none => simp
    | some r => simp


/-- `x86half_absdiff_i`. -/
def x86AbsDiff (a b : Nat) : Nat :=
  if a ≥ b then a - b else b - a

/-- Flattened `t` entry of `x86half_dbsad_vec` (built from `b` and `imm`). -/
def dbsadTAt (b : List Nat) (imm idx : Nat) : Nat :=
  let l := idx / 16
  let pos := idx % 16
  let block := pos / 4
  let jj := pos % 4
  let sel := (imm / 2 ^ (2 * block)) % 4
  x86ByteAt b (l * 16 + sel * 4 + jj)

/-- Four-byte absolute-difference sum used by `x86half_dbsad_vec`. -/
def x86DbsadSum (a b : List Nat) (imm astart bstart : Nat) : Nat :=
  x86AbsDiff (x86ByteAt a astart) (dbsadTAt b imm bstart) +
  x86AbsDiff (x86ByteAt a (astart + 1)) (dbsadTAt b imm (bstart + 1)) +
  x86AbsDiff (x86ByteAt a (astart + 2)) (dbsadTAt b imm (bstart + 2)) +
  x86AbsDiff (x86ByteAt a (astart + 3)) (dbsadTAt b imm (bstart + 3))

/-- Single output word of `x86half_dbsad_vec`. -/
def x86DbsadOut (a b : List Nat) (_nbytes imm i : Nat) : Nat :=
  let quad := i / 4
  let w := i % 4
  let astart := 8 * quad + 4 * (w / 2)
  let bstart := 8 * quad + w
  x86DbsadSum a b imm astart bstart % 65536

/-- `x86half_dbsad_vec(a, b, nbytes, imm)`. -/
def x86DbsadVec (a b : List Nat) (nbytes imm : Nat) : List Nat :=
  (List.range (nbytes / 2)).map (fun i => x86DbsadOut a b nbytes imm i)

theorem x86Dbsad_laws (a b : List Nat) (nbytes imm i : Nat) :
    (x86DbsadVec a b nbytes imm).length = nbytes / 2 ∧
    (i < nbytes / 2 →
      (x86DbsadVec a b nbytes imm)[i]? =
        some (x86DbsadOut a b nbytes imm i)) ∧
    x86DbsadOut a b nbytes imm i < 65536 ∧
    (∀ z ∈ x86DbsadVec a b nbytes imm, z < 65536) ∧
    x86DbsadVec a b 0 imm = [] := by
  have hbyte : ∀ (v : List Nat) (j : Nat), x86ByteAt v j < 256 := by
    intro v j
    unfold x86ByteAt
    by_cases h : j < v.length
    · rw [ite_eq_left h]
      exact Nat.mod_lt _ (by decide)
    · rw [ite_eq_right h]
      decide
  have ht : ∀ j : Nat, dbsadTAt b imm j < 256 := by
    intro j
    unfold dbsadTAt
    dsimp only
    exact hbyte b _
  have habs : ∀ x y : Nat, x < 256 → y < 256 → x86AbsDiff x y < 256 := by
    intro x y hx hy
    unfold x86AbsDiff
    by_cases h : x ≥ y
    · rw [ite_eq_left h]; omega
    · rw [ite_eq_right h]; omega
  have hsum : ∀ astart bstart : Nat,
      x86DbsadSum a b imm astart bstart < 1024 := by
    intro astart bstart
    unfold x86DbsadSum
    have d0 := habs (x86ByteAt a astart) (dbsadTAt b imm bstart)
      (hbyte a astart) (ht bstart)
    have d1 := habs (x86ByteAt a (astart + 1)) (dbsadTAt b imm (bstart + 1))
      (hbyte a (astart + 1)) (ht (bstart + 1))
    have d2 := habs (x86ByteAt a (astart + 2)) (dbsadTAt b imm (bstart + 2))
      (hbyte a (astart + 2)) (ht (bstart + 2))
    have d3 := habs (x86ByteAt a (astart + 3)) (dbsadTAt b imm (bstart + 3))
      (hbyte a (astart + 3)) (ht (bstart + 3))
    omega
  have houtAll : ∀ j : Nat, x86DbsadOut a b nbytes imm j < 65536 := by
    intro j
    unfold x86DbsadOut
    dsimp only
    have hs := hsum (8 * (j / 4) + 4 * (j % 4 / 2)) (8 * (j / 4) + j % 4)
    rw [Nat.mod_eq_of_lt (by omega)]
    omega
  have hlen : (x86DbsadVec a b nbytes imm).length = nbytes / 2 := by
    unfold x86DbsadVec
    rw [List.length_map, List.length_range]
  have hget : ∀ j, j < nbytes / 2 →
      (x86DbsadVec a b nbytes imm)[j]? =
        some (x86DbsadOut a b nbytes imm j) := by
    intro j hj
    unfold x86DbsadVec
    rw [rangeMap_get?, ite_eq_left hj]
  have hmem : ∀ z ∈ x86DbsadVec a b nbytes imm, z < 65536 := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < nbytes / 2
    · have hg := hget j h
      rw [hg] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact houtAll j
    · have hnone : (x86DbsadVec a b nbytes imm)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlen]
        omega
      rw [hnone] at hj
      contradiction
  have hnil : x86DbsadVec a b 0 imm = [] := by
    unfold x86DbsadVec
    rw [Nat.zero_div]
    rfl
  exact ⟨hlen, hget i, houtAll i, hmem, hnil⟩


-- ===========================================================================
-- 4. aarch64.x
-- ===========================================================================

/-- Scalar predicate selector for `aarch64_icmp` (kind 0..4, else ne). -/
def a64IcmpFn (signed : Bool) (kind : Nat) : Nat → Nat → Nat → Nat :=
  if kind = 0 then eCmpeq
  else if kind = 1 then (if signed then eCmpgeS else eCmpgeU)
  else if kind = 2 then (if signed then eCmpgtS else eCmpgtU)
  else if kind = 3 then (if signed then eCmpleS else eCmpleU)
  else if kind = 4 then (if signed then eCmpltS else eCmpltU)
  else eCmpne

/-- `aarch64_icmp(a, b, w, signed, kind)`. -/
def aarch64Icmp (a b : List Nat) (w : Nat) (signed : Bool) (kind : Nat) : List Nat :=
  cmpVec (a64IcmpFn signed kind) a b w

theorem aarch64Icmp_laws (a b : List Nat) (w i : Nat) (signed : Bool) (kind : Nat) :
    cmpVecSpec (a64IcmpFn signed kind) a b w i ∧
    (aarch64Icmp a b w signed kind).length = min a.length b.length ∧
    (i < min a.length b.length →
      (aarch64Icmp a b w signed kind)[i]? =
        some (a64IcmpFn signed kind (a.getD i 0) (b.getD i 0) w)) := by
  have h := archCompareVec_laws a b w i
  rcases h with ⟨hEq, hNe, hLtS, hGtS, hLeS, hGeS, hLtU, hGtU, hLeU, hGeU⟩
  have hspec : cmpVecSpec (a64IcmpFn signed kind) a b w i := by
    unfold a64IcmpFn
    by_cases hk0 : kind = 0
    · rw [ite_eq_left hk0]; exact hEq
    · rw [ite_eq_right hk0]
      by_cases hk1 : kind = 1
      · rw [ite_eq_left hk1]
        cases signed with
        | true => exact hGeS
        | false => exact hGeU
      · rw [ite_eq_right hk1]
        by_cases hk2 : kind = 2
        · rw [ite_eq_left hk2]
          cases signed with
          | true => exact hGtS
          | false => exact hGtU
        · rw [ite_eq_right hk2]
          by_cases hk3 : kind = 3
          · rw [ite_eq_left hk3]
            cases signed with
            | true => exact hLeS
            | false => exact hLeU
          · rw [ite_eq_right hk3]
            by_cases hk4 : kind = 4
            · rw [ite_eq_left hk4]
              cases signed with
              | true => exact hLtS
              | false => exact hLtU
            · rw [ite_eq_right hk4]
              exact hNe
  have hshape := hspec
  unfold cmpVecSpec at hshape
  have hlen : (aarch64Icmp a b w signed kind).length = min a.length b.length := by
    unfold aarch64Icmp
    exact hspec.1
  have hget : i < min a.length b.length →
      (aarch64Icmp a b w signed kind)[i]? =
        some (a64IcmpFn signed kind (a.getD i 0) (b.getD i 0) w) := by
    intro hi
    unfold aarch64Icmp
    exact hspec.2 hi
  exact ⟨hspec, hlen, hget⟩

/-- `aarch64_qabs` on a `w`-bit lane pattern (`w > 0`). -/
def a64QabsLane (x w : Nat) : Nat :=
  let u := uxW x w
  let half := 2 ^ (w - 1)
  if u < half then u
  else if u = half then half - 1
  else 2 ^ w - u

/-- `aarch64_qneg` on a `w`-bit lane pattern (`w > 0`). -/
def a64QnegLane (x w : Nat) : Nat :=
  let u := uxW x w
  if u = 0 then 0 else 2 ^ w - u

theorem aarch64QabsQneg_laws (x w : Nat) :
    a64QabsLane x w < 2 ^ w ∧
    a64QnegLane x w < 2 ^ w ∧
    a64QabsLane (a64QabsLane x w) w = a64QabsLane x w ∧
    a64QnegLane (a64QnegLane x w) w = uxW x w ∧
    a64QabsLane 0 w = 0 ∧
    a64QnegLane 0 w = 0 ∧
    a64QabsLane 128 8 = 127 ∧
    a64QnegLane 128 8 = 128 ∧
    a64QabsLane 255 8 = 1 ∧
    a64QnegLane 1 8 = 255 := by
  have hle : 2 ^ (w - 1) ≤ 2 ^ w :=
    Nat.pow_le_pow_right (by decide) (by omega)
  have hpowpos : 0 < 2 ^ (w - 1) := Nat.two_pow_pos _
  have h2w : w ≠ 0 → 2 ^ w = 2 * 2 ^ (w - 1) := by
    intro hw
    have hh : w = (w - 1) + 1 := by omega
    have h1 : 2 ^ w = 2 ^ ((w - 1) + 1) := congrArg (fun k : Nat => 2 ^ k) hh
    calc 2 ^ w = 2 ^ ((w - 1) + 1) := h1
      _ = 2 ^ (w - 1) * 2 := by rw [Nat.pow_succ]
      _ = 2 * 2 ^ (w - 1) := by rw [Nat.mul_comm]
  have hhalfLt : 2 ^ (w - 1) < 2 ^ w ∨ 2 ^ (w - 1) = 2 ^ w := by
    by_cases hw : w = 0
    · subst hw; right; decide
    · left; omega
  have hux := uxW_lt x w
  have hqabsLt : a64QabsLane x w < 2 ^ w := by
    unfold a64QabsLane
    dsimp only
    by_cases h1 : uxW x w < 2 ^ (w - 1)
    · rw [ite_eq_left h1]; exact hux
    · rw [ite_eq_right h1]
      by_cases h2 : uxW x w = 2 ^ (w - 1)
      · rw [ite_eq_left h2]; omega
      · rw [ite_eq_right h2]; omega
  have hqnegLt : a64QnegLane x w < 2 ^ w := by
    unfold a64QnegLane
    dsimp only
    by_cases h1 : uxW x w = 0
    · rw [ite_eq_left h1]; exact Nat.two_pow_pos w
    · rw [ite_eq_right h1]; omega
  have hqabsIn : a64QabsLane x w < 2 ^ (w - 1) := by
    unfold a64QabsLane
    dsimp only
    by_cases h1 : uxW x w < 2 ^ (w - 1)
    · rw [ite_eq_left h1]; exact h1
    · rw [ite_eq_right h1]
      by_cases h2 : uxW x w = 2 ^ (w - 1)
      · rw [ite_eq_left h2]; omega
      · rw [ite_eq_right h2]
        have hw0 : w ≠ 0 := by
          intro hw; subst hw
          have hz0 : uxW x 0 = 0 := by
            unfold uxW
            show x % 1 = 0
            exact Nat.mod_one x
          omega
        have h2w' := h2w hw0
        omega
  have hqabsIdem : a64QabsLane (a64QabsLane x w) w = a64QabsLane x w := by
    have houter : a64QabsLane (a64QabsLane x w) w =
        (let u := uxW (a64QabsLane x w) w
         let half := 2 ^ (w - 1)
         if u < half then u else if u = half then half - 1 else 2 ^ w - u) := rfl
    rw [houter]
    dsimp only
    have hux' : uxW (a64QabsLane x w) w = a64QabsLane x w := by
      unfold uxW
      exact Nat.mod_eq_of_lt hqabsLt
    rw [hux', ite_eq_left hqabsIn]
  have hqnegInv : a64QnegLane (a64QnegLane x w) w = uxW x w := by
    have houter : a64QnegLane (a64QnegLane x w) w =
        (let u := uxW (a64QnegLane x w) w
         if u = 0 then 0 else 2 ^ w - u) := rfl
    rw [houter]
    dsimp only
    by_cases h1 : uxW x w = 0
    · have hq0 : a64QnegLane x w = 0 := by
        unfold a64QnegLane
        dsimp only
        rw [ite_eq_left h1]
      rw [hq0]
      have hz0 : uxW 0 w = 0 := by unfold uxW; exact Nat.zero_mod _
      rw [hz0, ite_eq_left (rfl : (0 : Nat) = 0)]
      exact h1.symm
    · have hqval : a64QnegLane x w = 2 ^ w - uxW x w := by
        unfold a64QnegLane
        dsimp only
        rw [ite_eq_right h1]
      rw [hqval]
      have hqlt : 2 ^ w - uxW x w < 2 ^ w := by omega
      have huxq : uxW (2 ^ w - uxW x w) w = 2 ^ w - uxW x w := by
        unfold uxW
        exact Nat.mod_eq_of_lt hqlt
      rw [huxq]
      have hnot : ¬ 2 ^ w - uxW x w = 0 := by omega
      rw [ite_eq_right hnot]
      omega
  have hqabsZero : a64QabsLane 0 w = 0 := by
    unfold a64QabsLane
    dsimp only
    have hz : uxW 0 w = 0 := by unfold uxW; exact Nat.zero_mod _
    rw [hz]
    rw [ite_eq_left hpowpos]
  have hqnegZero : a64QnegLane 0 w = 0 := by
    unfold a64QnegLane
    dsimp only
    have hz : uxW 0 w = 0 := by unfold uxW; exact Nat.zero_mod _
    rw [hz]
    rw [ite_eq_left (rfl : (0 : Nat) = 0)]
  exact ⟨hqabsLt, hqnegLt, hqabsIdem, hqnegInv, hqabsZero, hqnegZero,
    by decide, by decide, by decide, by decide⟩

/-- `aarch64_vcombine_i(a, b, w)`. -/
def aarch64Vcombine (a b : List Nat) (w : Nat) : List Nat := kConcat a b w

theorem aarch64Vcombine_laws (a b : List Nat) (w i : Nat) :
    (aarch64Vcombine a b w).length = a.length + b.length ∧
    (i < a.length + b.length →
      (aarch64Vcombine a b w)[i]? =
        some (if i < a.length then uxW (a.getD i 0) w
              else uxW (b.getD (i - a.length) 0) w)) ∧
    (∀ z ∈ aarch64Vcombine a b w, z < 2 ^ w) := by
  have h := archConcatHalf_laws a b w i
  rcases h with ⟨h1, h2, h3, h4, h5, h6, h7, h8, h9⟩
  exact ⟨h1, h2, h3⟩


-- ===========================================================================
-- 5. armv.x
-- ===========================================================================

/-- Signed 32-bit saturation clamp used by the ARM DSP scalar helpers. -/
def clampS32 (v : Int) : Int :=
  if v > 2147483647 then 2147483647
  else if v < -2147483648 then -2147483648
  else v

/-- `armv_dsp_qadd(a, b)`. -/
def armvDspQadd (a b : Nat) : Int := clampS32 (sxW a 32 + sxW b 32)

/-- `armv_dsp_qsub(a, b)`. -/
def armvDspQsub (a b : Nat) : Int := clampS32 (sxW a 32 - sxW b 32)

/-- `armv_dsp_qdbl(a)`. -/
def armvDspQdbl (a : Nat) : Int := clampS32 (sxW a 32 + sxW a 32)

theorem armvDspQadd_laws (a b : Nat) :
    -2147483648 ≤ armvDspQadd a b ∧ armvDspQadd a b ≤ 2147483647 ∧
    -2147483648 ≤ armvDspQsub a b ∧ armvDspQsub a b ≤ 2147483647 ∧
    -2147483648 ≤ armvDspQdbl a ∧ armvDspQdbl a ≤ 2147483647 ∧
    armvDspQadd a b = armvDspQadd b a ∧
    armvDspQadd 0 0 = 0 ∧
    armvDspQsub a a = 0 ∧
    armvDspQdbl a = armvDspQadd a a ∧
    (2147483647 < sxW a 32 + sxW b 32 → armvDspQadd a b = 2147483647) ∧
    (sxW a 32 + sxW b 32 < -2147483648 → armvDspQadd a b = -2147483648) ∧
    armvDspQadd 2147483647 1 = 2147483647 ∧
    armvDspQsub 0 1 = -1 ∧
    armvDspQsub 0 2147483648 = 2147483647 ∧
    armvDspQdbl 1073741824 = 2147483647 := by
  have hbound : ∀ v : Int, -2147483648 ≤ clampS32 v ∧ clampS32 v ≤ 2147483647 := by
    intro v
    unfold clampS32
    by_cases h1 : v > 2147483647
    · rw [ite_eq_left h1]
      constructor <;> decide
    · rw [ite_eq_right h1]
      by_cases h2 : v < -2147483648
      · rw [ite_eq_left h2]
        constructor <;> decide
      · rw [ite_eq_right h2]; omega
  have h0 : clampS32 0 = 0 := by unfold clampS32; decide
  have hhigh : ∀ v : Int, 2147483647 < v → clampS32 v = 2147483647 := by
    intro v hv
    unfold clampS32
    rw [ite_eq_left hv]
  have hlow : ∀ v : Int, v < -2147483648 → clampS32 v = -2147483648 := by
    intro v hv
    unfold clampS32
    have hnot : ¬ v > 2147483647 := by omega
    rw [ite_eq_right hnot, ite_eq_left hv]
  constructor
  · exact (hbound (sxW a 32 + sxW b 32)).1
  constructor
  · exact (hbound (sxW a 32 + sxW b 32)).2
  constructor
  · exact (hbound (sxW a 32 - sxW b 32)).1
  constructor
  · exact (hbound (sxW a 32 - sxW b 32)).2
  constructor
  · exact (hbound (sxW a 32 + sxW a 32)).1
  constructor
  · exact (hbound (sxW a 32 + sxW a 32)).2
  constructor
  · unfold armvDspQadd
    have : sxW a 32 + sxW b 32 = sxW b 32 + sxW a 32 := Int.add_comm _ _
    rw [this]
  constructor
  · unfold armvDspQadd
    have ha : sxW 0 32 = 0 := by
      unfold sxW
      rw [ite_eq_right (by decide : ¬ (32 : Nat) = 0)]
      unfold sxVal
      have hpos : (0 : Nat) < 2 ^ (32 - 1) := Nat.two_pow_pos _
      have hz : 0 % 2 ^ 32 = 0 := Nat.zero_mod _
      rw [hz, ite_eq_left hpos]
      rfl
    rw [ha]
    change clampS32 (0 : Int) = 0
    exact h0
  constructor
  · unfold armvDspQsub
    have hz : sxW a 32 - sxW a 32 = 0 := by omega
    rw [hz]
    exact h0
  constructor
  · unfold armvDspQdbl armvDspQadd
    rfl
  constructor
  · intro hgt
    unfold armvDspQadd
    exact hhigh _ hgt
  constructor
  · intro hlt
    unfold armvDspQadd
    exact hlow _ hlt
  constructor
  · decide
  constructor
  · decide
  constructor
  · decide
  · decide

/-- `armv_p128_add(a, b)`: 64-bit lane XOR (`aarch64.veor_i(a, b, 64)`). -/
def armvP128Add (a b : List Nat) : List Nat := kXor a b 64

theorem armvP128Add_laws (a b : List Nat) (i : Nat) :
    (armvP128Add a b).length = min a.length b.length ∧
    (i < min a.length b.length →
      (armvP128Add a b)[i]? = some (eXor (a.getD i 0) (b.getD i 0) 64)) ∧
    (∀ z ∈ armvP128Add a b, z < 2 ^ 64) ∧
    (i < a.length → (armvP128Add a a)[i]? = some 0) := by
  unfold armvP128Add
  have h := archBitwiseVec_laws a b 64 i
  rcases h with ⟨h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13, h14⟩
  have hself : i < a.length → (kXor a a 64)[i]? = some 0 := by
    intro hi
    rw [h14, List.getElem?_map, List.getElem?_eq_getElem hi]
    rfl
  exact ⟨h7, h8, h9, hself⟩


-- ===========================================================================
-- 6. powerpc.x / powerpc64.x
-- ===========================================================================

/-- `powerpc_vec_sel` per-lane selection. -/
def ppcVecSelLane (x y z w : Nat) : Nat :=
  let mask := uxW z w
  (x &&& (mask ^^^ maskW w)) ||| (y &&& mask)

/-- `powerpc_vec_sel(a, b, c)`. -/
def ppcVecSel (a b c : List Nat) (w : Nat) : List Nat :=
  (List.range (min (min a.length b.length) c.length)).map
    (fun i => ppcVecSelLane (a.getD i 0) (b.getD i 0) (c.getD i 0) w)

theorem ppcVecSel_laws (a b c : List Nat) (w i x y : Nat) :
    (ppcVecSel a b c w).length = min (min a.length b.length) c.length ∧
    (i < min (min a.length b.length) c.length →
      (ppcVecSel a b c w)[i]? =
        some (ppcVecSelLane (a.getD i 0) (b.getD i 0) (c.getD i 0) w)) ∧
    (∀ z ∈ ppcVecSel a b c w, z < 2 ^ w) ∧
    ppcVecSelLane x y 0 w = uxW x w ∧
    ppcVecSelLane x y (maskW w) w = uxW y w := by
  have hselLt : ∀ u v z : Nat, ppcVecSelLane u v z w < 2 ^ w := by
    intro u v z
    unfold ppcVecSelLane
    dsimp only
    have hz := uxW_lt z w
    have hm := maskW_lt w
    have hxor : (uxW z w ^^^ maskW w) < 2 ^ w := Nat.xor_lt_two_pow hz hm
    have t1 : (u &&& (uxW z w ^^^ maskW w)) < 2 ^ w :=
      Nat.and_lt_two_pow _ hxor
    have t2 : (v &&& uxW z w) < 2 ^ w := Nat.and_lt_two_pow _ hz
    exact Nat.or_lt_two_pow t1 t2
  have hlen : (ppcVecSel a b c w).length =
      min (min a.length b.length) c.length := by
    unfold ppcVecSel
    rw [List.length_map, List.length_range]
  have hget : ∀ j, j < min (min a.length b.length) c.length →
      (ppcVecSel a b c w)[j]? =
        some (ppcVecSelLane (a.getD j 0) (b.getD j 0) (c.getD j 0) w) := by
    intro j hj
    unfold ppcVecSel
    rw [rangeMap_get?, ite_eq_left hj]
  have hmem : ∀ z ∈ ppcVecSel a b c w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < min (min a.length b.length) c.length
    · have hg := hget j h
      rw [hg] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      exact hselLt _ _ _
    · have hnone : (ppcVecSel a b c w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlen]
        omega
      rw [hnone] at hj
      contradiction
  have hzero : ppcVecSelLane x y 0 w = uxW x w := by
    unfold ppcVecSelLane
    dsimp only
    have hz0 : uxW 0 w = 0 := by unfold uxW; exact Nat.zero_mod _
    rw [hz0, Nat.zero_xor, Nat.and_zero, Nat.or_zero]
    unfold maskW uxW
    rw [Nat.and_two_pow_sub_one_eq_mod]
  have hmask : ppcVecSelLane x y (maskW w) w = uxW y w := by
    unfold ppcVecSelLane
    dsimp only
    have hmux : uxW (maskW w) w = maskW w := by
      unfold uxW; exact Nat.mod_eq_of_lt (maskW_lt w)
    rw [hmux, Nat.xor_self, Nat.and_zero, Nat.zero_or]
    unfold maskW uxW
    rw [Nat.and_two_pow_sub_one_eq_mod]
  exact ⟨hlen, hget i, hmem, hzero, hmask⟩

-- ---- powerpc_vec_sum2s ----------------------------------------------------

/-- Even-lane 32-bit signed sum of the first four `a` lanes. -/
def ppcSum2Even (a : List Nat) : Int :=
  (if 0 < a.length then sxW (a.getD 0 0) 32 else 0) +
  (if 2 < a.length then sxW (a.getD 2 0) 32 else 0)

/-- Odd-lane 32-bit signed sum of the first four `a` lanes. -/
def ppcSum2Odd (a : List Nat) : Int :=
  (if 1 < a.length then sxW (a.getD 1 0) 32 else 0) +
  (if 3 < a.length then sxW (a.getD 3 0) 32 else 0)

def ppcSum2SLo (a b : List Nat) : Nat :=
  satSW (ppcSum2Even a +
    (if 0 < b.length then sxW (b.getD 0 0) 32 else 0)) 32

def ppcSum2SHi (a b : List Nat) : Nat :=
  satSW (ppcSum2Odd a +
    (if 1 < b.length then sxW (b.getD 1 0) 32 else 0)) 32

/-- `powerpc_vec_sum2s` / `powerpc64_vec_sum2s`. -/
def ppcSum2S (a b : List Nat) : List Nat :=
  [ppcSum2SLo a b, ppcSum2SHi a b, 0, 0]

def powerpc64VecSum2S (a b : List Nat) : List Nat := ppcSum2S a b

theorem ppcSum2S_laws (a b : List Nat) :
    (ppcSum2S a b).length = 4 ∧
    (ppcSum2S a b)[0]? = some (ppcSum2SLo a b) ∧
    (ppcSum2S a b)[1]? = some (ppcSum2SHi a b) ∧
    (ppcSum2S a b)[2]? = some 0 ∧
    (ppcSum2S a b)[3]? = some 0 ∧
    (∀ z ∈ ppcSum2S a b, z < 2 ^ 32) ∧
    ppcSum2S [] [] = [0, 0, 0, 0] ∧
    powerpc64VecSum2S a b = ppcSum2S a b := by
  have hLo0 : ppcSum2SLo [] [] = 0 := by
    simp [ppcSum2SLo, ppcSum2Even, satSW_zero]
  have hHi0 : ppcSum2SHi [] [] = 0 := by
    simp [ppcSum2SHi, ppcSum2Odd, satSW_zero]
  constructor
  · unfold ppcSum2S; rfl
  constructor
  · unfold ppcSum2S; rfl
  constructor
  · unfold ppcSum2S; rfl
  constructor
  · unfold ppcSum2S; rfl
  constructor
  · unfold ppcSum2S; rfl
  constructor
  · intro z hz
    unfold ppcSum2S at hz
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hz
    rcases hz with rfl | rfl | rfl | rfl
    · exact satSW_lt _ 32
    · exact satSW_lt _ 32
    · exact Nat.two_pow_pos 32
    · exact Nat.two_pow_pos 32
  constructor
  · unfold ppcSum2S
    rw [hLo0, hHi0]
  · unfold powerpc64VecSum2S
    rfl


-- ===========================================================================
-- 7. s390x.x
-- ===========================================================================

/-- Leading-zero count of the low `w` bits of `x`. -/
def clzBits (x w : Nat) : Nat :=
  match w with
  | 0 => 0
  | w + 1 => if (x / 2 ^ w) % 2 = 1 then 0 else 1 + clzBits x w

/-- Trailing-zero count of the low `w` bits of `x`. -/
def ctzBits (x w : Nat) : Nat :=
  match w with
  | 0 => 0
  | w + 1 => if x % 2 = 1 then 0 else 1 + ctzBits (x / 2) w

/-- `s390x_iunop` op 22 (`vec_cntlz`) per lane. -/
def s390CntlzW (x w : Nat) : Nat := clzBits (uxW x w) w % 2 ^ w

/-- `s390x_iunop` op 23 (`vec_cnttz`) per lane. -/
def s390CnttzW (x w : Nat) : Nat := ctzBits (uxW x w) w % 2 ^ w

def s390CntlzVec (a : List Nat) (w : Nat) : List Nat :=
  a.map (fun x => s390CntlzW x w)

def s390CnttzVec (a : List Nat) (w : Nat) : List Nat :=
  a.map (fun x => s390CnttzW x w)

theorem s390VecCount_laws (a : List Nat) (w i : Nat) :
    (s390CntlzVec a w).length = a.length ∧
    (i < a.length →
      (s390CntlzVec a w)[i]? = some (s390CntlzW (a.getD i 0) w)) ∧
    (∀ z ∈ s390CntlzVec a w, z < 2 ^ w) ∧
    (s390CnttzVec a w).length = a.length ∧
    (i < a.length →
      (s390CnttzVec a w)[i]? = some (s390CnttzW (a.getD i 0) w)) ∧
    (∀ z ∈ s390CnttzVec a w, z < 2 ^ w) ∧
    (∀ x : Nat, clzBits x w ≤ w) ∧
    (∀ x : Nat, ctzBits x w ≤ w) ∧
    clzBits 0 w = w ∧
    ctzBits 0 w = w ∧
    s390CntlzW 0 w = w ∧
    s390CnttzW 0 w = w ∧
    clzBits 1 8 = 7 ∧
    clzBits 128 8 = 0 ∧
    ctzBits 8 8 = 3 ∧
    ctzBits 0 8 = 8 := by
  have hclzleA : ∀ (w x : Nat), clzBits x w ≤ w := by
    intro w
    induction w with
    | zero =>
        intro x
        show clzBits x 0 ≤ 0
        unfold clzBits
        exact Nat.le_refl 0
    | succ m ih =>
        intro x
        unfold clzBits
        by_cases h : (x / 2 ^ m) % 2 = 1
        · rw [ite_eq_left h]; omega
        · rw [ite_eq_right h]
          have hrec := ih x
          omega
  have hctzleA : ∀ (w x : Nat), ctzBits x w ≤ w := by
    intro w
    induction w with
    | zero =>
        intro x
        show ctzBits x 0 ≤ 0
        unfold ctzBits
        exact Nat.le_refl 0
    | succ m ih =>
        intro x
        unfold ctzBits
        by_cases h : x % 2 = 1
        · rw [ite_eq_left h]; omega
        · rw [ite_eq_right h]
          have hrec := ih (x / 2)
          omega
  have hclz0A : ∀ w : Nat, clzBits 0 w = w := by
    intro w
    induction w with
    | zero => rfl
    | succ m ih =>
        unfold clzBits
        have hzdiv : (0 : Nat) / 2 ^ m = 0 := Nat.zero_div _
        have hnot : ¬ ((0 : Nat) / 2 ^ m) % 2 = 1 := by
          rw [hzdiv]
          decide
        rw [ite_eq_right hnot, ih]
        omega
  have hctz0A : ∀ w : Nat, ctzBits 0 w = w := by
    intro w
    induction w with
    | zero => rfl
    | succ m ih =>
        unfold ctzBits
        have hnot : ¬ (0 : Nat) % 2 = 1 := by decide
        have hzdiv : (0 : Nat) / 2 = 0 := Nat.zero_div _
        rw [ite_eq_right hnot, hzdiv, ih]
        omega
  have hltpowA : ∀ w : Nat, w < 2 ^ w := by
    intro w
    induction w with
    | zero => decide
    | succ m ih =>
        rw [Nat.pow_succ]
        have hpos : 0 < 2 ^ m := Nat.two_pow_pos m
        omega
  have hclzle := hclzleA w
  have hctzle := hctzleA w
  have hclz0 := hclz0A w
  have hctz0 := hctz0A w
  have hltpow := hltpowA w
  have hclzW0 : s390CntlzW 0 w = w := by
    unfold s390CntlzW
    have hz : uxW 0 w = 0 := by unfold uxW; exact Nat.zero_mod _
    rw [hz, hclz0, Nat.mod_eq_of_lt hltpow]
  have hctzW0 : s390CnttzW 0 w = w := by
    unfold s390CnttzW
    have hz : uxW 0 w = 0 := by unfold uxW; exact Nat.zero_mod _
    rw [hz, hctz0, Nat.mod_eq_of_lt hltpow]
  have hlenz : (s390CntlzVec a w).length = a.length := by
    unfold s390CntlzVec; rw [List.length_map]
  have hgetz : ∀ j, j < a.length →
      (s390CntlzVec a w)[j]? = some (s390CntlzW (a.getD j 0) w) := by
    intro j hj
    unfold s390CntlzVec
    rw [List.getElem?_map, List.getElem?_eq_getElem hj]
    simp only [Option.map_some]
    have hgd : a.getD j 0 = a[j] := by
      rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj]
      rfl
    rw [hgd]
  have hmemz : ∀ z ∈ s390CntlzVec a w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < a.length
    · have hg := hgetz j h
      rw [hg] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      unfold s390CntlzW
      exact Nat.mod_lt _ (Nat.two_pow_pos w)
    · have hnone : (s390CntlzVec a w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlenz]
        omega
      rw [hnone] at hj
      contradiction
  have hlent : (s390CnttzVec a w).length = a.length := by
    unfold s390CnttzVec; rw [List.length_map]
  have hgett : ∀ j, j < a.length →
      (s390CnttzVec a w)[j]? = some (s390CnttzW (a.getD j 0) w) := by
    intro j hj
    unfold s390CnttzVec
    rw [List.getElem?_map, List.getElem?_eq_getElem hj]
    simp only [Option.map_some]
    have hgd : a.getD j 0 = a[j] := by
      rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hj]
      rfl
    rw [hgd]
  have hmemt : ∀ z ∈ s390CnttzVec a w, z < 2 ^ w := by
    intro z hz
    rw [List.mem_iff_getElem?] at hz
    obtain ⟨j, hj⟩ := hz
    by_cases h : j < a.length
    · have hg := hgett j h
      rw [hg] at hj
      simp only [Option.some.injEq] at hj
      rw [← hj]
      unfold s390CnttzW
      exact Nat.mod_lt _ (Nat.two_pow_pos w)
    · have hnone : (s390CnttzVec a w)[j]? = none := by
        apply List.getElem?_eq_none
        rw [hlent]
        omega
      rw [hnone] at hj
      contradiction
  exact ⟨hlenz, hgetz i, hmemz, hlent, hgett i, hmemt, hclzle, hctzle,
    hclz0, hctz0, hclzW0, hctzW0, by decide, by decide, by decide, by decide⟩

-- ---- s390x_vec_sum2 / s390x_vec_sum4 --------------------------------------

def s390Sum2Lane (a b : List Nat) (i : Nat) : Nat :=
  a.getD i 0 + a.getD (i + 1) 0 + b.getD i 0 + b.getD (i + 1) 0

def s390Sum2 (a b : List Nat) : List Nat :=
  (List.range (min a.length b.length - 1)).map (fun i => s390Sum2Lane a b i)

def s390Sum4Lane (a b : List Nat) (i : Nat) : Nat :=
  a.getD i 0 + a.getD (i + 1) 0 + a.getD (i + 2) 0 + a.getD (i + 3) 0 +
  b.getD i 0 + b.getD (i + 1) 0 + b.getD (i + 2) 0 + b.getD (i + 3) 0

def s390Sum4 (a b : List Nat) : List Nat :=
  (List.range (min a.length b.length / 4)).map
    (fun k => s390Sum4Lane a b (4 * k))

theorem s390VecSum_laws (a b : List Nat) (i : Nat) :
    (s390Sum2 a b).length = min a.length b.length - 1 ∧
    (i < min a.length b.length - 1 →
      (s390Sum2 a b)[i]? = some (s390Sum2Lane a b i)) ∧
    (s390Sum4 a b).length = min a.length b.length / 4 ∧
    (i < min a.length b.length / 4 →
      (s390Sum4 a b)[i]? = some (s390Sum4Lane a b (4 * i))) ∧
    s390Sum2 [1, 2, 3] [10, 20, 30] = [33, 55] ∧
    s390Sum4 [1, 2, 3, 4, 5] [10, 20, 30, 40, 50] = [110] := by
  have hlen2 : (s390Sum2 a b).length = min a.length b.length - 1 := by
    unfold s390Sum2
    rw [List.length_map, List.length_range]
  have hget2 : i < min a.length b.length - 1 →
      (s390Sum2 a b)[i]? = some (s390Sum2Lane a b i) := by
    intro hi
    unfold s390Sum2
    rw [rangeMap_get?, ite_eq_left hi]
  have hlen4 : (s390Sum4 a b).length = min a.length b.length / 4 := by
    unfold s390Sum4
    rw [List.length_map, List.length_range]
  have hget4 : i < min a.length b.length / 4 →
      (s390Sum4 a b)[i]? = some (s390Sum4Lane a b (4 * i)) := by
    intro hi
    unfold s390Sum4
    rw [rangeMap_get?, ite_eq_left hi]
  exact ⟨hlen2, hget2, hlen4, hget4, by decide, by decide⟩


-- ===========================================================================
-- 8. riscv32.x / riscv64.x — carry-less multiply family
-- ===========================================================================

/-- 64-bit unsigned shift-left model (`arch_ushl(v, s, 64)`). -/
def ushl64M (v s : Nat) : Nat :=
  if s ≥ 64 then 0 else (v % 2 ^ 64 * 2 ^ s) % 2 ^ 64

/-- 64-bit unsigned shift-right model (`arch_ushr(v, s, 64)`). -/
def ushr64M (v s : Nat) : Nat :=
  if s ≥ 64 then 0 else (v % 2 ^ 64) / 2 ^ s

/-- Carry-less multiply accumulation loop with a shift selector `shift`. -/
def clmulLoop (shift : Nat → Nat) (b : Nat) : Nat → Nat
  | 0 => 0
  | i + 1 =>
      clmulLoop shift b i ^^^
        (if (ushr64M b i) % 2 = 1 then shift i else 0)

def rvClmul (a b : Nat) : Nat :=
  clmulLoop (fun i => ushl64M a i) b 64

def rvClmulH (a b : Nat) : Nat :=
  clmulLoop (fun i => ushr64M a (64 - i)) b 64

def rvClmulR (a b : Nat) : Nat :=
  clmulLoop (fun i => ushr64M a (63 - i)) b 64

theorem rvClmul_laws (a b : Nat) :
    rvClmul a b < 2 ^ 64 ∧
    rvClmulH a b < 2 ^ 64 ∧
    rvClmulR a b < 2 ^ 64 ∧
    rvClmul 0 b = 0 ∧
    rvClmulH 0 b = 0 ∧
    rvClmulR 0 b = 0 ∧
    rvClmul a 0 = 0 ∧
    rvClmulH a 0 = 0 ∧
    rvClmulR a 0 = 0 ∧
    rvClmul 3 3 = 5 ∧
    rvClmul 2 3 = 6 := by
  have hshl : ∀ v s : Nat, ushl64M v s < 2 ^ 64 := by
    intro v s
    unfold ushl64M
    by_cases h : s ≥ 64
    · rw [ite_eq_left h]; exact Nat.two_pow_pos 64
    · rw [ite_eq_right h]; exact Nat.mod_lt _ (Nat.two_pow_pos 64)
  have hshr : ∀ v s : Nat, ushr64M v s < 2 ^ 64 := by
    intro v s
    unfold ushr64M
    by_cases h : s ≥ 64
    · rw [ite_eq_left h]; exact Nat.two_pow_pos 64
    · rw [ite_eq_right h]
      have hv := Nat.mod_lt v (Nat.two_pow_pos 64)
      have hle := Nat.div_le_self (v % 2 ^ 64) (2 ^ s)
      omega
  have hloop : ∀ (shift : Nat → Nat) (b n : Nat),
      (∀ i, shift i < 2 ^ 64) → clmulLoop shift b n < 2 ^ 64 := by
    intro shift b n
    induction n with
    | zero =>
        intro _
        show (0 : Nat) < 2 ^ 64
        exact Nat.two_pow_pos 64
    | succ m ih =>
        intro hs
        change (clmulLoop shift b m ^^^
          (if (ushr64M b m) % 2 = 1 then shift m else 0)) < 2 ^ 64
        apply Nat.xor_lt_two_pow
        · exact ih hs
        · by_cases h : (ushr64M b m) % 2 = 1
          · rw [ite_eq_left h]; exact hs m
          · rw [ite_eq_right h]; exact Nat.two_pow_pos 64
  have hshrz : ∀ s : Nat, ushr64M 0 s = 0 := by
    intro s
    unfold ushr64M
    by_cases h : s ≥ 64
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]
      have hz : (0 : Nat) % 2 ^ 64 = 0 := Nat.zero_mod _
      rw [hz, Nat.zero_div]
  have hshlz : ∀ s : Nat, ushl64M 0 s = 0 := by
    intro s
    unfold ushl64M
    by_cases h : s ≥ 64
    · rw [ite_eq_left h]
    · rw [ite_eq_right h]
      have hz : (0 : Nat) % 2 ^ 64 = 0 := Nat.zero_mod _
      rw [hz, Nat.zero_mul, Nat.zero_mod]
  have hloopb0 : ∀ (shift : Nat → Nat) (n : Nat), clmulLoop shift 0 n = 0 := by
    intro shift n
    induction n with
    | zero => rfl
    | succ m ih =>
        change (clmulLoop shift 0 m ^^^
          (if (ushr64M 0 m) % 2 = 1 then shift m else 0)) = 0
        rw [hshrz m]
        have hnot : ¬ (0 : Nat) % 2 = 1 := by decide
        rw [ite_eq_right hnot, ih, Nat.xor_zero]
  have hloops0 : ∀ (shift : Nat → Nat) (b n : Nat),
      (∀ i, shift i = 0) → clmulLoop shift b n = 0 := by
    intro shift b n
    induction n with
    | zero => intro _; rfl
    | succ m ih =>
        intro hs
        change (clmulLoop shift b m ^^^
          (if (ushr64M b m) % 2 = 1 then shift m else 0)) = 0
        have hsm : shift m = 0 := hs m
        rw [hsm]
        by_cases h : (ushr64M b m) % 2 = 1
        · rw [ite_eq_left h, Nat.xor_zero]; exact ih hs
        · rw [ite_eq_right h, Nat.xor_zero]; exact ih hs
  have hA : rvClmul a b < 2 ^ 64 := hloop (fun i => ushl64M a i) b 64
    (fun i => hshl a i)
  have hH : rvClmulH a b < 2 ^ 64 := hloop (fun i => ushr64M a (64 - i)) b 64
    (fun i => hshr a (64 - i))
  have hR : rvClmulR a b < 2 ^ 64 := hloop (fun i => ushr64M a (63 - i)) b 64
    (fun i => hshr a (63 - i))
  exact ⟨hA, hH, hR,
    hloops0 (fun i => ushl64M 0 i) b 64 (fun i => hshlz i),
    hloops0 (fun i => ushr64M 0 (64 - i)) b 64 (fun i => hshrz (64 - i)),
    hloops0 (fun i => ushr64M 0 (63 - i)) b 64 (fun i => hshrz (63 - i)),
    hloopb0 (fun i => ushl64M a i) 64,
    hloopb0 (fun i => ushr64M a (64 - i)) 64,
    hloopb0 (fun i => ushr64M a (63 - i)) 64,
    by decide, by decide⟩

def riscv32Clmul (a b : Nat) : Nat := rvClmul a b
def riscv32ClmulH (a b : Nat) : Nat := rvClmulH a b
def riscv32ClmulR (a b : Nat) : Nat := rvClmulR a b
def riscv64Clmul (a b : Nat) : Nat := rvClmul a b
def riscv64ClmulH (a b : Nat) : Nat := rvClmulH a b
def riscv64ClmulR (a b : Nat) : Nat := rvClmulR a b

theorem rv32rv64Clmul_laws (a b : Nat) :
    riscv32Clmul a b = riscv64Clmul a b ∧
    riscv32ClmulH a b = riscv64ClmulH a b ∧
    riscv32ClmulR a b = riscv64ClmulR a b ∧
    riscv32Clmul a b < 2 ^ 64 ∧
    riscv32ClmulH a b < 2 ^ 64 ∧
    riscv32ClmulR a b < 2 ^ 64 := by
  have h := rvClmul_laws a b
  rcases h with ⟨h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11⟩
  exact ⟨rfl, rfl, rfl, h1, h2, h3⟩


-- ===========================================================================
-- 9. hexagonv.x
-- ===========================================================================

/-- Leading-ones count of the low `w` bits of `x`. -/
def onesPrefix (x w : Nat) : Nat :=
  match w with
  | 0 => 0
  | w + 1 => if (x / 2 ^ w) % 2 = 1 then 1 + onesPrefix x w else 0

/-- Trailing-ones count of the low `w` bits of `x`. -/
def ctoBits (x w : Nat) : Nat :=
  match w with
  | 0 => 0
  | w + 1 => if x % 2 = 1 then 1 + ctoBits (x / 2) w else 0

def hxClz (v w : Nat) : Nat := clzBits (uxW v w) w
def hxClo (v w : Nat) : Nat := onesPrefix (uxW v w) w
def hxCtz (v w : Nat) : Nat := ctzBits (uxW v w) w
def hxCto (v w : Nat) : Nat := ctoBits (uxW v w) w

def hxClb (v w : Nat) : Nat :=
  let x := uxW v w
  if w = 0 then 0
  else if (x / 2 ^ (w - 1)) % 2 = 1 then onesPrefix x w
  else clzBits x w

def hxNormamt (v w : Nat) : Nat := hxClb v w

theorem hxBitScan_laws (w : Nat) :
    (∀ v : Nat, hxClz v w ≤ w) ∧
    (∀ v : Nat, hxClo v w ≤ w) ∧
    (∀ v : Nat, hxCtz v w ≤ w) ∧
    (∀ v : Nat, hxCto v w ≤ w) ∧
    (∀ v : Nat, hxClb v w ≤ w) ∧
    hxClz 0 w = w ∧
    hxCtz 0 w = w ∧
    hxClo 0 w = 0 ∧
    hxCto 0 w = 0 ∧
    hxClb 0 w = w ∧
    hxNormamt 0 w = w ∧
    hxClz 1 8 = 7 ∧
    hxClz 128 8 = 0 ∧
    hxCtz 8 8 = 3 ∧
    hxCto 15 8 = 4 ∧
    hxClo 128 8 = 1 ∧
    hxClo 255 8 = 8 ∧
    hxClb 240 8 = 4 ∧
    hxClb 128 8 = 1 ∧
    hxClb 0 8 = 8 := by
  have hpowpos : ∀ w : Nat, 0 < 2 ^ w := fun w => Nat.two_pow_pos w
  have hclzleA : ∀ (w x : Nat), clzBits x w ≤ w := by
    intro w
    induction w with
    | zero => intro x; unfold clzBits; exact Nat.le_refl 0
    | succ m ih =>
        intro x
        unfold clzBits
        by_cases h : (x / 2 ^ m) % 2 = 1
        · rw [ite_eq_left h]; omega
        · rw [ite_eq_right h]; have := ih x; omega
  have hctzleA : ∀ (w x : Nat), ctzBits x w ≤ w := by
    intro w
    induction w with
    | zero => intro x; unfold ctzBits; exact Nat.le_refl 0
    | succ m ih =>
        intro x
        unfold ctzBits
        by_cases h : x % 2 = 1
        · rw [ite_eq_left h]; omega
        · rw [ite_eq_right h]; have := ih (x / 2); omega
  have honesleA : ∀ (w x : Nat), onesPrefix x w ≤ w := by
    intro w
    induction w with
    | zero => intro x; unfold onesPrefix; exact Nat.le_refl 0
    | succ m ih =>
        intro x
        unfold onesPrefix
        by_cases h : (x / 2 ^ m) % 2 = 1
        · rw [ite_eq_left h]; have := ih x; omega
        · rw [ite_eq_right h]; omega
  have hctoleA : ∀ (w x : Nat), ctoBits x w ≤ w := by
    intro w
    induction w with
    | zero => intro x; unfold ctoBits; exact Nat.le_refl 0
    | succ m ih =>
        intro x
        unfold ctoBits
        by_cases h : x % 2 = 1
        · rw [ite_eq_left h]; have := ih (x / 2); omega
        · rw [ite_eq_right h]; omega
  have hclz0A : ∀ w : Nat, clzBits 0 w = w := by
    intro w
    induction w with
    | zero => rfl
    | succ m ih =>
        unfold clzBits
        have hzdiv : (0 : Nat) / 2 ^ m = 0 := Nat.zero_div _
        have hnot : ¬ ((0 : Nat) / 2 ^ m) % 2 = 1 := by
          rw [hzdiv]; decide
        rw [ite_eq_right hnot, ih]; omega
  have hctz0A : ∀ w : Nat, ctzBits 0 w = w := by
    intro w
    induction w with
    | zero => rfl
    | succ m ih =>
        unfold ctzBits
        have hnot : ¬ (0 : Nat) % 2 = 1 := by decide
        have hzdiv : (0 : Nat) / 2 = 0 := Nat.zero_div _
        rw [ite_eq_right hnot, hzdiv, ih]; omega
  have hones0A : ∀ w : Nat, onesPrefix 0 w = 0 := by
    intro w
    induction w with
    | zero => rfl
    | succ m ih =>
        unfold onesPrefix
        have hzdiv : (0 : Nat) / 2 ^ m = 0 := Nat.zero_div _
        have hnot : ¬ ((0 : Nat) / 2 ^ m) % 2 = 1 := by
          rw [hzdiv]; decide
        rw [ite_eq_right hnot]
  have hcto0A : ∀ w : Nat, ctoBits 0 w = 0 := by
    intro w
    induction w with
    | zero => rfl
    | succ m ih =>
        unfold ctoBits
        have hnot : ¬ (0 : Nat) % 2 = 1 := by decide
        rw [ite_eq_right hnot]
  have hclzle : ∀ v : Nat, hxClz v w ≤ w := fun v => hclzleA w (uxW v w)
  have hctzle : ∀ v : Nat, hxCtz v w ≤ w := fun v => hctzleA w (uxW v w)
  have hclole : ∀ v : Nat, hxClo v w ≤ w := fun v => honesleA w (uxW v w)
  have hctole : ∀ v : Nat, hxCto v w ≤ w := fun v => hctoleA w (uxW v w)
  have hclble : ∀ v : Nat, hxClb v w ≤ w := by
    intro v
    unfold hxClb
    dsimp only
    by_cases hw : w = 0
    · rw [ite_eq_left hw]; omega
    · rw [ite_eq_right hw]
      by_cases htop : (uxW v w / 2 ^ (w - 1)) % 2 = 1
      · rw [ite_eq_left htop]; exact honesleA w (uxW v w)
      · rw [ite_eq_right htop]; exact hclzleA w (uxW v w)
  have hz0 : uxW 0 w = 0 := by unfold uxW; exact Nat.zero_mod _
  have hclb0 : hxClb 0 w = w := by
    unfold hxClb
    dsimp only
    rw [hz0]
    by_cases hw : w = 0
    · rw [ite_eq_left hw]; omega
    · rw [ite_eq_right hw]
      have hnot : ¬ ((0 : Nat) / 2 ^ (w - 1)) % 2 = 1 := by
        rw [Nat.zero_div]; decide
      rw [ite_eq_right hnot]
      exact hclz0A w
  have hclz0 : hxClz 0 w = w := by
    unfold hxClz; rw [hz0]; exact hclz0A w
  have hctz0 : hxCtz 0 w = w := by
    unfold hxCtz; rw [hz0]; exact hctz0A w
  have hclo0 : hxClo 0 w = 0 := by
    unfold hxClo; rw [hz0]; exact hones0A w
  have hcto0 : hxCto 0 w = 0 := by
    unfold hxCto; rw [hz0]; exact hcto0A w
  exact ⟨hclzle, hclole, hctzle, hctole, hclble,
    hclz0, hctz0, hclo0, hcto0, hclb0, hclb0,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide⟩

/-- `hexagonv_clip_signed(a, n)` (signed 32-bit input). -/
def hxClipSigned (a n : Nat) : Int :=
  if n = 0 then 0
  else if 32 ≤ n then sxW a 32
  else ((satSW (sxW a 32) n : Nat) : Int)

theorem hxClipSigned_laws (a : Nat) :
    hxClipSigned a 0 = 0 ∧
    (∀ n : Nat, 32 ≤ n → hxClipSigned a n = sxW a 32) ∧
    (∀ n : Nat, 0 < n → n < 32 →
      0 ≤ hxClipSigned a n ∧ hxClipSigned a n < ((2 ^ n : Nat) : Int)) ∧
    (∀ n : Nat, -2147483648 ≤ hxClipSigned a n ∧
      hxClipSigned a n ≤ 2147483647) ∧
    hxClipSigned 4294967295 8 = 255 ∧
    hxClipSigned 255 8 = 127 ∧
    hxClipSigned 4294967295 32 = -1 ∧
    hxClipSigned 5 0 = 0 := by
  have hneg : -2147483648 ≤ sxW a 32 := by
    unfold sxW
    rw [ite_eq_right (by decide : ¬ (32 : Nat) = 0)]
    unfold sxVal
    by_cases h : a % 2 ^ 32 < 2 ^ (32 - 1)
    · rw [ite_eq_left h]
      have h00 : (0 : Int) ≤ (a % 2 ^ 32 : Int) := by exact_mod_cast Nat.zero_le _
      omega
    · rw [ite_eq_right h]
      have hge : 2 ^ (32 - 1) ≤ a % 2 ^ 32 := Nat.le_of_not_lt h
      have hlt : a % 2 ^ 32 < 2 ^ 32 := Nat.mod_lt _ (Nat.two_pow_pos 32)
      have hgeI : ((2 ^ (32 - 1) : Nat) : Int) ≤ (a % 2 ^ 32 : Int) := by exact_mod_cast hge
      have hltI : (a % 2 ^ 32 : Int) < ((2 ^ 32 : Nat) : Int) := by exact_mod_cast hlt
      have h2 : ((2 ^ 32 : Nat) : Int) = 2 * ((2 ^ (32 - 1) : Nat) : Int) := by decide
      omega
  have hpos : sxW a 32 ≤ 2147483647 := by
    unfold sxW
    rw [ite_eq_right (by decide : ¬ (32 : Nat) = 0)]
    unfold sxVal
    by_cases h : a % 2 ^ 32 < 2 ^ (32 - 1)
    · rw [ite_eq_left h]
      have hle : (a % 2 ^ 32 : Int) ≤ ((2 ^ (32 - 1) - 1 : Nat) : Int) := by
        exact_mod_cast Nat.le_sub_one_of_lt h
      have h2 : ((2 ^ (32 - 1) : Nat) : Int) = 2147483648 := by decide
      have h3 : ((2 ^ (32 - 1) - 1 : Nat) : Int) = 2147483647 := by decide
      omega
    · rw [ite_eq_right h]
      have hlt : a % 2 ^ 32 < 2 ^ 32 := Nat.mod_lt _ (Nat.two_pow_pos 32)
      have hltI : (a % 2 ^ 32 : Int) < ((2 ^ 32 : Nat) : Int) := by exact_mod_cast hlt
      have h2 : ((2 ^ 32 : Nat) : Int) = 4294967296 := by decide
      omega
  constructor
  · unfold hxClipSigned
    rw [ite_eq_left rfl]
  constructor
  · intro n hn
    unfold hxClipSigned
    have h0 : ¬ n = 0 := by omega
    rw [ite_eq_right h0, ite_eq_left hn]
  constructor
  · intro n hn1 hn2
    unfold hxClipSigned
    have h0 : ¬ n = 0 := by omega
    have h32 : ¬ 32 ≤ n := by omega
    rw [ite_eq_right h0, ite_eq_right h32]
    constructor
    · exact Int.natCast_nonneg _
    · have hlt := satSW_lt (sxW a 32) n
      exact_mod_cast hlt
  constructor
  · intro n
    unfold hxClipSigned
    by_cases h0 : n = 0
    · rw [ite_eq_left h0]
      constructor <;> decide
    · rw [ite_eq_right h0]
      by_cases hn : 32 ≤ n
      · rw [ite_eq_left hn]
        exact ⟨hneg, hpos⟩
      · rw [ite_eq_right hn]
        constructor
        · exact Int.natCast_nonneg _
        · have hlt := satSW_lt (sxW a 32) n
          have hle : 2 ^ n ≤ 2 ^ 31 :=
            Nat.pow_le_pow_right (by decide) (by omega)
          have hltI : ((satSW (sxW a 32) n : Nat) : Int) < ((2 ^ n : Nat) : Int) := by
            exact_mod_cast hlt
          have hleI : ((2 ^ n : Nat) : Int) ≤ 2147483648 := by
            have hcastle : ((2 ^ n : Nat) : Int) ≤ ((2 ^ 31 : Nat) : Int) := by
              exact_mod_cast hle
            have h31 : ((2 ^ 31 : Nat) : Int) = 2147483648 := by decide
            omega
          omega
  constructor
  · decide
  constructor
  · decide
  constructor
  · decide
  · decide


-- ===========================================================================
-- 10. amdgpu.x — lane / dispatch wrappers
-- ===========================================================================

def amdgpuWaveReduceUmax (v : Nat) : Nat := uxW v 32
def amdgpuWaveReduceUmin (v : Nat) : Nat := uxW v 32
def amdgpuReadFirstLane32 (v : Nat) : Nat := uxW v 32
def amdgpuReadFirstLane64 (v : Nat) : Nat := v
def amdgpuReadLane64 (v _lane : Nat) : Nat := v
def amdgpuWriteLane64 (v lane dflt : Nat) : Nat :=
  if lane = 0 then v else dflt
def amdgpuDispatchId : Nat := 0
def amdgpuGroupStaticSize : Nat := 0

theorem amdgpuLaneWrapper_laws (v lane dflt : Nat) :
    amdgpuWaveReduceUmax v = uxW v 32 ∧
    amdgpuWaveReduceUmin v = uxW v 32 ∧
    amdgpuReadFirstLane32 v = uxW v 32 ∧
    amdgpuWaveReduceUmax v < 2 ^ 32 ∧
    amdgpuWaveReduceUmin v < 2 ^ 32 ∧
    amdgpuReadFirstLane32 v < 2 ^ 32 ∧
    amdgpuReadFirstLane64 v = v ∧
    amdgpuReadLane64 v lane = v ∧
    amdgpuWriteLane64 v 0 dflt = v ∧
    (lane ≠ 0 → amdgpuWriteLane64 v lane dflt = dflt) ∧
    amdgpuDispatchId = 0 ∧
    amdgpuGroupStaticSize = 0 := by
  have h32 : uxW v 32 < 2 ^ 32 := uxW_lt v 32
  constructor
  · rfl
  constructor
  · rfl
  constructor
  · rfl
  constructor
  · exact h32
  constructor
  · exact h32
  constructor
  · exact h32
  constructor
  · rfl
  constructor
  · rfl
  constructor
  · unfold amdgpuWriteLane64; rw [ite_eq_left rfl]
  constructor
  · intro hne
    unfold amdgpuWriteLane64
    rw [ite_eq_right hne]
  constructor
  · rfl
  · rfl

end XDesign.Stdlib.ArchMoreG
