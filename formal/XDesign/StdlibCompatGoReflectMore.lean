import Init

/-!
`XDesign.Stdlib.CompatGoReflectMore` models remaining deterministic pure
helpers from ten Go compatibility modules under `stdlib/ext/compat-go/`:

* `goslices.x`  - size checks and partitioning of `chunk`, lower-bound
                  binary search contract (`lowerBoundAux`/`binarySearchNat`);
* `gotypes.x`   - scope insertion/lookup chains, position containment,
                  method-set lookup and `new_var` exported-flag rules;
* `goreflect.x` - dynamic-value length/capacity/index/map lookup, zero test
                  and struct-field lookup helpers;
* `goast.x`     - comment-map entry/best-node selection, comment-group and
                  declaration-spec filters, file filtering, preorder walk;
* `goscanner.x` - scanner error strings/join/add/reset, stable position sort
                  and `scan_operator` multi-character token table;
* `goparser.x`  - `expect` success/failure/sticky-message control flow,
                  tokenizer comment split, result-list shape, import spec;
* `goprinter.x` - comment-line indentation, comment groups, opt doc/expr,
                  value-spec assembly and `func` prefix trimming;
* `gofstest.x`  - dot-compatible path split, child segment parsing,
                  child-prefix test, pattern validation, ancestor closure;
* `gotparse.x`  - uint64 clamping, numeric class predicates, complex split,
                  chain add and variable-ident chain extraction;
* `godoc.x`     - note grouping/bug extraction, ident list, package accessors.

Only Lean core (`Init`) is imported; no Mathlib is used.  All list updates in
the models are structural or append-only, and every proof is checked by the
Lean kernel.
-/

namespace XDesign.Stdlib.CompatGoReflectMore

/-- Convert a Lean string literal to a list of code points. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

/-- Total indexed read with default, mirroring Go's unchecked slice access
    on guarded paths (bounds are proved separately). -/
def getAt (d : Nat) : List Nat → Nat → Nat
  | [], _ => d
  | a :: _, 0 => a
  | _ :: xs, i + 1 => getAt d xs i

theorem getAt_lt {l : List Nat} {i : Nat} (h : i < l.length) :
    getAt 0 l i = l[i] := by
  induction l generalizing i with
  | nil => simp at h
  | cons a xs ih =>
      cases i with
      | zero => rfl
      | succ i =>
          simp only [getAt, List.getElem_cons_succ]
          exact ih (by simp at h; omega)

theorem getAt_ge {l : List Nat} {i : Nat} (h : l.length ≤ i) :
    getAt 0 l i = 0 := by
  induction l generalizing i with
  | nil => rfl
  | cons a xs ih =>
      cases i with
      | zero => simp at h
      | succ i =>
          simp only [getAt]
          exact ih (by simp at h; omega)

namespace GoSlicesMore

/-! ## `goslices_chunk` - guarded chunking (`goslices.x:62-84`) -/

/-- `takeN n xs` matches the inner push loop copying `n` elements. -/
def takeN : Nat → List Nat → List Nat
  | 0, _ => []
  | _, [] => []
  | n + 1, x :: xs => x :: takeN n xs

/-- Drop `n` leading elements; excess drops yield `[]`. -/
def dropN : Nat → List Nat → List Nat
  | 0, xs => xs
  | _ + 1, [] => []
  | n + 1, _ :: xs => dropN n xs

theorem takeN_append_dropN (n : Nat) (xs : List Nat) :
    takeN n xs ++ dropN n xs = xs := by
  induction n generalizing xs with
  | zero => simp [takeN, dropN]
  | succ n ih =>
      cases xs with
      | nil => simp [takeN, dropN]
      | cons x rest => simp [takeN, dropN, ih]

theorem dropN_length_le (n : Nat) (xs : List Nat) :
    (dropN n xs).length ≤ xs.length := by
  induction n generalizing xs with
  | zero => simp [dropN]
  | succ n ih =>
      cases xs with
      | nil => simp [dropN]
      | cons x rest =>
          simp only [dropN, List.length_cons]
          have := ih rest
          omega

theorem dropN_length_lt {n : Nat} (hn : 1 ≤ n) {xs : List Nat} (hx : xs ≠ []) :
    (dropN n xs).length < xs.length := by
  cases n with
  | zero => omega
  | succ k =>
      cases xs with
      | nil => exact absurd rfl hx
      | cons x rest =>
          simp only [dropN, List.length_cons]
          have := dropN_length_le k rest
          omega

/-- `chunkAux size fuel xs` mirrors the `while start < count` loop:
    each pass emits `[start, end)` of at most `size` elements. -/
def chunkAux (size : Nat) : Nat → List Nat → List (List Nat)
  | 0, _ => []
  | _ + 1, [] => []
  | fuel + 1, xs => takeN size xs :: chunkAux size fuel (dropN size xs)

def chunkModel (size : Nat) (xs : List Nat) : List (List Nat) :=
  chunkAux size (xs.length + 1) xs

/-- Contract for `goslices_chunk`: for `size ≥ 1` every emitted chunk is
    non-empty, no chunk exceeds `size`, and concatenating all chunks returns
    the input list. -/
theorem goslicesChunk_contract (size : Nat) (hs : 1 ≤ size) (xs : List Nat) :
    (∀ c ∈ chunkModel size xs, c ≠ [] ∧ c.length ≤ size) ∧
    (chunkModel size xs).flatten = xs := by
  have htakeLen : ∀ (n : Nat) (l : List Nat), (takeN n l).length ≤ n := by
    intro n
    induction n with
    | zero => intro l; simp [takeN]
    | succ k ih =>
        intro l
        cases l with
        | nil => simp [takeN]
        | cons z zs =>
            simp only [takeN, List.length_cons]
            have := ih zs
            omega
  have hstep : ∀ (fuel : Nat) (ys : List Nat), ys.length ≤ fuel →
      (∀ c ∈ chunkAux size fuel ys, c ≠ [] ∧ c.length ≤ size) ∧
      (chunkAux size fuel ys).flatten = ys := by
    intro fuel
    induction fuel with
    | zero =>
        intro ys hlen
        have hnil : ys = [] := by
          cases ys with
          | nil => rfl
          | cons _ _ => simp at hlen
        subst hnil
        simp [chunkAux]
    | succ f ih =>
        intro ys hlen
        cases ys with
        | nil => simp [chunkAux]
        | cons y rest =>
            simp only [chunkAux]
            have hdrop : (dropN size (y :: rest)).length ≤ f := by
              have hlt := dropN_length_lt hs (xs := y :: rest) (by simp)
              simp only [List.length_cons] at hlen hlt
              omega
            have hrec := ih (dropN size (y :: rest)) hdrop
            constructor
            · intro c hc
              rcases List.mem_cons.mp hc with rfl | hc'
              · constructor
                · cases size with
                  | zero => omega
                  | succ k => simp [takeN]
                · exact htakeLen size (y :: rest)
              · exact hrec.1 c hc'
            · rw [List.flatten_cons, hrec.2, takeN_append_dropN]
  exact hstep (xs.length + 1) xs (by omega)

/-! ## `goslices_binary_search` - lower-bound contract (`goslices.x:514-544`) -/

/-- Monotone sortedness on `Nat` lists used by the search contract. -/
def SortedNat (l : List Nat) : Prop :=
  ∀ i j, i ≤ j → j < l.length → getAt 0 l i ≤ getAt 0 l j

/-- Midpoint `low + (high - low) / 2` of the source loop. -/
def bsMid (low high : Nat) : Nat := low + (high - low) / 2

/-- Loop/copy of `goslices_binary_search` with an explicit fuel bound.
    `lowerBoundAux` returns the final `low` after narrowing `[low, high)`. -/
def lowerBoundAux (items : List Nat) (target : Nat) : Nat → Nat → Nat → Nat
  | 0, low, _ => low
  | fuel + 1, low, high =>
      if low < high then
        if getAt 0 items (bsMid low high) < target then
          lowerBoundAux items target fuel (bsMid low high + 1) high
        else
          lowerBoundAux items target fuel low (bsMid low high)
      else low

/-- `binarySearchNat items target` returns `(lower_bound_index, found)`
    where `found` is the source's `low < count and items[low] == target`. -/
def binarySearchNat (items : List Nat) (target : Nat) : Nat × Bool :=
  let n := items.length
  let low := lowerBoundAux items target (n + 1) 0 n
  (low, low < n && decide (getAt 0 items low = target))

private theorem bsMid_bounds {low high : Nat} (h : low < high) :
    low ≤ bsMid low high ∧ bsMid low high < high := by
  unfold bsMid
  have hsub : 0 < high - low := by omega
  have hdivlt : (high - low) / 2 < high - low := Nat.div_lt_self hsub (by decide)
  constructor <;> omega

theorem goslicesLowerBound_bounds (items : List Nat) (target : Nat) :
    ∀ (fuel low high : Nat), low ≤ high → high ≤ items.length →
      high - low ≤ fuel →
      low ≤ lowerBoundAux items target fuel low high ∧
      lowerBoundAux items target fuel low high ≤ high := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high hle hhi hfuel
      have heq : low = high := by omega
      subst heq
      simp [lowerBoundAux]
  | succ f ih =>
      intro low high hle hhi hfuel
      unfold lowerBoundAux
      by_cases hlt : low < high
      · rw [ite_eq_left hlt]
        have hmid := bsMid_bounds hlt
        by_cases hltm : getAt 0 items (bsMid low high) < target
        · rw [ite_eq_left hltm]
          have hfuel' : high - (bsMid low high + 1) ≤ f := by omega
          have hle' : bsMid low high + 1 ≤ high := by omega
          have hb := ih (bsMid low high + 1) high hle' hhi hfuel'
          exact ⟨by omega, hb.2⟩
        · rw [ite_eq_right hltm]
          have hfuel' : bsMid low high - low ≤ f := by omega
          have hle' : low ≤ bsMid low high := hmid.1
          have hb := ih low (bsMid low high) hle' (by omega) hfuel'
          exact ⟨hb.1, by omega⟩
      · rw [ite_eq_right hlt]
        have heq : low = high := by omega
        subst heq
        exact ⟨Nat.le_refl _, Nat.le_refl _⟩

theorem goslicesLowerBound_spec (items : List Nat) (target : Nat)
    (hsorted : SortedNat items) :
    ∀ (fuel low high : Nat), low ≤ high → high ≤ items.length →
      high - low ≤ fuel →
      (∀ i, i < low → getAt 0 items i < target) →
      (∀ i, high ≤ i → i < items.length → ¬ (getAt 0 items i < target)) →
      let r := lowerBoundAux items target fuel low high
      low ≤ r ∧ r ≤ high ∧
      (∀ i, i < r → getAt 0 items i < target) ∧
      (∀ i, r ≤ i → i < items.length → ¬ (getAt 0 items i < target)) := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high hle hhi hfuel hlo hhi'
      have heq : low = high := by omega
      subst heq
      refine ⟨Nat.le_refl _, Nat.le_refl _, hlo, hhi'⟩
  | succ f ih =>
      intro low high hle hhi hfuel hlo hhi'
      unfold lowerBoundAux
      by_cases hlt : low < high
      · rw [ite_eq_left hlt]
        have hmid := bsMid_bounds hlt
        by_cases hltm : getAt 0 items (bsMid low high) < target
        · rw [ite_eq_left hltm]
          have hnewlo : ∀ i, i < bsMid low high + 1 →
              getAt 0 items i < target := by
            intro i hi
            by_cases hiold : i < low
            · exact hlo i hiold
            · have hile : i ≤ bsMid low high := by omega
              have hj : bsMid low high < items.length := by omega
              have hle' := hsorted i (bsMid low high) hile hj
              omega
          have hfuel' : high - (bsMid low high + 1) ≤ f := by omega
          have hle' : bsMid low high + 1 ≤ high := by omega
          have hres := ih (bsMid low high + 1) high hle' hhi hfuel' hnewlo hhi'
          exact ⟨by omega, hres.2.1, hres.2.2.1, hres.2.2.2⟩
        · rw [ite_eq_right hltm]
          have hnewhi : ∀ i, bsMid low high ≤ i → i < items.length →
              ¬ (getAt 0 items i < target) := by
            intro i hi hilt
            by_cases hiold : high ≤ i
            · exact hhi' i hiold hilt
            · have hmidle : bsMid low high ≤ i := hi
              have hj : bsMid low high < items.length := by omega
              have hle' := hsorted (bsMid low high) i hmidle hilt
              omega
          have hfuel' : bsMid low high - low ≤ f := by omega
          have hle' : low ≤ bsMid low high := hmid.1
          have hres := ih low (bsMid low high) hle' (by omega) hfuel' hlo hnewhi
          exact ⟨hres.1, by omega, hres.2.2.1, hres.2.2.2⟩
      · rw [ite_eq_right hlt]
        have heq : low = high := by omega
        subst heq
        exact ⟨Nat.le_refl _, Nat.le_refl _, hlo, hhi'⟩

/-- Main binary-search contract: on a sorted list the search returns a
    position within `[0, length]` that is a lower bound for `target`, and the
    `found` flag is true exactly when `target` occurs in the list. -/
