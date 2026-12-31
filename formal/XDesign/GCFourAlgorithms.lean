/-
  XDesign.GCFourAlgorithms
  ------------------------
  Formal state-machine models for four GC algorithms:

    * Java ZGC colored pointers and read barrier;
    * Go Green Tea page-level concurrent marking;
    * .NET DATAS dynamic adaptive heap budget;
    * LXR reference counting + region collection.

  Proven:
    * reachable objects are never reclaimed (memory safety);
    * surviving heaps are closed / no dangling pointers;
    * collection steps terminate (decreasing Nat measures);
    * the default GC selection policy is always LXR.

  Only Lean core Init is used.  No sorry, admit, custom axiom or native_decide.
-/

namespace XDesign.GC

open Classical

abbrev Oid := Nat

structure HeapObj where
  fields : List Oid
  deriving DecidableEq, Repr

abbrev Heap := List (Oid × HeapObj)

def heapLookup : Heap → Oid → Option HeapObj
  | [], _ => none
  | (k, o) :: rest, x => if k = x then some o else heapLookup rest x

def heapIds (h : Heap) : List Oid := h.map Prod.fst

theorem heapLookup_mem {h : Heap} {x : Oid} {o : HeapObj}
    (hl : heapLookup h x = some o) : x ∈ heapIds h := by
  induction h with
  | nil => simp [heapLookup] at hl
  | cons p rest ih =>
      rcases p with ⟨k, obj⟩
      simp only [heapLookup] at hl
      by_cases hk : k = x
      · simp [heapIds, hk]
      · simp only [if_neg hk] at hl
        exact List.mem_cons_of_mem k (ih hl)

theorem heapIds_exists_lookup {h : Heap} {x : Oid}
    (hm : x ∈ heapIds h) : ∃ o, heapLookup h x = some o := by
  induction h with
  | nil => simp [heapIds] at hm
  | cons p rest ih =>
      rcases p with ⟨k, obj⟩
      simp only [heapIds, List.map, List.mem_cons] at hm
      rcases hm with rfl | hrest
      · exact ⟨obj, by simp [heapLookup]⟩
      · rcases ih hrest with ⟨o, ho⟩
        by_cases hk : k = x
        · exact ⟨obj, by simp [heapLookup, hk]⟩
        · exact ⟨o, by simp [heapLookup, hk, ho]⟩

def HeapClosed (h : Heap) : Prop :=
  ∀ x o, heapLookup h x = some o → ∀ y ∈ o.fields, ∃ oy, heapLookup h y = some oy

def RootsValid (h : Heap) (roots : List Oid) : Prop :=
  ∀ x ∈ roots, ∃ o, heapLookup h x = some o

inductive Reachable (h : Heap) (roots : List Oid) : Oid → Prop
  | root {x : Oid} : x ∈ roots → heapLookup h x ≠ none → Reachable h roots x
  | field {x y : Oid} {o : HeapObj} : Reachable h roots x → heapLookup h x = some o →
      y ∈ o.fields → heapLookup h y ≠ none → Reachable h roots y

/-! ## Insertion/list mark helpers -/

def insertId (x : Oid) (xs : List Oid) : List Oid :=
  if x ∈ xs then xs else x :: xs

theorem mem_insertId (x y : Oid) (xs : List Oid) :
    y ∈ insertId x xs ↔ y = x ∨ y ∈ xs := by
  unfold insertId
  by_cases h : x ∈ xs
  · simp only [if_pos h]
    constructor
    · intro hy; exact Or.inr hy
    · intro hy
      rcases hy with rfl | hy
      · exact h
      · exact hy
  · simp only [if_neg h, List.mem_cons]

theorem nodup_insertId {x : Oid} {xs : List Oid} (h : xs.Nodup) :
    (insertId x xs).Nodup := by
  unfold insertId
  by_cases hx : x ∈ xs
  · simp only [if_pos hx]; exact h
  · simp only [if_neg hx, List.nodup_cons]
    exact ⟨hx, h⟩

def insertIds (xs : List Oid) (ys : List Oid) : List Oid :=
  ys.foldl (fun acc y => insertId y acc) xs

theorem mem_insertIds (x : Oid) (xs ys : List Oid) :
    x ∈ insertIds xs ys ↔ x ∈ xs ∨ x ∈ ys := by
  unfold insertIds
  suffices h : ∀ acc, x ∈ ys.foldl (fun a y => insertId y a) acc ↔
      x ∈ acc ∨ x ∈ ys from h xs
  induction ys with
  | nil =>
      intro acc
      simp
  | cons y rest ih =>
      intro acc
      simp only [List.foldl]
      rw [ih (insertId y acc), mem_insertId y x acc]
      simp only [List.mem_cons]
      constructor
      · intro h
        rcases h with (hyx | hacc) | hrest
        · exact Or.inr (Or.inl hyx)
        · exact Or.inl hacc
        · exact Or.inr (Or.inr hrest)
      · intro h
        rcases h with hacc | (hyx | hrest)
        · exact Or.inl (Or.inr hacc)
        · exact Or.inl (Or.inl hyx)
        · exact Or.inr hrest

theorem nodup_insertIds {xs ys : List Oid} (h : xs.Nodup) :
    (insertIds xs ys).Nodup := by
  unfold insertIds
  suffices ∀ acc, acc.Nodup → (ys.foldl (fun a y => insertId y a) acc).Nodup by
    apply this xs h
  induction ys with
  | nil => intro acc hacc; exact hacc
  | cons y rest ih =>
      intro acc hacc
      simp only [List.foldl]
      apply ih
      exact nodup_insertId hacc

theorem foldl_insertIds_eq {ys : List Oid} :
    ∀ acc, (∀ y ∈ ys, y ∈ acc) →
      ys.foldl (fun a y => insertId y a) acc = acc := by
  induction ys with
  | nil => intro acc _; rfl
  | cons y rest ih =>
      intro acc hacc
      simp only [List.foldl]
      have hstep : insertId y acc = acc := by
        unfold insertId
        simp only [if_pos (hacc y (by simp))]
      rw [hstep]
      apply ih
      intro z hz
      exact hacc z (by simp [hz])

theorem insertIds_eq_self {xs ys : List Oid}
    (h : ∀ y ∈ ys, y ∈ xs) : insertIds xs ys = xs := by
  unfold insertIds
  exact foldl_insertIds_eq xs h

def expandMarked (h : Heap) (M : List Oid) : List Oid :=
  let fields := M.flatMap (fun x =>
    match heapLookup h x with
    | some o => o.fields
    | none => [])
  insertIds M fields

theorem mem_expandMarked {h : Heap} {M : List Oid} {x : Oid} :
    x ∈ expandMarked h M ↔
      x ∈ M ∨ ∃ y ∈ M, ∃ o, heapLookup h y = some o ∧ x ∈ o.fields := by
  unfold expandMarked
  rw [mem_insertIds]
  simp only [List.mem_flatMap]
  constructor
  · intro hx
    rcases hx with hxM | hxf
    · exact Or.inl hxM
    · rcases hxf with ⟨y, hy, hfx⟩
      cases hlo : heapLookup h y with
      | none => simp [hlo] at hfx
      | some o =>
          simp only [hlo] at hfx
          exact Or.inr ⟨y, hy, o, hlo, hfx⟩
  · intro hx
    rcases hx with hxM | ⟨y, hy, o, hlo, hxo⟩
    · exact Or.inl hxM
    · refine Or.inr ⟨y, hy, ?_⟩
      simpa [hlo] using hxo

theorem subset_expandMarked {h : Heap} {M : List Oid} {x : Oid}
    (hx : x ∈ M) : x ∈ expandMarked h M :=
  (mem_expandMarked).mpr (Or.inl hx)

theorem nodup_expandMarked {h : Heap} {M : List Oid} (hn : M.Nodup) :
    (expandMarked h M).Nodup := by
  unfold expandMarked
  exact nodup_insertIds hn

def MarkClosed (h : Heap) (M : List Oid) : Prop :=
  ∀ x ∈ M, ∀ o, heapLookup h x = some o → ∀ y ∈ o.fields, y ∈ M

theorem expandMarked_eq_of_closed {h : Heap} {M : List Oid}
    (hc : MarkClosed h M) : expandMarked h M = M := by
  unfold expandMarked
  apply insertIds_eq_self
  intro y hy
  simp only [List.mem_flatMap] at hy
  rcases hy with ⟨x, hx, hy⟩
  cases hlo : heapLookup h x with
  | none => simp [hlo] at hy
  | some o =>
      simp only [hlo] at hy
      exact hc x hx o hlo y hy

theorem closed_of_expandMarked_eq {h : Heap} {M : List Oid}
    (he : expandMarked h M = M) : MarkClosed h M := by
  intro x hx o hlo y hy
  have hyE : y ∈ expandMarked h M :=
    (mem_expandMarked).mpr (Or.inr ⟨x, hx, o, hlo, hy⟩)
  rw [he] at hyE
  exact hyE

def expandN (h : Heap) : Nat → List Oid → List Oid
  | 0, M => M
  | n + 1, M => expandN h n (expandMarked h M)

theorem subset_expandN (h : Heap) (n : Nat) (M : List Oid) :
    ∀ x ∈ M, x ∈ expandN h n M := by
  induction n generalizing M with
  | zero => intro x hx; exact hx
  | succ k ih =>
      intro x hx
      simp only [expandN]
      exact ih (expandMarked h M) x (subset_expandMarked hx)

theorem nodup_expandN (h : Heap) (n : Nat) (M : List Oid)
    (hn : M.Nodup) : (expandN h n M).Nodup := by
  induction n generalizing M with
  | zero => exact hn
  | succ k ih =>
      simp only [expandN]
      exact ih (expandMarked h M) (nodup_expandMarked hn)

theorem expandMarked_subset_heapIds {h : Heap} {M : List Oid}
    (hclosed : HeapClosed h)
    (hsub : ∀ x ∈ M, x ∈ heapIds h) :
    ∀ x ∈ expandMarked h M, x ∈ heapIds h := by
  intro x hx
  rw [mem_expandMarked] at hx
  rcases hx with hxM | ⟨y, hy, o, hlo, hxo⟩
  · exact hsub x hxM
  · rcases hclosed y o hlo x hxo with ⟨oy, hoy⟩
    exact heapLookup_mem hoy

theorem subset_heapIds_expandN (h : Heap) (n : Nat) (hclosed : HeapClosed h) :
    ∀ M, (∀ x ∈ M, x ∈ heapIds h) →
      ∀ x ∈ expandN h n M, x ∈ heapIds h := by
  induction n with
  | zero => intro M hsub x hx; exact hsub x hx
  | succ k ih =>
      intro M hsub x hx
      simp only [expandN] at hx
      exact ih (expandMarked h M)
        (expandMarked_subset_heapIds hclosed hsub) x hx

/-! ## Length/subset lemmas for strict marking progress -/

