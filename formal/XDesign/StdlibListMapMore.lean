/-
  XDesign.Stdlib.ListMapMore
  --------------------------
  Lean 4 models and machine-checked contracts for additional pure helpers of
  the stage0-closure collection modules:

  * `stdlib/core/data/lists.x` — emptiness, reverse, repeat, zip, flatten,
    unique, equality, checked get/get_or, adjacent compaction, prefix/suffix
    stripping.
  * `stdlib/core/data/maps.x` — key/value/entry snapshot contracts, contains,
    checked get, put key-set preservation, filter/retain/delete-if, value
    transformation, and fold-based entry insertion (from_entries/insert).

  Only Lean 4 core Init and the existing `XDesign.Stdlib.Collections` module
  are imported.  No Mathlib; every claim is kernel-checked with no custom
  logical assumptions or untrusted decision procedure.
-/
import XDesign.StdlibCollections

namespace XDesign.Stdlib.ListMapMore

open XDesign.Stdlib.Collections

/-! ## Part 1: `lists.x` additional helpers -/

section ListHelpers

variable {α : Type}

/-! ### Emptiness -/

def listIsEmpty (l : List α) : Bool := l.length == 0

theorem listIsEmpty_eq_true_iff (l : List α) : listIsEmpty l = true ↔ l = [] := by
  unfold listIsEmpty
  constructor
  · intro h
    have hlen : l.length = 0 := by simpa using h
    have hnot : ∀ a, a ∉ l := by
      intro a ha
      have hpos := List.length_pos_of_mem ha
      omega
    exact List.eq_nil_iff_forall_not_mem.mpr hnot
  · intro hl
    subst hl
    rfl

/-! ### Reverse scan (`lists_reversed`; in-place swap loop has the same result) -/

def listReversed (l : List α) : List α := l.reverse

theorem listReversed_length (l : List α) :
    (listReversed l).length = l.length := by
  simp [listReversed]

theorem listReversed_mem_iff (x : α) (l : List α) :
    x ∈ listReversed l ↔ x ∈ l := by
  simp [listReversed]

theorem listReversed_involutive (l : List α) :
    listReversed (listReversed l) = l := by
  simp [listReversed]

/-! ### Repeat (`lists_repeat`) -/

def listRepeat (v : α) (n : Nat) : List α := List.replicate n v

theorem listRepeat_length (v : α) (n : Nat) :
    (listRepeat v n).length = n := by
  simp [listRepeat]

theorem listRepeat_mem_iff (x v : α) (n : Nat) :
    x ∈ listRepeat v n ↔ n ≠ 0 ∧ x = v := by
  simp [listRepeat]

/-! ### Zip (`lists_zip`) -/

def listZip : List α → List β → List (α × β)
  | [], _ => []
  | _, [] => []
  | a :: as, b :: bs => (a, b) :: listZip as bs

theorem listZip_length (as : List α) (bs : List β) :
    (listZip as bs).length = Nat.min as.length bs.length := by
  induction as generalizing bs with
  | nil => simp [listZip]
  | cons a as ih =>
    cases bs with
    | nil => simp [listZip]
    | cons b bs =>
      simp only [listZip, List.length_cons, ih bs, Nat.succ_min_succ]

theorem listZip_getElem?_eq (as : List α) (bs : List β) (i : Nat) :
    (listZip as bs)[i]? =
      match as[i]?, bs[i]? with
      | some a, some b => some (a, b)
      | _, _ => none := by
  induction as generalizing bs i with
  | nil =>
    cases i <;> simp [listZip]
  | cons a as ih =>
    cases bs with
    | nil =>
      cases i <;> simp [listZip]
    | cons b bs =>
      cases i with
      | zero => simp [listZip]
      | succ k => simp [listZip, ih bs k]

theorem listZip_getElem?_some_iff (as : List α) (bs : List β) (i : Nat)
    (a : α) (b : β) :
    (listZip as bs)[i]? = some (a, b) ↔
      as[i]? = some a ∧ bs[i]? = some b := by
  rw [listZip_getElem?_eq]
  cases ha : as[i]? <;> cases hb : bs[i]? <;> simp_all

theorem listZip_mem_subset (as : List α) (bs : List β) (x : α × β)
    (hx : x ∈ listZip as bs) :
    x.1 ∈ as ∧ x.2 ∈ bs := by
  induction as generalizing bs with
  | nil => simp [listZip] at hx
  | cons a as ih =>
    cases bs with
    | nil => simp [listZip] at hx
    | cons b bs =>
      simp only [listZip, List.mem_cons] at hx
      rcases hx with h | h
      · rw [h]
        exact ⟨by simp, by simp⟩
      · have hrec := ih bs h
        exact ⟨List.mem_cons_of_mem a hrec.1, List.mem_cons_of_mem b hrec.2⟩

/-! ### Flatten (`lists_flatten`) -/

def listFlatten : List (List α) → List α
  | [] => []
  | row :: rows => row ++ listFlatten rows