theorem goslicesBinarySearch_contract (items : List Nat) (target : Nat)
    (hsorted : SortedNat items) :
    let res := binarySearchNat items target
    res.1 ≤ items.length ∧
    (∀ i, i < res.1 → getAt 0 items i < target) ∧
    (∀ i, res.1 ≤ i → i < items.length → ¬ (getAt 0 items i < target)) ∧
    (res.2 = true ↔ target ∈ items) := by
  let lb := lowerBoundAux items target (items.length + 1) 0 items.length
  have hspec := goslicesLowerBound_spec items target hsorted (items.length + 1) 0
    items.length (by omega) (Nat.le_refl _) (by omega)
    (by intro i hi; simp at hi) (by intro i hi hilt; omega)
  have hb := goslicesLowerBound_bounds items target (items.length + 1) 0
    items.length (by omega) (Nat.le_refl _) (by omega)
  dsimp only at hspec hb
  have hlo := hspec.1
  have hhi := hspec.2.1
  have hlt := hspec.2.2.1
  have hge := hspec.2.2.2
  unfold binarySearchNat
  dsimp only
  refine ⟨hb.2, hlt, hge, ?_⟩
  constructor
  · intro hfound
    rw [Bool.and_eq_true_iff] at hfound
    rcases hfound with ⟨hltb, hdec⟩
    have hltn : lb < items.length := of_decide_eq_true hltb
    have hval : getAt 0 items lb = target := of_decide_eq_true hdec
    have hidx := getAt_lt hltn
    rw [hidx] at hval
    exact List.mem_iff_getElem.mpr ⟨lb, hltn, hval⟩
  · intro hmem
    rcases List.mem_iff_getElem.mp hmem with ⟨k, hklt, hkeq⟩
    have hkn : k < items.length := hklt
    have hnotlt : ¬ (getAt 0 items k < target) := by
      rw [getAt_lt hkn, hkeq]; omega
    have hlow_le_k : lb ≤ k := by
      by_cases hkltlow : k < lb
      · have := hlt k hkltlow
        omega
      · omega
    have hlowlt : lb < items.length := by omega
    have hnotltlow : ¬ (getAt 0 items lb < target) := hge lb (Nat.le_refl _) hlowlt
    have hget : getAt 0 items lb = target := by
      have hle := hsorted lb k hlow_le_k hkn
      have hgetlow := getAt_lt hlowlt
      have hgetk := getAt_lt hkn
      rw [hgetlow, hgetk, hkeq] at hle
      omega
    have hcond : (lb < items.length && decide (getAt 0 items lb = target)) = true := by
      rw [Bool.and_eq_true_iff]
      exact ⟨decide_eq_true hlowlt, decide_eq_true hget⟩
    exact hcond

theorem goslicesBinarySearch_examples :
    binarySearchNat [1, 2, 2, 4] 2 = (1, true) ∧
    binarySearchNat [1, 2, 2, 4] 3 = (3, false) ∧
    binarySearchNat [1, 2, 2, 4] 0 = (0, false) ∧
    binarySearchNat [1, 2, 2, 4] 9 = (4, false) := by decide

end GoSlicesMore

namespace GoTypesMore

/-! ## `gotypes.x` - scopes, object exported flag, method-set lookup -/

/-- Object model: `GoTypeObject` name/kind/exported; `id` and types are
    abstracted (identity laws already appear in `StdlibCompatGo2`). -/
structure GObj where
  name : List Nat
  kind : Nat
  exported : Bool

/-- `GoTypeScope` reduced to its object list for lookup/insertion laws. -/
structure GScope where
  objects : List GObj
  startPos : Nat
  stopPos : Nat

/-- Linear lookup over `scope.objects` (`gotypes.x:1028-1035`). -/
def gtLookup (objs : List GObj) (name : List Nat) : Option GObj :=
  match objs with
  | [] => none
  | o :: rest => if o.name = name then some o else gtLookup rest name

/-- Insertion: existing name returns the existing object unchanged; a fresh
    name appends the entry (`gotypes.x:1049-1057`). -/
def gtInsert (s : GScope) (o : GObj) : Option GObj × GScope :=
  match gtLookup s.objects o.name with
  | some e => (some e, s)
  | none => (none, { s with objects := s.objects ++ [o] })

/-- Scope position test `pos >= start and pos <= end` (`gotypes.x:1071-1073`). -/
def gtContains (s : GScope) (pos : Nat) : Bool :=
  decide (s.startPos ≤ pos ∧ pos ≤ s.stopPos)

/-- Local-then-parent lookup chain mirroring
    `gotypes_scope_lookup_parent` (`gotypes.x:1037-1047`). -/
def gtLookupChain (s : GScope) (parentObjs : List GObj) (name : List Nat) :
    Option GObj :=
  match gtLookup s.objects name with
  | some o => some o
  | none => gtLookup parentObjs name

/-- `unicode.is_upper` restricted to ASCII (the compatibility layer's names
    are ASCII; see gaps in the ledger). -/
def gtIsUpperByte (c : Nat) : Bool := decide (65 ≤ c ∧ c ≤ 90)

/-- `exported` flag assignment of `gotypes_new_var` (`gotypes.x:975-979`). -/
def gtNewVarExported : List Nat → Bool
  | [] => false
  | c :: _ => gtIsUpperByte c

/-- Method-set lookup scanning `Option<GoTypeObject>` entries
    (`gotypes.x:1341-1353`). -/
def gtMethodSetLookup (ms : List (Option GObj)) (name : List Nat) :
    Option GObj :=
  match ms with
  | [] => none
  | none :: rest => gtMethodSetLookup rest name
  | some o :: rest =>
      if o.name = name then some o else gtMethodSetLookup rest name

theorem gotypesScopeInsert_existing (s : GScope) (o e : GObj)
    (h : gtLookup s.objects o.name = some e) :
    gtInsert s o = (some e, s) := by
  unfold gtInsert
  rw [h]

theorem gotypesScopeInsert_fresh (s : GScope) (o : GObj)
    (h : gtLookup s.objects o.name = none) :
    (gtInsert s o).1 = none ∧
    gtLookup (gtInsert s o).2.objects o.name = some o ∧
    (gtInsert s o).2.objects.length = s.objects.length + 1 ∧
    (∀ other, other ≠ o.name →
      gtLookup (gtInsert s o).2.objects other = gtLookup s.objects other) := by
  have happendSelf : ∀ (xs : List GObj),
      gtLookup xs o.name = none → gtLookup (xs ++ [o]) o.name = some o := by
    intro xs
    induction xs with
    | nil => intro _; simp [gtLookup]
    | cons x rest ih =>
        intro hx
        simp only [gtLookup] at hx
        by_cases hxn : x.name = o.name
        · rw [ite_eq_left hxn] at hx
          exact absurd hx (by simp)
        · rw [ite_eq_right hxn] at hx
          simp only [List.cons_append, gtLookup]
          rw [ite_eq_right hxn]
          exact ih hx
  have happendOther : ∀ (xs : List GObj) (q : List Nat), q ≠ o.name →
      gtLookup (xs ++ [o]) q = gtLookup xs q := by
    intro xs q hq
    induction xs with
    | nil =>
        simp [gtLookup, show o.name ≠ q from fun h => hq h.symm]
    | cons x rest ih =>
        by_cases hxq : x.name = q
        · simp [gtLookup, hxq]
        · simp [gtLookup, hxq, ih]
  unfold gtInsert
  rw [h]
  refine ⟨rfl, ?_, ?_, ?_⟩
  · exact happendSelf s.objects h
  · simp
  · intro other hother
    exact happendOther s.objects other hother

theorem gotypesScopeLookupChain_contract (s : GScope) (parentObjs : List GObj)
    (name : List Nat) :
    (∀ o, gtLookup s.objects name = some o →
      gtLookupChain s parentObjs name = some o) ∧
    (gtLookup s.objects name = none →
      gtLookupChain s parentObjs name = gtLookup parentObjs name) := by
  constructor
  · intro o h
    unfold gtLookupChain
    rw [h]
  · intro h
    unfold gtLookupChain
    rw [h]

theorem gotypesScopeContains_iff (s : GScope) (pos : Nat) :
    gtContains s pos = true ↔ s.startPos ≤ pos ∧ pos ≤ s.stopPos := by
  simp [gtContains]

theorem gotypesMethodSetLookup_contract (ms : List (Option GObj))
    (name : List Nat) :
    (∀ o, gtMethodSetLookup ms name = some o →
      some o ∈ ms ∧ o.name = name) ∧
    (gtMethodSetLookup ms name = none ↔
      ∀ o, some o ∈ ms → o.name ≠ name) ∧
    (∀ x rest, ms = some x :: rest → x.name = name →
      gtMethodSetLookup ms name = some x) := by
  have hall : ∀ (l : List (Option GObj)),
      (∀ o, gtMethodSetLookup l name = some o →
        some o ∈ l ∧ o.name = name) ∧
      (gtMethodSetLookup l name = none ↔
        ∀ o, some o ∈ l → o.name ≠ name) := by
    intro l
    induction l with
    | nil =>
        constructor
        · intro o h; simp [gtMethodSetLookup] at h
        · simp [gtMethodSetLookup]
    | cons x rest ih =>
        rcases ih with ⟨ihsome, ihnone⟩
        cases x with
        | none =>
            constructor
            · intro o h
              simp only [gtMethodSetLookup] at h
              have hrest := ihsome o h
              exact ⟨by simp [hrest.1], hrest.2⟩
            · simp only [gtMethodSetLookup]
              constructor
              · intro h o hmem
                rw [List.mem_cons] at hmem
                rcases hmem with hnone' | hrest
                · simp at hnone'
                · exact ihnone.mp h o hrest
              · intro halll
                exact ihnone.mpr (fun o hmem => halll o (by simp [hmem]))
        | some x0 =>
            by_cases hx : x0.name = name
            · constructor
              · intro o h
                simp only [gtMethodSetLookup, hx, ite_true] at h
                have ho : o = x0 := (Option.some.inj h).symm
                subst ho
                exact ⟨by simp, hx⟩
              · simp only [gtMethodSetLookup, hx, ite_true]
                constructor
                · intro h; simp at h
                · intro halll
                  exact absurd hx (halll x0 (by simp))
            · constructor
              · intro o h
                simp only [gtMethodSetLookup, hx, ite_false] at h
                have hrest := ihsome o h
                exact ⟨by simp [hrest.1], hrest.2⟩
              · simp only [gtMethodSetLookup, hx, ite_false]
                constructor
                · intro h o hmem
                  rw [List.mem_cons] at hmem
                  rcases hmem with hsame | hrest
                  · injection hsame with ho
                    subst ho
                    exact fun hq => hx hq
                  · exact ihnone.mp h o hrest
                · intro halll
                  exact ihnone.mpr (fun o hmem => halll o (by simp [hmem]))
  have hsome := (hall ms).1
  have hnone := (hall ms).2
  have hhit : ∀ x rest, ms = some x :: rest → x.name = name →
      gtMethodSetLookup ms name = some x := by
    intro x rest hms hname
    subst hms
    simp only [gtMethodSetLookup, hname, ite_true]
  exact ⟨hsome, hnone, hhit⟩

theorem gotypesNewVar_exported_iff (name : List Nat) :
    gtNewVarExported name = true ↔
      ∃ c rest, name = c :: rest ∧ 65 ≤ c ∧ c ≤ 90 := by
  cases name with
  | nil => simp [gtNewVarExported]
  | cons c rest =>
      unfold gtNewVarExported gtIsUpperByte
      constructor
      · intro h
        have hc : 65 ≤ c ∧ c ≤ 90 := of_decide_eq_true h
        exact ⟨c, rest, rfl, hc.1, hc.2⟩
      · rintro ⟨c', rest', heq, h1, h2⟩
        injection heq with hc heq'
        subst hc
        exact decide_eq_true ⟨h1, h2⟩

end GoTypesMore

namespace GoReflectMore

/-! ## `goreflect.x` - dynamic value len/cap/index/map helpers -/

def rInvalid : Nat := 0
def rBool : Nat := 1
def rInt : Nat := 2
def rFloat32 : Nat := 13
def rFloat64 : Nat := 14
def rComplex64 : Nat := 15
def rComplex128 : Nat := 16
def rArray : Nat := 17
def rChan : Nat := 18
def rFunc : Nat := 19
def rInterface : Nat := 20
def rMap : Nat := 21
def rPtr : Nat := 22
def rSlice : Nat := 23
def rString : Nat := 24
def rStruct : Nat := 25
def rUnsafePointer : Nat := 26

/-- Abstract dynamic value: list-backed items/fields stand for the runtime
    `[ReflectValue]` arrays; element values are represented by `Nat`. -/
structure RVal where
  kind : Nat
  valid : Bool
  intVal : Nat
  boolVal : Bool
  strVal : List Nat
  items : List Nat
  fields : List (List Nat × Nat)
  chanCap : Nat
  nilFlag : Bool

/-- `goreflect_value_len` (`goreflect.x:1173-1181`). -/
def rValueLen (v : RVal) : Nat :=
  if v.kind = rString then v.strVal.length
  else if v.kind = rSlice ∨ v.kind = rArray then v.items.length
  else if v.kind = rMap then v.fields.length
  else if v.kind = rChan then v.items.length
  else 0

/-- `goreflect_value_cap` (`goreflect.x:1183-1190`). -/
def rValueCap (v : RVal) : Nat :=
  if v.kind = rChan then v.chanCap
  else if v.kind = rSlice ∨ v.kind = rArray then
    if v.chanCap > v.items.length then v.chanCap else v.items.length
  else rValueLen v

/-- `goreflect_value_index` (`goreflect.x:1192-1203`), returning `none`
    where the source returns `goreflect_value_invalid()`. -/
def rValueIndex (v : RVal) (i : Nat) : Option Nat :=
  if v.kind = rSlice ∨ v.kind = rArray then
    if i < v.items.length then some (getAt 0 v.items i) else none
  else if v.kind = rString then
    if i < v.strVal.length then some (getAt 0 v.strVal i) else none
  else none

/-- First matching name/value pair lookup shared by `value_map_index` and
    `value_field_by_name` (`goreflect.x:1209-1216,1228-1235`). -/
def rLookupField (fields : List (List Nat × Nat)) (name : List Nat) :
    Option Nat :=
  match fields with
  | [] => none
  | (k, val) :: rest => if k = name then some val else rLookupField rest name

/-- Key projection of `goreflect_value_map_keys` (`goreflect.x:1218-1226`). -/
def rMapKeys (fields : List (List Nat × Nat)) : List (List Nat) :=
  fields.map (fun p => p.1)

