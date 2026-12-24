/-
  XDesign.Stdlib.Collections
  ---------------------------
  Lean 4 models and machine-checked contracts for X standard-library
  collections and collection algorithms:

  * `collections.x` — Set, Deque, PriorityQueue, SortedMap, BitSet, SortedSet
  * `sortx.x`       — arg_min, arg_max, equal_range
  * `heapx.x`       — binary-heap up/down/init/push/pop/remove (callback interface)
  * `suffixarray.x` — suffix comparison, suffix-array construction, lookup
  * `coll2x.x`      — deque swap-remove/splice/extract_if, heap refresh
  * `collx.x`       — sorted-map bounds / split_off
  * `iterators.x`   — lazy list/slice iterators, take/skip/chain/range
  * `rangex.x`      — integer range containment / iteration
  * `lists.x`, `maps.x` — selected list/map laws

  All models are pure functional descriptions of the X source algorithms.
  No Mathlib, no `sorry`, no custom axioms.
-/
namespace XDesign.Stdlib.Collections

/-! ## Generic list and array helpers -/

section Helpers

variable {α : Type}

@[simp] theorem length_set_eq (l : List α) (i : Nat) (a : α) :
    (l.set i a).length = l.length := List.length_set

@[simp] theorem getElem?_set_self (l : List α) (i : Nat) (a : α) :
    (l.set i a)[i]? = if i < l.length then some a else none := by
  simp [List.getElem?_set]

/-- Insert `x` at index `i`, matching the shift loop of `lists_insert`: at
    `i = 0` it prepends; otherwise it walks past one element and recurses.
    (On out-of-range indices it appends; callers guard bounds.) -/
def listInsertAt (i : Nat) (x : α) : List α → List α
  | [] => [x]
  | y :: ys =>
    match i with
    | 0 => x :: y :: ys
    | k + 1 => y :: listInsertAt k x ys

theorem listInsertAt_take_drop (i : Nat) (x : α) (l : List α) (h : i ≤ l.length) :
    listInsertAt i x l = l.take i ++ x :: l.drop i := by
  induction l generalizing i with
  | nil =>
    have h0 : i = 0 := by simp at h; omega
    subst h0
    simp [listInsertAt]
  | cons y ys ih =>
    cases i with
    | zero => simp [listInsertAt]
    | succ k =>
      have hk : k ≤ ys.length := by simpa using h
      simp [listInsertAt, ih k hk, List.take_succ_cons, List.drop_succ_cons]

theorem listInsertAt_length (i : Nat) (x : α) (l : List α) (h : i ≤ l.length) :
    (listInsertAt i x l).length = l.length + 1 := by
  rw [listInsertAt_take_drop i x l h]
  simp
  omega

theorem listInsertAt_perm (i : Nat) (x : α) (l : List α) (h : i ≤ l.length) :
    (listInsertAt i x l).Perm (x :: l) := by
  rw [listInsertAt_take_drop i x l h]
  have hp : (l.take i ++ x :: l.drop i).Perm (x :: (l.take i ++ l.drop i)) :=
    List.perm_middle
  rw [List.take_append_drop] at hp
  exact hp

theorem listInsertAt_mem (i : Nat) (x : α) (l : List α) (h : i ≤ l.length) (y : α) :
    y ∈ listInsertAt i x l ↔ y = x ∨ y ∈ l := by
  have hsplit : y ∈ l ↔ y ∈ l.take i ∨ y ∈ l.drop i := by
    rw [← List.mem_append, List.take_append_drop]
  rw [listInsertAt_take_drop i x l h, List.mem_append, hsplit, List.mem_cons]
  simp [or_assoc, or_left_comm, or_comm]

/-- Remove the element at index `i`, matching the left-shift loop of
    `lists_remove`; out-of-range returns `none` and leaves the list unchanged. -/
def listRemoveAt : Nat → List α → Option α × List α
  | _, [] => (none, [])
  | 0, y :: ys => (some y, ys)
  | k + 1, y :: ys =>
    let r := listRemoveAt k ys
    (r.1, y :: r.2)

theorem listRemoveAt_eq_none (i : Nat) (l : List α) (h : l.length ≤ i) :
    listRemoveAt i l = (none, l) := by
  induction l generalizing i with
  | nil => simp [listRemoveAt]
  | cons y ys ih =>
    cases i with
    | zero => simp at h
    | succ k =>
      have hk : ys.length ≤ k := by simpa using h
      have ih' := ih k hk
      cases hr : listRemoveAt k ys with
      | mk o rest =>
        rw [hr] at ih'
        simp only [listRemoveAt, hr]
        simp only [Prod.mk.injEq] at ih'
        rw [ih'.1, ih'.2]

theorem listRemoveAt_spec (i : Nat) (l : List α) (h : i < l.length) :
    (listRemoveAt i l).1 = some l[i] ∧
      l.Perm (l[i] :: (listRemoveAt i l).2) := by
  induction l generalizing i with
  | nil => simp at h
  | cons y ys ih =>
    cases i with
    | zero =>
      simp [listRemoveAt]
    | succ k =>
      have hk : k < ys.length := by simpa using h
      have ih' := ih k hk
      cases hr : listRemoveAt k ys with
      | mk o rest =>
        rw [hr] at ih'
        simp only at ih'
        simp only [listRemoveAt, hr, List.getElem_cons_succ]
        refine ⟨ih'.1, ?_⟩
        -- (y :: ys) Perm (ys[k] :: y :: rest)
        have h1 : (y :: ys).Perm (y :: (ys[k] :: rest)) :=
          List.Perm.cons y ih'.2
        have h2 : (y :: (ys[k] :: rest)).Perm (ys[k] :: (y :: rest)) :=
          List.Perm.swap (ys[k]) y rest
        exact List.Perm.trans h1 h2

theorem listRemoveAt_length (i : Nat) (l : List α) :
    (listRemoveAt i l).2.length =
      if i < l.length then l.length - 1 else l.length := by
  by_cases h : i < l.length
  · rw [if_pos h]
    have sp := listRemoveAt_spec i l h
    have hp := List.Perm.length_eq sp.2
    simp only [List.length_cons] at hp
    omega
  · rw [if_neg h]
    have hle : l.length ≤ i := by omega
    rw [listRemoveAt_eq_none i l hle]

theorem listRemoveAt_perm_of_mem (i : Nat) (l : List α) (h : i < l.length) (y : α) :
    y ∈ l ↔ y = l[i] ∨ y ∈ (listRemoveAt i l).2 := by
  have sp := listRemoveAt_spec i l h
  have hmem := List.Perm.mem_iff (a := y) sp.2
  simp [hmem]

end Helpers

/-! ## 1. Set (`collections.x`)

The X `Set` is a `{T: boolean}` map. We model its membership state as a
characteristic function `α → Bool` and prove that every loop in
`collections.x` (which iterates `members.keys()`) computes the expected
membership predicate. The predicate-level algebra (union/intersection/
difference/symmetric difference) is then characterized pointwise. -/

section SetModel

variable {α : Type}

/-- Characteristic-function view of `Set.members`. -/
abbrev SetFn (α : Type) := α → Bool

/-- `ks` is a key listing of the set predicate `f`. -/
def SetRep (ks : List α) (f : SetFn α) : Prop :=
  (∀ x, x ∈ ks ↔ f x = true) ∧ ks.Nodup

/-- Insert every key of `ks` into `f`, matching `collections_set_from_list`,
    `collections_set_clone`, and `collections_set_extend`. -/
def addKeys [DecidableEq α] (f : SetFn α) : List α → SetFn α
  | [], y => f y
  | k :: ks, y => decide (y = k) || addKeys f ks y

theorem addKeys_apply [DecidableEq α] (f : SetFn α) (ks : List α) (y : α) :
    addKeys f ks y = true ↔ y ∈ ks ∨ f y = true := by
  induction ks with
  | nil => simp [addKeys]
  | cons k rest ih =>
    simp only [addKeys, Bool.or_eq_true, decide_eq_true_eq, List.mem_cons, ih]
    constructor
    · rintro (h | h | h)
      · exact Or.inl (Or.inl h)
      · exact Or.inl (Or.inr h)
      · exact Or.inr h
    · rintro ((h | h) | h)
      · exact Or.inl h
      · exact Or.inr (Or.inl h)
      · exact Or.inr (Or.inr h)

def setFromList [DecidableEq α] (items : List α) : SetFn α :=
  addKeys (fun _ => false) items

theorem setFromList_mem [DecidableEq α] (items : List α) (x : α) :
    setFromList items x = true ↔ x ∈ items := by
  simp [setFromList, addKeys_apply]

/-- `collections_set_add`: returns `false` if already present, otherwise
    inserts `value` and returns `true`. -/
def setAdd [DecidableEq α] (s : SetFn α) (x : α) : Bool × SetFn α :=
  if s x = true then (false, s)
  else (true, fun y => decide (y = x) || s y)

theorem setAdd_mem_iff [DecidableEq α] (s : SetFn α) (x y : α) :
    (setAdd s x).2 y = true ↔ y = x ∨ s y = true := by
  unfold setAdd
  cases hs : s x <;> by_cases hyx : y = x
  · subst hyx; simp [hs]
  · simp [hs, hyx]
  · subst hyx; simp [hs]
  · simp [hs, hyx, Bool.or_eq_true, decide_eq_true_eq]

theorem setAdd_changed_iff [DecidableEq α] (s : SetFn α) (x : α) :
    (setAdd s x).1 = true ↔ s x = false := by
  unfold setAdd
  cases hs : s x <;> simp [hs]

/-- `collections_set_remove`: only removes when present; returns whether a
    removal happened. -/
def setRemove [DecidableEq α] (s : SetFn α) (x : α) : Bool × SetFn α :=
  if s x = true then (true, fun y => decide (y ≠ x) && s y)
  else (false, s)

theorem setRemove_mem_iff [DecidableEq α] (s : SetFn α) (x y : α) :
    (setRemove s x).2 y = true ↔ y ≠ x ∧ s y = true := by
  unfold setRemove
  cases hs : s x <;> by_cases hyx : y = x
  · subst hyx; simp [hs]
  · simp [hs, hyx, Bool.and_eq_true, decide_eq_true_eq]
  · subst hyx; simp [hs]
  · simp [hs, hyx, Bool.and_eq_true, decide_eq_true_eq]

theorem setRemove_changed_iff [DecidableEq α] (s : SetFn α) (x : α) :
    (setRemove s x).1 = true ↔ s x = true := by
  unfold setRemove
  cases hs : s x <;> simp [hs]

theorem setAdd_idempotent [DecidableEq α] (s : SetFn α) (x : α) :
    (setAdd (setAdd s x).2 x).2 = (setAdd s x).2 := by
  funext y
  apply Bool.eq_iff_iff.mpr
  simp only [setAdd_mem_iff]
  by_cases hy : y = x <;> simp [hy]

theorem setRemove_after_add [DecidableEq α] (s : SetFn α) (x y : α) :
    (setRemove (setAdd s x).2 x).2 y = true ↔ y ≠ x ∧ s y = true := by
  rw [setRemove_mem_iff, setAdd_mem_iff]
  by_cases hy : y = x <;> simp [hy]

theorem setRemove_after_remove [DecidableEq α] (s : SetFn α) (x y : α) :
    (setRemove (setRemove s x).2 x).2 y = (setRemove s x).2 y := by
  apply Bool.eq_iff_iff.mpr
  simp only [setRemove_mem_iff]
  by_cases hy : y = x <;> simp [hy]

/-- Clone: `collections_set_clone` iterates `keys()` and re-inserts them. -/
def setCloneKeys [DecidableEq α] (ks : List α) : SetFn α := addKeys (fun _ => false) ks

theorem setCloneKeys_apply [DecidableEq α] {ks : List α} {f : SetFn α} (h : SetRep ks f) (y : α) :
    setCloneKeys ks y = true ↔ f y = true := by
  rw [setCloneKeys, addKeys_apply]
  simpa using h.1 y

/-- Extend / union loop: `collections_set_extend`. -/
def setExtendKeys [DecidableEq α] (s : SetFn α) (ks : List α) : SetFn α := addKeys s ks

theorem setExtendKeys_apply [DecidableEq α] {ks : List α} {g : SetFn α} (h : SetRep ks g)
    (s : SetFn α) (y : α) :
    setExtendKeys s ks y = true ↔ s y = true ∨ g y = true := by
  rw [setExtendKeys, addKeys_apply]
  constructor
  · rintro (hy | hs)
    · exact Or.inr ((h.1 y).mp hy)
    · exact Or.inl hs
  · rintro (hs | hg)
    · exact Or.inr hs
    · exact Or.inl ((h.1 y).mpr hg)

/-- The `if key in second.members` insertion loop used by intersection,
    difference and retain. -/
def selectKeys [DecidableEq α] (p : α → Bool) (ks : List α) : SetFn α :=
  addKeys (fun _ => false) (ks.filter p)

theorem selectKeys_apply [DecidableEq α] (p : α → Bool) (ks : List α) (y : α) :
    selectKeys p ks y = true ↔ y ∈ ks ∧ p y = true := by
  rw [selectKeys, addKeys_apply, List.mem_filter]
  simp

def setIntersectionKeys [DecidableEq α] (b : SetFn α) (ks : List α) : SetFn α :=
  selectKeys (fun k => b k) ks

theorem setIntersectionKeys_apply [DecidableEq α] {ks : List α} {a b : SetFn α}
    (h : SetRep ks a) (y : α) :
    setIntersectionKeys b ks y = true ↔ a y = true ∧ b y = true := by
  rw [setIntersectionKeys, selectKeys_apply]
  constructor
  · rintro ⟨hm, hb⟩; exact ⟨(h.1 y).mp hm, hb⟩
  · rintro ⟨ha, hb⟩; exact ⟨(h.1 y).mpr ha, hb⟩

def setDifferenceKeys [DecidableEq α] (b : SetFn α) (ks : List α) : SetFn α :=
  selectKeys (fun k => !b k) ks

theorem setDifferenceKeys_apply [DecidableEq α] {ks : List α} {a b : SetFn α}
    (h : SetRep ks a) (y : α) :
    setDifferenceKeys b ks y = true ↔ a y = true ∧ b y = false := by
  rw [setDifferenceKeys, selectKeys_apply]
  constructor
  · rintro ⟨hm, hb⟩
    refine ⟨(h.1 y).mp hm, ?_⟩
    simpa [Bool.not_eq_true] using hb
  · rintro ⟨ha, hb⟩
    refine ⟨(h.1 y).mpr ha, ?_⟩
    simpa [Bool.not_eq_true] using hb

def setRetainKeys [DecidableEq α] (p : α → Bool) (ks : List α) : SetFn α := selectKeys p ks

theorem setRetainKeys_apply [DecidableEq α] {ks : List α} {a : SetFn α}
    (h : SetRep ks a) (p : α → Bool) (y : α) :
    setRetainKeys p ks y = true ↔ a y = true ∧ p y = true := by
  rw [setRetainKeys, selectKeys_apply]
  constructor
  · rintro ⟨hm, hp⟩; exact ⟨(h.1 y).mp hm, hp⟩
  · rintro ⟨ha, hp⟩; exact ⟨(h.1 y).mpr ha, hp⟩

def setIsSubsetKeys (b : SetFn α) (ks : List α) : Bool :=
  ks.all (fun k => b k)

theorem setIsSubsetKeys_eq_true {ks : List α} {a b : SetFn α}
    (h : SetRep ks a) :
    setIsSubsetKeys b ks = true ↔ ∀ x, a x = true → b x = true := by
  rw [setIsSubsetKeys, List.all_eq_true]
  constructor
  · intro H x hx
    exact H x ((h.1 x).mpr hx)
  · intro H k hk
    exact H k ((h.1 k).mp hk)

def setIsDisjointKeys (b : SetFn α) (ks : List α) : Bool :=
  ks.all (fun k => !b k)

theorem setIsDisjointKeys_eq_true {ks : List α} {a b : SetFn α}
    (h : SetRep ks a) :
    setIsDisjointKeys b ks = true ↔ ∀ x, a x = true → b x = false := by
  rw [setIsDisjointKeys, List.all_eq_true]
  constructor
  · intro H x hx
    have hb := H x ((h.1 x).mpr hx)
    simpa [Bool.not_eq_true] using hb
  · intro H k hk
    have hb := H k ((h.1 k).mp hk)
    simpa [Bool.not_eq_true] using hb

/-- Predicate-level set algebra corresponding to `collections_set_union`,
    `collections_set_intersection`, `collections_set_difference` and
    `collections_set_symmetric_difference`. -/
def setUnion (a b : SetFn α) : SetFn α := fun y => a y || b y
def setIntersection (a b : SetFn α) : SetFn α := fun y => a y && b y
def setDifference (a b : SetFn α) : SetFn α := fun y => a y && !b y
def setSymDiff (a b : SetFn α) : SetFn α :=
  setDifference (setUnion a b) (setIntersection a b)

theorem setUnion_mem_iff (a b : SetFn α) (y : α) :
    setUnion a b y = true ↔ a y = true ∨ b y = true := by
  simp [setUnion, Bool.or_eq_true]

theorem setIntersection_mem_iff (a b : SetFn α) (y : α) :
    setIntersection a b y = true ↔ a y = true ∧ b y = true := by
  simp [setIntersection, Bool.and_eq_true]

theorem setDifference_mem_iff (a b : SetFn α) (y : α) :
    setDifference a b y = true ↔ a y = true ∧ b y = false := by
  simp [setDifference, Bool.and_eq_true, Bool.not_eq_true]

theorem setSymDiff_mem_iff (a b : SetFn α) (y : α) :
    setSymDiff a b y = true ↔
      (a y = true ∧ b y = false) ∨ (b y = true ∧ a y = false) := by
  unfold setSymDiff setDifference setUnion setIntersection
  cases a y <;> cases b y <;> decide

theorem setUnion_comm (a b : SetFn α) : setUnion a b = setUnion b a := by
  funext y; unfold setUnion; cases a y <;> cases b y <;> rfl

theorem setUnion_assoc (a b c : SetFn α) :
    setUnion (setUnion a b) c = setUnion a (setUnion b c) := by
  funext y; unfold setUnion; cases a y <;> cases b y <;> cases c y <;> rfl

theorem setUnion_idem (a : SetFn α) : setUnion a a = a := by
  funext y; unfold setUnion; cases a y <;> rfl

theorem setIntersection_comm (a b : SetFn α) :
    setIntersection a b = setIntersection b a := by
  funext y; unfold setIntersection; cases a y <;> cases b y <;> rfl

theorem setIntersection_assoc (a b c : SetFn α) :
    setIntersection (setIntersection a b) c = setIntersection a (setIntersection b c) := by
  funext y; unfold setIntersection; cases a y <;> cases b y <;> cases c y <;> rfl

theorem setIntersection_idem (a : SetFn α) : setIntersection a a = a := by
  funext y; unfold setIntersection; cases a y <;> rfl

theorem setUnion_subset_left (a b : SetFn α) (y : α)
    (h : a y = true) : setUnion a b y = true := by
  rw [setUnion_mem_iff]; exact Or.inl h

theorem setUnion_subset_right (a b : SetFn α) (y : α)
    (h : b y = true) : setUnion a b y = true := by
  rw [setUnion_mem_iff]; exact Or.inr h

theorem setIntersection_subset_left (a b : SetFn α) (y : α)
    (h : setIntersection a b y = true) : a y = true :=
  (setIntersection_mem_iff a b y).mp h |>.1

theorem setIntersection_subset_right (a b : SetFn α) (y : α)
    (h : setIntersection a b y = true) : b y = true :=
  (setIntersection_mem_iff a b y).mp h |>.2

theorem setDifference_subset (a b : SetFn α) (y : α)
    (h : setDifference a b y = true) : a y = true :=
  (setDifference_mem_iff a b y).mp h |>.1

theorem setDifference_disjoint (a b : SetFn α) (y : α)
    (h1 : setDifference a b y = true) (h2 : setIntersection a b y = true) : False := by
  have hb0 := (setDifference_mem_iff a b y).mp h1 |>.2
  have hb1 := (setIntersection_mem_iff a b y).mp h2 |>.2
  rw [hb0] at hb1
  exact Bool.noConfusion hb1

theorem setUnion_inter_absorb (a b : SetFn α) :
    setUnion a (setIntersection a b) = a := by
  funext y
  change (a y || (a y && b y)) = a y
  cases a y <;> cases b y <;> rfl

theorem setIntersection_union_absorb (a b : SetFn α) :
    setIntersection a (setUnion a b) = a := by
  funext y
  change (a y && (a y || b y)) = a y
  cases a y <;> cases b y <;> rfl

theorem setRep_empty : SetRep ([] : List α) (fun _ => false) := by
  simp [SetRep]

end SetModel

/-! ## 2. Deque (`collections.x`)

`Deque<T>` is a `{ items: [T] }` record; index 0 is the front. Each function
below is a direct list model of the corresponding X function. -/

section DequeModel

variable {α : Type}

def dequePushFront (d : List α) (v : α) : List α := v :: d
def dequePushBack (d : List α) (v : α) : List α := d ++ [v]

theorem dequePushFront_mem_iff (d : List α) (v x : α) :
    x ∈ dequePushFront d v ↔ x = v ∨ x ∈ d := by
  simp [dequePushFront]