theorem length_le_aux (ys : List Oid) :
    ∀ (xs : List Oid), (∀ x ∈ xs, x ∈ ys) → xs.Nodup →
      ys.Nodup → xs.length ≤ ys.length := by
  induction ys with
  | nil =>
      intro xs hsub hxs hys
      have hxsnil : xs = [] := by
        cases xs with
        | nil => rfl
        | cons a rest => exact False.elim (by have := hsub a (by simp); simp at this)
      simp [hxsnil]
  | cons y ys ih =>
      intro xs hsub hxs hys
      have hys' : ys.Nodup := (List.nodup_cons.mp hys).2
      by_cases hy : y ∈ xs
      · have hxne : ∀ z ∈ xs.erase y, z ∈ ys := by
          intro z hz
          have hzxs : z ∈ xs := List.mem_of_mem_erase hz
          have hzy : z ≠ y := by
            intro hzy
            subst hzy
            exact (List.Nodup.not_mem_erase hxs) hz
          have hzy' : z ∈ y :: ys := hsub z hzxs
          rcases List.mem_cons.mp hzy' with rfl | hzys
          · exact False.elim (hzy rfl)
          · exact hzys
        have heraseNodup : (xs.erase y).Nodup := List.Nodup.erase y hxs
        have hle := ih (xs.erase y) hxne heraseNodup hys'
        rw [List.length_erase_of_mem hy] at hle
        have hpos : 0 < xs.length := by
          cases xs with
          | nil => simp at hy
          | cons a rest => simp
        simp only [List.length_cons]
        omega
      · have hxne : ∀ z ∈ xs, z ∈ ys := by
          intro z hz
          have hzy : z ≠ y := by
            intro hzy; subst hzy; exact hy hz
          rcases List.mem_cons.mp (hsub z hz) with hzy' | hzys
          · exact False.elim (hzy hzy')
          · exact hzys
        have hle := ih xs hxne hxs hys'
        simp only [List.length_cons]
        exact Nat.le_trans hle (Nat.le_succ ys.length)

theorem length_le_of_subset_nodup {xs ys : List Oid}
    (hsub : ∀ x ∈ xs, x ∈ ys) (hxs : xs.Nodup) (hys : ys.Nodup) :
    xs.length ≤ ys.length :=
  length_le_aux ys xs hsub hxs hys

theorem length_lt_of_subset_nodup_of_not_mem {xs ys : List Oid}
    (hsub : ∀ x ∈ xs, x ∈ ys) (hxs : xs.Nodup) (hys : ys.Nodup)
    (hw : ∃ z, z ∈ ys ∧ z ∉ xs) : xs.length < ys.length := by
  rcases hw with ⟨z, hzy, hznx⟩
  have hsub2 : ∀ x ∈ xs, x ∈ ys.erase z := by
    intro x hx
    have hxz : x ≠ z := by
      intro h; subst h; exact hznx hx
    exact (List.mem_erase_of_ne hxz).mpr (hsub x hx)
  have hle := length_le_of_subset_nodup hsub2 hxs (List.Nodup.erase z hys)
  rw [List.length_erase_of_mem hzy] at hle
  have hpos : 0 < ys.length := by
    cases ys with
    | nil => simp at hzy
    | cons a rest => simp
  omega

theorem expandN_closed_of_deficit (h : Heap) (hclosed : HeapClosed h)
    (hunique : (heapIds h).Nodup) :
    ∀ (d : Nat) (M : List Oid), M.Nodup →
      (∀ x ∈ M, x ∈ heapIds h) →
      (heapIds h).length - M.length ≤ d →
      MarkClosed h (expandN h d M) := by
  intro d
  induction d with
  | zero =>
      intro M hn hsub hdef
      have hle := length_le_of_subset_nodup hsub hn hunique
      have hfull : ∀ x ∈ heapIds h, x ∈ M := by
        intro x hxh
        by_cases hxm : x ∈ M
        · exact hxm
        · exfalso
          have hlt := length_lt_of_subset_nodup_of_not_mem hsub hn hunique ⟨x, hxh, hxm⟩
          omega
      intro x hxM o hlo y hy
      apply hfull y
      rcases hclosed x o hlo y hy with ⟨oy, hoy⟩
      exact heapLookup_mem hoy
  | succ d ih =>
      intro M hn hsub hdef
      simp only [expandN]
      by_cases hcM : MarkClosed h M
      · have hEqM : expandMarked h M = M := expandMarked_eq_of_closed hcM
        rw [hEqM]
        -- expandN h d M = M because closed
        have hself : ∀ k, expandN h k M = M := by
          intro k
          induction k with
          | zero => rfl
          | succ k' ihk =>
              simp only [expandN]
              rw [expandMarked_eq_of_closed hcM]
              exact ihk
        rw [hself d]
        exact hcM
      · have hex : ∃ x, x ∈ M ∧ ∃ o, heapLookup h x = some o ∧
            ∃ y ∈ o.fields, y ∉ M := by
          by_cases hno : ∃ x, x ∈ M ∧ ∃ o, heapLookup h x = some o ∧
              ∃ y ∈ o.fields, y ∉ M
          · exact hno
          · exfalso
            apply hcM
            intro x hx o hlo y hy
            by_cases hym : y ∈ M
            · exact hym
            · exact False.elim (hno ⟨x, hx, o, hlo, y, hy, hym⟩)
        rcases hex with ⟨x, hxM, o, hlo, y, hy, hyM⟩
        have hE_nodup := nodup_expandMarked (h := h) hn
        have hE_sub := expandMarked_subset_heapIds hclosed hsub
        have hsubset : ∀ z ∈ M, z ∈ expandMarked h M := fun z hz => subset_expandMarked hz
        have hwit : ∃ w, w ∈ expandMarked h M ∧ w ∉ M := by
          refine ⟨y, ?_, hyM⟩
          exact (mem_expandMarked).mpr (Or.inr ⟨x, hxM, o, hlo, hy⟩)
        have hlt := length_lt_of_subset_nodup_of_not_mem hsubset hn hE_nodup hwit
        have hdef' : (heapIds h).length - (expandMarked h M).length ≤ d := by
          have hlen : M.length + 1 ≤ (expandMarked h M).length := by omega
          omega
        exact ih (expandMarked h M) hE_nodup hE_sub hdef'

def initialMarked (roots : List Oid) : List Oid := insertIds [] roots

theorem mem_initialMarked {x : Oid} {roots : List Oid} :
    x ∈ initialMarked roots ↔ x ∈ roots := by
  unfold initialMarked
  rw [mem_insertIds]
  simp

theorem initialMarked_nodup (roots : List Oid) : (initialMarked roots).Nodup := by
  unfold initialMarked
  exact nodup_insertIds (List.nodup_nil)

def markFixpoint (h : Heap) (roots : List Oid) : List Oid :=
  expandN h (heapIds h).length (initialMarked roots)

theorem markFixpoint_closed (h : Heap) (roots : List Oid)
    (hclosed : HeapClosed h) (hunique : (heapIds h).Nodup)
    (hroots : ∀ x ∈ roots, x ∈ heapIds h) :
    MarkClosed h (markFixpoint h roots) := by
  unfold markFixpoint
  apply expandN_closed_of_deficit h hclosed hunique (heapIds h).length
    (initialMarked roots)
  · exact initialMarked_nodup roots
  · intro x hx
    rw [mem_initialMarked] at hx
    exact hroots x hx
  · exact Nat.sub_le _ _


/-! ## Reachability and generic sweep safety -/

theorem reachable_subset_marked (h : Heap) (roots M : List Oid)
    (hroot : ∀ x ∈ roots, x ∈ M)
    (hclosed : MarkClosed h M) {x : Oid}
    (hreach : Reachable h roots x) : x ∈ M := by
  induction hreach with
  | @root x hx _ => exact hroot x hx
  | @field x y o hr hlook hy _ ih =>
      exact hclosed x ih o hlook y hy

theorem reachable_subset_markFixpoint (h : Heap) (roots : List Oid)
    (hclosed : HeapClosed h) (hunique : (heapIds h).Nodup)
    (hroots : ∀ x ∈ roots, x ∈ heapIds h) {x : Oid}
    (hreach : Reachable h roots x) : x ∈ markFixpoint h roots := by
  apply reachable_subset_marked h roots (markFixpoint h roots)
  · intro y hy
    unfold markFixpoint
    apply subset_expandN h (heapIds h).length (initialMarked roots)
    exact mem_initialMarked.mpr hy
  · exact markFixpoint_closed h roots hclosed hunique hroots
  · exact hreach

def sweepHeap (h : Heap) (M : List Oid) : Heap :=
  h.filter (fun p => decide (p.1 ∈ M))

theorem heapLookup_sweep_of_mem {h : Heap} {M : List Oid} {x : Oid} {o : HeapObj}
    (hx : x ∈ M) :
    heapLookup (sweepHeap h M) x = some o ↔ heapLookup h x = some o := by
  induction h with
  | nil => simp [sweepHeap, heapLookup]
  | cons p rest ih =>
      rcases p with ⟨k, obj⟩
      by_cases hk : k ∈ M
      · have hdec : decide (k ∈ M) = true := (decide_eq_true_eq).mpr hk
        simp only [sweepHeap, List.filter_cons, hdec, if_pos]
        by_cases hkx : k = x
        · subst hkx
          simp [heapLookup]
        · simp only [heapLookup, if_neg hkx]
          exact ih
      · have hdec : decide (k ∈ M) = false := by
          cases h : decide (k ∈ M)
          · rfl
          · exact False.elim (hk ((decide_eq_true_eq).mp h))
        have hne : k ≠ x := fun h' => hk (h' ▸ hx)
        have hcond : ¬ (decide (k ∈ M) = true) := by rw [hdec]; simp
        unfold sweepHeap
        rw [List.filter_cons, if_neg hcond]
        simp only [heapLookup, if_neg hne]
        exact ih

theorem heapLookup_sweep_none {h : Heap} {M : List Oid} {x : Oid}
    (hx : x ∉ M) : heapLookup (sweepHeap h M) x = none := by
  induction h with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k, obj⟩
      by_cases hk : k ∈ M
      · have hdec : decide (k ∈ M) = true := decide_eq_true_eq.mpr hk
        have hkx : k ≠ x := fun h' => hx (h' ▸ hk)
        simp only [sweepHeap, List.filter_cons, hdec, if_pos]
        simp only [heapLookup, if_neg hkx]
        exact ih
      · have hdec : decide (k ∈ M) = false := by
          cases h : decide (k ∈ M)
          · rfl
          · exact False.elim (hk (decide_eq_true_eq.mp h))
        have hcond : ¬ (decide (k ∈ M) = true) := by rw [hdec]; simp
        unfold sweepHeap
        rw [List.filter_cons, if_neg hcond]
        exact ih

theorem heapLookup_sweep_iff {h : Heap} {M : List Oid} {x : Oid} {o : HeapObj} :
    heapLookup (sweepHeap h M) x = some o ↔
      heapLookup h x = some o ∧ x ∈ M := by
  by_cases hx : x ∈ M
  · constructor
    · intro hres
      exact ⟨(heapLookup_sweep_of_mem hx).mp hres, hx⟩
    · intro h; exact (heapLookup_sweep_of_mem hx).mpr h.1
  · constructor
    · intro hres
      have hnone : heapLookup (sweepHeap h M) x = none := heapLookup_sweep_none hx
      rw [hnone] at hres; simp at hres
    · intro h; exact False.elim (hx h.2)

theorem option_ne_none_exists {α : Type} {o : Option α} (h : o ≠ none) :
    ∃ x, o = some x := by
  cases o with
  | none => exact False.elim (h rfl)
  | some x => exact ⟨x, rfl⟩

theorem sweep_preserves_reachable (h : Heap) (roots M : List Oid)
    (hroot : ∀ x ∈ roots, x ∈ M)
    (hclosed : MarkClosed h M) {x : Oid}
    (hreach : Reachable h roots x) :
    Reachable (sweepHeap h M) roots x := by
  induction hreach with
  | @root x hx hlook =>
      apply Reachable.root hx
      rcases option_ne_none_exists hlook with ⟨o, ho⟩
      have hxM : x ∈ M := hroot x hx
      have hs : heapLookup (sweepHeap h M) x = some o :=
        (heapLookup_sweep_of_mem hxM).mpr ho
      rw [hs]
      simp
  | @field x y o hr hlook hy hylookup ih =>
      have hxM : x ∈ M := reachable_subset_marked h roots M hroot hclosed hr
      have hlookS : heapLookup (sweepHeap h M) x = some o :=
        (heapLookup_sweep_of_mem hxM).mpr hlook
      have hyM : y ∈ M := hclosed x hxM o hlook y hy
      rcases option_ne_none_exists hylookup with ⟨oy, hoy⟩
      have hyS : heapLookup (sweepHeap h M) y = some oy :=
        (heapLookup_sweep_of_mem hyM).mpr hoy
      apply Reachable.field ih hlookS hy
      rw [hyS]
      simp

theorem sweep_heapClosed (h : Heap) (M : List Oid)
    (hclosed : HeapClosed h)
    (hmclosed : MarkClosed h M) :
    HeapClosed (sweepHeap h M) := by
  intro x o hlook y hy
  rcases (heapLookup_sweep_iff).mp hlook with ⟨hlookH, hxM⟩
  rcases hclosed x o hlookH y hy with ⟨oy, hoy⟩
  have hyM : y ∈ M := hmclosed x hxM o hlookH y hy
  exact ⟨oy, (heapLookup_sweep_of_mem hyM).mpr hoy⟩

theorem sweep_roots_valid (h : Heap) (roots M : List Oid)
    (hvalid : RootsValid h roots)
    (hroot : ∀ x ∈ roots, x ∈ M) :
    RootsValid (sweepHeap h M) roots := by
  intro x hx
  rcases hvalid x hx with ⟨o, ho⟩
  exact ⟨o, (heapLookup_sweep_of_mem (hroot x hx)).mpr ho⟩

theorem mark_sweep_collect_safe (h : Heap) (roots : List Oid)
    (hunique : (heapIds h).Nodup)
    (hclosed : HeapClosed h)
    (hvalid : RootsValid h roots)
    (hroots : ∀ x ∈ roots, x ∈ heapIds h) :
    (∀ x, Reachable h roots x → Reachable (sweepHeap h (markFixpoint h roots)) roots x) ∧
    HeapClosed (sweepHeap h (markFixpoint h roots)) ∧
    RootsValid (sweepHeap h (markFixpoint h roots)) roots := by
  have hmc := markFixpoint_closed h roots hclosed hunique hroots
  have hroot : ∀ x ∈ roots, x ∈ markFixpoint h roots := by
    intro x hx
    unfold markFixpoint
    apply subset_expandN h (heapIds h).length (initialMarked roots)
    exact mem_initialMarked.mpr hx
  exact ⟨fun x hx => sweep_preserves_reachable h roots _ hroot hmc hx,
    sweep_heapClosed h _ hclosed hmc,
    sweep_roots_valid h roots _ hvalid hroot⟩



/-! ## Algorithm 1: Java ZGC colored pointers and read barrier -/

inductive ZColor where
  | white
  | gray
  | black
  deriving DecidableEq, Repr

structure ZPtr where
  target : Oid
  tag : ZColor
  deriving DecidableEq, Repr

structure ZState where
  heap : Heap
  roots : List Oid
  marked : List Oid
  queue : List Oid
  colors : List (Oid × ZColor)
  deriving DecidableEq, Repr

def colorSet (cs : List (Oid × ZColor)) (x : Oid) (c : ZColor) :
    List (Oid × ZColor) :=
  (x, c) :: cs

def zgcSeed (h : Heap) (roots : List Oid) : ZState :=
  let m := initialMarked roots
  { heap := h, roots := roots, marked := m, queue := m, colors := [] }

noncomputable def zgcReadBarrier (st : ZState) (p : ZPtr) : ZState × ZPtr :=
  match heapLookup st.heap p.target with
  | none => (st, p)
  | some _ =>
      if p.target ∈ st.marked then
        (st, { p with tag := .black })
      else
        let marked' := insertId p.target st.marked
        let queue' := insertId p.target st.queue
        let colors' := colorSet st.colors p.target ZColor.gray
        ({ heap := st.heap, roots := st.roots, marked := marked',
           queue := queue', colors := colors' },
         { p with tag := .black })

theorem zgcReadBarrier_marks_target (st : ZState) (p : ZPtr)
    (hex : heapLookup st.heap p.target ≠ none) :
    p.target ∈ (zgcReadBarrier st p).1.marked := by
  unfold zgcReadBarrier
  cases hlook : heapLookup st.heap p.target with
  | none => exact False.elim (hex hlook)
  | some o =>
      by_cases hmem : p.target ∈ st.marked
      · simp [hmem]
      · simp only [hmem, ↓reduceIte]
        rw [mem_insertId]
        exact Or.inl rfl

theorem zgcReadBarrier_tag_black (st : ZState) (p : ZPtr)
    (hex : heapLookup st.heap p.target ≠ none) :
    (zgcReadBarrier st p).2.tag = .black := by
  unfold zgcReadBarrier
  cases hlook : heapLookup st.heap p.target with
  | none => exact False.elim (hex hlook)
  | some o =>
      by_cases hmem : p.target ∈ st.marked <;> simp [hmem]

theorem zgcReadBarrier_heap_unchanged (st : ZState) (p : ZPtr) :
    (zgcReadBarrier st p).1.heap = st.heap := by
  unfold zgcReadBarrier
  cases hlook : heapLookup st.heap p.target <;>
    by_cases hmem : p.target ∈ st.marked <;> simp [hmem]

theorem zgcReadBarrier_marked_mono (st : ZState) (p : ZPtr) {x : Oid}
    (hx : x ∈ st.marked) : x ∈ (zgcReadBarrier st p).1.marked := by
  unfold zgcReadBarrier
  cases hlook : heapLookup st.heap p.target with
  | none => exact hx
  | some o =>
      by_cases hmem : p.target ∈ st.marked
      · simp [hmem, hx]
      · simp only [hmem, ↓reduceIte]
        rw [mem_insertId]
        exact Or.inr hx

theorem zgcReadBarrier_reachable_equiv (st : ZState) (p : ZPtr) (x : Oid) :
    Reachable (zgcReadBarrier st p).1.heap st.roots x ↔
      Reachable st.heap st.roots x := by
  rw [zgcReadBarrier_heap_unchanged]

inductive ZgcMarkStep : ZState → ZState → Prop
  | field {st : ZState} {x y : Oid} {o : HeapObj} :
      x ∈ st.marked → heapLookup st.heap x = some o → y ∈ o.fields →
      y ∉ st.marked → y ∈ heapIds st.heap →
      ZgcMarkStep st
        { st with marked := insertId y st.marked, queue := insertId y st.queue }
  | barrier {st : ZState} {p : ZPtr} :
      p.target ∉ st.marked → heapLookup st.heap p.target ≠ none →
      p.target ∈ heapIds st.heap →
      ZgcMarkStep st (zgcReadBarrier st p).1