theorem goreflectValueLen_contract (v : RVal) :
    (v.kind = rString → rValueLen v = v.strVal.length) ∧
    (v.kind = rSlice ∨ v.kind = rArray → rValueLen v = v.items.length) ∧
    (v.kind = rMap → rValueLen v = v.fields.length) ∧
    (v.kind = rChan → rValueLen v = v.items.length) ∧
    (v.kind ≠ rString → v.kind ≠ rSlice → v.kind ≠ rArray → v.kind ≠ rMap →
      v.kind ≠ rChan → rValueLen v = 0) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro h
    unfold rValueLen
    rw [ite_eq_left h]
  · intro h
    unfold rValueLen
    have hns : ¬ (v.kind = rString) := by
      intro hc
      rcases h with hs | ha
      · rw [hs] at hc; exact absurd hc (by decide)
      · rw [ha] at hc; exact absurd hc (by decide)
    rw [ite_eq_right hns]
    rw [ite_eq_left h]
  · intro h
    unfold rValueLen
    have hns : ¬ (v.kind = rString) := by
      intro hc; rw [h] at hc; exact absurd hc (by decide)
    have hsa : ¬ (v.kind = rSlice ∨ v.kind = rArray) := by
      intro hc; rw [h] at hc; rcases hc with hc | hc <;> exact absurd hc (by decide)
    rw [ite_eq_right hns, ite_eq_right hsa]
    rw [ite_eq_left h]
  · intro h
    unfold rValueLen
    have hns : ¬ (v.kind = rString) := by
      intro hc; rw [h] at hc; exact absurd hc (by decide)
    have hsa : ¬ (v.kind = rSlice ∨ v.kind = rArray) := by
      intro hc; rw [h] at hc; rcases hc with hc | hc <;> exact absurd hc (by decide)
    have hnm : ¬ (v.kind = rMap) := by
      intro hc; rw [h] at hc; exact absurd hc (by decide)
    rw [ite_eq_right hns, ite_eq_right hsa, ite_eq_right hnm]
    rw [ite_eq_left h]
  · intro h1 h2 h3 h4 h5
    unfold rValueLen
    have hsa : ¬ (v.kind = rSlice ∨ v.kind = rArray) := by
      intro hc; rcases hc with hc | hc; exact h2 hc; exact h3 hc
    rw [ite_eq_right h1, ite_eq_right hsa, ite_eq_right h4, ite_eq_right h5]

theorem goreflectValueCap_contract (v : RVal) :
    (v.items.length ≤ v.chanCap → rValueLen v ≤ rValueCap v) ∧
    (v.kind = rChan → rValueCap v = v.chanCap) ∧
    (v.kind = rSlice ∨ v.kind = rArray →
      rValueCap v = (if v.chanCap > v.items.length then v.chanCap else v.items.length)) ∧
    (v.kind ≠ rChan → v.kind ≠ rSlice → v.kind ≠ rArray →
      rValueCap v = rValueLen v) := by
  have hlen := goreflectValueLen_contract v
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hcap
    unfold rValueCap
    by_cases hchan : v.kind = rChan
    · rw [ite_eq_left hchan]
      have hl := hlen.2.2.2.1 hchan
      omega
    · rw [ite_eq_right hchan]
      by_cases hsa : v.kind = rSlice ∨ v.kind = rArray
      · rw [ite_eq_left hsa]
        have hl := hlen.2.1 hsa
        by_cases hgt : v.chanCap > v.items.length
        · rw [ite_eq_left hgt]
          omega
        · rw [ite_eq_right hgt]
          omega
      · rw [ite_eq_right hsa]
        exact Nat.le_refl _
  · intro h; unfold rValueCap; rw [ite_eq_left h]
  · intro h
    unfold rValueCap
    have hnc : ¬ (v.kind = rChan) := by
      intro hc
      rcases h with hs | ha
      · rw [hs] at hc; exact absurd hc (by decide)
      · rw [ha] at hc; exact absurd hc (by decide)
    rw [ite_eq_right hnc, ite_eq_left h]
  · intro h1 h2 h3
    unfold rValueCap
    have hsa : ¬ (v.kind = rSlice ∨ v.kind = rArray) := by
      intro hc; rcases hc with hc | hc; exact h2 hc; exact h3 hc
    rw [ite_eq_right h1, ite_eq_right hsa]

theorem goreflectValueIndex_contract (v : RVal) (i : Nat) :
    ((v.kind = rSlice ∨ v.kind = rArray) →
      (i < v.items.length → rValueIndex v i = some (getAt 0 v.items i)) ∧
      (v.items.length ≤ i → rValueIndex v i = none)) ∧
    (v.kind = rString →
      (i < v.strVal.length → rValueIndex v i = some (getAt 0 v.strVal i)) ∧
      (v.strVal.length ≤ i → rValueIndex v i = none)) ∧
    (v.kind ≠ rSlice → v.kind ≠ rArray → v.kind ≠ rString →
      rValueIndex v i = none) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    unfold rValueIndex
    rw [ite_eq_left h]
    constructor
    · intro hi
      rw [ite_eq_left hi]
    · intro hi
      have hnot : ¬ i < v.items.length := by omega
      rw [ite_eq_right hnot]
  · intro h
    unfold rValueIndex
    have hnoslice : ¬ (v.kind = rSlice ∨ v.kind = rArray) := by
      intro hc; rw [h] at hc; rcases hc with hc | hc <;> exact absurd hc (by decide)
    rw [ite_eq_right hnoslice, ite_eq_left h]
    constructor
    · intro hi
      rw [ite_eq_left hi]
    · intro hi
      have hnot : ¬ i < v.strVal.length := by omega
      rw [ite_eq_right hnot]
  · intro h1 h2 h3
    unfold rValueIndex
    have hnoslice : ¬ (v.kind = rSlice ∨ v.kind = rArray) := by
      intro hc; rcases hc with hc | hc; exact h1 hc; exact h2 hc
    rw [ite_eq_right hnoslice, ite_eq_right h3]

theorem goreflectValueMapLookup_contract (fields : List (List Nat × Nat))
    (name : List Nat) :
    (∀ val, rLookupField fields name = some val → (name, val) ∈ fields) ∧
    (rLookupField fields name = none ↔
      ∀ kv, kv ∈ fields → kv.1 ≠ name) ∧
    (rLookupField fields name ≠ none ↔ name ∈ rMapKeys fields) ∧
    (rMapKeys fields).length = fields.length := by
  have hlook : ∀ (xs : List (List Nat × Nat)) (val : Nat),
      rLookupField xs name = some val → (name, val) ∈ xs := by
    intro xs val
    induction xs with
    | nil => intro h; simp [rLookupField] at h
    | cons kv rest ih =>
        intro h
        rcases kv with ⟨k, v⟩
        by_cases hk : k = name
        · simp only [rLookupField, hk, ite_true, Option.some.injEq] at h
          subst h
          subst hk
          simp
        · simp only [rLookupField, hk, ite_false] at h
          exact List.mem_cons_of_mem _ (ih h)
  have hnone : rLookupField fields name = none ↔
      ∀ kv, kv ∈ fields → kv.1 ≠ name := by
    induction fields with
    | nil => simp [rLookupField]
    | cons kv rest ih =>
        rcases kv with ⟨k, v⟩
        by_cases hk : k = name
        · constructor
          · intro h; simp [rLookupField, hk] at h
          · intro hall
            exact absurd hk (hall (k, v) (by simp))
        · simp only [rLookupField, hk, ite_false]
          constructor
          · intro h kv hmem
            rw [List.mem_cons] at hmem
            rcases hmem with hsame | hrest
            · subst hsame
              intro hq
              exact hk hq
            · exact ih.mp h kv hrest
          · intro hall
            exact ih.mpr (fun kv hmem => hall kv (List.mem_cons_of_mem _ hmem))
  have hmemKeys : rLookupField fields name ≠ none ↔ name ∈ rMapKeys fields := by
    have hsomemem : ∀ xs : List (List Nat × Nat),
        rLookupField xs name ≠ none → name ∈ rMapKeys xs := by
      intro xs
      induction xs with
      | nil => intro h; simp [rLookupField] at h
      | cons kv rest ih =>
          intro h
          rcases kv with ⟨k, v⟩
          by_cases hk : k = name
          · simp [rMapKeys, hk]
          · simp only [rLookupField, hk, ite_false] at h
            exact List.mem_cons_of_mem _ (ih h)
    have hmemSome : ∀ xs : List (List Nat × Nat),
        name ∈ rMapKeys xs → rLookupField xs name ≠ none := by
      intro xs
      induction xs with
      | nil => intro h; simp [rMapKeys] at h
      | cons kv rest ih =>
          intro h
          rcases kv with ⟨k, v⟩
          by_cases hk : k = name
          · simp [rLookupField, hk]
          · simp only [rMapKeys, List.map_cons, List.mem_cons] at h
            rcases h with hk' | hrest
            · exact absurd hk'.symm hk
            · simp only [rLookupField, hk, ite_false]
              exact ih hrest
    constructor
    · intro h; exact hsomemem fields h
    · intro h; exact hmemSome fields h
  refine ⟨hlook fields, hnone, hmemKeys, ?_⟩
  simp [rMapKeys]

end GoReflectMore

namespace GoAstMore

/-! ## `goast.x` - comment maps, filters, preorder helper -/

/-- Comment-group span used by `goast_new_comment_map`. -/
structure GCommentGroup where
  pos : Nat
  stop : Nat

/-- Parsed declaration spec categories modelled by
    `goast_filter_decl_specs` (`goast.x:1420-1465`). -/
inductive GSpec
  | importSpec
  | typeSpec (name : List Nat)
  | valueSpec (names : List (List Nat))
  deriving DecidableEq

/-- Declaration categories handled by the filter. -/
inductive GDecl
  | genDecl (tok : Nat) (specs : List GSpec)
  | funcDecl (name : List Nat)
  | otherDecl
  deriving DecidableEq

/-- Eligible comment-map children: `end <= comment pos`. -/
def gEligibleChildren (children : List (Nat × Nat)) (pos : Nat) :
    List (Nat × Nat) :=
  children.filter (fun p => decide (p.1 ≤ pos))

/-- Rightmost maximum-`end` selection over eligible children: compare the head
    against the best of the tail, keeping the tail candidate on ties. -/
def gMaxPair : List (Nat × Nat) → Option (Nat × Nat)
  | [] => none
  | p :: rest =>
      match gMaxPair rest with
      | none => some p
      | some q => if p.1 ≤ q.1 then some q else some p

/-- `goast_new_comment_map`'s per-group best child selection. -/
def gBestNode (children : List (Nat × Nat)) (pos : Nat) : Option Nat :=
  (gMaxPair (gEligibleChildren children pos)).map Prod.snd

/-- One comment-map entry per comment group (`entries.length` matches). -/
def gCommentMapEntries (children : List (Nat × Nat))
    (groups : List GCommentGroup) : List (Option Nat) :=
  groups.map (fun g => gBestNode children g.pos)

/-- Filter of `goast_filter_comment_groups` (`goast.x:1396-1404`). -/
def gFilterCommentGroups (keep : GCommentGroup → Bool)
    (gs : List GCommentGroup) : List GCommentGroup :=
  gs.filter (fun g => keep g)

/-- Filtered value names in a `ValueSpec`. -/
def gFilterNames (f : List Nat → Bool) (names : List (List Nat)) :
    List (List Nat) :=
  names.filter (fun n => f n)

/-- Specs surviving `goast_filter_decl_specs`: imports always dropped, type
    specs kept iff `f name`, value specs keep only `f`-matching names and are
    dropped when none remain. -/
def gFilterSpecs (f : List Nat → Bool) : List GSpec → List GSpec
  | [] => []
  | GSpec.importSpec :: rest => gFilterSpecs f rest
  | GSpec.typeSpec n :: rest =>
      if f n then GSpec.typeSpec n :: gFilterSpecs f rest
      else gFilterSpecs f rest
  | GSpec.valueSpec ns :: rest =>
      let ns' := gFilterNames f ns
      if ns' = [] then gFilterSpecs f rest
      else GSpec.valueSpec ns' :: gFilterSpecs f rest

/-- Declaration-level filter mirroring the `IMPORT` (75), `FuncDecl` and
    `GenDecl` branches of `goast_filter_decl_specs`. -/
def gFilterDeclSpecs (f : List Nat → Bool) : GDecl → GDecl × Bool
  | GDecl.genDecl tok specs =>
      if tok = 75 then (GDecl.genDecl tok specs, false)
      else if gFilterSpecs f specs = [] then (GDecl.genDecl tok specs, false)
      else (GDecl.genDecl tok (gFilterSpecs f specs), true)
  | GDecl.funcDecl name =>
      if f name then (GDecl.funcDecl name, true)
      else (GDecl.funcDecl name, false)
  | GDecl.otherDecl => (GDecl.otherDecl, false)

/-- File-level declaration filtering (`goast_filter_file`). -/
def gFilterFileDecls (f : List Nat → Bool) : List GDecl → List GDecl
  | [] => []
  | d :: rest =>
      if (gFilterDeclSpecs f d).2 then
        (gFilterDeclSpecs f d).1 :: gFilterFileDecls f rest
      else gFilterFileDecls f rest

