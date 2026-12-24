import Init

/-!
`XDesign.Stdlib.CompatGoMoreD` models the remaining uncovered Go
compatibility stdlib modules under `stdlib/ext/compat-go/`:

* `gosort.x`    - slice/interface wrappers, reverse comparator, heap
                  sift-down step machine, stable insertion sort contract;
* `golog.x`     - logger accessors, flag/date/time header formatting,
                  prefix placement, newline and fatal/panic control flow;
* `gobytesx.x`  - buffer construction/writes/reads, rune and string
                  conversions, read-string state, write-to and special-case
                  wrappers;
* `gostrconv.x` - numeric parse/format dispatch, error prefixes, Unicode
                  bounds guard, bool/quote formatting, hex/Unicode/octal
                  unquoting and complex parse/format structure;
* `gorand.x`    - source/seed state and normal cache, integer/float draw bit
                  decomposition, Int31n dispatch, Zipf h/hinv duality and
                  constructor fields, byte extraction.

Existing coverage in `StdlibCompatGo2.lean`, `StdlibCompatGoMore.lean` and
`StdlibCompatPure.lean` is complemented rather than repeated.  All definitions
are pure functional models over Lean core (`Init`) only; runtime FFI, mutable
aliasing, floating-point IEEE details, UTF-8 tables and panics are abstracted
and listed as gaps in `formal/ProofLedgerCompatGoMoreD.md`.
-/

namespace XDesign.Stdlib.CompatGoMoreD

/-- Convert a Lean string literal to a list of code points. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

namespace GoSort

/-! ### Structural list update primitives -/

def getAt {α : Type} (d : α) : List α → Nat → α
  | [], _ => d
  | a :: _, 0 => a
  | _ :: xs, i + 1 => getAt d xs i

def setAt {α : Type} : List α → Nat → α → List α
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | x :: xs, i + 1, v => x :: setAt xs i v

theorem setAt_length {α : Type} (l : List α) (i : Nat) (v : α) :
    (setAt l i v).length = l.length := by
  induction l generalizing i with
  | nil => cases i <;> rfl
  | cons _ xs ih =>
    cases i with
    | zero => rfl
    | succ i => simp [setAt, ih]

theorem get?_setAt_self {α : Type} (l : List α) (i : Nat) (v : α)
    (h : i < l.length) :
    (setAt l i v)[i]? = some v := by
  induction l generalizing i with
  | nil => simp at h
  | cons x xs ih =>
    cases i with
    | zero => rfl
    | succ i =>
      simp only [setAt, List.getElem?_cons_succ]
      exact ih i (by simp at h; omega)

theorem get?_setAt_ne {α : Type} (l : List α) (i j : Nat) (v : α)
    (hij : j ≠ i) :
    (setAt l i v)[j]? = l[j]? := by
  induction l generalizing i j with
  | nil => cases j <;> rfl
  | cons x xs ih =>
    cases j with
    | zero =>
      cases i with
      | zero => exact absurd rfl hij
      | succ _ => rfl
    | succ j =>
      cases i with
      | zero => rfl
      | succ i =>
        simp only [setAt, List.getElem?_cons_succ]
        exact ih i j (by omega)

/-- Bounds-bearing in-place swap model: on in-range indices it swaps two
    elements; out-of-range indices return `none` (source panics). -/
def swapAt? {α : Type} (l : List α) (i j : Nat) : Option (List α) :=
  match l[i]?, l[j]? with
  | some a, some b => some (setAt (setAt l i b) j a)
  | _, _ => none