theorem listFlatten_mem_iff (x : α) (m : List (List α)) :
    x ∈ listFlatten m ↔ ∃ row, row ∈ m ∧ x ∈ row := by
  induction m with
  | nil => simp [listFlatten]
  | cons row rows ih =>
    constructor
    · intro hx
      rw [listFlatten] at hx
      rcases List.mem_append.mp hx with h1 | h2
      · exact ⟨row, by simp, h1⟩
      · rcases ih.mp h2 with ⟨r, hr, hxr⟩
        exact ⟨r, List.mem_cons_of_mem row hr, hxr⟩
    · rintro ⟨r, hr, hxr⟩
      rw [listFlatten]
      apply List.mem_append.mpr
      rcases List.mem_cons.mp hr with hrow | htail
      · rw [← hrow]
        exact Or.inl hxr
      · exact Or.inr (ih.mpr ⟨r, htail, hxr⟩)

theorem listFlatten_length (m : List (List α)) :
    (listFlatten m).length = (m.map List.length).sum := by
  induction m with
  | nil => simp [listFlatten]
  | cons row rows ih =>
    simp [listFlatten, List.length_append, ih, List.sum_cons]

/-! ### Unique (`lists_unique`), first occurrence order preserved -/

def listUniqueAux [DecidableEq α] (acc : List α) : List α → List α
  | [] => acc
  | x :: xs =>
      if x ∈ acc then listUniqueAux acc xs
      else listUniqueAux (acc ++ [x]) xs

def listUnique [DecidableEq α] (l : List α) : List α :=
  listUniqueAux [] l

