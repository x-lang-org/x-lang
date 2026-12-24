/-
  XDesign.Stdlib.CoreTextMoreC
  ----------------------------
  Additional Lean 4 contract models for previously unmodelled pure helper
  families in the core SIMD/vector convenience module `stdlib/core/algorithms/simdx.x`:

  * construction/selection: `simdx_iota`, `simdx_repeat`, `simdx_extract`,
    `simdx_zeroes`, `simdx_reverse_order`, rotations and shifts;
  * combination/splitting: `simdx_join`, `simdx_interlace`,
    `simdx_deinterlace`, `simdx_merge_shift`;
  * masks and searches: `simdx_count_trues`, `simdx_first_true`,
    `simdx_last_true`, `simdx_count_elements_with_value`,
    `simdx_first_index_of_value`, `simdx_last_index_of_value`;
  * scans and limits: `simdx_prefix_scan`, `simdx_prefix_scan_with_func`,
    `simdx_suggest_vector_length`, `simdx_suggest_vector_length_for_cpu`,
    `simdx_min_int`.

  Earlier ledgers inspected for non-duplication: `StdlibListMapMore`,
  `StdlibCollections`, `StdlibCoreDataMore`, `StdlibCoreTextMoreB`,
  `StdlibLangDataMore`, and `StdlibCoreMore`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`, no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CoreTextMoreC

def strC (s : String) : List Nat := s.toList.map Char.toNat


namespace SimdxMoreC

def gSxZeros (n : Nat) : List Nat := List.replicate n 0
def gSxIota (n : Nat) : List Nat := List.range n
def gSxRepeat (value n : Nat) : List Nat := List.replicate n value
def gSxExtract (items : List Nat) (index : Nat) : Option Nat := items[index]?
def gSxJoin (a b : List Nat) : List Nat := a ++ b

def gSxInterlace : List Nat → List Nat → List Nat
  | [], _ => []
  | _, [] => []
  | x :: xs, y :: ys => x :: y :: gSxInterlace xs ys

def gSxDeinterlace : List Nat → List Nat × List Nat
  | [] => ([], [])
  | [x] => ([x], [])
  | x :: y :: rest =>
      let p := gSxDeinterlace rest
      (x :: p.1, y :: p.2)

theorem simdx_iota_length (n : Nat) : (gSxIota n).length = n := by
  simp [gSxIota]

theorem simdx_iota_mem (n x : Nat) : x ∈ gSxIota n ↔ x < n := by
  simp [gSxIota, List.mem_range]

theorem simdx_iota_examples :
    gSxIota 0 = [] ∧ gSxIota 1 = [0] ∧ gSxIota 5 = [0, 1, 2, 3, 4] := by decide

theorem simdx_repeat_length (value n : Nat) : (gSxRepeat value n).length = n := by
  simp [gSxRepeat]

theorem simdx_repeat_mem (value n x : Nat) :
    x ∈ gSxRepeat value n ↔ n ≠ 0 ∧ x = value := by
  simp [gSxRepeat, List.mem_replicate]

theorem simdx_repeat_examples :
    gSxRepeat 7 0 = [] ∧ gSxRepeat 7 3 = [7, 7, 7] := by decide

theorem simdx_extract_out_of_range (items : List Nat) (index : Nat)
    (h : items.length ≤ index) : gSxExtract items index = none := by
  unfold gSxExtract
  rw [List.getElem?_eq_none h]

theorem simdx_extract_examples :
    gSxExtract [10, 20, 30] 1 = some 20 ∧
    gSxExtract [10, 20, 30] 3 = none ∧
    gSxExtract [10, 20, 30] 0 = some 10 ∧
    gSxExtract [] 0 = none := by decide

theorem simdx_join_length (a b : List Nat) :
    (gSxJoin a b).length = a.length + b.length := by
  simp [gSxJoin]

theorem simdx_join_mem (a b : List Nat) (x : Nat) :
    x ∈ gSxJoin a b ↔ x ∈ a ∨ x ∈ b := by
  simp [gSxJoin]

theorem simdx_interlace_length (a b : List Nat) :
    (gSxInterlace a b).length = 2 * min a.length b.length := by
  induction a generalizing b with
  | nil => simp [gSxInterlace]
  | cons x xs ih =>
      cases b with
      | nil => simp [gSxInterlace]
      | cons y ys =>
          simp [gSxInterlace, ih ys]
          omega

theorem simdx_interlace_examples :
    gSxInterlace [1, 2, 3] [10, 20] = [1, 10, 2, 20] ∧
    gSxInterlace [] [1, 2] = [] ∧
    gSxInterlace [1] [] = [] ∧
    gSxInterlace [] [] = [] := by decide

theorem simdx_deinterlace_lengths (items : List Nat) :
    (gSxDeinterlace items).1.length + (gSxDeinterlace items).2.length = items.length := by
  induction items using gSxDeinterlace.induct with
  | case1 => rfl
  | case2 x => rfl
  | case3 x y rest ih =>
      have h : gSxDeinterlace (x :: y :: rest) =
          (x :: (gSxDeinterlace rest).1, y :: (gSxDeinterlace rest).2) := rfl
      rw [h]
      simp only [List.length_cons]
      omega

theorem simdx_interlace_deinterlace (items : List Nat)
    (heven : (gSxDeinterlace items).1.length = (gSxDeinterlace items).2.length) :
    gSxInterlace (gSxDeinterlace items).1 (gSxDeinterlace items).2 = items := by
  induction items using gSxDeinterlace.induct with
  | case1 => rfl
  | case2 x => simp [gSxDeinterlace] at heven
  | case3 x y rest ih =>
      have h : gSxDeinterlace (x :: y :: rest) =
          (x :: (gSxDeinterlace rest).1, y :: (gSxDeinterlace rest).2) := rfl
      have hrest : (gSxDeinterlace rest).1.length = (gSxDeinterlace rest).2.length := by
        rw [h] at heven
        simp only [List.length_cons] at heven
        omega
      rw [h]
      simp only
      rw [gSxInterlace, ih hrest]

theorem simdx_deinterlace_examples :
    gSxDeinterlace [1, 2, 3, 4] = ([1, 3], [2, 4]) ∧
    gSxDeinterlace [1, 2, 3] = ([1, 3], [2]) ∧
    gSxDeinterlace [] = ([], []) ∧
    gSxDeinterlace [9] = ([9], []) := by decide

def gSxCountTrues : List Bool → Nat
  | [] => 0
  | b :: bs => (if b then 1 else 0) + gSxCountTrues bs

theorem simdx_count_trues_append (a b : List Bool) :
    gSxCountTrues (a ++ b) = gSxCountTrues a + gSxCountTrues b := by
  induction a with
  | nil => simp [gSxCountTrues]
  | cons x xs ih =>
      cases x <;> simp [gSxCountTrues, ih, Nat.add_assoc]

theorem simdx_count_trues_le (mask : List Bool) :
    gSxCountTrues mask ≤ mask.length := by
  induction mask with
  | nil => simp [gSxCountTrues]
  | cons b bs ih =>
      cases b <;> simp [gSxCountTrues] <;> omega

theorem simdx_count_trues_zero_iff (mask : List Bool) :
    gSxCountTrues mask = 0 ↔ ∀ b ∈ mask, b = false := by
  induction mask with
  | nil => simp [gSxCountTrues]
  | cons b bs ih =>
      cases b
      · simp [gSxCountTrues, ih]
      · simp [gSxCountTrues]

theorem simdx_count_trues_examples :
    gSxCountTrues [] = 0 ∧ gSxCountTrues [true, false, true] = 2 ∧
    gSxCountTrues [false, false] = 0 := by decide

def gSxFirstTrue : List Bool → Option Nat
  | [] => none
  | b :: bs =>
      if b then some 0
      else
        match gSxFirstTrue bs with
        | some i => some (i + 1)
        | none => none

theorem simdx_bool_all_false_iff_not_true (bs : List Bool) :
    (∀ b ∈ bs, b = false) ↔ true ∉ bs := by
  constructor
  · intro h ht
    have hb := h true ht
    simp at hb
  · intro ht b hb
    cases b with
    | false => rfl
    | true => exact absurd hb ht

theorem simdx_first_true_none_iff (mask : List Bool) :
    gSxFirstTrue mask = none ↔ ∀ b ∈ mask, b = false := by
  induction mask with
  | nil => simp [gSxFirstTrue]
  | cons b bs ih =>
      cases b
      · cases h : gSxFirstTrue bs with
        | none =>
            simp [gSxFirstTrue, h, List.mem_cons]
            exact (simdx_bool_all_false_iff_not_true bs).mp (ih.mp h)
        | some i =>
            simp [gSxFirstTrue, h]
            by_cases ht : true ∈ bs
            · exact ht
            · have hall := (simdx_bool_all_false_iff_not_true bs).mpr ht
              have hin : gSxFirstTrue bs = none := ih.mpr hall
              rw [h] at hin
              simp at hin
      · simp [gSxFirstTrue]

theorem simdx_first_true_examples :
    gSxFirstTrue [] = none ∧ gSxFirstTrue [false] = none ∧
    gSxFirstTrue [true] = some 0 ∧
    gSxFirstTrue [false, true, true] = some 1 := by decide

def gSxLastTrue : List Bool → Option Nat
  | [] => none
  | b :: bs =>
      match gSxLastTrue bs with
      | some i => some (i + 1)
      | none => if b then some 0 else none

theorem simdx_last_true_none_iff (mask : List Bool) :
    gSxLastTrue mask = none ↔ ∀ b ∈ mask, b = false := by
  induction mask with
  | nil => simp [gSxLastTrue]
  | cons b bs ih =>
      cases b
      · cases h : gSxLastTrue bs with
        | none =>
            simp [gSxLastTrue, h, List.mem_cons]
            exact (simdx_bool_all_false_iff_not_true bs).mp (ih.mp h)
        | some i =>
            simp [gSxLastTrue, h]
            by_cases ht : true ∈ bs
            · exact ht
            · have hall := (simdx_bool_all_false_iff_not_true bs).mpr ht
              have hin : gSxLastTrue bs = none := ih.mpr hall
              rw [h] at hin
              simp at hin
      · cases h : gSxLastTrue bs <;> simp [gSxLastTrue, h]

theorem simdx_last_true_examples :
    gSxLastTrue [] = none ∧ gSxLastTrue [false] = none ∧
    gSxLastTrue [true] = some 0 ∧
    gSxLastTrue [true, false, true] = some 2 := by decide

def gSxCountValue (value : Nat) : List Nat → Nat
  | [] => 0
  | x :: xs => (if x = value then 1 else 0) + gSxCountValue value xs

theorem simdx_count_value_append (value : Nat) (a b : List Nat) :
    gSxCountValue value (a ++ b) = gSxCountValue value a + gSxCountValue value b := by
  induction a with
  | nil => simp [gSxCountValue]
  | cons x xs ih =>
      by_cases hx : x = value <;> simp [gSxCountValue, hx, ih, Nat.add_assoc]

theorem simdx_count_value_le (value : Nat) (items : List Nat) :
    gSxCountValue value items ≤ items.length := by
  induction items with
  | nil => simp [gSxCountValue]
  | cons x xs ih =>
      by_cases hx : x = value <;> simp [gSxCountValue, hx] <;> omega

theorem simdx_count_value_zero_iff (value : Nat) (items : List Nat) :
    gSxCountValue value items = 0 ↔ value ∉ items := by
  induction items with
  | nil => simp [gSxCountValue]
  | cons x xs ih =>
      by_cases hx : x = value
      · subst hx; simp [gSxCountValue]
      · have hvx : ¬ value = x := fun hh => hx hh.symm
        simp [gSxCountValue, hx, hvx, ih, List.mem_cons]

theorem simdx_count_value_examples :
    gSxCountValue 2 [1, 2, 2, 3] = 2 ∧ gSxCountValue 9 [] = 0 ∧
    gSxCountValue 5 [5, 5, 5] = 3 := by decide

def gSxFirstValue (value : Nat) : List Nat → Option Nat
  | [] => none
  | x :: xs =>
      if x = value then some 0
      else
        match gSxFirstValue value xs with
        | some i => some (i + 1)
        | none => none

theorem simdx_first_value_none_iff (value : Nat) (items : List Nat) :
    gSxFirstValue value items = none ↔ value ∉ items := by
  induction items with
  | nil => simp [gSxFirstValue]
  | cons x xs ih =>
      by_cases hx : x = value
      · subst hx; simp [gSxFirstValue]
      · have hvx : ¬ value = x := fun hh => hx hh.symm
        cases h : gSxFirstValue value xs with
        | none =>
            simp [gSxFirstValue, hx, hvx, h, List.mem_cons]
            exact ih.mp h
        | some i =>
            simp [gSxFirstValue, hx, hvx, h]
            by_cases hm : value ∈ xs
            · exact hm
            · have hin : gSxFirstValue value xs = none := ih.mpr hm
              rw [h] at hin
              simp at hin

theorem simdx_first_value_examples :
    gSxFirstValue 2 [1, 2, 2] = some 1 ∧ gSxFirstValue 7 [1, 2] = none ∧
    gSxFirstValue 1 [1] = some 0 := by decide

def gSxLastValue (value : Nat) : List Nat → Option Nat
  | [] => none
  | x :: xs =>
      match gSxLastValue value xs with
      | some i => some (i + 1)
      | none => if x = value then some 0 else none

theorem simdx_last_value_none_iff (value : Nat) (items : List Nat) :
    gSxLastValue value items = none ↔ value ∉ items := by
  induction items with
  | nil => simp [gSxLastValue]
  | cons x xs ih =>
      by_cases hx : x = value
      · subst hx
        cases h : gSxLastValue x xs <;> simp [gSxLastValue, h]
      · have hvx : ¬ value = x := fun hh => hx hh.symm
        cases h : gSxLastValue value xs with
        | none =>
            simp [gSxLastValue, hx, hvx, h, List.mem_cons]
            exact ih.mp h
        | some i =>
            simp [gSxLastValue, hx, hvx, h]
            by_cases hm : value ∈ xs
            · exact hm
            · have hin : gSxLastValue value xs = none := ih.mpr hm
              rw [h] at hin
              simp at hin

theorem simdx_last_value_examples :
    gSxLastValue 2 [1, 2, 2] = some 2 ∧ gSxLastValue 7 [1, 2] = none ∧
    gSxLastValue 1 [1] = some 0 := by decide

def gSxReverse (items : List Nat) : List Nat := items.reverse

theorem simdx_reverse_length (items : List Nat) :
    (gSxReverse items).length = items.length := by
  simp [gSxReverse]

theorem simdx_reverse_involution (items : List Nat) :
    gSxReverse (gSxReverse items) = items := by
  simp [gSxReverse]

theorem simdx_reverse_mem (items : List Nat) (x : Nat) :
    x ∈ gSxReverse items ↔ x ∈ items := by
  simp [gSxReverse]

theorem simdx_reverse_examples :
    gSxReverse [] = [] ∧ gSxReverse [1, 2, 3] = [3, 2, 1] := by decide

def gSxPrefixScanAux (running : Nat) : List Nat → List Nat
  | [] => []
  | x :: xs =>
      let r := running + x
      r :: gSxPrefixScanAux r xs

def gSxPrefixScan (items : List Nat) : List Nat := gSxPrefixScanAux 0 items

theorem simdx_prefix_scan_aux_length (running : Nat) (items : List Nat) :
    (gSxPrefixScanAux running items).length = items.length := by
  induction items generalizing running with
  | nil => rfl
  | cons x xs ih => simp [gSxPrefixScanAux, ih]

theorem simdx_prefix_scan_length (items : List Nat) :
    (gSxPrefixScan items).length = items.length := by
  unfold gSxPrefixScan
  exact simdx_prefix_scan_aux_length 0 items

theorem simdx_prefix_scan_examples :
    gSxPrefixScan [] = [] ∧ gSxPrefixScan [5] = [5] ∧
    gSxPrefixScan [1, 2, 3] = [1, 3, 6] ∧
    gSxPrefixScan [0, 0] = [0, 0] := by decide

def gSxPrefixScanWithAux (combine : Nat → Nat → Nat) (prev : Nat) : List Nat → List Nat
  | [] => []
  | y :: ys =>
      let r := combine prev y
      r :: gSxPrefixScanWithAux combine r ys

def gSxPrefixScanWith (combine : Nat → Nat → Nat) : List Nat → List Nat
  | [] => []
  | x :: xs => x :: gSxPrefixScanWithAux combine x xs

theorem simdx_prefix_scan_with_aux_length (combine : Nat → Nat → Nat) (prev : Nat)
    (items : List Nat) :
    (gSxPrefixScanWithAux combine prev items).length = items.length := by
  induction items generalizing prev with
  | nil => rfl
  | cons y ys ih => simp [gSxPrefixScanWithAux, ih]

theorem simdx_prefix_scan_with_length (combine : Nat → Nat → Nat) (items : List Nat) :
    (gSxPrefixScanWith combine items).length = items.length := by
  cases items with
  | nil => rfl
  | cons x xs =>
      simpa [gSxPrefixScanWith] using
        simdx_prefix_scan_with_aux_length combine x xs

theorem simdx_prefix_scan_with_aux_add (start : Nat) (items : List Nat) :
    gSxPrefixScanWithAux (fun a b => a + b) start items =
      gSxPrefixScanAux start items := by
  induction items generalizing start with
  | nil => rfl
  | cons y ys ih =>
      simp [gSxPrefixScanWithAux, gSxPrefixScanAux, ih]

theorem simdx_prefix_scan_with_add (items : List Nat) :
    gSxPrefixScanWith (fun a b => a + b) items = gSxPrefixScan items := by
  cases items with
  | nil => rfl
  | cons x xs =>
      unfold gSxPrefixScanWith gSxPrefixScan
      simp only [gSxPrefixScanAux, Nat.zero_add]
      rw [simdx_prefix_scan_with_aux_add x xs]

theorem simdx_prefix_scan_with_examples :
    gSxPrefixScanWith (fun a b => a * b + b) [1, 2, 3] = [1, 4, 15] ∧
    gSxPrefixScanWith (fun a _ => a) [4, 5, 6] = [4, 4, 4] := by decide

def gSxMin (a b : Nat) : Nat := if a < b then a else b

theorem simdx_min_le_left (a b : Nat) : gSxMin a b ≤ a := by
  unfold gSxMin
  split <;> omega

theorem simdx_min_le_right (a b : Nat) : gSxMin a b ≤ b := by
  unfold gSxMin
  by_cases h : a < b
  · simp [h]; omega
  · simp [h]

theorem simdx_min_eq (a b : Nat) : gSxMin a b = a ∨ gSxMin a b = b := by
  unfold gSxMin
  split
  · exact Or.inl rfl
  · exact Or.inr rfl

theorem simdx_min_examples :
    gSxMin 3 5 = 3 ∧ gSxMin 5 3 = 3 ∧ gSxMin 4 4 = 4 := by decide

theorem simdx_zeros_length (n : Nat) : (gSxZeros n).length = n := by
  simp [gSxZeros]

theorem simdx_zeros_mem (n x : Nat) : x ∈ gSxZeros n ↔ n ≠ 0 ∧ x = 0 := by
  simp [gSxZeros, List.mem_replicate]

theorem simdx_zeros_append (a b : Nat) :
    gSxZeros a ++ gSxZeros b = gSxZeros (a + b) := by
  unfold gSxZeros
  induction a with
  | zero => simp
  | succ n ih =>
      rw [show n + 1 + b = (n + b) + 1 by omega]
      simp [List.replicate, ih]

theorem simdx_zeros_examples :
    gSxZeros 0 = [] ∧ gSxZeros 3 = [0, 0, 0] := by decide


def gSxRotateLeft (items : List Nat) (amount : Nat) : List Nat :=
  if items = [] then []
  else
    let shift := amount % items.length
    items.drop shift ++ items.take shift

def gSxRotateRight (items : List Nat) (amount : Nat) : List Nat :=
  if items = [] then []
  else
    let shift := amount % items.length
    items.drop (items.length - shift) ++ items.take (items.length - shift)

theorem simdx_rotate_left_length (items : List Nat) (amount : Nat) :
    (gSxRotateLeft items amount).length = items.length := by
  unfold gSxRotateLeft
  by_cases h : items = []
  · simp [h]
  · have hlen : 0 < items.length := by cases items <;> simp_all
    have hmod : amount % items.length < items.length := Nat.mod_lt _ hlen
    simp [h, List.length_append, List.length_take, List.length_drop]
    omega

theorem simdx_rotate_right_length (items : List Nat) (amount : Nat) :
    (gSxRotateRight items amount).length = items.length := by
  unfold gSxRotateRight
  by_cases h : items = []
  · simp [h]
  · have hlen : 0 < items.length := by cases items <;> simp_all
    have hmod : amount % items.length < items.length := Nat.mod_lt _ hlen
    simp [h, List.length_append, List.length_take, List.length_drop]

theorem simdx_rotate_examples :
    gSxRotateLeft [1, 2, 3, 4] 0 = [1, 2, 3, 4] ∧
    gSxRotateLeft [1, 2, 3, 4] 1 = [2, 3, 4, 1] ∧
    gSxRotateLeft [1, 2, 3, 4] 4 = [1, 2, 3, 4] ∧
    gSxRotateLeft [1, 2, 3, 4] 6 = [3, 4, 1, 2] ∧
    gSxRotateLeft [] 3 = [] ∧
    gSxRotateRight [1, 2, 3, 4] 0 = [1, 2, 3, 4] ∧
    gSxRotateRight [1, 2, 3, 4] 1 = [4, 1, 2, 3] ∧
    gSxRotateRight [1, 2, 3, 4] 4 = [1, 2, 3, 4] ∧
    gSxRotateRight [1, 2, 3, 4] 6 = [3, 4, 1, 2] ∧
    gSxRotateRight [] 3 = [] := by decide

theorem simdx_rotate_left_zero (items : List Nat) :
    gSxRotateLeft items 0 = items := by
  unfold gSxRotateLeft
  by_cases h : items = []
  · simp [h]
  · have hmod : 0 % items.length = 0 := Nat.zero_mod _
    simp [h, hmod, List.take_zero, List.drop_zero]

theorem simdx_rotate_right_zero (items : List Nat) :
    gSxRotateRight items 0 = items := by
  unfold gSxRotateRight
  by_cases h : items = []
  · simp [h]
  · have hmod : 0 % items.length = 0 := Nat.zero_mod _
    have hsub : items.length - 0 = items.length := by omega
    simp [h, hmod, hsub, List.take_length, List.drop_eq_nil_iff]

def gSxShiftLeft (items : List Nat) (amount : Nat) : List Nat :=
  if items.length ≤ amount then gSxZeros items.length
  else items.drop amount ++ gSxZeros amount

def gSxShiftRight (items : List Nat) (amount : Nat) : List Nat :=
  if items.length ≤ amount then gSxZeros items.length
  else gSxZeros amount ++ items.take (items.length - amount)

theorem simdx_shift_left_length (items : List Nat) (amount : Nat) :
    (gSxShiftLeft items amount).length = items.length := by
  unfold gSxShiftLeft
  by_cases h : items.length ≤ amount
  · simp [h, gSxZeros, List.length_replicate]
  · have hlt : amount < items.length := by omega
    simp [h, gSxZeros, List.length_append, List.length_drop, List.length_replicate]
    omega

theorem simdx_shift_right_length (items : List Nat) (amount : Nat) :
    (gSxShiftRight items amount).length = items.length := by
  unfold gSxShiftRight
  by_cases h : items.length ≤ amount
  · simp [h, gSxZeros, List.length_replicate]
  · have hlt : amount < items.length := by omega
    simp [h, gSxZeros, List.length_append, List.length_take, List.length_replicate,
      Nat.min_eq_left]
    omega

theorem simdx_shift_examples :
    gSxShiftLeft [1, 2, 3, 4, 5] 2 = [3, 4, 5, 0, 0] ∧
    gSxShiftLeft [1, 2, 3] 3 = [0, 0, 0] ∧
    gSxShiftLeft [1, 2, 3] 0 = [1, 2, 3] ∧
    gSxShiftLeft [] 2 = [] ∧
    gSxShiftRight [1, 2, 3, 4, 5] 2 = [0, 0, 1, 2, 3] ∧
    gSxShiftRight [1, 2, 3] 5 = [0, 0, 0] ∧
    gSxShiftRight [1, 2] 0 = [1, 2] ∧
    gSxShiftRight [] 3 = [] := by decide

theorem simdx_shift_left_zero (items : List Nat) :
    gSxShiftLeft items 0 = items := by
  unfold gSxShiftLeft
  by_cases h : items = []
  · simp [h, gSxZeros]
  · have hlen : 0 < items.length := by cases items <;> simp_all
    have hnot : ¬ items.length ≤ 0 := by omega
    simp [hnot, gSxZeros, List.drop_zero]

theorem simdx_shift_right_zero (items : List Nat) :
    gSxShiftRight items 0 = items := by
  unfold gSxShiftRight
  by_cases h : items = []
  · simp [h, gSxZeros]
  · have hlen : 0 < items.length := by cases items <;> simp_all
    have hnot : ¬ items.length ≤ 0 := by omega
    have hsub : items.length - 0 = items.length := by omega
    simp [hnot, gSxZeros, hsub, List.take_length, List.replicate]

def gSxMergeShiftAux (second : List Nat) (shift : Nat) : Nat → List Nat → List Nat
  | _, [] => []
  | i, x :: xs =>
      let v := match second[i + shift]? with
        | some y => y
        | none => x
      v :: gSxMergeShiftAux second shift (i + 1) xs

def gSxMergeShift (first second : List Nat) (shift : Nat) : List Nat :=
  gSxMergeShiftAux second shift 0 first

theorem simdx_merge_shift_aux_length (second : List Nat) (shift i : Nat)
    (first : List Nat) :
    (gSxMergeShiftAux second shift i first).length = first.length := by
  induction first generalizing i with
  | nil => rfl
  | cons x xs ih => simp [gSxMergeShiftAux, ih]

theorem simdx_merge_shift_length (first second : List Nat) (shift : Nat) :
    (gSxMergeShift first second shift).length = first.length := by
  unfold gSxMergeShift
  exact simdx_merge_shift_aux_length second shift 0 first

theorem simdx_merge_shift_large (first second : List Nat) (shift : Nat)
    (h : second.length ≤ shift) : gSxMergeShift first second shift = first := by
  unfold gSxMergeShift
  have aux : ∀ (i : Nat) (xs : List Nat),
      second.length ≤ i + shift → gSxMergeShiftAux second shift i xs = xs := by
    intro i xs hi
    induction xs generalizing i with
    | nil => rfl
    | cons x ys ih =>
        have hnone : second[i + shift]? = none := List.getElem?_eq_none (by omega)
        simp [gSxMergeShiftAux, hnone, ih (i + 1) (by omega)]
  exact aux 0 first (by omega)

theorem simdx_merge_shift_examples :
    gSxMergeShift [1, 2, 3, 4] [10, 20] 0 = [10, 20, 3, 4] ∧
    gSxMergeShift [1, 2, 3, 4] [10, 20] 1 = [20, 2, 3, 4] ∧
    gSxMergeShift [1, 2, 3, 4] [10, 20] 2 = [1, 2, 3, 4] ∧
    gSxMergeShift [1, 2, 3, 4] [10, 20] 5 = [1, 2, 3, 4] ∧
    gSxMergeShift [1, 2] [] 0 = [1, 2] ∧
    gSxMergeShift [] [10, 20] 0 = [] := by decide

def gSxSuggest (bitSize suggested : Nat) : Nat :=
  let w := if suggested = 0 then 1 else suggested
  if bitSize < w then bitSize else w

def gSxSuggestForCpu (bitSize suggested : Nat) : Nat := gSxSuggest bitSize suggested

theorem simdx_suggest_for_cpu_eq (bitSize suggested : Nat) :
    gSxSuggestForCpu bitSize suggested = gSxSuggest bitSize suggested := rfl

theorem simdx_suggest_le (bitSize suggested : Nat) :
    gSxSuggest bitSize suggested ≤ bitSize := by
  unfold gSxSuggest
  by_cases hs : suggested = 0
  · simp [hs]
    split <;> omega
  · simp [hs]
    split <;> omega

theorem simdx_suggest_positive (bitSize suggested : Nat) (h : 0 < bitSize) :
    1 ≤ gSxSuggest bitSize suggested := by
  unfold gSxSuggest
  by_cases hs : suggested = 0
  · simp [hs]
    split <;> omega
  · simp [hs]
    split <;> omega

theorem simdx_suggest_keeps (bitSize suggested : Nat) (h1 : 1 ≤ suggested)
    (h2 : suggested ≤ bitSize) : gSxSuggest bitSize suggested = suggested := by
  unfold gSxSuggest
  have hs : suggested ≠ 0 := by omega
  have hnot : ¬ bitSize < suggested := by omega
  simp [hs, hnot]

theorem simdx_suggest_clamps_large (bitSize suggested : Nat) (h : bitSize < suggested) :
    gSxSuggest bitSize suggested = bitSize := by
  unfold gSxSuggest
  have hs : suggested ≠ 0 := by omega
  have hcond : bitSize < (if suggested = 0 then 1 else suggested) := by
    simp [hs, h]
  simp [hcond]

theorem simdx_suggest_examples :
    gSxSuggest 0 0 = 0 ∧ gSxSuggest 5 0 = 1 ∧
    gSxSuggest 128 64 = 64 ∧ gSxSuggest 64 128 = 64 ∧
    gSxSuggest 256 1 = 1 ∧ gSxSuggest 128 256 = 128 := by decide


end SimdxMoreC

end XDesign.Stdlib.CoreTextMoreC