theorem swapAt?_spec {α : Type} (l : List α) (i j : Nat) (l' : List α)
    (h : swapAt? l i j = some l') :
    l'.length = l.length ∧ l'[i]? = l[j]? ∧ l'[j]? = l[i]? ∧
    swapAt? l' i j = some l := by
  have get?_some_lt : ∀ (bs : List α) (k : Nat) (a : α),
      bs[k]? = some a → k < bs.length := by
    intro bs k a hk
    rw [List.getElem?_eq_some_iff] at hk
    rcases hk with ⟨hk, _⟩
    exact hk
  unfold swapAt? at h
  cases hi : l[i]? with
  | none => rw [hi] at h; simp at h
  | some a =>
    cases hj : l[j]? with
    | none => rw [hi, hj] at h; simp at h
    | some b =>
      rw [hi, hj] at h
      simp only [Option.some.injEq] at h
      subst h
      have hilt : i < l.length := get?_some_lt l i a hi
      have hjlt : j < l.length := get?_some_lt l j b hj
      have hlen_set : (setAt (setAt l i b) j a).length = l.length := by
        rw [setAt_length, setAt_length]
      have hread_i : (setAt (setAt l i b) j a)[i]? = some b := by
        by_cases hij : i = j
        · subst j
          have hab : a = b := by
            rw [hi] at hj
            exact Option.some.inj hj
          rw [get?_setAt_self _ i a (by simp only [setAt_length]; exact hilt), hab]
        · rw [get?_setAt_ne _ j i a (by omega)]
          rw [get?_setAt_self _ i b hilt]
      have hread_j : (setAt (setAt l i b) j a)[j]? = some a := by
        rw [get?_setAt_self _ j a (by simp only [setAt_length]; exact hjlt)]
      refine ⟨hlen_set, hread_i, hread_j, ?_⟩
      unfold swapAt?
      rw [hread_i, hread_j]
      simp only [Option.some.injEq]
      apply List.ext_getElem?
      intro k
      by_cases hki : k = i
      · subst k
        by_cases hij : i = j
        · subst j
          have hba : b = a := by
            rw [hi] at hj
            exact (Option.some.inj hj).symm
          rw [hba]
          rw [get?_setAt_self _ i a (by simp only [setAt_length]; exact hilt)]
          exact hi.symm
        · rw [get?_setAt_ne _ j i b (by omega)]
          rw [get?_setAt_self _ i a (by simp only [setAt_length]; exact hilt)]
          exact hi.symm
      · by_cases hkj : k = j
        · subst k
          rw [get?_setAt_self _ j b (by simp only [setAt_length]; exact hjlt)]
          exact hj.symm
        · rw [get?_setAt_ne _ j k b (by omega)]
          rw [get?_setAt_ne _ i k a (by omega)]
          rw [get?_setAt_ne _ j k a (by omega)]
          rw [get?_setAt_ne _ i k b (by omega)]

/-! ### Slice wrappers and the `Sort` interface -/

def ltAt {α : Type} (lt : α → α → Bool) (l : List α) (i j : Nat) : Bool :=
  match l[i]?, l[j]? with
  | some a, some b => lt a b
  | _, _ => false

def swapOrSelf {α : Type} (l : List α) (i j : Nat) : List α :=
  match swapAt? l i j with
  | some l' => l'
  | none => l

structure SliceInterface (α : Type) where
  len : Nat
  less : Nat → Nat → Bool
  swap : List α → Nat → Nat → List α

def sliceInterface {α : Type} (lt : α → α → Bool) (l : List α) :
    SliceInterface α :=
  { len := l.length
  , less := ltAt lt l
  , swap := fun l' i j => swapOrSelf l' i j }

def reverseInterface {α : Type} (i : SliceInterface α) : SliceInterface α :=
  { len := i.len
  , less := fun a b => i.less b a
  , swap := i.swap }

def lexLt : List Nat → List Nat → Bool
  | [], [] => false
  | [], _ :: _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs =>
      if a < b then true else if b < a then false else lexLt as bs

structure IntSliceM where
  items : List Int

structure StringSliceM where
  items : List (List Nat)

def intSliceInterface (s : IntSliceM) : SliceInterface Int :=
  sliceInterface (fun a b => decide (a < b)) s.items

def stringSliceInterface (s : StringSliceM) : SliceInterface (List Nat) :=
  sliceInterface lexLt s.items

theorem sliceInterface_contract {α : Type} (lt : α → α → Bool) (l : List α)
    (i j : Nat) (hi : i < l.length) (hj : j < l.length) :
    (sliceInterface lt l).len = l.length ∧
    (sliceInterface lt l).less i j = lt l[i] l[j] ∧
    (intSliceInterface { items := [3, 1, 2] }).len = 3 ∧
    (intSliceInterface { items := [3, 1, 2] }).less 1 2 = true ∧
    (intSliceInterface { items := [3, 1, 2] }).less 0 1 = false ∧
    (stringSliceInterface { items := [[97], [98]] }).less 0 1 = true ∧
    (stringSliceInterface { items := [[98], [97]] }).less 0 1 = false ∧
    (stringSliceInterface { items := [[97], [97, 98]] }).less 0 1 = true := by
  refine ⟨rfl, ?_, by decide, by decide, by decide, by decide, by decide, by decide⟩
  dsimp only [sliceInterface, ltAt]
  rw [List.getElem?_eq_getElem hi, List.getElem?_eq_getElem hj]

theorem reverseInterface_contract {α : Type} (iface : SliceInterface α) :
    (reverseInterface iface).len = iface.len ∧
    (∀ i j, (reverseInterface iface).less i j = iface.less j i) ∧
    (∀ l i j, (reverseInterface iface).swap l i j = iface.swap l i j) ∧
    (∀ i j, (reverseInterface (reverseInterface iface)).less i j =
      iface.less i j) ∧
    (reverseInterface (reverseInterface iface)).len = iface.len := by
  simp [reverseInterface]

/-! ### Heap `sift_down` step machine -/

def siftSwap {α : Type} (d : α) (l : List α) (r c : Nat) : List α :=
  setAt (setAt l r (getAt d l c)) c (getAt d l r)

def siftStep {α : Type} (d : α) (lt : α → α → Bool) (high r : Nat)
    (l : List α) : Nat × List α :=
  let child := 2 * r + 1
  if high ≤ child then (r, l)
  else
    let c :=
      if child + 1 < high then
        if ltAt lt l child (child + 1) then child + 1 else child
      else child
    if ltAt lt l r c then (c, siftSwap d l r c) else (r, l)

theorem siftStep_spec {α : Type} (d : α) (lt : α → α → Bool)
    (high r : Nat) (l : List α) (hr : r < high) :
    let st := siftStep d lt high r l
    st.1 < high ∧ st.2.length = l.length ∧
    ((st.1 = r ∧ st.2 = l) ∨ r < st.1) := by
  unfold siftStep
  by_cases hleaf : high ≤ 2 * r + 1
  · rw [ite_eq_left hleaf]
    exact ⟨hr, rfl, Or.inl ⟨rfl, rfl⟩⟩
  · rw [ite_eq_right hleaf]
    by_cases hmore : 2 * r + 1 + 1 < high
    · by_cases hless2 : ltAt lt l (2 * r + 1) (2 * r + 1 + 1) = true
      · have hc : (if 2 * r + 1 + 1 < high then
            (if ltAt lt l (2 * r + 1) (2 * r + 1 + 1) then 2 * r + 1 + 1 else 2 * r + 1)
            else 2 * r + 1) = 2 * r + 1 + 1 := by
          rw [ite_eq_left hmore, ite_eq_left hless2]
        rw [hc]
        by_cases hswap : ltAt lt l r (2 * r + 1 + 1) = true
        · rw [ite_eq_left hswap]
          refine ⟨by omega, ?_, Or.inr (by omega)⟩
          simp [siftSwap, setAt_length]
        · have hswapf : ltAt lt l r (2 * r + 1 + 1) = false := by
            cases hb : ltAt lt l r (2 * r + 1 + 1) <;> simp_all
          rw [ite_eq_right (by simp [hswapf])]
          exact ⟨hr, rfl, Or.inl ⟨rfl, rfl⟩⟩
      · have hlessf : ltAt lt l (2 * r + 1) (2 * r + 1 + 1) = false := by
          cases hb : ltAt lt l (2 * r + 1) (2 * r + 1 + 1) <;> simp_all
        have hc : (if 2 * r + 1 + 1 < high then
            (if ltAt lt l (2 * r + 1) (2 * r + 1 + 1) then 2 * r + 1 + 1 else 2 * r + 1)
            else 2 * r + 1) = 2 * r + 1 := by
          rw [ite_eq_left hmore, ite_eq_right (by simp [hlessf])]
        rw [hc]
        by_cases hswap : ltAt lt l r (2 * r + 1) = true
        · rw [ite_eq_left hswap]
          refine ⟨by omega, ?_, Or.inr (by omega)⟩
          simp [siftSwap, setAt_length]
        · have hswapf : ltAt lt l r (2 * r + 1) = false := by
            cases hb : ltAt lt l r (2 * r + 1) <;> simp_all
          rw [ite_eq_right (by simp [hswapf])]
          exact ⟨hr, rfl, Or.inl ⟨rfl, rfl⟩⟩
    · have hnotmore : ¬ (2 * r + 1 + 1 < high) := hmore
      have hc : (if 2 * r + 1 + 1 < high then
          (if ltAt lt l (2 * r + 1) (2 * r + 1 + 1) then 2 * r + 1 + 1 else 2 * r + 1)
          else 2 * r + 1) = 2 * r + 1 := by
        rw [ite_eq_right hnotmore]
      rw [hc]
      have hlehigh : 2 * r + 1 < high := by omega
      by_cases hswap : ltAt lt l r (2 * r + 1) = true
      · rw [ite_eq_left hswap]
        refine ⟨hlehigh, ?_, Or.inr (by omega)⟩
        simp [siftSwap, setAt_length]
      · have hswapf : ltAt lt l r (2 * r + 1) = false := by
          cases hb : ltAt lt l r (2 * r + 1) <;> simp_all
        rw [ite_eq_right (by simp [hswapf])]
        exact ⟨hr, rfl, Or.inl ⟨rfl, rfl⟩⟩

def siftDownAux {α : Type} (d : α) (lt : α → α → Bool) (high : Nat) :
    Nat → List α → Nat → List α
  | 0, l, _ => l
  | fuel + 1, l, r =>
      let st := siftStep d lt high r l
      if st.1 = r then st.2
      else siftDownAux d lt high fuel st.2 st.1

theorem siftDownAux_length {α : Type} (d : α) (lt : α → α → Bool)
    (high fuel r : Nat) (l : List α) (hr : r < high) :
    (siftDownAux d lt high fuel l r).length = l.length := by
  induction fuel generalizing r l with
  | zero => rfl
  | succ fuel ih =>
    let st := siftStep d lt high r l
    have hst := siftStep_spec d lt high r l hr
    have hst1 : st.1 < high := hst.1
    have hstlen : st.2.length = l.length := hst.2.1
    have hadv : st.1 = r ∨ r < st.1 := by
      rcases hst.2.2 with h | h
      · exact Or.inl h.1
      · exact Or.inr h
    change (if st.1 = r then st.2 else siftDownAux d lt high fuel st.2 st.1).length =
      l.length
    by_cases heq : st.1 = r
    · rw [ite_eq_left heq]
      exact hstlen
    · rw [ite_eq_right (by simp [heq])]
      have hlt : r < st.1 := by
        rcases hadv with h | h
        · exact absurd h heq
        · exact h
      rw [ih st.1 st.2 hst1]
      exact hstlen

/-! ### Stable insertion sort over `(key, tag)` records -/

def keyIs (k : Nat) (q : Nat × Nat) : Bool := decide (q.1 = k)

def insertStable (p : Nat × Nat) : List (Nat × Nat) → List (Nat × Nat)
  | [] => [p]
  | y :: ys =>
      if p.1 < y.1 then p :: y :: ys else y :: insertStable p ys

def stableSortLoop (acc : List (Nat × Nat)) :
    List (Nat × Nat) → List (Nat × Nat)
  | [] => acc
  | p :: ps => stableSortLoop (insertStable p acc) ps

def stableSortModel (l : List (Nat × Nat)) : List (Nat × Nat) :=
  stableSortLoop [] l

def SortedKeys (l : List (Nat × Nat)) : Prop :=
  List.Pairwise (fun a b => a.1 ≤ b.1) l

theorem insertStable_sorted (p : Nat × Nat) (l : List (Nat × Nat))
    (hs : SortedKeys l) : SortedKeys (insertStable p l) := by
  have mem_insert : ∀ (xs : List (Nat × Nat)) (q : Nat × Nat),
      q ∈ insertStable p xs → q = p ∨ q ∈ xs := by
    intro xs
    induction xs with
    | nil =>
      intro q hq
      simp [insertStable] at hq
      exact Or.inl hq
    | cons w ws ihw =>
      intro q hq
      by_cases hlt' : p.1 < w.1
      · rw [insertStable, ite_eq_left hlt'] at hq
        simp only [List.mem_cons] at hq
        rcases hq with rfl | rfl | hq
        · exact Or.inl rfl
        · exact Or.inr (by simp)
        · exact Or.inr (by simp [hq])
      · rw [insertStable, ite_eq_right hlt'] at hq
        simp only [List.mem_cons] at hq
        rcases hq with rfl | hq
        · exact Or.inr (by simp)
        · rcases ihw q hq with rfl | hq'
          · exact Or.inl rfl
          · exact Or.inr (by simp [hq'])
  induction l with
  | nil => simp [insertStable, SortedKeys]
  | cons y ys ih =>
    have hparts := List.pairwise_cons.mp hs
    rcases hparts with ⟨hhead, hys⟩
    by_cases hlt : p.1 < y.1
    · rw [insertStable, ite_eq_left hlt]
      apply List.pairwise_cons.mpr
      refine ⟨?_, hs⟩
      intro a' ha'
      rw [List.mem_cons] at ha'
      rcases ha' with rfl | ha'
      · omega
      · have hle := hhead a' ha'
        omega
    · rw [insertStable, ite_eq_right hlt]
      apply List.pairwise_cons.mpr
      refine ⟨?_, ih hys⟩
      intro a' ha'
      rcases mem_insert ys a' ha' with rfl | ha'
      · omega
      · exact hhead a' ha'

theorem insertStable_filter_spec (p : Nat × Nat)
    (l : List (Nat × Nat)) (k : Nat) (hs : SortedKeys l) :
    (k = p.1 →
      List.filter (keyIs k) (insertStable p l) =
        List.filter (keyIs k) l ++ [p]) ∧
    (k ≠ p.1 →
      List.filter (keyIs k) (insertStable p l) =
        List.filter (keyIs k) l) := by
  induction l with
  | nil =>
    constructor
    · intro hk
      subst hk
      simp [insertStable, keyIs]
    · intro hk
      have hne : ¬ (p.1 = k) := by omega
      simp [insertStable, keyIs, hne]
  | cons y ys ih =>
    have hparts := List.pairwise_cons.mp hs
    rcases hparts with ⟨hhead, hys⟩
    constructor
    · intro hk
      subst hk
      by_cases hlt : p.1 < y.1
      · rw [insertStable, ite_eq_left hlt]
        have hnil : List.filter (keyIs p.1) (y :: ys) = [] := by
          rw [List.filter_eq_nil_iff]
          intro q hq
          rw [List.mem_cons] at hq
          rcases hq with rfl | hq
          · have hne : ¬ (q.1 = p.1) := by omega
            simp [keyIs, hne]
          · have hle := hhead q hq
            have hne : ¬ (q.1 = p.1) := by omega
            simp [keyIs, hne]
        rw [List.filter_cons, ite_eq_left (by simp [keyIs]), hnil]
        simp
      · rw [insertStable, ite_eq_right hlt]
        rw [List.filter_cons]
        have ihp := (ih hys).1 rfl
        by_cases hy : keyIs p.1 y = true
        · rw [ite_eq_left hy, ihp, List.filter_cons, ite_eq_left hy]
          simp
        · have hyf : keyIs p.1 y = false := by
            cases hb : keyIs p.1 y <;> simp_all
          rw [ite_eq_right (by simp [hyf]), ihp]
          rw [List.filter_cons, ite_eq_right (by simp [hyf])]
    · intro hk
      have hne : ¬ (p.1 = k) := by omega
      by_cases hlt : p.1 < y.1
      · rw [insertStable, ite_eq_left hlt]
        have hpk : keyIs k p = false := by simp [keyIs, Ne.symm hk]
        rw [List.filter_cons, ite_eq_right (by simp [hpk])]
      · rw [insertStable, ite_eq_right hlt]
        rw [List.filter_cons]
        have ihne := (ih hys).2 hk
        by_cases hy : keyIs k y = true
        · rw [ite_eq_left hy, ihne, List.filter_cons, ite_eq_left hy]
        · have hyf : keyIs k y = false := by
            cases hb : keyIs k y <;> simp_all
          rw [ite_eq_right (by simp [hyf]), ihne]
          rw [List.filter_cons, ite_eq_right (by simp [hyf])]

theorem stableSort_filter (l : List (Nat × Nat)) (k : Nat) :
    List.filter (keyIs k) (stableSortModel l) =
      List.filter (keyIs k) l := by
  have loop_inv : ∀ (acc rest : List (Nat × Nat)), SortedKeys acc →
      List.filter (keyIs k) (stableSortLoop acc rest) =
        List.filter (keyIs k) acc ++ List.filter (keyIs k) rest := by
    intro acc rest
    induction rest generalizing acc with
    | nil =>
      intro _
      simp [stableSortLoop]
    | cons p ps ih =>
      intro hs
      rw [stableSortLoop]
      rw [ih (insertStable p acc) (insertStable_sorted p acc hs)]
      by_cases hk : k = p.1
      · have hins := (insertStable_filter_spec p acc k hs).1 hk
        rw [hins]
        have hcons : List.filter (keyIs k) (p :: ps) =
            [p] ++ List.filter (keyIs k) ps := by
          have hkp : keyIs k p = true := by
            unfold keyIs
            simp [hk]
          rw [List.filter_cons, ite_eq_left hkp]
          simp
        rw [hcons, List.append_assoc]
      · have hins := (insertStable_filter_spec p acc k hs).2 hk
        rw [hins]
        have hcons : List.filter (keyIs k) (p :: ps) =
            List.filter (keyIs k) ps := by
          have hkp : keyIs k p = false := by
            unfold keyIs
            simp [Ne.symm hk]
          rw [List.filter_cons, ite_eq_right (by simp [hkp])]
        rw [hcons]
  have h := loop_inv [] l (by simp [SortedKeys])
  simpa [stableSortModel] using h

theorem stableSort_sorted (l : List (Nat × Nat)) :
    SortedKeys (stableSortModel l) := by
  have loop_sorted : ∀ (acc rest : List (Nat × Nat)),
      SortedKeys acc → SortedKeys (stableSortLoop acc rest) := by
    intro acc rest
    induction rest generalizing acc with
    | nil => intro hs; exact hs
    | cons p ps ih =>
      intro hs
      exact ih (insertStable p acc) (insertStable_sorted p acc hs)
  exact loop_sorted [] l (by simp [SortedKeys])

end GoSort

namespace GoLog

/-- Log flag bits from `golog.x`. -/
def hasFlag (flags bit : Nat) : Bool := decide ((flags &&& bit) ≠ 0)

structure TimeParts where
  year : Nat
  month : Nat
  day : Nat
  hour : Nat
  minute : Nat
  second : Nat
  nanos : Nat

/-- Zero-padded decimal digits (`strings_pad_left(…, "0")` model). -/
def padNum (v width : Nat) : List Nat :=
  let ds := (Nat.toDigits 10 v).map Char.toNat
  List.replicate (width - ds.length) 48 ++ ds

def pickTimeParts (flags : Nat) (utc loc : TimeParts) : TimeParts :=
  if hasFlag flags 32 then utc else loc

def datePart (t : TimeParts) : List Nat :=
  padNum t.year 4 ++ [47] ++ padNum t.month 2 ++ [47] ++ padNum t.day 2 ++ [32]

def timePart (flags : Nat) (t : TimeParts) : List Nat :=
  padNum t.hour 2 ++ [58] ++ padNum t.minute 2 ++ [58] ++ padNum t.second 2 ++
    (if hasFlag flags 4 then [46] ++ padNum (t.nanos / 1000) 6 else []) ++ [32]

def headerModel (flags : Nat) (utc loc : TimeParts) : List Nat :=
  let needDate := hasFlag flags 1
  let needTime := hasFlag flags 2 || hasFlag flags 4
  if !needDate && !needTime then []
  else
    let t := pickTimeParts flags utc loc
    (if needDate then datePart t else []) ++
      (if needTime then timePart flags t else [])

theorem header_structure (flags : Nat) (utc loc : TimeParts) :
    (hasFlag flags 1 = false → hasFlag flags 2 = false →
      hasFlag flags 4 = false → headerModel flags utc loc = []) ∧
    (hasFlag flags 1 = true → hasFlag flags 2 = false →
      hasFlag flags 4 = false →
      headerModel flags utc loc = datePart (pickTimeParts flags utc loc)) ∧
    (hasFlag flags 1 = false → hasFlag flags 2 = true →
      hasFlag flags 4 = false →
      headerModel flags utc loc = timePart flags (pickTimeParts flags utc loc)) ∧
    (hasFlag flags 1 = false → hasFlag flags 2 = false →
      hasFlag flags 4 = true →
      headerModel flags utc loc = timePart flags (pickTimeParts flags utc loc)) ∧
    (hasFlag flags 1 = true → hasFlag flags 2 = true →
      hasFlag flags 4 = false →
      headerModel flags utc loc =
        datePart (pickTimeParts flags utc loc) ++
          timePart flags (pickTimeParts flags utc loc)) ∧
    ((hasFlag flags 32 = true → pickTimeParts flags utc loc = utc) ∧
     (hasFlag flags 32 = false → pickTimeParts flags utc loc = loc)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h1 h2 h4
    simp [headerModel, h1, h2, h4]
  · intro h1 h2 h4
    simp [headerModel, h1, h2, h4]
  · intro h1 h2 h4
    simp [headerModel, h1, h2, h4]
  · intro h1 h2 h4
    simp [headerModel, h1, h2, h4]
  · intro h1 h2 h4
    simp [headerModel, h1, h2, h4]
  · constructor
    · intro h32
      simp [pickTimeParts, h32]
    · intro h32
      simp [pickTimeParts, h32]

def utcParts : TimeParts :=
  { year := 2024, month := 3, day := 5, hour := 7, minute := 8,
    second := 9, nanos := 123456789 }

def localParts : TimeParts :=
  { year := 1999, month := 12, day := 31, hour := 23, minute := 59,
    second := 58, nanos := 765432999 }

theorem header_examples :
    headerModel 0 utcParts localParts = [] ∧
    headerModel 1 utcParts localParts = strC "1999/12/31 " ∧
    headerModel 33 utcParts localParts = strC "2024/03/05 " ∧
    headerModel 3 utcParts localParts = strC "1999/12/31 23:59:58 " ∧
    headerModel 4 utcParts localParts = strC "23:59:58.765432 " := by
  decide

structure Logger where
  handle : Int
  pfx : List Nat
  flags : Nat

def defaultLogger : Logger := { handle := 3, pfx := [], flags := 3 }

def newLogger (handle : Int) (pfx : List Nat) (flags : Nat) : Logger :=
  { handle := handle, pfx := pfx, flags := flags }

def loggerFlags (l : Logger) : Nat := l.flags
def loggerPrefix (l : Logger) : List Nat := l.pfx
def loggerWriter (l : Logger) : Int := l.handle

def setFlags (l : Logger) (flags : Nat) : Logger := { l with flags := flags }
def setPrefix (l : Logger) (pfx : List Nat) : Logger := { l with pfx := pfx }
def setOutput (l : Logger) (handle : Int) : Logger := { l with handle := handle }

theorem logger_accessor_contract (h : Int) (p : List Nat) (f : Nat)
    (l : Logger) :
    (newLogger h p f).handle = h ∧ (newLogger h p f).pfx = p ∧
    (newLogger h p f).flags = f ∧
    loggerFlags (setFlags l f) = f ∧ loggerPrefix (setPrefix l p) = p ∧
    loggerWriter (setOutput l h) = h ∧
    (setFlags l f).pfx = l.pfx ∧ (setFlags l f).handle = l.handle ∧
    (setPrefix l p).flags = l.flags ∧ (setPrefix l p).handle = l.handle ∧
    (setOutput l h).flags = l.flags ∧ (setOutput l h).pfx = l.pfx ∧
    defaultLogger.handle = 3 ∧ defaultLogger.pfx = [] ∧
    defaultLogger.flags = 3 := by
  simp [newLogger, loggerFlags, loggerPrefix, loggerWriter, setFlags, setPrefix,
    setOutput, defaultLogger]

def newlineSuffix (message : List Nat) : List Nat :=
  match message.getLast? with
  | none => [10]
  | some c => if c = 10 then [] else [10]

def formatLineLead (flags : Nat) (pfx : List Nat) (utc loc : TimeParts) :
    List Nat :=
  let prefixAfter := hasFlag flags 64
  let hdr := headerModel flags utc loc
  let pre := if !prefixAfter && !pfx.isEmpty then pfx else []
  let post := if prefixAfter && !pfx.isEmpty then pfx else []
  pre ++ hdr ++ post

def formatLineModel (flags : Nat) (pfx : List Nat)
    (utc loc : TimeParts) (message : List Nat) : List Nat :=
  (formatLineLead flags pfx utc loc ++ message) ++ newlineSuffix message

theorem formatLine_prefix_placement (flags : Nat) (pfx : List Nat)
    (utc loc : TimeParts) (message : List Nat) :
    (hasFlag flags 64 = false → pfx.isEmpty = false →
      formatLineModel flags pfx utc loc message =
        (pfx ++ headerModel flags utc loc ++ message) ++
          newlineSuffix message) ∧
    (hasFlag flags 64 = true → pfx.isEmpty = false →
      formatLineModel flags pfx utc loc message =
        (headerModel flags utc loc ++ pfx ++ message) ++
          newlineSuffix message) ∧
    (pfx = [] →
      formatLineModel flags pfx utc loc message =
        (headerModel flags utc loc ++ message) ++ newlineSuffix message) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hf hp
    simp [formatLineModel, formatLineLead, hf, hp]
  · intro hf hp
    simp [formatLineModel, formatLineLead, hf, hp]
  · intro h
    subst h
    simp [formatLineModel, formatLineLead, List.isEmpty]

theorem formatLine_newline_contract (flags : Nat) (pfx : List Nat)
    (utc loc : TimeParts) (message : List Nat) :
    (formatLineModel flags pfx utc loc message).getLast? = some 10 ∧
    (message.getLast? = some 10 →
      formatLineModel flags pfx utc loc message =
        formatLineLead flags pfx utc loc ++ message) := by
  constructor
  · unfold formatLineModel
    cases hl : message.getLast? with
    | none =>
      have hsuf : newlineSuffix message = [10] := by
        unfold newlineSuffix
        rw [hl]
      rw [hsuf]
      simp [List.getLast?_append]
    | some c =>
      by_cases hc : c = 10
      · subst hc
        have hsuf : newlineSuffix message = [] := by
          unfold newlineSuffix
          rw [hl]
          simp
        rw [hsuf, List.append_nil]
        simp [List.getLast?_append, hl]
      · have hic : ¬ (c = 10) := hc
        have hsuf : newlineSuffix message = [10] := by
          unfold newlineSuffix
          rw [hl]
          simp [hic]
        rw [hsuf]
        simp [List.getLast?_append]
  · intro hlast
    simp [formatLineModel, newlineSuffix, hlast]

theorem formatLine_order_example :
    formatLineModel 1 (strC "M:") utcParts localParts (strC "hi") =
      strC "M:1999/12/31 hi\n" ∧
    formatLineModel 65 (strC "M:") utcParts localParts (strC "hi") =
      strC "1999/12/31 M:hi\n" := by
  decide

inductive LogFlow where
  | normal
  | fatal (code : Nat)
  | panic (message : List Nat)

structure LogEffect where
  line : List Nat
  writeOk : Bool
  flow : LogFlow

def emitEffect (write : List Nat → Bool) (flags : Nat) (pfx : List Nat)
    (utc loc : TimeParts) (message : List Nat) (flow : LogFlow) : LogEffect :=
  let line := formatLineModel flags pfx utc loc message
  { line := line, writeOk := write line, flow := flow }

theorem fatal_panic_effect_contract (write : List Nat → Bool) (flags : Nat)
    (pfx : List Nat) (utc loc : TimeParts) (message : List Nat) :
    (emitEffect write flags pfx utc loc message (.fatal 1)).flow = .fatal 1 ∧
    (emitEffect write flags pfx utc loc message (.fatal 1)).line =
      formatLineModel flags pfx utc loc message ∧
    (emitEffect write flags pfx utc loc message (.panic message)).flow =
      .panic message ∧
    (emitEffect write flags pfx utc loc message (.panic message)).writeOk =
      write (formatLineModel flags pfx utc loc message) := by
  simp [emitEffect]

end GoLog

namespace GoBytesX

structure BBuffer where
  data : List Nat
  off : Nat
  capacity : Nat
  lastOp : Nat
  lastRuneSize : Nat

def ensureCapModel (cap needed : Nat) : Nat := Nat.max cap needed

def ensureB (b : BBuffer) (needed : Nat) : BBuffer :=
  { b with capacity := ensureCapModel b.capacity needed }

def newBuffer (data : List Nat) : BBuffer :=
  { data := data, off := 0, capacity := data.length, lastOp := 0, lastRuneSize := 0 }

def newBufferString (enc : List Nat → List Nat) (s : List Nat) : BBuffer :=
  newBuffer (enc s)

theorem newBuffer_contract (data s : List Nat) (enc : List Nat → List Nat) :
    (newBuffer data).data = data ∧ (newBuffer data).off = 0 ∧
    (newBuffer data).capacity = data.length ∧ (newBuffer data).lastOp = 0 ∧
    (newBuffer data).lastRuneSize = 0 ∧
    (newBufferString enc s).data = enc s ∧ (newBufferString enc s).off = 0 ∧
    (newBufferString enc s).capacity = (enc s).length ∧
    (newBufferString enc s).lastOp = 0 ∧
    (newBufferString enc s).lastRuneSize = 0 := by
  simp [newBuffer, newBufferString]

def writeStringModel (enc : List Nat → List Nat) (b : BBuffer)
    (s : List Nat) : Nat × BBuffer :=
  let encoded := enc s
  let n := encoded.length
  let b1 := ensureB b (b.data.length + n)
  (n, { b1 with data := b1.data ++ encoded, lastOp := 0 })

theorem writeString_contract (enc : List Nat → List Nat) (b : BBuffer)
    (s : List Nat) :
    let res := writeStringModel enc b s
    res.1 = (enc s).length ∧ res.2.data = b.data ++ enc s ∧
    res.2.capacity = Nat.max b.capacity (b.data.length + (enc s).length) ∧
    b.data.length + (enc s).length ≤ res.2.capacity ∧
    res.2.off = b.off ∧ res.2.lastOp = 0 ∧
    res.2.lastRuneSize = b.lastRuneSize ∧
    res.2.data.length = b.data.length + (enc s).length := by
  unfold writeStringModel ensureB ensureCapModel
  dsimp only
  refine ⟨rfl, rfl, rfl, ?_, rfl, rfl, rfl, ?_⟩
  · exact Nat.le_max_right _ _
  · simp [List.length_append]

def writeRuneModel (encRune : Nat → List Nat) (width : Nat → Nat)
    (b : BBuffer) (r : Nat) : Nat × BBuffer :=
  let encoded := encRune r
  let b1 := ensureB b (b.data.length + 4)
  (width r, { b1 with data := b1.data ++ encoded, lastOp := 0 })

theorem writeRune_contract (encRune : Nat → List Nat) (width : Nat → Nat)
    (hwidth : ∀ r, (encRune r).length = width r) (b : BBuffer) (r : Nat) :
    let res := writeRuneModel encRune width b r
    res.1 = width r ∧ res.2.data = b.data ++ encRune r ∧
    res.2.capacity = Nat.max b.capacity (b.data.length + 4) ∧
    b.data.length + 4 ≤ res.2.capacity ∧
    res.2.off = b.off ∧ res.2.lastOp = 0 ∧
    res.2.lastRuneSize = b.lastRuneSize ∧
    res.2.data.length = b.data.length + width r := by
  unfold writeRuneModel ensureB ensureCapModel
  dsimp only
  refine ⟨rfl, rfl, rfl, ?_, rfl, rfl, rfl, ?_⟩
  · exact Nat.le_max_right _ _
  · rw [List.length_append, hwidth r]

def readRuneModel (dec : List Nat → Nat × Nat) (b : BBuffer) :
    Option Nat × BBuffer :=
  if b.off ≥ b.data.length then (none, b)
  else
    let res := dec (b.data.drop b.off)
    if res.2 = 0 then (none, b)
    else
      (some res.1, { b with off := b.off + res.2, lastOp := 2, lastRuneSize := res.2 })

theorem readRune_contract (dec : List Nat → Nat × Nat) (b : BBuffer) :
    (b.data.length ≤ b.off → readRuneModel dec b = (none, b)) ∧
    (b.off < b.data.length → (dec (b.data.drop b.off)).2 = 0 →
      readRuneModel dec b = (none, b)) ∧
    (∀ (r size : Nat), b.off < b.data.length →
      dec (b.data.drop b.off) = (r, size) → size ≠ 0 →
      readRuneModel dec b =
          (some r, { b with off := b.off + size, lastOp := 2, lastRuneSize := size }) ∧
        (size ≤ b.data.length - b.off →
          (readRuneModel dec b).2.off ≤ b.data.length)) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hge
    unfold readRuneModel
    rw [ite_eq_left hge]
  · intro hlt hsize
    unfold readRuneModel
    have hnot : ¬ b.off ≥ b.data.length := by omega
    rw [ite_eq_right hnot]
    dsimp only
    rw [hsize]
    simp
  · intro r size hlt hdec hsize
    unfold readRuneModel
    have hnot : ¬ b.off ≥ b.data.length := by omega
    rw [ite_eq_right hnot]
    dsimp only
    rw [hdec]
    have hsz : ¬ (size = 0) := hsize
    rw [ite_eq_right hsz]
    constructor
    · rfl
    · intro hbound
      simp only
      omega

def scanDelim (data : List Nat) (delim : Nat) : Nat → Nat → Nat
  | 0, i => i
  | fuel + 1, i =>
      match data[i]? with
      | none => i
      | some c =>
          if c = delim then i + 1 else scanDelim data delim fuel (i + 1)

def readUntilEnd (b : BBuffer) (delim : Nat) : Nat :=
  scanDelim b.data delim b.data.length b.off

def bufferReadBytesModel (b : BBuffer) (delim : Nat) : List Nat × BBuffer :=
  let e := readUntilEnd b delim
  ((b.data.drop b.off).take (e - b.off),
    { b with off := e, lastOp := 1, lastRuneSize := 0 })

def readStringModel (dec : List Nat → Option (List Nat)) (b : BBuffer)
    (delim : Nat) : List Nat × BBuffer :=
  let rb := bufferReadBytesModel b delim
  match dec rb.1 with
  | some s => (s, rb.2)
  | none => ([], rb.2)

theorem readString_contract (dec : List Nat → Option (List Nat)) (b : BBuffer)
    (delim : Nat) :
    (∀ s : List Nat,
      dec (bufferReadBytesModel b delim).1 = some s →
      readStringModel dec b delim =
        (s, { b with off := readUntilEnd b delim, lastOp := 1, lastRuneSize := 0 })) ∧
    (dec (bufferReadBytesModel b delim).1 = none →
      readStringModel dec b delim =
        ([], { b with off := readUntilEnd b delim, lastOp := 1, lastRuneSize := 0 })) ∧
    (readStringModel dec b delim).2.lastOp = 1 ∧
    (readStringModel dec b delim).2.lastRuneSize = 0 := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro s hs
    unfold readStringModel
    dsimp only
    rw [hs]
    simp [bufferReadBytesModel, readUntilEnd]
  · intro hn
    unfold readStringModel
    dsimp only
    rw [hn]
    simp [bufferReadBytesModel, readUntilEnd]
  · unfold readStringModel
    dsimp only
    cases dec (bufferReadBytesModel b delim).1 <;> rfl
  · unfold readStringModel
    dsimp only
    cases dec (bufferReadBytesModel b delim).1 <;> rfl

def bufferUnreadSlice (b : BBuffer) : List Nat :=
  (b.data.drop b.off).take (b.data.length - b.off)

def bufferStringModel (dec : List Nat → Option (List Nat))
    (b : BBuffer) : List Nat :=
  match dec (bufferUnreadSlice b) with
  | some s => s
  | none => []

theorem bufferString_spec (dec : List Nat → Option (List Nat))
    (b : BBuffer) (s : List Nat) :
    (dec (bufferUnreadSlice b) = some s → bufferStringModel dec b = s) ∧
    (dec (bufferUnreadSlice b) = none → bufferStringModel dec b = []) := by
  constructor <;> intro h <;> simp [bufferStringModel, h]

def writeToModel (b : BBuffer) (dst : List Nat) :
    Nat × List Nat × BBuffer :=
  let unread := b.data.drop b.off
  let b' := { b with data := [], off := 0, lastOp := 0, lastRuneSize := 0 }
  (unread.length, dst ++ unread, b')

theorem writeTo_contract (b : BBuffer) (dst : List Nat) :
    writeToModel b dst =
      (b.data.length - b.off, dst ++ b.data.drop b.off,
        { b with data := [], off := 0, lastOp := 0, lastRuneSize := 0 }) ∧
    (writeToModel b dst).2.2.capacity = b.capacity ∧
    (writeToModel b dst).2.1 = dst ++ b.data.drop b.off := by
  unfold writeToModel
  dsimp only
  refine ⟨?_, rfl, rfl⟩
  simp [List.length_drop]

def specialCaseModel (map : List Nat → List Nat)
    (enc : List Nat → List Nat) (dec : List Nat → Option (List Nat))
    (data : List Nat) : List Nat :=
  match dec data with
  | some s => enc (map s)
  | none => data

def toLowerSpecialModel (lower : List Nat → List Nat)
    (enc : List Nat → List Nat) (dec : List Nat → Option (List Nat))
    (data : List Nat) : List Nat :=
  specialCaseModel lower enc dec data

def toUpperSpecialModel (upper : List Nat → List Nat)
    (enc : List Nat → List Nat) (dec : List Nat → Option (List Nat))
    (data : List Nat) : List Nat :=
  specialCaseModel upper enc dec data

def toTitleSpecialModel (title : List Nat → List Nat)
    (enc : List Nat → List Nat) (dec : List Nat → Option (List Nat))
    (data : List Nat) : List Nat :=
  specialCaseModel title enc dec data

theorem specialCase_wrappers (lower upper title : List Nat → List Nat)
    (enc : List Nat → List Nat) (dec : List Nat → Option (List Nat))
    (data s : List Nat) :
    (dec data = some s →
      toLowerSpecialModel lower enc dec data = enc (lower s) ∧
      toUpperSpecialModel upper enc dec data = enc (upper s) ∧
      toTitleSpecialModel title enc dec data = enc (title s)) ∧
    (dec data = none →
      toLowerSpecialModel lower enc dec data = data ∧
      toUpperSpecialModel upper enc dec data = data ∧
      toTitleSpecialModel title enc dec data = data) := by
  constructor
  · intro h
    simp [toLowerSpecialModel, toUpperSpecialModel, toTitleSpecialModel,
      specialCaseModel, h]
  · intro h
    simp [toLowerSpecialModel, toUpperSpecialModel, toTitleSpecialModel,
      specialCaseModel, h]

end GoBytesX

namespace GoStrConv

inductive ConvResult (α : Type) where
  | ok (value : α)
  | error (message : List Nat)

structure ComplexVal where
  realPart : Int
  imagPart : Int
  deriving DecidableEq, Repr

def precDefault (prec : Int) : Nat :=
  if prec < 0 then 6 else prec.toNat

def formatFloatModel {α : Type} (sci : α → Nat → List Nat)
    (fixd : α → Nat → List Nat) (showF : α → List Nat)
    (upper : List Nat → List Nat)
    (f : α) (verb : List Nat) (prec : Int) : List Nat :=
  let c := match verb with
    | [] => 102
    | c :: _ => c
  if c = 101 ∨ c = 69 then
    let text := sci f (precDefault prec)
    if c = 69 then upper text else text
  else if c = 102 ∨ c = 70 then
    fixd f (precDefault prec)
  else if c = 103 ∨ c = 71 then
    let text := showF f
    if c = 71 then upper text else text
  else showF f

theorem formatFloat_dispatch {α : Type} (sci : α → Nat → List Nat)
    (fixd : α → Nat → List Nat) (showF : α → List Nat)
    (upper : List Nat → List Nat) (f : α) (prec : Int) :
    formatFloatModel sci fixd showF upper f [101] prec =
        sci f (precDefault prec) ∧
    formatFloatModel sci fixd showF upper f [69] prec =
        upper (sci f (precDefault prec)) ∧
    formatFloatModel sci fixd showF upper f [] prec =
        fixd f (precDefault prec) ∧
    formatFloatModel sci fixd showF upper f [102] prec =
        fixd f (precDefault prec) ∧
    formatFloatModel sci fixd showF upper f [70] prec =
        fixd f (precDefault prec) ∧
    formatFloatModel sci fixd showF upper f [103] prec = showF f ∧
    formatFloatModel sci fixd showF upper f [71] prec = upper (showF f) ∧
    formatFloatModel sci fixd showF upper f [120] prec = showF f ∧
    formatFloatModel sci fixd showF upper f [101, 88] prec =
        sci f (precDefault prec) ∧
    (prec < 0 → precDefault prec = 6) ∧
    (0 ≤ prec → precDefault prec = prec.toNat) := by
  simp [formatFloatModel, precDefault]
  constructor <;> intro h1 h2 <;> omega

def atoiModel (q : List Nat → List Nat)
    (parseF : List Nat → ConvResult Int) (s : List Nat) : ConvResult Int :=
  match parseF s with
  | .ok v => .ok v
  | .error msg =>
      .error (strC "strconv.Atoi: parsing " ++ q s ++ strC ": " ++ msg)

theorem atoi_spec (q : List Nat → List Nat)
    (parseF : List Nat → ConvResult Int) (s : List Nat) (v : Int)
    (msg : List Nat) :
    (parseF s = .ok v → atoiModel q parseF s = .ok v) ∧
    (parseF s = .error msg → atoiModel q parseF s =
      .error (strC "strconv.Atoi: parsing " ++ q s ++ strC ": " ++ msg)) := by
  constructor <;> intro h <;> simp [atoiModel, h]

def parseFloatModel (q : List Nat → List Nat)
    (parseF : List Nat → ConvResult Int) (s : List Nat) : ConvResult Int :=
  match parseF s with
  | .ok v => .ok v
  | .error msg =>
      .error (strC "strconv.ParseFloat: parsing " ++ q s ++ strC ": " ++ msg)

theorem parseFloat_spec (q : List Nat → List Nat)
    (parseF : List Nat → ConvResult Int) (s : List Nat) (v : Int)
    (msg : List Nat) :
    (parseF s = .ok v → parseFloatModel q parseF s = .ok v) ∧
    (parseF s = .error msg → parseFloatModel q parseF s =
      .error (strC "strconv.ParseFloat: parsing " ++ q s ++
        strC ": " ++ msg)) := by
  constructor <;> intro h <;> simp [parseFloatModel, h]

def unicodeGuard (pred : Nat → Bool) (r : Int) : Bool :=
  if r < 0 ∨ r > 1114111 then false else pred r.toNat

theorem unicodeGuard_spec (pred : Nat → Bool) (r : Int) :
    (r < 0 ∨ r > 1114111 → unicodeGuard pred r = false) ∧
    (0 ≤ r → r ≤ 1114111 → unicodeGuard pred r = pred r.toNat) := by
  constructor
  · intro h
    unfold unicodeGuard
    rw [ite_eq_left h]
  · intro h0 h1
    have hnot : ¬ (r < 0 ∨ r > 1114111) := by omega
    unfold unicodeGuard
    rw [ite_eq_right hnot]

def boolBytes (b : Bool) : List Nat :=
  if b then [116, 114, 117, 101] else [102, 97, 108, 115, 101]

def appendBoolModel (dst : List Nat) (b : Bool) : List Nat :=
  dst ++ boolBytes b

theorem appendBool_spec (dst : List Nat) (b : Bool) :
    appendBoolModel dst true = dst ++ [116, 114, 117, 101] ∧
    appendBoolModel dst false = dst ++ [102, 97, 108, 115, 101] ∧
    (appendBoolModel dst b).length = dst.length + (if b then 4 else 5) := by
  cases b <;> simp [appendBoolModel, boolBytes]

def quoteWrap (esc : List Nat → Nat → Bool → Bool → List Nat)
    (s : List Nat) (q : Nat) (ascii graphic : Bool) : List Nat :=
  q :: (esc s q ascii graphic ++ [q])

theorem quoteWrap_contract (esc : List Nat → Nat → Bool → Bool → List Nat)
    (s : List Nat) (q : Nat) (ascii graphic : Bool) :
    (∃ rest, quoteWrap esc s q ascii graphic = q :: rest) ∧
    (quoteWrap esc s q ascii graphic).length =
      (esc s q ascii graphic).length + 2 ∧
    (quoteWrap esc s q ascii graphic).getLast? = some q := by
  refine ⟨⟨esc s q ascii graphic ++ [q], rfl⟩, ?_, ?_⟩
  · simp [quoteWrap]
  · unfold quoteWrap
    have hq : (q :: (esc s q ascii graphic ++ [q])) =
        [q] ++ (esc s q ascii graphic ++ [q]) := rfl
    rw [hq, List.getLast?_append, List.getLast?_append]
    simp

def hexValN (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 97 + 10)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 65 + 10)
  else none

def parseHexN : Nat → List Nat → Option (Nat × List Nat)
  | 0, rest => some (0, rest)
  | n + 1, c :: cs =>
      match hexValN c with
      | some h =>
        match parseHexN n cs with
        | some (v, tail) => some (h * 16 ^ n + v, tail)
        | none => none
      | none => none
  | _ + 1, [] => none

theorem parseHexN_spec (n : Nat) (l : List Nat) (v : Nat) (tail : List Nat)
    (h : parseHexN n l = some (v, tail)) :
    tail = l.drop n ∧ v < 16 ^ n := by
  induction n generalizing l v tail with
  | zero =>
    simp [parseHexN] at h
    rcases h with ⟨rfl, rfl⟩
    exact ⟨rfl, by decide⟩
  | succ n ih =>
    cases l with
    | nil => simp [parseHexN] at h
    | cons c cs =>
      simp only [parseHexN] at h
      cases hv : hexValN c with
      | none => rw [hv] at h; simp at h
      | some hgt =>
        cases hp : parseHexN n cs with
        | none => rw [hv, hp] at h; simp at h
        | some pair =>
          rcases pair with ⟨v', tail'⟩
          rw [hv, hp] at h
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          rcases h with ⟨hvEq, htEq⟩
          have ihres := ih cs v' tail' hp
          have hgt_lt : hgt < 16 := by
            unfold hexValN at hv
            by_cases c1 : 48 ≤ c ∧ c ≤ 57
            · rw [ite_eq_left c1] at hv
              simp only [Option.some.injEq] at hv
              omega
            · rw [ite_eq_right c1] at hv
              by_cases c2 : 97 ≤ c ∧ c ≤ 102
              · rw [ite_eq_left c2] at hv
                simp only [Option.some.injEq] at hv
                omega
              · rw [ite_eq_right c2] at hv
                by_cases c3 : 65 ≤ c ∧ c ≤ 70
                · rw [ite_eq_left c3] at hv
                  simp only [Option.some.injEq] at hv
                  omega
                · rw [ite_eq_right c3] at hv
                  simp at hv
          constructor
          · rw [← htEq, ihres.1]
            rfl
          · rw [← hvEq]
            have hpow : 16 ^ (n + 1) = 16 ^ n * 16 := Nat.pow_succ 16 n
            have hsplit : hgt * 16 ^ n + v' < (hgt + 1) * 16 ^ n := by
              rw [Nat.add_mul, Nat.one_mul]
              exact Nat.add_lt_add_left ihres.2 (hgt * 16 ^ n)
            have hle : (hgt + 1) * 16 ^ n ≤ 16 * 16 ^ n :=
              Nat.mul_le_mul_right (16 ^ n) (by omega)
            calc hgt * 16 ^ n + v' < (hgt + 1) * 16 ^ n := hsplit
              _ ≤ 16 * 16 ^ n := hle
              _ = 16 ^ n * 16 := by rw [Nat.mul_comm]
              _ = 16 ^ (n + 1) := hpow.symm

inductive UErrKind where
  | emptyInput
  | invalidSyntax
  deriving DecidableEq, Repr

structure UnquoteRes where
  value : Nat
  multibyte : Bool
  tail : List Nat
  deriving DecidableEq, Repr

inductive UOutcome where
  | ok (res : UnquoteRes)
  | error (kind : UErrKind)
  deriving DecidableEq, Repr

def simpleEscape (c : Nat) : Option Nat :=
  match c with
  | 97 => some 7
  | 98 => some 8
  | 102 => some 12
  | 110 => some 10
  | 114 => some 13
  | 116 => some 9
  | 118 => some 11
  | 92 => some 92
  | 34 => some 34
  | 39 => some 39
  | _ => none

def unquoteEscape : List Nat → UOutcome
  | [] => .error .invalidSyntax
  | esc :: after =>
      match simpleEscape esc with
      | some v => .ok { value := v, multibyte := false, tail := after }
      | none =>
        if esc = 120 then
          match parseHexN 2 after with
          | some (v, tail) =>
              .ok { value := v, multibyte := false, tail := tail }
          | none => .error .invalidSyntax
        else if esc = 117 ∨ esc = 85 then
          let n := if esc = 85 then 8 else 4
          match parseHexN n after with
          | some (v, tail) =>
              .ok { value := v, multibyte := false, tail := tail }
          | none => .error .invalidSyntax
        else if 48 ≤ esc ∧ esc ≤ 55 then
          match after with
          | d2 :: d3 :: rest =>
              if 48 ≤ d2 ∧ d2 ≤ 55 ∧ 48 ≤ d3 ∧ d3 ≤ 55 then
                let v := (esc - 48) * 64 + (d2 - 48) * 8 + (d3 - 48)
                if v ≤ 255 then
                  .ok { value := v, multibyte := false, tail := rest }
                else .error .invalidSyntax
              else .error .invalidSyntax
          | _ => .error .invalidSyntax
        else .error .invalidSyntax

def unquoteCharAt0 : List Nat → UOutcome
  | [] => .error .emptyInput
  | c :: rest =>
      if c = 92 then unquoteEscape rest
      else .ok { value := c, multibyte := decide (c > 127), tail := rest }

theorem unquoteCharAt0_plain (c : Nat) (rest : List Nat) (hc : c ≠ 92) :
    unquoteCharAt0 (c :: rest) =
      .ok { value := c, multibyte := decide (c > 127), tail := rest } := by
  simp [unquoteCharAt0, hc]

theorem unquoteCharAt0_concrete :
    unquoteCharAt0 [] = .error .emptyInput ∧
    unquoteCharAt0 [92] = .error .invalidSyntax ∧
    unquoteCharAt0 [92, 97, 65] =
      .ok { value := 7, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 98, 65] =
      .ok { value := 8, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 102, 65] =
      .ok { value := 12, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 110, 65] =
      .ok { value := 10, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 114, 65] =
      .ok { value := 13, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 116, 65] =
      .ok { value := 9, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 118, 65] =
      .ok { value := 11, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 92, 65] =
      .ok { value := 92, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 34, 65] =
      .ok { value := 34, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 39, 65] =
      .ok { value := 39, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 113] = .error .invalidSyntax ∧
    unquoteCharAt0 [92, 120, 52, 49] =
      .ok { value := 65, multibyte := false, tail := [] } ∧
    unquoteCharAt0 [92, 120, 52] = .error .invalidSyntax ∧
    unquoteCharAt0 [92, 120, 71, 48] = .error .invalidSyntax ∧
    unquoteCharAt0 [92, 117, 48, 48, 52, 49] =
      .ok { value := 65, multibyte := false, tail := [] } ∧
    unquoteCharAt0 [92, 85, 48, 48, 48, 49, 70, 54, 48, 48] =
      .ok { value := 128512, multibyte := false, tail := [] } ∧
    unquoteCharAt0 [92, 51, 55, 55] =
      .ok { value := 255, multibyte := false, tail := [] } ∧
    unquoteCharAt0 [92, 51, 55, 55, 65] =
      .ok { value := 255, multibyte := false, tail := [65] } ∧
    unquoteCharAt0 [92, 52, 48, 48] = .error .invalidSyntax ∧
    unquoteCharAt0 [92, 51, 56, 56] = .error .invalidSyntax := by
  decide

theorem unquoteCharAt0_hex_unicode (esc : Nat) (after : List Nat)
    (v : Nat) (tail : List Nat)
    (hesc : esc = 120 ∨ esc = 117 ∨ esc = 85)
    (h : parseHexN (if esc = 85 then 8 else if esc = 117 then 4 else 2) after =
      some (v, tail)) :
    unquoteCharAt0 (92 :: esc :: after) =
      .ok { value := v, multibyte := false, tail := tail } := by
  rcases hesc with rfl | rfl | rfl
  · have h2 : parseHexN 2 after = some (v, tail) := by simpa using h
    simp [unquoteCharAt0, unquoteEscape, simpleEscape, h2]
  · have h2 : parseHexN 4 after = some (v, tail) := by simpa using h
    simp [unquoteCharAt0, unquoteEscape, simpleEscape, h2]
  · have h2 : parseHexN 8 after = some (v, tail) := by simpa using h
    simp [unquoteCharAt0, unquoteEscape, simpleEscape, h2]

def unquoteCharModel (quote : Nat) (s : List Nat) : UOutcome :=
  match unquoteCharAt0 s with
  | .ok r =>
      match r.tail with
      | [] => .ok r
      | c :: _ => if c = quote then .ok r else .error .invalidSyntax
  | .error e => .error e

theorem unquoteCharModel_spec (quote : Nat) (s : List Nat) :
    (∀ r : UnquoteRes, unquoteCharAt0 s = .ok r → r.tail = [] →
      unquoteCharModel quote s = .ok r) ∧
    (∀ (r : UnquoteRes) (c : Nat) (rest : List Nat),
      unquoteCharAt0 s = .ok r → r.tail = c :: rest → c = quote →
      unquoteCharModel quote s = .ok r) ∧
    (∀ (r : UnquoteRes) (c : Nat) (rest : List Nat),
      unquoteCharAt0 s = .ok r → r.tail = c :: rest → c ≠ quote →
      unquoteCharModel quote s = .error .invalidSyntax) ∧
    (∀ e : UErrKind, unquoteCharAt0 s = .error e →
      unquoteCharModel quote s = .error e) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro r hr ht
    unfold unquoteCharModel
    rw [hr]
    dsimp only
    rw [ht]
  · intro r c rest hr ht hc
    unfold unquoteCharModel
    rw [hr]
    dsimp only
    rw [ht]
    simp [hc]
  · intro r c rest hr ht hc
    unfold unquoteCharModel
    rw [hr]
    dsimp only
    rw [ht]
    simp [hc]
  · intro e he
    unfold unquoteCharModel
    rw [he]

inductive UResult where
  | ok (value : List Nat)
  | error (kind : UErrKind)
  deriving DecidableEq, Repr

def unquoteLoopF (acc : List Nat) : Nat → List Nat → UResult
  | _, [] => .ok acc
  | 0, _ :: _ => .error .invalidSyntax
  | fuel + 1, c :: rest =>
      if c = 92 then
        match unquoteCharAt0 (c :: rest) with
        | .ok r => unquoteLoopF (acc ++ [r.value]) fuel r.tail
        | .error e => .error e
      else unquoteLoopF (acc ++ [c]) fuel rest

def unquoteLoop (acc : List Nat) (input : List Nat) : UResult :=
  unquoteLoopF acc input.length input

def unquoteModel (s : List Nat) : UResult :=
  match s with
  | [] => .error .invalidSyntax
  | q :: rest =>
      match rest.getLast? with
      | none => .error .invalidSyntax
      | some last =>
          if last ≠ q then .error .invalidSyntax
          else if q = 96 then .ok rest.dropLast
          else if q = 34 ∨ q = 39 then unquoteLoop [] rest.dropLast
          else .error .invalidSyntax

theorem unquote_short_mismatch (q : Nat) :
    unquoteModel [] = .error .invalidSyntax ∧
    unquoteModel [q] = .error .invalidSyntax ∧
    (∀ (mid : List Nat) (last : Nat), last ≠ q →
      unquoteModel (q :: (mid ++ [last])) = .error .invalidSyntax) := by
  refine ⟨?_, ?_, ?_⟩
  · unfold unquoteModel
    rfl
  · unfold unquoteModel
    dsimp only
    simp
  · intro mid last hne
    unfold unquoteModel
    dsimp only
    have hlast : (mid ++ [last]).getLast? = some last := by
      simp [List.getLast?_append]
    rw [hlast]
    dsimp only
    rw [ite_eq_left hne]

theorem unquote_backtick_identity (mid : List Nat) :
    unquoteModel (96 :: (mid ++ [96])) = .ok mid := by
  unfold unquoteModel
  dsimp only
  have hlast : (mid ++ [96]).getLast? = some 96 := by
    simp [List.getLast?_append]
  rw [hlast]
  dsimp only
  rw [ite_eq_right (by decide : ¬ ((96 : Nat) ≠ 96))]
  rw [ite_eq_left (by decide : (96 : Nat) = 96)]
  rw [List.dropLast_concat]

theorem unquote_plain_roundtrip (inner : List Nat)
    (h : ∀ c ∈ inner, c ≠ 92) :
    (∀ acc : List Nat, unquoteLoop acc inner = .ok (acc ++ inner)) ∧
    unquoteModel (34 :: (inner ++ [34])) = .ok inner ∧
    unquoteModel (39 :: (inner ++ [39])) = .ok inner := by
  have loopF : ∀ (fuel : Nat) (acc l : List Nat), l.length ≤ fuel →
      (∀ c ∈ l, c ≠ 92) → unquoteLoopF acc fuel l = .ok (acc ++ l) := by
    intro fuel
    induction fuel with
    | zero =>
      intro acc l hlen hc
      cases l with
      | nil => simp [unquoteLoopF]
      | cons c rest => simp at hlen
    | succ fuel ih =>
      intro acc l hlen hc
      cases l with
      | nil => simp [unquoteLoopF]
      | cons c rest =>
        have hc92 : c ≠ 92 := hc c (by simp)
        have hrest : ∀ x ∈ rest, x ≠ 92 := by
          intro x hx
          exact hc x (by simp [hx])
        have hlen' : rest.length ≤ fuel := by simp at hlen; omega
        simp only [unquoteLoopF]
        rw [ite_eq_right hc92]
        rw [ih (acc ++ [c]) rest hlen' hrest]
        rw [List.append_assoc]
        rfl
  have loop : ∀ acc : List Nat,
      unquoteLoop acc inner = .ok (acc ++ inner) := by
    intro acc
    unfold unquoteLoop
    exact loopF inner.length acc inner (Nat.le_refl _) h
  refine ⟨loop, ?_, ?_⟩
  · unfold unquoteModel
    dsimp only
    have hlast : (inner ++ [34]).getLast? = some 34 := by
      simp [List.getLast?_append]
    rw [hlast]
    dsimp only
    rw [ite_eq_right (by decide : ¬ ((34 : Nat) ≠ 34))]
    rw [ite_eq_right (by decide : ¬ ((34 : Nat) = 96))]
    rw [ite_eq_left (by decide : (34 : Nat) = 34 ∨ (34 : Nat) = 39)]
    rw [List.dropLast_concat]
    simpa using loop []
  · unfold unquoteModel
    dsimp only
    have hlast : (inner ++ [39]).getLast? = some 39 := by
      simp [List.getLast?_append]
    rw [hlast]
    dsimp only
    rw [ite_eq_right (by decide : ¬ ((39 : Nat) ≠ 39))]
    rw [ite_eq_right (by decide : ¬ ((39 : Nat) = 96))]
    rw [ite_eq_left (by decide : (39 : Nat) = 34 ∨ (39 : Nat) = 39)]
    rw [List.dropLast_concat]
    simpa using loop []

/-! ### `gostrconv_parse_complex` / `gostrconv_format_complex` -/

def isWsC (c : Nat) : Bool :=
  decide (c = 32 ∨ c = 9 ∨ c = 13 ∨ c = 10)

def trimC (l : List Nat) : List Nat :=
  (l.dropWhile isWsC).reverse.dropWhile isWsC |>.reverse

def startsWithC (pre text : List Nat) : Bool :=
  decide (text.take pre.length = pre)

def endsWithC (suf text : List Nat) : Bool :=
  decide (text.drop (text.length - suf.length) = suf)

def stripParens (t : List Nat) : List Nat :=
  if startsWithC [40] t && endsWithC [41] t && decide (2 ≤ t.length) then
    (t.drop 1).take (t.length - 2)
  else t

def lastSignAux (prev i split : Nat) : List Nat → Nat
  | [] => split
  | c :: rest =>
      let split' :=
        if (c = 43 ∨ c = 45) ∧ prev ≠ 101 ∧ prev ≠ 69 then i else split
      lastSignAux c (i + 1) split' rest

def lastSign (body : List Nat) : Nat :=
  match body with
  | [] => 0
  | p :: rest => lastSignAux p 1 0 rest

def endsWithI (t : List Nat) : Bool :=
  decide (t.getLast? = some 105)

def parseRealOnly (parseF : List Nat → ConvResult Int) (t : List Nat) :
    ConvResult ComplexVal :=
  match parseF t with
  | .ok v => .ok { realPart := v, imagPart := 0 }
  | .error e => .error e

def parseComplexModel (parseF : List Nat → ConvResult Int)
    (q : List Nat → List Nat) (s : List Nat) : ConvResult ComplexVal :=
  let t0 := trimC s
  if t0 = [] then
    .error (strC "strconv.ParseComplex: parsing " ++ q s ++
      strC ": invalid syntax")
  else
    let t := stripParens t0
    if t = [105] ∨ t = [43, 105] then
      .ok { realPart := 0, imagPart := 1 }
    else if t = [45, 105] then
      .ok { realPart := 0, imagPart := -1 }
    else if endsWithI t then
      let body := t.dropLast
      let split := lastSign body
      let realText := if split = 0 then [48] else body.take split
      let imagText := if split = 0 then body else body.drop split
      match parseF realText with
      | .error e => .error e
      | .ok re =>
          match parseF imagText with
          | .error e => .error e
          | .ok im => .ok { realPart := re, imagPart := im }
    else parseRealOnly parseF t

theorem parseComplex_special_forms (parseF : List Nat → ConvResult Int)
    (q : List Nat → List Nat) (v : Int) (e : List Nat) :
    parseComplexModel parseF q [] =
        .error (strC "strconv.ParseComplex: parsing " ++ q [] ++
          strC ": invalid syntax") ∧
    parseComplexModel parseF q [105] =
        .ok { realPart := 0, imagPart := 1 } ∧
    parseComplexModel parseF q [43, 105] =
        .ok { realPart := 0, imagPart := 1 } ∧
    parseComplexModel parseF q [45, 105] =
        .ok { realPart := 0, imagPart := -1 } ∧
    (parseF [51] = .ok v →
      parseComplexModel parseF q [51] =
        .ok { realPart := v, imagPart := 0 }) ∧
    (parseF [51] = .error e →
      parseComplexModel parseF q [51] = .error e) := by
  have ht0 : trimC [] = [] := by decide
  have htI : trimC [105] = [105] := by decide
  have htPI : trimC [43, 105] = [43, 105] := by decide
  have htMI : trimC [45, 105] = [45, 105] := by decide
  have ht3 : trimC [51] = [51] := by decide
  have hsI : stripParens [105] = [105] := by decide
  have hsPI : stripParens [43, 105] = [43, 105] := by decide
  have hsMI : stripParens [45, 105] = [45, 105] := by decide
  have hs3 : stripParens [51] = [51] := by decide
  have he3 : endsWithI [51] = false := by decide
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [parseComplexModel, ht0]
  · simp [parseComplexModel, htI, hsI]
  · simp [parseComplexModel, htPI, hsPI]
  · simp [parseComplexModel, htMI, hsMI]
  · intro h
    simp [parseComplexModel, ht3, hs3, he3, parseRealOnly, h]
  · intro h
    simp [parseComplexModel, ht3, hs3, he3, parseRealOnly, h]

theorem parseComplex_split_behavior (parseF : List Nat → ConvResult Int)
    (q : List Nat → List Nat) :
    (parseF [49] = .ok 1 → parseF [43, 50] = .ok 2 →
      parseComplexModel parseF q [49, 43, 50, 105] =
        .ok { realPart := 1, imagPart := 2 }) ∧
    (parseF [49] = .ok 1 → parseF [45, 50] = .ok (-2) →
      parseComplexModel parseF q [49, 45, 50, 105] =
        .ok { realPart := 1, imagPart := -2 }) ∧
    (parseF [48] = .ok 0 → parseF [49, 101, 43, 50] = .ok 100 →
      parseComplexModel parseF q [49, 101, 43, 50, 105] =
        .ok { realPart := 0, imagPart := 100 }) ∧
    (parseF [48] = .ok 0 → parseF [50] = .ok 2 →
      parseComplexModel parseF q [50, 105] =
        .ok { realPart := 0, imagPart := 2 }) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h1 h2
    have ht : trimC [49, 43, 50, 105] = [49, 43, 50, 105] := by decide
    have hs : stripParens [49, 43, 50, 105] = [49, 43, 50, 105] := by decide
    have he : endsWithI [49, 43, 50, 105] = true := by decide
    have hb : ([49, 43, 50, 105] : List Nat).dropLast = [49, 43, 50] := by decide
    have hsp : lastSign [49, 43, 50] = 1 := by decide
    have htk : ([49, 43, 50] : List Nat).take 1 = [49] := by decide
    have hdr : ([49, 43, 50] : List Nat).drop 1 = [43, 50] := by decide
    simp [parseComplexModel, ht, hs, he, hb, hsp, htk, hdr, h1, h2]
  · intro h1 h2
    have ht : trimC [49, 45, 50, 105] = [49, 45, 50, 105] := by decide
    have hs : stripParens [49, 45, 50, 105] = [49, 45, 50, 105] := by decide
    have he : endsWithI [49, 45, 50, 105] = true := by decide
    have hb : ([49, 45, 50, 105] : List Nat).dropLast = [49, 45, 50] := by decide
    have hsp : lastSign [49, 45, 50] = 1 := by decide
    have htk : ([49, 45, 50] : List Nat).take 1 = [49] := by decide
    have hdr : ([49, 45, 50] : List Nat).drop 1 = [45, 50] := by decide
    simp [parseComplexModel, ht, hs, he, hb, hsp, htk, hdr, h1, h2]
  · intro h1 h2
    have ht : trimC [49, 101, 43, 50, 105] = [49, 101, 43, 50, 105] := by decide
    have hs : stripParens [49, 101, 43, 50, 105] =
        [49, 101, 43, 50, 105] := by decide
    have he : endsWithI [49, 101, 43, 50, 105] = true := by decide
    have hb : ([49, 101, 43, 50, 105] : List Nat).dropLast =
        [49, 101, 43, 50] := by decide
    have hsp : lastSign [49, 101, 43, 50] = 0 := by decide
    simp [parseComplexModel, ht, hs, he, hb, hsp, h1, h2]
  · intro h1 h2
    have ht : trimC [50, 105] = [50, 105] := by decide
    have hs : stripParens [50, 105] = [50, 105] := by decide
    have he : endsWithI [50, 105] = true := by decide
    have hb : ([50, 105] : List Nat).dropLast = [50] := by decide
    have hsp : lastSign [50] = 0 := by decide
    simp [parseComplexModel, ht, hs, he, hb, hsp, h1, h2]

def startsWithMinus (t : List Nat) : Bool :=
  match t with
  | 45 :: _ => true
  | _ => false

def formatComplexModel (fmt : Int → List Nat) (c : ComplexVal) : List Nat :=
  let realText := fmt c.realPart
  let imagText := fmt c.imagPart
  let sign := if startsWithMinus imagText then [] else [43]
  if c.realPart = 0 then [40] ++ imagText ++ [105, 41]
  else [40] ++ realText ++ sign ++ imagText ++ [105, 41]

theorem formatComplex_contract (fmt : Int → List Nat) (c : ComplexVal) :
    (c.realPart = 0 →
      formatComplexModel fmt c = [40] ++ fmt c.imagPart ++ [105, 41]) ∧
    (c.realPart ≠ 0 → startsWithMinus (fmt c.imagPart) = true →
      formatComplexModel fmt c =
        [40] ++ fmt c.realPart ++ fmt c.imagPart ++ [105, 41]) ∧
    (c.realPart ≠ 0 → startsWithMinus (fmt c.imagPart) = false →
      formatComplexModel fmt c =
        [40] ++ fmt c.realPart ++ [43] ++ fmt c.imagPart ++ [105, 41]) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    simp [formatComplexModel, h]
  · intro h hsign
    simp [formatComplexModel, h, hsign]
  · intro h hsign
    simp [formatComplexModel, h, hsign]

end GoStrConv

namespace GoRand

structure RSource where
  state : Nat

structure RSource64 where
  state : Nat

structure GRand where
  source : RSource
  normHas : Bool
  normValue : Int

def newSource (seed : Nat) : RSource := { state := seed }

def sourceSeed (_s : RSource) (seed : Nat) : RSource := { state := seed }

def newSource64 (seed : Nat) : RSource64 := { state := seed }

def source64Seed (_s : RSource64) (seed : Nat) : RSource64 := { state := seed }

def defaultRand : GRand :=
  { source := { state := 1 }, normHas := false, normValue := 0 }

def newRand (s : RSource) : GRand :=
  { source := s, normHas := false, normValue := 0 }

def randSeed (r : GRand) (seed : Nat) : GRand :=
  { r with source := sourceSeed r.source seed, normHas := false, normValue := 0 }

theorem rand_seed_contract (seed : Nat) (s : RSource) (s64 : RSource64)
    (r : GRand) :
    (newSource seed).state = seed ∧
    (sourceSeed s seed).state = seed ∧
    (newSource64 seed).state = seed ∧
    (source64Seed s64 seed).state = seed ∧
    (newRand s).source = s ∧ (newRand s).normHas = false ∧
    (newRand s).normValue = 0 ∧
    (randSeed r seed).source.state = seed ∧
    (randSeed r seed).normHas = false ∧
    (randSeed r seed).normValue = 0 ∧
    defaultRand.source.state = 1 ∧ defaultRand.normHas = false ∧
    defaultRand.normValue = 0 := by
  simp [newSource, sourceSeed, newSource64, source64Seed, newRand, randSeed,
    defaultRand]

def int31FromInt63 (v : Nat) : Nat := v / 2 ^ 32

def uint32FromInt63 (v : Nat) : Nat := (v / 2 ^ 31) % 2 ^ 32

def uint64FromParts (hi lo : Nat) : Nat := hi * 2 ^ 32 + lo

def float64Parts (v : Nat) : Nat × Nat := (v, 9223372036854775808)

theorem draw_bit_contract (v hi lo : Nat) (hv : v < 2 ^ 63)
    (hhi : hi < 2 ^ 32) (hlo : lo < 2 ^ 32) :
    uint32FromInt63 v = v / 2 ^ 31 ∧
    uint32FromInt63 v < 2 ^ 32 ∧
    uint32FromInt63 v = 2 * int31FromInt63 v + (v / 2 ^ 31) % 2 ∧
    (uint64FromParts hi lo) / 2 ^ 32 = hi ∧
    (uint64FromParts hi lo) % 2 ^ 32 = lo ∧
    uint64FromParts hi lo < 2 ^ 64 ∧
    (float64Parts v).1 = v ∧ (float64Parts v).1 < (float64Parts v).2 := by
  unfold uint32FromInt63 int31FromInt63 uint64FromParts float64Parts
  have hlt : v < 9223372036854775808 := by
    have hpow : (2 : Nat) ^ 63 = 9223372036854775808 := by decide
    omega
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, rfl, hlt⟩
  · omega
  · omega
  · omega
  · omega
  · omega
  · have hpow : 2 ^ 64 = 2 ^ 32 * 2 ^ 32 := by decide
    rw [hpow]
    have h1 : hi * 2 ^ 32 + lo < (hi + 1) * 2 ^ 32 := by
      rw [Nat.add_mul, Nat.one_mul]
      exact Nat.add_lt_add_left hlo (hi * 2 ^ 32)
    have h2 : (hi + 1) * 2 ^ 32 ≤ 2 ^ 32 * 2 ^ 32 :=
      Nat.mul_le_mul_right (2 ^ 32) (by omega)
    calc hi * 2 ^ 32 + lo < (hi + 1) * 2 ^ 32 := h1
      _ ≤ 2 ^ 32 * 2 ^ 32 := h2

inductive DrawResult where
  | ok (value : Nat)
  | fail (message : List Nat)

def int31nFailMsg : List Nat := strC "gorand: Int31n requires n > 0"

def int31nModel (n : Int) (draw31 rej : Nat) : DrawResult :=
  if n ≤ 0 then .fail int31nFailMsg
  else if n ≤ 1 then .ok 0
  else if (n.toNat &&& (n.toNat - 1)) = 0 then .ok (draw31 &&& (n.toNat - 1))
  else .ok rej

theorem int31n_contract (draw31 rej : Nat) :
    int31nModel 0 draw31 rej = .fail int31nFailMsg ∧
    int31nModel (-5) draw31 rej = .fail int31nFailMsg ∧
    int31nModel 1 draw31 rej = .ok 0 ∧
    (∀ k : Nat, 1 ≤ k →
      int31nModel (Int.ofNat (2 ^ k)) draw31 rej =
          .ok (draw31 &&& (2 ^ k - 1)) ∧
        (draw31 &&& (2 ^ k - 1)) < 2 ^ k) := by
  have hfail0 : int31nModel 0 draw31 rej = .fail int31nFailMsg := by
    unfold int31nModel
    rw [ite_eq_left (by decide : (0 : Int) ≤ 0)]
  have hfailm : int31nModel (-5) draw31 rej = .fail int31nFailMsg := by
    unfold int31nModel
    rw [ite_eq_left (by decide : (-5 : Int) ≤ 0)]
  have h1 : int31nModel 1 draw31 rej = .ok 0 := by
    unfold int31nModel
    rw [ite_eq_right (by decide : ¬ ((1 : Int) ≤ 0))]
    rw [ite_eq_left (by decide : (1 : Int) ≤ 1)]
  refine ⟨hfail0, hfailm, h1, ?_⟩
  intro k hk
  have hpos : 0 < 2 ^ k := Nat.pow_pos (by decide)
  have hge2 : 2 ≤ 2 ^ k := by
    have h : 2 ^ 1 ≤ 2 ^ k :=
      Nat.pow_le_pow_right (n := 2) (by decide : (2 : Nat) > 0) hk
    simpa using h
  have hposInt : (0 : Int) < Int.ofNat (2 ^ k) := by
    have h := Int.ofNat_lt.mpr hpos
    simpa using h
  have hnot0 : ¬ (Int.ofNat (2 ^ k) ≤ 0) := by omega
  have hge2Int : (2 : Int) ≤ Int.ofNat (2 ^ k) := by
    have h := Int.ofNat_le.mpr hge2
    simpa using h
  have hnot1 : ¬ (Int.ofNat (2 ^ k) ≤ 1) := by omega
  have htoNat : (Int.ofNat (2 ^ k)).toNat = 2 ^ k := by
    rw [Int.ofNat_eq_natCast, Int.toNat_natCast]
  have hland : (Int.ofNat (2 ^ k)).toNat &&& ((Int.ofNat (2 ^ k)).toNat - 1) = 0 := by
    rw [htoNat]
    rw [Nat.and_two_pow_sub_one_eq_mod]
    exact Nat.mod_self (2 ^ k)
  have hcond : draw31 &&& (2 ^ k - 1) < 2 ^ k := by
    apply Nat.and_lt_two_pow
    omega
  unfold int31nModel
  rw [ite_eq_right hnot0]
  rw [ite_eq_right hnot1]
  rw [ite_eq_left hland]
  rw [htoNat]
  exact ⟨rfl, hcond⟩

def zipfH (expL logL : Int → Int) (omq invq v x : Int) : Int :=
  expL (omq * logL (v + x)) * invq

def zipfHinv (expL logL : Int → Int) (omq invq v y : Int) : Int :=
  expL (invq * logL (omq * y)) - v

theorem zipfHinv_H (expL logL : Int → Int) (omq invq v x : Int)
    (hlogexp : ∀ t, logL (expL t) = t)
    (hexplog : ∀ t, expL (logL t) = t)
    (hmul : omq * invq = 1) :
    zipfHinv expL logL omq invq v (zipfH expL logL omq invq v x) = x := by
  unfold zipfHinv zipfH
  have hinner : omq * (expL (omq * logL (v + x)) * invq) =
      expL (omq * logL (v + x)) := by
    rw [← Int.mul_assoc, Int.mul_comm omq (expL (omq * logL (v + x)))]
    rw [Int.mul_assoc, hmul, Int.mul_one]
  rw [hinner]
  rw [hlogexp (omq * logL (v + x))]
  have hscalar : invq * (omq * logL (v + x)) = logL (v + x) := by
    rw [← Int.mul_assoc, Int.mul_comm invq omq, hmul, Int.one_mul]
  rw [hscalar]
  rw [hexplog (v + x)]
  omega

structure ZipfHead where
  r : GRand
  imax : Int
  q : Int
  omq : Int
  omqinv : Int
  sField : Int

def newZipfModel (hxmF hinvF : Int → Int → Int → Int)
    (r : GRand) (s v imax : Int) : Option ZipfHead :=
  if s ≤ 1 ∨ v < 1 ∨ imax < 0 then none
  else
    let q := s
    let omq := 1 - q
    let omqinv := 1 / omq
    let _hxm := hxmF s v imax
    let hinv := hinvF s v imax
    some { r := r, imax := imax, q := q, omq := omq, omqinv := omqinv, sField := 1 - hinv }

theorem newZipf_fields (hxmF hinvF : Int → Int → Int → Int) (r : GRand)
    (s v imax : Int) :
    (s ≤ 1 ∨ v < 1 ∨ imax < 0 →
      newZipfModel hxmF hinvF r s v imax = none) ∧
    (1 < s → 1 ≤ v → 0 ≤ imax →
      ∃ z : ZipfHead,
        newZipfModel hxmF hinvF r s v imax = some z ∧
        z.r = r ∧ z.imax = imax ∧ z.q = s ∧ z.omq = 1 - s ∧
        z.omqinv = 1 / (1 - s) ∧ z.sField = 1 - hinvF s v imax) := by
  constructor
  · intro h
    unfold newZipfModel
    rw [ite_eq_left h]
  · intro h1 h2 h3
    have hnot : ¬ (s ≤ 1 ∨ v < 1 ∨ imax < 0) := by omega
    refine ⟨{ r := r, imax := imax, q := s, omq := 1 - s, omqinv := 1 / (1 - s), sField := 1 - hinvF s v imax }, ?_, rfl, rfl, rfl, rfl, rfl, rfl⟩
    unfold newZipfModel
    rw [ite_eq_right hnot]

def readByteAt (word index : Nat) : Nat :=
  (word / 2 ^ (8 * (index % 8))) % 256

theorem readByte_contract (word index : Nat) :
    readByteAt word index < 256 ∧
    (∀ j : Nat, j < 8 →
      readByteAt word j = (word / 2 ^ (8 * j)) % 256) ∧
    readByteAt 258 0 = 2 ∧ readByteAt 258 1 = 1 ∧
    readByteAt word 8 = readByteAt word 0 ∧
    readByteAt word 9 = readByteAt word 1 := by
  refine ⟨?_, ?_, by decide, by decide, ?_, ?_⟩
  · unfold readByteAt
    exact Nat.mod_lt _ (by decide)
  · intro j hj
    unfold readByteAt
    rw [Nat.mod_eq_of_lt hj]
  · unfold readByteAt
    simp
  · unfold readByteAt
    simp

end GoRand

end XDesign.Stdlib.CompatGoMoreD
