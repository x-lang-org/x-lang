/-
  XDesign.Stdlib.Sort
  -------------------
  Lean model and proofs for X's insertion-sort implementation in
  `stdlib/core/algorithms/sort.x` (`sort_integers`, `sort_by`/`sort_stable_by`).

  Contracts
  * `insertionSort_perm`: the output is a permutation of the input
    (no elements lost or invented).
  * `insertionSort_sorted`: for a transitive and total preorder `le`, the
    output is sorted.
  * `insertionSort_length`: the output has the same length as the input.
-/
namespace XDesign.Stdlib.Sort

/-- Insert an element into a sorted list, matching the inner loop of
    `sort_by` in `sort.x` (stable: equal elements keep input order). -/
def insertWith (le : α → α → Bool) (x : α) : List α → List α
  | [] => [x]
  | y :: ys => if le x y then x :: y :: ys else y :: insertWith le x ys

/-- Stable insertion sort model of `sort_by` (`sort.x`). -/
def insertionSort (le : α → α → Bool) : List α → List α
  | [] => []
  | x :: xs => insertWith le x (insertionSort le xs)

/-- Sortedness predicate matching `sort_is_sorted_by`. -/
def Sorted (le : α → α → Bool) : List α → Prop
  | [] => True
  | [_] => True
  | x :: y :: rest => le x y = true ∧ Sorted le (y :: rest)

theorem sorted_nil (le : α → α → Bool) : Sorted le [] := trivial

theorem sorted_cons_cons (le : α → α → Bool) (a b : α) (rest : List α) :
    Sorted le (a :: b :: rest) ↔ le a b = true ∧ Sorted le (b :: rest) := Iff.rfl

theorem sorted_single (le : α → α → Bool) (x : α) : Sorted le [x] := trivial

theorem insertWith_perm (le : α → α → Bool) (x : α) (l : List α) :
    List.Perm (x :: l) (insertWith le x l) := by
  induction l with
  | nil => simp [insertWith]
  | cons y ys ih =>
    unfold insertWith
    by_cases h : le x y = true
    · simp [h]
    · simp [h]
      exact List.Perm.trans ((List.Perm.swap x y ys).symm) (List.Perm.cons y ih)

theorem insertionSort_perm (le : α → α → Bool) (l : List α) :
    List.Perm l (insertionSort le l) := by
  induction l with
  | nil => simp [insertionSort]
  | cons x xs ih =>
    simp only [insertionSort]
    exact List.Perm.trans (List.Perm.cons x ih) (insertWith_perm le x _)

theorem insertWith_length (le : α → α → Bool) (x : α) (l : List α) :
    (insertWith le x l).length = l.length + 1 := by
  induction l with
  | nil => simp [insertWith]
  | cons y ys ih =>
    unfold insertWith
    by_cases h : le x y = true
    · simp [h]
    · simp [h, ih]

theorem insertionSort_length (le : α → α → Bool) (l : List α) :
    (insertionSort le l).length = l.length := by
  induction l with
  | nil => simp [insertionSort]
  | cons x xs ih =>
    simp only [insertionSort]
    rw [insertWith_length, ih, List.length_cons]

/-- `Insert` characterization: inserting `x` into a sorted list produces
    `p ++ x :: t` where some split makes the result sorted. -/
theorem insertWith_sorted_of_split (le : α → α → Bool)
    (htrans : ∀ a b c, le a b = true → le b c = true → le a c = true)
    (htotal : ∀ a b, le a b = true ∨ le b a = true)
    (x : α) (l : List α) (hs : Sorted le l) :
    Sorted le (insertWith le x l) := by
  induction l with
  | nil => trivial
  | cons y ys ih =>
    cases ys with
    | nil =>
      unfold insertWith
      by_cases h : le x y = true
      · rw [if_pos h]
        exact ⟨h, trivial⟩
      · rw [if_neg h]
        have htot : le y x = true := by
          rcases htotal x y with h' | h'
          · exact absurd h' h
          · exact h'
        exact ⟨htot, trivial⟩
    | cons z zs =>
      rw [Sorted.eq_def] at hs
      rcases hs with ⟨hyz, hrest⟩
      unfold insertWith
      by_cases hxy : le x y = true
      · rw [if_pos hxy]
        exact ⟨hxy, hyz, hrest⟩
      · rw [if_neg hxy]
        have hins : Sorted le (insertWith le x (z :: zs)) := ih hrest
        by_cases hxz : le x z = true
        · have hins' : Sorted le (x :: z :: zs) := by
            simpa [insertWith, hxz] using hins
          rw [show insertWith le x (z :: zs) = x :: z :: zs from by simp [insertWith, hxz]]
          rw [sorted_cons_cons]
          refine ⟨?_, hins'⟩
          rcases htotal x y with h' | h'
          · exact absurd h' hxy
          · exact h' 
        · have hins' : Sorted le (z :: insertWith le x zs) := by
            simpa [insertWith, hxz] using hins
          rw [show insertWith le x (z :: zs) = z :: insertWith le x zs from by simp [insertWith, hxz]]
          rw [sorted_cons_cons]
          exact ⟨hyz, hins'⟩

theorem insertionSort_sorted (le : α → α → Bool)
    (htrans : ∀ a b c, le a b = true → le b c = true → le a c = true)
    (htotal : ∀ a b, le a b = true ∨ le b a = true)
    (l : List α) : Sorted le (insertionSort le l) := by
  induction l with
  | nil => trivial
  | cons x xs ih =>
    simp only [insertionSort]
    exact insertWith_sorted_of_split le htrans htotal x _ ih

/-- Concrete sortedness over integers via the linear order. -/
def intLe (a b : Int) : Bool := decide (a ≤ b)

theorem intLe_trans (a b c : Int) (h1 : intLe a b = true) (h2 : intLe b c = true) :
    intLe a c = true := by
  unfold intLe at *; simp_all; omega

theorem intLe_refl (a : Int) : intLe a a = true := by
  unfold intLe; simp

theorem intLe_total (a b : Int) : intLe a b = true ∨ intLe b a = true := by
  unfold intLe
  by_cases h : a ≤ b
  · left; simp [h]
  · right; simp; omega

theorem sort_int_sorted (l : List Int) : Sorted intLe (insertionSort intLe l) :=
  insertionSort_sorted intLe intLe_trans intLe_total l

end XDesign.Stdlib.Sort
