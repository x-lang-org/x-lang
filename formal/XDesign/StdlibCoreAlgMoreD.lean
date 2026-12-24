/-
  XDesign.Stdlib.CoreAlgMoreD
  ----------------------------
  Additional Lean 4 contract models for pure helpers in the core algorithm
  modules:

  * `stdlib/core/algorithms/sortx.x` — comparator-indexed sorting queries:
    `sortx_arg_min`, `sortx_arg_max`, `sortx_equal_range`, `sortx_asc`,
    `sortx_desc` (`SortxMoreD`);
  * `stdlib/core/algorithms/suffixarray.x` — suffix comparison
    (`suffixarray_compare_suffix`) and pattern comparison
    (`suffixarray_compare_pattern`) (`SuffixArrayMoreD`).

  Earlier ledgers inspected: `StdlibCollections`, `StdlibCoreDataMore`,
  `StdlibCoreTextMoreB`, `StdlibCoreTextMoreC`, `StdlibCoreMathMore`,
  and `StdlibLangDataMore`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`, no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CoreAlgMoreD

def strC (s : String) : List Nat := s.toList.map Char.toNat


namespace SortxMoreD

def gSortxArgMinAux (less : Nat → Nat → Bool) (bestIdx bestVal : Nat) :
    Nat → List Nat → Nat
  | _, [] => bestIdx
  | i, x :: xs =>
      if less x bestVal then gSortxArgMinAux less i x (i + 1) xs
      else gSortxArgMinAux less bestIdx bestVal (i + 1) xs

def gSortxArgMin (less : Nat → Nat → Bool) : List Nat → Option Nat
  | [] => none
  | x :: xs => some (gSortxArgMinAux less 0 x 1 xs)

def gSortxArgMaxAux (less : Nat → Nat → Bool) (bestIdx bestVal : Nat) :
    Nat → List Nat → Nat
  | _, [] => bestIdx
  | i, x :: xs =>
      if less bestVal x then gSortxArgMaxAux less i x (i + 1) xs
      else gSortxArgMaxAux less bestIdx bestVal (i + 1) xs

def gSortxArgMax (less : Nat → Nat → Bool) : List Nat → Option Nat
  | [] => none
  | x :: xs => some (gSortxArgMaxAux less 0 x 1 xs)

def gSortxEqualRangeAux (less : Nat → Nat → Bool) (value : Nat) :
    Option Nat → Nat → Nat → List Nat → Option Nat × Nat
  | start, lastEnd, _, [] => (start, lastEnd)
  | start, lastEnd, i, x :: xs =>
      if (!less x value) && (!less value x) then
        let start' := match start with
          | none => some i
          | some s => some s
        gSortxEqualRangeAux less value start' (i + 1) (i + 1) xs
      else gSortxEqualRangeAux less value start lastEnd (i + 1) xs

def gSortxEqualRange (less : Nat → Nat → Bool) (value : Nat) (items : List Nat) : Nat × Nat :=
  let p := gSortxEqualRangeAux less value none 0 0 items
  match p.1 with
  | none => (0, 0)
  | some s => (s, p.2)

def gSortxAsc (a b : Nat) : Bool := decide (a < b)
def gSortxDesc (a b : Nat) : Bool := decide (b < a)

theorem sortx_arg_min_aux_index (less : Nat → Nat → Bool) (bestIdx bestVal i : Nat)
    (xs : List Nat) (h : bestIdx < i) :
    gSortxArgMinAux less bestIdx bestVal i xs < i + xs.length := by
  induction xs generalizing bestIdx bestVal i with
  | nil => simp [gSortxArgMinAux]; omega
  | cons x xs ih =>
      unfold gSortxArgMinAux
      by_cases hc : less x bestVal = true
      · simp [hc]
        have := ih i x (i + 1) (by omega)
        omega
      · simp [hc]
        have := ih bestIdx bestVal (i + 1) (by omega)
        omega

theorem sortx_arg_max_aux_index (less : Nat → Nat → Bool) (bestIdx bestVal i : Nat)
    (xs : List Nat) (h : bestIdx < i) :
    gSortxArgMaxAux less bestIdx bestVal i xs < i + xs.length := by
  induction xs generalizing bestIdx bestVal i with
  | nil => simp [gSortxArgMaxAux]; omega
  | cons x xs ih =>
      unfold gSortxArgMaxAux
      by_cases hc : less bestVal x = true
      · simp [hc]
        have := ih i x (i + 1) (by omega)
        omega
      · simp [hc]
        have := ih bestIdx bestVal (i + 1) (by omega)
        omega

theorem sortx_arg_min_none_iff (less : Nat → Nat → Bool) (items : List Nat) :
    gSortxArgMin less items = none ↔ items = [] := by
  cases items <;> simp [gSortxArgMin]

theorem sortx_arg_max_none_iff (less : Nat → Nat → Bool) (items : List Nat) :
    gSortxArgMax less items = none ↔ items = [] := by
  cases items <;> simp [gSortxArgMax]

theorem sortx_arg_min_some_lt (less : Nat → Nat → Bool) (items : List Nat) (i : Nat)
    (h : gSortxArgMin less items = some i) : i < items.length := by
  cases items with
  | nil => simp [gSortxArgMin] at h
  | cons x xs =>
      simp [gSortxArgMin] at h
      subst h
      have := sortx_arg_min_aux_index less 0 x 1 xs (by omega)
      simp only [List.length_cons]
      omega

theorem sortx_arg_max_some_lt (less : Nat → Nat → Bool) (items : List Nat) (i : Nat)
    (h : gSortxArgMax less items = some i) : i < items.length := by
  cases items with
  | nil => simp [gSortxArgMax] at h
  | cons x xs =>
      simp [gSortxArgMax] at h
      subst h
      have := sortx_arg_max_aux_index less 0 x 1 xs (by omega)
      simp only [List.length_cons]
      omega

theorem sortx_arg_min_examples :
    gSortxArgMin gSortxAsc [] = none ∧
    gSortxArgMin gSortxAsc [5] = some 0 ∧
    gSortxArgMin gSortxAsc [3, 1, 2] = some 1 ∧
    gSortxArgMin gSortxAsc [1, 1, 2] = some 0 ∧
    gSortxArgMin gSortxAsc [4, 3, 2, 1] = some 3 ∧
    gSortxArgMin gSortxAsc [1, 2, 3, 4] = some 0 ∧
    gSortxArgMin gSortxDesc [3, 1, 2] = some 0 ∧
    gSortxArgMin gSortxDesc [1, 3, 2] = some 1 := by decide

theorem sortx_arg_max_examples :
    gSortxArgMax gSortxAsc [] = none ∧
    gSortxArgMax gSortxAsc [5] = some 0 ∧
    gSortxArgMax gSortxAsc [3, 1, 2] = some 0 ∧
    gSortxArgMax gSortxAsc [1, 2, 3, 4] = some 3 ∧
    gSortxArgMax gSortxAsc [1, 3, 3, 2] = some 1 ∧
    gSortxArgMax gSortxDesc [3, 1, 2] = some 1 ∧
    gSortxArgMax gSortxDesc [3, 1, 4] = some 1 := by decide

theorem sortx_equal_range_aux_end_le (less : Nat → Nat → Bool) (value : Nat)
    (start : Option Nat) (lastEnd i : Nat) (xs : List Nat) (h : lastEnd ≤ i) :
    (gSortxEqualRangeAux less value start lastEnd i xs).2 ≤ i + xs.length := by
  induction xs generalizing start lastEnd i with
  | nil => simp [gSortxEqualRangeAux]; omega
  | cons x xs ih =>
      unfold gSortxEqualRangeAux
      by_cases hc : ((!less x value) && (!less value x)) = true
      · simp [hc]
        have := ih (match start with | none => some i | some s => some s) (i + 1) (i + 1) (by omega)
        omega
      · simp [hc]
        have := ih start lastEnd (i + 1) (by omega)
        omega

theorem sortx_equal_range_end_le (less : Nat → Nat → Bool) (value : Nat)
    (items : List Nat) : (gSortxEqualRange less value items).2 ≤ items.length := by
  unfold gSortxEqualRange
  have hle := sortx_equal_range_aux_end_le less value none 0 0 items (Nat.le_refl 0)
  cases hp : gSortxEqualRangeAux less value none 0 0 items with
  | mk start lastEnd =>
      rw [hp] at hle
      simp only [hp]
      cases start with
      | none => simp
      | some s =>
          dsimp only
          omega

theorem sortx_equal_range_examples :
    gSortxEqualRange gSortxAsc 2 [] = (0, 0) ∧
    gSortxEqualRange gSortxAsc 2 [1, 2, 2, 2, 3] = (1, 4) ∧
    gSortxEqualRange gSortxAsc 2 [2, 2, 1] = (0, 2) ∧
    gSortxEqualRange gSortxAsc 9 [1, 2, 2, 3] = (0, 0) ∧
    gSortxEqualRange gSortxAsc 3 [1, 2, 3] = (2, 3) ∧
    gSortxEqualRange gSortxDesc 2 [2, 2, 1] = (0, 2) ∧
    gSortxEqualRange gSortxDesc 1 [2, 1, 1, 3] = (1, 3) := by decide

theorem sortx_asc_contract (a b : Nat) :
    gSortxAsc a b = true ↔ a < b := by
  simp [gSortxAsc]

theorem sortx_desc_contract (a b : Nat) :
    gSortxDesc a b = true ↔ b < a := by
  simp [gSortxDesc]

theorem sortx_desc_eq_asc_swap (a b : Nat) :
    gSortxDesc a b = gSortxAsc b a := rfl

theorem sortx_asc_irrefl (a : Nat) : gSortxAsc a a = false := by
  simp [gSortxAsc]

theorem sortx_asc_examples :
    gSortxAsc 1 2 = true ∧ gSortxAsc 2 1 = false ∧ gSortxAsc 2 2 = false ∧
    gSortxDesc 1 2 = false ∧ gSortxDesc 2 1 = true ∧ gSortxDesc 2 2 = false := by decide

end SortxMoreD

namespace SuffixArrayMoreD

def gSuffixCmpAux : List Nat → List Nat → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | x :: xs, y :: ys =>
      if x < y then -1 else if y < x then 1 else gSuffixCmpAux xs ys

def gSuffixCmp (data : List Nat) (a b : Nat) : Int :=
  gSuffixCmpAux (data.drop a) (data.drop b)

def gSuffixCmpPatternAux (ds : List Nat) : List Nat → Int
  | [] => 0
  | y :: ys =>
      match ds with
      | [] => -1
      | x :: xs =>
          if x < y then -1 else if y < x then 1 else gSuffixCmpPatternAux xs ys

def gSuffixCmpPattern (data pattern : List Nat) (pos : Nat) : Int :=
  gSuffixCmpPatternAux (data.drop pos) pattern

theorem suffixarray_cmp_aux_self (l : List Nat) : gSuffixCmpAux l l = 0 := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
      unfold gSuffixCmpAux
      have h1 : ¬ x < x := by omega
      simp [h1, ih]

theorem suffixarray_cmp_self (data : List Nat) (a : Nat) : gSuffixCmp data a a = 0 := by
  unfold gSuffixCmp
  exact suffixarray_cmp_aux_self (data.drop a)

theorem suffixarray_cmp_aux_eq_zero (a b : List Nat) :
    gSuffixCmpAux a b = 0 ↔ a = b := by
  induction a generalizing b with
  | nil => cases b <;> simp [gSuffixCmpAux]
  | cons x xs ih =>
      cases b with
      | nil => simp [gSuffixCmpAux]
      | cons y ys =>
          unfold gSuffixCmpAux
          by_cases hxy : x < y
          · simp [hxy]
            intro h
            omega
          · by_cases hyx : y < x
            · simp [hxy, hyx]
              intro h
              omega
            · have heq : x = y := by omega
              subst heq
              simp [hxy, hyx, ih ys]

theorem suffixarray_cmp_eq_zero_iff (data : List Nat) (a b : Nat) :
    gSuffixCmp data a b = 0 ↔ data.drop a = data.drop b := by
  unfold gSuffixCmp
  exact suffixarray_cmp_aux_eq_zero (data.drop a) (data.drop b)

theorem suffixarray_cmp_aux_antisym (a b : List Nat) :
    gSuffixCmpAux a b = -gSuffixCmpAux b a := by
  induction a generalizing b with
  | nil => cases b <;> simp [gSuffixCmpAux]
  | cons x xs ih =>
      cases b with
      | nil => simp [gSuffixCmpAux]
      | cons y ys =>
          unfold gSuffixCmpAux
          by_cases hxy : x < y
          · have hyx : ¬ y < x := by omega
            simp [hxy, hyx]
          · by_cases hyx : y < x
            · simp [hxy, hyx]
            · have heq : x = y := by omega
              subst heq
              have hxx : ¬ x < x := by omega
              simp [hxy, hyx, hxx, ih ys]

theorem suffixarray_cmp_antisym (data : List Nat) (a b : Nat) :
    gSuffixCmp data a b = -gSuffixCmp data b a := by
  unfold gSuffixCmp
  exact suffixarray_cmp_aux_antisym (data.drop a) (data.drop b)

theorem suffixarray_cmp_examples :
    gSuffixCmp [97, 98, 97] 0 0 = 0 ∧
    gSuffixCmp [97, 98, 97] 0 1 = -1 ∧
    gSuffixCmp [97, 98, 97] 1 0 = 1 ∧
    gSuffixCmp [98, 97, 98] 0 2 = 1 ∧
    gSuffixCmp [98, 97, 98] 2 0 = -1 ∧
    gSuffixCmp [97, 97] 0 1 = 1 ∧
    gSuffixCmp [97, 97] 1 0 = -1 ∧
    gSuffixCmp [97, 98] 5 6 = 0 ∧
    gSuffixCmp [97, 98] 5 0 = -1 := by decide

theorem suffixarray_cmp_pattern_aux_nil (data : List Nat) :
    gSuffixCmpPatternAux data [] = 0 := by
  rw [gSuffixCmpPatternAux.eq_1]

theorem suffixarray_cmp_pattern_nil (data : List Nat) (pos : Nat) :
    gSuffixCmpPattern data [] pos = 0 := by
  unfold gSuffixCmpPattern
  rw [gSuffixCmpPatternAux.eq_1]

theorem suffixarray_cmp_pattern_aux_self (p : List Nat) :
    gSuffixCmpPatternAux p p = 0 := by
  induction p with
  | nil => rw [gSuffixCmpPatternAux.eq_1]
  | cons x xs ih =>
      rw [gSuffixCmpPatternAux.eq_3]
      have h1 : ¬ x < x := by omega
      simp [h1, ih]

theorem suffixarray_cmp_pattern_prefix (p rest : List Nat) :
    gSuffixCmpPatternAux (p ++ rest) p = 0 := by
  induction p with
  | nil => rw [gSuffixCmpPatternAux.eq_1]
  | cons x xs ih =>
      rw [List.cons_append, gSuffixCmpPatternAux.eq_3]
      have h1 : ¬ x < x := by omega
      simp [h1, ih]

theorem suffixarray_cmp_pattern_zero_prefix (ds pat : List Nat)
    (h : gSuffixCmpPatternAux ds pat = 0) : ∃ rest, ds = pat ++ rest := by
  induction pat generalizing ds with
  | nil => exact ⟨ds, by simp⟩
  | cons y ys ih =>
      cases ds with
      | nil => simp [gSuffixCmpPatternAux] at h
      | cons x xs =>
          rw [gSuffixCmpPatternAux.eq_3] at h
          by_cases hxy : x < y
          · simp [hxy] at h
          · by_cases hyx : y < x
            · simp [hxy, hyx] at h
            · have heq : x = y := by omega
              subst heq
              have hnot1 : ¬ x < x := by omega
              simp [hnot1, hxy] at h
              obtain ⟨rest, hrest⟩ := ih xs h
              exact ⟨rest, by simp [hrest]⟩

theorem suffixarray_cmp_pattern_examples :
    gSuffixCmpPattern [97, 98, 99] [97, 98] 0 = 0 ∧
    gSuffixCmpPattern [97, 98, 99] [97, 98, 99] 0 = 0 ∧
    gSuffixCmpPattern [97, 98, 99] [97, 98, 99, 100] 0 = -1 ∧
    gSuffixCmpPattern [97, 98, 99] [97, 98, 100] 0 = -1 ∧
    gSuffixCmpPattern [97, 98, 99] [98, 98] 1 = 1 ∧
    gSuffixCmpPattern [97, 98, 99] [97, 100] 0 = -1 ∧
    gSuffixCmpPattern [97, 98, 99] [98, 99] 1 = 0 ∧
    gSuffixCmpPattern [97, 98, 99] [97] 5 = -1 ∧
    gSuffixCmpPattern [97, 98, 99] [] 5 = 0 := by decide

end SuffixArrayMoreD

end XDesign.Stdlib.CoreAlgMoreD