theorem dequePushBack_mem_iff (d : List α) (v x : α) :
    x ∈ dequePushBack d v ↔ x ∈ d ∨ x = v := by
  simp [dequePushBack]

theorem dequePushBack_length (d : List α) (v : α) :
    (dequePushBack d v).length = d.length + 1 := by
  simp [dequePushBack]

theorem dequePushFront_length (d : List α) (v : α) :
    (dequePushFront d v).length = d.length + 1 := by
  rfl

def dequePopFront : List α → Option α × List α
  | [] => (none, [])
  | x :: xs => (some x, xs)

def dequePopBack : List α → Option α × List α
  | [] => (none, [])
  | x :: xs =>
    match dequePopBack xs with
    | (some y, rest) => (some y, x :: rest)
    | (none, _) => (some x, [])

theorem dequePopBack_nil : dequePopBack ([] : List α) = (none, []) := rfl

theorem dequePopBack_append (l : List α) (x : α) :
    dequePopBack (l ++ [x]) = (some x, l) := by
  induction l with
  | nil => simp [dequePopBack]
  | cons y ys ih =>
    simp [dequePopBack, ih]

theorem dequePopFront_append_cons (x : α) (xs : List α) :
    dequePopFront (x :: xs) = (some x, xs) := rfl

theorem dequePopBack_spec (d : List α) :
    (d = [] ∧ dequePopBack d = (none, [])) ∨
    ∃ x rest, d = rest ++ [x] ∧ dequePopBack d = (some x, rest) := by
  induction d with
  | nil => exact Or.inl ⟨rfl, rfl⟩
  | cons y ys ih =>
    cases ys with
    | nil => exact Or.inr ⟨y, [], by simp, rfl⟩
    | cons z zs =>
      rcases ih with ⟨h, _⟩ | ⟨x, rest, hd, hpop⟩
      · exact absurd h (by simp)
      · refine Or.inr ⟨x, y :: rest, ?_, ?_⟩
        · rw [hd]; simp [List.cons_append]
        · have step : dequePopBack (y :: z :: zs) =
              match dequePopBack (z :: zs) with
              | (some v, r) => (some v, y :: r)
              | (none, _) => (some y, []) := rfl
          rw [step, hpop]

theorem dequePopBack_length (d : List α) :
    (dequePopBack d).2.length = if d = [] then 0 else d.length - 1 := by
  rcases dequePopBack_spec d with ⟨rfl, h⟩ | ⟨x, rest, hd, hpop⟩
  · rfl
  · rw [hd] at hpop ⊢
    rw [hpop]
    simp

theorem dequePopBack_perm (d : List α) {x : α} {rest : List α}
    (h : dequePopBack d = (some x, rest)) : d.Perm (x :: rest) := by
  rcases dequePopBack_spec d with ⟨rfl, hnil⟩ | ⟨y, r, hd, hpop⟩
  · rw [hnil] at h; simp at h
  · rw [hpop] at h
    simp only [Prod.mk.injEq, Option.some.injEq] at h
    rcases h with ⟨rfl, rfl⟩
    rw [hd]
    simpa using (List.perm_middle (l₁ := r) (a := x) (l₂ := []))

theorem dequePopFront_length (d : List α) :
    (dequePopFront d).2.length = if d = [] then 0 else d.length - 1 := by
  cases d with
  | nil => simp [dequePopFront]
  | cons x xs => simp [dequePopFront]

theorem dequePopFront_perm (d : List α) {x : α} {rest : List α}
    (h : dequePopFront d = (some x, rest)) : d.Perm (x :: rest) := by
  cases d with
  | nil => simp [dequePopFront] at h
  | cons y ys =>
    simp [dequePopFront] at h
    rcases h with ⟨rfl, rfl⟩
    exact List.Perm.refl _

def dequePeekFront : List α → Option α
  | [] => none
  | x :: _ => some x

def dequePeekBack (d : List α) : Option α := d.getLast?

theorem dequePeekBack_append (l : List α) (x : α) :
    dequePeekBack (l ++ [x]) = some x := by
  simp [dequePeekBack]

theorem dequePeekFront_cons (x : α) (xs : List α) :
    dequePeekFront (x :: xs) = some x := rfl


def dequeContains [DecidableEq α] (x : α) : List α → Bool
  | [] => false
  | y :: ys => if y = x then true else dequeContains x ys

theorem dequeContains_eq_true [DecidableEq α] (x : α) (d : List α) :
    dequeContains x d = true ↔ x ∈ d := by
  induction d with
  | nil => simp [dequeContains]
  | cons y ys ih =>
    by_cases h : y = x
    · subst h; simp [dequeContains]
    · have hxy : x ≠ y := Ne.symm h
      simp [dequeContains, h, hxy, ih]

/-- `collections_deque_insert` with the signed-index guard. -/
def dequeInsert (index : Int) (v : α) (d : List α) : Bool × List α :=
  if index < 0 ∨ index > (d.length : Int) then (false, d)
  else (true, listInsertAt index.toNat v d)

theorem dequeInsert_length (index : Int) (v : α) (d : List α) :
    (dequeInsert index v d).2.length =
      if index < 0 ∨ index > (d.length : Int) then d.length else d.length + 1 := by
  unfold dequeInsert
  by_cases h : index < 0 ∨ index > (d.length : Int)
  · simp [h]
  · have hle : index.toNat ≤ d.length := Int.toNat_le.mpr (by omega)
    simp [h, listInsertAt_length index.toNat v d hle]

theorem dequeInsert_mem (index : Int) (v : α) (d : List α)
    (h0 : 0 ≤ index) (h1 : index ≤ (d.length : Int)) (y : α) :
    y ∈ (dequeInsert index v d).2 ↔ y = v ∨ y ∈ d := by
  have hguard : ¬ (index < 0 ∨ index > (d.length : Int)) := by omega
  have hle : index.toNat ≤ d.length := Int.toNat_le.mpr h1
  unfold dequeInsert
  rw [if_neg hguard]
  exact listInsertAt_mem index.toNat v d hle y

theorem dequeInsert_perm (index : Int) (v : α) (d : List α)
    (h0 : 0 ≤ index) (h1 : index ≤ (d.length : Int)) :
    (dequeInsert index v d).2.Perm (v :: d) := by
  have hguard : ¬ (index < 0 ∨ index > (d.length : Int)) := by omega
  have hle : index.toNat ≤ d.length := Int.toNat_le.mpr h1
  unfold dequeInsert
  rw [if_neg hguard]
  exact listInsertAt_perm index.toNat v d hle

/-- `collections_deque_remove` with the signed-index guard. -/
def dequeRemove (index : Int) (d : List α) : Option α × List α :=
  if index < 0 ∨ index >= (d.length : Int) then (none, d)
  else listRemoveAt index.toNat d

theorem dequeRemove_out_of_range (index : Int) (d : List α)
    (h : index < 0 ∨ index >= (d.length : Int)) :
    dequeRemove index d = (none, d) := by
  unfold dequeRemove; exact if_pos h

theorem dequeRemove_length (index : Int) (d : List α) :
    (dequeRemove index d).2.length =
      if index < 0 ∨ index >= (d.length : Int) then d.length else d.length - 1 := by
  unfold dequeRemove
  by_cases h : index < 0 ∨ index >= (d.length : Int)
  · simp [h]
  · have h0 : 0 ≤ index := by omega
    have h1 : index < (d.length : Int) := by omega
    have hidx : index.toNat < d.length := by
      rw [Int.toNat_lt h0]; exact h1
    simp [h, listRemoveAt_length, hidx]

theorem dequeRemove_spec (index : Int) (d : List α)
    (h0 : 0 ≤ index) (h1 : index < (d.length : Int)) :
    (dequeRemove index d).1 = some d[index.toNat] ∧
      d.Perm (d[index.toNat] :: (dequeRemove index d).2) := by
  have hguard : ¬ (index < 0 ∨ index >= (d.length : Int)) := by omega
  have hidx : index.toNat < d.length := by
    rw [Int.toNat_lt h0]; exact h1
  unfold dequeRemove
  rw [if_neg hguard]
  exact listRemoveAt_spec index.toNat d hidx

/-- `collections_deque_swap`: swap two in-range positions. -/
def dequeSwapAt (i j : Nat) (d : List α) : List α :=
  match d[i]?, d[j]? with
  | some x, some y => (d.set i y).set j x
  | _, _ => d

theorem dequeSwapAt_length (i j : Nat) (d : List α) :
    (dequeSwapAt i j d).length = d.length := by
  unfold dequeSwapAt
  split <;> simp

theorem dequeSwapAt_getElem? (i j : Nat) (d : List α)
    (hi : i < d.length) (hj : j < d.length) (k : Nat) :
    (dequeSwapAt i j d)[k]? =
      if k = i then some d[j] else if k = j then some d[i] else d[k]? := by
  have hi' : d[i]? = some d[i] := List.getElem?_eq_getElem hi
  have hj' : d[j]? = some d[j] := List.getElem?_eq_getElem hj
  unfold dequeSwapAt
  rw [hi', hj']
  show ((d.set i d[j]).set j d[i])[k]? = _
  by_cases hki : k = i
  · subst k
    rw [if_pos rfl]
    by_cases hij : i = j
    · subst j
      simp [List.getElem?_set, hi]
    · simp [List.getElem?_set, hij, Ne.symm hij, hi]
  · rw [if_neg hki]
    by_cases hkj : k = j
    · subst k
      simp [List.getElem?_set, hj, hki]
    · rw [if_neg hkj]
      have hjk : j ≠ k := Ne.symm hkj
      have hik : i ≠ k := fun h => hki h.symm
      simp [List.getElem?_set, hjk, hik]

theorem dequeSwapAt_getElem?_left (i j : Nat) (d : List α)
    (hi : i < d.length) (hj : j < d.length) :
    (dequeSwapAt i j d)[i]? = some d[j] := by
  rw [dequeSwapAt_getElem? i j d hi hj i, if_pos rfl]

theorem dequeSwapAt_getElem?_right (i j : Nat) (d : List α)
    (hi : i < d.length) (hj : j < d.length) :
    (dequeSwapAt i j d)[j]? = some d[i] := by
  rw [dequeSwapAt_getElem? i j d hi hj j]
  by_cases hij : j = i
  · subst j
    rw [if_pos rfl]
  · rw [if_neg hij, if_pos rfl]