theorem goastCommentMap_contract (children : List (Nat × Nat))
    (groups : List GCommentGroup) :
    (gCommentMapEntries children groups).length = groups.length ∧
    (∀ pos, gBestNode children pos = none ↔
        ∀ e i, (e, i) ∈ children → pos < e) ∧
    (∀ pos id, gBestNode children pos = some id →
        ∃ e, (e, id) ∈ children ∧ e ≤ pos ∧
          ∀ e' i', (e', i') ∈ children → e' ≤ pos → e' ≤ e) ∧
    (∀ pos, (∃ e i, (e, i) ∈ children ∧ e ≤ pos) →
        gBestNode children pos ≠ none) := by
  have hmax : ∀ (xs : List (Nat × Nat)),
      (match gMaxPair xs with
       | none => xs = []
       | some (re, ri) => (re, ri) ∈ xs ∧
           ∀ e i, (e, i) ∈ xs → e ≤ re) := by
    intro xs
    induction xs with
    | nil => simp [gMaxPair]
    | cons p rest ih =>
        rcases p with ⟨e, i⟩
        simp only [gMaxPair]
        cases hres : gMaxPair rest with
        | none =>
            rw [hres] at ih
            subst ih
            simp
        | some q =>
            rw [hres] at ih
            rcases ih with ⟨hmem, hmaxrest⟩
            rcases q with ⟨re, ri⟩
            dsimp only
            by_cases hle : e ≤ re
            · rw [ite_eq_left hle]
              refine ⟨?_, ?_⟩
              · rw [List.mem_cons]
                exact Or.inr hmem
              · intro e' i' hmem'
                rw [List.mem_cons] at hmem'
                rcases hmem' with hsame | hrest
                · injection hsame with he hi
                  subst he; subst hi
                  exact hle
                · exact hmaxrest e' i' hrest
            · have hlt : re < e := by omega
              rw [ite_eq_right hle]
              refine ⟨?_, ?_⟩
              · rw [List.mem_cons]
                exact Or.inl rfl
              · intro e' i' hmem'
                rw [List.mem_cons] at hmem'
                rcases hmem' with hsame | hrest
                · injection hsame with he hi
                  subst he; subst hi
                  omega
                · have := hmaxrest e' i' hrest
                  omega
  have helig : ∀ pos, gEligibleChildren children pos = [] ↔
      ∀ e i, (e, i) ∈ children → pos < e := by
    intro pos
    unfold gEligibleChildren
    rw [List.filter_eq_nil_iff]
    constructor
    · intro hall e i hmem
      have hnot := hall (e, i) hmem
      by_cases hle : e ≤ pos
      · have hdec : decide (e ≤ pos) = true := decide_eq_true hle
        exact absurd hdec hnot
      · omega
    · intro hall p hmem
      rcases p with ⟨e, i⟩
      intro hdec
      have hle := of_decide_eq_true hdec
      have hgt := hall e i hmem
      omega
  have hnone : ∀ pos, gBestNode children pos = none ↔
      gEligibleChildren children pos = [] := by
    intro pos
    unfold gBestNode
    cases hres : gMaxPair (gEligibleChildren children pos) with
    | none =>
        simp only [Option.map_none]
        constructor
        · intro _
          have hx := hmax (gEligibleChildren children pos)
          rw [hres] at hx
          exact hx
        · intro _; exact trivial
    | some q =>
        simp only [Option.map_some]
        constructor
        · intro h; cases h
        · intro hnil
          have hx := hmax (gEligibleChildren children pos)
          rw [hres] at hx
          rcases hx with ⟨hmem, _⟩
          rw [hnil] at hmem
          exact absurd hmem (List.not_mem_nil)
  have hsome : ∀ pos re ri,
      gMaxPair (gEligibleChildren children pos) = some (re, ri) →
      (re, ri) ∈ gEligibleChildren children pos ∧
      ∀ e i, (e, i) ∈ gEligibleChildren children pos → e ≤ re := by
    intro pos re ri h
    have hx := hmax (gEligibleChildren children pos)
    rw [h] at hx
    exact hx
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [gCommentMapEntries]
  · intro pos
    rw [hnone pos, helig pos]
  · intro pos id h
    unfold gBestNode at h
    cases hres : gMaxPair (gEligibleChildren children pos) with
    | none =>
        rw [hres] at h
        simp at h
    | some q =>
        rw [hres] at h
        simp only [Option.map_some, Option.some.injEq] at h
        rcases q with ⟨re, ri⟩
        subst h
        rcases hsome pos re ri hres with ⟨hmem, hmaxrest⟩
        have heligMem := List.mem_filter.mp hmem
        refine ⟨re, heligMem.1, of_decide_eq_true heligMem.2, ?_⟩
        intro e' i' hmem' hle
        have helig' : (e', i') ∈ gEligibleChildren children pos := by
          unfold gEligibleChildren
          rw [List.mem_filter]
          exact ⟨hmem', decide_eq_true hle⟩
        exact hmaxrest e' i' helig'
  · intro pos hex hnone'
    have heligNonempty : gEligibleChildren children pos ≠ [] := by
      rcases hex with ⟨e, i, hmem, hle⟩
      intro hnil
      have : (e, i) ∈ gEligibleChildren children pos := by
        unfold gEligibleChildren
        rw [List.mem_filter]
        exact ⟨hmem, decide_eq_true hle⟩
      rw [hnil] at this
      exact absurd this (List.not_mem_nil)
    have heligEmpty := (hnone pos).mp hnone'
    exact heligNonempty heligEmpty

theorem goastFilterCommentGroups_contract (keep : GCommentGroup → Bool)
    (gs : List GCommentGroup) :
    (∀ g, g ∈ gFilterCommentGroups keep gs ↔ g ∈ gs ∧ keep g = true) ∧
    (gFilterCommentGroups keep gs).length ≤ gs.length ∧
    (gFilterCommentGroups keep gs = [] ↔
      ∀ g, g ∈ gs → keep g = false) := by
  unfold gFilterCommentGroups
  refine ⟨?_, ?_, ?_⟩
  · intro g; exact List.mem_filter
  · exact List.length_filter_le _ _
  · rw [List.filter_eq_nil_iff]
    constructor
    · intro hall g hmem
      have hnot := hall g hmem
      by_cases hb : keep g = true
      · exact absurd hb hnot
      · cases hv : keep g <;> simp_all
    · intro hall g hmem h
      exact absurd h (by simp [hall g hmem])

theorem goastFilterDeclSpecs_contract (f : List Nat → Bool)
    (tok : Nat) (specs : List GSpec) (name : List Nat) :
    gFilterDeclSpecs f (GDecl.genDecl 75 specs) =
      (GDecl.genDecl 75 specs, false) ∧
    gFilterDeclSpecs f (GDecl.funcDecl name) =
      (GDecl.funcDecl name, f name) ∧
    gFilterDeclSpecs f GDecl.otherDecl = (GDecl.otherDecl, false) ∧
    (tok ≠ 75 →
      let r := gFilterDeclSpecs f (GDecl.genDecl tok specs)
      (r.2 = true ↔ gFilterSpecs f specs ≠ []) ∧
      (r.2 = true → r.1 = GDecl.genDecl tok (gFilterSpecs f specs)) ∧
      (r.2 = false → r.1 = GDecl.genDecl tok specs)) ∧
    (∀ s ∈ gFilterSpecs f specs, s ≠ GSpec.importSpec) ∧
    (∀ s ∈ gFilterSpecs f specs, ∀ n, s = GSpec.typeSpec n → f n = true) ∧
    (∀ s ∈ gFilterSpecs f specs, ∀ ns, s = GSpec.valueSpec ns →
      ns ≠ [] ∧ ∀ n ∈ ns, f n = true) := by
  have hspecs : ∀ ss : List GSpec,
      (∀ s ∈ gFilterSpecs f ss, s ≠ GSpec.importSpec) ∧
      (∀ s ∈ gFilterSpecs f ss, ∀ n, s = GSpec.typeSpec n → f n = true) ∧
      (∀ s ∈ gFilterSpecs f ss, ∀ ns, s = GSpec.valueSpec ns →
        ns ≠ [] ∧ ∀ n ∈ ns, f n = true) := by
    intro ss
    induction ss with
    | nil => simp [gFilterSpecs]
    | cons s rest ih =>
        rcases ih with ⟨ih1, ih2, ih3⟩
        cases s with
        | importSpec =>
            simp only [gFilterSpecs]
            exact ⟨ih1, ih2, ih3⟩
        | typeSpec n =>
            simp only [gFilterSpecs]
            by_cases hn : f n = true
            · rw [ite_eq_left hn]
              refine ⟨?_, ?_, ?_⟩
              · intro x hx
                rw [List.mem_cons] at hx
                rcases hx with hx | hx
                · subst hx; intro h; cases h
                · exact ih1 x hx
              · intro x hx n' hn'
                rw [List.mem_cons] at hx
                rcases hx with hx | hx
                · subst hx; injection hn' with hnn; subst hnn; exact hn
                · exact ih2 x hx n' hn'
              · intro x hx ns hns
                rw [List.mem_cons] at hx
                rcases hx with hx | hx
                · subst hx; cases hns
                · exact ih3 x hx ns hns
            · have hnf : f n = false := by cases hb : f n <;> simp_all
              rw [ite_eq_right (by simp [hnf])]
              exact ⟨ih1, ih2, ih3⟩
        | valueSpec ns =>
            simp only [gFilterSpecs]
            by_cases hempty : gFilterNames f ns = []
            · rw [ite_eq_left hempty]
              exact ⟨ih1, ih2, ih3⟩
            · rw [ite_eq_right hempty]
              refine ⟨?_, ?_, ?_⟩
              · intro x hx
                rw [List.mem_cons] at hx
                rcases hx with hx | hx
                · subst hx; intro h; cases h
                · exact ih1 x hx
              · intro x hx n' hn'
                rw [List.mem_cons] at hx
                rcases hx with hx | hx
                · subst hx; cases hn'
                · exact ih2 x hx n' hn'
              · intro x hx ns' hns'
                rw [List.mem_cons] at hx
                rcases hx with hx | hx
                · subst hx
                  injection hns' with hnames
                  subst hnames
                  exact ⟨hempty, by
                    intro n hn
                    exact (List.mem_filter.mp hn).2⟩
                · exact ih3 x hx ns' hns'
  rcases hspecs specs with ⟨hs1, hs2, hs3⟩
  refine ⟨?_, ?_, ?_, ?_, hs1, hs2, hs3⟩
  · unfold gFilterDeclSpecs
    dsimp only
    rw [ite_eq_left (by decide : (75 : Nat) = 75)]
  · unfold gFilterDeclSpecs
    dsimp only
    by_cases h : f name = true
    · rw [ite_eq_left h]; simp [h]
    · have hf : f name = false := by cases hb : f name <;> simp_all
      rw [ite_eq_right (by simp [hf])]
      simp [hf]
  · rfl
  · intro htok
    unfold gFilterDeclSpecs
    dsimp only
    have hfalse : ¬ (tok = 75) := htok
    rw [ite_eq_right hfalse]
    by_cases hempty : gFilterSpecs f specs = []
    · rw [ite_eq_left hempty]
      refine ⟨?_, ?_, ?_⟩
      · simp [hempty]
      · intro h; simp at h
      · intro _; rfl
    · rw [ite_eq_right hempty]
      refine ⟨?_, ?_, ?_⟩
      · simp [hempty]
      · intro _; rfl
      · intro h; simp at h