theorem listUniqueAux_mem [DecidableEq α] (acc xs : List α) (x : α) :
    x ∈ listUniqueAux acc xs ↔ x ∈ acc ∨ x ∈ xs := by
  induction xs generalizing acc with
  | nil => simp [listUniqueAux]
  | cons a as ih =>
    rw [listUniqueAux]
    by_cases h : a ∈ acc
    · rw [ite_eq_left h, ih acc]
      constructor
      · rintro (hacc | hxa)
        · exact Or.inl hacc
        · exact Or.inr (List.mem_cons_of_mem a hxa)
      · rintro (hacc | hcons)
        · exact Or.inl hacc
        · rcases List.mem_cons.mp hcons with rfl | htail
          · exact Or.inl h
          · exact Or.inr htail
    · rw [ite_eq_right h, ih (acc ++ [a])]
      constructor
      · rintro (hacc' | hxa)
        · rcases List.mem_append.mp hacc' with h1 | h1
          · exact Or.inl h1
          · rw [List.mem_singleton] at h1
            rw [h1]
            exact Or.inr (List.mem_cons.mpr (Or.inl rfl))
        · exact Or.inr (List.mem_cons.mpr (Or.inr hxa))
      · rintro (hacc | hcons)
        · exact Or.inl (List.mem_append.mpr (Or.inl hacc))
        · rcases List.mem_cons.mp hcons with rfl | htail
          · exact Or.inl (List.mem_append.mpr (Or.inr (List.mem_singleton.mpr rfl)))
          · exact Or.inr htail

theorem listUnique_mem_iff [DecidableEq α] (l : List α) (x : α) :
    x ∈ listUnique l ↔ x ∈ l := by
  simp [listUnique, listUniqueAux_mem]

theorem listUniqueAux_nodup [DecidableEq α] (acc xs : List α)
    (hacc : acc.Nodup) : (listUniqueAux acc xs).Nodup := by
  induction xs generalizing acc with
  | nil => simpa [listUniqueAux] using hacc
  | cons a as ih =>
    rw [listUniqueAux]
    by_cases h : a ∈ acc
    · rw [ite_eq_left h]
      exact ih acc hacc
    · rw [ite_eq_right h]
      apply ih (acc ++ [a])
      rw [List.nodup_append]
      refine ⟨hacc, by simp, ?_⟩
      intro x hx y hy
      rw [List.mem_singleton] at hy
      subst hy
      intro hxa
      rw [hxa] at hx
      exact h hx

theorem listUnique_nodup [DecidableEq α] (l : List α) :
    (listUnique l).Nodup :=
  listUniqueAux_nodup ([] : List α) l List.nodup_nil

theorem listUniqueAux_nodup_eq [DecidableEq α] (acc xs : List α)
    (hacc : acc.Nodup) (hxs : xs.Nodup)
    (hdisj : ∀ a, a ∈ acc → a ∉ xs) :
    listUniqueAux acc xs = acc ++ xs := by
  induction xs generalizing acc with
  | nil => simp [listUniqueAux]
  | cons a as ih =>
    have hnot : a ∉ acc := fun h => hdisj a h (by simp)
    have hnx := List.nodup_cons.mp hxs
    have haas : a ∉ as := hnx.1
    have has : as.Nodup := hnx.2
    rw [listUniqueAux]
    rw [ite_eq_right hnot]
    have hacc' : (acc ++ [a]).Nodup := by
      rw [List.nodup_append]
      refine ⟨hacc, by simp, ?_⟩
      intro x hx y hy
      rw [List.mem_singleton] at hy
      subst hy
      intro hxa
      rw [hxa] at hx
      exact hnot hx
    have hdisj' : ∀ b, b ∈ acc ++ [a] → b ∉ as := by
      intro b hb
      rcases List.mem_append.mp hb with hba | hba
      · intro hbas
        exact hdisj b hba (List.mem_cons_of_mem a hbas)
      · rw [List.mem_singleton] at hba
        intro hbas
        rw [hba] at hbas
        exact haas hbas
    rw [ih (acc ++ [a]) hacc' has hdisj']
    simp [List.append_assoc]

theorem listUnique_idempotent [DecidableEq α] (l : List α) :
    listUnique (listUnique l) = listUnique l := by
  show listUniqueAux [] (listUniqueAux [] l) = listUniqueAux [] l
  have h := listUniqueAux_nodup_eq ([] : List α) (listUniqueAux [] l)
    List.nodup_nil (listUniqueAux_nodup [] l List.nodup_nil)
    (by intro a ha; simp at ha)
  simpa using h

/-! ### Equality (`lists_equal`) -/

def listEqual [DecidableEq α] : List α → List α → Bool
  | [], [] => true
  | a :: as, b :: bs => if a = b then listEqual as bs else false
  | [], _ :: _ => false
  | _ :: _, [] => false

theorem listEqual_eq_true_iff [DecidableEq α] (a b : List α) :
    listEqual a b = true ↔ a = b := by
  induction a generalizing b with
  | nil =>
    cases b with
    | nil => simp [listEqual]
    | cons y ys => simp [listEqual]
  | cons x xs ih =>
    cases b with
    | nil => simp [listEqual]
    | cons y ys =>
      rw [listEqual]
      by_cases h : x = y
      · rw [ite_eq_left h]
        constructor
        · intro ht
          have htail := (ih ys).mp ht
          rw [h, htail]
        · intro heq
          rw [List.cons.injEq] at heq
          exact (ih ys).mpr heq.2
      · rw [ite_eq_right h]
        constructor
        · intro ht
          cases ht
        · intro heq
          rw [List.cons.injEq] at heq
          exact absurd heq.1 h

/-! ### Checked get / get_or (`lists_get`, `lists_get_or`) -/

def listGet (items : List α) (index : Int) : Option α :=
  if index < 0 ∨ index >= (items.length : Int) then none
  else items[index.toNat]?

theorem listGet_some_iff (items : List α) (index : Int) (x : α) :
    listGet items index = some x ↔
      0 ≤ index ∧ index.toNat < items.length ∧
        items[index.toNat]? = some x := by
  unfold listGet
  by_cases h : index < 0 ∨ index >= (items.length : Int)
  · rw [ite_eq_left h]
    constructor
    · intro hnone
      cases hnone
    · rintro ⟨h0, hlt, _⟩
      have hltI : index < (items.length : Int) := by
        rw [Int.toNat_lt h0] at hlt
        exact hlt
      rcases h with hneg | hge
      · omega
      · omega
  · rw [ite_eq_right h]
    have hn1 : ¬ index < 0 := fun hneg => h (Or.inl hneg)
    have hn2 : ¬ index >= (items.length : Int) := fun hge => h (Or.inr hge)
    have h0 : 0 ≤ index := by omega
    have hltI : index < (items.length : Int) := by omega
    have hlt : index.toNat < items.length := by
      rw [Int.toNat_lt h0]
      exact hltI
    constructor
    · intro hx
      exact ⟨h0, hlt, hx⟩
    · rintro ⟨_, _, hx⟩
      exact hx

theorem listGet_none_iff (items : List α) (index : Int) :
    listGet items index = none ↔
      index < 0 ∨ (items.length : Int) ≤ index := by
  unfold listGet
  by_cases h : index < 0 ∨ index >= (items.length : Int)
  · rw [ite_eq_left h]
    constructor
    · intro _
      rcases h with hneg | hge
      · exact Or.inl hneg
      · exact Or.inr (by omega)
    · intro _
      rfl
  · rw [ite_eq_right h]
    have hn1 : ¬ index < 0 := fun hneg => h (Or.inl hneg)
    have hn2 : ¬ index >= (items.length : Int) := fun hge => h (Or.inr hge)
    have h0 : 0 ≤ index := by omega
    have hltI : index < (items.length : Int) := by omega
    have hlt : index.toNat < items.length := by
      rw [Int.toNat_lt h0]
      exact hltI
    have hsome : items[index.toNat]? = some (items[index.toNat]'hlt) :=
      List.getElem?_eq_getElem hlt
    constructor
    · intro hnone
      rw [hsome] at hnone
      cases hnone
    · intro hbad
      rcases hbad with hneg | hle
      · omega
      · omega

def listGetOr (items : List α) (index : Int) (fallback : α) : α :=
  match listGet items index with
  | some v => v
  | none => fallback

theorem listGetOr_of_some (items : List α) (index : Int) (fallback : α)
    (v : α) (h : listGet items index = some v) :
    listGetOr items index fallback = v := by
  unfold listGetOr
  rw [h]

theorem listGetOr_of_none (items : List α) (index : Int) (fallback : α)
    (h : listGet items index = none) :
    listGetOr items index fallback = fallback := by
  unfold listGetOr
  rw [h]

/-! ### Adjacent compaction (`lists_compact`, also `lists_dedup`) -/

def listCompactGo [DecidableEq α] (last : Option α) (acc : List α) :
    List α → List α
  | [] => acc
  | h :: t =>
      match last with
      | none => listCompactGo (some h) (acc ++ [h]) t
      | some y =>
          if y = h then listCompactGo (some y) acc t
          else listCompactGo (some h) (acc ++ [h]) t

def listCompact [DecidableEq α] (l : List α) : List α :=
  listCompactGo none [] l

theorem listCompactGo_mem [DecidableEq α] (l : List α) (x : α) :
    ∀ (acc : List α) (last : Option α),
      (∀ y, last = some y → y ∈ acc) →
      (x ∈ listCompactGo last acc l ↔ x ∈ acc ∨ x ∈ l) := by
  induction l with
  | nil =>
    intro acc last hinv
    simp [listCompactGo]
  | cons a as ih =>
    intro acc last hinv
    cases last with
    | none =>
      have hinv' : ∀ y, (some a : Option α) = some y → y ∈ acc ++ [a] := by
        intro y hy
        have hay : a = y := Option.some.inj hy
        rw [hay]
        exact List.mem_append.mpr (Or.inr (List.mem_singleton.mpr rfl))
      rw [listCompactGo]
      rw [show listCompactGo (some a) (acc ++ [a]) as =
          listCompactGo (some a) (acc ++ [a]) as from rfl]
      rw [ih (acc ++ [a]) (some a) hinv']
      constructor
      · intro h
        rcases h with h1 | h2
        · rcases List.mem_append.mp h1 with hacc | hsing
          · exact Or.inl hacc
          · rw [List.mem_singleton] at hsing
            rw [hsing]
            exact Or.inr (List.mem_cons.mpr (Or.inl rfl))
        · exact Or.inr (List.mem_cons_of_mem a h2)
      · intro h
        rcases h with hacc | hcons
        · exact Or.inl (List.mem_append.mpr (Or.inl hacc))
        · rcases List.mem_cons.mp hcons with hxa | htail
          · rw [hxa]
            exact Or.inl (List.mem_append.mpr (Or.inr (List.mem_singleton.mpr rfl)))
          · exact Or.inr htail
    | some y =>
      by_cases hy : y = a
      · have hya : a = y := hy.symm
        have hinv_y : y ∈ acc := hinv y rfl
        have hinv' : ∀ z, (some y : Option α) = some z → z ∈ acc := by
          intro z hz
          have hyz : y = z := Option.some.inj hz
          rw [← hyz]
          exact hinv_y
        rw [listCompactGo]
        rw [ite_eq_left hy]
        rw [ih acc (some y) hinv']
        constructor
        · intro h
          rcases h with hacc | has
          · exact Or.inl hacc
          · exact Or.inr (List.mem_cons_of_mem a has)
        · intro h
          rcases h with hacc | hcons
          · exact Or.inl hacc
          · rcases List.mem_cons.mp hcons with hxa | htail
            · rw [hxa]
              rw [hya]
              exact Or.inl hinv_y
            · exact Or.inr htail
      · have hinv' : ∀ z, (some a : Option α) = some z → z ∈ acc ++ [a] := by
          intro z hz
          have haz : a = z := Option.some.inj hz
          rw [haz]
          exact List.mem_append.mpr (Or.inr (List.mem_singleton.mpr rfl))
        rw [listCompactGo]
        rw [ite_eq_right hy]
        rw [ih (acc ++ [a]) (some a) hinv']
        constructor
        · intro h
          rcases h with h1 | h2
          · rcases List.mem_append.mp h1 with hacc | hsing
            · exact Or.inl hacc
            · rw [List.mem_singleton] at hsing
              rw [hsing]
              exact Or.inr (List.mem_cons.mpr (Or.inl rfl))
          · exact Or.inr (List.mem_cons_of_mem a h2)
        · intro h
          rcases h with hacc | hcons
          · exact Or.inl (List.mem_append.mpr (Or.inl hacc))
          · rcases List.mem_cons.mp hcons with hxa | htail
            · rw [hxa]
              exact Or.inl (List.mem_append.mpr (Or.inr (List.mem_singleton.mpr rfl)))
            · exact Or.inr htail

theorem listCompact_mem_iff [DecidableEq α] (l : List α) (x : α) :
    x ∈ listCompact l ↔ x ∈ l := by
  unfold listCompact
  have h := listCompactGo_mem l x [] none (by intro y hy; cases hy)
  simpa using h

theorem listCompactGo_length_le [DecidableEq α] (l : List α) :
    ∀ (acc : List α) (last : Option α),
      (listCompactGo last acc l).length ≤ acc.length + l.length := by
  induction l with
  | nil =>
    intro acc last
    simp [listCompactGo]
  | cons a as ih =>
    intro acc last
    cases last with
    | none =>
      rw [listCompactGo]
      have h := ih (acc ++ [a]) (some a)
      have hlenApp : (acc ++ [a]).length = acc.length + 1 := by simp
      rw [hlenApp] at h
      simp only [List.length_cons]
      omega
    | some y =>
      rw [listCompactGo]
      by_cases hy : y = a
      · rw [ite_eq_left hy]
        have h := ih acc (some y)
        simp only [List.length_cons]
        omega
      · rw [ite_eq_right hy]
        have h := ih (acc ++ [a]) (some a)
        have hlenApp : (acc ++ [a]).length = acc.length + 1 := by simp
        rw [hlenApp] at h
        simp only [List.length_cons]
        omega

theorem listCompact_length_le [DecidableEq α] (l : List α) :
    (listCompact l).length ≤ l.length := by
  unfold listCompact
  have h := listCompactGo_length_le l [] none
  simpa using h

/-! ### Prefix/suffix stripping (`lists_strip_prefix`, `lists_strip_suffix`) -/

def listStripPrefix [DecidableEq α] (items pref : List α) : Option (List α) :=
  if listStartsWith items pref then
    some (items.drop pref.length)
  else none

def listStripSuffix [DecidableEq α] (items suff : List α) : Option (List α) :=
  if listEndsWith items suff then
    some (items.take (items.length - suff.length))
  else none

theorem listStripPrefix_some_iff [DecidableEq α] (items pref rest : List α) :
    listStripPrefix items pref = some rest ↔ items = pref ++ rest := by
  unfold listStripPrefix
  by_cases h : listStartsWith items pref = true
  · rw [ite_eq_left h]
    constructor
    · intro hrest
      have hdrop : items.drop pref.length = rest := Option.some.inj hrest
      rcases (listStartsWith_iff items pref).mp h with ⟨suf, hsuf⟩
      rw [hsuf] at hdrop
      rw [hsuf, ← hdrop, List.drop_left]
    · intro heq
      rw [heq, List.drop_left]
  · rw [ite_eq_right h]
    constructor
    · intro hnone
      cases hnone
    · intro heq
      have hstart : listStartsWith items pref = true :=
        (listStartsWith_iff items pref).mpr ⟨rest, heq⟩
      exact absurd hstart h

theorem listStripSuffix_some_iff [DecidableEq α] (items suff pre : List α) :
    listStripSuffix items suff = some pre ↔ items = pre ++ suff := by
  unfold listStripSuffix
  by_cases h : listEndsWith items suff = true
  · rw [ite_eq_left h]
    constructor
    · intro hpre
      have htake : items.take (items.length - suff.length) = pre :=
        Option.some.inj hpre
      rcases (listEndsWith_iff items suff).mp h with ⟨p, hp⟩
      have hlen : items.length - suff.length = p.length := by
        rw [hp, List.length_append]
        omega
      have htake2 : items.take (items.length - suff.length) = p := by
        rw [hlen, hp, List.take_left]
      rw [← htake, htake2, hp]
    · intro heq
      rw [heq]
      have hlen : (pre ++ suff).length - suff.length = pre.length := by
        rw [List.length_append]
        omega
      rw [hlen, List.take_left]
  · rw [ite_eq_right h]
    constructor
    · intro hnone
      cases hnone
    · intro heq
      have hends : listEndsWith items suff = true :=
        (listEndsWith_iff items suff).mpr ⟨pre, heq⟩
      exact absurd hends h

/-! ### Concrete list examples -/

theorem listZip_example :
    listZip [1, 2, 3] [4, 5] = [(1, 4), (2, 5)] := rfl

theorem listFlatten_example :
    listFlatten [[1, 2], [], [3]] = [1, 2, 3] := rfl

theorem listRepeat_example :
    listRepeat 7 3 = [7, 7, 7] := rfl

theorem listUnique_example :
    listUnique [1, 2, 1, 3, 2] = [1, 2, 3] := by decide

theorem listCompact_example :
    listCompact [1, 1, 2, 2, 2, 1] = [1, 2, 1] := by decide

end ListHelpers

/-! ## Part 2: `maps.x` additional helpers

`maps.x` operations are modeled on `MapFn K V := K → Option V` from
`XDesign.Stdlib.Collections`, with a key snapshot `ks : List K` and the
existing representation predicate `MapRep ks m`.  Snapshot operations follow
the loops in `maps.x` over `map.keys()`. -/

section MapHelpers

variable {K V : Type}

/-! ### Key/value/entry snapshots (`maps_keys`, `maps_values`, `maps_entries`) -/

def mapValuesOf (m : MapFn K V) : List K → List V
  | [] => []
  | k :: ks =>
      match m k with
      | some v => v :: mapValuesOf m ks
      | none => mapValuesOf m ks

def mapEntriesOf (m : MapFn K V) : List K → List (K × V)
  | [] => []
  | k :: ks =>
      match m k with
      | some v => (k, v) :: mapEntriesOf m ks
      | none => mapEntriesOf m ks

theorem mapEntriesOf_contract [DecidableEq K] {ks : List K} {m : MapFn K V}
    (h : MapRep ks m) :
    (mapEntriesOf m ks).map Prod.fst = ks ∧
      (mapEntriesOf m ks).length = ks.length ∧
      ∀ k v, (k, v) ∈ mapEntriesOf m ks ↔ k ∈ ks ∧ m k = some v := by
  have mem_aux : ∀ (l : List K) (k : K) (v : V),
      (k, v) ∈ mapEntriesOf m l ↔ k ∈ l ∧ m k = some v := by
    intro l
    induction l with
    | nil => intro k v; simp [mapEntriesOf]
    | cons a as ih =>
      intro k v
      cases hm : m a with
      | none =>
        simp only [mapEntriesOf, hm]
        rw [ih]
        constructor
        · rintro ⟨hk, hv⟩
          exact ⟨List.mem_cons_of_mem a hk, hv⟩
        · rintro ⟨hkmem, hv⟩
          rcases List.mem_cons.mp hkmem with hka | hk
          · rw [hka] at hv
            rw [hv] at hm
            cases hm
          · exact ⟨hk, hv⟩
      | some w =>
        simp only [mapEntriesOf, hm, List.mem_cons, ih]
        constructor
        · rintro (heq | ⟨hk, hv⟩)
          · rw [Prod.mk.injEq] at heq
            rcases heq with ⟨hka, hvw⟩
            refine ⟨Or.inl hka, ?_⟩
            rw [hka, hvw]
            exact hm
          · exact ⟨Or.inr hk, hv⟩
        · rintro ⟨hkmem, hv⟩
          rcases hkmem with hka | hk
          · left
            rw [hka] at hv
            rw [hm] at hv
            have hwv : w = v := Option.some.inj hv
            rw [hka]
            rw [hwv]
          · right
            exact ⟨hk, hv⟩
  have cov : ∀ k, k ∈ ks → ∃ v, m k = some v :=
    fun k hk => (h.1 k).mp hk
  have keys_aux : ∀ (l : List K),
      (∀ k, k ∈ l → ∃ v, m k = some v) →
      (mapEntriesOf m l).map Prod.fst = l ∧
        (mapEntriesOf m l).length = l.length := by
    intro l
    induction l with
    | nil => intro _; simp [mapEntriesOf]
    | cons a as ih =>
      intro hcov
      rcases hcov a (by simp) with ⟨v0, hv0⟩
      have htail : ∀ k, k ∈ as → ∃ v, m k = some v :=
        fun k hk => hcov k (List.mem_cons_of_mem a hk)
      have hrec := ih htail
      constructor
      · simp only [mapEntriesOf, hv0, List.map_cons]
        rw [hrec.1]
      · simp only [mapEntriesOf, hv0, List.length_cons]
        rw [hrec.2]
  have hmain := keys_aux ks cov
  exact ⟨hmain.1, hmain.2, fun k v => mem_aux ks k v⟩

theorem mapValuesOf_contract [DecidableEq K] {ks : List K} {m : MapFn K V}
    (h : MapRep ks m) :
    (mapValuesOf m ks).length = ks.length ∧
      ∀ v, v ∈ mapValuesOf m ks ↔ ∃ k, k ∈ ks ∧ m k = some v := by
  have mem_aux : ∀ (l : List K) (v : V),
      v ∈ mapValuesOf m l ↔ ∃ k, k ∈ l ∧ m k = some v := by
    intro l
    induction l with
    | nil => intro v; simp [mapValuesOf]
    | cons a as ih =>
      intro v
      cases hm : m a with
      | none =>
        simp only [mapValuesOf, hm]
        rw [ih]
        constructor
        · rintro ⟨k, hk, hv⟩
          exact ⟨k, List.mem_cons_of_mem a hk, hv⟩
        · rintro ⟨k, hkmem, hv⟩
          rcases List.mem_cons.mp hkmem with hka | hk
          · rw [hka] at hv
            rw [hv] at hm
            cases hm
          · exact ⟨k, hk, hv⟩
      | some w =>
        simp only [mapValuesOf, hm, List.mem_cons, ih]
        constructor
        · rintro (hv | ⟨k, hk, hv⟩)
          · refine ⟨a, Or.inl rfl, ?_⟩
            rw [hv]
            exact hm
          · exact ⟨k, Or.inr hk, hv⟩
        · rintro ⟨k, hkmem, hv⟩
          rcases hkmem with hka | hk
          · left
            rw [hka] at hv
            rw [hm] at hv
            exact (Option.some.inj hv).symm
          · right
            exact ⟨k, hk, hv⟩
  have cov : ∀ k, k ∈ ks → ∃ v, m k = some v :=
    fun k hk => (h.1 k).mp hk
  have len_aux : ∀ (l : List K),
      (∀ k, k ∈ l → ∃ v, m k = some v) →
      (mapValuesOf m l).length = l.length := by
    intro l
    induction l with
    | nil => intro _; rfl
    | cons a as ih =>
      intro hcov
      rcases hcov a (by simp) with ⟨v0, hv0⟩
      have htail : ∀ k, k ∈ as → ∃ v, m k = some v :=
        fun k hk => hcov k (List.mem_cons_of_mem a hk)
      have hrec := ih htail
      simp only [mapValuesOf, hv0, List.length_cons]
      rw [hrec]
  exact ⟨len_aux ks cov, fun v => mem_aux ks v⟩

/-! ### Contains / checked get (`maps_contains_key`, `maps_get`) -/

def mapContainsKey (m : MapFn K V) (k : K) : Bool :=
  match m k with
  | some _ => true
  | none => false

theorem mapContainsKey_eq_true_iff [DecidableEq K] {ks : List K} {m : MapFn K V}
    (h : MapRep ks m) (k : K) :
    mapContainsKey m k = true ↔ k ∈ ks := by
  unfold mapContainsKey
  constructor
  · intro hb
    cases hm : m k with
    | none =>
      rw [hm] at hb
      cases hb
    | some v => exact (h.1 k).mpr ⟨v, hm⟩
  · intro hk
    rcases (h.1 k).mp hk with ⟨v, hv⟩
    rw [hv]

def mapGetOption (m : MapFn K V) (k : K) : Option V := m k

theorem mapGetOption_some_iff [DecidableEq K] {ks : List K} {m : MapFn K V}
    (h : MapRep ks m) (k : K) (v : V) :
    mapGetOption m k = some v ↔ k ∈ ks ∧ m k = some v := by
  unfold mapGetOption
  constructor
  · intro hm
    exact ⟨(h.1 k).mpr ⟨v, hm⟩, hm⟩
  · rintro ⟨_, hm⟩
    exact hm

/-! ### Put key-set preservation -/

theorem mapSet_MapRep [DecidableEq K] {ks : List K} {m : MapFn K V}
    (h : MapRep ks m) (k : K) (v : V) :
    MapRep (if k ∈ ks then ks else k :: ks) (mapSet m k v) := by
  constructor
  · intro x
    by_cases hkin : k ∈ ks
    · rw [ite_eq_left hkin]
      constructor
      · intro hxmem
        by_cases hxk : x = k
        · subst hxk
          exact ⟨v, mapSet_get_self m x v⟩
        · rcases (h.1 x).mp hxmem with ⟨w, hw⟩
          exact ⟨w, by rw [mapSet_get_ne m k x v hxk]; exact hw⟩
      · rintro ⟨w, hw⟩
        by_cases hxk : x = k
        · subst hxk
          exact hkin
        · have hw' : m x = some w := by
            rw [mapSet_get_ne m k x v hxk] at hw
            exact hw
          exact (h.1 x).mpr ⟨w, hw'⟩
    · rw [ite_eq_right hkin]
      constructor
      · intro hxmem
        rcases List.mem_cons.mp hxmem with hxk | hxks
        · subst hxk
          exact ⟨v, mapSet_get_self m x v⟩
        · rcases (h.1 x).mp hxks with ⟨w, hw⟩
          have hxk : x ≠ k := fun hx => hkin (hx ▸ hxks)
          exact ⟨w, by rw [mapSet_get_ne m k x v hxk]; exact hw⟩
      · rintro ⟨w, hw⟩
        by_cases hxk : x = k
        · subst hxk
          exact List.mem_cons.mpr (Or.inl rfl)
        · have hw' : m x = some w := by
            rw [mapSet_get_ne m k x v hxk] at hw
            exact hw
          have hxks : x ∈ ks := (h.1 x).mpr ⟨w, hw'⟩
          exact List.mem_cons.mpr (Or.inr hxks)
  · by_cases hkin : k ∈ ks
    · rw [ite_eq_left hkin]
      exact h.2
    · rw [ite_eq_right hkin]
      rw [List.nodup_cons]
      exact ⟨hkin, h.2⟩

/-! ### Filter / retain / delete-if / map values -/

def mapFilter [DecidableEq K] (p : K → V → Bool) (ks : List K)
    (m : MapFn K V) : MapFn K V :=
  fun x =>
    if x ∈ ks then
      match m x with
      | some v => if p x v then some v else none
      | none => none
    else none

theorem mapFilter_get_some_iff [DecidableEq K] (p : K → V → Bool)
    (ks : List K) (m : MapFn K V) (x : K) (v : V) :
    mapFilter p ks m x = some v ↔
      x ∈ ks ∧ m x = some v ∧ p x v = true := by
  unfold mapFilter
  by_cases hk : x ∈ ks
  · rw [ite_eq_left hk]
    constructor
    · intro h
      cases hm : m x with
      | none =>
        rw [hm] at h
        dsimp only at h
        cases h
      | some w =>
        rw [hm] at h
        dsimp only at h
        by_cases hp : p x w = true
        · rw [ite_eq_left hp] at h
          have hwv : w = v := Option.some.inj h
          subst v
          exact ⟨hk, rfl, hp⟩
        · rw [ite_eq_right hp] at h
          cases h
    · rintro ⟨_, hm, hp⟩
      rw [hm]
      dsimp only
      rw [ite_eq_left hp]
  · rw [ite_eq_right hk]
    constructor
    · intro h
      cases h
    · rintro ⟨hmem, _, _⟩
      exact absurd hmem hk

def mapRetain [DecidableEq K] (p : K → V → Bool) (ks : List K)
    (m : MapFn K V) : MapFn K V :=
  mapFilter p ks m

def mapDeleteIf [DecidableEq K] (p : K → V → Bool) (ks : List K)
    (m : MapFn K V) : MapFn K V :=
  mapFilter (fun k v => !(p k v)) ks m

theorem mapRetain_get_some_iff [DecidableEq K] (p : K → V → Bool)
    (ks : List K) (m : MapFn K V) (k : K) (v : V) :
    mapRetain p ks m k = some v ↔
      k ∈ ks ∧ m k = some v ∧ p k v = true :=
  mapFilter_get_some_iff p ks m k v

theorem mapDeleteIf_get_some_iff [DecidableEq K] (p : K → V → Bool)
    (ks : List K) (m : MapFn K V) (k : K) (v : V) :
    mapDeleteIf p ks m k = some v ↔
      k ∈ ks ∧ m k = some v ∧ p k v = false := by
  unfold mapDeleteIf
  rw [mapFilter_get_some_iff]
  constructor
  · rintro ⟨hk, hm, hp⟩
    refine ⟨hk, hm, ?_⟩
    simpa using hp
  · rintro ⟨hk, hm, hp⟩
    refine ⟨hk, hm, ?_⟩
    simp [hp]

def mapMapValues [DecidableEq K] (f : V → W) (ks : List K)
    (m : MapFn K V) : MapFn K W :=
  fun x => if x ∈ ks then Option.map f (m x) else none

theorem mapMapValues_get_some_iff [DecidableEq K] (f : V → W)
    (ks : List K) (m : MapFn K V) (x : K) (w : W) :
    mapMapValues f ks m x = some w ↔
      x ∈ ks ∧ ∃ v, m x = some v ∧ f v = w := by
  unfold mapMapValues
  by_cases hk : x ∈ ks
  · rw [ite_eq_left hk]
    constructor
    · intro h
      cases hm : m x with
      | none =>
        rw [hm, Option.map_none] at h
        cases h
      | some v =>
        rw [hm, Option.map_some] at h
        have hfv : f v = w := Option.some.inj h
        exact ⟨hk, v, rfl, hfv⟩
    · rintro ⟨_, v, hm, hfv⟩
      rw [hm, Option.map_some, hfv]
  · rw [ite_eq_right hk]
    constructor
    · intro h
      cases h
    · rintro ⟨hmem, _⟩
      exact absurd hmem hk

theorem mapMapValues_MapRep [DecidableEq K] (f : V → W) (ks : List K)
    (m : MapFn K V) (h : MapRep ks m) :
    MapRep ks (mapMapValues f ks m) := by
  constructor
  · intro x
    constructor
    · intro hx
      rcases (h.1 x).mp hx with ⟨v, hv⟩
      refine ⟨f v, ?_⟩
      unfold mapMapValues
      rw [ite_eq_left hx, hv]
      rfl
    · rintro ⟨w, hw⟩
      unfold mapMapValues at hw
      by_cases hx : x ∈ ks
      · exact hx
      · rw [ite_eq_right hx] at hw
        cases hw
  · exact h.2

/-! ### Fold-based entry insertion (`maps_from_entries`, `maps_insert`) -/

def foldlSet [DecidableEq K] (init : MapFn K V) (es : List (K × V)) : MapFn K V :=
  es.foldl (fun m e => mapSet m e.1 e.2) init

def mapFromEntries [DecidableEq K] (es : List (K × V)) : MapFn K V :=
  foldlSet (fun _ => none) es

theorem foldlSet_get_notin [DecidableEq K] (init : MapFn K V)
    (es : List (K × V)) (k : K)
    (h : ∀ e, e ∈ es → e.1 ≠ k) :
    foldlSet init es k = init k := by
  unfold foldlSet
  induction es generalizing init with
  | nil => rfl
  | cons e es ih =>
    rw [List.foldl_cons]
    have hek : e.1 ≠ k := h e (by simp)
    have htail : ∀ e', e' ∈ es → e'.1 ≠ k :=
      fun e' he' => h e' (List.mem_cons_of_mem e he')
    have hstep : mapSet init e.1 e.2 k = init k :=
      mapSet_get_ne init e.1 k e.2 (Ne.symm hek)
    rw [ih (mapSet init e.1 e.2) htail]
    exact hstep

theorem foldlSet_get_last [DecidableEq K] (init : MapFn K V)
    (pre suf : List (K × V)) (k : K) (v : V)
    (h : ∀ e, e ∈ suf → e.1 ≠ k) :
    foldlSet init (pre ++ (k, v) :: suf) k = some v := by
  unfold foldlSet
  induction pre generalizing init with
  | nil =>
    rw [List.nil_append, List.foldl_cons]
    have hnotin := foldlSet_get_notin (mapSet init k v) suf k h
    unfold foldlSet at hnotin
    rw [hnotin]
    exact mapSet_get_self init k v
  | cons e pre ih =>
    rw [List.cons_append, List.foldl_cons]
    exact ih (mapSet init e.1 e.2)

theorem mapFromEntries_get_last [DecidableEq K] (pre suf : List (K × V))
    (k : K) (v : V) (h : ∀ e, e ∈ suf → e.1 ≠ k) :
    mapFromEntries (pre ++ (k, v) :: suf) k = some v :=
  foldlSet_get_last (fun _ => none) pre suf k v h

theorem mapFromEntries_get_none [DecidableEq K] (es : List (K × V)) (k : K)
    (h : ∀ e, e ∈ es → e.1 ≠ k) :
    mapFromEntries es k = none := by
  unfold mapFromEntries
  simpa using foldlSet_get_notin (fun _ : K => (none : Option V)) es k h

theorem mapFromEntries_example :
    mapFromEntries [(1, 10), (2, 20), (1, 30)] 1 = some 30 := by
  have h := mapFromEntries_get_last
    ([(1, 10), (2, 20)] : List (Nat × Nat)) [] 1 30
    (by intro e he; cases he)
  simpa using h

end MapHelpers

end XDesign.Stdlib.ListMapMore