theorem dequeSwapAt_involutive (i j : Nat) (d : List α)
    (hi : i < d.length) (hj : j < d.length) :
    dequeSwapAt i j (dequeSwapAt i j d) = d := by
  apply List.ext_getElem?
  intro k
  have hlen : (dequeSwapAt i j d).length = d.length := dequeSwapAt_length i j d
  by_cases hk : k < d.length
  · have hi' : i < (dequeSwapAt i j d).length := by rw [hlen]; exact hi
    have hj' : j < (dequeSwapAt i j d).length := by rw [hlen]; exact hj
    by_cases hki : k = i
    · subst k
      rw [dequeSwapAt_getElem? i j (dequeSwapAt i j d) hi' hj' i, if_pos rfl]
      have hright := dequeSwapAt_getElem?_right i j d hi hj
      have hget : (dequeSwapAt i j d)[j] = d[i] := by
        have h1 := List.getElem?_eq_getElem hj'
        rw [hright] at h1
        exact (Option.some.inj h1).symm
      rw [hget]
      exact (List.getElem?_eq_getElem hi).symm
    · by_cases hkj : k = j
      · subst k
        rw [dequeSwapAt_getElem? i j (dequeSwapAt i j d) hi' hj' j]
        rw [if_neg hki, if_pos rfl]
        have hleft := dequeSwapAt_getElem?_left i j d hi hj
        have hget : (dequeSwapAt i j d)[i] = d[j] := by
          have h1 := List.getElem?_eq_getElem hi'
          rw [hleft] at h1
          exact (Option.some.inj h1).symm
        rw [hget]
        exact (List.getElem?_eq_getElem hj).symm
      · rw [dequeSwapAt_getElem? i j (dequeSwapAt i j d) hi' hj' k]
        rw [if_neg hki, if_neg hkj]
        rw [dequeSwapAt_getElem? i j d hi hj k]
        rw [if_neg hki, if_neg hkj]
  · have hnone : d[k]? = none := List.getElem?_eq_none (by omega)
    have hlen2 : (dequeSwapAt i j (dequeSwapAt i j d)).length = d.length := by
      rw [dequeSwapAt_length, hlen]
    have hnone' : (dequeSwapAt i j (dequeSwapAt i j d))[k]? = none :=
      List.getElem?_eq_none (by rw [hlen2]; omega)
    rw [hnone', hnone]

theorem dequeSwapAt_mem_forward (i j : Nat) (d : List α)
    (hi : i < d.length) (hj : j < d.length) (x : α) :
    x ∈ dequeSwapAt i j d → x ∈ d := by
  intro hx
  rcases List.mem_iff_getElem?.mp hx with ⟨k, hk⟩
  rw [dequeSwapAt_getElem? i j d hi hj k] at hk
  by_cases hki : k = i
  · rw [if_pos hki] at hk
    rw [Option.some.injEq] at hk
    rw [← hk]
    exact List.mem_iff_getElem.mpr ⟨j, hj, rfl⟩
  · rw [if_neg hki] at hk
    by_cases hkj : k = j
    · rw [if_pos hkj] at hk
      rw [Option.some.injEq] at hk
      rw [← hk]
      exact List.mem_iff_getElem.mpr ⟨i, hi, rfl⟩
    · rw [if_neg hkj] at hk
      exact List.mem_of_getElem? hk

theorem dequeSwapAt_mem_iff (i j : Nat) (d : List α)
    (hi : i < d.length) (hj : j < d.length) (x : α) :
    x ∈ dequeSwapAt i j d ↔ x ∈ d := by
  constructor
  · exact dequeSwapAt_mem_forward i j d hi hj x
  · intro hx
    have hlen : (dequeSwapAt i j d).length = d.length := dequeSwapAt_length i j d
    have hinv := dequeSwapAt_involutive i j d hi hj
    have hx' : x ∈ dequeSwapAt i j (dequeSwapAt i j d) := by rw [hinv]; exact hx
    exact dequeSwapAt_mem_forward i j (dequeSwapAt i j d)
      (by rw [hlen]; exact hi) (by rw [hlen]; exact hj) x hx'

/-- `collections_deque_rotate_left`: rotate left by `count` positions. -/
def rotateLeft (count : Int) (l : List α) : List α :=
  if l.length ≤ 1 then l
  else l.drop (count % (l.length : Int)).toNat ++
       l.take (count % (l.length : Int)).toNat

theorem rotateLeft_length (count : Int) (l : List α) :
    (rotateLeft count l).length = l.length := by
  unfold rotateLeft
  by_cases h : l.length ≤ 1
  · rw [if_pos h]
  · rw [if_neg h]
    have hpos : (0 : Int) < (l.length : Int) := by omega
    have hnon : 0 ≤ count % (l.length : Int) :=
      Int.emod_nonneg count (by omega)
    have hlt : count % (l.length : Int) < (l.length : Int) :=
      Int.emod_lt_of_pos count hpos
    have hlt' : (count % (l.length : Int)).toNat < l.length := by
      rw [Int.toNat_lt hnon]; exact hlt
    simp only [List.length_append, List.length_drop, List.length_take]
    omega

theorem rotateLeft_perm (count : Int) (l : List α) :
    (rotateLeft count l).Perm l := by
  unfold rotateLeft
  by_cases h : l.length ≤ 1
  · rw [if_pos h]
  · rw [if_neg h]
    have hp : (l.drop (count % (l.length : Int)).toNat ++
        l.take (count % (l.length : Int)).toNat).Perm
        (l.take (count % (l.length : Int)).toNat ++
        l.drop (count % (l.length : Int)).toNat) :=
      List.perm_append_comm
    rw [List.take_append_drop] at hp
    exact hp

theorem rotateLeft_mem_iff (count : Int) (l : List α) (x : α) :
    x ∈ rotateLeft count l ↔ x ∈ l :=
  List.Perm.mem_iff (a := x) (rotateLeft_perm count l)

theorem rotateLeft_zero (l : List α) : rotateLeft 0 l = l := by
  unfold rotateLeft
  by_cases h : l.length ≤ 1
  · rw [if_pos h]
  · rw [if_neg h, Int.zero_emod]
    simp only [Int.toNat_zero, List.drop_zero, List.take_zero, List.append_nil]

theorem rotateLeft_length_self (l : List α) :
    rotateLeft (l.length : Int) l = l := by
  unfold rotateLeft
  by_cases h : l.length ≤ 1
  · rw [if_pos h]
  · rw [if_neg h, Int.emod_self]
    simp only [Int.toNat_zero, List.drop_zero, List.take_zero, List.append_nil]

/-- `collections_deque_rotate_right`. -/
def rotateRight (count : Int) (l : List α) : List α :=
  if l.length ≤ 1 then l
  else
    let shift := (count % (l.length : Int)).toNat
    if shift = 0 then l else rotateLeft ((l.length : Int) - (shift : Int)) l

theorem rotateRight_length (count : Int) (l : List α) :
    (rotateRight count l).length = l.length := by
  unfold rotateRight
  by_cases h : l.length ≤ 1
  · rw [if_pos h]
  · rw [if_neg h]
    dsimp only
    by_cases hs : (count % (l.length : Int)).toNat = 0
    · rw [if_pos hs]
    · rw [if_neg hs]
      exact rotateLeft_length _ l

theorem rotateRight_perm (count : Int) (l : List α) :
    (rotateRight count l).Perm l := by
  unfold rotateRight
  by_cases h : l.length ≤ 1
  · rw [if_pos h]
  · rw [if_neg h]
    dsimp only
    by_cases hs : (count % (l.length : Int)).toNat = 0
    · rw [if_pos hs]
    · rw [if_neg hs]; exact rotateLeft_perm _ l

theorem rotateRight_mem_iff (count : Int) (l : List α) (x : α) :
    x ∈ rotateRight count l ↔ x ∈ l :=
  List.Perm.mem_iff (a := x) (rotateRight_perm count l)

/-- Clamped split position for `collections_deque_split_off`. -/
def splitPos (cut : Int) (n : Nat) : Nat :=
  if cut < 0 then 0 else if cut > (n : Int) then n else cut.toNat

theorem splitPos_le (cut : Int) (n : Nat) : splitPos cut n ≤ n := by
  unfold splitPos
  split
  · omega
  · rename_i h1
    split
    · omega
    · rename_i h2
      -- h1 : ¬ at < 0, h2 : ¬ at > n  (so 0 ≤ at ≤ n)
      exact Int.toNat_le.mpr (by omega)

def dequeSplitOff (cut : Int) (d : List α) : List α × List α :=
  let p := splitPos cut d.length
  (d.take p, d.drop p)

theorem dequeSplitOff_join (cut : Int) (d : List α) :
    (dequeSplitOff cut d).1 ++ (dequeSplitOff cut d).2 = d := by
  simp [dequeSplitOff, List.take_append_drop]

theorem dequeSplitOff_lengths (cut : Int) (d : List α) :
    (dequeSplitOff cut d).1.length + (dequeSplitOff cut d).2.length = d.length := by
  have h := congrArg List.length (dequeSplitOff_join cut d)
  simpa [List.length_append] using h

theorem dequeSplitOff_mem_iff (cut : Int) (d : List α) (x : α) :
    x ∈ (dequeSplitOff cut d).1 ∨ x ∈ (dequeSplitOff cut d).2 ↔ x ∈ d := by
  rw [← List.mem_append, dequeSplitOff_join]

theorem dequeSplitOff_zero (d : List α) :
    dequeSplitOff 0 d = ([], d) := by
  unfold dequeSplitOff
  dsimp only
  have h0 : splitPos 0 d.length = 0 := by
    unfold splitPos
    have h1 : ¬ (0 : Int) < 0 := by omega
    have h2 : ¬ (0 : Int) > (d.length : Int) := by
      have := Int.natCast_nonneg d.length; omega
    rw [if_neg h1, if_neg h2]
    rfl
  rw [h0, List.take_zero, List.drop_zero]

theorem dequeSplitOff_length (d : List α) :
    dequeSplitOff (d.length : Int) d = (d, []) := by
  have hpos : splitPos (d.length : Int) d.length = d.length := by
    unfold splitPos
    have h1 : ¬ (d.length : Int) < 0 := by omega
    have h2 : ¬ (d.length : Int) > (d.length : Int) := by omega
    rw [if_neg h1, if_neg h2]
    exact Int.toNat_natCast d.length
  unfold dequeSplitOff
  dsimp only
  rw [hpos, List.take_length, List.drop_length]

/-- `collections_deque_truncate`. -/
def dequeTruncate (n : Int) (d : List α) : List α :=
  if n ≤ 0 then [] else d.take n.toNat

theorem dequeTruncate_length (n : Int) (d : List α) :
    (dequeTruncate n d).length = if n ≤ 0 then 0 else min n.toNat d.length := by
  unfold dequeTruncate
  by_cases h : n ≤ 0
  · rw [if_pos h, if_pos h]; rfl
  · rw [if_neg h, if_neg h, List.length_take]

theorem dequeTruncate_len (d : List α) :
    dequeTruncate (d.length : Int) d = d := by
  cases d with
  | nil => simp [dequeTruncate]
  | cons a rest =>
    unfold dequeTruncate
    have hpos : (0 : Int) < ((a :: rest).length : Int) := by
      have : 0 < (a :: rest).length := Nat.succ_pos _
      omega
    have hnot : ¬ ((a :: rest).length : Int) ≤ 0 := by omega
    rw [if_neg hnot, Int.toNat_natCast, List.take_length]

theorem dequeTruncate_mem (n : Int) (d : List α) (x : α) :
    x ∈ dequeTruncate n d → x ∈ d := by
  unfold dequeTruncate
  by_cases h : n ≤ 0
  · rw [if_pos h]; intro hx; simp at hx
  · rw [if_neg h]; intro hx
    rw [List.mem_iff_getElem?] at hx ⊢
    rcases hx with ⟨i, hi⟩
    rw [List.getElem?_take] at hi
    by_cases hik : i < n.toNat
    · rw [if_pos hik] at hi
      exact ⟨i, hi⟩
    · rw [if_neg hik] at hi; simp at hi

def dequeExtend (d o : List α) : List α := d ++ o

theorem dequeExtend_length (d o : List α) :
    (dequeExtend d o).length = d.length + o.length := by
  simp [dequeExtend]

theorem dequeExtend_mem_iff (d o : List α) (x : α) :
    x ∈ dequeExtend d o ↔ x ∈ d ∨ x ∈ o := by
  simp [dequeExtend]

def dequeRetain (p : α → Bool) (d : List α) : List α := d.filter p

theorem dequeRetain_mem_iff (p : α → Bool) (d : List α) (x : α) :
    x ∈ dequeRetain p d ↔ x ∈ d ∧ p x = true := by
  simp [dequeRetain, List.mem_filter]

theorem dequeRetain_length_le (p : α → Bool) (d : List α) :
    (dequeRetain p d).length ≤ d.length :=
  List.length_filter_le p d


end DequeModel

/-! ## 3. BitSet (`collections.x`)

A `BitSet` is a `{ flags: [boolean] }` dynamic bit array. `set` pads with
`false` flags up to the requested index and sets the flag; `clear`/`test`
are bounds-guarded; `length` reports one past the highest set bit. -/

section BitSetModel

abbrev Flags := List Bool

def bsPad (n : Nat) (l : Flags) : Flags :=
  l ++ List.replicate (n - l.length) false

theorem bsPad_length_ge_left (n : Nat) (l : Flags) : n ≤ (bsPad n l).length := by
  unfold bsPad
  simp
  omega

theorem bsPad_length_ge_right (n : Nat) (l : Flags) : l.length ≤ (bsPad n l).length := by
  unfold bsPad
  simp

theorem bsPad_length (n : Nat) (l : Flags) :
    (bsPad n l).length = if n ≤ l.length then l.length else n := by
  unfold bsPad
  simp
  split <;> omega

theorem bsPad_getElem? (n : Nat) (l : Flags) (j : Nat) :
    (bsPad n l)[j]? = if j < l.length then l[j]? else if j < n then some false else none := by
  unfold bsPad
  rw [List.getElem?_append]
  by_cases hj : j < l.length
  · rw [if_pos hj, if_pos hj]
  · rw [if_neg hj, if_neg hj, List.getElem?_replicate]
    have hiff : j - l.length < n - l.length ↔ j < n := by omega
    by_cases hjn : j < n
    · rw [if_pos hjn, if_pos (hiff.mpr hjn)]
    · rw [if_neg hjn, if_neg (fun h => hjn (hiff.mp h))]

def bsSet (i : Nat) (l : Flags) : Flags := (bsPad (i + 1) l).set i true

def bsTest (i : Nat) (l : Flags) : Bool := (l[i]?).getD false

theorem bsTest_true_iff (i : Nat) (l : Flags) :
    bsTest i l = true ↔ l[i]? = some true := by
  unfold bsTest
  cases h : l[i]? with
  | none => simp [h]
  | some b => cases b <;> simp [h]

theorem bsSet_length (i : Nat) (l : Flags) :
    (bsSet i l).length = max (i + 1) l.length := by
  unfold bsSet
  rw [length_set_eq, bsPad_length]
  by_cases h : i + 1 ≤ l.length
  · rw [if_pos h]
    have : max (i + 1) l.length = l.length := by omega
    rw [this]
  · rw [if_neg h]
    have : max (i + 1) l.length = i + 1 := by omega
    rw [this]

theorem bsSet_test_self (i : Nat) (l : Flags) : bsTest i (bsSet i l) = true := by
  rw [bsTest_true_iff]
  unfold bsSet
  rw [List.getElem?_set_self]
  have h : i < (bsPad (i + 1) l).length := by
    have := bsPad_length_ge_left (i + 1) l; omega
  simp [h]

theorem bsSet_test_iff (i j : Nat) (l : Flags) :
    bsTest j (bsSet i l) = true ↔ j = i ∨ bsTest j l = true := by
  rw [bsTest_true_iff, bsTest_true_iff]
  unfold bsSet
  rw [List.getElem?_set]
  by_cases hji : j = i
  · subst j
    have hlen : i < (bsPad (i + 1) l).length := by
      have := bsPad_length_ge_left (i + 1) l; omega
    simp [hlen]
  · have hij : i ≠ j := Ne.symm hji
    rw [if_neg hij, bsPad_getElem?]
    by_cases hjlt : j < l.length
    · rw [if_pos hjlt]
      simp [hji]
    · rw [if_neg hjlt]
      have hnone : l[j]? = none := List.getElem?_eq_none (by omega)
      by_cases hjn : j < i + 1
      · rw [if_pos hjn]
        simp [hji, hnone]
      · rw [if_neg hjn]
        simp [hji, hnone]

theorem bsSet_test_ne (i j : Nat) (l : Flags) (h : j ≠ i) :
    bsTest j (bsSet i l) = bsTest j l := by
  have hiff := bsSet_test_iff i j l
  cases h1 : bsTest j (bsSet i l) <;> cases h2 : bsTest j l
  · rfl
  · exfalso
    have h' : bsTest j (bsSet i l) = true := hiff.mpr (Or.inr h2)
    rw [h1] at h'
    exact Bool.noConfusion h'
  · exfalso
    have h' := hiff.mp h1
    rcases h' with hji | hb
    · exact h hji
    · rw [h2] at hb
      exact Bool.noConfusion hb
  · rfl

def bsClear (i : Nat) (l : Flags) : Flags :=
  if i < l.length then l.set i false else l

theorem bsClear_test_self (i : Nat) (l : Flags) : bsTest i (bsClear i l) = false := by
  unfold bsClear
  by_cases h : i < l.length
  · rw [if_pos h]
    unfold bsTest
    rw [List.getElem?_set_self h]
    rfl
  · rw [if_neg h]
    unfold bsTest
    have hnone : l[i]? = none := List.getElem?_eq_none (by omega)
    simp [hnone]

theorem bsClear_test_ne (i j : Nat) (l : Flags) (h : j ≠ i) :
    bsTest j (bsClear i l) = bsTest j l := by
  unfold bsClear
  by_cases hi : i < l.length
  · rw [if_pos hi]
    unfold bsTest
    rw [List.getElem?_set]
    have hij : i ≠ j := Ne.symm h
    simp [hij]
  · rw [if_neg hi]

def bsToggle (i : Nat) (l : Flags) : Flags :=
  if bsTest i l then bsClear i l else bsSet i l

theorem bsToggle_test_self (i : Nat) (l : Flags) :
    bsTest i (bsToggle i l) = !bsTest i l := by
  unfold bsToggle
  cases h : bsTest i l
  · simp only [Bool.false_eq_true, if_false]
    rw [bsSet_test_self]
    rfl
  · simp only [if_true]
    rw [bsClear_test_self]
    rfl

def bsCount (l : Flags) : Nat := l.countP (fun b => b)

theorem bsCount_le_length (l : Flags) : bsCount l ≤ l.length :=
  List.countP_le_length

theorem bsCount_eq_zero_iff (l : Flags) :
    bsCount l = 0 ↔ ∀ b, b ∈ l → b = false := by
  unfold bsCount
  rw [List.countP_eq_zero]
  constructor
  · intro H b hb
    have := H b hb
    cases b <;> simp_all
  · intro H b hb
    rw [H b hb]
    simp

theorem bsCount_pos_of_test (i : Nat) (l : Flags) (h : bsTest i l = true) :
    0 < bsCount l := by
  rw [bsTest_true_iff] at h
  rcases List.getElem?_eq_some_iff.mp h with ⟨hi, hval⟩
  unfold bsCount
  rw [List.countP_eq_length_filter]
  apply List.length_pos_of_mem
  rw [List.mem_filter]
  refine ⟨List.mem_iff_getElem.mpr ⟨i, hi, hval⟩, ?_⟩
  simpa using hval

def bsPadCount (l : Flags) : Nat := l.countP (fun b => b)

theorem bsCount_pad (n : Nat) (l : Flags) : bsCount (bsPad n l) = bsCount l := by
  unfold bsCount bsPad
  rw [List.countP_append, List.countP_replicate]
  simp

/-- `collections_bit_set_length`: scan from the top for the highest `true` flag. -/
def lastTrueFrom (l : Flags) : Nat → Nat
  | 0 => 0
  | k + 1 => if l[k]? = some true then k + 1 else lastTrueFrom l k

def bsLength (l : Flags) : Nat := lastTrueFrom l l.length

theorem lastTrueFrom_le (l : Flags) (k : Nat) : lastTrueFrom l k ≤ k := by
  induction k with
  | zero => simp [lastTrueFrom]
  | succ k ih =>
    show (if l[k]? = some true then k + 1 else lastTrueFrom l k) ≤ k + 1
    split
    · omega
    · omega

theorem lastTrueFrom_true_lt (l : Flags) (k i : Nat) (hi : i < k) :
    l[i]? = some true → i < lastTrueFrom l k := by
  induction k generalizing i with
  | zero => intro _; omega
  | succ k ih =>
    show l[i]? = some true → i < (if l[k]? = some true then k + 1 else lastTrueFrom l k)
    by_cases hk : l[k]? = some true
    · rw [if_pos hk]; omega
    · rw [if_neg hk]
      intro hsome
      by_cases hik : i < k
      · exact ih i hik hsome
      · have hik' : i = k := by omega
        rw [hik'] at hsome
        exact absurd hsome hk

theorem lastTrueFrom_top (l : Flags) (k : Nat) :
    lastTrueFrom l k = 0 ∨
      (lastTrueFrom l k - 1 < k ∧ l[lastTrueFrom l k - 1]? = some true) := by
  induction k with
  | zero => exact Or.inl rfl
  | succ k ih =>
    have hstep : lastTrueFrom l (k + 1) =
        if l[k]? = some true then k + 1 else lastTrueFrom l k := rfl
    rw [hstep]
    by_cases hk : l[k]? = some true
    · rw [if_pos hk]
      exact Or.inr ⟨by omega, hk⟩
    · rw [if_neg hk]
      rcases ih with h0 | ⟨hlt, hval⟩
      · exact Or.inl h0
      · refine Or.inr ⟨?_, hval⟩
        have : lastTrueFrom l k ≤ k := lastTrueFrom_le l k
        omega

theorem lastTrueFrom_no_true_above (l : Flags) (k i : Nat)
    (hle : lastTrueFrom l k ≤ i) (hi : i < k) : l[i]? ≠ some true := by
  induction k generalizing i with
  | zero => omega
  | succ k ih =>
    have hstep : lastTrueFrom l (k + 1) =
        if l[k]? = some true then k + 1 else lastTrueFrom l k := rfl
    rw [hstep] at hle
    by_cases hk : l[k]? = some true
    · rw [if_pos hk] at hle
      omega
    · rw [if_neg hk] at hle
      intro hsome
      by_cases hik : i < k
      · exact ih i hle hik hsome
      · have hik' : i = k := by omega
        rw [hik'] at hsome
        exact absurd hsome hk

theorem lastTrueFrom_eq_zero_iff (l : Flags) (k : Nat) :
    lastTrueFrom l k = 0 ↔ ∀ i, i < k → l[i]? ≠ some true := by
  induction k with
  | zero => simp [lastTrueFrom]
  | succ k ih =>
    have hstep : lastTrueFrom l (k + 1) =
        if l[k]? = some true then k + 1 else lastTrueFrom l k := rfl
    rw [hstep]
    by_cases hk : l[k]? = some true
    · rw [if_pos hk]
      constructor
      · intro h; omega
      · intro H; exact absurd hk (H k (by omega))
    · rw [if_neg hk]
      constructor
      · intro h i hi
        by_cases hik : i < k
        · exact ih.mp h i hik
        · have hik' : i = k := by omega
          rw [hik']
          exact hk
      · intro H
        apply ih.mpr
        intro i hi
        exact H i (by omega)

theorem bsLength_le_length (l : Flags) : bsLength l ≤ l.length :=
  lastTrueFrom_le l l.length

theorem bsTest_true_lt_bsLength (l : Flags) {i : Nat} (h : bsTest i l = true) :
    i < bsLength l := by
  rw [bsTest_true_iff] at h
  rcases List.getElem?_eq_some_iff.mp h with ⟨hi, _⟩
  exact lastTrueFrom_true_lt l l.length i hi h

theorem bsTest_false_of_ge_bsLength (l : Flags) {i : Nat}
    (h : bsLength l ≤ i) : bsTest i l = false := by
  unfold bsTest
  by_cases hsome : l[i]? = some true
  · exfalso
    have hi : i < l.length := by
      rcases List.getElem?_eq_some_iff.mp hsome with ⟨hi, _⟩; exact hi
    exact lastTrueFrom_no_true_above l l.length i h hi hsome
  · cases hval : l[i]? with
    | none => simp [hval]
    | some b =>
      cases b with
      | false => simp [hval]
      | true => exact absurd hval hsome

theorem bsLength_eq_zero_iff (l : Flags) :
    bsLength l = 0 ↔ ∀ i, bsTest i l = false := by
  constructor
  · intro h i
    exact bsTest_false_of_ge_bsLength l (by omega)
  · intro H
    rw [bsLength, lastTrueFrom_eq_zero_iff]
    intro i hi hsome
    have htrue : bsTest i l = true := by
      rw [bsTest_true_iff]; exact hsome
    rw [H i] at htrue
    exact Bool.noConfusion htrue

theorem bsLength_top (l : Flags) :
    bsLength l = 0 ∨
      (bsLength l - 1 < l.length ∧ l[bsLength l - 1]? = some true) :=
  lastTrueFrom_top l l.length

end BitSetModel

/-! ## 4. Orders and `sortx.x` (arg_min, arg_max, equal_range) -/

section Orders

structure StrictTotalOrder {α : Type} (lt : α → α → Bool) : Prop where
  irrefl : ∀ a, lt a a = false
  trans : ∀ a b c, lt a b = true → lt b c = true → lt a c = true
  total : ∀ a b, a ≠ b → lt a b = true ∨ lt b a = true

/-- `leOf lt a b` is `a ≤ b`, i.e. `¬ (b < a)`. -/
def leOf {α : Type} (lt : α → α → Bool) (a b : α) : Bool := !(lt b a)

theorem leOf_refl {α : Type} (lt : α → α → Bool) (h : StrictTotalOrder lt) (a : α) :
    leOf lt a a = true := by
  unfold leOf
  rw [h.irrefl]
  rfl

theorem not_lt_of_lt {α : Type} (lt : α → α → Bool) (h : StrictTotalOrder lt)
    {a b : α} (hab : lt a b = true) : lt b a = false := by
  cases hba : lt b a
  · rfl
  · exfalso
    have hthis := h.trans a b a hab hba
    rw [h.irrefl a] at hthis
    exact Bool.noConfusion hthis

theorem leOf_of_lt {α : Type} (lt : α → α → Bool) (h : StrictTotalOrder lt)
    {a b : α} (hab : lt a b = true) : leOf lt a b = true := by
  unfold leOf
  rw [not_lt_of_lt lt h hab]
  rfl

theorem leOf_trans {α : Type} (lt : α → α → Bool) (h : StrictTotalOrder lt)
    {a b c : α} (hab : leOf lt a b = true) (hbc : leOf lt b c = true) :
    leOf lt a c = true := by
  unfold leOf at *
  -- hab : !(lt b a) = true, hbc : !(lt c b) = true, goal !(lt c a) = true
  have hba : lt b a = false := by simpa using hab
  have hcb : lt c b = false := by simpa using hbc
  cases hca : lt c a
  · rfl
  · exfalso
    by_cases hab_eq : a = b
    · subst hab_eq
      rw [hca] at hcb
      exact Bool.noConfusion hcb
    · rcases h.total a b hab_eq with h1 | h2
      · have hcb' := h.trans c a b hca h1
        rw [hcb] at hcb'
        exact Bool.noConfusion hcb'
      · rw [h2] at hba
        exact Bool.noConfusion hba

/-- Flipping a strict total order yields a strict total order. -/
def flipLess {α : Type} (lt : α → α → Bool) : α → α → Bool := fun a b => lt b a

theorem StrictTotalOrder.flip {α : Type} {lt : α → α → Bool} (h : StrictTotalOrder lt) :
    StrictTotalOrder (flipLess lt) where
  irrefl := h.irrefl
  trans := fun a b c hab hbc => h.trans c b a hbc hab
  total := fun a b hne => by
    rcases h.total a b hne with h1 | h2
    · exact Or.inr h1
    · exact Or.inl h2

end Orders

section SortX

variable {α : Type}

/-- Exact left-to-right arg-min scan of `sortx_arg_min`. `best` is the current
    best index, `i` the next index to inspect. -/
def argMinGo (less : α → α → Bool) (best : α) (bi : Nat) : List α → Nat → α × Nat
  | [], _ => (best, bi)
  | x :: xs, i =>
    if less x best then argMinGo less x i xs (i + 1)
    else argMinGo less best bi xs (i + 1)

theorem argMinGo_nil (less : α → α → Bool) (best : α) (bi : Nat) (i : Nat) :
    argMinGo less best bi [] i = (best, bi) := rfl

theorem argMinGo_cons (less : α → α → Bool) (best : α) (bi : Nat) (x : α)
    (xs : List α) (i : Nat) :
    argMinGo less best bi (x :: xs) i =
      if less x best then argMinGo less x i xs (i + 1)
      else argMinGo less best bi xs (i + 1) := rfl

def argMinVal (less : α → α → Bool) : List α → Option (α × Nat)
  | [] => none
  | x :: xs => some (argMinGo less x 0 xs 1)

def argMin (less : α → α → Bool) : List α → Option Nat
  | [] => none
  | x :: xs => some (argMinGo less x 0 xs 1).2

theorem argMinGo_fst_mem (less : α → α → Bool) (best : α) (bi : Nat)
    (xs : List α) (i : Nat) :
    (argMinGo less best bi xs i).1 ∈ best :: xs := by
  induction xs generalizing best bi i with
  | nil => simp [argMinGo]
  | cons x xs ih =>
    rw [argMinGo_cons]
    by_cases h : less x best = true
    · rw [if_pos h]
      have hmem := ih x i (i + 1)
      simp only [List.mem_cons] at hmem ⊢
      exact hmem.elim (fun hx => Or.inr (Or.inl hx)) (fun hx => Or.inr (Or.inr hx))
    · rw [if_neg h]
      have hmem := ih best bi (i + 1)
      simp only [List.mem_cons] at hmem ⊢
      exact hmem.elim Or.inl (fun hx => Or.inr (Or.inr hx))

theorem argMinGo_le (less : α → α → Bool) (hord : StrictTotalOrder less)
    (best : α) (bi : Nat) (xs : List α) (i : Nat) :
    ∀ y, y ∈ best :: xs → leOf less (argMinGo less best bi xs i).1 y = true := by
  induction xs generalizing best bi i with
  | nil =>
    intro y hy
    simp only [argMinGo, List.mem_singleton] at hy ⊢
    rw [hy]
    exact leOf_refl less hord best
  | cons x xs ih =>
    rw [argMinGo_cons]
    by_cases h : less x best = true
    · rw [if_pos h]
      intro y hy
      have hih := ih x i (i + 1)
      simp only [List.mem_cons] at hy
      rcases hy with h1 | h2 | h3
      · rw [h1]
        have hle1 := hih x (by simp)
        have hle2 := leOf_of_lt less hord h
        exact leOf_trans less hord hle1 hle2
      · rw [h2]
        exact hih x (by simp)
      · exact hih y (by simp [h3])
    · rw [if_neg h]
      have hfalse : less x best = false := by
        cases hb : less x best <;> simp_all
      have hle_best_x : leOf less best x = true := by
        unfold leOf
        rw [hfalse]
        rfl
      intro y hy
      have hih := ih best bi (i + 1)
      simp only [List.mem_cons] at hy
      rcases hy with h1 | h2 | h3
      · rw [h1]
        exact hih best (by simp)
      · rw [h2]
        have hle1 := hih best (by simp)
        exact leOf_trans less hord hle1 hle_best_x
      · exact hih y (by simp [h3])

theorem argMinGo_lookup (less : α → α → Bool) (best : α) (bi : Nat)
    (xs : List α) (i : Nat) (hbi : bi < i) :
    let r := argMinGo less best bi xs i
    (r.2 = bi ∧ r.1 = best) ∨
      (i ≤ r.2 ∧ r.2 < i + xs.length ∧ xs[r.2 - i]? = some r.1) := by
  induction xs generalizing best bi i with
  | nil =>
    simp [argMinGo]
  | cons x xs ih =>
    rw [argMinGo_cons]
    by_cases h : less x best = true
    · rw [if_pos h]
      have hrec := ih x i (i + 1) (by omega)
      rcases hrec with ⟨hidx, hval⟩ | ⟨hge, hlt, hget⟩
      · right
        refine ⟨by omega, ?_, ?_⟩
        · simp only [List.length_cons]; omega
        · have hsub0 : (argMinGo less x i xs (i + 1)).2 - i = 0 := by omega
          have hfx : (argMinGo less x i xs (i + 1)).1 = x := hval
          rw [hsub0, hfx]
          exact List.getElem?_cons_zero
      · right
        refine ⟨by omega, ?_, ?_⟩
        · simp only [List.length_cons] at *
          omega
        · have hsub1 : (argMinGo less x i xs (i + 1)).2 - i =
              ((argMinGo less x i xs (i + 1)).2 - (i + 1)) + 1 := by omega
          rw [hsub1, List.getElem?_cons_succ]
          exact hget
    · rw [if_neg h]
      have hrec := ih best bi (i + 1) (by omega)
      rcases hrec with ⟨hidx, hval⟩ | ⟨hge, hlt, hget⟩
      · left; exact ⟨hidx, hval⟩
      · right
        refine ⟨by omega, ?_, ?_⟩
        · simp only [List.length_cons] at *
          omega
        · have hsub1 : (argMinGo less best bi xs (i + 1)).2 - i =
              ((argMinGo less best bi xs (i + 1)).2 - (i + 1)) + 1 := by omega
          rw [hsub1, List.getElem?_cons_succ]
          exact hget

theorem argMinVal_le (less : α → α → Bool) (hord : StrictTotalOrder less)
    (l : List α) {b : α} {k : Nat} (h : argMinVal less l = some (b, k)) :
    ∀ y, y ∈ l → leOf less b y = true := by
  cases l with
  | nil => simp [argMinVal] at h
  | cons x xs =>
    have h' : argMinGo less x 0 xs 1 = (b, k) := by simpa [argMinVal] using h
    have hb : (argMinGo less x 0 xs 1).1 = b := congrArg Prod.fst h'
    intro y hy
    rw [← hb]
    exact argMinGo_le less hord x 0 xs 1 y hy

theorem argMinVal_lookup (less : α → α → Bool) (l : List α) {b : α} {k : Nat}
    (h : argMinVal less l = some (b, k)) : l[k]? = some b := by
  cases l with
  | nil => simp [argMinVal] at h
  | cons x xs =>
    have h' : argMinGo less x 0 xs 1 = (b, k) := by simpa [argMinVal] using h
    have hb : (argMinGo less x 0 xs 1).1 = b := congrArg Prod.fst h'
    have hk : (argMinGo less x 0 xs 1).2 = k := congrArg Prod.snd h'
    rw [← hk, ← hb]
    have hlk := argMinGo_lookup less x 0 xs 1 (by omega)
    rcases hlk with ⟨hidx, hval⟩ | ⟨hge, hlt, hget⟩
    · rw [hidx, hval]
      exact List.getElem?_cons_zero
    · have hsub : (argMinGo less x 0 xs 1).2 =
          ((argMinGo less x 0 xs 1).2 - 1) + 1 := by omega
      rw [hsub, List.getElem?_cons_succ]
      exact hget

theorem argMin_some_iff (less : α → α → Bool) (l : List α) (k : Nat) :
    argMin less l = some k ↔ ∃ b, argMinVal less l = some (b, k) := by
  cases l with
  | nil => simp [argMin, argMinVal]
  | cons x xs =>
    rcases h : argMinGo less x 0 xs 1 with ⟨v, i⟩
    simp only [argMin, argMinVal, h]
    constructor
    · intro hk
      have hk' : i = k := Option.some.inj hk
      exact ⟨v, by simp [hk']⟩
    · rintro ⟨b, hb⟩
      simp only [Option.some.injEq, Prod.mk.injEq] at hb
      exact congrArg some hb.2

theorem argMin_bound (less : α → α → Bool) (l : List α) {k : Nat}
    (h : argMin less l = some k) : k < l.length := by
  rcases (argMin_some_iff less l k).mp h with ⟨b, hb⟩
  have hlk := argMinVal_lookup less l hb
  by_cases hlt : k < l.length
  · exact hlt
  · exfalso
    have hnone : l[k]? = none := List.getElem?_eq_none (by omega)
    rw [hnone] at hlk
    simp at hlk

theorem argMin_minimal (less : α → α → Bool) (hord : StrictTotalOrder less)
    (l : List α) {k : Nat} (h : argMin less l = some k) (hk : k < l.length) :
    ∀ j (hj : j < l.length), less l[j] l[k] = false := by
  rcases (argMin_some_iff less l k).mp h with ⟨b, hb⟩
  have hlook := argMinVal_lookup less l hb
  have hle := argMinVal_le less hord l hb
  rcases List.getElem?_eq_some_iff.mp hlook with ⟨_, hkeq⟩
  intro j hj
  have hmem : l[j] ∈ l := List.mem_iff_getElem.mpr ⟨j, hj, rfl⟩
  have hlej := hle l[j] hmem
  have hltf : less l[j] b = false := by
    unfold leOf at hlej
    simpa using hlej
  rw [hkeq]
  exact hltf

/-- `sortx_arg_max` is `argMin` under the flipped strict order. -/
def argMaxVal (less : α → α → Bool) : List α → Option (α × Nat)
  | [] => none
  | x :: xs => some (argMinGo (flipLess less) x 0 xs 1)

def argMax (less : α → α → Bool) : List α → Option Nat
  | [] => none
  | x :: xs => some (argMinGo (flipLess less) x 0 xs 1).2

theorem argMaxVal_lookup (less : α → α → Bool) (l : List α) {b : α} {k : Nat}
    (h : argMaxVal less l = some (b, k)) : l[k]? = some b :=
  argMinVal_lookup (flipLess less) l h

theorem argMax_some_iff (less : α → α → Bool) (l : List α) (k : Nat) :
    argMax less l = some k ↔ ∃ b, argMaxVal less l = some (b, k) := by
  cases l with
  | nil => simp [argMax, argMaxVal]
  | cons x xs =>
    rcases h : argMinGo (flipLess less) x 0 xs 1 with ⟨v, i⟩
    simp only [argMax, argMaxVal, h]
    constructor
    · intro hk
      have hk' : i = k := Option.some.inj hk
      exact ⟨v, by simp [hk']⟩
    · rintro ⟨b, hb⟩
      simp only [Option.some.injEq, Prod.mk.injEq] at hb
      exact congrArg some hb.2

theorem argMax_bound (less : α → α → Bool) (l : List α) {k : Nat}
    (h : argMax less l = some k) : k < l.length := by
  rcases (argMax_some_iff less l k).mp h with ⟨b, hb⟩
  have hlk := argMaxVal_lookup less l hb
  by_cases hlt : k < l.length
  · exact hlt
  · exfalso
    have hnone : l[k]? = none := List.getElem?_eq_none (by omega)
    rw [hnone] at hlk
    simp at hlk

theorem argMaxVal_ge (less : α → α → Bool) (hord : StrictTotalOrder less)
    (l : List α) {b : α} {k : Nat} (h : argMaxVal less l = some (b, k)) :
    ∀ y, y ∈ l → leOf less y b = true := by
  have hflip := argMinVal_le (flipLess less) hord.flip l h
  intro y hy
  have h' := hflip y hy
  unfold leOf at *
  simpa [flipLess] using h'

theorem argMax_maximal (less : α → α → Bool) (hord : StrictTotalOrder less)
    (l : List α) {k : Nat} (h : argMax less l = some k) (hk : k < l.length) :
    ∀ j (hj : j < l.length), less l[k] l[j] = false := by
  rcases (argMax_some_iff less l k).mp h with ⟨b, hb⟩
  have hlook := argMaxVal_lookup less l hb
  have hle := argMaxVal_ge less hord l hb
  rcases List.getElem?_eq_some_iff.mp hlook with ⟨_, hkeq⟩
  intro j hj
  have hmem : l[j] ∈ l := List.mem_iff_getElem.mpr ⟨j, hj, rfl⟩
  have hlej := hle l[j] hmem
  have hltf : less b l[j] = false := by
    unfold leOf at hlej
    simpa using hlej
  rw [hkeq]
  exact hltf

/-- Equivalence predicate of `sortx_equal_range`: neither side is strictly less. -/
def equiv (less : α → α → Bool) (a b : α) : Bool :=
  !less a b && !less b a

/-- First index with `p` true (or `-1`). -/
def firstMatchFrom (p : α → Bool) : List α → Int → Int
  | [], _ => -1
  | x :: xs, i => if p x then i else firstMatchFrom p xs (i + 1)

/-- Last matching index + 1, or the accumulator if no match occurs. -/
def lastMatchFrom (p : α → Bool) : List α → Int → Int → Int
  | [], _, acc => acc
  | x :: xs, i, acc => if p x then lastMatchFrom p xs (i + 1) (i + 1)
                       else lastMatchFrom p xs (i + 1) acc

theorem firstMatchFrom_spec (p : α → Bool) (l : List α) (i : Int) :
    (firstMatchFrom p l i = -1 ∧ ∀ y, y ∈ l → p y = false) ∨
    ∃ pre x suf, l = pre ++ x :: suf ∧
      firstMatchFrom p l i = i + (pre.length : Int) ∧
      p x = true ∧ ∀ y, y ∈ pre → p y = false := by
  induction l generalizing i with
  | nil => exact Or.inl ⟨rfl, by simp⟩
  | cons a as ih =>
    unfold firstMatchFrom
    by_cases pa : p a = true
    · rw [if_pos pa]
      exact Or.inr ⟨[], a, as, by simp, by simp, pa, by simp⟩
    · rw [if_neg pa]
      have paf : p a = false := by cases h : p a <;> simp_all
      rcases ih (i + 1) with ⟨hneg, hall⟩ | ⟨pre, x, suf, hl, hidx, hx, hpre⟩
      · refine Or.inl ⟨hneg, ?_⟩
        intro y hy
        simp only [List.mem_cons] at hy
        rcases hy with rfl | hy
        · exact paf
        · exact hall y hy
      · refine Or.inr ⟨a :: pre, x, suf, ?_, ?_, hx, ?_⟩
        · rw [hl]; simp
        · rw [hidx]; simp; omega
        · intro y hy
          simp only [List.mem_cons] at hy
          rcases hy with rfl | hy
          · exact paf
          · exact hpre y hy

theorem lastMatchFrom_spec (p : α → Bool) (l : List α) (i : Int) (acc : Int)
    (hacc : acc ≤ i) :
    (lastMatchFrom p l i acc = acc ∧ ∀ y, y ∈ l → p y = false) ∨
    ∃ pre x suf, l = pre ++ x :: suf ∧
      lastMatchFrom p l i acc = i + (pre.length : Int) + 1 ∧
      p x = true ∧ ∀ y, y ∈ suf → p y = false := by
  induction l generalizing i acc with
  | nil => exact Or.inl ⟨rfl, by simp⟩
  | cons a as ih =>
    unfold lastMatchFrom
    by_cases pa : p a = true
    · rw [if_pos pa]
      have hih := ih (i + 1) (i + 1) (by omega)
      rcases hih with ⟨hacc', hall⟩ | ⟨pre, x, suf, hl, hidx, hx, hsuf⟩
      · refine Or.inr ⟨[], a, as, by simp, ?_, pa, ?_⟩
        · rw [hacc']; simp
        · intro y hy; exact hall y hy
      · refine Or.inr ⟨a :: pre, x, suf, ?_, ?_, hx, hsuf⟩
        · rw [hl]; simp
        · rw [hidx]; simp; omega
    · rw [if_neg pa]
      have paf : p a = false := by cases h : p a <;> simp_all
      have hih := ih (i + 1) acc (by omega)
      rcases hih with ⟨hacc', hall⟩ | ⟨pre, x, suf, hl, hidx, hx, hsuf⟩
      · refine Or.inl ⟨hacc', ?_⟩
        intro y hy
        simp only [List.mem_cons] at hy
        rcases hy with rfl | hy
        · exact paf
        · exact hall y hy
      · refine Or.inr ⟨a :: pre, x, suf, ?_, ?_, hx, hsuf⟩
        · rw [hl]; simp
        · rw [hidx]; simp; omega

/-- Exact model of the `sortx_equal_range` scan. -/
def eqRangeGo (less : α → α → Bool) (v : α) :
    List α → Int → Int → Int → Int × Int
  | [], _, s, e => (s, e)
  | x :: xs, i, s, e =>
    if equiv less x v then
      eqRangeGo less v xs (i + 1) (if s < 0 then i else s) (i + 1)
    else eqRangeGo less v xs (i + 1) s e

def equalRangeList (less : α → α → Bool) (v : α) (l : List α) : Nat × Nat :=
  let r := eqRangeGo less v l 0 (-1) (-1)
  if r.1 < 0 then (0, 0) else (r.1.toNat, r.2.toNat)

theorem equiv_comm (less : α → α → Bool) (a b : α) :
    equiv less a b = equiv less b a := by
  unfold equiv
  cases less a b <;> cases less b a <;> rfl

theorem eqRangeGo_eq (less : α → α → Bool) (v : α) (l : List α) (i : Int) (s e : Int)
    (hi : 0 ≤ i) (hs : s = -1 ∨ 0 ≤ s) :
    eqRangeGo less v l i s e =
      (if s < 0 then firstMatchFrom (equiv less v) l i else s,
       lastMatchFrom (equiv less v) l i e) := by
  induction l generalizing i s e with
  | nil =>
    unfold eqRangeGo
    have hf : firstMatchFrom (equiv less v) [] i = -1 := rfl
    rw [hf]
    rcases hs with rfl | hs
    · simp [lastMatchFrom]
    · have hnot : ¬ s < 0 := by omega
      simp [lastMatchFrom, hnot]
  | cons x xs ih =>
    unfold eqRangeGo
    have pxs : equiv less v x = equiv less x v := equiv_comm less v x
    by_cases px : equiv less x v = true
    · rw [if_pos px]
      have hs' : (if s < 0 then i else s) = -1 ∨ 0 ≤ (if s < 0 then i else s) := by
        by_cases hsn : s < 0
        · right; rw [if_pos hsn]; exact hi
        · right; rw [if_neg hsn]
          rcases hs with rfl | h
          · omega
          · exact h
      rw [ih (i + 1) (if s < 0 then i else s) (i + 1) (by omega) hs']
      have hpvx : equiv less v x = true := by rw [pxs]; exact px
      simp only [firstMatchFrom, lastMatchFrom, if_pos hpvx]
      by_cases hsn : s < 0
      · have hi0 : ¬ i < 0 := by omega
        simp [hsn, hi0]
      · have hss : (if s < 0 then i else s) = s := by simp [hsn]
        simp [hsn, hss]
    · rw [if_neg px]
      rw [ih (i + 1) s e (by omega) hs]
      have hpvx : equiv less v x = false := by
        rw [pxs]
        cases h : equiv less x v <;> simp_all
      have hnot : ¬ (equiv less v x = true) := by simp [hpvx]
      simp only [firstMatchFrom, lastMatchFrom, if_neg hnot]

theorem equalRangeList_spec (less : α → α → Bool) (v : α) (l : List α) :
    (equalRangeList less v l = (0, 0) ∧ ∀ y, y ∈ l → equiv less y v = false) ∨
    ∃ (s e : Nat) (pre : List α) (x : α) (suf : List α)
      (pre2 : List α) (y : α) (suf2 : List α),
      equalRangeList less v l = (s, e) ∧
      l = pre ++ x :: suf ∧ pre.length = s ∧ equiv less x v = true ∧
        (∀ z, z ∈ pre → equiv less z v = false) ∧
      l = pre2 ++ y :: suf2 ∧ pre2.length + 1 = e ∧ equiv less y v = true ∧
        (∀ z, z ∈ suf2 → equiv less z v = false) := by
  have hlint : eqRangeGo less v l 0 (-1) (-1) =
      (firstMatchFrom (equiv less v) l 0, lastMatchFrom (equiv less v) l 0 (-1)) := by
    have h := eqRangeGo_eq less v l 0 (-1) (-1) (by omega) (Or.inl rfl)
    simpa using h
  rcases firstMatchFrom_spec (equiv less v) l 0 with ⟨hfneg, hall⟩ | ⟨pre, x, suf, hl, hidx, hx, hpre⟩
  · left
    refine ⟨?_, ?_⟩
    · unfold equalRangeList
      rw [hlint, hfneg]
      simp
    · intro y hy
      have hthis := hall y hy
      rw [equiv_comm less y v]
      exact hthis
  · right
    rcases lastMatchFrom_spec (equiv less v) l 0 (-1) (by omega) with
      ⟨hacc, hall⟩ | ⟨pre2, y, suf2, hl2, hidx2, hy, hsuf2⟩
    · exfalso
      have hthis := hall x (by rw [hl]; simp)
      have hthis' : equiv less x v = false := by rw [equiv_comm less x v]; exact hthis
      have hx' : equiv less x v = true := by rw [equiv_comm less x v]; exact hx
      rw [hx'] at hthis'
      exact Bool.noConfusion hthis'
    · have hx' : equiv less x v = true := by rw [equiv_comm less x v]; exact hx
      have hpre' : ∀ z, z ∈ pre → equiv less z v = false := by
        intro z hz
        have hz' := hpre z hz
        rw [equiv_comm less z v]; exact hz'
      have hy' : equiv less y v = true := by rw [equiv_comm less y v]; exact hy
      have hsuf2' : ∀ z, z ∈ suf2 → equiv less z v = false := by
        intro z hz
        have hz' := hsuf2 z hz
        rw [equiv_comm less z v]; exact hz'
      refine ⟨pre.length, pre2.length + 1, pre, x, suf, pre2, y, suf2,
        ?_, hl, rfl, hx', hpre', hl2, rfl, hy', hsuf2'⟩
      unfold equalRangeList
      rw [hlint]
      have hfval : firstMatchFrom (equiv less v) l 0 = (pre.length : Int) := by
        rw [hidx]; simp
      have hlval : lastMatchFrom (equiv less v) l 0 (-1) = (pre2.length : Int) + 1 := by
        rw [hidx2]; simp
      rw [hfval, hlval]
      have hnotneg : ¬ (pre.length : Int) < 0 := by omega
      simp only [if_neg hnotneg]
      have hto1 : ((pre.length : Int).toNat) = pre.length := Int.toNat_natCast _
      have hto2 : (((pre2.length : Int) + 1).toNat) = pre2.length + 1 := by
        rw [show (pre2.length : Int) + 1 = ((pre2.length + 1 : Nat) : Int) by simp,
          Int.toNat_natCast]
      rw [hto1, hto2]

end SortX

/-! ## 5. SortedMap, SortedSet (`collections.x`) and sorted queries (`collx.x`) -/

section SortedContainers

variable {K V : Type} [DecidableEq K]

def SortedEntries (lt : K → K → Bool) : List (K × V) → Prop
  | [] => True
  | [_] => True
  | x :: y :: rest => lt x.1 y.1 = true ∧ SortedEntries lt (y :: rest)

theorem sortedEntries_tail {lt : K → K → Bool} {x : K × V} {xs : List (K × V)}
    (h : SortedEntries lt (x :: xs)) : SortedEntries lt xs := by
  cases xs with
  | nil => trivial
  | cons y ys => exact h.2

def sortedMapSetList (lt : K → K → Bool) (key : K) (value : V) :
    List (K × V) → List (K × V)
  | [] => [(key, value)]
  | e :: rest =>
    if e.1 = key then (key, value) :: rest
    else if lt key e.1 then (key, value) :: e :: rest
    else e :: sortedMapSetList lt key value rest

theorem sortedMapSetList_nil (lt : K → K → Bool) (key : K) (value : V) :
    sortedMapSetList lt key value [] = [(key, value)] := rfl

theorem sortedMapSetList_cons (lt : K → K → Bool) (key : K) (value : V)
    (e : K × V) (rest : List (K × V)) :
    sortedMapSetList lt key value (e :: rest) =
      if e.1 = key then (key, value) :: rest
      else if lt key e.1 then (key, value) :: e :: rest
      else e :: sortedMapSetList lt key value rest := rfl

theorem sortedMapSetList_cons_cases (lt : K → K → Bool) (key : K) (value : V)
    (e : K × V) (rest : List (K × V)) :
    sortedMapSetList lt key value (e :: rest) = (key, value) :: rest ∨
    sortedMapSetList lt key value (e :: rest) = (key, value) :: e :: rest ∨
    sortedMapSetList lt key value (e :: rest) = e :: sortedMapSetList lt key value rest := by
  rw [sortedMapSetList_cons]
  by_cases heq : e.1 = key
  · rw [if_pos heq]; exact Or.inl rfl
  · rw [if_neg heq]
    by_cases hlt : lt key e.1 = true
    · rw [if_pos hlt]; exact Or.inr (Or.inl rfl)
    · rw [if_neg hlt]; exact Or.inr (Or.inr rfl)

theorem sortedMapSetList_sorted (lt : K → K → Bool) (hord : StrictTotalOrder lt)
    (key : K) (value : V) (entries : List (K × V))
    (hs : SortedEntries lt entries) :
    SortedEntries lt (sortedMapSetList lt key value entries) := by
  induction entries with
  | nil => simp [sortedMapSetList_nil, SortedEntries]
  | cons e rest ih =>
    rw [sortedMapSetList_cons]
    by_cases heq : e.1 = key
    · rw [if_pos heq]
      cases rest with
      | nil => trivial
      | cons e2 rest2 =>
        have htail := sortedEntries_tail hs
        rw [← heq]
        exact ⟨hs.1, htail⟩
    · rw [if_neg heq]
      by_cases hlt : lt key e.1 = true
      · rw [if_pos hlt]
        exact ⟨hlt, hs⟩
      · rw [if_neg hlt]
        have hlt_e_key : lt e.1 key = true := by
          rcases hord.total e.1 key heq with h1 | h2
          · exact h1
          · exact absurd h2 hlt
        cases rest with
        | nil =>
          show lt e.1 key = true ∧ True
          exact ⟨hlt_e_key, trivial⟩
        | cons e2 rest2 =>
          have hrec : SortedEntries lt (sortedMapSetList lt key value (e2 :: rest2)) :=
            ih (sortedEntries_tail hs)
          rcases sortedMapSetList_cons_cases lt key value e2 rest2 with h1 | h2 | h3
          · rw [h1] at hrec ⊢
            exact ⟨hlt_e_key, hrec⟩
          · rw [h2] at hrec ⊢
            exact ⟨hlt_e_key, hrec⟩
          · rw [h3] at hrec ⊢
            exact ⟨hs.1, hrec⟩

theorem sortedMapSetList_keys_mem (lt : K → K → Bool) (key : K) (value : V)
    (entries : List (K × V)) (k : K) :
    k ∈ (sortedMapSetList lt key value entries).map Prod.fst ↔
      k = key ∨ k ∈ entries.map Prod.fst := by
  induction entries with
  | nil => simp [sortedMapSetList_nil]
  | cons e rest ih =>
    rw [sortedMapSetList_cons]
    by_cases heq : e.1 = key
    · rw [if_pos heq]
      simp [heq, or_assoc, or_left_comm, or_comm]
    · rw [if_neg heq]
      by_cases hlt : lt key e.1 = true
      · rw [if_pos hlt]
        simp [heq, or_assoc, or_left_comm, or_comm]
      · rw [if_neg hlt]
        simp only [List.map_cons, List.mem_cons, ih]
        constructor
        · rintro (h1 | h2 | h3)
          · exact Or.inr (Or.inl h1)
          · exact Or.inl h2
          · exact Or.inr (Or.inr h3)
        · rintro (h1 | h2 | h3)
          · exact Or.inr (Or.inl h1)
          · exact Or.inl h2
          · exact Or.inr (Or.inr h3)

def sortedMapGetList (k : K) : List (K × V) → Option V
  | [] => none
  | e :: rest => if e.1 = k then some e.2 else sortedMapGetList k rest

theorem sortedMapGetList_set_self (lt : K → K → Bool) (key : K) (value : V)
    (entries : List (K × V)) :
    sortedMapGetList key (sortedMapSetList lt key value entries) = some value := by
  induction entries with
  | nil => simp [sortedMapGetList, sortedMapSetList_nil]
  | cons e rest ih =>
    rw [sortedMapSetList_cons]
    by_cases heq : e.1 = key
    · rw [if_pos heq]; simp [sortedMapGetList]
    · rw [if_neg heq]
      by_cases hlt : lt key e.1 = true
      · rw [if_pos hlt]; simp [sortedMapGetList]
      · rw [if_neg hlt]
        simp [sortedMapGetList, heq, ih]

theorem sortedMapGetList_set_ne (lt : K → K → Bool) (key : K) (value : V)
    (entries : List (K × V)) (k : K) (hk : k ≠ key) :
    sortedMapGetList k (sortedMapSetList lt key value entries) =
      sortedMapGetList k entries := by
  induction entries with
  | nil =>
    have hkeyk : ¬ key = k := Ne.symm hk
    simp [sortedMapSetList_nil, sortedMapGetList, hkeyk]
  | cons e rest ih =>
    rw [sortedMapSetList_cons]
    by_cases heq : e.1 = key
    · rw [if_pos heq]
      have hkeyk : ¬ key = k := Ne.symm hk
      have hek : ¬ e.1 = k := by rw [heq]; exact hkeyk
      simp [sortedMapGetList, hkeyk, hek]
    · rw [if_neg heq]
      by_cases hlt : lt key e.1 = true
      · rw [if_pos hlt]
        have hkeyk : ¬ key = k := Ne.symm hk
        by_cases hek : e.1 = k
        · simp [sortedMapGetList, hkeyk, hek]
        · simp [sortedMapGetList, hkeyk, hek]
      · rw [if_neg hlt]
        by_cases hek : e.1 = k
        · simp [sortedMapGetList, hek]
        · simp [sortedMapGetList, hek, ih]

def SortedKeys (lt : K → K → Bool) : List K → Prop
  | [] => True
  | [_] => True
  | x :: y :: rest => lt x y = true ∧ SortedKeys lt (y :: rest)

theorem sortedKeys_tail {lt : K → K → Bool} {x : K} {xs : List K}
    (h : SortedKeys lt (x :: xs)) : SortedKeys lt xs := by
  cases xs with
  | nil => trivial
  | cons y ys => exact h.2

theorem sortedKeys_head_lt_all (lt : K → K → Bool) (hord : StrictTotalOrder lt)
    {x : K} {xs : List K} (hs : SortedKeys lt (x :: xs)) :
    ∀ z, z ∈ xs → lt x z = true := by
  induction xs generalizing x with
  | nil => simp
  | cons y ys ih =>
    intro z hz
    simp only [List.mem_cons] at hz
    rcases hz with rfl | hzy
    · exact hs.1
    · have htail : SortedKeys lt (y :: ys) := hs.2
      have hyz : lt y z = true := ih (x := y) htail z hzy
      exact hord.trans x y z hs.1 hyz

def sortedSetAddList (lt : K → K → Bool) (x : K) : List K → Bool × List K
  | [] => (true, [x])
  | y :: rest =>
    if y = x then (false, y :: rest)
    else if lt x y then (true, x :: y :: rest)
    else
      let r := sortedSetAddList lt x rest
      (r.1, y :: r.2)

theorem sortedSetAddList_nil (lt : K → K → Bool) (x : K) :
    sortedSetAddList lt x [] = (true, [x]) := rfl

theorem sortedSetAddList_cons (lt : K → K → Bool) (x y : K) (rest : List K) :
    sortedSetAddList lt x (y :: rest) =
      if y = x then (false, y :: rest)
      else if lt x y then (true, x :: y :: rest)
      else let r := sortedSetAddList lt x rest; (r.1, y :: r.2) := rfl

theorem sortedSetAddList_cons_cases (lt : K → K → Bool) (x : K) (y : K) (rest : List K) :
    (sortedSetAddList lt x (y :: rest)).2 = y :: rest ∨
    (sortedSetAddList lt x (y :: rest)).2 = x :: y :: rest ∨
    (sortedSetAddList lt x (y :: rest)).2 = y :: (sortedSetAddList lt x rest).2 := by
  rw [sortedSetAddList_cons]
  by_cases hyx : y = x
  · rw [if_pos hyx]; exact Or.inl rfl
  · rw [if_neg hyx]
    by_cases hlt : lt x y = true
    · rw [if_pos hlt]; exact Or.inr (Or.inl rfl)
    · rw [if_neg hlt]
      cases sortedSetAddList lt x rest with
      | mk b r => exact Or.inr (Or.inr rfl)

theorem sortedSetAddList_sorted (lt : K → K → Bool) (hord : StrictTotalOrder lt)
    (x : K) (l : List K) (hs : SortedKeys lt l) :
    SortedKeys lt (sortedSetAddList lt x l).2 := by
  induction l with
  | nil => simp [sortedSetAddList_nil, SortedKeys]
  | cons y rest ih =>
    rw [sortedSetAddList_cons]
    by_cases hyx : y = x
    · rw [if_pos hyx]
      exact hs
    · rw [if_neg hyx]
      by_cases hlt : lt x y = true
      · rw [if_pos hlt]
        exact ⟨hlt, hs⟩
      · rw [if_neg hlt]
        have hlt_y_x : lt y x = true := by
          rcases hord.total y x hyx with h1 | h2
          · exact h1
          · exact absurd h2 hlt
        dsimp only
        cases rest with
        | nil =>
          rw [sortedSetAddList_nil]
          exact ⟨hlt_y_x, trivial⟩
        | cons e rest2 =>
          have hrec : SortedKeys lt (sortedSetAddList lt x (e :: rest2)).2 :=
            ih (sortedKeys_tail hs)
          rcases sortedSetAddList_cons_cases lt x e rest2 with h1 | h2 | h3
          · rw [h1] at hrec ⊢
            exact ⟨hs.1, hrec⟩
          · rw [h2] at hrec ⊢
            exact ⟨hlt_y_x, hrec⟩
          · rw [h3] at hrec ⊢
            exact ⟨hs.1, hrec⟩

theorem sortedSetAddList_mem (lt : K → K → Bool) (x : K) (l : List K) (z : K) :
    z ∈ (sortedSetAddList lt x l).2 ↔ z = x ∨ z ∈ l := by
  induction l with
  | nil => simp [sortedSetAddList_nil]
  | cons y rest ih =>
    rw [sortedSetAddList_cons]
    by_cases hyx : y = x
    · rw [if_pos hyx]
      simp [hyx, or_assoc, or_left_comm, or_comm]
    · rw [if_neg hyx]
      by_cases hlt : lt x y = true
      · rw [if_pos hlt]
        simp [hyx, or_assoc, or_left_comm, or_comm]
      · rw [if_neg hlt]
        dsimp only
        cases hr : sortedSetAddList lt x rest with
        | mk b r =>
          have hm : z ∈ r ↔ z = x ∨ z ∈ rest := by simpa [hr] using ih
          simp only [List.mem_cons]
          rw [hm]
          simp [or_assoc, or_left_comm, or_comm]

theorem sortedSetAddList_changed (lt : K → K → Bool) (hord : StrictTotalOrder lt)
    (x : K) (l : List K) (hs : SortedKeys lt l) :
    (sortedSetAddList lt x l).1 = true ↔ x ∉ l := by
  induction l with
  | nil => simp [sortedSetAddList_nil]
  | cons y rest ih =>
    rw [sortedSetAddList_cons]
    by_cases hyx : y = x
    · rw [if_pos hyx]
      simp [hyx]
    · rw [if_neg hyx]
      by_cases hlt : lt x y = true
      · rw [if_pos hlt]
        have hxrest : x ∉ rest := by
          intro hxr
          have hyx_lt : lt y x = true := sortedKeys_head_lt_all lt hord hs x hxr
          have htrans := hord.trans x y x hlt hyx_lt
          rw [hord.irrefl x] at htrans
          exact Bool.noConfusion htrans
        have hxy : ¬ x = y := Ne.symm hyx
        simp [hxy, hxrest]
      · rw [if_neg hlt]
        have htail := sortedKeys_tail hs
        have hih := ih htail
        dsimp only
        cases hr : sortedSetAddList lt x rest with
        | mk b r =>
          have hihb : b = true ↔ x ∉ rest := by simpa [hr] using hih
          simp only [List.mem_cons, not_or]
          constructor
          · intro hb
            exact ⟨Ne.symm hyx, hihb.mp hb⟩
          · rintro ⟨h1, h2⟩
            exact hihb.mpr h2

def sortedSetIndexOfList (lt : K → K → Bool) (x : K) : List K → Option Nat
  | [] => none
  | y :: rest =>
    if y = x then some 0
    else if lt x y then none
    else (sortedSetIndexOfList lt x rest).map (fun i => i + 1)

theorem sortedSetIndexOfList_spec (lt : K → K → Bool) (hord : StrictTotalOrder lt)
    (x : K) (l : List K) (hs : SortedKeys lt l) :
    (sortedSetIndexOfList lt x l = none ∧ x ∉ l) ∨
    ∃ pre rest, l = pre ++ x :: rest ∧
      sortedSetIndexOfList lt x l = some pre.length ∧
      ∀ y, y ∈ pre → y ≠ x := by
  induction l with
  | nil => exact Or.inl ⟨rfl, by simp⟩
  | cons y ys ih =>
    unfold sortedSetIndexOfList
    by_cases hyx : y = x
    · right
      rw [if_pos hyx]
      refine ⟨[], ys, by simp [hyx], rfl, ?_⟩
      simp
    · rw [if_neg hyx]
      by_cases hlt : lt x y = true
      · left
        refine ⟨by simp [hyx, hlt], ?_⟩
        intro hxmem
        simp only [List.mem_cons] at hxmem
        rcases hxmem with hxy | hxys
        · exact hyx hxy.symm
        · have hall := sortedKeys_head_lt_all lt hord hs x hxys
          have htrans := hord.trans x y x hlt hall
          rw [hord.irrefl x] at htrans
          exact Bool.noConfusion htrans
      · rw [if_neg hlt]
        have htail := sortedKeys_tail hs
        rcases ih htail with ⟨hnone, hnotmem⟩ | ⟨pre, rest, hl, hidx, hpre⟩
        · left
          refine ⟨by simp [hyx, hlt, hnone], ?_⟩
          intro hxmem
          simp only [List.mem_cons] at hxmem
          rcases hxmem with hxy | hxys
          · exact hyx hxy.symm
          · exact hnotmem hxys
        · right
          refine ⟨y :: pre, rest, ?_, ?_, ?_⟩
          · simp [hl]
          · simp [hyx, hlt, hidx]
          · intro z hz
            simp only [List.mem_cons] at hz
            rcases hz with rfl | hz
            · exact hyx
            · exact hpre z hz

end SortedContainers

section CollxModel

variable {α : Type}

def firstWhere (p : α → Bool) : List α → Option α
  | [] => none
  | x :: xs => if p x then some x else firstWhere p xs

theorem firstWhere_spec (p : α → Bool) (l : List α) :
    (firstWhere p l = none ∧ ∀ x, x ∈ l → p x = false) ∨
    ∃ pre x suf, l = pre ++ x :: suf ∧ firstWhere p l = some x ∧
      p x = true ∧ ∀ y, y ∈ pre → p y = false := by
  induction l with
  | nil => exact Or.inl ⟨rfl, by simp⟩
  | cons a as ih =>
    unfold firstWhere
    by_cases pa : p a = true
    · rw [if_pos pa]
      exact Or.inr ⟨[], a, as, by simp, rfl, pa, by simp⟩
    · rw [if_neg pa]
      have paf : p a = false := by cases h : p a <;> simp_all
      rcases ih with ⟨hnone, hall⟩ | ⟨pre, x, suf, hl, hfind, hx, hpre⟩
      · left
        refine ⟨hnone, ?_⟩
        intro y hy
        simp only [List.mem_cons] at hy
        rcases hy with rfl | hy
        · exact paf
        · exact hall y hy
      · right
        refine ⟨a :: pre, x, suf, ?_, hfind, hx, ?_⟩
        · simp [hl]
        · intro y hy
          simp only [List.mem_cons] at hy
          rcases hy with rfl | hy
          · exact paf
          · exact hpre y hy

end CollxModel

section CollxSorted

variable {K V : Type}

def sortedMapLowerBound (lt : K → K → Bool) (key : K) (entries : List (K × V)) :
    Option (K × V) :=
  firstWhere (fun e => leOf lt key e.1) entries

def sortedMapUpperBound (lt : K → K → Bool) (key : K) (entries : List (K × V)) :
    Option (K × V) :=
  firstWhere (fun e => lt key e.1) entries

theorem sortedMapLowerBound_spec (lt : K → K → Bool) (key : K)
    (entries : List (K × V)) :
    (sortedMapLowerBound lt key entries = none ∧
      ∀ e, e ∈ entries → leOf lt key e.1 = false) ∨
    ∃ pre e suf, entries = pre ++ e :: suf ∧
      sortedMapLowerBound lt key entries = some e ∧
      leOf lt key e.1 = true ∧ ∀ y, y ∈ pre → leOf lt key y.1 = false := by
  unfold sortedMapLowerBound
  exact firstWhere_spec (fun e => leOf lt key e.1) entries

theorem sortedMapUpperBound_spec (lt : K → K → Bool) (key : K)
    (entries : List (K × V)) :
    (sortedMapUpperBound lt key entries = none ∧
      ∀ e, e ∈ entries → lt key e.1 = false) ∨
    ∃ pre e suf, entries = pre ++ e :: suf ∧
      sortedMapUpperBound lt key entries = some e ∧
      lt key e.1 = true ∧ ∀ y, y ∈ pre → lt key y.1 = false := by
  unfold sortedMapUpperBound
  exact firstWhere_spec (fun e => lt key e.1) entries

def sortedMapKeysInRange (lt : K → K → Bool) (low high : K) (entries : List (K × V)) :
    List (K × V) :=
  entries.filter (fun e => leOf lt low e.1 && leOf lt e.1 high)

theorem sortedMapKeysInRange_mem_iff (lt : K → K → Bool) (low high : K)
    (entries : List (K × V)) (e : K × V) :
    e ∈ sortedMapKeysInRange lt low high entries ↔
      e ∈ entries ∧ leOf lt low e.1 = true ∧ leOf lt e.1 high = true := by
  simp [sortedMapKeysInRange, List.mem_filter, Bool.and_eq_true]

end CollxSorted

/-! ## 6. `maps.x` properties -/

section MapsModel

variable {K V : Type}

abbrev MapFn (K V : Type) := K → Option V

def MapRep [DecidableEq K] (ks : List K) (m : MapFn K V) : Prop :=
  (∀ k, k ∈ ks ↔ ∃ v, m k = some v) ∧ ks.Nodup

def mapSet [DecidableEq K] (m : MapFn K V) (k : K) (v : V) : MapFn K V :=
  fun x => if x = k then some v else m x

theorem mapSet_get_self [DecidableEq K] (m : MapFn K V) (k : K) (v : V) :
    mapSet m k v k = some v := by
  simp [mapSet]

theorem mapSet_get_ne [DecidableEq K] (m : MapFn K V) (k x : K) (v : V) (h : x ≠ k) :
    mapSet m k v x = m x := by
  simp [mapSet, h]

theorem mapSet_idempotent [DecidableEq K] (m : MapFn K V) (k : K) (v : V) :
    mapSet (mapSet m k v) k v = mapSet m k v := by
  funext x
  by_cases hx : x = k
  · subst hx; simp [mapSet]
  · simp [mapSet, hx]

def mapRemove [DecidableEq K] (m : MapFn K V) (k : K) : Option V × MapFn K V :=
  match m k with
  | none => (none, m)
  | some old => (some old, fun x => if x = k then none else m x)

theorem mapRemove_none [DecidableEq K] (m : MapFn K V) (k : K) (h : m k = none) :
    mapRemove m k = (none, m) := by
  simp [mapRemove, h]

theorem mapRemove_some [DecidableEq K] (m : MapFn K V) (k : K) (old : V)
    (h : m k = some old) :
    mapRemove m k = (some old, fun x => if x = k then none else m x) := by
  simp [mapRemove, h]

theorem mapRemove_removed_iff [DecidableEq K] (m : MapFn K V) (k : K) :
    (mapRemove m k).1 = m k := by
  unfold mapRemove
  cases h : m k with
  | none => simp [h]
  | some old => simp [h]

theorem mapRemove_get_self [DecidableEq K] (m : MapFn K V) (k : K) :
    (mapRemove m k).2 k = none := by
  unfold mapRemove
  cases h : m k with
  | none => simp [h]
  | some old => simp

theorem mapRemove_get_ne [DecidableEq K] (m : MapFn K V) (k x : K)
    (h : x ≠ k) : (mapRemove m k).2 x = m x := by
  unfold mapRemove
  cases hm : m k with
  | none => simp [hm]
  | some old => simp [h]

theorem mapRemove_after_set [DecidableEq K] (m : MapFn K V) (k : K) (v : V)
    (x : K) :
    (mapRemove (mapSet m k v) k).2 x = (mapRemove m k).2 x := by
  by_cases hx : x = k
  · subst hx
    rw [mapRemove_get_self, mapRemove_get_self]
  · rw [mapRemove_get_ne _ _ _ hx, mapRemove_get_ne _ _ _ hx, mapSet_get_ne m k x v hx]

theorem mapRemove_idempotent [DecidableEq K] (m : MapFn K V) (k : K) :
    (mapRemove (mapRemove m k).2 k).2 = (mapRemove m k).2 := by
  funext x
  by_cases hx : x = k
  · subst hx
    rw [mapRemove_get_self, mapRemove_get_self]
  · rw [mapRemove_get_ne _ _ _ hx]

def mapMerge (a b : MapFn K V) : MapFn K V :=
  fun k => match b k with
    | some v => some v
    | none => a k

theorem mapMerge_get_some (a b : MapFn K V) (k : K) (v : V) (h : b k = some v) :
    mapMerge a b k = some v := by
  simp [mapMerge, h]

theorem mapMerge_get_none (a b : MapFn K V) (k : K) (h : b k = none) :
    mapMerge a b k = a k := by
  simp [mapMerge, h]

def mapOrInsert [DecidableEq K] (m : MapFn K V) (k : K) (v : V) : V × MapFn K V :=
  match m k with
  | some old => (old, m)
  | none => (v, mapSet m k v)

theorem mapOrInsert_present [DecidableEq K] (m : MapFn K V) (k : K) (v old : V)
    (h : m k = some old) : mapOrInsert m k v = (old, m) := by
  simp [mapOrInsert, h]

theorem mapOrInsert_absent [DecidableEq K] (m : MapFn K V) (k : K) (v : V)
    (h : m k = none) :
    (mapOrInsert m k v).1 = v ∧ (mapOrInsert m k v).2 k = some v ∧
      ∀ x, x ≠ k → (mapOrInsert m k v).2 x = m x := by
  simp [mapOrInsert, h, mapSet_get_self]
  intro x hx
  exact mapSet_get_ne m k x v hx

def mapEqualKeys [DecidableEq K] [DecidableEq V] (ks : List K) (a b : MapFn K V) : Bool :=
  ks.all (fun k => match a k, b k with
    | some x, some y => decide (x = y)
    | _, _ => false)

theorem mapEqualKeys_eq_true [DecidableEq K] [DecidableEq V]
    {ks : List K} {a b : MapFn K V} (ha : MapRep ks a) (hb : MapRep ks b) :
    mapEqualKeys ks a b = true ↔ ∀ k, a k = b k := by
  unfold mapEqualKeys
  rw [List.all_eq_true]
  constructor
  · intro H k
    cases hv : a k with
    | none =>
      cases hbv : b k with
      | none => rfl
      | some y =>
        exfalso
        have hk : k ∈ ks := (hb.1 k).mpr ⟨y, hbv⟩
        have hthis := H k hk
        simp [hv, hbv] at hthis
    | some x =>
      cases hbv : b k with
      | none =>
        exfalso
        have hk : k ∈ ks := (ha.1 k).mpr ⟨x, hv⟩
        have hthis := H k hk
        simp [hv, hbv] at hthis
      | some y =>
        have hk : k ∈ ks := (ha.1 k).mpr ⟨x, hv⟩
        have hthis := H k hk
        simp only [hv, hbv, decide_eq_true_eq] at hthis
        rw [hthis]
  · intro H x hx
    rcases (ha.1 x).mp hx with ⟨vx, hvx⟩
    have hbx : b x = some vx := by rw [← H x]; exact hvx
    simp [hvx, hbx]

end MapsModel

/-! ## 7. `lists.x` selected laws -/

section ListsModel

variable {α : Type}

def listContains [DecidableEq α] (x : α) : List α → Bool
  | [] => false
  | y :: ys => if y = x then true else listContains x ys

theorem listContains_eq_true [DecidableEq α] (x : α) (l : List α) :
    listContains x l = true ↔ x ∈ l := by
  induction l with
  | nil => simp [listContains]
  | cons y ys ih =>
    by_cases h : y = x
    · subst h; simp [listContains]
    · have hxy : x ≠ y := Ne.symm h
      simp [listContains, h, hxy, ih]

def listIndexOf [DecidableEq α] (x : α) : List α → Option Nat
  | [] => none
  | y :: ys => if y = x then some 0 else (listIndexOf x ys).map (fun i => i + 1)

theorem listIndexOf_spec [DecidableEq α] (x : α) (l : List α) :
    (listIndexOf x l = none ∧ x ∉ l) ∨
    ∃ pre rest, l = pre ++ x :: rest ∧
      listIndexOf x l = some pre.length ∧ ∀ y, y ∈ pre → y ≠ x := by
  induction l with
  | nil => exact Or.inl ⟨rfl, by simp⟩
  | cons y ys ih =>
    unfold listIndexOf
    by_cases hyx : y = x
    · right
      rw [if_pos hyx]
      refine ⟨[], ys, by simp [hyx], rfl, ?_⟩
      simp
    · rw [if_neg hyx]
      rcases ih with ⟨hnone, hnotmem⟩ | ⟨pre, rest, hl, hidx, hpre⟩
      · left
        refine ⟨by simp [hyx, hnone], ?_⟩
        intro hxmem
        simp only [List.mem_cons] at hxmem
        rcases hxmem with hxy | hxys
        · exact hyx hxy.symm
        · exact hnotmem hxys
      · right
        refine ⟨y :: pre, rest, ?_, ?_, ?_⟩
        · simp [hl]
        · simp [hyx, hidx]
        · intro z hz
          simp only [List.mem_cons] at hz
          rcases hz with rfl | hz
          · exact hyx
          · exact hpre z hz

def listStartsWith [DecidableEq α] : List α → List α → Bool
  | _, [] => true
  | [], _ :: _ => false
  | a :: as, p :: ps => if a = p then listStartsWith as ps else false

theorem listStartsWith_iff [DecidableEq α] (items pre : List α) :
    listStartsWith items pre = true ↔ ∃ suf, items = pre ++ suf := by
  induction pre generalizing items with
  | nil => simp [listStartsWith]
  | cons p ps ih =>
    cases items with
    | nil => simp [listStartsWith]
    | cons a as =>
      rw [show listStartsWith (a :: as) (p :: ps) =
          (if a = p then listStartsWith as ps else false) from rfl]
      by_cases h : a = p
      · rw [if_pos h]
        constructor
        · intro ht
          rcases (ih as).mp ht with ⟨suf, hsuf⟩
          refine ⟨suf, ?_⟩
          rw [h, hsuf]
          rfl
        · rintro ⟨suf, hsuf⟩
          simp only [List.cons_append, List.cons.injEq] at hsuf
          rcases hsuf with ⟨rfl, htail⟩
          exact (ih as).mpr ⟨suf, htail⟩
      · rw [if_neg h]
        constructor
        · intro ht; exact absurd ht (by simp)
        · rintro ⟨suf, hsuf⟩
          simp only [List.cons_append, List.cons.injEq] at hsuf
          exact absurd hsuf.1 h

def listEndsWith [DecidableEq α] (items suffix : List α) : Bool :=
  if suffix.length ≤ items.length then
    listStartsWith (items.drop (items.length - suffix.length)) suffix
  else false

theorem listEndsWith_iff [DecidableEq α] (items suffix : List α) :
    listEndsWith items suffix = true ↔ ∃ pre, items = pre ++ suffix := by
  unfold listEndsWith
  by_cases hle : suffix.length ≤ items.length
  · rw [if_pos hle, listStartsWith_iff]
    constructor
    · rintro ⟨suf2, hdrop⟩
      have hlen : (items.drop (items.length - suffix.length)).length = suffix.length := by
        rw [List.length_drop]; omega
      have hlen2 : (suffix ++ suf2).length = suffix.length := by
        rw [← hdrop]; exact hlen
      have hsuf2 : suf2 = [] := by
        cases suf2 with
        | nil => rfl
        | cons z zs =>
          simp [List.length_append] at hlen2
      subst hsuf2
      have hdrop' : items.drop (items.length - suffix.length) = suffix := by
        rw [hdrop]; simp
      refine ⟨items.take (items.length - suffix.length), ?_⟩
      have ht := List.take_append_drop (items.length - suffix.length) items
      rw [hdrop'] at ht
      exact ht.symm
    · rintro ⟨pre, rfl⟩
      have hoff : (pre ++ suffix).length - suffix.length = pre.length := by
        rw [List.length_append]; omega
      refine ⟨[], ?_⟩
      rw [hoff, List.drop_left]
      simp
  · rw [if_neg hle]
    constructor
    · intro h; exact absurd h (by simp)
    · rintro ⟨pre, rfl⟩
      exfalso
      apply hle
      rw [List.length_append]
      omega

def listDeleteRange (start end_ : Int) (l : List α) : List α :=
  let rs : Nat := if start < 0 then 0 else start.toNat
  let re : Nat :=
    if end_ > (l.length : Int) then l.length
    else if end_ < 0 then 0
    else end_.toNat
  if rs ≥ re then l else l.take rs ++ l.drop re

theorem listDeleteRange_length_le (start end_ : Int) (l : List α) :
    (listDeleteRange start end_ l).length ≤ l.length := by
  unfold listDeleteRange
  dsimp only
  by_cases h : (if start < 0 then 0 else start.toNat) ≥
      (if end_ > (l.length : Int) then l.length
        else if end_ < 0 then 0 else end_.toNat)
  · rw [if_pos h]
    exact Nat.le_refl _
  · rw [if_neg h]
    rw [List.length_append, List.length_take, List.length_drop]
    omega

def listSwapRemove (i : Nat) (l : List α) : Option α × List α :=
  match l[i]? with
  | none => (none, l)
  | some removed =>
    match l.getLast? with
    | none => (none, l)
    | some last => (some removed, (l.set i last).dropLast)

theorem listSwapRemove_out_of_range (i : Nat) (l : List α) (h : l.length ≤ i) :
    listSwapRemove i l = (none, l) := by
  unfold listSwapRemove
  have hnone : l[i]? = none := List.getElem?_eq_none h
  rw [hnone]

theorem listSwapRemove_length (i : Nat) (l : List α) (h : i < l.length) :
    (listSwapRemove i l).2.length = l.length - 1 := by
  unfold listSwapRemove
  have hsome : ∃ x, l[i]? = some x := by
    refine ⟨l[i], List.getElem?_eq_getElem h⟩
  rcases hsome with ⟨x, hx⟩
  rw [hx]
  have hpos : 0 < l.length := by omega
  obtain ⟨last, hlast⟩ : ∃ y, l.getLast? = some y := by
    cases hgl : l.getLast? with
    | none =>
      exfalso
      rw [List.getLast?_eq_none_iff] at hgl
      subst hgl
      simp at hpos
    | some y => exact ⟨y, rfl⟩
  rw [hlast]
  dsimp only
  rw [List.dropLast_eq_take, List.length_take, length_set_eq]
  omega

end ListsModel





/-! ## 8. `heapx.x` / `collections.PriorityQueue`: heap models -/

section PriorityQueue

variable {α : Type}

/-- Min-heap order: every child is not strictly less than its parent. -/
def IsHeap (lt : α → α → Bool) (l : List α) : Prop :=
  ∀ i (hi : i < l.length) (_hpos : 0 < i),
    lt (l[i]) (l[(i - 1) / 2]'(by have := Nat.div_le_self (i - 1) 2; omega)) = false

/-- Parent-chain argument: a heap's root is a global minimum. -/
theorem heap_top_le_getElem (lt : α → α → Bool) (hord : StrictTotalOrder lt)
    {l : List α} (hh : IsHeap lt l) (hn : 0 < l.length) :
    ∀ j (hj : j < l.length), leOf lt (l[0]'(by omega)) (l[j]'hj) = true := by
  intro j
  induction j using Nat.strongRecOn with
  | ind j ih =>
    intro hj
    by_cases hj0 : j = 0
    · subst j
      exact leOf_refl lt hord _
    · have hpos : 0 < j := Nat.pos_of_ne_zero hj0
      let p := (j - 1) / 2
      have hp_lt : p < j := by
        unfold p
        have h := Nat.div_le_self (j - 1) 2
        omega
      have hplen : p < l.length := by omega
      have hih := ih p hp_lt hplen
      have hedge := hh j hj hpos
      have hedge' : lt (l[j]'hj) (l[p]'hplen) = false := by
        simpa [p] using hedge
      have hle : leOf lt (l[p]'hplen) (l[j]'hj) = true := by
        unfold leOf
        rw [hedge']
        rfl
      exact leOf_trans lt hord hih hle

theorem heap_top_le_mem (lt : α → α → Bool) (hord : StrictTotalOrder lt)
    {l : List α} (hh : IsHeap lt l) (hn : 0 < l.length) {x : α} (hx : x ∈ l) :
    leOf lt (l[0]'(by omega)) x = true := by
  rcases List.mem_iff_getElem.mp hx with ⟨j, hj, rfl⟩
  exact heap_top_le_getElem lt hord hh hn j hj

/-- Swap-based sift-up model of `heapx_up` / `collections_priority_queue_push`.
    `fuel` starts at the initial child index; each swap moves to a strictly
    smaller parent index. -/
def siftUpGo (lt : α → α → Bool) (arr : List α) : Nat → Nat → List α
  | 0, _child => arr
  | fuel + 1, child =>
    if h0 : child = 0 then arr
    else
      let p := (child - 1) / 2
      match arr[p]?, arr[child]? with
      | some pv, some cv =>
        if lt cv pv then
          siftUpGo lt (dequeSwapAt child p arr) fuel p
        else arr
      | _, _ => arr

theorem siftUpGo_length (lt : α → α → Bool) (arr : List α)
    (fuel child : Nat) :
    (siftUpGo lt arr fuel child).length = arr.length := by
  induction fuel generalizing arr child with
  | zero => rfl
  | succ fuel ih =>
    unfold siftUpGo
    by_cases h0 : child = 0
    · rw [dif_pos h0]
    · rw [dif_neg h0]
      dsimp only
      split
      · rename_i pv cv hpv hcv
        split
        · rw [ih, dequeSwapAt_length]
        · rfl
      · rfl

theorem siftUpGo_mem (lt : α → α → Bool) (arr : List α)
    (fuel child : Nat) (x : α) :
    x ∈ siftUpGo lt arr fuel child ↔ x ∈ arr := by
  induction fuel generalizing arr child with
  | zero => rfl
  | succ fuel ih =>
    unfold siftUpGo
    by_cases h0 : child = 0
    · rw [dif_pos h0]
    · rw [dif_neg h0]
      dsimp only
      split
      · rename_i pv cv hpv hcv
        split
        · have hbound_child : child < arr.length := by
            rcases List.getElem?_eq_some_iff.mp hcv with ⟨h, _⟩
            exact h
          have hbound_p : (child - 1) / 2 < arr.length := by
            rcases List.getElem?_eq_some_iff.mp hpv with ⟨h, _⟩
            exact h
          have hswap := dequeSwapAt_mem_iff child ((child - 1) / 2) arr hbound_child hbound_p x
          rw [ih]
          exact hswap
        · rfl
      · rfl

/-- `collections_priority_queue_push`: append and bubble up. -/
def pqPush (lt : α → α → Bool) (l : List α) (v : α) : List α :=
  siftUpGo lt (l ++ [v]) l.length l.length

theorem pqPush_length (lt : α → α → Bool) (l : List α) (v : α) :
    (pqPush lt l v).length = l.length + 1 := by
  unfold pqPush
  rw [siftUpGo_length, List.length_append]
  rfl

theorem pqPush_mem (lt : α → α → Bool) (l : List α) (v : α) (x : α) :
    x ∈ pqPush lt l v ↔ x = v ∨ x ∈ l := by
  unfold pqPush
  rw [siftUpGo_mem, List.mem_append, List.mem_singleton]
  exact or_comm

/-- Pick the smaller of the two children of `k` in the array, if any. -/
def pickChild (lt : α → α → Bool) (arr : List α) (k : Nat) : Option Nat :=
  let left := 2 * k + 1
  match arr[left]? with
  | none => none
  | some lv =>
    let right := left + 1
    match arr[right]? with
    | some rv => some (if lt rv lv then right else left)
    | none => some left

/-- Swap-based sift-down after replacing the root, mirroring `heapx_down`. -/
def siftDownGo (lt : α → α → Bool) (arr : List α) : Nat → Nat → List α
  | 0, _k => arr
  | fuel + 1, k =>
    match pickChild lt arr k with
    | none => arr
    | some child =>
      match arr[child]? with
      | none => arr
      | some cv =>
        match arr[k]? with
        | none => arr
        | some kv =>
          if lt cv kv then siftDownGo lt (dequeSwapAt k child arr) fuel child
          else arr

theorem siftDownGo_succ (lt : α → α → Bool) (arr : List α) (fuel k : Nat) :
    siftDownGo lt arr (fuel + 1) k =
      match pickChild lt arr k with
      | none => arr
      | some child =>
        match arr[child]? with
        | none => arr
        | some cv =>
          match arr[k]? with
          | none => arr
          | some kv =>
            if lt cv kv then siftDownGo lt (dequeSwapAt k child arr) fuel child
            else arr := rfl

theorem siftDownGo_length (lt : α → α → Bool) (arr : List α)
    (fuel k : Nat) :
    (siftDownGo lt arr fuel k).length = arr.length := by
  induction fuel generalizing arr k with
  | zero => rfl
  | succ fuel ih =>
    rw [siftDownGo_succ]
    cases hp : pickChild lt arr k with
    | none => rfl
    | some child =>
      try dsimp only
      cases hc : arr[child]? with
      | none => rfl
      | some cv =>
        try dsimp only
        cases hk : arr[k]? with
        | none => rfl
        | some kv =>
          try dsimp only
          by_cases hlt : lt cv kv = true
          · rw [if_pos hlt]
            simp [ih, dequeSwapAt_length]
          · rw [if_neg hlt]

theorem siftDownGo_mem (lt : α → α → Bool) (arr : List α)
    (fuel k : Nat) (x : α) :
    x ∈ siftDownGo lt arr fuel k ↔ x ∈ arr := by
  induction fuel generalizing arr k with
  | zero => rfl
  | succ fuel ih =>
    rw [siftDownGo_succ]
    cases hp : pickChild lt arr k with
    | none => rfl
    | some child =>
      try dsimp only
      cases hc : arr[child]? with
      | none => rfl
      | some cv =>
        try dsimp only
        cases hk : arr[k]? with
        | none => rfl
        | some kv =>
          try dsimp only
          by_cases hlt : lt cv kv = true
          · rw [if_pos hlt]
            have hbound_child : child < arr.length := by
              rcases List.getElem?_eq_some_iff.mp hc with ⟨h, _⟩
              exact h
            have hbound_k : k < arr.length := by
              rcases List.getElem?_eq_some_iff.mp hk with ⟨h, _⟩
              exact h
            have hswap := dequeSwapAt_mem_iff k child arr hbound_k hbound_child x
            simp [ih, hswap]
          · rw [if_neg hlt]

/-- `collections_priority_queue_pop`: remove root, move last to root and sift down. -/
def pqPop (lt : α → α → Bool) (l : List α) : Option α × List α :=
  match l with
  | [] => (none, [])
  | top :: rest =>
    match rest.getLast? with
    | none => (some top, [])
    | some last =>
      let arr0 := (top :: rest).take ((top :: rest).length - 1)
      let arr := arr0.set 0 last
      (some top, siftDownGo lt arr arr.length 0)

theorem pqPop_nil (lt : α → α → Bool) :
    pqPop lt [] = (none, []) := rfl

theorem pqPop_singleton (lt : α → α → Bool) (a : α) :
    pqPop lt [a] = (some a, []) := rfl

theorem pqPop_fst_eq_top (lt : α → α → Bool) (top : α) (rest : List α) :
    (pqPop lt (top :: rest)).1 = some top := by
  cases h : rest.getLast? with
  | none => simp [pqPop, h]
  | some last => simp [pqPop, h]

theorem pqPop_cons_length (lt : α → α → Bool) (top : α) (rest : List α)
    (last : α) (hlast : rest.getLast? = some last) :
    (pqPop lt (top :: rest)).2.length = rest.length := by
  unfold pqPop
  simp only [hlast]
  rw [siftDownGo_length, List.length_set, List.length_take]
  have hlen : (top :: rest).length = rest.length + 1 := rfl
  rw [hlen, Nat.min_eq_left (by omega)]
  omega

theorem pqPop_cons_mem_subset (lt : α → α → Bool) (top : α) (rest : List α)
    (last : α) (hlast : rest.getLast? = some last) :
    ∀ x, x ∈ (pqPop lt (top :: rest)).2 → x ∈ top :: rest := by
  intro x hx
  unfold pqPop at hx
  simp only [hlast] at hx
  rw [siftDownGo_mem] at hx
  have hx' := List.mem_or_eq_of_mem_set hx
  rcases hx' with hx0 | rfl
  · exact List.mem_of_mem_take hx0
  · rcases List.getLast?_eq_some_iff.mp hlast with ⟨ys, rfl⟩
    simp

theorem pqPop_returns_heap_min (lt : α → α → Bool) (hord : StrictTotalOrder lt)
    {top : α} {rest : List α} (hh : IsHeap lt (top :: rest)) :
    ∃ x, x ∈ top :: rest ∧ (pqPop lt (top :: rest)).1 = some x ∧
      ∀ y, y ∈ top :: rest → leOf lt x y = true := by
  refine ⟨top, by simp, pqPop_fst_eq_top lt top rest, ?_⟩
  intro y hy
  have hmin := heap_top_le_mem lt hord hh (by simp) hy
  simpa using hmin

end PriorityQueue


/-! ## 9. `suffixarray.x`: byte-sequence suffix comparison and insertion sort -/

section SuffixArray

/-- Lexicographic comparison of byte sequences, matching `suffixarray_compare_suffix`. -/
def lexCompare : List Nat → List Nat → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | x :: xs, y :: ys =>
      if x < y then -1 else if y < x then 1 else lexCompare xs ys

theorem lexCompare_nil_nil : lexCompare [] [] = 0 := rfl
theorem lexCompare_nil_cons (y : Nat) (ys : List Nat) :
    lexCompare [] (y :: ys) = -1 := rfl
theorem lexCompare_cons_nil (x : Nat) (xs : List Nat) :
    lexCompare (x :: xs) [] = 1 := rfl
theorem lexCompare_cons_cons (x : Nat) (xs : List Nat) (y : Nat) (ys : List Nat) :
    lexCompare (x :: xs) (y :: ys) =
      if x < y then -1 else if y < x then 1 else lexCompare xs ys := rfl

theorem lexCompare_self (xs : List Nat) : lexCompare xs xs = 0 := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    rw [lexCompare_cons_cons]
    simp [ih]

theorem lexCompare_antisym_le (xs ys : List Nat)
    (h : 0 < lexCompare xs ys) : lexCompare ys xs ≤ 0 := by
  induction xs generalizing ys with
  | nil =>
    cases ys with
    | nil => rw [lexCompare_nil_nil] at h; omega
    | cons y ys =>
      rw [lexCompare_nil_cons] at h; omega
  | cons x xs ih =>
    cases ys with
    | nil =>
      rw [lexCompare_cons_nil] at h
      rw [lexCompare_nil_cons]; omega
    | cons y ys =>
      rw [lexCompare_cons_cons] at h
      rw [lexCompare_cons_cons]
      by_cases hxy : x < y
      · rw [if_pos hxy] at h; omega
      · rw [if_neg hxy] at h
        by_cases hyx : y < x
        · rw [if_pos hyx]; omega
        · rw [if_neg hyx] at h
          rw [if_neg hyx, if_neg hxy]
          exact ih ys h

theorem lexCompare_le_trans (xs ys zs : List Nat)
    (h1 : lexCompare xs ys ≤ 0) (h2 : lexCompare ys zs ≤ 0) :
    lexCompare xs zs ≤ 0 := by
  induction xs generalizing ys zs with
  | nil =>
    cases zs with
    | nil => rw [lexCompare_nil_nil]; omega
    | cons z zs => rw [lexCompare_nil_cons]; omega
  | cons x xs ih =>
    cases ys with
    | nil =>
      rw [lexCompare_cons_nil] at h1; omega
    | cons y ys =>
      cases zs with
      | nil =>
        rw [lexCompare_cons_nil] at h2; omega
      | cons z zs =>
        rw [lexCompare_cons_cons] at h1 h2 ⊢
        by_cases hxy : x < y
        · rw [if_pos hxy] at h1
          by_cases hyz : y < z
          · rw [if_pos hyz] at h2
            have hxz : x < z := by omega
            rw [if_pos hxz]; omega
          · rw [if_neg hyz] at h2
            by_cases hzy : z < y
            · rw [if_pos hzy] at h2; omega
            · rw [if_neg hzy] at h2
              have hyeq : y = z := by omega
              subst z
              rw [if_pos hxy]; omega
        · rw [if_neg hxy] at h1
          by_cases hyx : y < x
          · rw [if_pos hyx] at h1; omega
          · rw [if_neg hyx] at h1
            have hxy_eq : x = y := by omega
            subst y
            by_cases hxz : x < z
            · rw [if_pos hxz]; omega
            · rw [if_neg hxz] at h2
              by_cases hzx : z < x
              · rw [if_pos hzx] at h2; omega
              · rw [if_neg hzx] at h2
                have hxeq : x = z := by omega
                subst z
                rw [if_neg (Nat.lt_irrefl x), if_neg (Nat.lt_irrefl x)]
                exact ih ys zs h1 h2

/-- Direct index-loop model of `suffixarray_compare_suffix`. -/
def compareSuffixGo (data : List Nat) : Nat → Nat → Nat → Int
  | 0, i, j =>
      if data.length ≤ i then (if data.length ≤ j then 0 else -1) else 1
  | fuel + 1, i, j =>
      if hi : i < data.length then
        if hj : j < data.length then
          let x := data[i]
          let y := data[j]
          if x < y then -1
          else if y < x then 1
          else compareSuffixGo data fuel (i + 1) (j + 1)
        else 1
      else if j < data.length then -1 else 0

def compareSuffix (data : List Nat) (a b : Nat) : Int :=
  compareSuffixGo data (data.length + 1) a b

theorem compareSuffixGo_eq_lex (data : List Nat) :
    ∀ fuel i j, fuel + i ≥ data.length + 1 → fuel + j ≥ data.length + 1 →
      compareSuffixGo data fuel i j =
        lexCompare (data.drop i) (data.drop j) := by
  intro fuel
  induction fuel with
  | zero =>
    intro i j hi hj
    have hile : data.length ≤ i := by omega
    have hjle : data.length ≤ j := by omega
    have hdi : data.drop i = [] := List.drop_eq_nil_of_le hile
    have hdj : data.drop j = [] := List.drop_eq_nil_of_le hjle
    simp only [compareSuffixGo]
    rw [if_pos hile, if_pos hjle, hdi, hdj]
    rfl
  | succ fuel ih =>
    intro i j hi hj
    by_cases hilt : i < data.length
    · by_cases hjlt : j < data.length
      · have hdi := List.drop_eq_getElem_cons hilt
        have hdj := List.drop_eq_getElem_cons hjlt
        simp only [compareSuffixGo]
        rw [dif_pos hilt, dif_pos hjlt]
        rw [hdi, hdj, lexCompare_cons_cons]
        by_cases hxy : data[i] < data[j]
        · rw [if_pos hxy, if_pos hxy]
        · rw [if_neg hxy, if_neg hxy]
          by_cases hyx : data[j] < data[i]
          · rw [if_pos hyx, if_pos hyx]
          · rw [if_neg hyx, if_neg hyx]
            exact ih (i + 1) (j + 1) (by omega) (by omega)
      · -- j out of bounds
        have hdj : data.drop j = [] := List.drop_eq_nil_of_le (by omega)
        have hdi := List.drop_eq_getElem_cons hilt
        simp only [compareSuffixGo]
        rw [dif_pos hilt, dif_neg (by omega : ¬ j < data.length)]
        rw [hdi, hdj, lexCompare_cons_nil]
    · -- i out of bounds
      have hdi : data.drop i = [] := List.drop_eq_nil_of_le (by omega)
      by_cases hjlt : j < data.length
      · have hdj := List.drop_eq_getElem_cons hjlt
        simp only [compareSuffixGo]
        rw [dif_neg hilt, if_pos hjlt]
        rw [hdi, hdj, lexCompare_nil_cons]
      · have hdj : data.drop j = [] := List.drop_eq_nil_of_le (by omega)
        simp only [compareSuffixGo]
        rw [dif_neg hilt, if_neg hjlt]
        rw [hdi, hdj, lexCompare_nil_nil]



theorem compareSuffix_eq_lex (data : List Nat) (a b : Nat) :
    compareSuffix data a b = lexCompare (data.drop a) (data.drop b) := by
  unfold compareSuffix
  exact compareSuffixGo_eq_lex data (data.length + 1) a b (by omega) (by omega)

theorem compareSuffix_refl (data : List Nat) (a : Nat) :
    compareSuffix data a a = 0 := by
  rw [compareSuffix_eq_lex, lexCompare_self]

theorem compareSuffix_antisym_le (data : List Nat) {a b : Nat}
    (h : 0 < compareSuffix data a b) : compareSuffix data b a ≤ 0 := by
  rw [compareSuffix_eq_lex] at h
  rw [compareSuffix_eq_lex]
  exact lexCompare_antisym_le (data.drop a) (data.drop b) h

theorem compareSuffix_le_trans (data : List Nat) {a b c : Nat}
    (h1 : compareSuffix data a b ≤ 0) (h2 : compareSuffix data b c ≤ 0) :
    compareSuffix data a c ≤ 0 := by
  rw [compareSuffix_eq_lex] at h1 h2 ⊢
  exact lexCompare_le_trans (data.drop a) (data.drop b) (data.drop c) h1 h2

/-- Adjacent sortedness of indices by suffix order. -/
def SortedCmp (data : List Nat) : List Nat → Prop
  | [] => True
  | [_] => True
  | x :: y :: rest => compareSuffix data x y ≤ 0 ∧ SortedCmp data (y :: rest)

theorem sortedCmp_tail {data : List Nat} {x : Nat} {xs : List Nat}
    (h : SortedCmp data (x :: xs)) : SortedCmp data xs := by
  cases xs with
  | nil => trivial
  | cons y ys => exact h.2

/-- Insert `key` into a sorted prefix, before the first strictly greater suffix. -/
def insertIdx (data : List Nat) (key : Nat) : List Nat → List Nat
  | [] => [key]
  | x :: xs =>
    if 0 < compareSuffix data x key then key :: x :: xs
    else x :: insertIdx data key xs

theorem insertIdx_nil (data : List Nat) (key : Nat) :
    insertIdx data key [] = [key] := rfl

theorem insertIdx_cons (data : List Nat) (key x : Nat) (xs : List Nat) :
    insertIdx data key (x :: xs) =
      if 0 < compareSuffix data x key then key :: x :: xs
      else x :: insertIdx data key xs := rfl

theorem insertIdx_perm (data : List Nat) (key : Nat) (l : List Nat) :
    (insertIdx data key l).Perm (key :: l) := by
  induction l with
  | nil => exact List.Perm.refl _
  | cons x xs ih =>
    rw [insertIdx_cons]
    by_cases h : 0 < compareSuffix data x key
    · rw [if_pos h]
    · rw [if_neg h]
      have h1 : (x :: insertIdx data key xs).Perm (x :: key :: xs) :=
        List.Perm.cons x ih
      have h2 : (x :: key :: xs).Perm (key :: x :: xs) :=
        List.Perm.swap key x xs
      exact List.Perm.trans h1 h2

theorem insertIdx_length (data : List Nat) (key : Nat) (l : List Nat) :
    (insertIdx data key l).length = l.length + 1 := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
    rw [insertIdx_cons]
    by_cases h : 0 < compareSuffix data x key
    · rw [if_pos h]; simp
    · rw [if_neg h]; simp [ih]

theorem insertIdx_cons_sorted (data : List Nat) (key x : Nat) (xs : List Nat)
    (hx : compareSuffix data x key ≤ 0) (hs : SortedCmp data (x :: xs)) :
    SortedCmp data (x :: insertIdx data key xs) := by
  induction xs generalizing x with
  | nil => exact ⟨hx, trivial⟩
  | cons y ys ih =>
    rw [insertIdx_cons]
    by_cases h2 : 0 < compareSuffix data y key
    · rw [if_pos h2]
      exact ⟨hx, ⟨compareSuffix_antisym_le data h2, hs.2⟩⟩
    · rw [if_neg h2]
      have hyk : compareSuffix data y key ≤ 0 := by omega
      have hrec := ih y hyk hs.2
      exact ⟨hs.1, hrec⟩

theorem insertIdx_sorted (data : List Nat) (key : Nat) (l : List Nat)
    (hs : SortedCmp data l) :
    SortedCmp data (insertIdx data key l) := by
  cases l with
  | nil => trivial
  | cons x xs =>
    rw [insertIdx_cons]
    by_cases h : 0 < compareSuffix data x key
    · rw [if_pos h]
      exact ⟨compareSuffix_antisym_le data h, hs⟩
    · rw [if_neg h]
      have hle : compareSuffix data x key ≤ 0 := by omega
      exact insertIdx_cons_sorted data key x xs hle hs

/-- Left-to-right insertion sort over the candidate suffix starts. -/
def insertionSortFrom (data : List Nat) : List Nat → List Nat → List Nat
  | sorted, [] => sorted
  | sorted, key :: ks => insertionSortFrom data (insertIdx data key sorted) ks

theorem insertionSortFrom_nil (data sorted : List Nat) :
    insertionSortFrom data sorted [] = sorted := rfl

theorem insertionSortFrom_cons (data sorted : List Nat) (key : Nat) (ks : List Nat) :
    insertionSortFrom data sorted (key :: ks) =
      insertionSortFrom data (insertIdx data key sorted) ks := rfl

/-- The `total <= 64` branch of `suffixarray_new` on `List Nat` bytes. -/
def suffixInsertionSort (data : List Nat) : List Nat :=
  insertionSortFrom data [] (List.range data.length)

theorem insertionSortFrom_perm (data : List Nat) (rest : List Nat) :
    ∀ sorted : List Nat,
      (insertionSortFrom data sorted rest).Perm (sorted ++ rest) := by
  induction rest with
  | nil =>
    intro sorted
    rw [insertionSortFrom_nil]
    simp
  | cons key ks ih =>
    intro sorted
    rw [insertionSortFrom_cons]
    have hres := ih (insertIdx data key sorted)
    have h1 : (insertIdx data key sorted ++ ks).Perm
        ((key :: sorted) ++ ks) :=
      List.Perm.append_right ks (insertIdx_perm data key sorted)
    have h2 : ((key :: sorted) ++ ks).Perm (sorted ++ (key :: ks)) := by
      have hm := List.perm_middle (a := key) (l₁ := sorted) (l₂ := ks)
      exact hm.symm
    exact List.Perm.trans hres (List.Perm.trans h1 h2)

theorem suffixInsertionSort_perm (data : List Nat) :
    (suffixInsertionSort data).Perm (List.range data.length) := by
  unfold suffixInsertionSort
  have h := insertionSortFrom_perm data (List.range data.length) []
  simpa using h

theorem suffixInsertionSort_length (data : List Nat) :
    (suffixInsertionSort data).length = data.length := by
  have hp := suffixInsertionSort_perm data
  have hlen := List.Perm.length_eq hp
  simpa using hlen

theorem insertionSortFrom_sorted (data : List Nat) (rest : List Nat) :
    ∀ sorted : List Nat, SortedCmp data sorted →
      SortedCmp data (insertionSortFrom data sorted rest) := by
  induction rest with
  | nil =>
    intro sorted hs
    rw [insertionSortFrom_nil]
    exact hs
  | cons key ks ih =>
    intro sorted hs
    rw [insertionSortFrom_cons]
    exact ih (insertIdx data key sorted) (insertIdx_sorted data key sorted hs)

theorem suffixInsertionSort_sorted (data : List Nat) :
    SortedCmp data (suffixInsertionSort data) := by
  unfold suffixInsertionSort
  exact insertionSortFrom_sorted data (List.range data.length) [] trivial

theorem sortedCmp_adjacent (data : List Nat) (l : List Nat)
    (hs : SortedCmp data l) :
    ∀ j (h : j + 1 < l.length),
      compareSuffix data (l[j]'(by omega)) (l[j + 1]'h) ≤ 0 := by
  induction l with
  | nil => intro j h; simp at h
  | cons x xs ih =>
    cases xs with
    | nil => intro j h; simp at h
    | cons y ys =>
      intro j h
      cases j with
      | zero => exact hs.1
      | succ k =>
        exact ih hs.2 k (by simpa using h)

theorem sortedCmp_pairwise (data : List Nat) (l : List Nat)
    (hs : SortedCmp data l) :
    ∀ i j (hi : i < l.length) (hj : j < l.length), i ≤ j →
      compareSuffix data (l[i]'hi) (l[j]'hj) ≤ 0 := by
  intro i j
  induction j with
  | zero =>
    intro hi hj hij
    have hi0 : i = 0 := by omega
    subst i
    rw [compareSuffix_eq_lex, lexCompare_self]
    omega
  | succ k ih =>
    intro hi hj hij
    by_cases hik : i = k + 1
    · subst i
      rw [compareSuffix_eq_lex, lexCompare_self]
      omega
    · have hikle : i ≤ k := by omega
      have hklen : k < l.length := by omega
      have h1 := ih hi hklen hikle
      have hadj := sortedCmp_adjacent data l hs k (by omega)
      exact compareSuffix_le_trans (data := data) (a := l[i]) (b := l[k]) (c := l[k + 1]) h1 hadj

/-- Binary search for a monotone predicate, matching the loop in
    `suffixarray_lookup`. Returns the first position with `p = true`. -/
def lowerBoundGo (p : Nat → Bool) (lo hi fuel : Nat) : Nat :=
  match fuel with
  | 0 => lo
  | fuel + 1 =>
    if lo < hi then
      let mid := (lo + hi) / 2
      if p mid then lowerBoundGo p lo mid fuel
      else lowerBoundGo p (mid + 1) hi fuel
    else lo

theorem lowerBoundGo_zero_eq (p : Nat → Bool) (lo hi : Nat) :
    lowerBoundGo p lo hi 0 = lo := rfl

theorem lowerBoundGo_succ_eq (p : Nat → Bool) (lo hi fuel : Nat) :
    lowerBoundGo p lo hi (fuel + 1) =
      if lo < hi then
        let mid := (lo + hi) / 2
        if p mid then lowerBoundGo p lo mid fuel
        else lowerBoundGo p (mid + 1) hi fuel
      else lo := rfl

theorem lowerBoundGo_spec (p : Nat → Bool) (n : Nat)
    (hmono : ∀ i j, i ≤ j → j < n → p i = true → p j = true)
    (lo hi fuel : Nat) (hlo : lo ≤ hi) (hhi : hi ≤ n)
    (hleft : ∀ i, i < lo → p i = false)
    (hright : ∀ j, hi ≤ j → j < n → p j = true)
    (hfuel : hi - lo ≤ fuel) :
    let r := lowerBoundGo p lo hi fuel
    lo ≤ r ∧ r ≤ hi ∧ (∀ i, i < r → p i = false) ∧
      (∀ j, r ≤ j → j < n → p j = true) := by
  induction fuel generalizing lo hi with
  | zero =>
    have heq : hi = lo := by omega
    subst hi
    rw [lowerBoundGo_zero_eq]
    refine ⟨Nat.le_refl lo, Nat.le_refl lo, ?_, ?_⟩
    · intro i hi_lt
      exact hleft i hi_lt
    · intro j hj hn
      exact hright j hj hn
  | succ fuel ih =>
    rw [lowerBoundGo_succ_eq]
    dsimp only
    by_cases hlt : lo < hi
    · rw [if_pos hlt]
      have hmid_lo : lo ≤ (lo + hi) / 2 := by omega
      have hmid_hi : (lo + hi) / 2 < hi := by omega
      by_cases hp : p ((lo + hi) / 2) = true
      · rw [if_pos hp]
        have hrec := ih lo ((lo + hi) / 2) hmid_lo (by omega) hleft
          (by
            intro j hj hn
            by_cases hjeq : j = (lo + hi) / 2
            · rw [hjeq]; exact hp
            · have hltj : (lo + hi) / 2 < j := by omega
              exact hmono ((lo + hi) / 2) j (by omega) hn hp)
          (by omega)
        refine ⟨hrec.1, by omega, hrec.2.2.1, hrec.2.2.2⟩
      · rw [if_neg hp]
        have hpf : p ((lo + hi) / 2) = false := by
          cases h : p ((lo + hi) / 2) <;> simp_all
        have hrec := ih ((lo + hi) / 2 + 1) hi (by omega) hhi
          (by
            intro i hi_lt
            by_cases hil : i < lo
            · exact hleft i hil
            · have hile : i ≤ (lo + hi) / 2 := by omega
              cases hpi : p i with
              | false => rfl
              | true =>
                exfalso
                have hmidt := hmono i ((lo + hi) / 2) hile (by omega) hpi
                rw [hpf] at hmidt
                exact Bool.noConfusion hmidt)
          hright (by omega)
        refine ⟨by omega, hrec.2.1, hrec.2.2.1, hrec.2.2.2⟩
    · rw [if_neg hlt]
      have heq : hi = lo := by omega
      subst hi
      refine ⟨Nat.le_refl lo, Nat.le_refl lo, hleft, ?_⟩
      intro j hj hn
      exact hright j hj hn

end SuffixArray


/-! ## 10. `coll2x.x`: deque swap-remove/retain/extract/splice, iterator and heap refresh -/

section Coll2x

variable {α : Type}

theorem listSwapRemove_mem_subset (i : Nat) (l : List α) :
    ∀ x, x ∈ (listSwapRemove i l).2 → x ∈ l := by
  intro x hx
  unfold listSwapRemove at hx
  split at hx
  · exact hx
  · rename_i removed hrem
    split at hx
    · exact hx
    · rename_i last hlast
      have hxdrop : x ∈ (l.set i last).dropLast := hx
      rw [List.dropLast_eq_take] at hxdrop
      have hxset : x ∈ l.set i last := List.mem_of_mem_take hxdrop
      rcases List.mem_or_eq_of_mem_set hxset with hxl | rfl
      · exact hxl
      · rcases List.getLast?_eq_some_iff.mp hlast with ⟨ys, rfl⟩
        simp

theorem listSwapRemove_fst_eq_getElem (i : Nat) (l : List α) (h : i < l.length) :
    (listSwapRemove i l).1 = some l[i] := by
  unfold listSwapRemove
  have hi : l[i]? = some l[i] := List.getElem?_eq_getElem h
  rw [hi]
  dsimp only
  cases hlast : l.getLast? with
  | none =>
    exfalso
    rw [List.getLast?_eq_none_iff] at hlast
    subst hlast
    simp at h
  | some last => rfl

/-- `coll2x_deque_swap_remove_back`: remove `index`, filling it with the last item. -/
def coll2xSwapRemoveBack (index : Int) (l : List α) : Option α × List α :=
  if 0 ≤ index then listSwapRemove index.toNat l else (none, l)

theorem coll2xSwapRemoveBack_mem_subset (index : Int) (l : List α) (x : α) :
    x ∈ (coll2xSwapRemoveBack index l).2 → x ∈ l := by
  intro hx
  unfold coll2xSwapRemoveBack at hx
  by_cases h0 : 0 ≤ index
  · rw [if_pos h0] at hx
    exact listSwapRemove_mem_subset index.toNat l x hx
  · rw [if_neg h0] at hx
    exact hx

theorem coll2xSwapRemoveBack_fst_of_valid (index : Int) (l : List α)
    (h0 : 0 ≤ index) (h : index.toNat < l.length) :
    (coll2xSwapRemoveBack index l).1 = some l[index.toNat] := by
  unfold coll2xSwapRemoveBack
  rw [if_pos h0]
  exact listSwapRemove_fst_eq_getElem index.toNat l h

theorem coll2xSwapRemoveBack_length_of_valid (index : Int) (l : List α)
    (h0 : 0 ≤ index) (h : index.toNat < l.length) :
    (coll2xSwapRemoveBack index l).2.length = l.length - 1 := by
  unfold coll2xSwapRemoveBack
  rw [if_pos h0]
  exact listSwapRemove_length index.toNat l h

theorem coll2xSwapRemoveBack_out_of_range (index : Int) (l : List α)
    (h : index < 0 ∨ l.length ≤ index.toNat) :
    coll2xSwapRemoveBack index l = (none, l) := by
  unfold coll2xSwapRemoveBack
  by_cases h0 : 0 ≤ index
  · rw [if_pos h0]
    have hlen : l.length ≤ index.toNat := by
      rcases h with hneg | hlen
      · omega
      · exact hlen
    exact listSwapRemove_out_of_range index.toNat l hlen
  · rw [if_neg h0]

/-- `coll2x_deque_swap_remove_front`: remove `index`, shifting the tail of the
    prefix right and moving the last item to the front. Modeled as
    `rotateRight 1 = eraseIdx`, matching the loop outcome. -/
def coll2xSwapRemoveFront (index : Int) (l : List α) : Option α × List α :=
  if h : 0 ≤ index ∧ index.toNat < l.length then
    (some l[index.toNat], rotateRight 1 (l.eraseIdx index.toNat))
  else (none, l)

theorem coll2xSwapRemoveFront_fst_of_valid (index : Int) (l : List α)
    (h0 : 0 ≤ index) (h : index.toNat < l.length) :
    (coll2xSwapRemoveFront index l).1 = some l[index.toNat] := by
  unfold coll2xSwapRemoveFront
  rw [dif_pos ⟨h0, h⟩]

theorem coll2xSwapRemoveFront_length_of_valid (index : Int) (l : List α)
    (h0 : 0 ≤ index) (h : index.toNat < l.length) :
    (coll2xSwapRemoveFront index l).2.length = l.length - 1 := by
  unfold coll2xSwapRemoveFront
  rw [dif_pos ⟨h0, h⟩]
  dsimp only
  rw [rotateRight_length, List.length_eraseIdx_of_lt h]

theorem coll2xSwapRemoveFront_mem_subset (index : Int) (l : List α) (x : α) :
    x ∈ (coll2xSwapRemoveFront index l).2 → x ∈ l := by
  intro hx
  unfold coll2xSwapRemoveFront at hx
  by_cases h : 0 ≤ index ∧ index.toNat < l.length
  · rw [dif_pos h] at hx
    dsimp only at hx
    have hperm := rotateRight_perm 1 (l.eraseIdx index.toNat)
    have hx' : x ∈ l.eraseIdx index.toNat := (hperm.mem_iff).mp hx
    exact List.mem_of_mem_eraseIdx hx'
  · rw [dif_neg h] at hx
    exact hx

theorem coll2xSwapRemoveFront_out_of_range (index : Int) (l : List α)
    (h : index < 0 ∨ l.length ≤ index.toNat) :
    coll2xSwapRemoveFront index l = (none, l) := by
  unfold coll2xSwapRemoveFront
  rw [dif_neg]
  rintro ⟨h0, hlt⟩
  rcases h with hneg | hlen
  · omega
  · omega

/-- `coll2x_deque_retain_back`, modeled by `List.filter` (the double reversal
    in the source preserves the original order). -/
def coll2xRetainBack (p : α → Bool) (l : List α) : List α :=
  l.filter p

theorem coll2xRetainBack_mem_iff (p : α → Bool) (l : List α) (x : α) :
    x ∈ coll2xRetainBack p l ↔ x ∈ l ∧ p x = true := by
  simp [coll2xRetainBack, List.mem_filter]

theorem coll2xRetainBack_length_le (p : α → Bool) (l : List α) :
    (coll2xRetainBack p l).length ≤ l.length :=
  List.length_filter_le p l

/-- `coll2x_deque_extract_if`: returns `(extracted, kept)`. -/
def coll2xExtractIf (p : α → Bool) (l : List α) : List α × List α :=
  (l.filter p, l.filter (fun x => !p x))

theorem coll2xExtractIf_extracted_mem (p : α → Bool) (l : List α) (x : α) :
    x ∈ (coll2xExtractIf p l).1 ↔ x ∈ l ∧ p x = true := by
  simp [coll2xExtractIf, List.mem_filter]

theorem coll2xExtractIf_kept_mem (p : α → Bool) (l : List α) (x : α) :
    x ∈ (coll2xExtractIf p l).2 ↔ x ∈ l ∧ p x = false := by
  cases hp : p x <;> simp [coll2xExtractIf, List.mem_filter, hp]

theorem coll2xExtractIf_disjoint (p : α → Bool) (l : List α) (x : α) :
    x ∈ (coll2xExtractIf p l).1 → x ∈ (coll2xExtractIf p l).2 → False := by
  rw [coll2xExtractIf_extracted_mem, coll2xExtractIf_kept_mem]
  rintro ⟨_, h1⟩ ⟨_, h2⟩
  rw [h1] at h2
  exact Bool.noConfusion h2

/-- `coll2x_deque_splice` on valid ranges: returns `(newItems, removed)`. -/
def coll2xSplice (start end_ : Int) (replacement : List α) (l : List α) :
    List α × List α :=
  if h : 0 ≤ start ∧ start ≤ end_ ∧ end_.toNat ≤ l.length then
    (l.take start.toNat ++ replacement ++ l.drop end_.toNat,
     (l.drop start.toNat).take (end_.toNat - start.toNat))
  else (l, [])

theorem coll2xSplice_fst_mem (start end_ : Int) (replacement : List α)
    (l : List α) (x : α)
    (h : 0 ≤ start ∧ start ≤ end_ ∧ end_.toNat ≤ l.length) :
    x ∈ (coll2xSplice start end_ replacement l).1 ↔
      x ∈ l.take start.toNat ∨ x ∈ replacement ∨ x ∈ l.drop end_.toNat := by
  unfold coll2xSplice
  rw [dif_pos h]
  dsimp only
  rw [List.mem_append, List.mem_append]
  constructor
  · rintro ((h1 | h2) | h3)
    · exact Or.inl h1
    · exact Or.inr (Or.inl h2)
    · exact Or.inr (Or.inr h3)
  · rintro (h1 | (h2 | h3))
    · exact Or.inl (Or.inl h1)
    · exact Or.inl (Or.inr h2)
    · exact Or.inr h3

theorem coll2xSplice_snd_mem_subset (start end_ : Int) (replacement : List α)
    (l : List α) (x : α) (h : 0 ≤ start ∧ start ≤ end_ ∧ end_.toNat ≤ l.length) :
    x ∈ (coll2xSplice start end_ replacement l).2 → x ∈ l := by
  intro hx
  unfold coll2xSplice at hx
  rw [dif_pos h] at hx
  dsimp only at hx
  exact List.mem_of_mem_drop (List.mem_of_mem_take hx)

/-- `coll2x_deque_iter_next` on the deque item list: pop the first item and
    leave the tail. -/
def coll2xDequeIterNext (items : List α) : Option α × List α :=
  match items with
  | [] => (none, [])
  | x :: xs => (some x, xs)

theorem coll2xDequeIterNext_nil :
    coll2xDequeIterNext ([] : List α) = (none, []) := rfl

theorem coll2xDequeIterNext_cons (x : α) (xs : List α) :
    coll2xDequeIterNext (x :: xs) = (some x, xs) := rfl

theorem coll2xDequeIterNext_length_le (items : List α) :
    (coll2xDequeIterNext items).2.length ≤ items.length := by
  cases items with
  | nil => simp [coll2xDequeIterNext]
  | cons x xs => simp [coll2xDequeIterNext]

theorem coll2xDequeIterNext_mem_subset (items : List α) (x : α) :
    x ∈ (coll2xDequeIterNext items).2 → x ∈ items := by
  cases items with
  | nil => simp [coll2xDequeIterNext]
  | cons y ys =>
    intro hx
    simp [coll2xDequeIterNext] at hx
    exact List.mem_cons_of_mem y hx

/-- `coll2x_heap_peekmut_refresh`: max-heap sift-down using the flipped order. -/
def coll2xHeapPeekMutRefresh (lt : α → α → Bool) (arr : List α) : List α :=
  siftDownGo (flipLess lt) arr arr.length 0

theorem coll2xHeapPeekMutRefresh_length (lt : α → α → Bool) (arr : List α) :
    (coll2xHeapPeekMutRefresh lt arr).length = arr.length := by
  unfold coll2xHeapPeekMutRefresh
  exact siftDownGo_length (flipLess lt) arr arr.length 0

theorem coll2xHeapPeekMutRefresh_mem (lt : α → α → Bool) (arr : List α) (x : α) :
    x ∈ coll2xHeapPeekMutRefresh lt arr ↔ x ∈ arr := by
  unfold coll2xHeapPeekMutRefresh
  exact siftDownGo_mem (flipLess lt) arr arr.length 0 x

end Coll2x


/-! ## 11. `iterators.x`: lazy list iterators and take/skip/chain laws -/

section Iterators

structure Iter (α : Type) where
  items : List α
  index : Nat
  end_ : Nat

def iterFromList (l : List α) : Iter α :=
  { items := l, index := 0, end_ := l.length }

/-- The sequence of remaining items represented by an iterator. -/
def iterRemaining (it : Iter α) : List α :=
  (it.items.drop it.index).take (it.end_ - it.index)

theorem iterRemaining_fromList (l : List α) :
    iterRemaining (iterFromList l) = l := by
  simp [iterRemaining, iterFromList]

/-- One `iterators_next` step, threading the updated iterator state. -/
def iterNext (it : Iter α) : Option α × Iter α :=
  if it.index < it.end_ then
    match it.items[it.index]? with
    | some v => (some v, { it with index := it.index + 1 })
    | none => (none, it)
  else (none, it)

theorem iterNext_fromList_nil :
    (iterNext (iterFromList ([] : List α))).1 = none := by
  simp [iterNext, iterFromList]

theorem iterNext_fromList_cons (x : α) (xs : List α) :
    (iterNext (iterFromList (x :: xs))).1 = some x := by
  simp [iterNext, iterFromList]

theorem iterNext_fromList_cons_remaining (x : α) (xs : List α) :
    iterRemaining (iterNext (iterFromList (x :: xs))).2 = xs := by
  simp [iterRemaining, iterNext, iterFromList]

/-- `iterators_take`: clamp the end to `index + min count available`. -/
def iterTake (it : Iter α) (count : Nat) : Iter α :=
  let available := it.end_ - it.index
  { it with end_ :=
      if count ≤ available then it.index + count else it.end_ }

/-- `iterators_skip`: advance the start by `min count available`. -/
def iterSkip (it : Iter α) (count : Nat) : Iter α :=
  let available := it.end_ - it.index
  { it with index :=
      if count ≤ available then it.index + count else it.end_ }

theorem iterTake_fromList_remaining (l : List α) (count : Nat) :
    iterRemaining (iterTake (iterFromList l) count) = l.take count := by
  unfold iterTake iterRemaining iterFromList
  dsimp only
  simp only [Nat.sub_zero, Nat.zero_add, List.drop_zero]
  by_cases h : count ≤ l.length
  · rw [if_pos h]
  · have hge : l.length ≤ count := by omega
    rw [if_neg h, List.take_length, List.take_of_length_le hge]

theorem iterSkip_fromList_remaining (l : List α) (count : Nat) :
    iterRemaining (iterSkip (iterFromList l) count) = l.drop count := by
  unfold iterSkip iterRemaining iterFromList
  dsimp only
  rw [Nat.sub_zero, Nat.zero_add]
  by_cases h : count ≤ l.length
  · rw [if_pos h]
    rw [← List.length_drop (i := count) (l := l), List.take_length]
  · have hge : l.length ≤ count := by omega
    rw [if_neg h]
    rw [Nat.sub_self, List.take_zero, List.drop_eq_nil_of_le hge]

/-- `iterators_chain`: concatenate the remaining slices of two iterators. -/
def iterChain (a b : Iter α) : Iter α :=
  let items := iterRemaining a ++ iterRemaining b
  { items := items, index := 0, end_ := items.length }

theorem iterChain_fromList_remaining (l m : List α) :
    iterRemaining (iterChain (iterFromList l) (iterFromList m)) = l ++ m := by
  simp [iterChain, iterRemaining, iterFromList]
  rw [← List.length_append, List.take_length]

end Iterators


/-! ## 12. `rangex.x`: integer range predicates and range iterators -/

section RangeX

structure Range where
  start : Int
  stop : Int

def rangeContains (r : Range) (v : Int) : Bool :=
  decide (r.start ≤ v) && decide (v < r.stop)

theorem rangeContains_eq_true_iff (r : Range) (v : Int) :
    rangeContains r v = true ↔ r.start ≤ v ∧ v < r.stop := by
  simp [rangeContains]

def rangeIsEmpty (r : Range) : Bool :=
  decide (r.stop ≤ r.start)

theorem rangeIsEmpty_eq_true_iff (r : Range) :
    rangeIsEmpty r = true ↔ r.stop ≤ r.start := by
  simp [rangeIsEmpty]

def rangeIsSubset (a b : Range) : Bool :=
  decide (b.start ≤ a.start) && decide (a.stop ≤ b.stop)

theorem rangeIsSubset_eq_true_iff (a b : Range) :
    rangeIsSubset a b = true ↔ b.start ≤ a.start ∧ a.stop ≤ b.stop := by
  simp [rangeIsSubset]

theorem rangeContains_of_subset (a b : Range) (v : Int)
    (hsub : rangeIsSubset a b = true) (hv : rangeContains a v = true) :
    rangeContains b v = true := by
  rw [rangeIsSubset_eq_true_iff] at hsub
  rw [rangeContains_eq_true_iff] at hv ⊢
  omega

def rangeInclusiveContains (start stop : Int) (v : Int) : Bool :=
  decide (start ≤ v) && decide (v ≤ stop)

theorem rangeInclusiveContains_eq_true_iff (start stop : Int) (v : Int) :
    rangeInclusiveContains start stop v = true ↔ start ≤ v ∧ v ≤ stop := by
  simp [rangeInclusiveContains]

def rangeInclusiveIsEmpty (start stop : Int) : Bool :=
  decide (stop < start)

theorem rangeInclusiveIsEmpty_eq_true_iff (start stop : Int) :
    rangeInclusiveIsEmpty start stop = true ↔ stop < start := by
  simp [rangeInclusiveIsEmpty]

/-- State of `rangex_range_iter`: current value, done flag, end, inclusive flag. -/
structure RangeIter where
  current : Int
  stop : Int
  done : Bool
  inclusive : Bool

def rangeIterNext (it : RangeIter) : Option Int × RangeIter :=
  if it.done then (none, it)
  else
    let value := it.current
    if value > it.stop ∨ (value = it.stop ∧ ¬ it.inclusive) then
      (none, { it with done := true })
    else
      let nxt := value + 1
      let done' := nxt > it.stop ∨ (nxt = it.stop ∧ ¬ it.inclusive)
      (some value, { it with current := nxt, done := done' })

theorem rangeIterNext_done (it : RangeIter) (h : it.done = true) :
    (rangeIterNext it).1 = none := by
  unfold rangeIterNext
  rw [if_pos h]

theorem rangeIterNext_exclusive_first (start stop : Int) (h : start < stop) :
    (rangeIterNext ({ current := start, stop := stop, done := false, inclusive := false } : RangeIter)).1 = some start := by
  have hgt : ¬ (start > stop) := by omega
  have hne : start ≠ stop := by omega
  unfold rangeIterNext
  simp [hgt, hne]

theorem rangeIterNext_inclusive_at_stop (stop : Int) :
    (rangeIterNext ({ current := stop, stop := stop, done := false, inclusive := true } : RangeIter)).1 = some stop ∧
    (rangeIterNext ({ current := stop, stop := stop, done := false, inclusive := true } : RangeIter)).2.done = true := by
  have hgt : ¬ (stop > stop) := by omega
  unfold rangeIterNext
  simp [hgt]
  omega

theorem rangeIterNext_advances (start stop : Int) (h : start < stop) :
    (rangeIterNext ({ current := start, stop := stop, done := false, inclusive := false } : RangeIter)).2.current = start + 1 := by
  have hgt : ¬ (start > stop) := by omega
  have hne : start ≠ stop := by omega
  unfold rangeIterNext
  simp [hgt, hne]

def rangeIterRemainder (it : RangeIter) : Int :=
  if it.done then 0
  else if it.inclusive then
    if it.current > it.stop then 0 else it.stop - it.current + 1
  else
    if it.current ≥ it.stop then 0 else it.stop - it.current

theorem rangeIterRemainder_exclusive_positive (it : RangeIter)
    (hdone : it.done = false) (hinc : it.inclusive = false)
    (hcur : it.current < it.stop) :
    rangeIterRemainder it = it.stop - it.current ∧
      0 < rangeIterRemainder it := by
  unfold rangeIterRemainder
  have hnotge : ¬ (it.current ≥ it.stop) := by omega
  simp [hdone, hinc, hnotge]
  omega

/-- Step-based `iterators.from_range` state. -/
structure StepRange where
  current : Int
  stop : Int
  step : Int
  limited : Bool
  remaining : Nat

def stepRangeFrom (start stop step : Int) : StepRange :=
  { current := start, stop := stop, step := step, limited := false, remaining := 0 }

def stepRangeTake (it : StepRange) (count : Nat) : StepRange :=
  let limit := if it.limited then Nat.min count it.remaining else count
  { it with limited := true, remaining := limit }

def stepRangeNext (it : StepRange) : Option Int × StepRange :=
  if it.limited ∧ it.remaining = 0 then (none, it)
  else if (it.step > 0 ∧ it.current ≥ it.stop) ∨
      (it.step < 0 ∧ it.current ≤ it.stop) then (none, it)
  else
    let value := it.current
    let rem' := if it.limited then it.remaining - 1 else it.remaining
    (some value, { it with current := it.current + it.step, remaining := rem' })

theorem stepRangeNext_exhausted (it : StepRange)
    (h : it.limited = true ∧ it.remaining = 0) :
    (stepRangeNext it).1 = none := by
  unfold stepRangeNext
  rw [if_pos h]

theorem stepRangeNext_after_take_zero (it : StepRange) :
    (stepRangeNext (stepRangeTake it 0)).1 = none := by
  apply stepRangeNext_exhausted
  constructor
  · simp [stepRangeTake]
  · unfold stepRangeTake
    by_cases h : it.limited
    · simp [h]
    · simp [h]

theorem stepRangeNext_returns_first (it : StepRange)
    (hlim : ¬ (it.limited ∧ it.remaining = 0))
    (hstep : 0 < it.step) (hcur : it.current < it.stop) :
    (stepRangeNext it).1 = some it.current ∧
    (stepRangeNext it).2.current = it.current + it.step := by
  have hneg2 : ¬ ((it.step > 0 ∧ it.current ≥ it.stop) ∨
      (it.step < 0 ∧ it.current ≤ it.stop)) := by
    rintro (h | h)
    · omega
    · omega
  unfold stepRangeNext
  rw [if_neg hlim, if_neg hneg2]
  constructor <;> rfl

theorem stepRangeNext_limited_remaining (it : StepRange)
    (hlimtrue : it.limited = true) (hpos : 0 < it.remaining)
    (hstep : 0 < it.step) (hcur : it.current < it.stop) :
    (stepRangeNext it).2.remaining = it.remaining - 1 := by
  have hlim : ¬ (it.limited ∧ it.remaining = 0) := by omega
  have hneg2 : ¬ ((it.step > 0 ∧ it.current ≥ it.stop) ∨
      (it.step < 0 ∧ it.current ≤ it.stop)) := by
    rintro (h | h)
    · omega
    · omega
  unfold stepRangeNext
  rw [if_neg hlim, if_neg hneg2]
  simp [hlimtrue]

theorem stepRangeTake_limited (it : StepRange) (count : Nat) :
    (stepRangeTake it count).limited = true := by
  simp [stepRangeTake]

end RangeX