theorem goastFilterFile_contract (f : List Nat → Bool) (decls : List GDecl) :
    (gFilterFileDecls f decls).length ≤ decls.length ∧
    (gFilterFileDecls f decls = [] ↔
      ∀ d, d ∈ decls → (gFilterDeclSpecs f d).2 = false) ∧
    (∀ d', d' ∈ gFilterFileDecls f decls →
      ∃ d, d ∈ decls ∧ (gFilterDeclSpecs f d).2 = true ∧
        d' = (gFilterDeclSpecs f d).1) ∧
    (decide (gFilterFileDecls f decls ≠ []) = true ↔
      ∃ d, d ∈ decls ∧ (gFilterDeclSpecs f d).2 = true) := by
  induction decls with
  | nil =>
      simp [gFilterFileDecls]
  | cons d rest ih =>
      rcases ih with ⟨ihlen, ihnil, ihmem, ihhas⟩
      unfold gFilterFileDecls
      by_cases hkeep : (gFilterDeclSpecs f d).2 = true
      · rw [ite_eq_left hkeep]
        simp only [List.length_cons]
        refine ⟨?_, ?_, ?_, ?_⟩
        · omega
        · constructor
          · intro h; simp at h
          · intro hall
            exact absurd hkeep (by
              have := hall d (by simp)
              rw [this]; simp)
        · intro d' hmem
          rw [List.mem_cons] at hmem
          rcases hmem with hsame | hrest
          · subst hsame
            exact ⟨d, by simp, hkeep, rfl⟩
          · rcases ihmem d' hrest with ⟨x, hx, hk, heq⟩
            exact ⟨x, by simp [hx], hk, heq⟩
        · constructor
          · intro h
            exact ⟨d, by simp, hkeep⟩
          · intro hex; rfl
      · have hfalse : (gFilterDeclSpecs f d).2 = false := by
          cases hv : (gFilterDeclSpecs f d).2 <;> simp_all
        rw [ite_eq_right (by simp [hfalse])]
        refine ⟨?_, ?_, ?_, ?_⟩
        · simp only [List.length_cons]; omega
        · constructor
          · intro h
            intro x hx
            rw [List.mem_cons] at hx
            rcases hx with hsame | hrest
            · subst hsame; exact hfalse
            · exact ihnil.mp h x hrest
          · intro hall
            exact ihnil.mpr (fun x hx => hall x (by simp [hx]))
        · intro d' hmem
          rcases ihmem d' hmem with ⟨x, hx, hk, heq⟩
          exact ⟨x, by simp [hx], hk, heq⟩
        · constructor
          · intro h
            rcases (by
              have hne : gFilterFileDecls f rest ≠ [] := by
                simpa using h
              exact ihhas.mp (decide_eq_true hne)) with ⟨x, hx, hk⟩
            exact ⟨x, by simp [hx], hk⟩
          · intro hex
            rcases hex with ⟨x, hx, hk⟩
            rw [List.mem_cons] at hx
            rcases hx with hsame | hrest
            · subst hsame; exact absurd hk (by simp [hfalse])
            · have := ihhas.mpr ⟨x, hrest, hk⟩
              exact decide_eq_true (by
                intro hnil
                have hfalsex := ihnil.mp hnil x hrest
                rw [hk] at hfalsex
                cases hfalsex)

end GoAstMore

namespace GoScannerMore

/-! ## `goscanner.x` - error strings/list join/sort and operator scan -/

/-- `goscanner_error_string` (`goscanner.x:461-463`): `"scanner: " + msg`. -/
def gErrorString (msg : List Nat) : List Nat :=
  strC "scanner: " ++ msg

/-- Accumulator for `goscanner_error_list_error` (`goscanner.x:469-478`):
    messages joined by `'\n'`; the empty list yields the empty string. -/
def gJoinMsgsAux (first : List Nat) : List (List Nat) → List Nat
  | [] => first
  | next :: rest => first ++ [10] ++ gJoinMsgsAux next rest

def gJoinMsgs : List (List Nat) → List Nat
  | [] => []
  | m :: rest => gJoinMsgsAux m rest

/-- `goscanner_error_list_add`/`reset` on the message list. -/
def gErrAdd (items : List (List Nat)) (msg : List Nat) :
    List (List Nat) :=
  items ++ [msg]

def gErrReset : List (List Nat) := []

/-- Stable insertion sort by the error position only, mirroring the
    `j > 0 and value.pos < items[j-1].pos` loop of
    `goscanner_error_list_sort` (`goscanner.x:510-522`). -/
def gInsertErr (e : Nat × List Nat) :
    List (Nat × List Nat) → List (Nat × List Nat)
  | [] => [e]
  | f :: rest =>
      if e.1 < f.1 then e :: f :: rest
      else f :: gInsertErr e rest

def gSortErrs : List (Nat × List Nat) → List (Nat × List Nat)
  | [] => []
  | e :: rest => gInsertErr e (gSortErrs rest)

/-- Token ids matching `gotoken` (`tokenNamesL` numbering). -/
def gTokIllegal : Nat := 0
def gTokAdd : Nat := 12
def gTokAnd : Nat := 17
def gTokOr : Nat := 18
def gTokShl : Nat := 20
def gTokShr : Nat := 21
def gTokAndNot : Nat := 22
def gTokAddAssign : Nat := 23
def gTokAndAssign : Nat := 28
def gTokOrAssign : Nat := 29
def gTokShlAssign : Nat := 31
def gTokShrAssign : Nat := 32
def gTokAndNotAssign : Nat := 33
def gTokLand : Nat := 34
def gTokLor : Nat := 35
def gTokArrow : Nat := 36
def gTokInc : Nat := 37
def gTokEql : Nat := 39
def gTokLss : Nat := 40
def gTokGtr : Nat := 41
def gTokLeq : Nat := 45
def gTokGeq : Nat := 46
def gTokDefine : Nat := 47
def gTokEllipsis : Nat := 48
def gTokPeriod : Nat := 53

/-- Maximal-munch model of `goscanner_scan_operator` for the prefix
    operator table (`goscanner.x:222-315`), returning `(token, consumed)`.
    Characters outside the modelled multi-character set yield `ILLEGAL`. -/
def gScanOp : List Nat → Nat × Nat
  | [] => (gTokIllegal, 0)
  | c :: rest =>
      match c with
      | 43 => -- '+'
          match rest with
          | 43 :: _ => (gTokInc, 2)
          | 61 :: _ => (gTokAddAssign, 2)
          | _ => (gTokAdd, 1)
      | 38 => -- '&'
          match rest with
          | 38 :: _ => (gTokLand, 2)
          | 94 :: r2 =>
              match r2 with
              | 61 :: _ => (gTokAndNotAssign, 3)
              | _ => (gTokAndNot, 2)
          | 61 :: _ => (gTokAndAssign, 2)
          | _ => (gTokAnd, 1)
      | 124 => -- '|'
          match rest with
          | 124 :: _ => (gTokLor, 2)
          | 61 :: _ => (gTokOrAssign, 2)
          | _ => (gTokOr, 1)
      | 60 => -- '<'
          match rest with
          | 60 :: r2 =>
              match r2 with
              | 61 :: _ => (gTokShlAssign, 3)
              | _ => (gTokShl, 2)
          | 45 :: _ => (gTokArrow, 2)
          | 61 :: _ => (gTokLeq, 2)
          | _ => (gTokLss, 1)
      | 62 => -- '>'
          match rest with
          | 62 :: r2 =>
              match r2 with
              | 61 :: _ => (gTokShrAssign, 3)
              | _ => (gTokShr, 2)
          | 61 :: _ => (gTokGeq, 2)
          | _ => (gTokGtr, 1)
      | 61 => -- '='
          match rest with
          | 61 :: _ => (gTokEql, 2)
          | _ => (5, 1) -- ASSIGN
      | 58 => -- ':'
          match rest with
          | 61 :: _ => (gTokDefine, 2)
          | _ => (58, 1) -- COLON
      | 46 => -- '.'
          match rest with
          | 46 :: 46 :: _ => (gTokEllipsis, 3)
          | _ => (gTokPeriod, 1)
      | _ => (gTokIllegal, 1)

theorem goscannerErrorString_contract (msg : List Nat) :
    gErrorString msg = strC "scanner: " ++ msg ∧
    (gErrorString msg).length = msg.length + 9 ∧
    (∀ pre, pre = gErrorString msg →
      (∃ rest, pre = strC "scanner: " ++ rest)) := by
  refine ⟨rfl, ?_, ?_⟩
  · unfold gErrorString
    simp [strC]
  · intro pre hpre
    subst hpre
    exact ⟨msg, rfl⟩

theorem goscannerErrorJoin_contract (m n : List Nat) (rest : List (List Nat)) :
    gJoinMsgs [] = [] ∧
    gJoinMsgs [m] = m ∧
    gJoinMsgs (m :: n :: rest) = m ++ [10] ++ gJoinMsgs (n :: rest) ∧
    m.length ≤ (gJoinMsgs (m :: rest)).length ∧
    (gErrAdd (gErrReset) m) = [m] ∧
    (gErrAdd (gErrAdd gErrReset m) n).length = 2 ∧
    (gErrAdd rest m).length = rest.length + 1 := by
  refine ⟨rfl, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · rfl
  · rfl
  · have hauxLen : ∀ (f : List Nat) (r : List (List Nat)),
        f.length ≤ (gJoinMsgsAux f r).length := by
      intro f r
      induction r generalizing f with
      | nil => simp [gJoinMsgsAux]
      | cons x xs ih =>
          simp only [gJoinMsgsAux]
          simp only [List.length_append, List.length_cons]
          omega
    exact hauxLen m rest
  · simp [gErrAdd, gErrReset]
  · simp [gErrAdd, gErrReset]
  · simp [gErrAdd]

theorem goscannerErrorSort_contract (l : List (Nat × List Nat)) :
    (gSortErrs l).length = l.length ∧
    (∀ x, x ∈ gSortErrs l ↔ x ∈ l) ∧
    List.Pairwise (fun a b : Nat × List Nat => a.1 ≤ b.1) (gSortErrs l) := by
  have hInsMem : ∀ (e : Nat × List Nat) (xs : List (Nat × List Nat))
      (x : Nat × List Nat),
      x ∈ gInsertErr e xs ↔ x = e ∨ x ∈ xs := by
    intro e xs x
    induction xs with
    | nil => simp [gInsertErr]
    | cons f ys ih =>
        simp only [gInsertErr]
        by_cases h : e.1 < f.1
        · rw [ite_eq_left h]
          simp only [List.mem_cons]
        · rw [ite_eq_right h]
          simp only [List.mem_cons, ih]
          constructor
          · intro hx
            rcases hx with hx | hx | hx
            · exact Or.inr (Or.inl hx)
            · exact Or.inl hx
            · exact Or.inr (Or.inr hx)
          · intro hx
            rcases hx with hx | hx | hx
            · exact Or.inr (Or.inl hx)
            · exact Or.inl hx
            · exact Or.inr (Or.inr hx)
  have hInsLen : ∀ (e : Nat × List Nat) (xs : List (Nat × List Nat)),
      (gInsertErr e xs).length = xs.length + 1 := by
    intro e xs
    induction xs with
    | nil => simp [gInsertErr]
    | cons f ys ih =>
        simp only [gInsertErr]
        by_cases h : e.1 < f.1
        · rw [ite_eq_left h]; simp
        · rw [ite_eq_right h]; simp [List.length_cons, ih]
  have hInsSorted : ∀ (e : Nat × List Nat) (xs : List (Nat × List Nat)),
      List.Pairwise (fun a b : Nat × List Nat => a.1 ≤ b.1) xs →
      List.Pairwise (fun a b : Nat × List Nat => a.1 ≤ b.1) (gInsertErr e xs) := by
    intro e xs
    induction xs with
    | nil => intro _; simp [gInsertErr]
    | cons f ys ih =>
        intro hs
        rw [List.pairwise_cons] at hs
        rcases hs with ⟨hall, hpw⟩
        simp only [gInsertErr]
        by_cases h : e.1 < f.1
        · rw [ite_eq_left h]
          rw [List.pairwise_cons]
          constructor
          · intro a ha
            rw [List.mem_cons] at ha
            rcases ha with rfl | ha'
            · omega
            · exact Nat.le_of_lt (Nat.lt_of_lt_of_le h (hall a ha'))
          · rw [List.pairwise_cons]
            exact ⟨hall, hpw⟩
        · rw [ite_eq_right h]
          rw [List.pairwise_cons]
          constructor
          · intro a ha
            rw [hInsMem] at ha
            rcases ha with rfl | ha'
            · omega
            · exact hall a ha'
          · exact ih hpw
  have hSortMem : ∀ (xs : List (Nat × List Nat)) (x : Nat × List Nat),
      x ∈ gSortErrs xs ↔ x ∈ xs := by
    intro xs x
    induction xs with
    | nil => simp [gSortErrs]
    | cons e ys ih =>
        simp only [gSortErrs]
        rw [hInsMem]
        simp only [List.mem_cons]
        constructor
        · intro hx
          rcases hx with hx | hx
          · exact Or.inl hx
          · exact Or.inr (ih.mp hx)
        · intro hx
          rcases hx with hx | hx
          · exact Or.inl hx
          · exact Or.inr (ih.mpr hx)
  have hSortSorted : ∀ (xs : List (Nat × List Nat)),
      List.Pairwise (fun a b : Nat × List Nat => a.1 ≤ b.1) (gSortErrs xs) := by
    intro xs
    induction xs with
    | nil => simp [gSortErrs]
    | cons e ys ih =>
        simp only [gSortErrs]
        exact hInsSorted e (gSortErrs ys) ih
  have hSortLen : (gSortErrs l).length = l.length := by
    induction l with
    | nil => simp [gSortErrs]
    | cons e ys ih =>
        simp only [gSortErrs]
        rw [hInsLen]
        simp only [List.length_cons, ih]
  exact ⟨hSortLen, hSortMem l, hSortSorted l⟩

theorem goscannerScanOp_contract :
    gScanOp [43, 43] = (gTokInc, 2) ∧
    gScanOp [43, 61] = (gTokAddAssign, 2) ∧
    gScanOp [38, 38] = (gTokLand, 2) ∧
    gScanOp [38, 94, 61] = (gTokAndNotAssign, 3) ∧
    gScanOp [38, 94, 32] = (gTokAndNot, 2) ∧
    gScanOp [38, 61] = (gTokAndAssign, 2) ∧
    gScanOp [124, 124] = (gTokLor, 2) ∧
    gScanOp [60, 60, 61] = (gTokShlAssign, 3) ∧
    gScanOp [60, 60, 32] = (gTokShl, 2) ∧
    gScanOp [60, 45] = (gTokArrow, 2) ∧
    gScanOp [60, 61] = (gTokLeq, 2) ∧
    gScanOp [62, 62, 61] = (gTokShrAssign, 3) ∧
    gScanOp [62, 62] = (gTokShr, 2) ∧
    gScanOp [62, 61] = (gTokGeq, 2) ∧
    gScanOp [61, 61] = (gTokEql, 2) ∧
    gScanOp [58, 61] = (gTokDefine, 2) ∧
    gScanOp [46, 46, 46] = (gTokEllipsis, 3) ∧
    gScanOp [46, 46] = (gTokPeriod, 1) ∧
    gScanOp [] = (gTokIllegal, 0) := by decide

end GoScannerMore

namespace GoParserMore

/-! ## `goparser.x` - expect control flow, tokenizer split, shapes -/

def gpEOF : Int := 1
def gpCommentTok : Int := 2
def gpIdentTok : Int := 4
def gpLParenTok : Int := 49
def gpPeriodTok : Int := 53

/-- Token record with the fields needed by `expect`. -/
structure GTok where
  tok : Int
  pos : Nat
  lit : List Nat

/-- Parser state: token array, current index, first-failure flag/message. -/
structure GPState where
  tokens : List GTok
  index : Nat
  failed : Bool
  message : List Nat

/-- Model subset of `gotoken.token_string` used in error messages. -/
def gTokName : Int → List Nat
  | 0 => strC "ILLEGAL"
  | 1 => strC "EOF"
  | 4 => strC "Ident"
  | 49 => strC "("
  | 54 => strC ")"
  | _ => strC "token"

def gTokAt (st : GPState) (offset : Nat) : Int :=
  match st.tokens[st.index + offset]? with
  | some t => t.tok
  | none => gpEOF

def gPosAt (st : GPState) (offset : Nat) : Nat :=
  match st.tokens[st.index + offset]? with
  | some t => t.pos
  | none => 0

def gFail (st : GPState) (msg : List Nat) : GPState :=
  if st.failed then st else { st with failed := true, message := msg }

def gAdvance (st : GPState) : GTok × GPState :=
  match st.tokens[st.index]? with
  | some t => (t, { st with index := st.index + 1 })
  | none => ({ tok := gpEOF, pos := 0, lit := [] },
      { st with index := st.index + 1 })

/-- Error message construction of `goparser_expect`
    (`goparser.x:109-116`). -/
def gExpectMsg (what : List Nat) (found : Int) (pos : Nat) : List Nat :=
  strC "expected " ++ what ++ strC ", found " ++ gTokName found ++
    strC " at offset " ++ strC (toString pos)

/-- `goparser_expect`: on match advance and return the token; on mismatch
    record `"expected ..., found ... at offset ..."` and return a dummy
    token of the expected kind. -/
def gExpect (tok : Int) (what : List Nat) (st : GPState) :
    GTok × GPState :=
  if gTokAt st 0 = tok then gAdvance st
  else
    let found := gTokAt st 0
    let pos := gPosAt st 0
    let st' := gFail st (gExpectMsg what found pos)
    ({ tok := tok, pos := 0, lit := [] }, st')

/-- Tokenization loop of `goparser_tokenize` (`goparser.x:50-68`): stops at
    EOF, routes COMMENT tokens into comment groups, keeps the rest.  Scanner
    positions are abstracted; pair `(tok, literal)` suffices for the laws. -/
def gTokenize : List (Int × List Nat) →
    List (Int × List Nat) × List (List Nat)
  | [] => ([], [])
  | (t, lit) :: rest =>
      if t = gpEOF then ([], [])
      else if t = gpCommentTok then
        let r := gTokenize rest
        (r.1, lit :: r.2)
      else
        let r := gTokenize rest
        ((t, lit) :: r.1, r.2)

/-- Shape of `goparser_parse_results` (`goparser.x:401-412`): parenthesized
    parameter list, single unparenthesized result, or no results. -/
inductive GResultsShape
  | none
  | params
  | single
  deriving DecidableEq

def gResultsShape (tok : Int) (typeStart : Bool) : GResultsShape :=
  if tok = gpLParenTok then GResultsShape.params
  else if typeStart then GResultsShape.single
  else GResultsShape.none

/-- Alias classification of `goparser_parse_import_spec`
    (`goparser.x:479-491`). -/
inductive GImportAlias
  | none
  | ident (name : List Nat)
  | dot
  deriving DecidableEq

def gImportAlias (tok : Int) (lit : List Nat) : GImportAlias :=
  if tok = gpIdentTok then GImportAlias.ident lit
  else if tok = gpPeriodTok then GImportAlias.dot
  else GImportAlias.none

/-- `ValueEnd`/`EndPos` arithmetic of import specs. -/
def gImportEnd (pos : Nat) (lit : List Nat) : Nat :=
  pos + lit.length

theorem goparserExpect_contract (st : GPState) (t : GTok) (tok : Int)
    (what : List Nat) (hidx : st.tokens[st.index]? = some t) :
    (t.tok = tok →
      (gExpect tok what st).1 = t ∧
      (gExpect tok what st).2.index = st.index + 1 ∧
      (gExpect tok what st).2.failed = st.failed ∧
      (gExpect tok what st).2.message = st.message) ∧
    (t.tok ≠ tok →
      (gExpect tok what st).1 = { tok := tok, pos := 0, lit := [] } ∧
      (gExpect tok what st).2.index = st.index ∧
      (gExpect tok what st).2.failed = true ∧
      (gExpect tok what st).2.message =
        (if st.failed then st.message
         else gExpectMsg what t.tok t.pos)) ∧
    (st.failed = true →
      (gExpect tok what st).2.failed = true ∧
      (gExpect tok what st).2.message = st.message) := by
  have htokAt : gTokAt st 0 = t.tok := by
    unfold gTokAt
    simp [hidx]
  have hposAt : gPosAt st 0 = t.pos := by
    unfold gPosAt
    simp [hidx]
  have hadv : gAdvance st = (t, { st with index := st.index + 1 }) := by
    unfold gAdvance
    simp [hidx]
  refine ⟨?_, ?_, ?_⟩
  · intro hsame
    unfold gExpect
    rw [htokAt]
    rw [ite_eq_left hsame]
    rw [hadv]
    dsimp only
    exact ⟨rfl, rfl, rfl, rfl⟩
  · intro hne
    unfold gExpect
    rw [htokAt]
    rw [ite_eq_right hne]
    dsimp only
    rw [hposAt]
    by_cases hfail : st.failed = true
    · unfold gFail
      rw [ite_eq_left hfail]
      exact ⟨rfl, rfl, hfail, by simp [hfail]⟩
    · have hff : st.failed = false := by cases hb : st.failed <;> simp_all
      unfold gFail
      rw [ite_eq_right (by simp [hff])]
      dsimp only
      exact ⟨rfl, rfl, rfl, by simp [hff]⟩
  · intro hfail
    unfold gExpect
    by_cases hsame : gTokAt st 0 = tok
    · rw [ite_eq_left hsame]
      rw [hadv]
      dsimp only
      exact ⟨hfail, rfl⟩
    · rw [ite_eq_right hsame]
      dsimp only
      unfold gFail
      rw [ite_eq_left hfail]
      exact ⟨hfail, rfl⟩

theorem goparserTokenize_contract (items : List (Int × List Nat)) :
    let r := gTokenize items
    r.1.length + r.2.length ≤ items.length ∧
    (∀ x, x ∈ r.1 → x ∈ items ∧ x.1 ≠ gpEOF ∧ x.1 ≠ gpCommentTok) ∧
    (∀ c, c ∈ r.2 → ∃ x, x ∈ items ∧ x.1 = gpCommentTok ∧ x.2 = c) ∧
    ((∀ x, x ∈ items → x.1 ≠ gpEOF) →
      r.1.length + r.2.length = items.length) ∧
    (gTokenize [] = ([], [])) := by
  induction items with
  | nil => simp [gTokenize]
  | cons item rest ih =>
      rcases item with ⟨t, lit⟩
      unfold gTokenize
      dsimp only
      by_cases hEOF : t = gpEOF
      · rw [ite_eq_left hEOF]
        refine ⟨by simp, ?_, ?_, ?_, rfl⟩
        · intro x hx; simp at hx
        · intro c hc; simp at hc
        · intro hall
          exact absurd hEOF (hall (t, lit) (by simp))
      · rw [ite_eq_right hEOF]
        by_cases hCmt : t = gpCommentTok
        · rw [ite_eq_left hCmt]
          dsimp only
          rcases ih with ⟨ihle, ihtok, ihcmt, iheq, _⟩
          refine ⟨?_, ?_, ?_, ?_, rfl⟩
          · simp only [List.length_cons]
            omega
          · intro x hx
            rcases ihtok x hx with ⟨hxmem, h1, h2⟩
            exact ⟨by simp [hxmem], h1, h2⟩
          · intro c hc
            rw [List.mem_cons] at hc
            rcases hc with hc | hc
            · exact ⟨(t, lit), by simp, hCmt, hc.symm⟩
            · rcases ihcmt c hc with ⟨x, hx, h1, h2⟩
              exact ⟨x, by simp [hx], h1, h2⟩
          · intro hall
            have hrest : ∀ x, x ∈ rest → x.1 ≠ gpEOF := by
              intro x hx
              exact hall x (by simp [hx])
            have heq := iheq hrest
            simp only [List.length_cons]
            omega
        · rw [ite_eq_right hCmt]
          dsimp only
          rcases ih with ⟨ihle, ihtok, ihcmt, iheq, _⟩
          refine ⟨?_, ?_, ?_, ?_, rfl⟩
          · simp only [List.length_cons, List.length_cons]
            omega
          · intro x hx
            rw [List.mem_cons] at hx
            rcases hx with hx | hx
            · subst hx
              exact ⟨by simp, hEOF, hCmt⟩
            · rcases ihtok x hx with ⟨hxmem, h1, h2⟩
              exact ⟨by simp [hxmem], h1, h2⟩
          · intro c hc
            rcases ihcmt c hc with ⟨x, hx, h1, h2⟩
            exact ⟨x, by simp [hx], h1, h2⟩
          · intro hall
            have hrest : ∀ x, x ∈ rest → x.1 ≠ gpEOF := by
              intro x hx
              exact hall x (by simp [hx])
            have heq := iheq hrest
            simp only [List.length_cons]
            omega

theorem goparserParseResults_contract (tok : Int) (typeStart : Bool) :
    (gResultsShape tok typeStart = GResultsShape.params ↔
      tok = gpLParenTok) ∧
    (gResultsShape tok typeStart = GResultsShape.single ↔
      tok ≠ gpLParenTok ∧ typeStart = true) ∧
    (gResultsShape tok typeStart = GResultsShape.none ↔
      tok ≠ gpLParenTok ∧ typeStart = false) := by
  unfold gResultsShape
  by_cases hlp : tok = gpLParenTok
  · rw [ite_eq_left hlp]
    refine ⟨?_, ?_, ?_⟩
    · constructor
      · intro _; exact hlp
      · intro _; rfl
    · constructor
      · intro h; cases h
      · intro h; exact absurd hlp h.1
    · constructor
      · intro h; cases h
      · intro h; exact absurd hlp h.1
  · rw [ite_eq_right hlp]
    by_cases hts : typeStart = true
    · rw [ite_eq_left hts]
      refine ⟨?_, ?_, ?_⟩
      · constructor
        · intro h; cases h
        · intro h; exact absurd h hlp
      · constructor
        · intro _; exact ⟨hlp, hts⟩
        · intro _; rfl
      · constructor
        · intro h; cases h
        · intro h
          rw [h.2] at hts
          cases hts
    · have htf : typeStart = false := by cases typeStart <;> simp_all
      rw [ite_eq_right (by simp [htf])]
      refine ⟨?_, ?_, ?_⟩
      · constructor
        · intro h; cases h
        · intro h; exact absurd h hlp
      · constructor
        · intro h; cases h
        · intro h
          exact (hts h.2).elim
      · constructor
        · intro _; exact ⟨hlp, htf⟩
        · intro _; rfl

theorem goparserImportSpec_contract (pos : Nat) (lit : List Nat)
    (tok : Int) :
    gImportEnd pos lit = pos + lit.length ∧
    pos ≤ gImportEnd pos lit ∧
    (gImportAlias tok lit = GImportAlias.ident lit ↔ tok = gpIdentTok) ∧
    (gImportAlias tok lit = GImportAlias.dot ↔
      tok ≠ gpIdentTok ∧ tok = gpPeriodTok) ∧
    (gImportAlias tok lit = GImportAlias.none ↔
      tok ≠ gpIdentTok ∧ tok ≠ gpPeriodTok) := by
  unfold gImportEnd
  refine ⟨rfl, by omega, ?_, ?_, ?_⟩
  · unfold gImportAlias
    by_cases hid : tok = gpIdentTok
    · rw [ite_eq_left hid]
      constructor
      · intro _; exact hid
      · intro _; rfl
    · rw [ite_eq_right hid]
      by_cases hper : tok = gpPeriodTok
      · rw [ite_eq_left hper]
        constructor
        · intro h; cases h
        · intro h; exact (hid h).elim
      · rw [ite_eq_right hper]
        constructor
        · intro h; cases h
        · intro h; exact (hid h).elim
  · unfold gImportAlias
    by_cases hid : tok = gpIdentTok
    · rw [ite_eq_left hid]
      constructor
      · intro h; cases h
      · intro h; exact absurd hid h.1
    · rw [ite_eq_right hid]
      by_cases hper : tok = gpPeriodTok
      · rw [ite_eq_left hper]
        constructor
        · intro _; exact ⟨hid, hper⟩
        · intro _; rfl
      · rw [ite_eq_right hper]
        constructor
        · intro h; cases h
        · intro h; exact absurd h.2 hper
  · unfold gImportAlias
    by_cases hid : tok = gpIdentTok
    · rw [ite_eq_left hid]
      constructor
      · intro h; cases h
      · intro h; exact absurd hid h.1
    · rw [ite_eq_right hid]
      by_cases hper : tok = gpPeriodTok
      · rw [ite_eq_left hper]
        constructor
        · intro h; cases h
        · intro h; exact absurd hper h.2
      · rw [ite_eq_right hper]
        constructor
        · intro _; exact ⟨hid, hper⟩
        · intro _; rfl

end GoParserMore


namespace GoFstestMore

/-! ## `gofstest.x` - path split, child segment, prefix scan, pattern check -/

/-- Slash-splitting loop of `gofstest_split_slash` (`gofstest.x:191-206`).
    The accumulator is reversed on emission so segments keep input order. -/
def gfsSplitSlashAux (cur : List Nat) : List Nat → List (List Nat)
  | [] => [cur.reverse]
  | c :: rest =>
      if c = 47 then cur.reverse :: gfsSplitSlashAux [] rest
      else gfsSplitSlashAux (c :: cur) rest

def gfsSplitSlash (xs : List Nat) : List (List Nat) :=
  gfsSplitSlashAux [] xs

/-- `gofstest_split_compat` (`gofstest.x:184-189`): `"."` is kept as one
    segment, otherwise slash split. -/
def gfsSplitCompat (text : List Nat) : List (List Nat) :=
  if text = [46] then [[46]] else gfsSplitSlash text

/-- First path segment after a directory prefix and whether a slash followed
    it (`gofstest_list_dir`'s `rest` scan, `gofstest.x:275-290`). -/
def gfsFirstSegment : List Nat → List Nat × Bool
  | [] => ([], false)
  | c :: rest =>
      if c = 47 then ([], true)
      else
        let r := gfsFirstSegment rest
        (c :: r.1, r.2)

/-- Prefix test matching `gofstest_starts_with` (`gofstest.x:224-238`). -/
def gfsStartsWith (text pre : List Nat) : Bool :=
  decide (pre.length ≤ text.length ∧ text.take pre.length = pre)

/-- Scan of keys for a child prefix. -/
def gfsExistsWithPrefix (pre : List Nat) : List (List Nat) → Bool
  | [] => false
  | k :: rest =>
      if gfsStartsWith k pre then true
      else gfsExistsWithPrefix pre rest

/-- `gofstest_has_child_prefix` (`gofstest.x:208-222`): for `"."` any key
    counts; otherwise a key must start with `name ++ "/"`. -/
def gfsHasChildPrefix (keys : List (List Nat)) (name : List Nat) : Bool :=
  if name = [46] then decide (keys ≠ [])
  else gfsExistsWithPrefix (name ++ [47]) keys

/-- Pattern validator loop of `gofstest_pattern_valid`
    (`gofstest.x:601-630`), with `inClass` state. -/
def gfsPatternOkAux : Bool → List Nat → Bool
  | inClass, [] => !inClass
  | inClass, c :: rest =>
      if c = 92 then
        match rest with
        | [] => false
        | _ :: rest' => gfsPatternOkAux inClass rest'
      else if c = 91 then
        if inClass then false else gfsPatternOkAux true rest
      else if c = 93 then
        if inClass then gfsPatternOkAux false rest else false
      else gfsPatternOkAux inClass rest

def gfsPatternOk (p : List Nat) : Bool :=
  p ≠ [] && gfsPatternOkAux false p

theorem gofstestSplitCompat_contract (text : List Nat) :
    gfsSplitCompat [46] = [[46]] ∧
    (text ≠ [46] → gfsSplitCompat text = gfsSplitSlash text) ∧
    (∀ (cur rest : List Nat), 47 ∉ rest →
      gfsSplitSlashAux cur rest = [cur.reverse ++ rest]) ∧
    (∀ rest : List Nat, 47 ∉ rest → gfsSplitSlash rest = [rest]) ∧
    gfsSplitSlash [97, 47, 98] = [[97], [98]] ∧
    gfsSplitSlash [] = [[]] := by
  have haux : ∀ (cur rest : List Nat), 47 ∉ rest →
      gfsSplitSlashAux cur rest = [cur.reverse ++ rest] := by
    intro cur rest
    induction rest generalizing cur with
    | nil => simp [gfsSplitSlashAux]
    | cons c rest' ih =>
        intro hmem
        have hc : c ≠ 47 := by
          intro h; subst h; exact hmem (by simp)
        have hrest : 47 ∉ rest' := fun h => hmem (by simp [h])
        simp only [gfsSplitSlashAux]
        rw [ite_eq_right (by simpa using hc)]
        rw [ih (c :: cur) hrest]
        simp [List.reverse_cons, List.append_assoc]
  refine ⟨by decide, ?_, haux, ?_, by decide, by decide⟩
  · intro hne; unfold gfsSplitCompat; rw [ite_eq_right hne]
  · intro rest h; unfold gfsSplitSlash; exact haux [] rest h

theorem gofstestChildSegment_contract (rest : List Nat) :
    (47 ∉ rest → gfsFirstSegment rest = (rest, false)) ∧
    (∀ a b, 47 ∉ a → gfsFirstSegment (a ++ 47 :: b) = (a, true)) ∧
    ((gfsFirstSegment rest).2 = true ↔ 47 ∈ rest) := by
  have hno : ∀ r : List Nat, 47 ∉ r → gfsFirstSegment r = (r, false) := by
    intro r
    induction r with
    | nil => intro _; rfl
    | cons c r' ih =>
        intro hmem
        have hc : c ≠ 47 := by
          intro h; subst h; exact hmem (by simp)
        have hrest : 47 ∉ r' := fun h => hmem (by simp [h])
        simp only [gfsFirstSegment]
        rw [ite_eq_right (by simpa using hc)]
        rw [ih hrest]
  have hslash : ∀ (a b : List Nat), 47 ∉ a →
      gfsFirstSegment (a ++ 47 :: b) = (a, true) := by
    intro a
    induction a with
    | nil => intro b _; rfl
    | cons c a' ih =>
        intro b hmem
        have hc : c ≠ 47 := by
          intro h; subst h; exact hmem (by simp)
        have ha : 47 ∉ a' := fun h => hmem (by simp [h])
        simp only [List.cons_append, gfsFirstSegment]
        rw [ite_eq_right (by simpa using hc)]
        rw [ih b ha]
  have hflag : (gfsFirstSegment rest).2 = true ↔ 47 ∈ rest := by
    induction rest with
    | nil => simp [gfsFirstSegment]
    | cons c r' ih =>
        simp only [gfsFirstSegment]
        by_cases hc : c = 47
        · subst hc
          simp
        · rw [ite_eq_right (by simpa using hc)]
          dsimp only
          rw [ih]
          simp [show (47 : Nat) ≠ c from fun h => hc h.symm]
  exact ⟨hno rest, hslash, hflag⟩

theorem gofstestHasChildPrefix_contract (keys : List (List Nat))
    (name : List Nat) :
    (name = [46] →
      (gfsHasChildPrefix keys name = true ↔ keys ≠ [])) ∧
    (name ≠ [46] →
      (gfsHasChildPrefix keys name = true ↔
        ∃ k ∈ keys, (name ++ [47]).length ≤ k.length ∧
          k.take (name.length + 1) = name ++ [47])) ∧
    (∀ pre text, gfsStartsWith text pre = true ↔
      pre.length ≤ text.length ∧ text.take pre.length = pre) ∧
    (∀ pre text, gfsStartsWith text pre = true →
      ∃ rest, text = pre ++ rest) := by
  have hstarts : ∀ pre text, gfsStartsWith text pre = true ↔
      pre.length ≤ text.length ∧ text.take pre.length = pre := by
    intro pre text
    unfold gfsStartsWith
    simp [decide_eq_true_eq]
  have hexists : ∀ (ks : List (List Nat)) (pre : List Nat),
      gfsExistsWithPrefix pre ks = true ↔
        ∃ k ∈ ks, gfsStartsWith k pre = true := by
    intro ks pre
    induction ks with
    | nil => simp [gfsExistsWithPrefix]
    | cons k rest ih =>
        unfold gfsExistsWithPrefix
        by_cases hk : gfsStartsWith k pre = true
        · rw [ite_eq_left hk]
          constructor
          · intro _; exact ⟨k, by simp, hk⟩
          · intro _; rfl
        · rw [ite_eq_right (by simp [hk])]
          rw [ih]
          constructor
          · intro hex
            rcases hex with ⟨x, hx, hpx⟩
            exact ⟨x, by simp [hx], hpx⟩
          · intro hex
            rcases hex with ⟨x, hx, hpx⟩
            rw [List.mem_cons] at hx
            rcases hx with rfl | hx
            · exact absurd hpx hk
            · exact ⟨x, hx, hpx⟩
  refine ⟨?_, ?_, hstarts, ?_⟩
  · intro hdot
    unfold gfsHasChildPrefix
    rw [ite_eq_left hdot]
    constructor
    · intro h; exact of_decide_eq_true h
    · intro h; exact decide_eq_true h
  · intro hne
    unfold gfsHasChildPrefix
    rw [ite_eq_right hne]
    rw [hexists keys (name ++ [47])]
    constructor
    · intro hex
      rcases hex with ⟨k, hk, hpre⟩
      refine ⟨k, hk, ?_, ?_⟩
      · rw [hstarts] at hpre
        exact hpre.1
      · rw [hstarts] at hpre
        have hlen : (name ++ [47]).length = name.length + 1 := by simp
        rw [hlen] at hpre
        exact hpre.2
    · intro hex
      rcases hex with ⟨k, hk, hle, htake⟩
      refine ⟨k, hk, ?_⟩
      rw [hstarts]
      have hlen : (name ++ [47]).length = name.length + 1 := by simp
      rw [hlen] at hle ⊢
      exact ⟨hle, htake⟩
  · intro pre text hpre
    rw [hstarts] at hpre
    refine ⟨text.drop pre.length, ?_⟩
    have htake := List.take_append_drop pre.length text
    rw [hpre.2] at htake
    exact htake.symm

theorem gofstestPattern_contract :
    (∀ p : List Nat, p ≠ [] →
      (∀ c ∈ p, c ≠ 92 ∧ c ≠ 91 ∧ c ≠ 93) →
      gfsPatternOk p = true) ∧
    gfsPatternOk [] = false ∧
    gfsPatternOk [91, 97, 91, 98, 93] = false ∧
    gfsPatternOk [92, 91] = true ∧
    gfsPatternOk [97, 92] = false := by
  constructor
  · intro p hp hchars
    have haux : ∀ (inClass : Bool) (q : List Nat),
        (∀ c ∈ q, c ≠ 92 ∧ c ≠ 91 ∧ c ≠ 93) →
        inClass = false → gfsPatternOkAux inClass q = true := by
      intro inClass q
      induction q generalizing inClass with
      | nil =>
          intro _ hc
          cases inClass <;> simp [gfsPatternOkAux, hc]
      | cons c q' ih =>
          intro hchars' hc
          rcases hchars' c (by simp) with ⟨h1, h2, h3⟩
          unfold gfsPatternOkAux
          rw [ite_eq_right (show ¬ c = 92 from h1)]
          rw [ite_eq_right (show ¬ c = 91 from h2)]
          rw [ite_eq_right (show ¬ c = 93 from h3)]
          exact ih inClass (fun x hx => hchars' x (List.mem_cons_of_mem c hx)) hc
    unfold gfsPatternOk
    rw [Bool.and_eq_true]
    constructor
    · exact decide_eq_true hp
    · exact haux false p hchars rfl
  · decide

end GoFstestMore


namespace GotParseMore

/-! ## `gotparse.x` - numeric classes, complex split, chain add -/

/-- Clamp of `gotparse_number_uint64`: negative `int64` becomes `0`. -/
def gtpUintClamp (v : Int) : Int :=
  if v < 0 then 0 else v

/-- Suffix test used by `gotparse_number_is_complex`. -/
def gtpIsComplexText (text : List Nat) : Bool :=
  match text.getLast? with
  | some c => c = 105
  | none => false

/-- Shared gate of the three class predicates: nonempty and not imaginary. -/
def gtpClassPrefix (text : List Nat) : Bool :=
  text ≠ [] && !gtpIsComplexText text

/-- `gotparse_number_is_int` given an abstract integer parser. -/
def gtpIsIntWith (parseInt : List Nat → Option Int) (text : List Nat) : Bool :=
  gtpClassPrefix text && (parseInt text).isSome

/-- `gotparse_number_is_uint`: parse succeeds and value is non-negative. -/
def gtpIsUintWith (parseInt : List Nat → Option Int) (text : List Nat) : Bool :=
  gtpClassPrefix text &&
    match parseInt text with
    | some v => decide (0 ≤ v)
    | none => false

/-- `gotparse_number_is_float`: int/uint counts, else float parse wins. -/
def gtpIsFloatWith (parseInt : List Nat → Option Int)
    (parseFloat : List Nat → Option Nat) (text : List Nat) : Bool :=
  gtpClassPrefix text &&
    (gtpIsIntWith parseInt text || gtpIsUintWith parseInt text ||
      (parseFloat text).isSome)

/-- Scan for the last `+`/`-` separator (not preceded by `e`/`E`) in the
    body of an imaginary literal, mirroring `gotparse_number_complex128`
    (`gotparse.x:225-245`). -/
def gtpComplexSplitScan (prev idx : Nat) : List Nat → Option Nat
  | [] => none
  | c :: rest =>
      match gtpComplexSplitScan c (idx + 1) rest with
      | some j => some j
      | none =>
          if (c = 43 ∨ c = 45) ∧ prev ≠ 101 ∧ prev ≠ 69 ∧ 0 < idx
          then some idx else none

def gtpComplexSplit (body : List Nat) : Option Nat :=
  match body with
  | [] => none
  | first :: rest => gtpComplexSplitScan first 1 rest

/-- `gotparse_chain_add`: append `"." + field` to a nonempty pipeline,
    otherwise start a new `.field` pipeline (`gotparse.x:115-123`). -/
def gtpChainAdd (pipeline field : List Nat) : List Nat :=
  if pipeline = [] then 46 :: field else pipeline ++ 46 :: field

theorem gotparseUintClamp_contract (v : Int) :
    (v < 0 → gtpUintClamp v = 0) ∧
    (0 ≤ v → gtpUintClamp v = v) ∧
    0 ≤ gtpUintClamp v ∧
    gtpUintClamp (gtpUintClamp v) = gtpUintClamp v ∧
    (gtpUintClamp v = 0 ↔ v ≤ 0) := by
  by_cases hv : v < 0
  · have hv0 : gtpUintClamp v = 0 := by
      unfold gtpUintClamp
      rw [ite_eq_left hv]
    have h00 : gtpUintClamp 0 = 0 := by
      unfold gtpUintClamp
      rw [ite_eq_right (by decide : ¬ (0 : Int) < 0)]
    refine ⟨fun _ => hv0, fun h => by omega, by rw [hv0]; omega, ?_, ?_⟩
    · simp [hv0, h00]
    · constructor
      · intro _; omega
      · intro _; exact hv0
  · have hv1 : gtpUintClamp v = v := by
      unfold gtpUintClamp
      rw [ite_eq_right hv]
    refine ⟨fun h => absurd h hv, fun _ => hv1, by rw [hv1]; omega, ?_, ?_⟩
    · simp [hv1]
    · constructor
      · intro h; rw [hv1] at h; omega
      · intro h; rw [hv1]; omega

theorem gotparseNumberClass_contract
    (parseInt : List Nat → Option Int)
    (parseFloat : List Nat → Option Nat) (text : List Nat) :
    (gtpIsComplexText text = true ↔ ∃ pre, text = pre ++ [105]) ∧
    (gtpIsComplexText text = true →
      gtpIsUintWith parseInt text = false ∧
      gtpIsFloatWith parseInt parseFloat text = false) ∧
    (gtpIsUintWith parseInt text = true → gtpIsIntWith parseInt text = true) ∧
    (gtpIsIntWith parseInt text = true →
      gtpIsFloatWith parseInt parseFloat text = true) ∧
    (text = [] → gtpIsComplexText text = false ∧
      gtpIsIntWith parseInt text = false ∧
      gtpIsUintWith parseInt text = false ∧
      gtpIsFloatWith parseInt parseFloat text = false) := by
  have hlast : gtpIsComplexText text = true ↔ ∃ pre, text = pre ++ [105] := by
    cases h : text.getLast? with
    | none =>
        have hnil : text = [] := List.getLast?_eq_none_iff.mp h
        subst hnil
        simp [gtpIsComplexText]
    | some c =>
        constructor
        · intro hc
          unfold gtpIsComplexText at hc
          rw [h] at hc
          have hc' : c = 105 := of_decide_eq_true hc
          rcases List.getLast?_eq_some_iff.mp h with ⟨pre, hp⟩
          exact ⟨pre, by rw [hp, hc']⟩
        · rintro ⟨pre, hp⟩
          subst hp
          unfold gtpIsComplexText
          rw [List.getLast?_concat]
          rfl
  refine ⟨hlast, ?_, ?_, ?_, ?_⟩
  · intro hcomplex
    unfold gtpIsUintWith gtpIsFloatWith gtpClassPrefix
    rw [hcomplex]
    simp
  · intro hu
    unfold gtpIsUintWith gtpClassPrefix at hu
    unfold gtpIsIntWith
    rw [Bool.and_eq_true_iff] at hu ⊢
    rcases hu with ⟨hpre, hmatch⟩
    refine ⟨hpre, ?_⟩
    cases hp : parseInt text with
    | none =>
        rw [hp] at hmatch
        simp at hmatch
    | some v => simp
  · intro hi
    unfold gtpIsIntWith at hi
    rw [Bool.and_eq_true_iff] at hi
    rcases hi with ⟨hpre, hisSome⟩
    unfold gtpIsFloatWith gtpIsIntWith gtpClassPrefix
    rw [Bool.and_eq_true_iff]
    refine ⟨hpre, ?_⟩
    rw [Bool.or_eq_true_iff]
    left
    rw [Bool.or_eq_true_iff]
    left
    rw [Bool.and_eq_true_iff]
    exact ⟨hpre, hisSome⟩
  · intro hnil
    subst hnil
    unfold gtpIsComplexText gtpIsIntWith gtpIsUintWith gtpIsFloatWith
      gtpClassPrefix
    simp

theorem gotparseComplexSplit_contract :
    gtpComplexSplit [] = none ∧
    (∀ (first : Nat) (rest : List Nat),
      43 ∉ rest → 45 ∉ rest → gtpComplexSplit (first :: rest) = none) ∧
    gtpComplexSplit (strC "1+2") = some 1 ∧
    gtpComplexSplit (strC "1e+2") = none ∧
    gtpComplexSplit (strC "1-2+3") = some 3 ∧
    gtpComplexSplit (strC "12") = none := by
  have hnosign : ∀ (prev idx : Nat) (rest : List Nat),
      43 ∉ rest → 45 ∉ rest → gtpComplexSplitScan prev idx rest = none := by
    intro prev idx rest
    induction rest generalizing prev idx with
    | nil => intro _ _; rfl
    | cons c rest' ih =>
        intro h43 h45
        have hc43 : c ≠ 43 := fun h => h43 (by simp [h])
        have hc45 : c ≠ 45 := fun h => h45 (by simp [h])
        have h43' : 43 ∉ rest' := fun h => h43 (by simp [h])
        have h45' : 45 ∉ rest' := fun h => h45 (by simp [h])
        unfold gtpComplexSplitScan
        rw [ih c (idx + 1) h43' h45']
        rw [ite_eq_right]
        · intro h; exact h.1.elim (fun hA => hc43 hA) (fun hB => hc45 hB)
  refine ⟨rfl, ?_, by decide, by decide, by decide, by decide⟩
  intro first rest h43 h45
  unfold gtpComplexSplit
  dsimp only
  exact hnosign first 1 rest h43 h45

theorem gotparseChainAdd_contract (pipeline field : List Nat) :
    gtpChainAdd [] field = 46 :: field ∧
    (pipeline ≠ [] →
      gtpChainAdd pipeline field = pipeline ++ 46 :: field) ∧
    (gtpChainAdd pipeline field).length =
      (if pipeline = [] then 0 else pipeline.length) + 1 + field.length ∧
    (pipeline ≠ [] →
      ∃ tail, gtpChainAdd pipeline field = pipeline ++ tail) ∧
    gtpChainAdd pipeline field ≠ [] := by
  unfold gtpChainAdd
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · rw [ite_eq_left rfl]
  · intro hne; rw [ite_eq_right hne]
  · by_cases hp : pipeline = []
    · rw [ite_eq_left hp]
      simp [hp]
      omega
    · rw [ite_eq_right hp]
      simp [hp]
      omega
  · intro hne
    rw [ite_eq_right hne]
    exact ⟨46 :: field, rfl⟩
  · by_cases hp : pipeline = []
    · rw [ite_eq_left hp]; simp
    · rw [ite_eq_right hp]; simp

end GotParseMore


namespace GoDocMore

/-! ## `godoc.x` - note grouping, bug extraction, ident list, helpers -/

structure GNote where
  marker : List Nat
  body : List Nat

structure GNoteGroup where
  marker : List Nat
  notes : List GNote

/-- `godoc_record_note` (`godoc.x:217-236`): append to the first group with
    matching marker, else append a new `[marker, [note]]` group. -/
def gdocRecordNote : List GNoteGroup → List Nat → GNote → List GNoteGroup
  | [], marker, note => [{ marker := marker, notes := [note] }]
  | g :: rest, marker, note =>
      if g.marker = marker then
        { g with notes := g.notes ++ [note] } :: rest
      else
        g :: gdocRecordNote rest marker note

/-- Marker presence scan used for the grouping contract. -/
def gdocHasMarker : List GNoteGroup → List Nat → Bool
  | [], _ => false
  | g :: rest, m =>
      if g.marker = m then true else gdocHasMarker rest m

/-- Total note count across groups. -/
def gdocNoteCount : List GNoteGroup → Nat
  | [] => 0
  | g :: rest => g.notes.length + gdocNoteCount rest

/-- `godoc_bugs_from_notes` (`godoc.x:259-273`): lower each note body from
    groups whose marker is exactly `"BUG"`. -/
def gdocBugsFromNotes : List GNoteGroup → List (List Nat)
  | [] => []
  | g :: rest =>
      if g.marker = strC "BUG" then
        g.notes.map (fun n => n.body) ++ gdocBugsFromNotes rest
      else
        gdocBugsFromNotes rest

/-- Ident record for `godoc_ident_list`. -/
structure GIdent where
  name : List Nat

/-- `godoc_ident_list` (`godoc.x:177-185`): project names in order. -/
def gdocIdentList (ids : List GIdent) : List (List Nat) :=
  ids.map (fun i => i.name)

/-- `godoc_recv_string` on the first receiver field's optional type text. -/
def gdocRecvString : List (Option (List Nat)) → List Nat
  | [] => []
  | some t :: _ => t
  | none :: _ => []

/-- `godoc_opt_doc_text` when comment text is already trimmed. -/
def gdocOptDocText : Option (List Nat) → List Nat
  | none => []
  | some t => t

/-- `godoc_empty_package` (`godoc.x:101-103`). -/
structure GDocPackage where
  doc : List Nat
  name : List Nat
  importPath : List Nat
  imports : List (List Nat)
  filenames : List (List Nat)
  notes : List GNoteGroup
  bugs : List (List Nat)

def gdocEmptyPackage (path : List Nat) : GDocPackage :=
  { doc := [], name := [], importPath := path, imports := [],
    filenames := [], notes := [], bugs := [] }

theorem godocRecordNote_contract (groups : List GNoteGroup)
    (marker : List Nat) (note : GNote) :
    (gdocHasMarker groups marker = false →
      gdocRecordNote groups marker note =
        groups ++ [{ marker := marker, notes := [note] }]) ∧
    (gdocHasMarker groups marker = true →
      (gdocRecordNote groups marker note).length = groups.length ∧
      gdocNoteCount (gdocRecordNote groups marker note) =
        gdocNoteCount groups + 1) ∧
    gdocHasMarker (gdocRecordNote groups marker note) marker = true ∧
    gdocNoteCount (gdocRecordNote groups marker note) =
      gdocNoteCount groups + 1 := by
  induction groups with
  | nil =>
      simp [gdocRecordNote, gdocHasMarker, gdocNoteCount]
  | cons g rest ih =>
      unfold gdocRecordNote
      by_cases hgm : g.marker = marker
      · rw [ite_eq_left hgm]
        have hhas : gdocHasMarker (g :: rest) marker = true := by
          change (if g.marker = marker then true
            else gdocHasMarker rest marker) = true
          rw [ite_eq_left hgm]
        refine ⟨?_, ?_, ?_, ?_⟩
        · intro h; simp [hhas] at h
        · intro _
          constructor
          · rfl
          · simp [gdocNoteCount]
            omega
        · unfold gdocHasMarker
          rw [ite_eq_left hgm]
        · simp [gdocNoteCount]
          omega
      · rw [ite_eq_right hgm]
        have hrestEq : gdocHasMarker (g :: rest) marker =
            gdocHasMarker rest marker := by
          change (if g.marker = marker then true
            else gdocHasMarker rest marker) = gdocHasMarker rest marker
          rw [ite_eq_right hgm]
        refine ⟨?_, ?_, ?_, ?_⟩
        · intro hnone
          rw [hrestEq] at hnone
          rw [ih.1 hnone]
          simp
        · intro hsome
          rw [hrestEq] at hsome
          rcases ih.2.1 hsome with ⟨hlen, hcount⟩
          constructor
          · simp [List.length_cons, hlen]
          · simp [gdocNoteCount, hcount]
            omega
        · change (if g.marker = marker then true
            else gdocHasMarker (gdocRecordNote rest marker note) marker) = true
          rw [ite_eq_right hgm]
          exact ih.2.2.1
        · simp [gdocNoteCount, ih.2.2.2]
          omega

theorem godocBugsFromNotes_contract (groups : List GNoteGroup)
    (body : List Nat) :
    (body ∈ gdocBugsFromNotes groups ↔
      ∃ g ∈ groups, g.marker = strC "BUG" ∧
        ∃ n ∈ g.notes, n.body = body) ∧
    ((∀ g ∈ groups, g.marker ≠ strC "BUG") →
      gdocBugsFromNotes groups = []) ∧
    (∀ g ∈ groups, g.marker = strC "BUG" →
      ∀ n ∈ g.notes, n.body = body →
        body ∈ gdocBugsFromNotes groups) := by
  have hmain : body ∈ gdocBugsFromNotes groups ↔
      ∃ gr ∈ groups, gr.marker = strC "BUG" ∧
        ∃ n ∈ gr.notes, n.body = body := by
    induction groups with
    | nil => simp [gdocBugsFromNotes]
    | cons g rest ih =>
        unfold gdocBugsFromNotes
        by_cases hbug : g.marker = strC "BUG"
        · rw [ite_eq_left hbug]
          rw [List.mem_append, List.mem_map]
          constructor
          · intro h
            rcases h with hhead | htail
            · rcases hhead with ⟨n, hn, hbody⟩
              exact ⟨g, by simp, hbug, n, hn, hbody⟩
            · rcases ih.mp htail with ⟨gr, hgr, hm, hn⟩
              exact ⟨gr, by simp [hgr], hm, hn⟩
          · intro h
            rcases h with ⟨gr, hgr, hm, n, hn, hbody⟩
            rw [List.mem_cons] at hgr
            rcases hgr with rfl | hrest
            · left; exact ⟨n, hn, hbody⟩
            · right; exact ih.mpr ⟨gr, hrest, hm, n, hn, hbody⟩
        · rw [ite_eq_right hbug]
          constructor
          · intro h
            rcases ih.mp h with ⟨gr, hgr, hm, hn⟩
            exact ⟨gr, by simp [hgr], hm, hn⟩
          · intro h
            rcases h with ⟨gr, hgr, hm, n, hn, hbody⟩
            rw [List.mem_cons] at hgr
            rcases hgr with rfl | hrest
            · exact absurd hm hbug
            · exact ih.mpr ⟨gr, hrest, hm, n, hn, hbody⟩
  have hnone : (∀ g ∈ groups, g.marker ≠ strC "BUG") →
      gdocBugsFromNotes groups = [] := by
    clear hmain
    intro hall
    induction groups with
    | nil => rfl
    | cons g rest ih =>
        unfold gdocBugsFromNotes
        have hg : g.marker ≠ strC "BUG" := hall g (by simp)
        rw [ite_eq_right (by simp [hg])]
        exact ih (fun x hx => hall x (by simp [hx]))
  refine ⟨hmain, hnone, ?_⟩
  intro g hg hbug n hn hbody
  exact hmain.mpr ⟨g, hg, hbug, n, hn, hbody⟩

theorem godocIdentList_contract (ids : List GIdent) :
    (gdocIdentList ids).length = ids.length ∧
    (∀ x, x ∈ gdocIdentList ids ↔ ∃ i ∈ ids, i.name = x) ∧
    (ids = [] → gdocIdentList ids = []) := by
  refine ⟨by simp [gdocIdentList], ?_, ?_⟩
  · intro x
    simp [gdocIdentList]
  · intro h; simp [gdocIdentList, h]

theorem godocPackageHelpers_contract (path : List Nat)
    (t : List Nat) (fields : List (Option (List Nat))) :
    gdocRecvString [] = [] ∧
    gdocRecvString (some t :: fields) = t ∧
    gdocRecvString (none :: fields) = [] ∧
    gdocOptDocText none = [] ∧
    gdocOptDocText (some t) = t ∧
    (gdocEmptyPackage path).doc = [] ∧
    (gdocEmptyPackage path).name = [] ∧
    (gdocEmptyPackage path).importPath = path ∧
    (gdocEmptyPackage path).imports = [] ∧
    (gdocEmptyPackage path).filenames = [] ∧
    (gdocEmptyPackage path).notes = [] ∧
    (gdocEmptyPackage path).bugs = [] := by
  simp [gdocRecvString, gdocOptDocText, gdocEmptyPackage]

end GoDocMore


end XDesign.Stdlib.CompatGoReflectMore