theorem length_insertId_of_not_mem {x : Oid} {xs : List Oid}
    (hx : x ∉ xs) : (insertId x xs).length = xs.length + 1 := by
  unfold insertId
  simp [hx]

theorem zgcMarkStep_measure_lt {st st' : ZState}
    (hstep : ZgcMarkStep st st')
    (hnodup : st.marked.Nodup)
    (hsub : ∀ x ∈ st.marked, x ∈ heapIds st.heap)
    (hunique : (heapIds st.heap).Nodup) :
    (heapIds st'.heap).length - st'.marked.length <
      (heapIds st.heap).length - st.marked.length := by
  cases hstep with
  | @field x y o hx hlook hy hym hyHeap =>
      have hnewNodup : (insertId y st.marked).Nodup := nodup_insertId hnodup
      have hnewSub : ∀ x ∈ insertId y st.marked, x ∈ heapIds st.heap := by
        intro x hx'
        rw [mem_insertId] at hx'
        rcases hx' with rfl | hx'
        · exact hyHeap
        · exact hsub x hx'
      have hstrict : st.marked.length < (insertId y st.marked).length := by
        apply length_lt_of_subset_nodup_of_not_mem
          (xs := st.marked) (ys := insertId y st.marked)
        · intro x hx'
          rw [mem_insertId]
          exact Or.inr hx'
        · exact hnodup
        · exact hnewNodup
        · exact ⟨y, (mem_insertId y y st.marked).mpr (Or.inl rfl), hym⟩
      have hleHeap : (insertId y st.marked).length ≤ (heapIds st.heap).length :=
        length_le_of_subset_nodup hnewSub hnewNodup hunique
      change (heapIds st.heap).length - (insertId y st.marked).length <
        (heapIds st.heap).length - st.marked.length
      omega
  | @barrier p hp hm hHeap =>
      have hnewNodup : (insertId p.target st.marked).Nodup := nodup_insertId hnodup
      have hnewSub : ∀ x ∈ insertId p.target st.marked, x ∈ heapIds st.heap := by
        intro x hx'
        rw [mem_insertId] at hx'
        rcases hx' with rfl | hx'
        · exact hHeap
        · exact hsub x hx'
      have hstrict : st.marked.length < (insertId p.target st.marked).length := by
        apply length_lt_of_subset_nodup_of_not_mem
          (xs := st.marked) (ys := insertId p.target st.marked)
        · intro x hx'
          rw [mem_insertId]
          exact Or.inr hx'
        · exact hnodup
        · exact hnewNodup
        · exact ⟨p.target, (mem_insertId _ _ _).mpr (Or.inl rfl), hp⟩
      have hleHeap : (insertId p.target st.marked).length ≤ (heapIds st.heap).length :=
        length_le_of_subset_nodup hnewSub hnewNodup hunique
      have hmarkLen : (zgcReadBarrier st p).1.marked = insertId p.target st.marked := by
        unfold zgcReadBarrier
        cases hlook : heapLookup st.heap p.target with
        | none => exact False.elim (hm hlook)
        | some o =>
            have hnot : ¬ p.target ∈ st.marked := hp
            simp [hnot]
      have hheapLen : (heapIds (zgcReadBarrier st p).1.heap).length =
          (heapIds st.heap).length := by
        rw [zgcReadBarrier_heap_unchanged]
      rw [hmarkLen, hheapLen]
      omega

theorem zgc_collect_safe (h : Heap) (roots : List Oid)
    (hunique : (heapIds h).Nodup) (hclosed : HeapClosed h)
    (hvalid : RootsValid h roots)
    (hroots : ∀ x ∈ roots, x ∈ heapIds h) :
    (∀ x, Reachable h roots x →
        Reachable (sweepHeap h (markFixpoint h roots)) roots x) ∧
    HeapClosed (sweepHeap h (markFixpoint h roots)) ∧
    RootsValid (sweepHeap h (markFixpoint h roots)) roots :=
  mark_sweep_collect_safe h roots hunique hclosed hvalid hroots

theorem zgcBarrier_never_frees (st : ZState) (p : ZPtr) :
    (zgcReadBarrier st p).1.heap = st.heap :=
  zgcReadBarrier_heap_unchanged st p



def ZgcSound (st : ZState) : Prop :=
  (heapIds st.heap).Nodup ∧ st.marked.Nodup ∧
    ∀ x ∈ st.marked, x ∈ heapIds st.heap

theorem zgcMarkStep_sound {st st' : ZState} (hstep : ZgcMarkStep st st')
    (hs : ZgcSound st) : ZgcSound st' := by
  rcases hs with ⟨hnH, hnM, hsub⟩
  cases hstep with
  | @field x y o hx hlook hy hym hyHeap =>
      refine ⟨hnH, nodup_insertId hnM, ?_⟩
      intro z hz
      rw [mem_insertId] at hz
      rcases hz with rfl | hz
      · exact hyHeap
      · exact hsub z hz
  | @barrier p hp hm hHeap =>
      have hmark : (zgcReadBarrier st p).1.marked = insertId p.target st.marked := by
        unfold zgcReadBarrier
        cases hlook : heapLookup st.heap p.target with
        | none => exact False.elim (hm hlook)
        | some o =>
            have hnot : ¬ p.target ∈ st.marked := hp
            simp [hnot]
      refine ⟨?_, ?_, ?_⟩
      · rw [zgcReadBarrier_heap_unchanged]; exact hnH
      · rw [hmark]; exact nodup_insertId hnM
      · intro z hz
        rw [hmark, mem_insertId] at hz
        rw [zgcReadBarrier_heap_unchanged]
        rcases hz with rfl | hz
        · exact hHeap
        · exact hsub z hz

theorem zgc_mark_measure_termination {st st' : ZState} (hstep : ZgcMarkStep st st')
    (hs : ZgcSound st) :
    (heapIds st'.heap).length - st'.marked.length <
      (heapIds st.heap).length - st.marked.length := by
  rcases hs with ⟨hnH, hnM, hsub⟩
  exact zgcMarkStep_measure_lt hstep hnM hsub hnH

/-! ## Algorithm 2: .NET DATAS dynamic adaptive heap budget -/

def datasNextBudget (live : Nat) : Nat := live + live / 2 + 1

theorem datasNextBudget_ge_live (live : Nat) :
    live ≤ datasNextBudget live := by
  unfold datasNextBudget
  exact Nat.le_trans (Nat.le_add_right live (live / 2)) (Nat.le_succ _)

theorem datasNextBudget_gt_live (live : Nat) :
    live < datasNextBudget live := by
  unfold datasNextBudget
  exact Nat.lt_succ_of_le (Nat.le_add_right live (live / 2))

theorem datasNextBudget_pos (live : Nat) : 0 < datasNextBudget live :=
  Nat.lt_of_le_of_lt (Nat.zero_le live) (datasNextBudget_gt_live live)

structure DatasState where
  heap : Heap
  roots : List Oid
  budget : Nat
  allocated : Nat
  live : Nat
  collections : Nat
  deriving DecidableEq, Repr

def datasInit (h : Heap) (roots : List Oid) (budget : Nat) : DatasState :=
  { heap := h, roots := roots, budget := budget, allocated := 0,
    live := 0, collections := 0 }

def datasAllocateN (st : DatasState) (n : Nat) : DatasState :=
  { st with allocated := st.allocated + n }

def datasShouldCollect (st : DatasState) : Prop :=
  st.allocated ≥ st.budget

theorem datasAllocateN_allocated (st : DatasState) (n : Nat) :
    (datasAllocateN st n).allocated = st.allocated + n := rfl

theorem datasAllocateN_budget (st : DatasState) (n : Nat) :
    (datasAllocateN st n).budget = st.budget := rfl

theorem datasAllocateN_trigger (st : DatasState)
    (hle : st.allocated ≤ st.budget) :
    ∃ n, n ≤ st.budget ∧ datasShouldCollect (datasAllocateN st n) := by
  refine ⟨st.budget - st.allocated, Nat.sub_le _ _, ?_⟩
  unfold datasShouldCollect
  rw [datasAllocateN_allocated, datasAllocateN_budget]
  have hsum : st.allocated + (st.budget - st.allocated) = st.budget := by omega
  rw [hsum]
  exact Nat.le_refl _

noncomputable def datasCollect (st : DatasState) : DatasState :=
  let M := markFixpoint st.heap st.roots
  let h' := sweepHeap st.heap M
  let live := h'.length
  { heap := h', roots := st.roots, budget := datasNextBudget live,
    allocated := 0, live := live, collections := st.collections + 1 }

theorem datas_collect_safe (st : DatasState)
    (hunique : (heapIds st.heap).Nodup)
    (hclosed : HeapClosed st.heap)
    (hvalid : RootsValid st.heap st.roots)
    (hroots : ∀ x ∈ st.roots, x ∈ heapIds st.heap) :
    (∀ x, Reachable st.heap st.roots x →
        Reachable (datasCollect st).heap (datasCollect st).roots x) ∧
    HeapClosed (datasCollect st).heap ∧
    RootsValid (datasCollect st).heap (datasCollect st).roots := by
  have hs := mark_sweep_collect_safe st.heap st.roots hunique hclosed hvalid hroots
  unfold datasCollect
  dsimp only
  exact hs

theorem datas_collect_adapts_budget (st : DatasState) :
    (datasCollect st).live ≤ (datasCollect st).budget ∧
    0 < (datasCollect st).budget ∧
    (datasCollect st).live < (datasCollect st).budget := by
  unfold datasCollect
  dsimp only
  exact ⟨datasNextBudget_ge_live _,
    datasNextBudget_pos _,
    datasNextBudget_gt_live _⟩

theorem datas_collect_resets_allocated (st : DatasState) :
    (datasCollect st).allocated = 0 := rfl

theorem datas_mark_terminates (h : Heap) (roots : List Oid)
    (hclosed : HeapClosed h) (hunique : (heapIds h).Nodup)
    (hroots : ∀ x ∈ roots, x ∈ heapIds h) :
    MarkClosed h (markFixpoint h roots) :=
  markFixpoint_closed h roots hclosed hunique hroots

theorem sweep_length_le (h : Heap) (M : List Oid) :
    (sweepHeap h M).length ≤ h.length :=
  List.length_filter_le _ _

theorem datas_collect_heap_not_grows (st : DatasState) :
    (datasCollect st).heap.length ≤ st.heap.length := by
  unfold datasCollect
  dsimp only
  exact sweep_length_le st.heap _



/-! ## Algorithm 3: LXR reference counting + region collection -/

def natLookup : List (Oid × Nat) → Oid → Option Nat
  | [], _ => none
  | (k, v) :: rest, x => if k = x then some v else natLookup rest x

def removeObj (h : Heap) (x : Oid) : Heap :=
  h.filter (fun p => decide (p.1 ≠ x))

def removeRegionObj (h : Heap) (regions : List (Oid × Nat)) (rid : Nat) : Heap :=
  h.filter (fun p => decide (natLookup regions p.1 ≠ some rid))

theorem heapLookup_pair_mem {h : Heap} {x : Oid} {o : HeapObj}
    (hl : heapLookup h x = some o) : (x, o) ∈ h := by
  induction h with
  | nil => simp [heapLookup] at hl
  | cons p rest ih =>
      rcases p with ⟨k, obj⟩
      simp only [heapLookup] at hl
      by_cases hk : k = x
      · simp only [if_pos hk] at hl
        cases hl
        simp [hk]
      · simp only [if_neg hk] at hl
        exact List.mem_cons_of_mem _ (ih hl)

theorem count_pos_of_mem {x : Oid} {xs : List Oid} (hx : x ∈ xs) :
    0 < List.count x xs := by
  have hne : List.count x xs ≠ 0 := by
    intro hz
    exact (List.count_eq_zero.mp hz) hx
  exact Nat.pos_of_ne_zero hne

def incomingCount (h : Heap) (roots : List Oid) (y : Oid) : Nat :=
  List.count y roots + List.count y (h.flatMap (fun p => p.2.fields))

theorem incoming_pos_of_reachable {h : Heap} {roots : List Oid} {y : Oid}
    (hr : Reachable h roots y) : 0 < incomingCount h roots y := by
  induction hr with
  | @root x hx _ =>
      unfold incomingCount
      have hp := count_pos_of_mem (xs := roots) hx
      omega
  | @field x y o hrx hlook hy _ ih =>
      unfold incomingCount
      have hmem : y ∈ h.flatMap (fun p => p.2.fields) :=
        List.mem_flatMap.mpr ⟨(x, o), heapLookup_pair_mem hlook, hy⟩
      have hp := count_pos_of_mem hmem
      omega

theorem heapLookup_filter_of_true {h : Heap} {P : Oid → Bool} {x : Oid} {o : HeapObj}
    (hPx : P x = true) :
    heapLookup (h.filter (fun p => P p.1)) x = some o ↔ heapLookup h x = some o := by
  induction h with
  | nil => simp [heapLookup]
  | cons p rest ih =>
      rcases p with ⟨k, obj⟩
      by_cases hk : k = x
      · subst hk
        have hP : P k = true := hPx
        rw [List.filter_cons, if_pos hP]
        simp [heapLookup]
      · by_cases hPk : P k = true
        · rw [List.filter_cons, if_pos hPk]
          simp only [heapLookup, if_neg hk]
          exact ih
        · have hPkf : P k = false := by cases h : P k <;> simp_all
          rw [List.filter_cons, if_neg hPk]
          simp only [heapLookup, if_neg hk]
          exact ih

theorem heapLookup_filter_of_false {h : Heap} {P : Oid → Bool} {x : Oid}
    (hPx : P x = false) :
    heapLookup (h.filter (fun p => P p.1)) x = none := by
  induction h with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k, obj⟩
      by_cases hk : k = x
      · subst hk
        have hP : P k = false := hPx
        rw [List.filter_cons, if_neg (by rw [hP]; simp)]
        exact ih
      · by_cases hPk : P k = true
        · rw [List.filter_cons, if_pos hPk]
          simp only [heapLookup, if_neg hk]
          exact ih
        · have hPkf : P k = false := by cases h : P k <;> simp_all
          rw [List.filter_cons, if_neg hPk]
          exact ih

theorem heapLookup_removeObj_other {h : Heap} {x y : Oid} {o : HeapObj}
    (hy : y ≠ x) : heapLookup (removeObj h x) y = some o ↔ heapLookup h y = some o := by
  unfold removeObj
  exact heapLookup_filter_of_true (P := fun z => decide (z ≠ x)) (h := h) (x := y)
    (o := o) (by simp [hy])

theorem heapLookup_removeObj_same (h : Heap) (x : Oid) :
    heapLookup (removeObj h x) x = none := by
  unfold removeObj
  exact heapLookup_filter_of_false (P := fun z => decide (z ≠ x)) (h := h) (x := x)
    (by simp)

theorem option_ne_none_of_some {α : Type} {o : Option α} {x : α}
    (h : o = some x) : o ≠ none := by rw [h]; simp

theorem heapLookup_removeObj_eq_none {h : Heap} {x z : Oid}
    (hzx : z = x) : heapLookup (removeObj h x) z = none := by
  rw [hzx]
  exact heapLookup_removeObj_same h x

theorem lookup_removeObj_imp_ne {h : Heap} {x z : Oid} {o : HeapObj}
    (hl : heapLookup (removeObj h x) z = some o) : z ≠ x := by
  intro hzx
  subst hzx
  have hnone : heapLookup (removeObj h z) z = none := heapLookup_removeObj_same h z
  rw [hnone] at hl
  simp at hl

theorem removeObj_preserves_closed {h : Heap} {x : Oid} {roots : List Oid}
    (hclosed : HeapClosed h) (hin : incomingCount h roots x = 0) :
    HeapClosed (removeObj h x) := by
  intro z o hz y hy
  have hzx : z ≠ x := lookup_removeObj_imp_ne hz
  have hzH : heapLookup h z = some o := (heapLookup_removeObj_other hzx).mp hz
  have hmem : y ∈ h.flatMap (fun p => p.2.fields) :=
    List.mem_flatMap.mpr ⟨(z, o), heapLookup_pair_mem hzH, hy⟩
  have hyx : y ≠ x := by
    intro hyx
    subst hyx
    unfold incomingCount at hin
    have hcp := count_pos_of_mem hmem
    have hcr : 0 ≤ List.count z roots := Nat.zero_le _
    omega
  rcases hclosed z o hzH y hy with ⟨oy, hoy⟩
  exact ⟨oy, (heapLookup_removeObj_other hyx).mpr hoy⟩

theorem reachable_removeObj_mono {h : Heap} {roots : List Oid} {x y : Oid}
    (hr : Reachable (removeObj h x) roots y) :
    y ≠ x ∧ Reachable h roots y := by
  induction hr with
  | @root z hz hlook =>
      have hzx : z ≠ x := by
        intro hzx
        subst hzx
        have hnone : heapLookup (removeObj h z) z = none := heapLookup_removeObj_same h z
        exact hlook hnone
      refine ⟨hzx, ?_⟩
      rcases option_ne_none_exists hlook with ⟨o, ho⟩
      have hoH : heapLookup h z = some o := (heapLookup_removeObj_other hzx).mp ho
      exact Reachable.root hz (option_ne_none_of_some hoH)
  | @field z w o hrz hlook hw hwlook ih =>
      rcases ih with ⟨hzx, ihR⟩
      have hwz : w ≠ x := by
        intro hwz
        subst hwz
        have hnone : heapLookup (removeObj h w) w = none := heapLookup_removeObj_same h w
        exact hwlook hnone
      have hlookH : heapLookup h z = some o := (heapLookup_removeObj_other hzx).mp hlook
      have hwH : heapLookup h w ≠ none := by
        rcases option_ne_none_exists hwlook with ⟨ow, how⟩
        have howH : heapLookup h w = some ow := (heapLookup_removeObj_other hwz).mp how
        exact option_ne_none_of_some howH
      exact ⟨hwz, Reachable.field ihR hlookH hw hwH⟩

structure LxrState where
  heap : Heap
  roots : List Oid
  regions : List (Oid × Nat)
  rc : List (Oid × Nat)
  deriving DecidableEq, Repr

def recomputeRc (h : Heap) (roots : List Oid) : List (Oid × Nat) :=
  (heapIds h).map (fun x => (x, incomingCount h roots x))

theorem natLookup_map_self {h : Heap} {f : Oid → Nat} {x : Oid}
    (hx : x ∈ heapIds h) :
    natLookup ((heapIds h).map (fun y => (y, f y))) x = some (f x) := by
  induction h with
  | nil => simp [heapIds] at hx
  | cons p rest ih =>
      rcases p with ⟨k, o⟩
      simp only [heapIds, List.map, List.mem_cons] at hx ⊢
      by_cases hkx : k = x
      · subst hkx
        simp [natLookup]
      · rcases hx with hx' | hx'
        · exact False.elim (hkx hx'.symm)
        · simp only [natLookup, if_neg hkx]
          apply ih
          simpa [heapIds] using hx'

theorem natLookup_recomputeRc_of_mem {h : Heap} {roots : List Oid} {x : Oid}
    (hx : x ∈ heapIds h) :
    natLookup (recomputeRc h roots) x = some (incomingCount h roots x) := by
  unfold recomputeRc
  exact natLookup_map_self (f := fun y => incomingCount h roots y) hx

theorem heapLookup_of_mem_pairs {h : Heap} {x : Oid}
    (hx : x ∈ heapIds h) : ∃ o, heapLookup h x = some o :=
  heapIds_exists_lookup hx

def LxrRcAccurate (st : LxrState) : Prop :=
  ∀ x ∈ heapIds st.heap,
    natLookup st.rc x = some (incomingCount st.heap st.roots x)

def lxrInit (h : Heap) (roots : List Oid) (regions : List (Oid × Nat)) : LxrState :=
  { heap := h, roots := roots, regions := regions, rc := recomputeRc h roots }

theorem lxrInit_rc_accurate (h roots regions) :
    LxrRcAccurate (lxrInit h roots regions) := by
  intro x hx
  unfold lxrInit
  exact natLookup_recomputeRc_of_mem hx

noncomputable def lxrDropRoot (st : LxrState) (x : Oid) : LxrState :=
  if x ∈ st.roots then
    let roots' := st.roots.erase x
    if incomingCount st.heap roots' x = 0 then
      let h' := removeObj st.heap x
      { heap := h', roots := roots', regions := st.regions,
        rc := recomputeRc h' roots' }
    else
      { st with roots := roots', rc := recomputeRc st.heap roots' }
  else
    { st with rc := recomputeRc st.heap st.roots }

theorem lxrDropRoot_rc_accurate (st : LxrState) (x : Oid) :
    LxrRcAccurate (lxrDropRoot st x) := by
  intro y hy
  unfold lxrDropRoot at hy ⊢
  by_cases hx : x ∈ st.roots
  · simp only [hx, ↓reduceIte] at hy ⊢
    by_cases hzero : incomingCount st.heap (st.roots.erase x) x = 0
    · simp only [hzero, ↓reduceIte] at hy ⊢
      exact natLookup_recomputeRc_of_mem hy
    · simp only [hzero, ↓reduceIte] at hy ⊢
      exact natLookup_recomputeRc_of_mem hy
  · simp only [hx, ↓reduceIte] at hy ⊢
    exact natLookup_recomputeRc_of_mem hy


theorem reachable_mono_roots {h : Heap} {roots1 roots2 : List Oid}
    (hsub : ∀ x ∈ roots1, x ∈ roots2) {y : Oid}
    (hr : Reachable h roots1 y) : Reachable h roots2 y := by
  induction hr with
  | @root x hx hlook => exact Reachable.root (hsub x hx) hlook
  | @field x y o hrx hlook hy hylook ih =>
      exact Reachable.field ih hlook hy hylook

theorem length_filter_lt_of_exists_false {α : Type} {p : α → Bool} {l : List α}
    (hw : ∃ x, x ∈ l ∧ p x = false) : (l.filter p).length < l.length := by
  induction l with
  | nil => rcases hw with ⟨x, hx, _⟩; simp at hx
  | cons a rest ih =>
      rcases hw with ⟨x, hx, hpx⟩
      by_cases ha : p a = true
      · rw [List.filter_cons, if_pos ha]
        simp only [List.length_cons]
        rcases List.mem_cons.mp hx with rfl | hxrest
        · rw [ha] at hpx; simp at hpx
        · have hlt := ih ⟨x, hxrest, hpx⟩
          omega
      · have haf : p a = false := by cases h : p a <;> simp_all
        rw [List.filter_cons, if_neg ha]
        simp only [List.length_cons]
        have hle := List.length_filter_le p rest
        omega

theorem removeObj_length_le (h : Heap) (x : Oid) :
    (removeObj h x).length ≤ h.length := List.length_filter_le _ _

theorem removeObj_length_lt {h : Heap} {x : Oid} (hx : x ∈ heapIds h) :
    (removeObj h x).length < h.length := by
  rcases heapIds_exists_lookup hx with ⟨o, ho⟩
  apply length_filter_lt_of_exists_false (p := fun p : Oid × HeapObj => decide (p.1 ≠ x))
  exact ⟨(x, o), heapLookup_pair_mem ho, by simp⟩

def RegionIsolated (h : Heap) (roots : List Oid)
    (regions : List (Oid × Nat)) (rid : Nat) : Prop :=
  (∀ x ∈ roots, natLookup regions x ≠ some rid) ∧
  (∀ z o, heapLookup h z = some o → natLookup regions z ≠ some rid →
      ∀ y ∈ o.fields, natLookup regions y ≠ some rid)

theorem region_isolated_unreachable {h : Heap} {roots : List Oid}
    {regions : List (Oid × Nat)} {rid : Nat}
    (hiso : RegionIsolated h roots regions rid) {x : Oid}
    (hr : Reachable h roots x) : natLookup regions x ≠ some rid := by
  induction hr with
  | @root z hz _ => exact hiso.1 z hz
  | @field z y o hrz hlook hy _ ih =>
      exact hiso.2 z o hlook ih y hy

theorem heapLookup_filter_pred_of_some {h : Heap} {P : Oid → Bool}
    {x : Oid} {o : HeapObj}
    (hl : heapLookup (h.filter (fun p => P p.1)) x = some o) :
    P x = true := by
  have hmem := heapLookup_mem hl
  simp only [heapIds, List.mem_map] at hmem
  rcases hmem with ⟨p, hp, hpx⟩
  rcases List.mem_filter.mp hp with ⟨hp_h, hpP⟩
  have hp1 : p.1 = x := hpx
  rw [← hp1]
  exact hpP

theorem heapLookup_removeRegionObj_keep {h : Heap} {regions : List (Oid × Nat)}
    {rid : Nat} {x : Oid} {o : HeapObj}
    (hx : natLookup regions x ≠ some rid) :
    heapLookup (removeRegionObj h regions rid) x = some o ↔ heapLookup h x = some o := by
  unfold removeRegionObj
  exact heapLookup_filter_of_true (P := fun z => decide (natLookup regions z ≠ some rid))
    (h := h) (x := x) (o := o) (by simp [hx])

theorem removeRegionObj_pred_of_lookup {h : Heap} {regions : List (Oid × Nat)}
    {rid : Nat} {x : Oid} {o : HeapObj}
    (hl : heapLookup (removeRegionObj h regions rid) x = some o) :
    (fun z => decide (natLookup regions z ≠ some rid)) x = true := by
  unfold removeRegionObj at hl
  exact heapLookup_filter_pred_of_some (P := fun z => decide (natLookup regions z ≠ some rid)) hl

theorem heapLookup_removeRegionObj_gone {h : Heap} {regions : List (Oid × Nat)}
    {rid : Nat} {x : Oid} (hx : natLookup regions x = some rid) :
    heapLookup (removeRegionObj h regions rid) x = none := by
  unfold removeRegionObj
  exact heapLookup_filter_of_false (P := fun z => decide (natLookup regions z ≠ some rid))
    (h := h) (x := x) (by simp [hx])

noncomputable def lxrCollectRegion (st : LxrState) (rid : Nat) : LxrState :=
  let h' := removeRegionObj st.heap st.regions rid
  { st with heap := h', rc := recomputeRc h' st.roots }

theorem lxrCollectRegion_preserves_reachable (st : LxrState) (rid : Nat)
    (hiso : RegionIsolated st.heap st.roots st.regions rid)
    (hclosed : HeapClosed st.heap)
    (hvalid : RootsValid st.heap st.roots) {x : Oid}
    (hr : Reachable st.heap st.roots x) :
    Reachable (lxrCollectRegion st rid).heap (lxrCollectRegion st rid).roots x := by
  induction hr with
  | @root z hz hlook =>
      unfold lxrCollectRegion
      dsimp only
      apply Reachable.root hz
      rcases option_ne_none_exists hlook with ⟨o, ho⟩
      have hzIso : natLookup st.regions z ≠ some rid := hiso.1 z hz
      have hkeep : heapLookup (removeRegionObj st.heap st.regions rid) z = some o :=
        (heapLookup_removeRegionObj_keep hzIso).mpr ho
      exact option_ne_none_of_some hkeep
  | @field z y o hrz hlook hy hylook ih =>
      unfold lxrCollectRegion at ih ⊢
      dsimp only at ih ⊢
      have hzIso : natLookup st.regions z ≠ some rid :=
        region_isolated_unreachable hiso hrz
      have hlookKeep : heapLookup (removeRegionObj st.heap st.regions rid) z = some o :=
        (heapLookup_removeRegionObj_keep hzIso).mpr hlook
      have hyIso : natLookup st.regions y ≠ some rid :=
        hiso.2 z o hlook hzIso y hy
      rcases hclosed z o hlook y hy with ⟨oy, hoy⟩
      have hyKeep : heapLookup (removeRegionObj st.heap st.regions rid) y = some oy :=
        (heapLookup_removeRegionObj_keep hyIso).mpr hoy
      exact Reachable.field ih hlookKeep hy (option_ne_none_of_some hyKeep)

theorem lxrCollectRegion_heapClosed (st : LxrState) (rid : Nat)
    (hiso : RegionIsolated st.heap st.roots st.regions rid)
    (hclosed : HeapClosed st.heap) :
    HeapClosed (lxrCollectRegion st rid).heap := by
  intro x o hlook y hy
  unfold lxrCollectRegion at hlook
  dsimp only at hlook
  have hxPred : (fun z => decide (natLookup st.regions z ≠ some rid)) x = true :=
    removeRegionObj_pred_of_lookup hlook
  have hxIso : natLookup st.regions x ≠ some rid := by simpa using hxPred
  have hlookH : heapLookup st.heap x = some o :=
    (heapLookup_removeRegionObj_keep hxIso).mp hlook
  rcases hclosed x o hlookH y hy with ⟨oy, hoy⟩
  have hyIso : natLookup st.regions y ≠ some rid := hiso.2 x o hlookH hxIso y hy
  exact ⟨oy, (heapLookup_removeRegionObj_keep hyIso).mpr hoy⟩

theorem lxrCollectRegion_roots_valid (st : LxrState) (rid : Nat)
    (hiso : RegionIsolated st.heap st.roots st.regions rid)
    (hvalid : RootsValid st.heap st.roots) :
    RootsValid (lxrCollectRegion st rid).heap st.roots := by
  intro x hx
  rcases hvalid x hx with ⟨o, ho⟩
  have hxIso : natLookup st.regions x ≠ some rid := hiso.1 x hx
  unfold lxrCollectRegion
  dsimp only
  exact ⟨o, (heapLookup_removeRegionObj_keep hxIso).mpr ho⟩

theorem lxrRegion_collect_safe (st : LxrState) (rid : Nat)
    (hiso : RegionIsolated st.heap st.roots st.regions rid)
    (hclosed : HeapClosed st.heap)
    (hvalid : RootsValid st.heap st.roots) :
    (∀ x, natLookup st.regions x = some rid → ¬ Reachable st.heap st.roots x) ∧
    (∀ x, Reachable st.heap st.roots x →
        Reachable (lxrCollectRegion st rid).heap (lxrCollectRegion st rid).roots x) ∧
    HeapClosed (lxrCollectRegion st rid).heap ∧
    RootsValid (lxrCollectRegion st rid).heap st.roots := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro x hxrid hr
    exact region_isolated_unreachable hiso hr hxrid
  · intro x hr
    exact lxrCollectRegion_preserves_reachable st rid hiso hclosed hvalid hr
  · exact lxrCollectRegion_heapClosed st rid hiso hclosed
  · exact lxrCollectRegion_roots_valid st rid hiso hvalid

noncomputable def lxrFreeTarget (h : Heap) (roots : List Oid) (x : Oid) : Heap :=
  if incomingCount h roots x = 0 then removeObj h x else h

theorem lxr_freeTarget_unreachable {h : Heap} {roots : List Oid} {x : Oid}
    (hzero : incomingCount h roots x = 0) : ¬ Reachable h roots x := by
  intro hr
  have hpos := incoming_pos_of_reachable hr
  omega

theorem lxr_freeTarget_closed {h : Heap} {roots : List Oid} {x : Oid}
    (hclosed : HeapClosed h) (hzero : incomingCount h roots x = 0) :
    HeapClosed (lxrFreeTarget h roots x) := by
  unfold lxrFreeTarget
  simp only [hzero, ↓reduceIte]
  exact removeObj_preserves_closed hclosed hzero

theorem lxrDropRoot_closed {st : LxrState} {x : Oid}
    (hclosed : HeapClosed st.heap) :
    HeapClosed (lxrDropRoot st x).heap := by
  unfold lxrDropRoot
  by_cases hx : x ∈ st.roots
  · simp only [hx, ↓reduceIte]
    by_cases hzero : incomingCount st.heap (st.roots.erase x) x = 0
    · simp only [hzero, ↓reduceIte]
      exact removeObj_preserves_closed hclosed hzero
    · simp only [hzero, ↓reduceIte]
      exact hclosed
  · simp only [hx, ↓reduceIte]
    exact hclosed

theorem lxrDropRoot_roots_valid {st : LxrState} {x : Oid}
    (hnodup : st.roots.Nodup)
    (hvalid : RootsValid st.heap st.roots) (hclosed : HeapClosed st.heap) :
    RootsValid (lxrDropRoot st x).heap (lxrDropRoot st x).roots := by
  intro y hy
  unfold lxrDropRoot at hy ⊢
  by_cases hx : x ∈ st.roots
  · simp only [hx, ↓reduceIte] at hy ⊢
    by_cases hzero : incomingCount st.heap (st.roots.erase x) x = 0
    · simp only [hzero, ↓reduceIte] at hy ⊢
      have hyErase : y ∈ st.roots.erase x := hy
      have hyOld : y ∈ st.roots := List.mem_of_mem_erase hyErase
      have hyx : y ≠ x := by
        intro hyx
        subst hyx
        exact (List.Nodup.not_mem_erase hnodup) hyErase
      rcases hvalid y hyOld with ⟨o, ho⟩
      exact ⟨o, (heapLookup_removeObj_other hyx).mpr ho⟩
    · simp only [hzero, ↓reduceIte] at hy ⊢
      have hyErase : y ∈ st.roots.erase x := hy
      exact hvalid y (List.mem_of_mem_erase hyErase)
  · simp only [hx, ↓reduceIte] at hy ⊢
    exact hvalid y hy

theorem lxrDropRoot_reachable_subset {st : LxrState} {x : Oid}
    (hnodup : st.roots.Nodup) {y : Oid}
    (hr : Reachable (lxrDropRoot st x).heap (lxrDropRoot st x).roots y) :
    Reachable st.heap st.roots y := by
  unfold lxrDropRoot at hr
  by_cases hx : x ∈ st.roots
  · simp only [hx, ↓reduceIte] at hr
    by_cases hzero : incomingCount st.heap (st.roots.erase x) x = 0
    · simp only [hzero, ↓reduceIte] at hr
      have hmono := reachable_removeObj_mono hr
      rcases hmono with ⟨hyx, hrOld⟩
      exact reachable_mono_roots (fun z hz => List.mem_of_mem_erase hz) hrOld
    · simp only [hzero, ↓reduceIte] at hr
      exact reachable_mono_roots (fun z hz => List.mem_of_mem_erase hz) hr
  · simp only [hx, ↓reduceIte] at hr
    exact hr

theorem lxrDropRoot_safe (st : LxrState) (x : Oid)
    (hnodup : st.roots.Nodup)
    (hclosed : HeapClosed st.heap)
    (hvalid : RootsValid st.heap st.roots) :
    (∀ y, Reachable (lxrDropRoot st x).heap (lxrDropRoot st x).roots y →
        Reachable st.heap st.roots y) ∧
    HeapClosed (lxrDropRoot st x).heap ∧
    RootsValid (lxrDropRoot st x).heap (lxrDropRoot st x).roots ∧
    LxrRcAccurate (lxrDropRoot st x) := by
  refine ⟨fun y hy => lxrDropRoot_reachable_subset hnodup hy,
    lxrDropRoot_closed hclosed,
    lxrDropRoot_roots_valid hnodup hvalid hclosed,
    lxrDropRoot_rc_accurate st x⟩

theorem lxrDropRoot_frees_only_unreachable {st : LxrState} {x : Oid}
    (hx : x ∈ st.roots)
    (hzero : incomingCount st.heap (st.roots.erase x) x = 0) :
    ¬ Reachable st.heap (st.roots.erase x) x ∧
    (lxrDropRoot st x).heap = removeObj st.heap x := by
  unfold lxrDropRoot
  simp only [hx, hzero, ↓reduceIte]
  refine ⟨lxr_freeTarget_unreachable hzero, ?_⟩
  trivial

theorem lxrDropRoot_decrements_roots {st : LxrState} {x : Oid}
    (hx : x ∈ st.roots) :
    (lxrDropRoot st x).roots.length = st.roots.length - 1 := by
  unfold lxrDropRoot
  simp only [hx, ↓reduceIte]
  by_cases hzero : incomingCount st.heap (st.roots.erase x) x = 0 <;>
    simp only [hzero, ↓reduceIte]
  · exact List.length_erase_of_mem hx
  · exact List.length_erase_of_mem hx

theorem lxrCollectRegion_removes_region_objects {st : LxrState} {rid : Nat}
    (x : Oid) (hx : natLookup st.regions x = some rid) :
    heapLookup (lxrCollectRegion st rid).heap x = none := by
  unfold lxrCollectRegion
  dsimp only
  exact heapLookup_removeRegionObj_gone hx

theorem lxrCollectRegion_length_le (st : LxrState) (rid : Nat) :
    (lxrCollectRegion st rid).heap.length ≤ st.heap.length := by
  unfold lxrCollectRegion
  dsimp only
  exact List.length_filter_le _ _

theorem lxrCollectRegion_length_lt_of_region_mem (st : LxrState) (rid : Nat)
    (hw : ∃ x o, (x, o) ∈ st.heap ∧ natLookup st.regions x = some rid) :
    (lxrCollectRegion st rid).heap.length < st.heap.length := by
  rcases hw with ⟨x, o, hmem, hreg⟩
  unfold lxrCollectRegion
  dsimp only
  apply length_filter_lt_of_exists_false
    (p := fun p : Oid × HeapObj => decide (natLookup st.regions p.1 ≠ some rid))
  exact ⟨(x, o), hmem, by simp [hreg]⟩

inductive LxrStep (st : LxrState) : LxrState → Prop
  | dropRoot (x : Oid) : x ∈ st.roots → LxrStep st (lxrDropRoot st x)
  | collectRegion (rid : Nat) :
      RegionIsolated st.heap st.roots st.regions rid →
      (∃ x o, (x, o) ∈ st.heap ∧ natLookup st.regions x = some rid) →
      LxrStep st (lxrCollectRegion st rid)

theorem lxrCollectRegion_reachable_subset (st : LxrState) {rid : Nat}
    {y : Oid} (hr : Reachable (lxrCollectRegion st rid).heap
        (lxrCollectRegion st rid).roots y) :
    Reachable st.heap st.roots y := by
  induction hr with
  | @root z hz hlook =>
      unfold lxrCollectRegion at hz hlook
      dsimp only at hz hlook
      rcases option_ne_none_exists hlook with ⟨o, ho⟩
      have hzPred : (fun z => decide (natLookup st.regions z ≠ some rid)) z = true :=
        removeRegionObj_pred_of_lookup ho
      have hzIso : natLookup st.regions z ≠ some rid := by simpa using hzPred
      have hlookH : heapLookup st.heap z = some o :=
        (heapLookup_removeRegionObj_keep hzIso).mp ho
      exact Reachable.root hz (option_ne_none_of_some hlookH)
  | @field z w o hrz hlook hw hwlook ih =>
      unfold lxrCollectRegion at hlook hwlook
      dsimp only at hlook hwlook
      have hzPred : (fun z => decide (natLookup st.regions z ≠ some rid)) z = true :=
        removeRegionObj_pred_of_lookup hlook
      have hzIso : natLookup st.regions z ≠ some rid := by simpa using hzPred
      have hlookH : heapLookup st.heap z = some o :=
        (heapLookup_removeRegionObj_keep hzIso).mp hlook
      rcases option_ne_none_exists hwlook with ⟨ow, how⟩
      have hwPred : (fun z => decide (natLookup st.regions z ≠ some rid)) w = true :=
        removeRegionObj_pred_of_lookup how
      have hwIso : natLookup st.regions w ≠ some rid := by simpa using hwPred
      have howH : heapLookup st.heap w = some ow :=
        (heapLookup_removeRegionObj_keep hwIso).mp how
      exact Reachable.field ih hlookH hw (option_ne_none_of_some howH)

theorem lxr_step_preserves_safety (st : LxrState) (hnodup : st.roots.Nodup)
    (hclosed : HeapClosed st.heap)
    (hvalid : RootsValid st.heap st.roots) {st' : LxrState}
    (hstep : LxrStep st st') :
    (∀ y, Reachable st'.heap st'.roots y → Reachable st.heap st.roots y) ∧
    HeapClosed st'.heap ∧ RootsValid st'.heap st'.roots ∧
    LxrRcAccurate st' := by
  cases hstep with
  | dropRoot x hx =>
      exact lxrDropRoot_safe st x hnodup hclosed hvalid
  | collectRegion rid hiso hne =>
      refine ⟨fun y hy => lxrCollectRegion_reachable_subset st hy, ?_, ?_, ?_⟩
      · exact lxrCollectRegion_heapClosed st rid hiso hclosed
      · exact lxrCollectRegion_roots_valid st rid hiso hvalid
      · intro y hy
        unfold lxrCollectRegion at hy ⊢
        dsimp only at hy ⊢
        exact natLookup_recomputeRc_of_mem hy

theorem lxrDropRoot_heap_length_le (st : LxrState) (x : Oid) :
    (lxrDropRoot st x).heap.length ≤ st.heap.length := by
  unfold lxrDropRoot
  by_cases hmem : x ∈ st.roots
  · simp only [hmem, ↓reduceIte]
    by_cases hzero : incomingCount st.heap (st.roots.erase x) x = 0
    · simp only [hzero, ↓reduceIte]
      exact removeObj_length_le st.heap x
    · simp only [hzero, ↓reduceIte]
      exact Nat.le_refl _
  · simp only [hmem, ↓reduceIte]
    exact Nat.le_refl _

def lxrMeasure (st : LxrState) : Nat := st.heap.length + st.roots.length

theorem lxr_step_measure_lt {st st' : LxrState} (hstep : LxrStep st st') :
    lxrMeasure st' < lxrMeasure st := by
  cases hstep with
  | dropRoot x hx =>
      have hrootlen : (lxrDropRoot st x).roots.length = st.roots.length - 1 :=
        lxrDropRoot_decrements_roots hx
      have hheaplen : (lxrDropRoot st x).heap.length ≤ st.heap.length :=
        lxrDropRoot_heap_length_le st x
      have hpos : 0 < st.roots.length := by
        cases hroots : st.roots with
        | nil =>
            rw [hroots] at hx
            exact False.elim (by simpa using hx)
        | cons a rest => simp [hroots]
      unfold lxrMeasure
      omega
  | collectRegion rid hiso hne =>
      have hheaplen : (lxrCollectRegion st rid).heap.length < st.heap.length :=
        lxrCollectRegion_length_lt_of_region_mem st rid hne
      have hroots : (lxrCollectRegion st rid).roots = st.roots := rfl
      unfold lxrMeasure
      rw [hroots]
      omega

theorem lxr_collection_terminates (st : LxrState) :
    WellFounded (fun a b : LxrState => LxrStep b a) := by
  have aux : ∀ (r : Nat) (x : LxrState), lxrMeasure x = r →
      Acc (fun a b : LxrState => LxrStep b a) x := by
    intro r
    induction r using Nat.strongRecOn with
    | ind r ih =>
        intro x hr
        apply Acc.intro x
        intro y hy
        have hlt : lxrMeasure y < r := by
          rw [← hr]
          exact lxr_step_measure_lt hy
        exact ih (lxrMeasure y) hlt y rfl
  exact WellFounded.intro (fun x => aux (lxrMeasure x) x rfl)

/-! ## GC default selection policy: always LXR -/

inductive GcPolicy where
  | zgc
  | greenTea
  | datas
  | lxr
  deriving DecidableEq, Repr

def defaultGcPolicy : GcPolicy := .lxr

def selectGcPolicy : Option GcPolicy → GcPolicy
  | none => .lxr
  | some p => p

theorem default_gc_is_lxr : defaultGcPolicy = .lxr := rfl

theorem select_gc_none_is_lxr : selectGcPolicy none = .lxr := rfl

theorem select_gc_default_invariant (opt : Option GcPolicy) :
    (opt = none → selectGcPolicy opt = defaultGcPolicy) ∧
    (selectGcPolicy opt = .lxr ↔ opt = none ∨ opt = some .lxr) := by
  cases opt with
  | none => simp [selectGcPolicy, defaultGcPolicy]
  | some p =>
      cases p <;> simp [selectGcPolicy, defaultGcPolicy]

theorem default_gc_policy_always_lxr (opt : Option GcPolicy) :
    opt = none → selectGcPolicy opt = .lxr := by
  intro h; subst h; rfl


/-! ## Algorithm 4: Go Green Tea page-level concurrent marking -/

structure GTState where
  heap : Heap
  roots : List Oid
  marked : List Oid
  pageOf : List (Oid × Nat)
  scannedPages : List Nat
  deriving DecidableEq, Repr

def gtPageIds (st : GTState) : List Nat := st.pageOf.map Prod.snd

def gtShade (st : GTState) (x : Oid) : GTState :=
  if x ∈ st.marked then st
  else
    match heapLookup st.heap x with
    | none => st
    | some _ =>
        let scanned' :=
          match natLookup st.pageOf x with
          | some p => st.scannedPages.filter (fun q => decide (q ≠ p))
          | none => st.scannedPages
        { st with marked := insertId x st.marked, scannedPages := scanned' }

theorem gtShade_heap (st : GTState) (x : Oid) :
    (gtShade st x).heap = st.heap := by
  unfold gtShade
  by_cases hx : x ∈ st.marked
  · simp [hx]
  · simp only [hx, ↓reduceIte]
    cases hlook : heapLookup st.heap x with
    | none => simp
    | some o =>
        cases natLookup st.pageOf x <;> rfl

theorem gtShade_roots (st : GTState) (x : Oid) :
    (gtShade st x).roots = st.roots := by
  unfold gtShade
  by_cases hx : x ∈ st.marked
  · simp [hx]
  · simp only [hx, ↓reduceIte]
    cases hlook : heapLookup st.heap x with
    | none => simp
    | some o =>
        cases natLookup st.pageOf x <;> rfl

theorem gtShade_pageOf (st : GTState) (x : Oid) :
    (gtShade st x).pageOf = st.pageOf := by
  unfold gtShade
  by_cases hx : x ∈ st.marked
  · simp [hx]
  · simp only [hx, ↓reduceIte]
    cases hlook : heapLookup st.heap x with
    | none => simp
    | some o =>
        cases natLookup st.pageOf x <;> rfl

theorem gtShade_marked_mono (st : GTState) (x : Oid) {y : Oid}
    (hy : y ∈ st.marked) : y ∈ (gtShade st x).marked := by
  unfold gtShade
  by_cases hx : x ∈ st.marked
  · simp [hx, hy]
  · simp only [hx, ↓reduceIte]
    cases hlook : heapLookup st.heap x with
    | none => exact hy
    | some o =>
        cases natLookup st.pageOf x <;>
          simp only [mem_insertId] at * <;> simp [hy]

theorem gtShade_marks_target {st : GTState} {x : Oid}
    (hx : x ∉ st.marked) (hlook : heapLookup st.heap x ≠ none) :
    x ∈ (gtShade st x).marked := by
  unfold gtShade
  simp only [hx, ↓reduceIte]
  cases hlo : heapLookup st.heap x with
  | none => exact False.elim (hlook hlo)
  | some o =>
      rw [mem_insertId]
      exact Or.inl rfl

theorem gtShade_scanned_subset (st : GTState) (x : Oid) {p : Nat}
    (hp : p ∈ (gtShade st x).scannedPages) : p ∈ st.scannedPages := by
  by_cases hx : x ∈ st.marked
  · have hEq : gtShade st x = st := by simp [gtShade, hx]
    rwa [hEq] at hp
  · simp only [gtShade, hx, ↓reduceIte] at hp
    cases hlook : heapLookup st.heap x with
    | none => simpa [hlook] using hp
    | some o =>
        cases hpage : natLookup st.pageOf x with
        | none => simpa [hlook, hpage] using hp
        | some px =>
            have hpF : p ∈ st.scannedPages.filter (fun q => decide (q ≠ px)) := by
              simpa [hlook, hpage] using hp
            exact (List.mem_filter.mp hpF).1

theorem gtShade_unscans_new_page {st : GTState} {x : Oid} {p : Nat}
    (hx : x ∉ st.marked) (hex : heapLookup st.heap x ≠ none)
    (hpage : natLookup st.pageOf x = some p) :
    p ∉ (gtShade st x).scannedPages := by
  unfold gtShade
  simp only [hx, ↓reduceIte]
  cases hlook : heapLookup st.heap x with
  | none => exact False.elim (hex hlook)
  | some o =>
      simp only [hpage]
      intro hmem
      rcases List.mem_filter.mp hmem with ⟨_, hne⟩
      have hne' : p ≠ p := by simpa using hne
      exact hne' rfl

theorem foldl_gtShade_step (f : GTState → Oid → GTState := fun s x => gtShade s x)
    (xs : List Oid) (st : GTState) :
    (xs.foldl (fun s x => gtShade s x) st).heap = st.heap := by
  induction xs generalizing st with
  | nil => rfl
  | cons x rest ih =>
      simp only [List.foldl]
      rw [ih (gtShade st x), gtShade_heap]

theorem foldl_gtShade_pageOf (xs : List Oid) (st : GTState) :
    (xs.foldl (fun s x => gtShade s x) st).pageOf = st.pageOf := by
  induction xs generalizing st with
  | nil => rfl
  | cons x rest ih =>
      simp only [List.foldl]
      rw [ih (gtShade st x), gtShade_pageOf]

theorem foldl_gtShade_marked_mono (xs : List Oid) (st : GTState)
    {y : Oid} (hy : y ∈ st.marked) :
    y ∈ (xs.foldl (fun s x => gtShade s x) st).marked := by
  induction xs generalizing st with
  | nil => exact hy
  | cons x rest ih =>
      simp only [List.foldl]
      exact ih (gtShade st x) (gtShade_marked_mono st x hy)

theorem foldl_gtShade_scanned_subset (xs : List Oid) (st : GTState)
    {p : Nat} (hp : p ∈ (xs.foldl (fun s x => gtShade s x) st).scannedPages) :
    p ∈ st.scannedPages := by
  induction xs generalizing st with
  | nil => exact hp
  | cons x rest ih =>
      simp only [List.foldl] at hp
      exact gtShade_scanned_subset st x (ih (st := gtShade st x) hp)

theorem foldl_gtShade_all_marked (xs : List Oid) (st : GTState)
    (halloc : ∀ y ∈ xs, heapLookup st.heap y ≠ none) :
    ∀ y ∈ xs, y ∈ (xs.foldl (fun s x => gtShade s x) st).marked := by
  induction xs generalizing st with
  | nil => intro y hy; simp at hy
  | cons x rest ih =>
      intro y hy
      simp only [List.foldl]
      have hxalloc : heapLookup st.heap x ≠ none := halloc x (by simp)
      have hrest : ∀ z ∈ rest, heapLookup (gtShade st x).heap z ≠ none := by
        intro z hz
        rw [gtShade_heap]
        exact halloc z (by simp [hz])
      rcases List.mem_cons.mp hy with h_eq | hyrest
      · rw [h_eq]
        apply foldl_gtShade_marked_mono rest (gtShade st x)
        by_cases hxm : x ∈ st.marked
        · have hsame : gtShade st x = st := by simp [gtShade, hxm]
          rw [hsame]
          exact hxm
        · exact gtShade_marks_target hxm hxalloc
      · exact ih (st := gtShade st x) hrest y hyrest

theorem nodup_filter {α : Type} {p : α → Bool} {l : List α} (h : l.Nodup) :
    (l.filter p).Nodup := by
  induction l with
  | nil => simp
  | cons a rest ih =>
      have hnd := List.nodup_cons.mp h
      by_cases hpa : p a = true
      · rw [List.filter_cons, if_pos hpa]
        rw [List.nodup_cons]
        constructor
        · intro hmem
          apply hnd.1
          exact List.filter_sublist.subset hmem
        · exact ih hnd.2
      · have hpaf : p a = false := by cases h : p a <;> simp_all
        rw [List.filter_cons, if_neg hpa]
        exact ih hnd.2

theorem mem_gtShade_marked {st : GTState} {x z : Oid} :
    z ∈ (gtShade st x).marked ↔
      z ∈ st.marked ∨ (z = x ∧ heapLookup st.heap x ≠ none) := by
  unfold gtShade
  by_cases hx : x ∈ st.marked
  · have hst : (if x ∈ st.marked then st else
        match heapLookup st.heap x with
        | none => st
        | some _ =>
            let scanned' := match natLookup st.pageOf x with
              | some p => st.scannedPages.filter (fun q => decide (q ≠ p))
              | none => st.scannedPages
            { st with marked := insertId x st.marked, scannedPages := scanned' }) = st := by
      simp [hx]
    rw [hst]
    constructor
    · intro hz
      exact Or.inl hz
    · intro hz
      rcases hz with hz | ⟨hzx, _⟩
      · exact hz
      · subst z; exact hx
  · simp only [hx, ↓reduceIte]
    cases hlook : heapLookup st.heap x with
    | none =>
        constructor
        · intro hz; exact Or.inl hz
        · intro hz
          rcases hz with hz | ⟨_, hne⟩
          · exact hz
          · exact False.elim (hne rfl)
    | some o =>
        have hex : heapLookup st.heap x ≠ none := by simp [hlook]
        simp only [mem_insertId]
        constructor
        · intro hz
          rcases hz with h | h
          · exact Or.inr ⟨h, by simp [hlook]⟩
          · exact Or.inl h
        · intro hz
          rcases hz with h | ⟨h, _⟩
          · exact Or.inr h
          · exact Or.inl h

theorem gtShade_marked_nodup {st : GTState} {x : Oid}
    (hn : st.marked.Nodup) : (gtShade st x).marked.Nodup := by
  unfold gtShade
  by_cases hx : x ∈ st.marked
  · simp only [hx, ↓reduceIte]; exact hn
  · simp only [hx, ↓reduceIte]
    cases hlook : heapLookup st.heap x with
    | none => exact hn
    | some o =>
        cases natLookup st.pageOf x <;> exact nodup_insertId hn

theorem gtShade_marked_subset {st : GTState} {x : Oid}
    (hsub : ∀ y ∈ st.marked, y ∈ heapIds st.heap)
    (hxHeap : x ∈ heapIds st.heap) :
    ∀ y ∈ (gtShade st x).marked, y ∈ heapIds (gtShade st x).heap := by
  intro y hy
  rw [gtShade_heap]
  rw [mem_gtShade_marked] at hy
  rcases hy with hy | ⟨hyx, _⟩
  · exact hsub y hy
  · subst y; exact hxHeap

theorem gtShade_scanned_nodup {st : GTState} {x : Oid}
    (hn : st.scannedPages.Nodup) : (gtShade st x).scannedPages.Nodup := by
  unfold gtShade
  by_cases hx : x ∈ st.marked
  · simp only [hx, ↓reduceIte]; exact hn
  · simp only [hx, ↓reduceIte]
    cases hlook : heapLookup st.heap x with
    | none => exact hn
    | some o =>
        cases natLookup st.pageOf x with
        | none => exact hn
        | some px => exact nodup_filter hn

theorem foldl_gtShade_marked_nodup (xs : List Oid) (st : GTState)
    (hn : st.marked.Nodup) :
    (xs.foldl (fun s x => gtShade s x) st).marked.Nodup := by
  induction xs generalizing st with
  | nil => exact hn
  | cons x rest ih =>
      simp only [List.foldl]
      exact ih (gtShade st x) (gtShade_marked_nodup hn)

theorem foldl_gtShade_marked_subset (xs : List Oid) (st : GTState)
    (hsub : ∀ y ∈ st.marked, y ∈ heapIds st.heap)
    (halloc : ∀ x ∈ xs, x ∈ heapIds st.heap) :
    ∀ y ∈ (xs.foldl (fun s x => gtShade s x) st).marked,
      y ∈ heapIds (xs.foldl (fun s x => gtShade s x) st).heap := by
  induction xs generalizing st with
  | nil => intro y hy; exact hsub y hy
  | cons x rest ih =>
      simp only [List.foldl]
      have hxHeap : x ∈ heapIds st.heap := halloc x (by simp)
      have hrestHeap : ∀ z ∈ rest, z ∈ heapIds (gtShade st x).heap := by
        intro z hz
        rw [gtShade_heap]
        exact halloc z (by simp [hz])
      have hsub1 := gtShade_marked_subset hsub hxHeap
      exact ih (gtShade st x) hsub1 hrestHeap

def GTInv (st : GTState) : Prop :=
  (∀ x ∈ st.roots, x ∈ st.marked) ∧
  (∀ pid ∈ st.scannedPages, ∀ x, natLookup st.pageOf x = some pid →
      x ∈ st.marked → ∀ o, heapLookup st.heap x = some o →
        ∀ y ∈ o.fields, y ∈ st.marked)

theorem gtInv_shade {st : GTState} {x : Oid} (hinv : GTInv st) :
    GTInv (gtShade st x) := by
  constructor
  · intro r hr
    rw [gtShade_roots] at hr
    rw [mem_gtShade_marked]
    exact Or.inl (hinv.1 r hr)
  · intro q hq z hz zMark o hlook y hy
    rw [gtShade_heap] at hlook
    have hqOld : q ∈ st.scannedPages := gtShade_scanned_subset st x hq
    rw [gtShade_pageOf] at hz
    rw [mem_gtShade_marked] at zMark
    rcases zMark with zOld | ⟨hzx, hxlook⟩
    · exact gtShade_marked_mono st x (hinv.2 q hqOld z hz zOld o hlook y hy)
    · subst z
      have hzEq : natLookup st.pageOf x = some q := hz
      by_cases hxMark : x ∈ st.marked
      · exact gtShade_marked_mono st x (hinv.2 q hqOld x hzEq hxMark o hlook y hy)
      · have hnot : q ∉ (gtShade st x).scannedPages :=
          gtShade_unscans_new_page hxMark (option_ne_none_of_some hlook) hzEq
        exact False.elim (hnot hq)

theorem foldl_gtShade_marked_new_mem (xs : List Oid) (st : GTState) {z : Oid}
    (hz : z ∈ (xs.foldl (fun s x => gtShade s x) st).marked)
    (hz0 : z ∉ st.marked) : z ∈ xs := by
  induction xs generalizing st with
  | nil => exact False.elim (hz0 hz)
  | cons x rest ih =>
      simp only [List.foldl] at hz
      by_cases hzx : z = x
      · simp [hzx]
      · have hz1 : z ∉ (gtShade st x).marked := by
          rw [mem_gtShade_marked]
          rintro (h | ⟨h, _⟩)
          · exact hz0 h
          · exact hzx h
        exact List.mem_cons_of_mem x (ih (gtShade st x) hz hz1)

theorem foldl_gtShade_new_mark_unscans (xs : List Oid) (z : Oid) (p : Nat) :
    ∀ (st : GTState), z ∈ xs → z ∉ st.marked →
      heapLookup st.heap z ≠ none →
      natLookup st.pageOf z = some p →
      p ∉ (xs.foldl (fun s x => gtShade s x) st).scannedPages := by
  induction xs with
  | nil => intro st hz; simp at hz
  | cons x rest ih =>
      intro st hzmem hz0 hex hpage
      simp only [List.foldl]
      by_cases hzx : z = x
      · subst z
        intro hmem
        have hpre : p ∈ (gtShade st x).scannedPages :=
          foldl_gtShade_scanned_subset rest (gtShade st x) hmem
        exact gtShade_unscans_new_page hz0 hex hpage hpre
      · have hmemrest : z ∈ rest := by
          rcases List.mem_cons.mp hzmem with h | h
          · exact False.elim (hzx h)
          · exact h
        have hz1 : z ∉ (gtShade st x).marked := by
          rw [mem_gtShade_marked]
          rintro (h | ⟨h, _⟩)
          · exact hz0 h
          · exact hzx h
        have hex1 : heapLookup (gtShade st x).heap z ≠ none := by
          rw [gtShade_heap]; exact hex
        have hpage1 : natLookup (gtShade st x).pageOf z = some p := by
          rw [gtShade_pageOf]; exact hpage
        exact ih (gtShade st x) hmemrest hz1 hex1 hpage1

def gtPageFields (st : GTState) (pid : Nat) : List Oid :=
  ((heapIds st.heap).filter (fun x =>
      decide (natLookup st.pageOf x = some pid) && decide (x ∈ st.marked))).flatMap
    (fun x =>
      match heapLookup st.heap x with
      | some o => o.fields
      | none => [])

theorem mem_gtPageFields {st : GTState} {pid : Nat} {y : Oid} :
    y ∈ gtPageFields st pid ↔
      ∃ x, x ∈ heapIds st.heap ∧ natLookup st.pageOf x = some pid ∧
        x ∈ st.marked ∧ ∃ o, heapLookup st.heap x = some o ∧ y ∈ o.fields := by
  unfold gtPageFields
  rw [List.mem_flatMap]
  constructor
  · rintro ⟨x, hx, hy⟩
    rcases List.mem_filter.mp hx with ⟨hxid, hpred⟩
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hpred
    rcases hpred with ⟨hpid, hxmark⟩
    cases hlook : heapLookup st.heap x with
    | none => simp [hlook] at hy
    | some o =>
        simp only [hlook] at hy
        exact ⟨x, hxid, hpid, hxmark, o, hlook, hy⟩
  · rintro ⟨x, hxid, hpid, hxmark, o, hlook, hy⟩
    refine ⟨x, ?_, ?_⟩
    · exact List.mem_filter.mpr ⟨hxid, by simp [hpid, hxmark]⟩
    · simpa [hlook] using hy

def gtScanPage (st : GTState) (pid : Nat) : GTState :=
  let st0 := { st with scannedPages := insertId pid st.scannedPages }
  (gtPageFields st pid).foldl (fun s x => gtShade s x) st0

theorem foldl_gtShade_roots (xs : List Oid) (st : GTState) :
    (xs.foldl (fun s x => gtShade s x) st).roots = st.roots := by
  induction xs generalizing st with
  | nil => rfl
  | cons x rest ih =>
      simp only [List.foldl]
      rw [ih (gtShade st x), gtShade_roots]

theorem gtScanPage_heap (st : GTState) (pid : Nat) :
    (gtScanPage st pid).heap = st.heap := by
  unfold gtScanPage
  dsimp only
  rw [foldl_gtShade_step]

theorem gtScanPage_roots (st : GTState) (pid : Nat) :
    (gtScanPage st pid).roots = st.roots := by
  unfold gtScanPage
  dsimp only
  rw [foldl_gtShade_roots]

theorem gtScanPage_pageOf (st : GTState) (pid : Nat) :
    (gtScanPage st pid).pageOf = st.pageOf := by
  unfold gtScanPage
  dsimp only
  rw [foldl_gtShade_pageOf]

theorem gtScanPage_marked_mono (st : GTState) (pid : Nat) {y : Oid}
    (hy : y ∈ st.marked) : y ∈ (gtScanPage st pid).marked := by
  unfold gtScanPage
  apply foldl_gtShade_marked_mono (gtPageFields st pid)
  exact hy

theorem gtScanPage_scanned_subset (st : GTState) (pid : Nat) {q : Nat}
    (hq : q ∈ (gtScanPage st pid).scannedPages) :
    q ∈ insertId pid st.scannedPages := by
  unfold gtScanPage at hq
  exact foldl_gtShade_scanned_subset _ _ hq

theorem gtScanPage_targets_marked (st : GTState) (pid : Nat)
    (hclosed : HeapClosed st.heap) {y : Oid}
    (hy : y ∈ gtPageFields st pid) :
    y ∈ (gtScanPage st pid).marked := by
  unfold gtScanPage
  have halloc : ∀ z ∈ gtPageFields st pid, heapLookup st.heap z ≠ none := by
    intro z hz
    rcases mem_gtPageFields.mp hz with ⟨xz, _, _, _, oz, hzlook, hzfield⟩
    rcases hclosed xz oz hzlook z hzfield with ⟨oz2, hz2⟩
    exact option_ne_none_of_some hz2
  exact foldl_gtShade_all_marked (gtPageFields st pid)
    { st with scannedPages := insertId pid st.scannedPages } halloc y hy

theorem gtInv_scan {st : GTState} {pid : Nat}
    (hinv : GTInv st) (hclosed : HeapClosed st.heap) :
    GTInv (gtScanPage st pid) := by
  constructor
  · intro r hr
    rw [gtScanPage_roots st pid] at hr
    exact gtScanPage_marked_mono st pid (hinv.1 r hr)
  · intro q hq z hz zMark o hlook y hy
    rw [gtScanPage_heap st pid] at hlook
    have hq0 : q ∈ insertId pid st.scannedPages :=
      gtScanPage_scanned_subset st pid hq
    rw [gtScanPage_pageOf st pid] at hz
    by_cases hzOld : z ∈ st.marked
    · rcases (mem_insertId pid q st.scannedPages).mp hq0 with hqeq | hqOld
      · have hyTarget : y ∈ gtPageFields st pid := by
          apply mem_gtPageFields.mpr
          refine ⟨z, heapLookup_mem hlook, ?_, hzOld, ?_⟩
          · rw [hqeq] at hz; exact hz
          · exact ⟨_, hlook, hy⟩
        exact gtScanPage_targets_marked st pid hclosed hyTarget
      · exact gtScanPage_marked_mono st pid (hinv.2 q hqOld z hz hzOld o hlook y hy)
    · have hzNew : z ∈ gtPageFields st pid :=
        foldl_gtShade_marked_new_mem (gtPageFields st pid)
          { st with scannedPages := insertId pid st.scannedPages }
          zMark (by simpa using hzOld)
      have hallocZ : heapLookup st.heap z ≠ none := option_ne_none_of_some hlook
      have hnot : q ∉ (gtScanPage st pid).scannedPages := by
        unfold gtScanPage
        exact foldl_gtShade_new_mark_unscans (gtPageFields st pid) z q
          { st with scannedPages := insertId pid st.scannedPages }
          hzNew (by simpa using hzOld) (by simpa using hallocZ) hz
      exact False.elim (hnot hq)

theorem natLookup_pair_mem {l : List (Oid × Nat)} {x p}
    (hl : natLookup l x = some p) : (x, p) ∈ l := by
  induction l with
  | nil => simp [natLookup] at hl
  | cons pair rest ih =>
      rcases pair with ⟨k, v⟩
      simp only [natLookup] at hl
      by_cases hk : k = x
      · simp only [if_pos hk] at hl
        cases hl
        simp [hk]
      · simp only [if_neg hk] at hl
        exact List.mem_cons_of_mem _ (ih hl)

theorem greenTea_all_scanned_markClosed (st : GTState)
    (hinv : GTInv st)
    (hpages : ∀ x ∈ st.marked, ∃ pid, natLookup st.pageOf x = some pid)
    (hcover : ∀ pid ∈ gtPageIds st, pid ∈ st.scannedPages) :
    MarkClosed st.heap st.marked := by
  intro x hxM o hlook y hy
  rcases hpages x hxM with ⟨pid, hpid⟩
  have hpidMem : pid ∈ gtPageIds st := by
    unfold gtPageIds
    exact List.mem_map_of_mem (natLookup_pair_mem hpid)
  have hsc := hcover pid hpidMem
  exact hinv.2 pid hsc x hpid hxM o hlook y hy

theorem greenTea_collect_safe (st : GTState)
    (hinv : GTInv st)
    (hpages : ∀ x ∈ st.marked, ∃ pid, natLookup st.pageOf x = some pid)
    (hcover : ∀ pid ∈ gtPageIds st, pid ∈ st.scannedPages)
    (hvalid : RootsValid st.heap st.roots)
    (hclosed : HeapClosed st.heap) :
    (∀ x, Reachable st.heap st.roots x →
        Reachable (sweepHeap st.heap st.marked) st.roots x) ∧
    HeapClosed (sweepHeap st.heap st.marked) ∧
    RootsValid (sweepHeap st.heap st.marked) st.roots := by
  have hmc := greenTea_all_scanned_markClosed st hinv hpages hcover
  have hroot : ∀ x ∈ st.roots, x ∈ st.marked := hinv.1
  exact ⟨fun x hx => sweep_preserves_reachable st.heap st.roots st.marked hroot hmc hx,
    sweep_heapClosed st.heap st.marked hclosed hmc,
    sweep_roots_valid st.heap st.roots st.marked hvalid hroot⟩

def gtPageSet (st : GTState) : List Nat := insertIds [] (gtPageIds st)

theorem mem_gtPageSet {st : GTState} {p : Nat} :
    p ∈ gtPageSet st ↔ p ∈ gtPageIds st := by
  unfold gtPageSet
  rw [mem_insertIds]
  simp

theorem nodup_gtPageSet (st : GTState) : (gtPageSet st).Nodup := by
  unfold gtPageSet
  exact nodup_insertIds (List.nodup_nil)

theorem nodup_filter_ne_length_ge {l : List Nat} (hn : l.Nodup) (p : Nat) :
    l.length ≤ (l.filter (fun q => decide (q ≠ p))).length + 1 := by
  induction l with
  | nil => simp
  | cons a rest ih =>
      have hnd := List.nodup_cons.mp hn
      by_cases hap : a = p
      · subst a
        have hnotin : p ∉ rest := hnd.1
        have hfilter : rest.filter (fun q => decide (q ≠ p)) = rest := by
          rw [List.filter_eq_self]
          intro q hq
          have hqne : q ≠ p := fun h => hnotin (h ▸ hq)
          simp [hqne]
        rw [List.filter_cons]
        have hcond : ¬ ((fun q => decide (q ≠ p)) p = true) := by simp
        rw [if_neg hcond]
        rw [hfilter]
        simp only [List.length_cons]
        omega
      · have hcond : ((fun q => decide (q ≠ p)) a = true) := by
          simp [hap]
        rw [List.filter_cons, if_pos hcond]
        simp only [List.length_cons]
        have ih' := ih hnd.2
        omega

theorem gtShade_scanned_length_le (st : GTState) (x : Oid) :
    (gtShade st x).scannedPages.length ≤ st.scannedPages.length := by
  unfold gtShade
  by_cases hx : x ∈ st.marked
  · simp only [hx, ↓reduceIte]; exact Nat.le_refl _
  · simp only [hx, ↓reduceIte]
    cases hlook : heapLookup st.heap x with
    | none => exact Nat.le_refl _
    | some o =>
        cases natLookup st.pageOf x with
        | none => exact Nat.le_refl _
        | some px => exact List.length_filter_le _ _

theorem gtShade_scanned_length_ge (st : GTState) (x : Oid)
    (hn : st.scannedPages.Nodup) :
    st.scannedPages.length ≤ (gtShade st x).scannedPages.length + 1 := by
  unfold gtShade
  by_cases hx : x ∈ st.marked
  · simp only [hx, ↓reduceIte]; omega
  · simp only [hx, ↓reduceIte]
    cases hlook : heapLookup st.heap x with
    | none =>
        simpa [hlook] using Nat.le_succ (st.scannedPages.length)
    | some o =>
        cases hpage : natLookup st.pageOf x with
        | none =>
            simpa [hlook, hpage] using Nat.le_succ (st.scannedPages.length)
        | some px =>
            have hge := nodup_filter_ne_length_ge hn px
            simpa [hlook, hpage] using hge

theorem foldl_gtShade_scanned_length_le (xs : List Oid) (st : GTState) :
    (xs.foldl (fun s x => gtShade s x) st).scannedPages.length ≤
      st.scannedPages.length := by
  induction xs generalizing st with
  | nil => exact Nat.le_refl _
  | cons x rest ih =>
      simp only [List.foldl]
      exact Nat.le_trans (ih (gtShade st x)) (gtShade_scanned_length_le st x)

theorem foldl_gtShade_scanned_nodup (xs : List Oid) (st : GTState)
    (hn : st.scannedPages.Nodup) :
    (xs.foldl (fun s x => gtShade s x) st).scannedPages.Nodup := by
  induction xs generalizing st with
  | nil => exact hn
  | cons x rest ih =>
      simp only [List.foldl]
      exact ih (gtShade st x) (gtShade_scanned_nodup hn)

theorem gtShade_marked_length_le (st : GTState) (x : Oid)
    (hn : st.marked.Nodup) :
    st.marked.length ≤ (gtShade st x).marked.length := by
  have hsub : ∀ y ∈ st.marked, y ∈ (gtShade st x).marked :=
    fun y hy => gtShade_marked_mono st x hy
  exact length_le_of_subset_nodup hsub hn (gtShade_marked_nodup hn)

theorem foldl_gtShade_marked_length_ge (xs : List Oid) (st : GTState)
    (hn : st.marked.Nodup) :
    st.marked.length ≤ (xs.foldl (fun s x => gtShade s x) st).marked.length := by
  induction xs generalizing st with
  | nil => exact Nat.le_refl _
  | cons x rest ih =>
      simp only [List.foldl]
      have h1 := gtShade_marked_length_le st x hn
      have h2 := ih (gtShade st x) (gtShade_marked_nodup hn)
      omega

theorem gtShade_eq_of_marked_length_eq (st : GTState) (x : Oid)
    (hlen : (gtShade st x).marked.length = st.marked.length) :
    gtShade st x = st := by
  by_cases hx : x ∈ st.marked
  · simp [gtShade, hx]
  · unfold gtShade at hlen ⊢
    simp only [hx, ↓reduceIte] at hlen ⊢
    cases hlook : heapLookup st.heap x with
    | none => simp
    | some o =>
        have hlen' : (insertId x st.marked).length = st.marked.length := by
          simpa [hlook] using hlen
        have hinc := length_insertId_of_not_mem (x := x) (xs := st.marked) hx
        omega

theorem foldl_gtShade_no_growth_scanned (xs : List Oid) :
    ∀ (st : GTState), st.marked.Nodup →
      (xs.foldl (fun s x => gtShade s x) st).marked.length = st.marked.length →
      (xs.foldl (fun s x => gtShade s x) st).scannedPages = st.scannedPages := by
  induction xs with
  | nil => intro st _ _; rfl
  | cons x rest ih =>
      intro st hn hlen
      simp only [List.foldl] at hlen ⊢
      have h1 := gtShade_marked_length_le st x hn
      have h2 := foldl_gtShade_marked_length_ge rest (gtShade st x)
        (gtShade_marked_nodup hn)
      have hlen1 : (gtShade st x).marked.length = st.marked.length := by omega
      have hEq1 := gtShade_eq_of_marked_length_eq st x hlen1
      rw [hEq1] at hlen ⊢
      exact ih st hn hlen

def GTSound (st : GTState) : Prop :=
  (heapIds st.heap).Nodup ∧
  st.marked.Nodup ∧
  (∀ x ∈ st.marked, x ∈ heapIds st.heap) ∧
  st.scannedPages.Nodup ∧
  (∀ p ∈ st.scannedPages, p ∈ gtPageSet st)

theorem gtPageSet_gtShade (st : GTState) (x : Oid) :
    gtPageSet (gtShade st x) = gtPageSet st := by
  unfold gtPageSet gtPageIds
  rw [gtShade_pageOf]

theorem gtPageSet_gtScanPage (st : GTState) (pid : Nat) :
    gtPageSet (gtScanPage st pid) = gtPageSet st := by
  unfold gtPageSet gtPageIds
  rw [gtScanPage_pageOf st pid]

theorem gtShade_sound {st : GTState} {x : Oid} (hs : GTSound st)
    (hxHeap : x ∈ heapIds st.heap) : GTSound (gtShade st x) := by
  rcases hs with ⟨hnHeap, hnMark, hsubMark, hnScan, hsubScan⟩
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · rw [gtShade_heap]; exact hnHeap
  · exact gtShade_marked_nodup hnMark
  · exact gtShade_marked_subset hsubMark hxHeap
  · exact gtShade_scanned_nodup hnScan
  · intro p hp
    rw [gtPageSet_gtShade st x]
    exact hsubScan p (gtShade_scanned_subset st x hp)

theorem gtScanPage_sound (st : GTState) (pid : Nat)
    (hs : GTSound st) (hclosed : HeapClosed st.heap)
    (hpid : pid ∈ gtPageIds st) : GTSound (gtScanPage st pid) := by
  rcases hs with ⟨hnHeap, hnMark, hsubMark, hnScan, hsubScan⟩
  have hbaseHeap : ∀ y ∈ st.marked, y ∈ heapIds st.heap := hsubMark
  have hsubAllFields : ∀ y ∈ gtPageFields st pid, y ∈ heapIds st.heap := by
    intro y hy
    rcases mem_gtPageFields.mp hy with ⟨x, hxid, hpidx, hxmark, o, hlook, hyo⟩
    rcases hclosed x o hlook y hyo with ⟨oy, hoy⟩
    exact heapLookup_mem hoy
  have hheapFold : (gtScanPage st pid).heap = st.heap := gtScanPage_heap st pid
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · rw [hheapFold]; exact hnHeap
  · unfold gtScanPage
    exact foldl_gtShade_marked_nodup _ _ hnMark
  · intro y hy
    unfold gtScanPage at hy ⊢
    exact foldl_gtShade_marked_subset (gtPageFields st pid)
      { st with scannedPages := insertId pid st.scannedPages }
      hsubMark hsubAllFields y hy
  · unfold gtScanPage
    apply foldl_gtShade_scanned_nodup
    exact nodup_insertId hnScan
  · intro q hq
    rw [gtPageSet_gtScanPage st pid]
    have hq0 : q ∈ insertId pid st.scannedPages := gtScanPage_scanned_subset st pid hq
    rcases (mem_insertId pid q st.scannedPages).mp hq0 with hqpid | hqold
    · rw [hqpid]
      rw [mem_gtPageSet]
      exact hpid
    · rw [mem_gtPageSet]
      have holdset : q ∈ gtPageSet st := hsubScan q hqold
      rw [mem_gtPageSet] at holdset
      exact holdset

inductive GTStep : GTState → GTState → Prop
  | shade {st : GTState} {x : Oid} :
      x ∈ heapIds st.heap → x ∉ st.marked → GTStep st (gtShade st x)
  | scan {st : GTState} {pid : Nat} :
      pid ∈ gtPageIds st → pid ∉ st.scannedPages → GTStep st (gtScanPage st pid)

theorem gtStep_sound {st st' : GTState} (hstep : GTStep st st')
    (hs : GTSound st) (hclosed : HeapClosed st.heap) : GTSound st' := by
  cases hstep with
  | @shade x hx hnot => exact gtShade_sound hs hx
  | @scan pid hpid hnot => exact gtScanPage_sound st pid hs hclosed hpid

theorem greenTea_step_invariant {st st' : GTState} (hstep : GTStep st st')
    (hinv : GTInv st) (hclosed : HeapClosed st.heap) : GTInv st' := by
  cases hstep with
  | @shade x hx hnot => exact gtInv_shade hinv
  | @scan pid hpid hnot => exact gtInv_scan hinv hclosed

theorem gtShade_marked_length_eq_or_succ (st : GTState) (x : Oid)
    (hn : st.marked.Nodup) :
    (gtShade st x).marked.length = st.marked.length ∨
    (gtShade st x).marked.length = st.marked.length + 1 := by
  unfold gtShade
  by_cases hx : x ∈ st.marked
  · simp [hx]
  · simp only [hx, ↓reduceIte]
    cases hlook : heapLookup st.heap x with
    | none => simp
    | some o =>
        have hinc : (insertId x st.marked).length = st.marked.length + 1 :=
          length_insertId_of_not_mem hx
        cases natLookup st.pageOf x <;> simp [hinc]

theorem foldl_gtShade_progress (xs : List Oid) (st : GTState)
    (hnMark : st.marked.Nodup) (hnScan : st.scannedPages.Nodup) :
    st.scannedPages.length ≤
      (xs.foldl (fun s x => gtShade s x) st).scannedPages.length +
        ((xs.foldl (fun s x => gtShade s x) st).marked.length - st.marked.length) := by
  induction xs generalizing st with
  | nil => simp
  | cons x rest ih =>
      simp only [List.foldl]
      have hstepLen := gtShade_marked_length_eq_or_succ st x hnMark
      have hMle1 := gtShade_marked_length_le st x hnMark
      have hnM1 := gtShade_marked_nodup (st := st) (x := x) hnMark
      have hnS1 := gtShade_scanned_nodup (st := st) (x := x) hnScan
      have hleF := foldl_gtShade_marked_length_ge rest (gtShade st x) hnM1
      have hstepScan : st.scannedPages.length ≤
          (gtShade st x).scannedPages.length +
            ((gtShade st x).marked.length - st.marked.length) := by
        rcases hstepLen with heq | heq
        · have hEq : gtShade st x = st := gtShade_eq_of_marked_length_eq st x heq
          rw [hEq]
          simp
        · have hge := gtShade_scanned_length_ge st x hnScan
          rw [heq]
          simp only [Nat.add_sub_cancel_left]
          exact hge
      have hIH := ih (gtShade st x) hnM1 hnS1
      calc
        st.scannedPages.length ≤
            (gtShade st x).scannedPages.length +
              ((gtShade st x).marked.length - st.marked.length) := hstepScan
        _ ≤ ((rest.foldl (fun s x => gtShade s x) (gtShade st x)).scannedPages.length +
              ((rest.foldl (fun s x => gtShade s x) (gtShade st x)).marked.length -
                (gtShade st x).marked.length)) +
              ((gtShade st x).marked.length - st.marked.length) :=
              Nat.add_le_add_right hIH _
        _ = (rest.foldl (fun s x => gtShade s x) (gtShade st x)).scannedPages.length +
              ((rest.foldl (fun s x => gtShade s x) (gtShade st x)).marked.length -
                st.marked.length) := by omega

def gtRank (st : GTState) : Nat :=
  2 * ((heapIds st.heap).length - st.marked.length) +
    ((gtPageSet st).length - st.scannedPages.length)

theorem gtScanPage_scan_progress (st : GTState) (pid : Nat)
    (hnot : pid ∉ st.scannedPages)
    (hnMark : st.marked.Nodup) (hnScan : st.scannedPages.Nodup) :
    st.scannedPages.length + 1 ≤
      (gtScanPage st pid).scannedPages.length +
        ((gtScanPage st pid).marked.length - st.marked.length) := by
  unfold gtScanPage
  dsimp only
  have hbase : (insertId pid st.scannedPages).length = st.scannedPages.length + 1 :=
    length_insertId_of_not_mem hnot
  have h := foldl_gtShade_progress (gtPageFields st pid)
    { st with scannedPages := insertId pid st.scannedPages }
    hnMark (nodup_insertId hnScan)
  simpa [hbase] using h

theorem gtStep_rank_lt {st st' : GTState} (hstep : GTStep st st')
    (hs : GTSound st) (hclosed : HeapClosed st.heap) :
    gtRank st' < gtRank st := by
  rcases hs with ⟨hnH, hnM, hsubM, hnS, hsubS⟩
  cases hstep with
  | @shade x hx hnot =>
      have hxlook : heapLookup st.heap x ≠ none :=
        option_ne_none_of_some (Classical.choose_spec (heapIds_exists_lookup hx))
      have hMnew : (gtShade st x).marked = insertId x st.marked := by
        unfold gtShade
        simp only [hnot, ↓reduceIte]
        cases hlook : heapLookup st.heap x with
        | none => exact False.elim (hxlook hlook)
        | some o =>
            cases natLookup st.pageOf x <;> rfl
      have hM1 : (gtShade st x).marked.length = st.marked.length + 1 := by
        rw [hMnew]
        exact length_insertId_of_not_mem hnot
      have hHsame : (heapIds (gtShade st x).heap).length =
          (heapIds st.heap).length := by rw [gtShade_heap]
      have hP : (gtPageSet (gtShade st x)).length = (gtPageSet st).length := by
        rw [gtPageSet_gtShade]
      have hSle := gtShade_scanned_length_le st x
      have hSge := gtShade_scanned_length_ge st x hnS
      have hMleH := length_le_of_subset_nodup hsubM hnM hnH
      have hM1leH : (gtShade st x).marked.length ≤
          (heapIds (gtShade st x).heap).length := by
        have hsub1 := gtShade_marked_subset hsubM hx
        exact length_le_of_subset_nodup hsub1 (gtShade_marked_nodup hnM)
          (by rw [gtShade_heap]; exact hnH)
      have hSleP := length_le_of_subset_nodup hsubS hnS (nodup_gtPageSet st)
      have hS1leP1 : (gtShade st x).scannedPages.length ≤
          (gtPageSet (gtShade st x)).length := by
        have hsub1 : ∀ p ∈ (gtShade st x).scannedPages, p ∈ gtPageSet (gtShade st x) := by
          intro p hp
          rw [gtPageSet_gtShade]
          exact hsubS p (gtShade_scanned_subset st x hp)
        exact length_le_of_subset_nodup hsub1 (gtShade_scanned_nodup hnS) (nodup_gtPageSet _)
      unfold gtRank
      rw [hHsame, hM1, hP]
      omega
  | @scan pid hpid hnot =>
      have hs0 : GTSound st := ⟨hnH, hnM, hsubM, hnS, hsubS⟩
      have hsound' := gtScanPage_sound st pid hs0 hclosed hpid
      rcases hsound' with ⟨hnH', hnM', hsubM', hnS', hsubS'⟩
      have hHsame : (heapIds (gtScanPage st pid).heap).length =
          (heapIds st.heap).length := by rw [gtScanPage_heap]
      have hP : (gtPageSet (gtScanPage st pid)).length = (gtPageSet st).length := by
        rw [gtPageSet_gtScanPage]
      have hbaseLen : (insertId pid st.scannedPages).length =
          st.scannedPages.length + 1 := length_insertId_of_not_mem hnot
      have hgeM : st.marked.length ≤ (gtScanPage st pid).marked.length := by
        unfold gtScanPage
        dsimp only
        exact foldl_gtShade_marked_length_ge (gtPageFields st pid)
          { st with scannedPages := insertId pid st.scannedPages } hnM
      have hSle : (gtScanPage st pid).scannedPages.length ≤
          st.scannedPages.length + 1 := by
        unfold gtScanPage
        dsimp only
        calc
          (List.foldl (fun s x => gtShade s x)
              { st with scannedPages := insertId pid st.scannedPages }
              (gtPageFields st pid)).scannedPages.length
              ≤ (insertId pid st.scannedPages).length :=
                foldl_gtShade_scanned_length_le _ _
          _ = st.scannedPages.length + 1 := hbaseLen
      have hprog := gtScanPage_scan_progress st pid hnot hnM hnS
      have hMleH := length_le_of_subset_nodup hsubM hnM hnH
      have hMleH' := length_le_of_subset_nodup hsubM' hnM' hnH'
      have hSleP := length_le_of_subset_nodup hsubS hnS (nodup_gtPageSet st)
      have hSleP' : (gtScanPage st pid).scannedPages.length ≤
          (gtPageSet (gtScanPage st pid)).length :=
        length_le_of_subset_nodup hsubS' hnS' (nodup_gtPageSet _)
      unfold gtRank
      rw [hHsame, hP]
      omega

theorem greenTea_collection_terminates (st : GTState)
    (hs : GTSound st) (hclosed : HeapClosed st.heap) :
    WellFounded (fun a b : GTState =>
      GTStep b a ∧ GTSound a ∧ HeapClosed a.heap ∧
        GTSound b ∧ HeapClosed b.heap) := by
  have aux : ∀ (r : Nat) (x : GTState), gtRank x = r →
      Acc (fun a b : GTState =>
        GTStep b a ∧ GTSound a ∧ HeapClosed a.heap ∧
          GTSound b ∧ HeapClosed b.heap) x := by
    intro r
    induction r using Nat.strongRecOn with
    | ind r ih =>
        intro x hr
        apply Acc.intro x
        intro y hy
        rcases hy with ⟨hstep, hyS, hyC, hxS, hxC⟩
        have hlt : gtRank y < r := by
          rw [← hr]
          exact gtStep_rank_lt hstep hxS hxC
        exact ih (gtRank y) hlt y rfl
  exact WellFounded.intro (fun x => aux (gtRank x) x rfl)

end XDesign.GC
