import Init

set_option linter.defProp false

/-!
`XDesign.Stdlib.CompatGoReflectMoreB` models additional deterministic pure
helpers from ten Go compatibility modules under `stdlib/ext/compat-go/`:

* `goslices.x`  - list iterator adapters (`all`/`values`/`backward`/`collect`),
                  append-sequence, generic comparator and equality scans;
* `gotypes.x`   - interface accessor/method-set flags, `scope_innermost`
                  recursion, selection/method-set views, package lifecycle,
                  object/variable-kind tables;
* `goreflect.x` - type method lookup, nested field index lookup, map-iterator
                  state, exported-name rules, simple interface implementation,
                  assignable/convertible branch laws;
* `goast.x`     - field-list/comment positions, literal ends, children/walk,
                  comment-map update/filter, package exports/merge;
* `goscanner.x` - scanner construction/BOM skip, peek/advance position state,
                  whitespace skipping, error-list add/length/dedup, ordering
                  tie-break and swap;
* `goparser.x`  - expression-list comma control flow, unary prefix nesting,
                  parse-type dispatch, statement dispatch, ParseExprFrom
                  trailing-token check;
* `goprinter.x` - type-spec assembly/inline dispatch, func-decl assembly,
                  value-spec/case-body/config-fprint laws;
* `gofstest.x`  - MapFS constructors and mode bits, Open guard/result
                  branches, Sub prefix stripping;
* `gotparse.x`  - variable-ident chain extraction and node accessors,
                  int64/float64 extractors, complex128 value splitting;
* `godoc.x`     - note scanning/grouping, package filter, nodes-to-files and
                  NewFromFiles, example naming.

Only Lean core (`Init`) is imported; no Mathlib is used.  The file complements
(and does not duplicate) `StdlibCompatGo2.lean`, `StdlibCompatPure.lean`,
`StdlibCompatGoMore*.lean`, `StdlibCompatGoReflectMore.lean`, and the
GoPrinter/GoFstest portions of `StdlibSystemMoreB.lean`.
-/

namespace XDesign.Stdlib.CompatGoReflectMoreB

/-- Convert a Lean string literal to a list of code points. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

/-- Total indexed read returning an `Option`, used by the models. -/
def nth? {α : Type} : List α → Nat → Option α
  | [], _ => none
  | a :: _, 0 => some a
  | _ :: xs, i + 1 => nth? xs i

def nth?_none_iff {α : Type} (l : List α) (i : Nat) :
    nth? l i = none ↔ l.length ≤ i := by
  induction l generalizing i with
  | nil => cases i <;> simp [nth?]
  | cons a rest ih =>
      cases i with
      | zero => simp [nth?]
      | succ i =>
          simp only [nth?, List.length_cons]
          rw [ih i]
          omega

def nth?_lt_some {α : Type} (l : List α) (i : Nat) (h : i < l.length) :
    ∃ x, nth? l i = some x := by
  induction l generalizing i with
  | nil => simp at h
  | cons a rest ih =>
      cases i with
      | zero => exact ⟨a, rfl⟩
      | succ i =>
          simp only [List.length_cons] at h
          exact ih i (by omega)

def nth?_some_lt {α : Type} {l : List α} {i : Nat} {x : α}
    (h : nth? l i = some x) : i < l.length := by
  by_cases hlt : i < l.length
  · exact hlt
  · have hn : l.length ≤ i := by omega
    have hnone := (nth?_none_iff l i).mpr hn
    rw [hnone] at h
    cases h

namespace GoSlicesMoreB

/-! ## `goslices.x` - iterator adapters and generic scans -/

def gsRange (start : Nat) : Nat → List Nat
  | 0 => []
  | n + 1 => start :: gsRange (start + 1) n

def gsRange_length (start n : Nat) : (gsRange start n).length = n := by
  induction n generalizing start with
  | zero => rfl
  | succ n ih => simp [gsRange, ih]

def gsIndexedAux (i : Nat) : List Nat → List (Nat × Nat)
  | [] => []
  | x :: rest => (i, x) :: gsIndexedAux (i + 1) rest

def gsIndexed (items : List Nat) : List (Nat × Nat) :=
  gsIndexedAux 0 items

def gsIndexedAux_length (i : Nat) (xs : List Nat) :
    (gsIndexedAux i xs).length = xs.length := by
  induction xs generalizing i with
  | nil => rfl
  | cons x rest ih => simp [gsIndexedAux, ih]

def gsIndexedAux_map_snd (i : Nat) (xs : List Nat) :
    (gsIndexedAux i xs).map Prod.snd = xs := by
  induction xs generalizing i with
  | nil => rfl
  | cons x rest ih => simp [gsIndexedAux, ih]

def gsIndexedAux_map_fst (i : Nat) (xs : List Nat) :
    (gsIndexedAux i xs).map Prod.fst = gsRange i xs.length := by
  induction xs generalizing i with
  | nil => simp [gsIndexedAux, gsRange]
  | cons x rest ih =>
      simp [gsIndexedAux, gsRange, ih, List.length_cons]

def gsBackward (items : List Nat) : List (Nat × Nat) :=
  (gsIndexed items).reverse

def gsValues (items : List Nat) : List Nat := items

def gsCollect (items : List Nat) : List Nat := items

/-- `goslices_append_seq` (`goslices.x:52-60`): append the collected items
    of a sequence to `dst` and return `dst`. -/
def gsAppendSeq (dst src : List Nat) : List Nat := dst ++ src

theorem goslicesIterAdapters_contract (items : List Nat) :
    (gsIndexed items).length = items.length ∧
    (gsIndexed items).map Prod.snd = items ∧
    (gsIndexed items).map Prod.fst = gsRange 0 items.length ∧
    (gsBackward items).length = items.length ∧
    (gsBackward items).map Prod.snd = items.reverse ∧
    (gsBackward items).map Prod.fst = (gsRange 0 items.length).reverse ∧
    gsValues items = items ∧
    gsCollect items = items := by
  have hl : (gsIndexed items).length = items.length :=
    gsIndexedAux_length 0 items
  have hs : (gsIndexed items).map Prod.snd = items :=
    gsIndexedAux_map_snd 0 items
  have hf : (gsIndexed items).map Prod.fst = gsRange 0 items.length :=
    gsIndexedAux_map_fst 0 items
  have hbl : (gsBackward items).length = items.length := by
    simp [gsBackward, hl]
  have hbs : (gsBackward items).map Prod.snd = items.reverse := by
    simp [gsBackward, hs, List.map_reverse]
  have hbf : (gsBackward items).map Prod.fst =
      (gsRange 0 items.length).reverse := by
    simp [gsBackward, hf, List.map_reverse]
  exact ⟨hl, hs, hf, hbl, hbs, hbf, rfl, rfl⟩

def gsAppendSeq_take (dst src : List Nat) :
    (dst ++ src).take dst.length = dst := by
  induction dst with
  | nil => rfl
  | cons x xs ih =>
      simp [ih]

theorem goslicesAppendSeq_contract (dst src : List Nat) :
    gsAppendSeq dst src = dst ++ src ∧
    (gsAppendSeq dst src).length = dst.length + src.length ∧
    (gsAppendSeq dst src).take dst.length = dst ∧
    (∀ x, x ∈ gsAppendSeq dst src ↔ x ∈ dst ∨ x ∈ src) ∧
    gsAppendSeq [] src = src := by
  refine ⟨rfl, ?_, ?_, ?_, rfl⟩
  · simp [gsAppendSeq]
  · exact gsAppendSeq_take dst src
  · intro x; simp [gsAppendSeq]

/-- Comparator loop of `goslices_compare_func` (`goslices.x:152-172`):
    compare shared prefix left to right, return sign of first nonzero, then
    compare lengths. -/
def gsCmp (cmp : Nat → Nat → Int) : List Nat → List Nat → Int
  | [], [] => 0
  | [], _ => -1
  | _ :: _, [] => 1
  | a :: as, b :: bs =>
      let o := cmp a b
      if o < 0 then -1 else if o > 0 then 1 else gsCmp cmp as bs

/-- Pointwise-zero relation matching `gsCmp = 0`. -/
def gsPairZero (cmp : Nat → Nat → Int) : List Nat → List Nat → Prop
  | [], [] => True
  | a :: as, b :: bs => cmp a b = 0 ∧ gsPairZero cmp as bs
  | _, _ => False

def gsCmp_zero_iff (cmp : Nat → Nat → Int) (a b : List Nat) :
    gsCmp cmp a b = 0 ↔ gsPairZero cmp a b := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => simp [gsCmp, gsPairZero]
      | cons y ys => simp [gsCmp, gsPairZero]
  | cons x xs ih =>
      cases b with
      | nil => simp [gsCmp, gsPairZero]
      | cons y ys =>
          unfold gsCmp
          by_cases hlt : cmp x y < 0
          · rw [ite_eq_left hlt]
            have hne : cmp x y ≠ 0 := by omega
            simp [gsPairZero, hne]
          · rw [ite_eq_right hlt]
            by_cases hgt : cmp x y > 0
            · rw [ite_eq_left hgt]
              have hne : cmp x y ≠ 0 := by omega
              simp [gsPairZero, hne]
            · rw [ite_eq_right hgt]
              have hz : cmp x y = 0 := by omega
              simp [gsPairZero, hz, ih ys]

def gsCmp_range (cmp : Nat → Nat → Int) (a b : List Nat) :
    gsCmp cmp a b = -1 ∨ gsCmp cmp a b = 0 ∨ gsCmp cmp a b = 1 := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => simp [gsCmp]
      | cons y ys => simp [gsCmp]
  | cons x xs ih =>
      cases b with
      | nil => simp [gsCmp]
      | cons y ys =>
          unfold gsCmp
          by_cases hlt : cmp x y < 0
          · rw [ite_eq_left hlt]; simp
          · rw [ite_eq_right hlt]
            by_cases hgt : cmp x y > 0
            · rw [ite_eq_left hgt]; simp
            · rw [ite_eq_right hgt]
              exact ih ys

def gsPairZero_len (cmp : Nat → Nat → Int) (a b : List Nat)
    (h : gsPairZero cmp a b) : a.length = b.length := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => rfl
      | cons y ys => simp [gsPairZero] at h
  | cons x xs ih =>
      cases b with
      | nil => simp [gsPairZero] at h
      | cons y ys =>
          simp [gsPairZero] at h
          simp [List.length_cons, ih ys h.2]

def gsPairZero_refl (cmp : Nat → Nat → Int) (a : List Nat)
    (h : ∀ x ∈ a, cmp x x = 0) : gsPairZero cmp a a := by
  induction a with
  | nil => simp [gsPairZero]
  | cons x xs ih =>
      have hx : cmp x x = 0 := h x (by simp)
      have hxs : ∀ y ∈ xs, cmp y y = 0 := fun y hy => h y (by simp [hy])
      exact ⟨hx, ih hxs⟩

theorem goslicesCompareFunc_contract (cmp : Nat → Nat → Int)
    (a b : List Nat) :
    (gsCmp cmp a b = -1 ∨ gsCmp cmp a b = 0 ∨ gsCmp cmp a b = 1) ∧
    (gsCmp cmp a b = 0 ↔ gsPairZero cmp a b) ∧
    (gsCmp cmp a b = 0 → a.length = b.length) ∧
    (gsCmp cmp [] [] = 0 ∧
      (b ≠ [] → gsCmp cmp [] b = -1) ∧
      (a ≠ [] → gsCmp cmp a [] = 1)) ∧
    ((∀ x ∈ a, cmp x x = 0) → gsCmp cmp a a = 0) := by
  have hr := gsCmp_range cmp a b
  have hz := gsCmp_zero_iff cmp a b
  have hl : gsCmp cmp a b = 0 → a.length = b.length := by
    intro h; exact gsPairZero_len cmp a b (hz.mp h)
  refine ⟨hr, hz, hl, ?_, ?_⟩
  · refine ⟨rfl, ?_, ?_⟩
    · intro hb
      cases b with
      | nil => exact absurd rfl hb
      | cons y ys => simp [gsCmp]
    · intro ha
      cases a with
      | nil => exact absurd rfl ha
      | cons x xs => simp [gsCmp]
  · intro h
    exact (gsCmp_zero_iff cmp a a).mpr (gsPairZero_refl cmp a h)

/-- Comparator loop of `goslices_equal_func` (`goslices.x:257-269`). -/
def gsEqualBy (eq : Nat → Nat → Bool) : List Nat → List Nat → Bool
  | [], [] => true
  | [], _ => false
  | _ :: _, [] => false
  | a :: as, b :: bs =>
      if eq a b then gsEqualBy eq as bs else false

def gsPairEq (eq : Nat → Nat → Bool) : List Nat → List Nat → Prop
  | [], [] => True
  | a :: as, b :: bs => eq a b = true ∧ gsPairEq eq as bs
  | _, _ => False

def gsEqualBy_true_iff (eq : Nat → Nat → Bool) (a b : List Nat) :
    gsEqualBy eq a b = true ↔ gsPairEq eq a b := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => simp [gsEqualBy, gsPairEq]
      | cons y ys => simp [gsEqualBy, gsPairEq]
  | cons x xs ih =>
      cases b with
      | nil => simp [gsEqualBy, gsPairEq]
      | cons y ys =>
          unfold gsEqualBy
          by_cases h : eq x y = true
          · rw [ite_eq_left h]
            simp [gsPairEq, h, ih ys]
          · rw [ite_eq_right h]
            simp [gsPairEq, h]

def gsPairEq_refl (eq : Nat → Nat → Bool) (a : List Nat)
    (h : ∀ x ∈ a, eq x x = true) : gsPairEq eq a a := by
  induction a with
  | nil => simp [gsPairEq]
  | cons x xs ih =>
      have hx : eq x x = true := h x (by simp)
      have hxs : ∀ y ∈ xs, eq y y = true := fun y hy => h y (by simp [hy])
      exact ⟨hx, ih hxs⟩

def gsPairEq_len (eq : Nat → Nat → Bool) (a b : List Nat)
    (h : gsPairEq eq a b) : a.length = b.length := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => rfl
      | cons y ys => simp [gsPairEq] at h
  | cons x xs ih =>
      cases b with
      | nil => simp [gsPairEq] at h
      | cons y ys =>
          simp [gsPairEq] at h
          simp [List.length_cons, ih ys h.2]

theorem goslicesEqualFunc_contract (eq : Nat → Nat → Bool) (a b : List Nat) :
    (gsEqualBy eq a b = true ↔ gsPairEq eq a b) ∧
    (gsPairEq eq a b → a.length = b.length) ∧
    (gsEqualBy eq [] [] = true) ∧
    ((b ≠ [] → gsEqualBy eq [] b = false) ∧
      (a ≠ [] → gsEqualBy eq a [] = false)) ∧
    ((∀ x ∈ a, eq x x = true) → gsEqualBy eq a a = true) := by
  have hiff := gsEqualBy_true_iff eq a b
  have hlen : gsPairEq eq a b → a.length = b.length :=
    fun h => gsPairEq_len eq a b h
  refine ⟨hiff, hlen, ?_, ?_, ?_⟩
  · rfl
  · refine ⟨?_, ?_⟩
    · intro hb
      cases b with
      | nil => exact absurd rfl hb
      | cons y ys => simp [gsEqualBy]
    · intro ha
      cases a with
      | nil => exact absurd rfl ha
      | cons x xs => simp [gsEqualBy]
  · intro h
    exact (gsEqualBy_true_iff eq a a).mpr (gsPairEq_refl eq a h)

end GoSlicesMoreB

namespace GoTypesMoreB

/-! ## `gotypes.x` - interface helpers, scope innermost, selections, package -/

structure GtIface where
  methods : List Nat
  embeddeds : List Nat
  complete : Bool
  implicit : Bool
deriving DecidableEq

def gtIMethods (i : GtIface) : List Nat := i.methods
def gtINumMethods (i : GtIface) : Nat := i.methods.length
def gtINumExplicit (i : GtIface) : Nat := i.methods.length
def gtINumEmbeddeds (i : GtIface) : Nat := i.embeddeds.length

/-- Indexed explicit method access (`gotypes_interface_method`, `gotypes.x:1458-1462`). -/
def gtIMethod? (i : GtIface) (idx : Int) : Option Nat :=
  if idx < 0 then none else nth? i.methods idx.toNat

/-- Indexed embedded-type access (`gotypes_interface_embedded*`, `gotypes.x:1468-1474`). -/
def gtIEmbedded? (i : GtIface) (idx : Int) : Option Nat :=
  if idx < 0 then none else nth? i.embeddeds idx.toNat

def gtIEmpty (i : GtIface) : Bool :=
  decide (i.methods = [] ∧ i.embeddeds = [])

def gtIComplete (i : GtIface) : Bool := i.complete
def gtIIsMethodSet (i : GtIface) : Bool := i.complete
def gtIIsComparable (i : GtIface) : Bool := i.implicit
def gtIIsImplicit (i : GtIface) : Bool := i.implicit

def gtIMarkImplicit (i : GtIface) : GtIface := { i with implicit := true }

theorem gotypesInterfaceAccessors_contract (i : GtIface) (idx : Int) (x : Nat) :
    gtIMethods i = i.methods ∧
    gtINumMethods i = i.methods.length ∧
    gtINumExplicit i = i.methods.length ∧
    gtINumEmbeddeds i = i.embeddeds.length ∧
    (gtIMethod? i idx = some x ↔
      0 ≤ idx ∧ idx.toNat < i.methods.length ∧
        nth? i.methods idx.toNat = some x) ∧
    (gtIMethod? i idx = none ↔
      idx < 0 ∨ i.methods.length ≤ idx.toNat) ∧
    (gtIEmbedded? i idx = some x ↔
      0 ≤ idx ∧ idx.toNat < i.embeddeds.length ∧
        nth? i.embeddeds idx.toNat = some x) ∧
    (gtIEmbedded? i idx = none ↔
      idx < 0 ∨ i.embeddeds.length ≤ idx.toNat) ∧
    (gtIEmpty i = true ↔ i.methods = [] ∧ i.embeddeds = []) ∧
    (gtIEmpty i = false ↔ i.methods ≠ [] ∨ i.embeddeds ≠ []) := by
  refine ⟨rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · unfold gtIMethod?
    by_cases hneg : idx < 0
    · rw [ite_eq_left hneg]
      constructor
      · intro h; cases h
      · intro h; omega
    · rw [ite_eq_right hneg]
      constructor
      · intro h
        have hlt := nth?_some_lt h
        exact ⟨by omega, hlt, h⟩
      · intro h
        exact h.2.2
  · unfold gtIMethod?
    by_cases hneg : idx < 0
    · rw [ite_eq_left hneg]
      constructor
      · intro _; exact Or.inl hneg
      · intro _; rfl
    · rw [ite_eq_right hneg]
      rw [nth?_none_iff]
      constructor
      · intro h; exact Or.inr h
      · intro h
        rcases h with h | h
        · omega
        · exact h
  · unfold gtIEmbedded?
    by_cases hneg : idx < 0
    · rw [ite_eq_left hneg]
      constructor
      · intro h; cases h
      · intro h; omega
    · rw [ite_eq_right hneg]
      constructor
      · intro h
        have hlt := nth?_some_lt h
        exact ⟨by omega, hlt, h⟩
      · intro h
        exact h.2.2
  · unfold gtIEmbedded?
    by_cases hneg : idx < 0
    · rw [ite_eq_left hneg]
      constructor
      · intro _; exact Or.inl hneg
      · intro _; rfl
    · rw [ite_eq_right hneg]
      rw [nth?_none_iff]
      constructor
      · intro h; exact Or.inr h
      · intro h
        rcases h with h | h
        · omega
        · exact h
  · unfold gtIEmpty
    constructor
    · intro h; exact of_decide_eq_true h
    · intro h; exact decide_eq_true h
  · unfold gtIEmpty
    constructor
    · intro h
      have hnot : ¬ (i.methods = [] ∧ i.embeddeds = []) := by
        intro hp
        have ht : decide (i.methods = [] ∧ i.embeddeds = []) = true :=
          decide_eq_true hp
        rw [ht] at h
        cases h
      by_cases hm : i.methods = []
      · by_cases he : i.embeddeds = []
        · exact absurd ⟨hm, he⟩ hnot
        · exact Or.inr he
      · exact Or.inl hm
    · intro hor
      have hnot : ¬ (i.methods = [] ∧ i.embeddeds = []) := by
        intro hp
        rcases hor with h | h
        · exact h hp.1
        · exact h hp.2
      exact decide_eq_false hnot

theorem gotypesInterfaceFlagsAndMark_contract (i : GtIface) :
    gtIComplete i = i.complete ∧
    gtIIsMethodSet i = i.complete ∧
    gtIIsImplicit i = i.implicit ∧
    gtIIsComparable i = i.implicit ∧
    (gtIIsComparable i = gtIIsImplicit i) ∧
    (gtIMarkImplicit i).implicit = true ∧
    (gtIMarkImplicit i).complete = i.complete ∧
    (gtIMarkImplicit i).methods = i.methods ∧
    (gtIMarkImplicit i).embeddeds = i.embeddeds ∧
    gtIIsImplicit (gtIMarkImplicit i) = true ∧
    gtIIsComparable (gtIMarkImplicit i) = true ∧
    gtIIsMethodSet (gtIMarkImplicit i) = gtIIsMethodSet i ∧
    gtIMarkImplicit (gtIMarkImplicit i) = gtIMarkImplicit i := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_⟩
  simp [gtIMarkImplicit]

/-! ### `gotypes_scope_innermost` (`gotypes.x:1785-1796`) -/

structure GtScope where
  start : Int
  stop : Int
  children : List GtScope

def gtScopeContains (s : GtScope) (pos : Int) : Bool :=
  decide (s.start ≤ pos ∧ pos ≤ s.stop)

def gtLastAux (pos : Int) : List GtScope → Option GtScope → Option GtScope
  | [], best => best
  | c :: rest, best =>
      gtLastAux pos rest
        (if gtScopeContains c pos = true then some c else best)

def gtLastContainingChild (s : GtScope) (pos : Int) : Option GtScope :=
  gtLastAux pos s.children none

def gtLastAux_none_iff (pos : Int) (cs : List GtScope) (best : Option GtScope) :
    gtLastAux pos cs best = none ↔
      best = none ∧ ∀ c ∈ cs, gtScopeContains c pos = false := by
  induction cs generalizing best with
  | nil => simp [gtLastAux]
  | cons c rest ih =>
      unfold gtLastAux
      by_cases hc : gtScopeContains c pos = true
      · rw [ite_eq_left hc]
        rw [ih]
        constructor
        · intro h
          rcases h with ⟨hbest, hall⟩
          cases hbest
        · intro h
          rcases h with ⟨_, hall⟩
          have hcc := hall c (by simp)
          rw [hc] at hcc
          cases hcc
      · rw [ite_eq_right hc]
        have hcf : gtScopeContains c pos = false := by cases hb : gtScopeContains c pos <;> simp_all
        rw [ih]
        constructor
        · intro h
          rcases h with ⟨hbest, hall⟩
          refine ⟨hbest, ?_⟩
          intro d hd
          rw [List.mem_cons] at hd
          rcases hd with rfl | hrest
          · exact hcf
          · exact hall d hrest
        · intro h
          rcases h with ⟨hbest, hall⟩
          refine ⟨hbest, ?_⟩
          intro d hd
          exact hall d (by simp [hd])

def gtLastAux_some_mem (pos : Int) (cs : List GtScope) (best : Option GtScope)
    {c : GtScope} (h : gtLastAux pos cs best = some c) :
    (∃ d ∈ cs, d = c) ∨ best = some c := by
  induction cs generalizing best with
  | nil =>
      simp [gtLastAux] at h
      exact Or.inr h
  | cons x rest ih =>
      unfold gtLastAux at h
      by_cases hx : gtScopeContains x pos = true
      · rw [ite_eq_left hx] at h
        rcases ih (some x) h with h1 | h2
        · left
          rcases h1 with ⟨d, hd, rfl⟩
          exact ⟨d, by simp [hd], rfl⟩
        · left
          simp at h2
          exact ⟨x, by simp, by rw [← h2]⟩
      · rw [ite_eq_right hx] at h
        rcases ih best h with h1 | h2
        · left
          rcases h1 with ⟨d, hd, rfl⟩
          exact ⟨d, by simp [hd], rfl⟩
        · right; exact h2

def gtLastAux_some_contains (pos : Int) (cs : List GtScope) (best : Option GtScope)
    (hbest : ∀ b, best = some b → gtScopeContains b pos = true)
    {c : GtScope} (h : gtLastAux pos cs best = some c) :
    gtScopeContains c pos = true := by
  induction cs generalizing best with
  | nil =>
      have hb : best = some c := by simpa [gtLastAux] using h
      exact hbest c hb
  | cons x rest ih =>
      unfold gtLastAux at h
      by_cases hx : gtScopeContains x pos = true
      · rw [ite_eq_left hx] at h
        apply ih (some x)
        · intro b hb; simp at hb; subst hb; exact hx
        · exact h
      · rw [ite_eq_right hx] at h
        apply ih best hbest h

def gtLastChild_none_iff (s : GtScope) (pos : Int) :
    gtLastContainingChild s pos = none ↔
      ∀ c ∈ s.children, gtScopeContains c pos = false := by
  have h := gtLastAux_none_iff pos s.children none
  constructor
  · intro hn c hc
    have h' : (none : Option GtScope) = none ∧
        ∀ d ∈ s.children, gtScopeContains d pos = false := h.mp hn
    exact h'.2 c hc
  · intro hall
    exact h.mpr ⟨rfl, hall⟩

def gtLastChild_some_mem (s : GtScope) (pos : Int) {c : GtScope}
    (h : gtLastContainingChild s pos = some c) : c ∈ s.children := by
  unfold gtLastContainingChild at h
  rcases gtLastAux_some_mem pos s.children none h with h1 | h2
  · rcases h1 with ⟨d, hd, rfl⟩
    exact hd
  · cases h2

def gtLastChild_some_contains (s : GtScope) (pos : Int) {c : GtScope}
    (h : gtLastContainingChild s pos = some c) : gtScopeContains c pos = true := by
  unfold gtLastContainingChild at h
  apply gtLastAux_some_contains pos s.children none
  · intro b hb; cases hb
  · exact h

def gtInnermostFuel : Nat → GtScope → Int → GtScope
  | 0, s, _ => s
  | fuel + 1, s, pos =>
      match gtLastContainingChild s pos with
      | some c => gtInnermostFuel fuel c pos
      | none => s

def gtInnermostFuel_contains (s : GtScope) (pos : Int)
    (hs : gtScopeContains s pos = true) :
    ∀ fuel, gtScopeContains (gtInnermostFuel fuel s pos) pos = true := by
  intro fuel
  induction fuel generalizing s with
  | zero => exact hs
  | succ fuel ih =>
      have hstep : gtInnermostFuel (fuel + 1) s pos =
          (match gtLastContainingChild s pos with
           | some c => gtInnermostFuel fuel c pos
           | none => s) := rfl
      rw [hstep]
      cases h : gtLastContainingChild s pos with
      | none => exact hs
      | some c =>
          apply ih c
          exact gtLastChild_some_contains s pos h

def gtInnermostFuel_nochild (fuel : Nat) (s : GtScope) (pos : Int)
    (h : ∀ c ∈ s.children, gtScopeContains c pos = false) :
    gtInnermostFuel (fuel + 1) s pos = s := by
  have hn : gtLastContainingChild s pos = none :=
    (gtLastChild_none_iff s pos).mpr h
  simp [gtInnermostFuel, hn]

def gtInnermostFuel_somechild (fuel : Nat) (s : GtScope) (pos : Int)
    (c : GtScope) (h : gtLastContainingChild s pos = some c) :
    gtInnermostFuel (fuel + 1) s pos = gtInnermostFuel fuel c pos := by
  simp [gtInnermostFuel, h]

def gtScopeLeaf (a b : Int) : GtScope := { start := a, stop := b, children := [] }
def gtScopeNode (a b : Int) (cs : List GtScope) : GtScope :=
  { start := a, stop := b, children := cs }

theorem gotypesScopeInnermost_contract (s : GtScope) (pos : Int) :
    (gtInnermostFuel 0 s pos = s) ∧
    ((∀ c ∈ s.children, gtScopeContains c pos = false) →
      ∀ fuel, gtInnermostFuel (fuel + 1) s pos = s) ∧
    (∀ fuel c, gtLastContainingChild s pos = some c →
      gtInnermostFuel (fuel + 1) s pos = gtInnermostFuel fuel c pos) ∧
    (gtScopeContains s pos = true →
      ∀ fuel, gtScopeContains (gtInnermostFuel fuel s pos) pos = true) ∧
    (gtLastContainingChild s pos = none ↔
      ∀ c ∈ s.children, gtScopeContains c pos = false) ∧
    (∀ c, gtLastContainingChild s pos = some c →
      c ∈ s.children ∧ gtScopeContains c pos = true) ∧
    ((gtInnermostFuel 3
      (gtScopeNode 0 100
        [gtScopeLeaf 0 10,
         gtScopeNode 20 50 [gtScopeLeaf 25 30]]) 27).start = 25 ∧
     (gtInnermostFuel 3
      (gtScopeNode 0 100
        [gtScopeLeaf 0 10,
         gtScopeNode 20 50 [gtScopeLeaf 25 30]]) 27).stop = 30 ∧
     (gtInnermostFuel 3
      (gtScopeNode 0 100
        [gtScopeLeaf 0 10,
         gtScopeNode 20 50 [gtScopeLeaf 25 30]]) 27).children = []) := by
  refine ⟨rfl, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h fuel
    exact gtInnermostFuel_nochild fuel s pos h
  · intro fuel c h
    exact gtInnermostFuel_somechild fuel s pos c h
  · intro hs fuel
    exact gtInnermostFuel_contains s pos hs fuel
  · exact gtLastChild_none_iff s pos
  · intro c h
    exact ⟨gtLastChild_some_mem s pos h, gtLastChild_some_contains s pos h⟩
  · decide

/-! ### Method-set, selection, and string tables -/

structure GtSelection where
  selKind : Int
  selRecv : Nat
  selObj : Option Nat
  selIndex : List Nat
  selIndirect : Bool
deriving DecidableEq

def gtSelKindString (kind : Int) : List Nat :=
  if kind = 0 then strC "fieldVal"
  else if kind = 1 then strC "methodVal"
  else if kind = 2 then strC "methodExpr"
  else strC "fieldVal"

def gtSelectionString (typeStr : Nat → List Nat) (sel : GtSelection) : List Nat :=
  typeStr sel.selRecv ++ [46] ++ strC "obj"

def gtSelectionType (sel : GtSelection) : Nat := sel.selRecv
def gtSelectionRecv (sel : GtSelection) : Nat := sel.selRecv
def gtSelectionKind (sel : GtSelection) : Int := sel.selKind
def gtSelectionObj (sel : GtSelection) : Option Nat := sel.selObj
def gtSelectionIndex (sel : GtSelection) : List Nat := sel.selIndex
def gtSelectionIndirect (sel : GtSelection) : Bool := sel.selIndirect

def gtLookupSelection (kind : Int) (recv : Nat) (obj : Option Nat)
    (index : List Nat) (indirect : Bool) : GtSelection :=
  { selKind := kind, selRecv := recv, selObj := obj,
    selIndex := index, selIndirect := indirect }

def gtNewMethodSet (ms : List Nat) : List Nat := ms
def gtMethodSetLen (ms : List Nat) : Nat := ms.length
def gtMethodSetAt? (ms : List Nat) (i : Nat) : Option Nat := nth? ms i
def gtMethodSetMethods (ms : List Nat) : List Nat := ms
def gtMethodSetString (ms : List Nat) : List Nat :=
  strC "method set of " ++ strC (toString ms.length)

theorem gotypesMethodSetAndSelection_contract (ms : List Nat) (i : Nat) (x : Nat)
    (kind : Int) (recv : Nat) (obj : Option Nat) (index : List Nat)
    (indirect : Bool) (typeStr : Nat → List Nat) :
    gtNewMethodSet ms = ms ∧
    gtMethodSetLen ms = ms.length ∧
    gtMethodSetMethods ms = ms ∧
    (gtMethodSetAt? ms i = some x ↔
      i < ms.length ∧ nth? ms i = some x) ∧
    (gtMethodSetAt? ms i = none ↔ ms.length ≤ i) ∧
    gtMethodSetString ms =
      strC "method set of " ++ strC (toString ms.length) ∧
    (gtMethodSetString ms).take 14 = strC "method set of " ∧
    (gtSelKindString 0 = strC "fieldVal" ∧
      gtSelKindString 1 = strC "methodVal" ∧
      gtSelKindString 2 = strC "methodExpr") ∧
    (kind ≠ 0 → kind ≠ 1 → kind ≠ 2 →
      gtSelKindString kind = strC "fieldVal") ∧
    (gtLookupSelection kind recv obj index indirect).selKind = kind ∧
    (gtLookupSelection kind recv obj index indirect).selRecv = recv ∧
    (gtLookupSelection kind recv obj index indirect).selObj = obj ∧
    (gtLookupSelection kind recv obj index indirect).selIndex = index ∧
    (gtLookupSelection kind recv obj index indirect).selIndirect = indirect ∧
    gtSelectionRecv (gtLookupSelection kind recv obj index indirect) = recv ∧
    gtSelectionType (gtLookupSelection kind recv obj index indirect) = recv ∧
    gtSelectionKind (gtLookupSelection kind recv obj index indirect) = kind ∧
    gtSelectionObj (gtLookupSelection kind recv obj index indirect) = obj ∧
    gtSelectionIndex (gtLookupSelection kind recv obj index indirect) = index ∧
    gtSelectionIndirect (gtLookupSelection kind recv obj index indirect) = indirect ∧
    gtSelectionString typeStr (gtLookupSelection kind recv obj index indirect) =
      typeStr recv ++ [46, 111, 98, 106] := by
  have hatfs : gtMethodSetAt? ms i = some x ↔
      i < ms.length ∧ nth? ms i = some x := by
    constructor
    · intro h
      exact ⟨nth?_some_lt h, h⟩
    · intro h; exact h.2
  have hatfn : gtMethodSetAt? ms i = none ↔ ms.length ≤ i := by
    unfold gtMethodSetAt?
    exact nth?_none_iff ms i
  have htake : (gtMethodSetString ms).take 14 = strC "method set of " := by
    have hlen : (strC "method set of ").length = 14 := by decide
    rw [gtMethodSetString]
    have h := GoSlicesMoreB.gsAppendSeq_take (strC "method set of ")
      (strC (toString ms.length))
    rw [hlen] at h
    exact h
  refine ⟨rfl, rfl, rfl, hatfs, hatfn, rfl, htake, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · decide
  · intro h0 h1 h2
    unfold gtSelKindString
    simp [h0, h1, h2]
  all_goals first
    | rfl
    | (unfold gtSelectionString gtLookupSelection
       have hobj : strC "obj" = [111, 98, 106] := by decide
       rw [hobj]
       simp [List.append_assoc])

/-! ### Package lifecycle (`gotypes_new_package`, setters, accessors) -/

structure GtPkg where
  path : List Nat
  name : List Nat
  scope : Nat
  imports : List Nat
  complete : Bool
  goVersion : List Nat
deriving DecidableEq

def gtNewPkg (path name : List Nat) : GtPkg :=
  { path := path, name := name, scope := 0, imports := [],
    complete := false, goVersion := [] }

def gtPkgComplete (p : GtPkg) : Bool := p.complete
def gtPkgName (p : GtPkg) : List Nat := p.name
def gtPkgPath (p : GtPkg) : List Nat := p.path
def gtPkgScope (p : GtPkg) : Nat := p.scope
def gtPkgImports (p : GtPkg) : List Nat := p.imports
def gtPkgMarkComplete (p : GtPkg) : GtPkg := { p with complete := true }
def gtPkgSetName (p : GtPkg) (name : List Nat) : GtPkg := { p with name := name }
def gtPkgSetImports (p : GtPkg) (imports : List Nat) : GtPkg :=
  { p with imports := imports }
def gtPkgString (p : GtPkg) : List Nat :=
  strC "package " ++ p.name ++ strC " (" ++ p.path ++ [41]
def gtPkgGoVersion (p : GtPkg) : List Nat := p.goVersion

theorem gotypesPackageLifecycle_contract (path name newName : List Nat)
    (imports : List Nat) (p : GtPkg) :
    (gtNewPkg path name).path = path ∧
    (gtNewPkg path name).name = name ∧
    (gtNewPkg path name).scope = 0 ∧
    (gtNewPkg path name).imports = [] ∧
    (gtNewPkg path name).complete = false ∧
    (gtNewPkg path name).goVersion = [] ∧
    gtPkgComplete p = p.complete ∧
    gtPkgName p = p.name ∧
    gtPkgPath p = p.path ∧
    gtPkgScope p = p.scope ∧
    gtPkgImports p = p.imports ∧
    gtPkgGoVersion p = p.goVersion ∧
    gtPkgComplete (gtPkgMarkComplete p) = true ∧
    (gtPkgMarkComplete p).path = p.path ∧
    (gtPkgMarkComplete p).name = p.name ∧
    (gtPkgMarkComplete p).scope = p.scope ∧
    (gtPkgMarkComplete p).imports = p.imports ∧
    (gtPkgMarkComplete p).goVersion = p.goVersion ∧
    gtPkgMarkComplete (gtPkgMarkComplete p) = gtPkgMarkComplete p ∧
    (gtPkgSetName p newName).name = newName ∧
    (gtPkgSetName p newName).path = p.path ∧
    (gtPkgSetName p newName).scope = p.scope ∧
    (gtPkgSetName p newName).imports = p.imports ∧
    (gtPkgSetName p newName).complete = p.complete ∧
    gtPkgSetName (gtPkgSetName p newName) newName =
      gtPkgSetName p newName ∧
    (gtPkgSetImports p imports).imports = imports ∧
    (gtPkgSetImports p imports).path = p.path ∧
    (gtPkgSetImports p imports).name = p.name ∧
    (gtPkgSetImports p imports).complete = p.complete ∧
    gtPkgSetImports (gtPkgSetImports p imports) imports =
      gtPkgSetImports p imports ∧
    gtPkgString p =
      strC "package " ++ p.name ++ strC " (" ++ p.path ++ [41] ∧
    (gtPkgString p).take 8 = strC "package " ∧
    (gtPkgString p).length = p.name.length + p.path.length + 11 := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    rfl, rfl, ?_, ?_⟩
  · have hlen1 : (strC "package ").length = 8 := by decide
    unfold gtPkgString
    rw [← hlen1]
    exact GoSlicesMoreB.gsAppendSeq_take (strC "package ")
      (p.name ++ (strC " (" ++ (p.path ++ [41])))
  · have hlen1 : (strC "package ").length = 8 := by decide
    have hlen2 : (strC " (").length = 2 := by decide
    unfold gtPkgString
    simp only [List.length_append, List.length_singleton]
    rw [hlen1, hlen2]
    omega

/-! ### Object/variable kind and flag tables -/

def gtObjKindString (kind : Int) : List Nat :=
  if kind = 0 then strC "bad"
  else if kind = 1 then strC "package"
  else if kind = 2 then strC "const"
  else if kind = 3 then strC "type"
  else if kind = 4 then strC "var"
  else if kind = 5 then strC "func"
  else if kind = 6 then strC "label"
  else if kind = 7 then strC "builtin"
  else if kind = 8 then strC "nil"
  else strC "bad"

def gtObjKindId (kind : Int) : List Nat := gtObjKindString kind
def gtObjectKindString (kind : Int) : List Nat := gtObjKindString kind

def gtVarKindString (kind : Int) : List Nat :=
  if kind = 0 then strC "field"
  else if kind = 1 then strC "recv"
  else if kind = 2 then strC "param"
  else if kind = 3 then strC "result"
  else if kind = 4 then strC "local"
  else if kind = 5 then strC "package"
  else strC "local"

structure GtVarObj where
  anonymous : Bool
  embedded : Bool
  isField : Bool
  varKind : Int
deriving DecidableEq

def gtVarAnonymous (o : GtVarObj) : Bool := o.anonymous
def gtVarEmbedded (o : GtVarObj) : Bool := o.embedded
def gtVarIsField (o : GtVarObj) : Bool := o.isField
def gtVarKind (o : GtVarObj) : Int := o.varKind
def gtVarSetKind (o : GtVarObj) (kind : Int) : GtVarObj :=
  { o with varKind := kind }

theorem gotypesKindTables_contract :
    (gtObjKindString 0 = strC "bad" ∧
      gtObjKindString 1 = strC "package" ∧
      gtObjKindString 2 = strC "const" ∧
      gtObjKindString 3 = strC "type" ∧
      gtObjKindString 4 = strC "var" ∧
      gtObjKindString 5 = strC "func" ∧
      gtObjKindString 6 = strC "label" ∧
      gtObjKindString 7 = strC "builtin" ∧
      gtObjKindString 8 = strC "nil") ∧
    (∀ kind, kind ≠ 0 → kind ≠ 1 → kind ≠ 2 → kind ≠ 3 → kind ≠ 4 →
      kind ≠ 5 → kind ≠ 6 → kind ≠ 7 → kind ≠ 8 →
      gtObjKindString kind = strC "bad") ∧
    (∀ kind, gtObjKindId kind = gtObjKindString kind) ∧
    (∀ kind, gtObjectKindString kind = gtObjKindString kind) ∧
    (gtVarKindString 0 = strC "field" ∧
      gtVarKindString 1 = strC "recv" ∧
      gtVarKindString 2 = strC "param" ∧
      gtVarKindString 3 = strC "result" ∧
      gtVarKindString 4 = strC "local" ∧
      gtVarKindString 5 = strC "package") ∧
    (∀ kind, kind ≠ 0 → kind ≠ 1 → kind ≠ 2 → kind ≠ 3 → kind ≠ 4 →
      kind ≠ 5 → gtVarKindString kind = strC "local") ∧
    (∀ o : GtVarObj,
      gtVarAnonymous o = o.anonymous ∧
      gtVarEmbedded o = o.embedded ∧
      gtVarIsField o = o.isField ∧
      gtVarKind o = o.varKind ∧
      (gtVarSetKind o 2).varKind = 2 ∧
      (gtVarSetKind o 2).anonymous = o.anonymous ∧
      (gtVarSetKind o 2).embedded = o.embedded ∧
      (gtVarSetKind o 2).isField = o.isField ∧
      gtVarSetKind (gtVarSetKind o 2) 2 = gtVarSetKind o 2) := by
  refine ⟨by decide, ?_, fun _ => rfl, fun _ => rfl, by decide, ?_, ?_⟩
  · intro kind h0 h1 h2 h3 h4 h5 h6 h7 h8
    unfold gtObjKindString
    simp [h0, h1, h2, h3, h4, h5, h6, h7, h8]
  · intro kind h0 h1 h2 h3 h4 h5
    unfold gtVarKindString
    simp [h0, h1, h2, h3, h4, h5]
  · intro o
    refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_⟩
    simp [gtVarSetKind]

end GoTypesMoreB

namespace GoReflectMoreB

/-! ## `goreflect.x` - method tables, field paths, map iterator, name rules -/

structure GrType where
  kind : Int
  name : List Nat
  chanDir : Int
  elem : Option GrType
  methods : List (List Nat × Nat)
  embeddeds : List GrType
  chanLen : Nat
  inTypes : List Nat
  outTypes : List Nat
  variadic : Bool
  len : Nat

def grMethodByName (ms : List (List Nat × Nat)) (name : List Nat) :
    Option (List Nat × Nat) :=
  match ms with
  | [] => none
  | m :: rest => if m.1 = name then some m else grMethodByName rest name

def grMethodByName_nil (name : List Nat) :
    grMethodByName [] name = none := rfl

def grMethodByName_cons_eq (x : List Nat × Nat)
    (rest : List (List Nat × Nat)) (name : List Nat) :
    grMethodByName (x :: rest) name =
      (if x.1 = name then some x else grMethodByName rest name) := rfl

def grMethodByName_cons_same (name : List Nat) (sig : Nat)
    (rest : List (List Nat × Nat)) :
    grMethodByName ((name, sig) :: rest) name = some (name, sig) := by
  simp [grMethodByName]

def grMethodByName_cons_ne (x : List Nat × Nat) (rest : List (List Nat × Nat))
    (name : List Nat) (h : x.1 ≠ name) :
    grMethodByName (x :: rest) name = grMethodByName rest name := by
  rw [grMethodByName_cons_eq, ite_eq_right h]

def grMethodByName_some_mem (ms : List (List Nat × Nat)) (name : List Nat)
    (m : List Nat × Nat) (h : grMethodByName ms name = some m) :
    m ∈ ms ∧ m.1 = name := by
  induction ms with
  | nil => simp [grMethodByName] at h
  | cons x rest ih =>
      unfold grMethodByName at h
      by_cases hx : x.1 = name
      · rw [ite_eq_left hx] at h
        simp at h
        subst h
        exact ⟨by simp, hx⟩
      · rw [ite_eq_right hx] at h
        rcases ih h with ⟨hm, hn⟩
        exact ⟨by simp [hm], hn⟩

def grMethodByName_none_iff (ms : List (List Nat × Nat)) (name : List Nat) :
    grMethodByName ms name = none ↔ ∀ m ∈ ms, m.1 ≠ name := by
  induction ms with
  | nil => simp [grMethodByName]
  | cons x rest ih =>
      unfold grMethodByName
      by_cases hx : x.1 = name
      · rw [ite_eq_left hx]
        constructor
        · intro h; cases h
        · intro hall
          exact absurd hx (hall x (by simp))
      · rw [ite_eq_right hx]
        rw [ih]
        constructor
        · intro hall m hm
          rw [List.mem_cons] at hm
          rcases hm with rfl | hrest
          · exact hx
          · exact hall m hrest
        · intro hall m hm
          exact hall m (by simp [hm])

def grMethodByName_isSome_iff (ms : List (List Nat × Nat)) (name : List Nat) :
    (grMethodByName ms name).isSome ↔ ∃ m ∈ ms, m.1 = name := by
  cases h : grMethodByName ms name with
  | none =>
      have hn := (grMethodByName_none_iff ms name).mp h
      constructor
      · intro hf; cases hf
      · intro hex; rcases hex with ⟨m, hm, hname⟩; exact absurd hname (hn m hm)
  | some m =>
      have hmem := grMethodByName_some_mem ms name m h
      constructor
      · intro _; exact ⟨m, hmem.1, hmem.2⟩
      · intro _; rfl

def grTypeMethodByName (t : GrType) (name : List Nat) :
    Option (List Nat × Nat) :=
  grMethodByName t.methods name

def grTypeNumMethod (t : GrType) : Nat := t.methods.length
def grTypeMethod? (t : GrType) (i : Nat) : Option (List Nat × Nat) :=
  nth? t.methods i

theorem goreflectTypeMethodLookup_contract (t : GrType) (name : List Nat)
    (i : Nat) (m : List Nat × Nat) :
    grTypeNumMethod t = t.methods.length ∧
    (grTypeMethod? t i = some m ↔
      i < t.methods.length ∧ nth? t.methods i = some m) ∧
    (grTypeMethod? t i = none ↔ t.methods.length ≤ i) ∧
    grTypeMethodByName t name = grMethodByName t.methods name ∧
    grMethodByName [] name = none ∧
    (grTypeMethodByName t name = some m → m ∈ t.methods ∧ m.1 = name) ∧
    (grTypeMethodByName t name = none ↔
      ∀ x ∈ t.methods, x.1 ≠ name) ∧
    ((grTypeMethodByName t name).isSome ↔
      ∃ x ∈ t.methods, x.1 = name) ∧
    (t.methods = [] → grTypeMethodByName t name = none) := by
  refine ⟨rfl, ?_, ?_, rfl, rfl, ?_, ?_, ?_, ?_⟩
  · constructor
    · intro h; exact ⟨nth?_some_lt h, h⟩
    · intro h; exact h.2
  · unfold grTypeMethod?
    exact nth?_none_iff t.methods i
  · intro h
    exact grMethodByName_some_mem t.methods name m h
  · exact grMethodByName_none_iff t.methods name
  · exact grMethodByName_isSome_iff t.methods name
  · intro h
    simp [grTypeMethodByName, grMethodByName, h]

/-! ### `goreflect_type_field_by_index` (`goreflect.x:699-714`) -/

structure GrField where
  name : List Nat
  kind : Int
  sub : List GrField

def grFieldByIndex (ownerKind : Int) (fields : List GrField) :
    List Nat → Option GrField
  | [] => none
  | i :: rest =>
      if ownerKind ≠ 25 then none
      else
        match nth? fields i with
        | none => none
        | some f =>
            if rest = [] then some f
            else if f.kind ≠ 25 then none
            else grFieldByIndex f.kind f.sub rest

def grFieldByIndex_nil (ownerKind : Int) (fields : List GrField) :
    grFieldByIndex ownerKind fields [] = none := rfl

def grFieldByIndex_cons (ownerKind : Int) (fields : List GrField)
    (i : Nat) (rest : List Nat) :
    grFieldByIndex ownerKind fields (i :: rest) =
      (if ownerKind ≠ 25 then none
       else
        match nth? fields i with
        | none => none
        | some f =>
            if rest = [] then some f
            else if f.kind ≠ 25 then none
            else grFieldByIndex f.kind f.sub rest) := rfl

theorem goreflectTypeFieldByIndex_contract (ownerKind : Int)
    (fields : List GrField) (i : Nat) (rest : List Nat) (f : GrField) :
    grFieldByIndex ownerKind fields [] = none ∧
    (ownerKind ≠ 25 → grFieldByIndex ownerKind fields (i :: rest) = none) ∧
    (ownerKind = 25 → nth? fields i = some f →
      grFieldByIndex ownerKind fields [i] = some f) ∧
    (ownerKind = 25 → nth? fields i = some f → rest ≠ [] →
      f.kind ≠ 25 → grFieldByIndex ownerKind fields (i :: rest) = none) ∧
    (ownerKind = 25 → nth? fields i = some f → rest ≠ [] →
      f.kind = 25 → grFieldByIndex ownerKind fields (i :: rest) =
        grFieldByIndex f.kind f.sub rest) ∧
    (ownerKind = 25 → nth? fields i = none →
      grFieldByIndex ownerKind fields (i :: rest) = none) := by
  refine ⟨grFieldByIndex_nil ownerKind fields, ?_, ?_, ?_, ?_, ?_⟩
  · intro hk
    rw [grFieldByIndex_cons, ite_eq_left hk]
  · intro hk hf
    rw [grFieldByIndex_cons, ite_eq_right (by omega : ¬ ownerKind ≠ 25)]
    rw [hf]
    simp
  · intro hk hf hrest hfk
    rw [grFieldByIndex_cons, ite_eq_right (by omega : ¬ ownerKind ≠ 25)]
    rw [hf]
    simp only
    rw [ite_eq_right hrest]
    rw [ite_eq_left hfk]
  · intro hk hf hrest hfk
    rw [grFieldByIndex_cons, ite_eq_right (by omega : ¬ ownerKind ≠ 25)]
    rw [hf]
    simp only
    rw [ite_eq_right hrest]
    rw [ite_eq_right (by omega : ¬ f.kind ≠ 25)]
  · intro hk hf0
    rw [grFieldByIndex_cons, ite_eq_right (by omega : ¬ ownerKind ≠ 25)]
    rw [hf0]

/-! ### Map iterator state (`goreflect.x:1794-1809`) -/

structure GrMapEntry where
  key : List Nat
  value : Nat

structure GrMapIter where
  entries : List GrMapEntry
  index : Nat

def grMapIterAt? (it : GrMapIter) : Option GrMapEntry :=
  if it.index < it.entries.length then nth? it.entries it.index else none

def grMapIterAt?_eq_nth (it : GrMapIter) :
    grMapIterAt? it = nth? it.entries it.index := by
  unfold grMapIterAt?
  by_cases h : it.index < it.entries.length
  · rw [ite_eq_left h]
  · rw [ite_eq_right h]
    have hn := (nth?_none_iff it.entries it.index).mpr (by omega)
    rw [hn]

def grMapIterKey? (it : GrMapIter) : Option (List Nat) :=
  match grMapIterAt? it with
  | some e => some e.key
  | none => none

def grMapIterValue? (it : GrMapIter) : Option Nat :=
  match grMapIterAt? it with
  | some e => some e.value
  | none => none

def grMapIterNext (it : GrMapIter) : GrMapIter :=
  { it with index := it.index + 1 }

def grMapIterReset (it : GrMapIter) : GrMapIter :=
  { it with index := 0 }

def grMapIterNextK : Nat → GrMapIter → GrMapIter
  | 0, it => it
  | k + 1, it => grMapIterNextK k (grMapIterNext it)

def grMapIterNextK_index (k : Nat) (it : GrMapIter) :
    (grMapIterNextK k it).index = it.index + k ∧
    (grMapIterNextK k it).entries = it.entries := by
  induction k generalizing it with
  | zero => simp [grMapIterNextK]
  | succ k ih =>
      have h1 := ih (grMapIterNext it)
      constructor
      · simp only [grMapIterNextK]
        rw [h1.1]
        simp only [grMapIterNext]
        omega
      · simp only [grMapIterNextK]
        rw [h1.2]
        rfl

theorem goreflectMapIter_contract (it : GrMapIter) (k : Nat)
    (x : List Nat) (v : Nat) :
    (grMapIterKey? it = some x ↔
      ∃ e, nth? it.entries it.index = some e ∧ e.key = x) ∧
    (grMapIterValue? it = some v ↔
      ∃ e, nth? it.entries it.index = some e ∧ e.value = v) ∧
    (it.entries.length ≤ it.index →
      grMapIterAt? it = none ∧ grMapIterKey? it = none ∧
        grMapIterValue? it = none) ∧
    ((grMapIterNext it).index = it.index + 1 ∧
      (grMapIterNext it).entries = it.entries) ∧
    ((grMapIterReset it).index = 0 ∧
      (grMapIterReset it).entries = it.entries ∧
      grMapIterReset (grMapIterReset it) = grMapIterReset it) ∧
    ((grMapIterNextK k it).index = it.index + k ∧
      (grMapIterNextK k it).entries = it.entries) ∧
    (grMapIterAt? (grMapIterNextK k it) =
      nth? it.entries (it.index + k)) := by
  have hat := grMapIterAt?_eq_nth it
  have hkey : grMapIterKey? it = some x ↔
      ∃ e, nth? it.entries it.index = some e ∧ e.key = x := by
    unfold grMapIterKey?
    rw [hat]
    cases h : nth? it.entries it.index with
    | none => simp
    | some e =>
        simp only [Option.some.injEq]
        constructor
        · intro hx; exact ⟨e, rfl, hx⟩
        · intro h; rcases h with ⟨e', he', hx⟩
          cases he'; exact hx
  have hval : grMapIterValue? it = some v ↔
      ∃ e, nth? it.entries it.index = some e ∧ e.value = v := by
    unfold grMapIterValue?
    rw [hat]
    cases h : nth? it.entries it.index with
    | none => simp
    | some e =>
        simp only [Option.some.injEq]
        constructor
        · intro hv; exact ⟨e, rfl, hv⟩
        · intro h; rcases h with ⟨e', he', hv⟩
          cases he'; exact hv
  refine ⟨hkey, hval, ?_, ?_, ?_, ?_, ?_⟩
  · intro hlen
    have hn : nth? it.entries it.index = none :=
      (nth?_none_iff it.entries it.index).mpr hlen
    have hatn : grMapIterAt? it = none := by rw [hat]; exact hn
    refine ⟨hatn, ?_, ?_⟩
    · unfold grMapIterKey?; rw [hatn]
    · unfold grMapIterValue?; rw [hatn]
  · refine ⟨rfl, rfl⟩
  · refine ⟨rfl, rfl, ?_⟩
    simp [grMapIterReset]
  · exact grMapIterNextK_index k it
  · rw [grMapIterAt?_eq_nth]
    have hk := grMapIterNextK_index k it
    rw [hk.1, hk.2]

/-! ### Exported-name rule after `goreflect_struct_field_is_exported` -/

def grExportedCode (c : Nat) : Bool := decide (65 ≤ c ∧ c ≤ 90)

def grExportedName : List Nat → Bool
  | [] => false
  | c :: _ => grExportedCode c

def grExportedName_cons_iff (c : Nat) (rest : List Nat) :
    grExportedName (c :: rest) = true ↔ 65 ≤ c ∧ c ≤ 90 := by
  unfold grExportedName grExportedCode
  simp

theorem goreflectExportName_contract :
    grExportedName [] = false ∧
    (∀ c rest, grExportedName (c :: rest) = true ↔ 65 ≤ c ∧ c ≤ 90) ∧
    grExportedName [65] = true ∧
    grExportedName [90] = true ∧
    grExportedName [97] = false ∧
    grExportedName [95] = false ∧
    grExportedName [64] = false ∧
    grExportedName [91] = false ∧
    grExportedName (strC "Field") = true ∧
    grExportedName (strC "field") = false ∧
    (∀ (f : GrField), grExportedName f.name = true →
      65 ≤ f.name.head?.getD 0 ∧ f.name.head?.getD 0 ≤ 90 ∧ f.name ≠ []) := by
  refine ⟨rfl, grExportedName_cons_iff, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, ?_⟩
  intro f h
  cases hn : f.name with
  | nil =>
      rw [hn] at h
      simp [grExportedName] at h
  | cons c rest =>
      have hc := (grExportedName_cons_iff c rest).mp (by simpa [hn] using h)
      refine ⟨?_, ?_, ?_⟩
      · simp; exact hc.1
      · simp; exact hc.2
      · simp

/-! ### Simple interface implementation (`goreflect_type_implements`, flat level) -/

def grReqsOk (tMethods : List (List Nat × Nat)) :
    List (List Nat × Nat) → Bool
  | [] => true
  | req :: rest =>
      let ok :=
        match grMethodByName tMethods req.1 with
        | some found => decide (found.2 = req.2)
        | none => false
      ok && grReqsOk tMethods rest

def grImplementsSimple (tMethods : List (List Nat × Nat)) (targetKind : Int)
    (reqs : List (List Nat × Nat)) : Bool :=
  if targetKind ≠ 20 then false else grReqsOk tMethods reqs

def grReqsOk_cons_iff (tMethods : List (List Nat × Nat))
    (req : List Nat × Nat) (rest : List (List Nat × Nat)) :
    grReqsOk tMethods (req :: rest) = true ↔
      (match grMethodByName tMethods req.1 with
       | some found => found.2 = req.2
       | none => False) ∧
      grReqsOk tMethods rest = true := by
  have hdef : grReqsOk tMethods (req :: rest) =
      ((match grMethodByName tMethods req.1 with
        | some found => decide (found.2 = req.2)
        | none => false) && grReqsOk tMethods rest) := rfl
  rw [hdef]
  cases h : grMethodByName tMethods req.1 with
  | none =>
      simp
  | some found =>
      by_cases heq : found.2 = req.2
      · have hdec : decide (found.2 = req.2) = true := decide_eq_true heq
        simp [heq]
      · have hdec : decide (found.2 = req.2) = false := decide_eq_false heq
        simp [heq]

theorem goreflectImplementsSimple_contract
    (tMethods : List (List Nat × Nat)) (targetKind : Int)
    (reqs : List (List Nat × Nat)) (req : List Nat × Nat) :
    (targetKind ≠ 20 → grImplementsSimple tMethods targetKind reqs = false) ∧
    (targetKind = 20 → reqs = [] →
      grImplementsSimple tMethods targetKind reqs = true) ∧
    (grImplementsSimple tMethods targetKind reqs = true ↔
      targetKind = 20 ∧ grReqsOk tMethods reqs = true) ∧
    (grReqsOk tMethods [] = true) ∧
    (grImplementsSimple tMethods 20 [] = true) ∧
    (grReqsOk tMethods (req :: []) = true ↔
      (∃ found, grMethodByName tMethods req.1 = some found ∧
        found.2 = req.2)) ∧
    ((grMethodByName tMethods req.1 = none) →
      grReqsOk tMethods (req :: []) = false) ∧
    (grReqsOk tMethods reqs = true →
      ∀ r ∈ reqs, ∃ found, grMethodByName tMethods r.1 = some found ∧
        found.2 = r.2) := by
  unfold grImplementsSimple
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro hk
    rw [ite_eq_left hk]
  · intro hk hreqs
    rw [ite_eq_right (by omega : ¬ targetKind ≠ 20)]
    rw [hreqs]
    rfl
  · constructor
    · intro h
      by_cases hk : targetKind ≠ 20
      · rw [ite_eq_left hk] at h; cases h
      · rw [ite_eq_right hk] at h
        exact ⟨by omega, h⟩
    · intro h
      rw [ite_eq_right (by omega : ¬ targetKind ≠ 20)]
      exact h.2
  · rfl
  · rfl
  · rw [grReqsOk_cons_iff]
    constructor
    · intro h
      have hmatch := h.1
      cases hh : grMethodByName tMethods req.1 with
      | none =>
          rw [hh] at hmatch
          exact False.elim hmatch
      | some found =>
          have ht : found.2 = req.2 := by simpa [hh] using hmatch
          exact ⟨found, rfl, ht⟩
    · intro h
      rcases h with ⟨found, hf, ht⟩
      refine ⟨?_, rfl⟩
      rw [hf]
      exact ht
  · intro hnone
    have hdef : grReqsOk tMethods (req :: []) =
        ((match grMethodByName tMethods req.1 with
          | some found => decide (found.2 = req.2)
          | none => false) && grReqsOk tMethods []) := rfl
    rw [hdef, hnone]
    rfl
  · intro hok r hr
    induction reqs generalizing r with
    | nil => simp at hr
    | cons head tail ih =>
        rw [List.mem_cons] at hr
        have hc := (grReqsOk_cons_iff tMethods head tail).mp hok
        rcases hr with hEq | hmem
        · subst r
          have hmatch := hc.1
          cases hh : grMethodByName tMethods head.1 with
          | none =>
              rw [hh] at hmatch
              exact False.elim hmatch
          | some found =>
              have ht : found.2 = head.2 := by simpa [hh] using hmatch
              exact ⟨found, rfl, ht⟩
        · exact ih hc.2 r hmem

/-! ### Assignability/convertibility branch laws -/

structure GrRT where
  kind : Int
  name : List Nat
  chanDir : Int
  elem : Option GrRT
  len : Nat

def grInvalidRT : GrRT :=
  { kind := 0, name := [], chanDir := 0, elem := none, len := 0 }

def grElemOrInvalid (t : GrRT) : GrRT :=
  match t.elem with
  | some e => e
  | none => grInvalidRT

def grIsIntKind (k : Int) : Bool := decide (2 ≤ k ∧ k ≤ 12)
def grIsFloatKind (k : Int) : Bool := decide (k = 13 ∨ k = 14)
def grIsComplexKind (k : Int) : Bool := decide (k = 15 ∨ k = 16)
def grIsKind (k want : Int) : Bool := decide (k = want)
def grIsNumericKind (k : Int) : Bool := grIsIntKind k || grIsFloatKind k

def grElemIsByteOrRune (t : GrRT) : Bool :=
  let e := grElemOrInvalid t
  decide (e.kind = 8 ∨ e.kind = 5)

def grIsIntKind_true_iff (k : Int) :
    grIsIntKind k = true ↔ 2 ≤ k ∧ k ≤ 12 := by simp [grIsIntKind]
def grIsFloatKind_true_iff (k : Int) :
    grIsFloatKind k = true ↔ k = 13 ∨ k = 14 := by simp [grIsFloatKind]
def grIsComplexKind_true_iff (k : Int) :
    grIsComplexKind k = true ↔ k = 15 ∨ k = 16 := by simp [grIsComplexKind]

def grIsNumericKind_ne_zero (k : Int) (h : grIsNumericKind k = true) :
    k ≠ 0 := by
  unfold grIsNumericKind at h
  by_cases hi : grIsIntKind k = true
  · have := (grIsIntKind_true_iff k).mp hi; omega
  · have hf : grIsFloatKind k = true := by
      cases hb : grIsFloatKind k <;> simp_all
    have := (grIsFloatKind_true_iff k).mp hf; omega

/-- `goreflect_type_assignable_to` (`goreflect.x:763-780`) with identity,
    underlying-identity and implements predicates abstracted as parameters. -/
def grAssignable (ident : GrRT → GrRT → Bool)
    (underlying : Bool → GrRT → GrRT → Bool)
    (impl : GrRT → GrRT → Bool) (t u : GrRT) : Bool :=
  if t.kind = 0 ∨ u.kind = 0 then ident t u
  else if ident t u = true then true
  else if u.kind = 20 then impl t u
  else if (t.kind = 18 ∧ u.kind = 18 ∧ t.chanDir = 3 ∧
           (u.chanDir = 1 ∨ u.chanDir = 2) ∧
           ident (grElemOrInvalid t) (grElemOrInvalid u) = true ∧
           (t.name = [] ∨ u.name = [])) then true
  else if t.kind = u.kind ∧ (t.name = [] ∨ u.name = []) then
    underlying false t u
  else false

/-- `goreflect_type_convertible_to` (`goreflect.x:833-867`): the branch
    truth table is represented as the disjunction of its true conditions
    after the invalid-type guard. -/
def grConvertible (ident : GrRT → GrRT → Bool)
    (underlying : Bool → GrRT → GrRT → Bool)
    (impl : GrRT → GrRT → Bool) (t u : GrRT) : Bool :=
  if t.kind = 0 ∨ u.kind = 0 then ident t u
  else
    grAssignable ident underlying impl t u ||
    underlying true t u ||
    (grIsNumericKind t.kind && grIsNumericKind u.kind) ||
    (grIsComplexKind t.kind && grIsComplexKind u.kind) ||
    (grIsIntKind t.kind && grIsKind u.kind 24) ||
    (grIsKind t.kind 24 && grIsKind u.kind 23 && grElemIsByteOrRune u) ||
    (grIsKind t.kind 23 && grIsKind u.kind 24 && grElemIsByteOrRune t) ||
    (grIsKind t.kind 23 && grIsKind u.kind 17 &&
      ident (grElemOrInvalid t) (grElemOrInvalid u)) ||
    (grIsKind t.kind 23 && grIsKind u.kind 22 &&
      grIsKind (grElemOrInvalid u).kind 17 &&
      ident (grElemOrInvalid t) (grElemOrInvalid (grElemOrInvalid u))) ||
    (grIsKind t.kind 22 && grIsKind u.kind 22 &&
      decide (t.name = []) && decide (u.name = []) &&
      underlying true (grElemOrInvalid t) (grElemOrInvalid u))

theorem goreflectAssignConvert_contract
    (ident : GrRT → GrRT → Bool)
    (underlying : Bool → GrRT → GrRT → Bool)
    (impl : GrRT → GrRT → Bool) (t u : GrRT) :
    ((t.kind = 0 ∨ u.kind = 0) →
      grAssignable ident underlying impl t u = ident t u ∧
      grConvertible ident underlying impl t u = ident t u) ∧
    (ident t u = true →
      grAssignable ident underlying impl t u = true ∧
      grConvertible ident underlying impl t u = true) ∧
    (¬ (t.kind = 0 ∨ u.kind = 0) → ident t u = false → u.kind = 20 →
      grAssignable ident underlying impl t u = impl t u) ∧
    (grAssignable ident underlying impl t u = true →
      grConvertible ident underlying impl t u = true) ∧
    (grIsNumericKind t.kind = true → grIsNumericKind u.kind = true →
      grConvertible ident underlying impl t u = true) ∧
    (grIsComplexKind t.kind = true → grIsComplexKind u.kind = true →
      grConvertible ident underlying impl t u = true) ∧
    (grIsIntKind t.kind = true → u.kind = 24 →
      grConvertible ident underlying impl t u = true) ∧
    (t.kind = 24 → u.kind = 23 → grElemIsByteOrRune u = true →
      grConvertible ident underlying impl t u = true) ∧
    (t.kind = 23 → u.kind = 17 →
      ident (grElemOrInvalid t) (grElemOrInvalid u) = true →
      grConvertible ident underlying impl t u = true) ∧
    (t.kind = 23 → u.kind = 22 →
      (grElemOrInvalid u).kind = 17 →
      ident (grElemOrInvalid t) (grElemOrInvalid (grElemOrInvalid u)) = true →
      grConvertible ident underlying impl t u = true) ∧
    (t.kind = 22 → u.kind = 22 → t.name = [] → u.name = [] →
      underlying true (grElemOrInvalid t) (grElemOrInvalid u) = true →
      grConvertible ident underlying impl t u = true) ∧
    (¬ (t.kind = 0 ∨ u.kind = 0) → ident t u = false → u.kind ≠ 20 →
      ¬ (t.kind = 18 ∧ u.kind = 18 ∧ t.chanDir = 3 ∧
          (u.chanDir = 1 ∨ u.chanDir = 2) ∧
          ident (grElemOrInvalid t) (grElemOrInvalid u) = true ∧
          (t.name = [] ∨ u.name = [])) →
      t.kind = u.kind → t.name = [] → t.kind = u.kind ∧
        grAssignable ident underlying impl t u =
          underlying false t u) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro hinv
    have hcnv : grConvertible ident underlying impl t u = ident t u := by
      unfold grConvertible
      rw [ite_eq_left hinv]
    have hasg : grAssignable ident underlying impl t u = ident t u := by
      unfold grAssignable
      rw [ite_eq_left hinv]
    exact ⟨hasg, hcnv⟩
  · intro hid
    have hasg : grAssignable ident underlying impl t u = true := by
      unfold grAssignable
      by_cases hinv : t.kind = 0 ∨ u.kind = 0
      · rw [ite_eq_left hinv]; exact hid
      · rw [ite_eq_right hinv]
        rw [ite_eq_left hid]
    have hcnv : grConvertible ident underlying impl t u = true := by
      unfold grConvertible
      by_cases hinv : t.kind = 0 ∨ u.kind = 0
      · rw [ite_eq_left hinv]; exact hid
      · rw [ite_eq_right hinv]
        simp [hasg]
    exact ⟨hasg, hcnv⟩
  · intro hinv hid hu
    unfold grAssignable
    rw [ite_eq_right hinv]
    rw [ite_eq_right (by simp [hid])]
    rw [ite_eq_left hu]
  · intro hasg
    unfold grConvertible
    by_cases hinv : t.kind = 0 ∨ u.kind = 0
    · rw [ite_eq_left hinv]
      unfold grAssignable at hasg
      rw [ite_eq_left hinv] at hasg
      exact hasg
    · rw [ite_eq_right hinv]
      simp [hasg]
  · intro ht hu
    have ht0 : t.kind ≠ 0 := grIsNumericKind_ne_zero t.kind ht
    have hu0 : u.kind ≠ 0 := grIsNumericKind_ne_zero u.kind hu
    have hinv : ¬ (t.kind = 0 ∨ u.kind = 0) := by omega
    unfold grConvertible
    rw [ite_eq_right hinv]
    have hb : (grIsNumericKind t.kind && grIsNumericKind u.kind) = true := by
      simp [ht, hu]
    simp [hb]
  · intro ht hu
    have ht0 : t.kind ≠ 0 := by
      have h := (grIsComplexKind_true_iff t.kind).mp ht; omega
    have hu0 : u.kind ≠ 0 := by
      have h := (grIsComplexKind_true_iff u.kind).mp hu; omega
    have hinv : ¬ (t.kind = 0 ∨ u.kind = 0) := by omega
    unfold grConvertible
    rw [ite_eq_right hinv]
    have hb : (grIsComplexKind t.kind && grIsComplexKind u.kind) = true := by
      simp [ht, hu]
    simp [hb]
  · intro ht hu
    have ht0 : t.kind ≠ 0 := by
      have h := (grIsIntKind_true_iff t.kind).mp ht; omega
    have hu0 : u.kind ≠ 0 := by omega
    have hinv : ¬ (t.kind = 0 ∨ u.kind = 0) := by omega
    unfold grConvertible
    rw [ite_eq_right hinv]
    simp [ht, hu, grIsKind]
  · intro ht hu he
    have ht0 : t.kind ≠ 0 := by omega
    have hu0 : u.kind ≠ 0 := by omega
    have hinv : ¬ (t.kind = 0 ∨ u.kind = 0) := by omega
    unfold grConvertible
    rw [ite_eq_right hinv]
    simp [ht, hu, grIsKind, he]
  · intro ht hu hi
    have ht0 : t.kind ≠ 0 := by omega
    have hu0 : u.kind ≠ 0 := by omega
    have hinv : ¬ (t.kind = 0 ∨ u.kind = 0) := by omega
    unfold grConvertible
    rw [ite_eq_right hinv]
    simp [ht, hu, grIsKind, hi]
  · intro ht hu hk hi
    have ht0 : t.kind ≠ 0 := by omega
    have hu0 : u.kind ≠ 0 := by omega
    have hinv : ¬ (t.kind = 0 ∨ u.kind = 0) := by omega
    unfold grConvertible
    rw [ite_eq_right hinv]
    simp [ht, hu, grIsKind, hk, hi]
  · intro ht hu htn hun hi
    have ht0 : t.kind ≠ 0 := by omega
    have hu0 : u.kind ≠ 0 := by omega
    have hinv : ¬ (t.kind = 0 ∨ u.kind = 0) := by omega
    unfold grConvertible
    rw [ite_eq_right hinv]
    simp [ht, hu, grIsKind, htn, hun, hi]
  · intro hinv hid hu hchan hk hn
    have hnotint : u.kind ≠ 20 := hu
    unfold grAssignable
    rw [ite_eq_right hinv]
    rw [ite_eq_right (by simp [hid])]
    rw [ite_eq_right hu]
    rw [ite_eq_right hchan]
    have hkind : t.kind = u.kind := hk
    rw [ite_eq_left ⟨hkind, Or.inl hn⟩]
    exact ⟨hkind, rfl⟩

end GoReflectMoreB

namespace GoAstMoreB

def gaAny {α : Type} (p : α → Bool) : List α → Bool
  | [] => false
  | x :: xs => if p x = true then true else gaAny p xs

def gaAny_eq_true_iff {α : Type} (p : α → Bool) (l : List α) :
    gaAny p l = true ↔ ∃ x ∈ l, p x = true := by
  induction l with
  | nil => simp [gaAny]
  | cons x xs ih =>
      unfold gaAny
      by_cases hx : p x = true
      · rw [ite_eq_left hx]
        constructor
        · intro _; exact ⟨x, by simp, hx⟩
        · intro _; rfl
      · rw [ite_eq_right hx]
        rw [ih]
        constructor
        · intro h; rcases h with ⟨y, hy, hp⟩; exact ⟨y, by simp [hy], hp⟩
        · intro h; rcases h with ⟨y, hy, hp⟩
          rw [List.mem_cons] at hy
          rcases hy with rfl | hys
          · exact absurd hp hx
          · exact ⟨y, hys, hp⟩

/-! ## `goast.x` - field/comment positions and literal ends -/

def gaOptD (d : Nat) : Option Nat → Nat
  | none => d
  | some v => v

structure GaField where
  namePositions : List Nat
  typePos : Option Nat
  typeEnd : Option Nat
  tagEnd : Option Nat

structure GaFieldList where
  opening : Nat
  fields : List GaField
  closing : Nat

def gaFieldPos (f : GaField) : Nat :=
  match f.namePositions with
  | [] => gaOptD 0 f.typePos
  | p :: _ => p

def gaFieldEnd (f : GaField) : Nat :=
  match f.tagEnd with
  | some e => e
  | none => gaOptD 0 f.typeEnd

def gaLastField? : List GaField → Option GaField
  | [] => none
  | f :: [] => some f
  | _ :: rest => gaLastField? rest

def gaLastField?_some_mem (fs : List GaField) (f : GaField)
    (h : gaLastField? fs = some f) : f ∈ fs := by
  induction fs with
  | nil => simp [gaLastField?] at h
  | cons x rest ih =>
      cases rest with
      | nil =>
          simp [gaLastField?] at h
          subst h
          simp
      | cons y ys =>
          simp [gaLastField?] at h
          have hm := ih h
          simp [hm]

def gaFieldListPos (fl : GaFieldList) : Nat :=
  if fl.opening ≠ 0 then fl.opening
  else match fl.fields with
    | [] => 0
    | f :: _ => gaFieldPos f

def gaFieldListEnd (fl : GaFieldList) : Nat :=
  if fl.closing ≠ 0 then fl.closing + 1
  else match gaLastField? fl.fields with
    | some f => gaFieldEnd f
    | none => 0

def gaFieldCount (f : GaField) : Nat :=
  if f.namePositions = [] then 1 else f.namePositions.length

def gaNumFieldsAux : List GaField → Nat
  | [] => 0
  | f :: rest => gaFieldCount f + gaNumFieldsAux rest

def gaNumFields (fl : GaFieldList) : Nat := gaNumFieldsAux fl.fields

def gaFieldCount_pos (f : GaField) : 1 ≤ gaFieldCount f := by
  unfold gaFieldCount
  by_cases h : f.namePositions = []
  · rw [ite_eq_left h]; omega
  · rw [ite_eq_right h]
    cases hn : f.namePositions with
    | nil => exact absurd hn h
    | cons c cs => simp

def gaNumFieldsAux_ge_length (fs : List GaField) :
    fs.length ≤ gaNumFieldsAux fs := by
  induction fs with
  | nil => simp [gaNumFieldsAux]
  | cons f rest ih =>
      simp only [List.length_cons, gaNumFieldsAux]
      have hpos := gaFieldCount_pos f
      omega

theorem goastFieldListPositions_contract (fl : GaFieldList) (f : GaField)
    (i : Nat) (head : Nat) :
    gaLastField? [] = none ∧
    (gaLastField? (f :: []) = some f) ∧
    (gaLastField? fl.fields = some f → f ∈ fl.fields) ∧
    (fl.opening ≠ 0 → gaFieldListPos fl = fl.opening) ∧
    (fl.opening = 0 → fl.fields = [] → gaFieldListPos fl = 0) ∧
    (fl.opening = 0 → fl.fields = f :: [] →
      gaFieldListPos fl = gaFieldPos f) ∧
    (fl.closing ≠ 0 → gaFieldListEnd fl = fl.closing + 1) ∧
    (fl.closing = 0 → fl.fields = [] → gaFieldListEnd fl = 0) ∧
    (fl.closing = 0 → fl.fields = f :: [] →
      gaFieldListEnd fl = gaFieldEnd f) ∧
    (f.namePositions = [] →
      gaFieldPos f = gaOptD 0 f.typePos) ∧
    (∀ rest, f.namePositions = head :: rest →
      gaFieldPos f = head) ∧
    (f.tagEnd = some i → gaFieldEnd f = i) ∧
    (f.tagEnd = none → gaFieldEnd f = gaOptD 0 f.typeEnd) ∧
    gaNumFields { opening := 0, fields := [], closing := 0 } = 0 ∧
    (gaNumFields { opening := 0, fields := [f], closing := 0 } =
      gaFieldCount f) ∧
    (fl.fields.length ≤ gaNumFields fl) ∧
    (1 ≤ gaFieldCount f) := by
  refine ⟨rfl, rfl, fun h => gaLastField?_some_mem fl.fields f h, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, rfl, rfl, gaNumFieldsAux_ge_length fl.fields, gaFieldCount_pos f⟩
  · intro h; unfold gaFieldListPos; rw [ite_eq_left h]
  · intro ho hf; unfold gaFieldListPos; rw [ite_eq_right (by omega : ¬ fl.opening ≠ 0)]; rw [hf]
  · intro ho hf; unfold gaFieldListPos; rw [ite_eq_right (by omega : ¬ fl.opening ≠ 0)]; rw [hf]
  · intro h; unfold gaFieldListEnd; rw [ite_eq_left h]
  · intro hc hf; unfold gaFieldListEnd; rw [ite_eq_right (by omega : ¬ fl.closing ≠ 0)]; rw [hf]; rfl
  · intro hc hf; unfold gaFieldListEnd; rw [ite_eq_right (by omega : ¬ fl.closing ≠ 0)]; rw [hf]; rfl
  · intro h; unfold gaFieldPos; rw [h]
  · intro rest h; unfold gaFieldPos; rw [h]
  · intro h; unfold gaFieldEnd; rw [h]
  · intro h; unfold gaFieldEnd; rw [h]

/-! ### Comments, literals, and option positions -/

def gaBasicLitEnd (valuePos valueEnd : Nat) (value : List Nat) : Nat :=
  if valueEnd ≠ 0 then valueEnd else valuePos + value.length

def gaCommentEnd (slash : Nat) (text : List Nat) : Nat :=
  slash + text.length

def gaCommentGroupPos : List (Nat × List Nat) → Nat
  | [] => 0
  | c :: _ => c.1

def gaCommentGroupEndAux (lastEnd : Nat) : List (Nat × List Nat) → Nat
  | [] => lastEnd
  | c :: rest => gaCommentGroupEndAux (gaCommentEnd c.1 c.2) rest

def gaCommentGroupEnd (g : List (Nat × List Nat)) : Nat :=
  gaCommentGroupEndAux 0 g

def gaCommentGroupEndAux_append_single (acc : Nat)
    (g : List (Nat × List Nat)) (c : Nat × List Nat) :
    gaCommentGroupEndAux acc (g ++ [c]) = gaCommentEnd c.1 c.2 := by
  induction g generalizing acc with
  | nil => rfl
  | cons x rest ih =>
      simp only [List.cons_append, gaCommentGroupEndAux]
      exact ih (gaCommentEnd x.1 x.2)

theorem goastCommentAndLiteral_contract (valuePos valueEnd : Nat)
    (value : List Nat) (slash : Nat) (text : List Nat)
    (g : List (Nat × List Nat)) (c : Nat × List Nat) :
    (gaBasicLitEnd valuePos valueEnd value =
      if valueEnd ≠ 0 then valueEnd else valuePos + value.length) ∧
    (valueEnd ≠ 0 → gaBasicLitEnd valuePos valueEnd value = valueEnd) ∧
    (valueEnd = 0 → gaBasicLitEnd valuePos valueEnd value = valuePos + value.length) ∧
    (valueEnd = 0 → valuePos ≤ gaBasicLitEnd valuePos valueEnd value) ∧
    (gaCommentEnd slash text = slash + text.length) ∧
    (slash ≤ gaCommentEnd slash text) ∧
    (gaCommentGroupPos [] = 0) ∧
    (gaCommentGroupPos (c :: g) = c.1) ∧
    (gaCommentGroupEnd [] = 0) ∧
    (gaCommentGroupEnd [c] = gaCommentEnd c.1 c.2) ∧
    (gaCommentGroupEnd (g ++ [c]) = gaCommentEnd c.1 c.2) ∧
    (gaCommentGroupEndAux slash (c :: g) =
      gaCommentGroupEndAux (gaCommentEnd c.1 c.2) g) := by
  refine ⟨rfl, ?_, ?_, ?_, rfl, by unfold gaCommentEnd; omega, rfl, rfl, rfl, ?_, ?_, rfl⟩
  · intro h; unfold gaBasicLitEnd; rw [ite_eq_left h]
  · intro h; unfold gaBasicLitEnd; rw [ite_eq_right (by simp [h])]
  · intro h; rw [gaBasicLitEnd, ite_eq_right (by simp [h])]; omega
  · simp [gaCommentGroupEnd, gaCommentGroupEndAux]
  · exact gaCommentGroupEndAux_append_single 0 g c

/-! ### Children extraction and preorder walk -/

inductive GaNode where
  | ident (pos : Nat) (name : List Nat)
  | basic (pos : Nat) (value : List Nat)
  | paren (x : GaNode)
  | star (x : GaNode)
  | unary (op : Nat) (x : GaNode)
  | binary (x y : GaNode)
  | selector (x : GaNode) (name : List Nat)
  | call (fn : GaNode) (args : List GaNode)
  | ellipsis (elt : Option GaNode)
  | bad (a b : Nat)

def gaChildren : GaNode → List GaNode
  | GaNode.ident _ _ => []
  | GaNode.basic _ _ => []
  | GaNode.paren x => [x]
  | GaNode.star x => [x]
  | GaNode.unary _ x => [x]
  | GaNode.binary x y => [x, y]
  | GaNode.selector x name => [x, GaNode.ident 0 name]
  | GaNode.call fn args => fn :: args
  | GaNode.ellipsis none => []
  | GaNode.ellipsis (some e) => [e]
  | GaNode.bad _ _ => []

def gaAll {α : Type} (p : α → Bool) : List α → Bool
  | [] => true
  | x :: xs => if p x = true then gaAll p xs else false

def gaAll_eq_true_iff {α : Type} (p : α → Bool) (l : List α) :
    gaAll p l = true ↔ ∀ x ∈ l, p x = true := by
  induction l with
  | nil => simp [gaAll]
  | cons x xs ih =>
      unfold gaAll
      by_cases hx : p x = true
      · rw [ite_eq_left hx]
        rw [ih]
        constructor
        · intro hall y hy
          rw [List.mem_cons] at hy
          rcases hy with rfl | hys
          · exact hx
          · exact hall y hys
        · intro hall y hy
          exact hall y (by simp [hy])
      · rw [ite_eq_right hx]
        constructor
        · intro h; cases h
        · intro hall
          exact absurd (hall x (by simp)) hx

def gaPreorder (f : GaNode → Bool) : Nat → GaNode → Bool
  | 0, _ => true
  | fuel + 1, n =>
      if f n = true then gaAll (fun c => gaPreorder f fuel c) (gaChildren n)
      else false

theorem goastChildrenAndPreorder_contract (f : GaNode → Bool) (fuel : Nat)
    (x y : GaNode) (args : List GaNode) :
    gaChildren (GaNode.ident 3 [97]) = [] ∧
    gaChildren (GaNode.basic 4 [49]) = [] ∧
    gaChildren (GaNode.paren x) = [x] ∧
    gaChildren (GaNode.star x) = [x] ∧
    gaChildren (GaNode.unary 12 x) = [x] ∧
    gaChildren (GaNode.binary x y) = [x, y] ∧
    gaChildren (GaNode.selector x [102]) = [x, GaNode.ident 0 [102]] ∧
    gaChildren (GaNode.call x args) = x :: args ∧
    gaChildren (GaNode.ellipsis none) = [] ∧
    gaChildren (GaNode.ellipsis (some x)) = [x] ∧
    (gaPreorder f 0 x = true) ∧
    (f x = false → gaPreorder f (fuel + 1) x = false) ∧
    (gaPreorder f (fuel + 1) x = true ↔
      f x = true ∧ ∀ c ∈ gaChildren x, gaPreorder f fuel c = true) ∧
    (f (GaNode.paren x) = true → gaPreorder f fuel x = true →
      gaPreorder f (fuel + 1) (GaNode.paren x) = true) ∧
    (f (GaNode.binary x y) = true → gaPreorder f fuel x = true →
      gaPreorder f fuel y = true →
      gaPreorder f (fuel + 1) (GaNode.binary x y) = true) ∧
    (f (GaNode.ellipsis (some x)) = true → gaPreorder f fuel x = true →
      gaPreorder f (fuel + 1) (GaNode.ellipsis (some x)) = true) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, ?_⟩
  · intro hf
    unfold gaPreorder
    rw [ite_eq_right (by simp [hf])]
  · change (if f x = true then gaAll (fun c => gaPreorder f fuel c) (gaChildren x) else false) = true ↔
      f x = true ∧ ∀ c ∈ gaChildren x, gaPreorder f fuel c = true
    by_cases hx : f x = true
    · rw [ite_eq_left hx]
      constructor
      · intro h
        exact ⟨hx, (gaAll_eq_true_iff (fun c => gaPreorder f fuel c) (gaChildren x)).mp h⟩
      · intro h
        exact (gaAll_eq_true_iff (fun c => gaPreorder f fuel c) (gaChildren x)).mpr h.2
    · rw [ite_eq_right hx]
      constructor
      · intro h; cases h
      · intro h; exact absurd h.1 hx
  · intro hfx hx
    unfold gaPreorder
    rw [ite_eq_left hfx]
    rw [gaAll_eq_true_iff]
    intro c hc
    have hc' : c = x := by simpa [gaChildren] using hc
    subst hc'
    exact hx
  · intro hfx hx hy
    unfold gaPreorder
    rw [ite_eq_left hfx]
    rw [gaAll_eq_true_iff]
    intro c hc
    simp [gaChildren] at hc
    rcases hc with rfl | rfl
    · exact hx
    · exact hy
  · intro hfx hx
    unfold gaPreorder
    rw [ite_eq_left hfx]
    rw [gaAll_eq_true_iff]
    intro c hc
    have hc' : c = x := by simpa [gaChildren] using hc
    subst hc'
    exact hx

/-! ### Comment-map update/filter (`goast.x:1340-1395`) -/

structure GaKey where
  pos : Nat
  stop : Nat
  text : List Nat

def gaKeySame (a b : GaKey) : Bool :=
  decide (a.pos = b.pos ∧ a.stop = b.stop ∧ a.text = b.text)

def gaKeySame_true_iff (a b : GaKey) :
    gaKeySame a b = true ↔ a.pos = b.pos ∧ a.stop = b.stop ∧ a.text = b.text := by
  unfold gaKeySame
  simp

structure GaEntry where
  key : GaKey
  groups : List (List Nat)

structure GaCM where
  entries : List GaEntry
  comments : List (List Nat)

def gaFlattenGroups : List GaEntry → List (List Nat)
  | [] => []
  | e :: rest => e.groups ++ gaFlattenGroups rest

def gaMapEntries (node : GaKey) (gs : List (List Nat)) : List GaEntry → List GaEntry
  | [] => []
  | e :: rest =>
      let e' := if gaKeySame e.key node = true then
          { e with groups := e.groups ++ gs } else e
      e' :: gaMapEntries node gs rest

def gaCMUpdate (cm : GaCM) (node : GaKey) (gs : List (List Nat)) : GaCM :=
  let out := gaMapEntries node gs cm.entries
  { entries := out, comments := gaFlattenGroups out }

def gaKeyIn (keys : List GaKey) (k : GaKey) : Bool :=
  match keys with
  | [] => false
  | x :: xs => if gaKeySame x k = true then true else gaKeyIn xs k

def gaKeyIn_true_iff (keys : List GaKey) (k : GaKey) :
    gaKeyIn keys k = true ↔ ∃ x ∈ keys, gaKeySame x k = true := by
  induction keys with
  | nil => simp [gaKeyIn]
  | cons y ys ih =>
      unfold gaKeyIn
      by_cases hy : gaKeySame y k = true
      · rw [ite_eq_left hy]
        constructor
        · intro _; exact ⟨y, by simp, hy⟩
        · intro _; rfl
      · rw [ite_eq_right hy]
        rw [ih]
        constructor
        · intro h; rcases h with ⟨x, hx, hp⟩; exact ⟨x, by simp [hx], hp⟩
        · intro h; rcases h with ⟨x, hx, hp⟩
          rw [List.mem_cons] at hx
          rcases hx with rfl | hxs
          · exact absurd hp hy
          · exact ⟨x, hxs, hp⟩

def gaFilterEntries (keys : List GaKey) : List GaEntry → List GaEntry
  | [] => []
  | e :: rest =>
      if gaKeyIn keys e.key = true then
        e :: gaFilterEntries keys rest
      else gaFilterEntries keys rest

def gaCMFilter (cm : GaCM) (keys : List GaKey) : GaCM :=
  { entries := gaFilterEntries keys cm.entries, comments := cm.comments }

theorem goastCommentMapUpdateFilter_contract (cm : GaCM) (node : GaKey)
    (gs : List (List Nat)) (keys : List GaKey) (e : GaEntry) :
    (gaKeySame node node = true) ∧
    (gaKeySame e.key node = true →
      gaKeySame node e.key = true) ∧
    (gaCMUpdate cm node gs).entries.length = cm.entries.length ∧
    ((gaCMUpdate cm node gs).entries) = gaMapEntries node gs cm.entries ∧
    ((gaCMUpdate cm node gs).comments =
      gaFlattenGroups (gaCMUpdate cm node gs).entries) ∧
    ((∀ o ∈ cm.entries, gaKeySame o.key node = false) →
      gaMapEntries node gs cm.entries = cm.entries ∧
      (gaCMUpdate cm node gs).entries = cm.entries) ∧
    (gaCMFilter cm keys).comments = cm.comments ∧
    (gaCMFilter cm keys).entries.length ≤ cm.entries.length ∧
    (gaCMFilter cm keys).entries = gaFilterEntries keys cm.entries ∧
    (e ∈ gaFilterEntries keys cm.entries ↔
      e ∈ cm.entries ∧ gaKeyIn keys e.key = true) ∧
    (gaKeyIn keys e.key = true ↔
      ∃ x ∈ keys, gaKeySame x e.key = true) := by
  have hself : gaKeySame node node = true := by
    rw [gaKeySame_true_iff]; exact ⟨rfl, rfl, rfl⟩
  have hsym : gaKeySame e.key node = true → gaKeySame node e.key = true := by
    intro h; rw [gaKeySame_true_iff] at h ⊢; exact ⟨h.1.symm, h.2.1.symm, h.2.2.symm⟩
  have hlen : (gaMapEntries node gs cm.entries).length = cm.entries.length := by
    induction cm.entries with
    | nil => rfl
    | cons o rest ih =>
        unfold gaMapEntries
        dsimp only
        by_cases h : gaKeySame o.key node = true
        · rw [ite_eq_left h]
          simp [List.length_cons, ih]
        · rw [ite_eq_right h]
          simp [List.length_cons, ih]
  have hflat : (gaCMUpdate cm node gs).comments =
      gaFlattenGroups (gaCMUpdate cm node gs).entries := rfl
  have hnone_aux : ∀ (l : List GaEntry),
      (∀ o ∈ l, gaKeySame o.key node = false) →
      gaMapEntries node gs l = l := by
    intro l
    induction l with
    | nil => intro _; rfl
    | cons o rest ih =>
        intro hall
        unfold gaMapEntries
        dsimp only
        have ho : gaKeySame o.key node = false :=
          hall o (by rw [List.mem_cons]; exact Or.inl rfl)
        rw [ite_eq_right (by simp [ho])]
        have hrest : ∀ x ∈ rest, gaKeySame x.key node = false := by
          intro x hx; exact hall x (by rw [List.mem_cons]; exact Or.inr hx)
        rw [ih hrest]
  have hnone : (∀ o ∈ cm.entries, gaKeySame o.key node = false) →
      gaMapEntries node gs cm.entries = cm.entries := hnone_aux cm.entries
  have hfmem : e ∈ gaFilterEntries keys cm.entries ↔
      e ∈ cm.entries ∧ gaKeyIn keys e.key = true := by
    induction cm.entries with
    | nil => simp [gaFilterEntries]
    | cons o rest ih =>
        unfold gaFilterEntries
        by_cases hk : gaKeyIn keys o.key = true
        · rw [ite_eq_left hk]
          simp only [List.mem_cons]
          constructor
          · intro hm
            rcases hm with rfl | hrest
            · exact ⟨Or.inl rfl, hk⟩
            · have hr := ih.mp hrest
              exact ⟨Or.inr hr.1, hr.2⟩
          · intro hm
            rcases hm with ⟨hmem, hgie⟩
            rcases hmem with rfl | hrest
            · exact Or.inl rfl
            · exact Or.inr (ih.mpr ⟨hrest, hgie⟩)
        · rw [ite_eq_right hk]
          rw [ih]
          constructor
          · intro h; rcases h with ⟨hm, hg⟩; exact ⟨by simp [hm], hg⟩
          · intro h; rcases h with ⟨hm, hg⟩
            rw [List.mem_cons] at hm
            rcases hm with rfl | hrest
            · exact absurd hg hk
            · exact ⟨hrest, hg⟩
  have hflen : (gaFilterEntries keys cm.entries).length ≤ cm.entries.length := by
    induction cm.entries with
    | nil => simp [gaFilterEntries]
    | cons o rest ih =>
        unfold gaFilterEntries
        by_cases hk : gaKeyIn keys o.key = true
        · rw [ite_eq_left hk]
          simp only [List.length_cons]; omega
        · rw [ite_eq_right hk]
          simp only [List.length_cons]; omega
  refine ⟨hself, hsym, hlen, rfl, hflat, ?_, rfl, hflen, rfl, hfmem,
    gaKeyIn_true_iff keys e.key⟩
  · intro hall
    have hu := hnone hall
    exact ⟨hu, hu⟩

/-! ### Package exports and merge (`goast.x:1512-1570`) -/

inductive GaDeclMini where
  | funcDecl (name : List Nat) (recvExported : Bool)
  | typeDecl (name : List Nat)
  | valueDecl (name : List Nat)
  | other

structure GaFileMini where
  pkgName : List Nat
  decls : List GaDeclMini

structure GaPkgMini where
  name : List Nat
  scope : Nat
  imports : List Nat
  files : List GaFileMini

def gaExportedName : List Nat → Bool
  | [] => false
  | c :: _ => decide (65 ≤ c ∧ c ≤ 90)

def gaDeclExports : GaDeclMini → Bool
  | GaDeclMini.funcDecl name recv => gaExportedName name || recv
  | GaDeclMini.typeDecl name => gaExportedName name
  | GaDeclMini.valueDecl name => gaExportedName name
  | GaDeclMini.other => false

def gaAnyDecl : List GaDeclMini → Bool
  | [] => false
  | d :: rest => if gaDeclExports d = true then true else gaAnyDecl rest

def gaFileExports (f : GaFileMini) : Bool :=
  if f.pkgName = strC "main" then false else gaAnyDecl f.decls

def gaAnyFile : List GaFileMini → Bool
  | [] => false
  | f :: rest => if gaFileExports f = true then true else gaAnyFile rest

def gaPkgExports (pkg : GaPkgMini) : Bool := gaAnyFile pkg.files

def gaMergeFiles (_mode : Nat) (pkg : GaPkgMini) (files : List GaFileMini) :
    GaPkgMini := { pkg with files := pkg.files ++ files }

def gaAnyDecl_true_iff (decls : List GaDeclMini) :
    gaAnyDecl decls = true ↔ ∃ d ∈ decls, gaDeclExports d = true := by
  induction decls with
  | nil => simp [gaAnyDecl]
  | cons d rest ih =>
      unfold gaAnyDecl
      by_cases hd : gaDeclExports d = true
      · rw [ite_eq_left hd]
        constructor
        · intro _; exact ⟨d, by simp, hd⟩
        · intro _; rfl
      · rw [ite_eq_right hd]
        rw [ih]
        constructor
        · intro h; rcases h with ⟨x, hx, hp⟩; exact ⟨x, by simp [hx], hp⟩
        · intro h; rcases h with ⟨x, hx, hp⟩
          rw [List.mem_cons] at hx
          rcases hx with rfl | hxs
          · exact absurd hp hd
          · exact ⟨x, hxs, hp⟩

def gaAnyFile_true_iff (files : List GaFileMini) :
    gaAnyFile files = true ↔ ∃ f ∈ files, gaFileExports f = true := by
  induction files with
  | nil => simp [gaAnyFile]
  | cons f rest ih =>
      unfold gaAnyFile
      by_cases hf : gaFileExports f = true
      · rw [ite_eq_left hf]
        constructor
        · intro _; exact ⟨f, by simp, hf⟩
        · intro _; rfl
      · rw [ite_eq_right hf]
        rw [ih]
        constructor
        · intro h; rcases h with ⟨x, hx, hp⟩; exact ⟨x, by simp [hx], hp⟩
        · intro h; rcases h with ⟨x, hx, hp⟩
          rw [List.mem_cons] at hx
          rcases hx with rfl | hxs
          · exact absurd hp hf
          · exact ⟨x, hxs, hp⟩

theorem goastPackageExportsAndMerge_contract (pkg : GaPkgMini)
    (files : List GaFileMini) (f : GaFileMini) (_mode : Nat) (d : GaDeclMini) :
    (f.pkgName = strC "main" → gaFileExports f = false) ∧
    (f.pkgName ≠ strC "main" →
      (gaFileExports f = true ↔
        ∃ x ∈ f.decls, gaDeclExports x = true)) ∧
    (gaPkgExports pkg = true ↔
      ∃ g ∈ pkg.files, gaFileExports g = true) ∧
    (pkg.files = [] → gaPkgExports pkg = false) ∧
    (d = GaDeclMini.funcDecl [65] false → gaDeclExports d = true) ∧
    (d = GaDeclMini.funcDecl [97] true → gaDeclExports d = true) ∧
    (d = GaDeclMini.funcDecl [97] false → gaDeclExports d = false) ∧
    (d = GaDeclMini.typeDecl [90] → gaDeclExports d = true) ∧
    (d = GaDeclMini.valueDecl [95] → gaDeclExports d = false) ∧
    (gaMergeFiles _mode pkg files).name = pkg.name ∧
    (gaMergeFiles _mode pkg files).scope = pkg.scope ∧
    (gaMergeFiles _mode pkg files).imports = pkg.imports ∧
    (gaMergeFiles _mode pkg files).files = pkg.files ++ files ∧
    (gaMergeFiles _mode pkg files).files.length =
      pkg.files.length + files.length ∧
    (gaMergeFiles _mode pkg files).files.take pkg.files.length = pkg.files := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, rfl, rfl, rfl, rfl, ?_, ?_⟩
  · intro hm; unfold gaFileExports; rw [ite_eq_left hm]
  · intro hnm
    unfold gaFileExports
    rw [ite_eq_right hnm]
    exact gaAnyDecl_true_iff f.decls
  · exact gaAnyFile_true_iff pkg.files
  · intro hnil
    unfold gaPkgExports
    rw [hnil]
    rfl
  · intro hd
    subst d
    rfl
  · intro hd
    subst d
    rfl
  · intro hd
    subst d
    rfl
  · intro hd
    subst d
    rfl
  · intro hd
    subst d
    rfl
  · simp [gaMergeFiles]
  · simp [gaMergeFiles]

end GoAstMoreB


namespace GoScannerMoreB

/-! ### Construction, end position, error count (`goscanner.x:36-43,453-455,528-534`) -/

def gsHasBom : List Nat → Bool
  | 65279 :: _ => true
  | _ => false

def gsStart (text : List Nat) : Nat := if gsHasBom text then 1 else 0

structure GsScanState where
  text : List Nat
  offset : Nat
  line : Nat
  column : Nat
  scanComments : Bool
  errorCount : Nat
  token : Nat
  literal : List Nat
  tokenPos : Nat

def gsNew (text : List Nat) (scanComments : Bool) : GsScanState :=
  { text := text, offset := gsStart text, line := 1, column := 1,
    scanComments := scanComments, errorCount := 0, token := 0,
    literal := [], tokenPos := gsStart text }

def gsScannerInit (text : List Nat) (scanComments : Bool) : GsScanState :=
  gsNew text scanComments

def gsScannerEnd (s : GsScanState) : Nat := s.tokenPos

def gsErrorCount (s : GsScanState) : Nat := s.errorCount

theorem goscannerNewAndAccessors_contract (text : List Nat) (sc : Bool) :
    (gsNew text sc).text = text ∧
    (gsNew text sc).line = 1 ∧
    (gsNew text sc).column = 1 ∧
    (gsNew text sc).scanComments = sc ∧
    (gsNew text sc).errorCount = 0 ∧
    (gsNew text sc).token = 0 ∧
    (gsNew text sc).literal = [] ∧
    (gsNew text sc).tokenPos = gsStart text ∧
    (gsNew text sc).offset = gsStart text ∧
    gsStart [] = 0 ∧
    (∀ rest : List Nat, gsStart (65279 :: rest) = 1) ∧
    (∀ (c : Nat) (rest : List Nat), c ≠ 65279 → gsStart (c :: rest) = 0) ∧
    gsStart text ≤ 1 ∧
    gsScannerInit text sc = gsNew text sc ∧
    gsScannerEnd (gsNew text sc) = gsStart text ∧
    gsErrorCount (gsNew text sc) = 0 := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, rfl, rfl, rfl⟩
  · intro rest; rfl
  · intro c rest hc
    unfold gsStart gsHasBom
    by_cases h : c = 65279
    · exact absurd h hc
    · simp [h]
  · unfold gsStart gsHasBom
    cases text with
    | nil => simp
    | cons c rest =>
        by_cases h : c = 65279
        · subst h; simp
        · simp [h]

/-! ### Character access, peek and advance (`goscanner.x:45-72`) -/

def gsCharAt (text : List Nat) (i : Nat) : Nat :=
  match nth? text i with
  | some c => c
  | none => 0

def gsPeek (s : GsScanState) : Nat :=
  if s.offset ≥ s.text.length then 0 else gsCharAt s.text s.offset

def gsPeekAt (s : GsScanState) (ahead : Nat) : Nat :=
  if s.offset + ahead ≥ s.text.length then 0
  else gsCharAt s.text (s.offset + ahead)

def gsAdvance (s : GsScanState) : Nat × GsScanState :=
  if s.offset ≥ s.text.length then (0, s)
  else
    let ch := gsCharAt s.text s.offset
    let s1 := { s with offset := s.offset + 1 }
    if ch = 10 then
      (ch, { s1 with line := s1.line + 1, column := 1 })
    else
      (ch, { s1 with column := s1.column + 1 })

theorem goscannerPeekAdvance_contract (s : GsScanState) (ahead c : Nat)
    (hget : nth? s.text s.offset = some c) :
    (s.offset ≥ s.text.length →
      gsPeek s = 0 ∧ gsPeekAt s ahead = 0 ∧
      gsAdvance s = (0, s)) ∧
    (s.offset < s.text.length →
      gsPeek s = c ∧
      (s.offset + ahead < s.text.length →
        gsPeekAt s ahead = gsCharAt s.text (s.offset + ahead)) ∧
      (s.offset + ahead ≥ s.text.length → gsPeekAt s ahead = 0) ∧
      (gsAdvance s).1 = c ∧
      (gsAdvance s).2.offset = s.offset + 1 ∧
      (gsAdvance s).2.text = s.text ∧
      (gsAdvance s).2.scanComments = s.scanComments ∧
      (c = 10 →
        (gsAdvance s).2.line = s.line + 1 ∧ (gsAdvance s).2.column = 1) ∧
      (c ≠ 10 →
        (gsAdvance s).2.line = s.line ∧
        (gsAdvance s).2.column = s.column + 1)) := by
  have hlt : s.offset < s.text.length := nth?_some_lt hget
  refine ⟨?_, ?_⟩
  · intro hge
    have hge' : s.offset ≥ s.text.length := hge
    have hpeek : gsPeek s = 0 := by
      unfold gsPeek
      rw [ite_eq_left hge']
    have hpAt : gsPeekAt s ahead = 0 := by
      unfold gsPeekAt
      have hsum : s.offset + ahead ≥ s.text.length := by omega
      rw [ite_eq_left hsum]
    have hadv : gsAdvance s = (0, s) := by
      unfold gsAdvance
      rw [ite_eq_left hge']
    exact ⟨hpeek, hpAt, hadv⟩
  · intro _
    have hnot : ¬ s.offset ≥ s.text.length := by omega
    have hchar : gsCharAt s.text s.offset = c := by
      unfold gsCharAt
      rw [hget]
    have hpeek : gsPeek s = c := by
      unfold gsPeek
      rw [ite_eq_right hnot]
      exact hchar
    have hadvBody : gsAdvance s =
        if c = 10 then
          (c, { s with offset := s.offset + 1, line := s.line + 1, column := 1 })
        else
          (c, { s with offset := s.offset + 1, column := s.column + 1 }) := by
      unfold gsAdvance
      rw [ite_eq_right hnot]
      dsimp only
      rw [hchar]
    refine ⟨hpeek, ?_, ?_, ?_⟩
    · intro hltAhead
      have hnotAhead : ¬ s.offset + ahead ≥ s.text.length := by omega
      unfold gsPeekAt
      rw [ite_eq_right hnotAhead]
    · intro hgeAhead
      unfold gsPeekAt
      rw [ite_eq_left hgeAhead]
    · rw [hadvBody]
      by_cases hc10 : c = 10
      · rw [ite_eq_left hc10]
        exact ⟨rfl, rfl, rfl, rfl, by intro _; exact ⟨rfl, rfl⟩, by intro h; exact absurd hc10 h⟩
      · rw [ite_eq_right hc10]
        exact ⟨rfl, rfl, rfl, rfl, by intro h; exact absurd h hc10, by intro _; exact ⟨rfl, rfl⟩⟩

/-! ### Whitespace skipping (`goscanner.x:101-111`) -/

structure GsSkipState where
  text : List Nat
  offset : Nat

def gsIsSpace (c : Nat) : Bool :=
  c = 32 || c = 9 || c = 13 || c = 10

def gsSkipSuffix : List Nat → List Nat
  | [] => []
  | c :: rest => if gsIsSpace c = true then gsSkipSuffix rest else c :: rest

def gsSkipCount (l : List Nat) : Nat := l.length - (gsSkipSuffix l).length

def gsSkipOffset (s : GsSkipState) : Nat :=
  s.offset + gsSkipCount (s.text.drop s.offset)

def gsSkipSpace (s : GsSkipState) : GsSkipState :=
  { s with offset := gsSkipOffset s }

def gsSkipSuffix_len_le (l : List Nat) :
    (gsSkipSuffix l).length ≤ l.length := by
  induction l with
  | nil => simp [gsSkipSuffix]
  | cons c rest ih =>
      unfold gsSkipSuffix
      by_cases h : gsIsSpace c = true
      · rw [ite_eq_left h]
        simp only [List.length_cons]
        omega
      · rw [ite_eq_right h]
        simp

def gsSkipSuffix_stop (l : List Nat) (c : Nat)
    (h : (gsSkipSuffix l).head? = some c) : gsIsSpace c = false := by
  induction l with
  | nil => simp [gsSkipSuffix] at h
  | cons x rest ih =>
      unfold gsSkipSuffix at h
      by_cases hx : gsIsSpace x = true
      · rw [ite_eq_left hx] at h
        exact ih h
      · rw [ite_eq_right hx] at h
        have hxf : gsIsSpace x = false := by
          cases hb : gsIsSpace x <;> simp_all
        simp at h
        rw [← h]
        exact hxf

def gsSkipSuffix_idem (l : List Nat) :
    gsSkipSuffix (gsSkipSuffix l) = gsSkipSuffix l := by
  cases h : gsSkipSuffix l with
  | nil => rfl
  | cons c rest =>
      have hns : gsIsSpace c = false :=
        gsSkipSuffix_stop l c (by rw [h]; simp)
      unfold gsSkipSuffix
      rw [ite_eq_right (by simp [hns])]

def gsSkipSuffix_drop (l : List Nat) :
    l.drop (gsSkipCount l) = gsSkipSuffix l := by
  induction l with
  | nil => rfl
  | cons c rest ih =>
      unfold gsSkipCount gsSkipSuffix
      by_cases h : gsIsSpace c = true
      · rw [ite_eq_left h]
        have hle := gsSkipSuffix_len_le rest
        have hcount : (c :: rest).length - (gsSkipSuffix rest).length =
            ((rest.length - (gsSkipSuffix rest).length) + 1) := by
          simp only [List.length_cons]
          omega
        rw [hcount, List.drop_succ_cons]
        exact ih
      · rw [ite_eq_right h]
        have hcount : (c :: rest).length - (c :: rest).length = 0 := by omega
        rw [hcount]
        rfl

def gsSkipSuffix_take_space (l : List Nat) :
    ∀ c ∈ l.take (gsSkipCount l), gsIsSpace c = true := by
  induction l with
  | nil => intro c hc; simp at hc
  | cons x rest ih =>
      intro c hc
      unfold gsSkipCount at hc
      by_cases hx : gsIsSpace x = true
      · have hskip : gsSkipSuffix (x :: rest) = gsSkipSuffix rest := by
          simp [gsSkipSuffix, hx]
        rw [hskip] at hc
        have hlen : (x :: rest).length - (gsSkipSuffix rest).length =
            (rest.length - (gsSkipSuffix rest).length) + 1 := by
          simp only [List.length_cons]
          have hle := gsSkipSuffix_len_le rest
          omega
        rw [hlen] at hc
        rw [List.take_succ_cons] at hc
        simp only [List.mem_cons] at hc
        rcases hc with rfl | hc'
        · exact hx
        · exact ih c hc'
      · have hskip : gsSkipSuffix (x :: rest) = x :: rest := by
          unfold gsSkipSuffix; rw [ite_eq_right hx]
        rw [hskip] at hc
        have hlen : (x :: rest).length - (x :: rest).length = 0 := by omega
        rw [hlen] at hc
        simp at hc

def gsSkipSpace_drop (s : GsSkipState) :
    s.text.drop (gsSkipOffset s) = gsSkipSuffix (s.text.drop s.offset) := by
  unfold gsSkipOffset
  rw [← List.drop_drop]
  exact gsSkipSuffix_drop (s.text.drop s.offset)

def gsSkipState_idempotent (s : GsSkipState) :
    gsSkipOffset (gsSkipSpace s) = gsSkipOffset s := by
  unfold gsSkipSpace
  unfold gsSkipOffset
  dsimp only
  have hdrop'' : s.text.drop
      (s.offset + ((s.text.drop s.offset).length -
        (gsSkipSuffix (s.text.drop s.offset)).length)) =
      gsSkipSuffix (s.text.drop s.offset) := by
    simpa [gsSkipCount, gsSkipOffset] using gsSkipSpace_drop s
  have hcount0 : gsSkipCount
      (s.text.drop (s.offset + gsSkipCount (s.text.drop s.offset))) = 0 := by
    rw [show gsSkipCount
        (s.text.drop (s.offset + gsSkipCount (s.text.drop s.offset))) =
        (s.text.drop
          (s.offset + ((s.text.drop s.offset).length -
            (gsSkipSuffix (s.text.drop s.offset)).length))).length -
        (gsSkipSuffix (s.text.drop
          (s.offset + ((s.text.drop s.offset).length -
            (gsSkipSuffix (s.text.drop s.offset)).length)))).length from rfl]
    rw [hdrop'', gsSkipSuffix_idem]
    omega
  rw [hcount0]
  omega

def nth?_eq_getElem? (l : List Nat) : ∀ (i : Nat),
    nth? l i = l[i]? := by
  intro i
  induction l generalizing i with
  | nil =>
      cases i <;> rfl
  | cons a rest ih =>
      cases i with
      | zero => rfl
      | succ i =>
          simp only [nth?]
          exact ih i

def nth?_drop_eq (l : List Nat) (k i : Nat) :
    nth? (l.drop k) i = nth? l (k + i) := by
  rw [nth?_eq_getElem? (l.drop k) i, nth?_eq_getElem? l (k + i),
    List.getElem?_drop]

def nth?_eq_head?_drop (l : List Nat) (i : Nat) :
    nth? l i = (l.drop i).head? := by
  rw [nth?_eq_getElem? l i, List.head?_eq_getElem?, List.getElem?_drop]
  simp

def nth?_mem (l : List Nat) : ∀ (i c : Nat),
    nth? l i = some c → c ∈ l := by
  intro i c h
  induction l generalizing i with
  | nil => simp [nth?] at h
  | cons a rest ih =>
      cases i with
      | zero =>
          simp [nth?] at h
          subst h
          simp
      | succ i =>
          have h' : nth? rest i = some c := by simpa [nth?] using h
          exact List.mem_cons_of_mem a (ih i h')

def nth?_take (l : List Nat) : ∀ (k j : Nat), j < k →
    nth? (l.take k) j = nth? l j := by
  intro k j
  induction k generalizing l j with
  | zero => intro h; omega
  | succ k ih =>
      intro h
      cases l with
      | nil => simp
      | cons a rest =>
          cases j with
          | zero =>
              rw [List.take_succ_cons]
              rfl
          | succ j =>
              rw [List.take_succ_cons]
              simp only [nth?]
              exact ih rest j (by omega)

def nth?_take_mem (l : List Nat) (k j c : Nat) (hj : j < k)
    (h : nth? l j = some c) : c ∈ l.take k := by
  apply nth?_mem (l.take k) j c
  rw [nth?_take l k j hj, h]

theorem goscannerSkipSpace_contract (s : GsSkipState) :
    (s.offset ≤ gsSkipOffset s) ∧
    (s.offset ≤ s.text.length → gsSkipOffset s ≤ s.text.length) ∧
    (s.text.length ≤ s.offset → gsSkipOffset s = s.offset) ∧
    (s.offset < s.text.length →
      gsIsSpace (gsCharAt s.text s.offset) = false → gsSkipOffset s = s.offset) ∧
    (gsSkipOffset s < s.text.length →
      gsIsSpace (gsCharAt s.text (gsSkipOffset s)) = false) ∧
    (∀ i c, s.offset ≤ i → i < gsSkipOffset s →
      nth? s.text i = some c → gsIsSpace c = true) ∧
    gsSkipOffset (gsSkipSpace s) = gsSkipOffset s := by
  have hle : s.offset ≤ gsSkipOffset s := by
    unfold gsSkipOffset gsSkipCount
    have := gsSkipSuffix_len_le (s.text.drop s.offset)
    omega
  have hdrop := gsSkipSpace_drop s
  refine ⟨hle, ?_, ?_, ?_, ?_, ?_, gsSkipState_idempotent s⟩
  · intro hleLen
    unfold gsSkipOffset gsSkipCount
    have hls : (s.text.drop s.offset).length = s.text.length - s.offset := List.length_drop
    have hrem := gsSkipSuffix_len_le (s.text.drop s.offset)
    omega
  · intro hge
    have hdropNil : s.text.drop s.offset = [] := (List.drop_eq_nil_iff).mpr hge
    have hcount : gsSkipCount (s.text.drop s.offset) = 0 := by
      unfold gsSkipCount
      rw [hdropNil]
      simp [gsSkipSuffix]
    unfold gsSkipOffset
    rw [hcount]
    omega
  · intro hlt hns
    cases hs : s.text.drop s.offset with
    | nil =>
        have hge : s.text.length ≤ s.offset := (List.drop_eq_nil_iff).mp hs
        omega
    | cons x rest =>
        have hnth : nth? (s.text.drop s.offset) 0 = some x := by rw [hs]; rfl
        have hx : x = gsCharAt s.text s.offset := by
          have h0 : nth? (s.text.drop s.offset) 0 = nth? s.text (s.offset + 0) :=
            nth?_drop_eq s.text s.offset 0
          rw [hnth] at h0
          have h0' : nth? s.text s.offset = some x := by
            simpa using h0.symm
          unfold gsCharAt
          rw [h0']
        have hnsx : gsIsSpace x = false := by
          rw [hx]; exact hns
        have hcount : gsSkipCount (s.text.drop s.offset) = 0 := by
          unfold gsSkipCount
          rw [hs]
          have hskip : gsSkipSuffix (x :: rest) = x :: rest := by
            unfold gsSkipSuffix; rw [ite_eq_right (by simp [hnsx])]
          rw [hskip]
          simp
        unfold gsSkipOffset
        rw [hcount]
        omega
  · intro hpos
    have hremNon : 0 < (gsSkipSuffix (s.text.drop s.offset)).length := by
      rw [← hdrop, List.length_drop]
      omega
    cases hrem : gsSkipSuffix (s.text.drop s.offset) with
    | nil => rw [hrem] at hremNon; simp at hremNon
    | cons c rest =>
        have hhead : (s.text.drop (gsSkipOffset s)).head? = some c := by
          rw [hdrop, hrem]; simp
        have hnth : nth? s.text (gsSkipOffset s) = some c := by
          rw [nth?_eq_head?_drop]
          exact hhead
        have hchar : gsCharAt s.text (gsSkipOffset s) = c := by
          unfold gsCharAt; rw [hnth]
        rw [hchar]
        exact gsSkipSuffix_stop (s.text.drop s.offset) c (by rw [hrem]; simp)
  · intro i c hge hlt hnth
    let suffix := s.text.drop s.offset
    let j := i - s.offset
    have hi : i = s.offset + j := by omega
    have hjlt : j < gsSkipCount suffix := by
      have hlt' : i < s.offset + gsSkipCount suffix := by
        simpa [gsSkipOffset, suffix] using hlt
      omega
    have hsuffix_nth : nth? suffix j = some c := by
      change nth? (s.text.drop s.offset) j = some c
      rw [nth?_drop_eq s.text s.offset j, ← hi]
      exact hnth
    have hmem : c ∈ suffix.take (gsSkipCount suffix) :=
      nth?_take_mem suffix (gsSkipCount suffix) j c hjlt hsuffix_nth
    exact gsSkipSuffix_take_space suffix c hmem



/-! ### Error-list operations (`goscanner.x:461-522,536-547`) -/

structure GsScanError where
  pos : Nat
  msg : List Nat
deriving DecidableEq

structure GsErrorList where
  items : List GsScanError

def gsErrDefault : GsScanError := { pos := 0, msg := [] }

def gsErrorString (e : GsScanError) : List Nat :=
  strC "scanner: " ++ e.msg

def gsErrorListAdd (l : GsErrorList) (e : GsScanError) : GsErrorList :=
  { items := l.items ++ [e] }

def gsErrorListLen (l : GsErrorList) : Nat := l.items.length

def gsErrorListReset (_l : GsErrorList) : GsErrorList :=
  { items := [] }

def gsJoinRest : List GsScanError → List Nat
  | [] => []
  | e :: es => 10 :: (e.msg ++ gsJoinRest es)

def gsErrorListError (l : GsErrorList) : List Nat :=
  match l.items with
  | [] => []
  | e :: es => e.msg ++ gsJoinRest es

def gsMemMsg (m : List Nat) : List (List Nat) → Bool
  | [] => false
  | x :: xs => if x = m then true else gsMemMsg m xs

def gsDedupAux (seen : List (List Nat)) :
    List GsScanError → List GsScanError
  | [] => []
  | e :: es =>
      if gsMemMsg e.msg seen = true then gsDedupAux seen es
      else e :: gsDedupAux (e.msg :: seen) es

def gsErrorListRemoveMultiples (l : GsErrorList) : GsErrorList :=
  { items := gsDedupAux [] l.items }

def gsDedupAux_len_le (seen : List (List Nat)) :
    ∀ (l : List GsScanError), (gsDedupAux seen l).length ≤ l.length := by
  intro l
  induction l generalizing seen with
  | nil => simp [gsDedupAux]
  | cons e es ih =>
      unfold gsDedupAux
      by_cases h : gsMemMsg e.msg seen = true
      · rw [ite_eq_left h]
        simp only [List.length_cons]
        have := ih seen
        omega
      · rw [ite_eq_right h]
        simp only [List.length_cons]
        have := ih (e.msg :: seen)
        omega

def gsDedupAux_mem_orig (seen : List (List Nat)) :
    ∀ (l : List GsScanError), ∀ x ∈ gsDedupAux seen l, x ∈ l := by
  intro l
  induction l generalizing seen with
  | nil => intro x hx; simp [gsDedupAux] at hx
  | cons e es ih =>
      intro x hx
      unfold gsDedupAux at hx
      by_cases h : gsMemMsg e.msg seen = true
      · rw [ite_eq_left h] at hx
        exact List.mem_cons_of_mem e (ih seen x hx)
      · rw [ite_eq_right h] at hx
        simp only [List.mem_cons] at hx
        rcases hx with rfl | htail
        · exact List.mem_cons_self
        · exact List.mem_cons_of_mem e (ih (e.msg :: seen) x htail)

theorem goscannerErrorListOps_contract (l : GsErrorList) (e : GsScanError)
    (m : List Nat) :
    gsErrorString e = strC "scanner: " ++ e.msg ∧
    (gsErrorListAdd l e).items = l.items ++ [e] ∧
    (gsErrorListAdd l e).items.length = l.items.length + 1 ∧
    e ∈ (gsErrorListAdd l e).items ∧
    (∀ x, x ∈ l.items → x ∈ (gsErrorListAdd l e).items) ∧
    gsErrorListLen l = l.items.length ∧
    (gsErrorListReset l).items = [] ∧
    gsErrorListLen (gsErrorListReset l) = 0 ∧
    gsErrorListError { items := [] } = [] ∧
    gsErrorListError { items := [e] } = e.msg ∧
    (l.items = [] → gsErrorListError l = []) ∧
    (gsErrorListRemoveMultiples l).items.length ≤ l.items.length ∧
    (∀ x ∈ (gsErrorListRemoveMultiples l).items, x ∈ l.items) ∧
    (gsErrorListRemoveMultiples { items := [] }).items = [] ∧
    (gsErrorListRemoveMultiples { items := [e] }).items = [e] ∧
    (gsMemMsg m [] = false) ∧
    gsErrorListError { items := [gsErrDefault] } = [] ∧
    gsDedupAux [] [{ pos := 1, msg := strC "x" }, { pos := 2, msg := strC "x" }] =
      [{ pos := 1, msg := strC "x" }] := by
  refine ⟨rfl, rfl, ?_, ?_, ?_, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, ?_, ?_, rfl, ?_, by decide⟩
  · simp [gsErrorListAdd]
  · simp [gsErrorListAdd]
  · intro x hx; simp [gsErrorListAdd, hx]
  · simp [gsErrorListError, gsJoinRest]
  · intro hnil
    unfold gsErrorListError
    rw [hnil]
  · unfold gsErrorListRemoveMultiples
    dsimp only
    exact gsDedupAux_len_le [] l.items
  · intro x hx
    unfold gsErrorListRemoveMultiples at hx
    dsimp only at hx
    exact gsDedupAux_mem_orig [] l.items x hx
  · rfl
  · simp [gsErrorListRemoveMultiples, gsDedupAux, gsMemMsg]
  · simp [gsErrorListError, gsJoinRest, gsErrDefault]

def gsStrLt : List Nat → List Nat → Bool
  | [], [] => false
  | [], _ :: _ => true
  | _ :: _, [] => false
  | a :: as, b :: bs =>
      if a < b then true else if b < a then false else gsStrLt as bs

def gsStrLt_irrefl (x : List Nat) : gsStrLt x x = false := by
  induction x with
  | nil => rfl
  | cons a as ih =>
      unfold gsStrLt
      have h1 : ¬ a < a := Nat.lt_irrefl a
      rw [ite_eq_right h1]
      have h2 : ¬ a < a := Nat.lt_irrefl a
      rw [ite_eq_right h2]
      exact ih

def gsErrorListLess (l : GsErrorList) (i j : Nat) : Bool :=
  match nth? l.items i, nth? l.items j with
  | some a, some b =>
      if a.pos ≠ b.pos then decide (a.pos < b.pos) else gsStrLt a.msg b.msg
  | _, _ => false

def gsErrGet (l : GsErrorList) (i : Nat) : GsScanError :=
  match nth? l.items i with
  | some e => e
  | none => gsErrDefault

def gsErrSetAt : List GsScanError → Nat → GsScanError → List GsScanError
  | [], _, _ => []
  | _ :: xs, 0, v => v :: xs
  | x :: xs, i + 1, v => x :: gsErrSetAt xs i v

def gsErrorListSwap (l : GsErrorList) (i j : Nat) : GsErrorList :=
  let ei := gsErrGet l i
  let ej := gsErrGet l j
  let items1 := gsErrSetAt l.items i ej
  { items := gsErrSetAt items1 j ei }

def gsErrSetAt_length (xs : List GsScanError) :
    ∀ (i : Nat) (v : GsScanError), (gsErrSetAt xs i v).length = xs.length := by
  intro i v
  induction xs generalizing i with
  | nil => cases i <;> rfl
  | cons x rest ih =>
      cases i with
      | zero => rfl
      | succ i =>
          simp [gsErrSetAt, ih]

def gsErrSetAt_get_same (xs : List GsScanError) :
    ∀ (i : Nat) (e : GsScanError), nth? xs i = some e →
      gsErrSetAt xs i e = xs := by
  intro i e hi
  induction xs generalizing i with
  | nil => simp [nth?] at hi
  | cons x rest ih =>
      cases i with
      | zero =>
          simp [nth?] at hi
          subst hi
          rfl
      | succ i =>
          have hi' : nth? rest i = some e := by simpa [nth?] using hi
          simp only [gsErrSetAt]
          rw [ih i hi']

theorem goscannerErrorListLessSwap_contract (l : GsErrorList) (i j : Nat)
    (a b : GsScanError) :
    (nth? l.items i = some a → nth? l.items j = some b →
      a.pos ≠ b.pos →
      gsErrorListLess l i j = decide (a.pos < b.pos)) ∧
    (nth? l.items i = some a → nth? l.items j = some b →
      a.pos = b.pos →
      gsErrorListLess l i j = gsStrLt a.msg b.msg) ∧
    (nth? l.items i = some a → gsErrorListLess l i i = false) ∧
    (∀ x : List Nat, gsStrLt x x = false) ∧
    (gsErrorListSwap l i j).items.length = l.items.length ∧
    (nth? l.items i = some a → gsErrorListSwap l i i = l) := by
  refine ⟨?_, ?_, ?_, gsStrLt_irrefl, ?_, ?_⟩
  · intro hi hj hne
    unfold gsErrorListLess
    rw [hi, hj]
    dsimp only
    rw [ite_eq_left hne]
  · intro hi hj heq
    unfold gsErrorListLess
    rw [hi, hj]
    dsimp only
    rw [ite_eq_right (by intro h; exact h heq)]
  · intro hi
    unfold gsErrorListLess
    rw [hi]
    dsimp only
    rw [ite_eq_right (by simp)]
    exact gsStrLt_irrefl a.msg
  · unfold gsErrorListSwap
    dsimp only
    rw [gsErrSetAt_length, gsErrSetAt_length]
  · intro hi
    unfold gsErrorListSwap
    dsimp only
    have hget : gsErrGet l i = a := by
      unfold gsErrGet
      rw [hi]
    simp only [hget]
    rw [gsErrSetAt_get_same l.items i a hi]
    rw [gsErrSetAt_get_same l.items i a hi]

end GoScannerMoreB


namespace GoParserMoreB

/-! ### Token cursor shared by parser dispatch models -/

abbrev gpEOF : Nat := 1
abbrev gpCOMMA : Nat := 52
abbrev gpIDENT : Nat := 4
abbrev gpPERIOD : Nat := 53
abbrev gpMUL : Nat := 14
abbrev gpADD : Nat := 12
abbrev gpSUB : Nat := 13
abbrev gpNOT : Nat := 43
abbrev gpXOR : Nat := 19
abbrev gpAND : Nat := 17
abbrev gpRETURN : Nat := 80
abbrev gpLBRACE : Nat := 51
abbrev gpGO : Nat := 72
abbrev gpDEFER : Nat := 67
abbrev gpSEMICOLON : Nat := 57
abbrev gpRBRACE : Nat := 56
abbrev gpLBRACK : Nat := 50
abbrev gpMAPK : Nat := 77
abbrev gpCHAN : Nat := 63
abbrev gpFUNC : Nat := 71
abbrev gpSTRUCT : Nat := 82
abbrev gpINTERFACE : Nat := 76
abbrev gpARROW : Nat := 36

structure GpState where
  tokens : List Nat
  index : Nat
  failed : Bool
deriving DecidableEq

def gpTok (p : GpState) : Nat :=
  match nth? p.tokens p.index with
  | some t => t
  | none => gpEOF

def gpAdvance (p : GpState) : GpState :=
  { p with index := p.index + 1 }

/-! ### Expression lists (`goparser.x:262-270`) -/

inductive GpExpr where
  | atom (tok : Nat)
  | unary (op : Nat) (x : GpExpr)
  | star (x : GpExpr)
deriving DecidableEq

def gpAtomParse (p : GpState) : GpExpr × GpState :=
  (GpExpr.atom (gpTok p), gpAdvance p)

def gpExprListModel : Nat → GpState → List GpExpr × GpState
  | 0, p => ([], p)
  | fuel + 1, p =>
      let r := gpAtomParse p
      let a := r.1
      let p1 := r.2
      if gpTok p1 = gpCOMMA ∧ p1.failed = false then
        let rest := gpExprListModel fuel (gpAdvance p1)
        (a :: rest.1, rest.2)
      else ([a], p1)

def gpExprListModel_succ (fuel : Nat) (p : GpState) :
    gpExprListModel (fuel + 1) p =
      let r := gpAtomParse p
      let a := r.1
      let p1 := r.2
      if gpTok p1 = gpCOMMA ∧ p1.failed = false then
        let rest := gpExprListModel fuel (gpAdvance p1)
        (a :: rest.1, rest.2)
      else ([a], p1) := rfl

def gpExprListIndex_ge (fuel : Nat) :
    ∀ (p : GpState), p.index ≤ (gpExprListModel fuel p).2.index := by
  intro p
  induction fuel generalizing p with
  | zero =>
      simp [gpExprListModel]
  | succ fuel ih =>
      rw [gpExprListModel_succ fuel p]
      dsimp only [gpAtomParse]
      by_cases h : gpTok (gpAdvance p) = gpCOMMA ∧ (gpAdvance p).failed = false
      · rw [ite_eq_left h]
        have hrec := ih (gpAdvance (gpAdvance p))
        simp only [gpAdvance] at hrec ⊢
        omega
      · rw [ite_eq_right h]
        simp only [gpAdvance]
        omega

theorem goparserExprList_contract (p : GpState) (fuel : Nat) :
    gpExprListModel 0 p = ([], p) ∧
    (¬ (gpTok (gpAdvance p) = gpCOMMA ∧ (gpAdvance p).failed = false) →
      gpExprListModel (fuel + 1) p = ([GpExpr.atom (gpTok p)], gpAdvance p)) ∧
    ((gpTok (gpAdvance p) = gpCOMMA ∧ (gpAdvance p).failed = false) →
      gpExprListModel (fuel + 1) p =
        let rest := gpExprListModel fuel (gpAdvance (gpAdvance p))
        (GpExpr.atom (gpTok p) :: rest.1, rest.2)) ∧
    (1 ≤ (gpExprListModel (fuel + 1) p).1.length) ∧
    (∀ f, p.index ≤ (gpExprListModel f p).2.index) ∧
    gpExprListModel 5 { tokens := [4, 52, 4, 52, 5], index := 0, failed := false } =
      ([GpExpr.atom 4, GpExpr.atom 4, GpExpr.atom 5],
        { tokens := [4, 52, 4, 52, 5], index := 5, failed := false }) ∧
    gpExprListModel 4 { tokens := [4, 52, 5], index := 0, failed := true } =
      ([GpExpr.atom 4], { tokens := [4, 52, 5], index := 1, failed := true }) := by
  refine ⟨rfl, ?_, ?_, ?_, fun f => gpExprListIndex_ge f p, by decide, by decide⟩
  · intro h
    rw [gpExprListModel_succ]
    dsimp only [gpAtomParse]
    rw [ite_eq_right h]
  · intro h
    rw [gpExprListModel_succ]
    dsimp only [gpAtomParse]
    rw [ite_eq_left h]
  · rw [gpExprListModel_succ]
    dsimp only [gpAtomParse]
    by_cases h : gpTok (gpAdvance p) = gpCOMMA ∧ (gpAdvance p).failed = false
    · rw [ite_eq_left h]
      simp
    · rw [ite_eq_right h]
      simp

/-! ### Unary prefix nesting (`goparser.x:146-160,182-238,240-260`) -/

def gpIsUnaryOp (t : Nat) : Bool :=
  t = gpADD || t = gpSUB || t = gpNOT || t = gpXOR || t = gpAND

def gpPostfixModel (p : GpState) : GpExpr × GpState :=
  let t := gpTok p
  if t = gpEOF then
    (GpExpr.atom gpEOF, { p with failed := true })
  else
    (GpExpr.atom t, gpAdvance p)

def gpUnaryModel : Nat → GpState → GpExpr × GpState
  | 0, p => gpPostfixModel p
  | fuel + 1, p =>
      let t := gpTok p
      if gpIsUnaryOp t = true then
        let r := gpUnaryModel fuel (gpAdvance p)
        (GpExpr.unary t r.1, r.2)
      else if t = gpMUL then
        let r := gpUnaryModel fuel (gpAdvance p)
        (GpExpr.star r.1, r.2)
      else gpPostfixModel p

def gpUnaryModel_succ (fuel : Nat) (p : GpState) :
    gpUnaryModel (fuel + 1) p =
      let t := gpTok p
      if gpIsUnaryOp t = true then
        let r := gpUnaryModel fuel (gpAdvance p)
        (GpExpr.unary t r.1, r.2)
      else if t = gpMUL then
        let r := gpUnaryModel fuel (gpAdvance p)
        (GpExpr.star r.1, r.2)
      else gpPostfixModel p := rfl

theorem goparserParseUnary_contract (p : GpState) (fuel : Nat) :
    gpUnaryModel 0 p = gpPostfixModel p ∧
    (gpIsUnaryOp (gpTok p) = true →
      gpUnaryModel (fuel + 1) p =
        (GpExpr.unary (gpTok p) (gpUnaryModel fuel (gpAdvance p)).1,
          (gpUnaryModel fuel (gpAdvance p)).2)) ∧
    (gpTok p = gpMUL →
      gpUnaryModel (fuel + 1) p =
        (GpExpr.star (gpUnaryModel fuel (gpAdvance p)).1,
          (gpUnaryModel fuel (gpAdvance p)).2)) ∧
    (gpIsUnaryOp (gpTok p) = false → gpTok p ≠ gpMUL →
      gpUnaryModel (fuel + 1) p = gpPostfixModel p) ∧
    (gpTok p = gpEOF →
      gpPostfixModel p = (GpExpr.atom gpEOF, { p with failed := true })) ∧
    (gpTok p ≠ gpEOF →
      gpPostfixModel p = (GpExpr.atom (gpTok p), gpAdvance p)) ∧
    gpUnaryModel 3 { tokens := [12, 14, 4], index := 0, failed := false } =
      (GpExpr.unary 12 (GpExpr.star (GpExpr.atom 4)),
        { tokens := [12, 14, 4], index := 3, failed := false }) ∧
    gpUnaryModel 3 { tokens := [12], index := 0, failed := false } =
      (GpExpr.unary 12 (GpExpr.atom gpEOF),
        { tokens := [12], index := 1, failed := true }) := by
  refine ⟨rfl, ?_, ?_, ?_, ?_, ?_, by decide, by decide⟩
  · intro hu
    rw [gpUnaryModel_succ]
    dsimp only
    rw [ite_eq_left hu]
  · intro hm
    rw [gpUnaryModel_succ]
    dsimp only
    have hnot : gpIsUnaryOp (gpTok p) = false := by
      rw [hm]; decide
    rw [ite_eq_right (by simp [hnot])]
    rw [ite_eq_left hm]
  · intro hf hm
    rw [gpUnaryModel_succ]
    dsimp only
    rw [ite_eq_right (by simp [hf])]
    rw [ite_eq_right hm]
  · intro h
    unfold gpPostfixModel
    rw [ite_eq_left h]
  · intro h
    unfold gpPostfixModel
    rw [ite_eq_right h]


/-! ### Parse-type first-token dispatch (`goparser.x:272-372`) -/

inductive GpTypeHead where
  | ident
  | star
  | array
  | map
  | chan
  | func
  | struct
  | interf
  | fail
deriving DecidableEq

def gpTypeHead (tok : Nat) : GpTypeHead :=
  if tok = gpIDENT then .ident
  else if tok = gpMUL then .star
  else if tok = gpLBRACK then .array
  else if tok = gpMAPK then .map
  else if tok = gpCHAN then .chan
  else if tok = gpFUNC then .func
  else if tok = gpSTRUCT then .struct
  else if tok = gpINTERFACE then .interf
  else .fail

def gpTypeStart (tok : Nat) : Bool :=
  match gpTypeHead tok with
  | .fail => false
  | _ => true

inductive GpTypeAction where
  | identOnly
  | identSelector
  | star
  | array
  | map
  | chan0
  | chanArrow
  | func
  | struct
  | interf
  | fail
deriving DecidableEq

def gpTypeStep (p : GpState) : GpTypeAction × GpState :=
  let tok := gpTok p
  match gpTypeHead tok with
  | .ident =>
      let p1 := gpAdvance p
      if gpTok p1 = gpPERIOD then
        let p2 := gpAdvance p1
        if gpTok p2 = gpIDENT then (.identSelector, gpAdvance p2)
        else (.identSelector, { p2 with failed := true })
      else (.identOnly, p1)
  | .star => (.star, gpAdvance p)
  | .array => (.array, gpAdvance p)
  | .map => (.map, gpAdvance p)
  | .chan =>
      let p1 := gpAdvance p
      if gpTok p1 = gpARROW then (.chanArrow, gpAdvance p1) else (.chan0, p1)
  | .func => (.func, gpAdvance p)
  | .struct => (.struct, gpAdvance p)
  | .interf => (.interf, gpAdvance p)
  | .fail => (.fail, { p with failed := true })

def gpTypeHead_IDENT : gpTypeHead gpIDENT = .ident := by decide
def gpTypeHead_MUL : gpTypeHead gpMUL = .star := by decide
def gpTypeHead_LBRACK : gpTypeHead gpLBRACK = .array := by decide
def gpTypeHead_MAPK : gpTypeHead gpMAPK = .map := by decide
def gpTypeHead_CHAN : gpTypeHead gpCHAN = .chan := by decide
def gpTypeHead_FUNC : gpTypeHead gpFUNC = .func := by decide
def gpTypeHead_STRUCT : gpTypeHead gpSTRUCT = .struct := by decide
def gpTypeHead_INTERFACE : gpTypeHead gpINTERFACE = .interf := by decide

def gpTypeHeadTable :
    gpTypeHead gpIDENT = .ident ∧
    gpTypeHead gpMUL = .star ∧
    gpTypeHead gpLBRACK = .array ∧
    gpTypeHead gpMAPK = .map ∧
    gpTypeHead gpCHAN = .chan ∧
    gpTypeHead gpFUNC = .func ∧
    gpTypeHead gpSTRUCT = .struct ∧
    gpTypeHead gpINTERFACE = .interf ∧
    gpTypeHead 0 = .fail ∧
    gpTypeHead 99 = .fail := by decide
theorem goparserParseTypeDispatch_contract (p : GpState) :
    (gpTypeHead gpIDENT = .ident ∧
     gpTypeHead gpMUL = .star ∧
     gpTypeHead gpLBRACK = .array ∧
     gpTypeHead gpMAPK = .map ∧
     gpTypeHead gpCHAN = .chan ∧
     gpTypeHead gpFUNC = .func ∧
     gpTypeHead gpSTRUCT = .struct ∧
     gpTypeHead gpINTERFACE = .interf ∧
     gpTypeHead 0 = .fail ∧
     gpTypeHead 99 = .fail) ∧
    (∀ tok : Nat, gpTypeStart tok = true ↔ gpTypeHead tok ≠ .fail) ∧
    (∀ tok : Nat, gpTypeStart tok = false ↔ gpTypeHead tok = .fail) ∧
    (gpTok p = gpIDENT → gpTok (gpAdvance p) = gpPERIOD →
      gpTok (gpAdvance (gpAdvance p)) = gpIDENT →
      gpTypeStep p = (.identSelector, gpAdvance (gpAdvance (gpAdvance p)))) ∧
    (gpTok p = gpIDENT → gpTok (gpAdvance p) ≠ gpPERIOD →
      gpTypeStep p = (.identOnly, gpAdvance p)) ∧
    (gpTok p = gpIDENT → gpTok (gpAdvance p) = gpPERIOD →
      gpTok (gpAdvance (gpAdvance p)) ≠ gpIDENT →
      gpTypeStep p = (.identSelector, { gpAdvance (gpAdvance p) with failed := true })) ∧
    (gpTok p = gpMUL → gpTypeStep p = (.star, gpAdvance p)) ∧
    (gpTok p = gpLBRACK → gpTypeStep p = (.array, gpAdvance p)) ∧
    (gpTok p = gpMAPK → gpTypeStep p = (.map, gpAdvance p)) ∧
    (gpTok p = gpFUNC → gpTypeStep p = (.func, gpAdvance p)) ∧
    (gpTok p = gpSTRUCT → gpTypeStep p = (.struct, gpAdvance p)) ∧
    (gpTok p = gpINTERFACE → gpTypeStep p = (.interf, gpAdvance p)) ∧
    (gpTok p = gpCHAN →
      (gpTok (gpAdvance p) = gpARROW →
        gpTypeStep p = (.chanArrow, gpAdvance (gpAdvance p))) ∧
      (gpTok (gpAdvance p) ≠ gpARROW →
        gpTypeStep p = (.chan0, gpAdvance p))) ∧
    (gpTypeHead (gpTok p) = .fail →
      gpTypeStep p = (.fail, { p with failed := true })) ∧
    gpTypeStep { tokens := [4, 53, 4], index := 0, failed := false } =
      (.identSelector, { tokens := [4, 53, 4], index := 3, failed := false }) ∧
    gpTypeStep { tokens := [63, 36, 4], index := 0, failed := false } =
      (.chanArrow, { tokens := [63, 36, 4], index := 2, failed := false }) ∧
    gpTypeStep { tokens := [0], index := 0, failed := false } =
      (.fail, { tokens := [0], index := 0, failed := true }) := by
  refine ⟨gpTypeHeadTable, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_,
    ?_, ?_, ?_, by decide, by decide, by decide⟩
  · intro tok
    unfold gpTypeStart
    cases gpTypeHead tok <;> simp
  · intro tok
    unfold gpTypeStart
    cases gpTypeHead tok <;> simp
  · intro h hper hid
    simp [gpTypeStep, gpTypeHead, h, hper, hid]
  · intro h hper
    simp [gpTypeStep, gpTypeHead, h, hper]
  · intro h hper hid
    simp [gpTypeStep, gpTypeHead, h, hper, hid]
  · intro h
    unfold gpTypeStep
    dsimp only
    rw [h, gpTypeHead_MUL]
  · intro h
    unfold gpTypeStep
    dsimp only
    rw [h, gpTypeHead_LBRACK]
  · intro h
    unfold gpTypeStep
    dsimp only
    rw [h, gpTypeHead_MAPK]
  · intro h
    unfold gpTypeStep
    dsimp only
    rw [h, gpTypeHead_FUNC]
  · intro h
    unfold gpTypeStep
    dsimp only
    rw [h, gpTypeHead_STRUCT]
  · intro h
    unfold gpTypeStep
    dsimp only
    rw [h, gpTypeHead_INTERFACE]
  · intro h
    unfold gpTypeStep
    dsimp only
    rw [h, gpTypeHead_CHAN]
    dsimp only
    constructor
    · intro ha
      rw [ite_eq_left ha]
    · intro hna
      rw [ite_eq_right hna]
  · intro h
    unfold gpTypeStep
    dsimp only
    rw [h]


/-! ### Parse-statement first-token dispatch (`goparser.x:429-477`) -/

inductive GpStmtHead where
  | ret
  | block
  | go
  | deferS
  | expr
deriving DecidableEq

def gpStmtHead (tok : Nat) : GpStmtHead :=
  if tok = gpRETURN then .ret
  else if tok = gpLBRACE then .block
  else if tok = gpGO then .go
  else if tok = gpDEFER then .deferS
  else .expr

def gpAssignOps : List Nat :=
  [42, 47, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33]

def gpIsAssignOp (tok : Nat) : Bool :=
  decide (tok ∈ gpAssignOps)

inductive GpStmtAction where
  | retNoResults
  | retResults
  | block
  | go
  | deferS
  | exprDefault
deriving DecidableEq

def gpStmtStep (p : GpState) : GpStmtAction × GpState :=
  let tok := gpTok p
  match gpStmtHead tok with
  | .ret =>
      let p1 := gpAdvance p
      if gpTok p1 = gpSEMICOLON ∨ gpTok p1 = gpRBRACE ∨ gpTok p1 = gpEOF then
        (.retNoResults, p1)
      else (.retResults, p1)
  | .block => (.block, gpAdvance p)
  | .go => (.go, gpAdvance p)
  | .deferS => (.deferS, gpAdvance p)
  | .expr => (.exprDefault, p)

def gpStmtHead_RETURN : gpStmtHead gpRETURN = .ret := by decide
def gpStmtHead_LBRACE : gpStmtHead gpLBRACE = .block := by decide
def gpStmtHead_GO : gpStmtHead gpGO = .go := by decide
def gpStmtHead_DEFER : gpStmtHead gpDEFER = .deferS := by decide
def gpStmtHead_OTHER : gpStmtHead 0 = .expr := by decide

theorem goparserParseStmtDispatch_contract (p : GpState) :
    (gpStmtHead gpRETURN = .ret ∧
     gpStmtHead gpLBRACE = .block ∧
     gpStmtHead gpGO = .go ∧
     gpStmtHead gpDEFER = .deferS ∧
     gpStmtHead 0 = .expr ∧
     gpStmtHead 99 = .expr) ∧
    gpAssignOps.length = 13 ∧
    (∀ tok : Nat, gpIsAssignOp tok = true ↔ tok ∈ gpAssignOps) ∧
    (∀ tok ∈ gpAssignOps, gpIsAssignOp tok = true) ∧
    gpIsAssignOp 42 = true ∧ gpIsAssignOp 47 = true ∧
    gpIsAssignOp 23 = true ∧ gpIsAssignOp 33 = true ∧
    gpIsAssignOp 12 = false ∧ gpIsAssignOp 17 = false ∧
    gpIsAssignOp 37 = false ∧ gpIsAssignOp 0 = false ∧
    (gpTok p = gpRETURN →
      (gpTok (gpAdvance p) = gpSEMICOLON ∨
       gpTok (gpAdvance p) = gpRBRACE ∨
       gpTok (gpAdvance p) = gpEOF →
        gpStmtStep p = (.retNoResults, gpAdvance p)) ∧
      (¬ (gpTok (gpAdvance p) = gpSEMICOLON ∨
          gpTok (gpAdvance p) = gpRBRACE ∨
          gpTok (gpAdvance p) = gpEOF) →
        gpStmtStep p = (.retResults, gpAdvance p))) ∧
    (gpTok p = gpLBRACE → gpStmtStep p = (.block, gpAdvance p)) ∧
    (gpTok p = gpGO → gpStmtStep p = (.go, gpAdvance p)) ∧
    (gpTok p = gpDEFER → gpStmtStep p = (.deferS, gpAdvance p)) ∧
    (gpStmtHead (gpTok p) = .expr → gpStmtStep p = (.exprDefault, p)) ∧
    gpStmtStep { tokens := [80, 57], index := 0, failed := false } =
      (.retNoResults, { tokens := [80, 57], index := 1, failed := false }) ∧
    gpStmtStep { tokens := [80, 5, 57], index := 0, failed := false } =
      (.retResults, { tokens := [80, 5, 57], index := 1, failed := false }) ∧
    gpStmtStep { tokens := [72, 5], index := 0, failed := false } =
      (.go, { tokens := [72, 5], index := 1, failed := false }) ∧
    gpStmtStep { tokens := [5], index := 0, failed := false } =
      (.exprDefault, { tokens := [5], index := 0, failed := false }) := by
  refine ⟨by decide, by decide, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, ?_, ?_, ?_, ?_, ?_,
    by decide, by decide, by decide, by decide⟩
  · intro tok
    unfold gpIsAssignOp
    exact ⟨fun h => of_decide_eq_true h, fun h => decide_eq_true h⟩
  · intro tok ht
    unfold gpIsAssignOp
    exact decide_eq_true ht
  · intro h
    unfold gpStmtStep
    dsimp only
    rw [h, gpStmtHead_RETURN]
    dsimp only
    constructor
    · intro hstop
      rw [ite_eq_left hstop]
    · intro hns
      rw [ite_eq_right hns]
  · intro h
    unfold gpStmtStep
    dsimp only
    rw [h, gpStmtHead_LBRACE]
  · intro h
    unfold gpStmtStep
    dsimp only
    rw [h, gpStmtHead_GO]
  · intro h
    unfold gpStmtStep
    dsimp only
    rw [h, gpStmtHead_DEFER]
  · intro h
    unfold gpStmtStep
    dsimp only
    rw [h]


/-! ### `parse_expr_from` trailing-token wrapper (`goparser.x:623-638`) -/

inductive GpResult where
  | ok (node : Nat)
  | err (msg : List Nat)
deriving DecidableEq

def gpWrapErr (msg : List Nat) : List Nat :=
  strC "parser: " ++ msg

def gpExprFromRes (node : Nat) (failed : Bool) (msg : List Nat)
    (tok : Nat) (tokenString : Nat → List Nat) : GpResult :=
  if failed = true then
    .err (gpWrapErr msg)
  else if tok ≠ gpEOF then
    .err (gpWrapErr
      (strC "unexpected token " ++ tokenString tok ++ strC " after expression"))
  else .ok node

def gpParseExprRes (node : Nat) (failed : Bool) (msg : List Nat)
    (tok : Nat) (tokenString : Nat → List Nat) : GpResult :=
  gpExprFromRes node failed msg tok tokenString

theorem goparserParseExprFromWrapper_contract (node : Nat) (failed : Bool)
    (msg : List Nat) (tok : Nat) (tokenString : Nat → List Nat) :
    (failed = true →
      gpExprFromRes node failed msg tok tokenString = .err (gpWrapErr msg)) ∧
    (failed = false → tok ≠ gpEOF →
      gpExprFromRes node failed msg tok tokenString =
        .err (gpWrapErr
          (strC "unexpected token " ++ tokenString tok ++
            strC " after expression"))) ∧
    (failed = false → tok = gpEOF →
      gpExprFromRes node failed msg tok tokenString = .ok node) ∧
    (gpExprFromRes node failed msg tok tokenString = .ok node ↔
      failed = false ∧ tok = gpEOF) ∧
    (∀ m : List Nat, gpWrapErr m = strC "parser: " ++ m) ∧
    gpParseExprRes node failed msg tok tokenString =
      gpExprFromRes node failed msg tok tokenString := by
  cases failed with
  | true =>
      refine ⟨?_, ?_, ?_, ?_, ?_, rfl⟩
      · intro _; simp [gpExprFromRes]
      · intro h; cases h
      · intro h; cases h
      · simp [gpExprFromRes]
      · intro m; rfl
  | false =>
      refine ⟨?_, ?_, ?_, ?_, ?_, rfl⟩
      · intro h; cases h
      · intro _ htne; simp [gpExprFromRes, htne]
      · intro _ ht; simp [gpExprFromRes, ht]
      · by_cases ht : tok = gpEOF
        · subst ht; simp [gpExprFromRes]
        · have htne : tok ≠ gpEOF := ht
          simp [gpExprFromRes, htne]
      · intro m; rfl

end GoParserMoreB


namespace GoPrinterMoreB2

/-! ### Spec/ident/expression joins (`goprinter.x:107-127,394-451`) -/

def gp2JoinComma : List (List Nat) → List Nat
  | [] => []
  | [x] => x
  | x :: xs => x ++ strC ", " ++ gp2JoinComma xs

def gp2IdentNames (names : List (List Nat)) : List Nat :=
  gp2JoinComma names

def gp2ExprList (items : List (List Nat)) : List Nat :=
  gp2JoinComma items

inductive Gp2Spec where
  | importSpec (alias : Option (List Nat)) (path : List Nat)
  | valueSpec (body : List Nat)
  | typeSpec (body : List Nat)
  | other (expr : List Nat)

def gp2ImportSpec (alias : Option (List Nat)) (path : List Nat) : List Nat :=
  match alias with
  | none => path
  | some name => name ++ [32] ++ path

def gp2SpecInline : Gp2Spec → List Nat
  | .importSpec alias path => gp2ImportSpec alias path
  | .valueSpec body => body
  | .typeSpec body => body
  | .other expr => expr

def gp2TypeSpec (name : List Nat) (tparams : Option (List Nat))
    (assign : Nat) (ty : List Nat) : List Nat :=
  let out := name ++ (match tparams with
    | none => []
    | some tp => tp)
  if assign ≠ 0 then out ++ strC " = " ++ ty
  else out ++ [32] ++ ty

theorem goprinterTypeSpecAndInline_contract
    (name tp ty : List Nat) (assign : Nat)
    (path body expr : List Nat) :
    gp2TypeSpec name none 0 ty = name ++ [32] ++ ty ∧
    gp2TypeSpec name (some tp) 0 ty = name ++ tp ++ [32] ++ ty ∧
    (assign ≠ 0 →
      gp2TypeSpec name none assign ty = name ++ strC " = " ++ ty) ∧
    (assign ≠ 0 →
      gp2TypeSpec name (some tp) assign ty = name ++ tp ++ strC " = " ++ ty) ∧
    (assign = 0 →
      gp2TypeSpec name none assign ty = name ++ [32] ++ ty) ∧
    (assign = 0 →
      gp2TypeSpec name (some tp) assign ty = name ++ tp ++ [32] ++ ty) ∧
    gp2SpecInline (.importSpec none path) = path ∧
    gp2SpecInline (.importSpec (some name) path) = name ++ [32] ++ path ∧
    gp2SpecInline (.valueSpec body) = body ∧
    gp2SpecInline (.typeSpec body) = body ∧
    gp2SpecInline (.other expr) = expr ∧
    gp2TypeSpec (strC "T") none 0 (strC "int") = strC "T int" ∧
    gp2TypeSpec (strC "T") (some (strC "[P]")) 1 (strC "U") =
      strC "T[P] = U" := by
  refine ⟨by simp [gp2TypeSpec], by simp [gp2TypeSpec], ?_, ?_, ?_, ?_,
    by simp [gp2SpecInline, gp2ImportSpec],
    by simp [gp2SpecInline, gp2ImportSpec],
    rfl, rfl, rfl, by decide, by decide⟩
  · intro h; simp [gp2TypeSpec, h]
  · intro h; simp [gp2TypeSpec, h]
  · intro h; simp [gp2TypeSpec, h]
  · intro h; simp [gp2TypeSpec, h]

def gp2ValueSpec (names : List (List Nat)) (typ? : Option (List Nat))
    (vals : List (List Nat)) : List Nat :=
  let out := gp2JoinComma names
  let out := match typ? with
    | none => out
    | some t => out ++ [32] ++ t
  if vals = [] then out
  else out ++ strC " = " ++ gp2JoinComma vals

theorem goprinterValueSpec_contract
    (names vals : List (List Nat)) (t : List Nat) (s a b c : List Nat) :
    gp2JoinComma [] = [] ∧
    gp2JoinComma [s] = s ∧
    gp2JoinComma (a :: b :: c :: names) =
      a ++ strC ", " ++ gp2JoinComma (b :: c :: names) ∧
    gp2IdentNames names = gp2JoinComma names ∧
    gp2ExprList names = gp2JoinComma names ∧
    gp2ValueSpec names none [] = gp2JoinComma names ∧
    gp2ValueSpec names (some t) [] = gp2JoinComma names ++ [32] ++ t ∧
    (vals ≠ [] →
      gp2ValueSpec names none vals =
        gp2JoinComma names ++ strC " = " ++ gp2JoinComma vals) ∧
    (vals ≠ [] →
      gp2ValueSpec names (some t) vals =
        gp2JoinComma names ++ [32] ++ t ++ strC " = " ++ gp2JoinComma vals) ∧
    gp2ValueSpec [strC "x", strC "y"] none [] = strC "x, y" ∧
    gp2ValueSpec [strC "x"] (some (strC "int")) [] = strC "x int" ∧
    gp2ValueSpec [strC "x", strC "y"] none [strC "1", strC "2"] =
      strC "x, y = 1, 2" ∧
    gp2ValueSpec [strC "x"] (some (strC "int")) [strC "1"] =
      strC "x int = 1" := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, by decide, by decide,
    by decide, by decide⟩
  · simp [gp2ValueSpec]
  · simp [gp2ValueSpec]
  · intro hv
    unfold gp2ValueSpec
    rw [ite_eq_right hv]
  · intro hv
    unfold gp2ValueSpec
    rw [ite_eq_right hv]

def gp2FuncPrefix : List Nat := strC "func"

def gp2HasFuncPrefix (s : List Nat) : Bool :=
  decide (s.take 4 = gp2FuncPrefix)

def gp2StripFunc (s : List Nat) : List Nat :=
  if gp2HasFuncPrefix s = true then s.drop 4 else s

def gp2FuncDecl (doc indent : List Nat) (recv? : Option (List Nat))
    (name ft : List Nat) (body? : Option (List Nat)) : List Nat :=
  let out := doc ++ indent ++ strC "func "
  let out := out ++ (match recv? with
    | none => []
    | some r => r ++ [32])
  let out := out ++ name ++ gp2StripFunc ft
  match body? with
  | none => out
  | some b => out ++ [32] ++ b

inductive Gp2Decl where
  | genDecl (body : List Nat)
  | funcDecl (body : List Nat)
  | other (expr : List Nat)

def gp2Decl : Gp2Decl → List Nat
  | .genDecl body => body
  | .funcDecl body => body
  | .other expr => expr

theorem goprinterFuncDeclAndDecl_contract
    (doc indent recv name ft body : List Nat) :
    (gp2HasFuncPrefix ft = true → gp2StripFunc ft = ft.drop 4) ∧
    (gp2HasFuncPrefix ft = false → gp2StripFunc ft = ft) ∧
    (gp2StripFunc ft).length ≤ ft.length ∧
    gp2FuncDecl doc indent none name ft none =
      doc ++ indent ++ strC "func " ++ name ++ gp2StripFunc ft ∧
    gp2FuncDecl doc indent (some recv) name ft none =
      doc ++ indent ++ strC "func " ++ recv ++ [32] ++ name ++
        gp2StripFunc ft ∧
    gp2FuncDecl doc indent none name ft (some body) =
      doc ++ indent ++ strC "func " ++ name ++ gp2StripFunc ft ++
        [32] ++ body ∧
    gp2FuncDecl doc indent (some recv) name ft (some body) =
      doc ++ indent ++ strC "func " ++ recv ++ [32] ++ name ++
        gp2StripFunc ft ++ [32] ++ body ∧
    gp2Decl (.genDecl body) = body ∧
    gp2Decl (.funcDecl body) = body ∧
    gp2Decl (.other body) = body ∧
    gp2FuncDecl [] [] none (strC "F") (strC "func()") none =
      strC "func F()" ∧
    gp2FuncDecl [] [] (some (strC "(r)")) (strC "M") (strC "func()")
      (some (strC "{x}")) = strC "func (r) M() {x}" := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, rfl, rfl, rfl,
    by decide, by decide⟩
  · intro h
    unfold gp2StripFunc
    rw [ite_eq_left h]
  · intro h
    unfold gp2StripFunc
    rw [ite_eq_right (by simp [h])]
  · unfold gp2StripFunc
    by_cases h : gp2HasFuncPrefix ft = true
    · rw [ite_eq_left h, List.length_drop]
      omega
    · have hf : gp2HasFuncPrefix ft = false := by
        cases hb : gp2HasFuncPrefix ft <;> simp_all
      rw [ite_eq_right (by simp [hf])]
      exact Nat.le_refl _
  · simp [gp2FuncDecl]
  · simp [gp2FuncDecl]
  · simp [gp2FuncDecl]
  · simp [gp2FuncDecl]

end GoPrinterMoreB2

namespace GoFstestMoreB2

abbrev GFStr := List Nat

def gf2ModeDir : Nat := 2147483648
def gf2ModeSymlink : Nat := 134217728
def gf2DefaultDirMode : Nat := 2147484013

structure GF2MapFile where
  data : List Nat
  mode : Nat
  modTime : Int
  sysTag : Nat
deriving DecidableEq

structure GF2MapFS where
  files : List (GFStr × GF2MapFile)
deriving DecidableEq

structure GF2Error where
  kind : Nat
  message : List Nat
deriving DecidableEq

structure GF2OpenFile where
  name : List Nat
  data : List Nat
  isDir : Bool
  entries : List Nat
  offset : Nat
deriving DecidableEq

def gf2MapFile (data : List Nat) (mode : Nat) (modTime : Int) (sysTag : Nat) :
    GF2MapFile :=
  { data := data, mode := mode, modTime := modTime, sysTag := sysTag }

def gf2TextFile (text : List Nat) : GF2MapFile :=
  { data := text, mode := 420, modTime := 0, sysTag := 0 }

def gf2DirFile : GF2MapFile :=
  { data := [], mode := gf2DefaultDirMode, modTime := 0, sysTag := 0 }

def gf2SymlinkFile (target : List Nat) : GF2MapFile :=
  { data := target, mode := gf2ModeSymlink ||| 511, modTime := 0, sysTag := 0 }

def gf2MapFs (files : List (GFStr × GF2MapFile)) : GF2MapFS :=
  { files := files }

def gf2Error (kind : Nat) (msg : List Nat) : GF2Error :=
  { kind := kind, message := msg }

def gf2IsDirMode (mode : Nat) : Bool :=
  decide ((mode &&& gf2ModeDir) ≠ 0)

def gf2IsSymlinkMode (mode : Nat) : Bool :=
  decide ((mode &&& gf2ModeSymlink) ≠ 0)

def gf2Lookup : List (GFStr × GF2MapFile) → GFStr → Option GF2MapFile
  | [], _ => none
  | (k, f) :: rest, name =>
      if k = name then some f else gf2Lookup rest name

def gf2DirModeFor (fs : GF2MapFS) (name : GFStr) : Nat :=
  match gf2Lookup fs.files name with
  | some f => f.mode
  | none => gf2DefaultDirMode

theorem gofstestConstructorsAndDirMode_contract
    (data target : List Nat) (mode : Nat) (modTime : Int) (sysTag : Nat)
    (files : List (GFStr × GF2MapFile)) (kind : Nat) (msg : List Nat)
    (fs : GF2MapFS) (name : GFStr) (f : GF2MapFile)
    (rest : List (GFStr × GF2MapFile)) :
    (gf2MapFile data mode modTime sysTag).data = data ∧
    (gf2MapFile data mode modTime sysTag).mode = mode ∧
    (gf2MapFile data mode modTime sysTag).modTime = modTime ∧
    (gf2MapFile data mode modTime sysTag).sysTag = sysTag ∧
    (gf2TextFile data).data = data ∧
    (gf2TextFile data).mode = 420 ∧
    (gf2TextFile data).modTime = 0 ∧
    (gf2TextFile data).sysTag = 0 ∧
    gf2DirFile.data = [] ∧
    gf2DirFile.mode = gf2DefaultDirMode ∧
    gf2DirFile.modTime = 0 ∧
    gf2DirFile.sysTag = 0 ∧
    (gf2SymlinkFile target).data = target ∧
    (gf2SymlinkFile target).mode = gf2ModeSymlink ||| 511 ∧
    (gf2SymlinkFile target).modTime = 0 ∧
    (gf2SymlinkFile target).sysTag = 0 ∧
    (gf2MapFs files).files = files ∧
    (gf2Error kind msg).kind = kind ∧
    (gf2Error kind msg).message = msg ∧
    gf2Lookup [] name = none ∧
    gf2Lookup ((name, f) :: rest) name = some f ∧
    (gf2Lookup fs.files name = some f →
      gf2DirModeFor fs name = f.mode) ∧
    (gf2Lookup fs.files name = none →
      gf2DirModeFor fs name = gf2DefaultDirMode) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, by simp [gf2Lookup], ?_, ?_⟩
  · intro h
    unfold gf2DirModeFor
    rw [h]
  · intro h
    unfold gf2DirModeFor
    rw [h]

theorem gofstestModeBits_contract :
    gf2ModeDir = 2147483648 ∧
    gf2ModeSymlink = 134217728 ∧
    gf2DefaultDirMode = 2147484013 ∧
    (∀ m : Nat, gf2IsDirMode m = true ↔ (m &&& gf2ModeDir) ≠ 0) ∧
    (∀ m : Nat, gf2IsSymlinkMode m = true ↔ (m &&& gf2ModeSymlink) ≠ 0) ∧
    gf2IsDirMode 0 = false ∧
    gf2IsDirMode gf2ModeDir = true ∧
    gf2IsDirMode gf2DefaultDirMode = true ∧
    gf2IsDirMode 420 = false ∧
    gf2IsDirMode (gf2ModeSymlink ||| 511) = false ∧
    gf2IsSymlinkMode 0 = false ∧
    gf2IsSymlinkMode gf2ModeSymlink = true ∧
    gf2IsSymlinkMode (gf2ModeSymlink ||| 511) = true ∧
    gf2IsSymlinkMode 420 = false ∧
    gf2IsSymlinkMode gf2DefaultDirMode = false ∧
    gf2IsDirMode (gf2ModeDir ||| 420) = true ∧
    gf2IsSymlinkMode (gf2ModeSymlink ||| 420) = true ∧
    (∀ m : Nat, gf2IsDirMode m = true → m ≠ 0) ∧
    (∀ m : Nat, gf2IsSymlinkMode m = true → m ≠ 0) := by
  refine ⟨rfl, rfl, rfl, ?_, ?_, by decide, by decide, by decide, by decide,
    by decide, by decide, by decide, by decide, by decide, by decide,
    by decide, by decide, ?_, ?_⟩
  · intro m
    unfold gf2IsDirMode
    exact ⟨fun h => of_decide_eq_true h, fun h => decide_eq_true h⟩
  · intro m
    unfold gf2IsSymlinkMode
    exact ⟨fun h => of_decide_eq_true h, fun h => decide_eq_true h⟩
  · intro m hm
    intro hzero
    have h0 : gf2IsDirMode 0 = false := by decide
    rw [hzero] at hm
    rw [h0] at hm
    cases hm
  · intro m hm
    intro hzero
    have h0 : gf2IsSymlinkMode 0 = false := by decide
    rw [hzero] at hm
    rw [h0] at hm
    cases hm

def gf2OpenMissingMsg (name : List Nat) : List Nat :=
  strC "open " ++ name ++ strC ": file does not exist"

def gf2Open (fs : GF2MapFS) (name : GFStr) (valid : GFStr → Bool)
    (resolve : GFStr → Option GFStr) (hasChild : GFStr → Bool)
    (listDir : GFStr → Option (List Nat)) : Except GF2Error GF2OpenFile :=
  if valid name = false then
    .error (gf2Error 0 (gf2OpenMissingMsg name))
  else
    match resolve name with
    | none => .error (gf2Error 0 (gf2OpenMissingMsg name))
    | some real =>
        match gf2Lookup fs.files real with
        | some f =>
            if gf2IsDirMode f.mode = true then
              match listDir real with
              | some es =>
                  .ok { name := name, data := [], isDir := true,
                        entries := es, offset := 0 }
              | none => .error (gf2Error 0 (gf2OpenMissingMsg name))
            else
              .ok { name := name, data := f.data, isDir := false,
                    entries := [], offset := 0 }
        | none =>
            if real = [46] ∨ hasChild real = true then
              match listDir real with
              | some es =>
                  .ok { name := name, data := [], isDir := true,
                        entries := es, offset := 0 }
              | none => .error (gf2Error 0 (gf2OpenMissingMsg name))
            else .error (gf2Error 0 (gf2OpenMissingMsg name))

theorem gofstestMapFsOpen_contract (fs : GF2MapFS) (name : GFStr)
    (valid : GFStr → Bool) (resolve : GFStr → Option GFStr)
    (hasChild : GFStr → Bool) (listDir : GFStr → Option (List Nat))
    (real : GFStr) (f : GF2MapFile) (es : List Nat) :
    (valid name = false →
      gf2Open fs name valid resolve hasChild listDir =
        .error (gf2Error 0 (gf2OpenMissingMsg name))) ∧
    (valid name = true → resolve name = none →
      gf2Open fs name valid resolve hasChild listDir =
        .error (gf2Error 0 (gf2OpenMissingMsg name))) ∧
    (valid name = true → resolve name = some real →
      gf2Lookup fs.files real = some f →
      gf2IsDirMode f.mode = false →
      gf2Open fs name valid resolve hasChild listDir =
        .ok { name := name, data := f.data, isDir := false,
              entries := [], offset := 0 }) ∧
    (valid name = true → resolve name = some real →
      gf2Lookup fs.files real = some f →
      gf2IsDirMode f.mode = true → listDir real = some es →
      gf2Open fs name valid resolve hasChild listDir =
        .ok { name := name, data := [], isDir := true,
              entries := es, offset := 0 }) ∧
    (valid name = true → resolve name = some real →
      gf2Lookup fs.files real = some f →
      gf2IsDirMode f.mode = true → listDir real = none →
      gf2Open fs name valid resolve hasChild listDir =
        .error (gf2Error 0 (gf2OpenMissingMsg name))) ∧
    (valid name = true → resolve name = some real →
      gf2Lookup fs.files real = none →
      (real = [46] ∨ hasChild real = true) →
      listDir real = some es →
      gf2Open fs name valid resolve hasChild listDir =
        .ok { name := name, data := [], isDir := true,
              entries := es, offset := 0 }) ∧
    (valid name = true → resolve name = some real →
      gf2Lookup fs.files real = none →
      (real = [46] ∨ hasChild real = true) →
      listDir real = none →
      gf2Open fs name valid resolve hasChild listDir =
        .error (gf2Error 0 (gf2OpenMissingMsg name))) ∧
    (valid name = true → resolve name = some real →
      gf2Lookup fs.files real = none →
      ¬ (real = [46] ∨ hasChild real = true) →
      gf2Open fs name valid resolve hasChild listDir =
        .error (gf2Error 0 (gf2OpenMissingMsg name))) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro hv
    simp [gf2Open, hv]
  · intro hv hr
    simp [gf2Open, hv, hr]
  · intro hv hr hl hd
    simp [gf2Open, hv, hr, hl, hd]
  · intro hv hr hl hd hlist
    simp [gf2Open, hv, hr, hl, hd, hlist]
  · intro hv hr hl hd hlist
    simp [gf2Open, hv, hr, hl, hd, hlist]
  · intro hv hr hl hc hlist
    simp [gf2Open, hv, hr, hl, hc, hlist]
  · intro hv hr hl hc hlist
    simp [gf2Open, hv, hr, hl, hc, hlist]
  · intro hv hr hl hc
    simp [gf2Open, hv, hr, hl, hc]

def gf2StartsWith (text pre : GFStr) : Bool :=
  decide (text.take pre.length = pre)

def gf2SubFiles (pre : GFStr) :
    List (GFStr × GF2MapFile) → List (GFStr × GF2MapFile)
  | [] => []
  | (k, f) :: rest =>
      if gf2StartsWith k pre = true then
        (k.drop pre.length, f) :: gf2SubFiles pre rest
      else gf2SubFiles pre rest

def gf2SubFiles_cons (pre k : GFStr) (f : GF2MapFile)
    (rest : List (GFStr × GF2MapFile)) :
    gf2SubFiles pre ((k, f) :: rest) =
      if gf2StartsWith k pre = true then
        (k.drop pre.length, f) :: gf2SubFiles pre rest
      else gf2SubFiles pre rest := rfl

def gf2SubInvalidMsg (dir : GFStr) : List Nat :=
  strC "sub " ++ dir ++ strC ": invalid path"

def gf2SubNotDirMsg (dir : GFStr) : List Nat :=
  strC "sub " ++ dir ++ strC ": not a directory"

def gf2SubMissingMsg (dir : GFStr) : List Nat :=
  strC "sub " ++ dir ++ strC ": file does not exist"

def gf2Sub (fs : GF2MapFS) (dir : GFStr) (valid : GFStr → Bool)
    (hasChild : GFStr → Bool) : Except GF2Error GF2MapFS :=
  if valid dir = false then
    .error (gf2Error 3 (gf2SubInvalidMsg dir))
  else if dir = [46] then
    .ok fs
  else
    match gf2Lookup fs.files dir with
    | some f =>
        if gf2IsDirMode f.mode = true then
          if hasChild dir = true then
            .ok { files := gf2SubFiles (dir ++ [47]) fs.files }
          else .error (gf2Error 0 (gf2SubMissingMsg dir))
        else .error (gf2Error 3 (gf2SubNotDirMsg dir))
    | none =>
        if hasChild dir = true then
          .ok { files := gf2SubFiles (dir ++ [47]) fs.files }
        else .error (gf2Error 0 (gf2SubMissingMsg dir))

def gf2SubFiles_len_le (pre : GFStr) :
    ∀ (files : List (GFStr × GF2MapFile)),
      (gf2SubFiles pre files).length ≤ files.length := by
  intro files
  induction files with
  | nil => simp [gf2SubFiles]
  | cons kf rest ih =>
      cases kf with
      | mk k f =>
          unfold gf2SubFiles
          by_cases h : gf2StartsWith k pre = true
          · rw [ite_eq_left h]
            simp only [List.length_cons]
            omega
          · rw [ite_eq_right h]
            simp only [List.length_cons]
            omega

theorem gofstestMapFsSub_contract (fs : GF2MapFS) (dir : GFStr)
    (valid : GFStr → Bool) (hasChild : GFStr → Bool)
    (f : GF2MapFile) (pre k : GFStr) (rest : List (GFStr × GF2MapFile))
    (files : List (GFStr × GF2MapFile)) :
    (valid dir = false →
      gf2Sub fs dir valid hasChild =
        .error (gf2Error 3 (gf2SubInvalidMsg dir))) ∧
    (valid dir = true → dir = [46] →
      gf2Sub fs dir valid hasChild = .ok fs) ∧
    (valid dir = true → dir ≠ [46] →
      gf2Lookup fs.files dir = some f → gf2IsDirMode f.mode = false →
      gf2Sub fs dir valid hasChild =
        .error (gf2Error 3 (gf2SubNotDirMsg dir))) ∧
    (valid dir = true → dir ≠ [46] →
      gf2Lookup fs.files dir = some f → gf2IsDirMode f.mode = true →
      hasChild dir = false →
      gf2Sub fs dir valid hasChild =
        .error (gf2Error 0 (gf2SubMissingMsg dir))) ∧
    (valid dir = true → dir ≠ [46] →
      gf2Lookup fs.files dir = some f → gf2IsDirMode f.mode = true →
      hasChild dir = true →
      gf2Sub fs dir valid hasChild =
        .ok { files := gf2SubFiles (dir ++ [47]) fs.files }) ∧
    (valid dir = true → dir ≠ [46] →
      gf2Lookup fs.files dir = none → hasChild dir = false →
      gf2Sub fs dir valid hasChild =
        .error (gf2Error 0 (gf2SubMissingMsg dir))) ∧
    (valid dir = true → dir ≠ [46] →
      gf2Lookup fs.files dir = none → hasChild dir = true →
      gf2Sub fs dir valid hasChild =
        .ok { files := gf2SubFiles (dir ++ [47]) fs.files }) ∧
    gf2SubFiles pre [] = [] ∧
    (gf2SubFiles pre files).length ≤ files.length ∧
    (gf2StartsWith k pre = true →
      gf2SubFiles pre ((k, f) :: rest) =
        (k.drop pre.length, f) :: gf2SubFiles pre rest) ∧
    (gf2StartsWith k pre = false →
      gf2SubFiles pre ((k, f) :: rest) = gf2SubFiles pre rest) ∧
    gf2StartsWith [] [] = true ∧
    gf2StartsWith (strC "abc") (strC "ab") = true ∧
    gf2StartsWith (strC "abc") (strC "bc") = false ∧
    gf2SubFiles (strC "a/")
      [(strC "a/b", gf2TextFile (strC "x")),
       (strC "c", gf2DirFile),
       (strC "a/c", gf2DirFile)] =
      [(strC "b", gf2TextFile (strC "x")),
       (strC "c", gf2DirFile)] := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, rfl, gf2SubFiles_len_le pre files,
    ?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro hv
    simp [gf2Sub, hv]
  · intro hv hdir
    unfold gf2Sub
    rw [ite_eq_right (by simp [hv])]
    rw [ite_eq_left hdir]
  · intro hv hne hl hd
    simp [gf2Sub, hv, hne, hl, hd]
  · intro hv hne hl hd hchild
    simp [gf2Sub, hv, hne, hl, hd, hchild]
  · intro hv hne hl hd hchild
    simp [gf2Sub, hv, hne, hl, hd, hchild]
  · intro hv hne hl hchild
    simp [gf2Sub, hv, hne, hl, hchild]
  · intro hv hne hl hchild
    simp [gf2Sub, hv, hne, hl, hchild]
  · intro h
    rw [gf2SubFiles_cons, ite_eq_left h]
  · intro h
    rw [gf2SubFiles_cons, ite_eq_right (by simp [h])]

end GoFstestMoreB2

namespace GotParseMoreB2

def gtpIsWs (c : Nat) : Bool :=
  decide (c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13)

def gtpTrimLeft : List Nat → List Nat
  | [] => []
  | c :: cs => if gtpIsWs c = true then gtpTrimLeft cs else c :: cs

def gtpTrimRight (l : List Nat) : List Nat :=
  (gtpTrimLeft l.reverse).reverse

def gtpTrim (l : List Nat) : List Nat :=
  gtpTrimRight (gtpTrimLeft l)

def gtpSplitOn (sep : Nat) : List Nat → List (List Nat)
  | [] => [[]]
  | c :: cs =>
      if c = sep then [] :: gtpSplitOn sep cs
      else
        match gtpSplitOn sep cs with
        | [] => [[c]]
        | part :: rest => (c :: part) :: rest

def gtpNonEmptyParts (sep : Nat) (l : List Nat) : List (List Nat) :=
  (gtpSplitOn sep l).filter (fun p => decide (p ≠ []))

def gtpNonEmptyParts_mem (sep : Nat) (l p : List Nat)
    (hp : p ∈ gtpNonEmptyParts sep l) : p ≠ [] := by
  unfold gtpNonEmptyParts at hp
  rw [List.mem_filter] at hp
  exact of_decide_eq_true hp.2

def gtpVarParts (s : List Nat) : List (List Nat) :=
  if s = [] then [] else gtpNonEmptyParts 46 s

def gtpVariableIdent (text pipeline : List Nat) : List (List Nat) :=
  gtpVarParts (let t := gtpTrim pipeline; if t = [] then text else t)

def gtpVarParts_mem_ne (s p : List Nat)
    (hp : p ∈ gtpVarParts s) : p ≠ [] := by
  unfold gtpVarParts at hp
  by_cases h : s = []
  · simp [h] at hp
  · simp only [h, ite_false] at hp
    exact gtpNonEmptyParts_mem 46 s p hp

structure GtpNodeM where
  text : List Nat
  pipeline : List Nat
  pos : Int
deriving DecidableEq

structure GtpTemplateM where
  name : List Nat
deriving DecidableEq

def gtpPosPosition (pos : Int) : Int := pos

def gtpNodeTypeType (t : Nat) : Nat := t

def gtpChainNode (n : GtpNodeM) : GtpNodeM := n

def gtpIdentifierSetPos (n : GtpNodeM) (pos : Int) : GtpNodeM :=
  { n with pos := pos }

def gtpIdentifierSetTree (n : GtpNodeM) (_tree : Nat) : GtpNodeM := n

def gtpStringQuoted (n : GtpNodeM) : List Nat := n.text

def gtpTreeParseName (t : GtpTemplateM) : List Nat := t.name

def gtpTreeMode (_t : GtpTemplateM) : Nat := 0

theorem gotparseVariableIdentAndNodeAccessors_contract
    (text pipeline : List Nat) (node : GtpNodeM) (pos p1 p2 : Int)
    (tree : Nat) (tpl : GtpTemplateM) :
    gtpVariableIdent text [] = gtpVarParts text ∧
    (gtpTrim pipeline ≠ [] →
      gtpVariableIdent text pipeline = gtpVarParts (gtpTrim pipeline)) ∧
    (gtpTrim pipeline = [] →
      gtpVariableIdent text pipeline = gtpVarParts text) ∧
    (∀ p ∈ gtpVariableIdent text pipeline, p ≠ []) ∧
    gtpVariableIdent [] [] = [] ∧
    gtpVariableIdent [] (strC " a.b ") = [strC "a", strC "b"] ∧
    gtpVariableIdent (strC "x") (strC "   ") = [strC "x"] ∧
    gtpVariableIdent (strC "x") (strC ".a..b.") = [strC "a", strC "b"] ∧
    gtpPosPosition pos = pos ∧
    gtpNodeTypeType 17 = 17 ∧
    gtpChainNode node = node ∧
    (gtpIdentifierSetPos node pos).pos = pos ∧
    (gtpIdentifierSetPos node pos).text = node.text ∧
    (gtpIdentifierSetPos node pos).pipeline = node.pipeline ∧
    (gtpIdentifierSetPos (gtpIdentifierSetPos node p1) p2).pos = p2 ∧
    gtpIdentifierSetTree node tree = node ∧
    gtpStringQuoted node = node.text ∧
    gtpTreeParseName tpl = tpl.name ∧
    gtpTreeMode tpl = 0 := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide, by decide, by decide,
    rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩
  · rfl
  · intro h
    unfold gtpVariableIdent
    dsimp only
    rw [ite_eq_right (by simp [h])]
  · intro h
    unfold gtpVariableIdent
    dsimp only
    rw [ite_eq_left h]
  · intro p hp
    exact gtpVarParts_mem_ne _ p hp

def gtpTextReady (text : List Nat) : Bool :=
  decide (text ≠ []) &&
    match text.getLast? with
    | some c => decide (c ≠ 105)
    | none => false

def gtpIntOk (parseInt : List Nat → Option Int) (text : List Nat) : Bool :=
  gtpTextReady text && (parseInt text).isSome

def gtpInt64 (parseInt : List Nat → Option Int) (text : List Nat) : Int :=
  match parseInt text with
  | some v => v
  | none => 0

def gtpUint64 (parseInt : List Nat → Option Int) (text : List Nat) : Int :=
  let v := gtpInt64 parseInt text
  if v < 0 then 0 else v

def gtpParseFloatOrZero (parseFloat : List Nat → Option Int)
    (text : List Nat) : Int :=
  match parseFloat text with
  | some v => v
  | none => 0

def gtpFloat64 (parseInt parseFloat : List Nat → Option Int)
    (text : List Nat) : Int :=
  match parseFloat text with
  | some v => v
  | none => if gtpIntOk parseInt text = true then gtpInt64 parseInt text else 0

theorem gotparseNumericExtract_contract
    (parseInt parseFloat : List Nat → Option Int)
    (text : List Nat) (v : Int) :
    (parseInt text = none → gtpInt64 parseInt text = 0) ∧
    (parseInt text = some v → gtpInt64 parseInt text = v) ∧
    (parseInt text = none → gtpUint64 parseInt text = 0) ∧
    (parseInt text = some v → v < 0 → gtpUint64 parseInt text = 0) ∧
    (parseInt text = some v → 0 ≤ v → gtpUint64 parseInt text = v) ∧
    (0 ≤ gtpUint64 parseInt text) ∧
    (parseFloat text = none → gtpParseFloatOrZero parseFloat text = 0) ∧
    (parseFloat text = some v → gtpParseFloatOrZero parseFloat text = v) ∧
    (parseFloat text = some v → gtpFloat64 parseInt parseFloat text = v) ∧
    (parseFloat text = none → gtpIntOk parseInt text = true →
      gtpFloat64 parseInt parseFloat text = gtpInt64 parseInt text) ∧
    (parseFloat text = none → gtpIntOk parseInt text = false →
      gtpFloat64 parseInt parseFloat text = 0) ∧
    gtpTextReady [] = false ∧
    gtpTextReady (strC "3.5") = true ∧
    gtpTextReady (strC "3i") = false := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, (by decide), (by decide), (by decide)⟩
  · intro h
    simp [gtpInt64, h]
  · intro h
    simp [gtpInt64, h]
  · intro h
    simp [gtpUint64, gtpInt64, h]
  · intro h hv
    unfold gtpUint64 gtpInt64
    rw [h]
    dsimp only
    rw [ite_eq_left hv]
  · intro h hv
    unfold gtpUint64 gtpInt64
    rw [h]
    dsimp only
    have hnot : ¬ v < 0 := by omega
    rw [ite_eq_right hnot]
  · unfold gtpUint64
    by_cases hv : gtpInt64 parseInt text < 0
    · rw [ite_eq_left hv]
      omega
    · rw [ite_eq_right hv]
      omega
  · intro h
    simp [gtpParseFloatOrZero, h]
  · intro h
    simp [gtpParseFloatOrZero, h]
  · intro h
    simp [gtpFloat64, h]
  · intro hp hok
    unfold gtpFloat64
    rw [hp]
    dsimp only
    rw [ite_eq_left hok]
  · intro hp hok
    unfold gtpFloat64
    rw [hp]
    dsimp only
    rw [ite_eq_right (by simp [hok])]

def gtpDropLast : List Nat → List Nat
  | [] => []
  | [_] => []
  | c :: cs => c :: gtpDropLast cs

def gtpDropLast_concat (l : List Nat) (c : Nat) :
    gtpDropLast (l ++ [c]) = l := by
  induction l with
  | nil => rfl
  | cons x xs ih =>
      cases xs with
      | nil => rfl
      | cons y ys =>
          change x :: gtpDropLast ((y :: ys) ++ [c]) = x :: (y :: ys)
          rw [ih]

def gtpComplexSplitScan (prev idx : Nat) : List Nat → Option Nat
  | [] => none
  | c :: rest =>
      match gtpComplexSplitScan c (idx + 1) rest with
      | some j => some j
      | none =>
          if (c = 43 ∨ c = 45) ∧ prev ≠ 101 ∧ prev ≠ 69 ∧ 0 < idx
          then some idx else none

def gtpComplexSplit : List Nat → Option Nat
  | [] => none
  | first :: rest => gtpComplexSplitScan first 1 rest

def gtpComplex128 (parseFloat : List Nat → Option Int)
    (float64 : List Nat → Int) (text : List Nat) : Int × Int :=
  match text.getLast? with
  | some c =>
      if c = 105 then
        let body := gtpDropLast text
        match gtpComplexSplit body with
        | some k =>
            if 0 < k then
              (gtpParseFloatOrZero parseFloat (body.take k),
               gtpParseFloatOrZero parseFloat (body.drop k))
            else (0, gtpParseFloatOrZero parseFloat body)
        | none => (0, gtpParseFloatOrZero parseFloat body)
      else (float64 text, 0)
  | none => (float64 text, 0)

theorem gotparseComplex128Values_contract (parseFloat : List Nat → Option Int)
    (float64 : List Nat → Int) (text body : List Nat) (k c : Nat) :
    (text = [] → gtpComplex128 parseFloat float64 text = (float64 text, 0)) ∧
    (c ≠ 105 →
      gtpComplex128 parseFloat float64 (text ++ [c]) =
        (float64 (text ++ [c]), 0)) ∧
    (gtpComplexSplit body = none →
      gtpComplex128 parseFloat float64 (body ++ [105]) =
        (0, gtpParseFloatOrZero parseFloat body)) ∧
    (0 < k → gtpComplexSplit body = some k →
      gtpComplex128 parseFloat float64 (body ++ [105]) =
        (gtpParseFloatOrZero parseFloat (body.take k),
         gtpParseFloatOrZero parseFloat (body.drop k))) ∧
    (gtpComplexSplit body = some 0 →
      gtpComplex128 parseFloat float64 (body ++ [105]) =
        (0, gtpParseFloatOrZero parseFloat body)) ∧
    gtpComplexSplit (strC "3+4") = some 1 ∧
    gtpComplexSplit (strC "4") = none ∧
    gtpComplex128 (fun _ => some 7) (fun _ => 9) (strC "3+4i") = (7, 7) ∧
    gtpComplex128 (fun _ => some 7) (fun _ => 9) (strC "4i") = (0, 7) ∧
    gtpComplex128 (fun _ => some 7) (fun _ => 9) (strC "3") = (9, 0) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, (by decide), (by decide), (by decide), (by decide), (by decide)⟩
  · intro h
    rw [h]
    simp [gtpComplex128]
  · intro hc
    simp [gtpComplex128, hc]
  · intro hs
    simp [gtpComplex128, gtpDropLast_concat, hs]
  · intro hk hs
    simp [gtpComplex128, gtpDropLast_concat, hs, hk]
  · intro hs
    simp [gtpComplex128, gtpDropLast_concat, hs]

end GotParseMoreB2

namespace GoDocMoreB2

structure Gd2Note where
  body : List Nat
deriving DecidableEq

structure Gd2Group where
  marker : List Nat
  notes : List Gd2Note
deriving DecidableEq

def gd2RecordNote : List Gd2Group → List Nat → Gd2Note → List Gd2Group
  | [], marker, note => [{ marker := marker, notes := [note] }]
  | g :: rest, marker, note =>
      if g.marker = marker then
        { g with notes := g.notes ++ [note] } :: rest
      else
        g :: gd2RecordNote rest marker note

def gd2NoteCount : List Gd2Group → Nat
  | [] => 0
  | g :: rest => g.notes.length + gd2NoteCount rest

def gd2RecordNote_count (groups : List Gd2Group) (marker : List Nat)
    (note : Gd2Note) :
    gd2NoteCount (gd2RecordNote groups marker note) =
      gd2NoteCount groups + 1 := by
  induction groups with
  | nil => simp [gd2RecordNote, gd2NoteCount]
  | cons g rest ih =>
      unfold gd2RecordNote
      by_cases h : g.marker = marker
      · rw [ite_eq_left h]
        simp only [gd2NoteCount, List.length_append, List.length_singleton]
        omega
      · rw [ite_eq_right h]
        simp only [gd2NoteCount]
        rw [ih]
        omega

def gd2ApplyCand (out : List Gd2Group) :
    Option (List Nat × Gd2Note) → List Gd2Group
  | none => out
  | some p => gd2RecordNote out p.1 p.2

def gd2FoldCands (out : List Gd2Group) :
    List (Option (List Nat × Gd2Note)) → List Gd2Group
  | [] => out
  | c :: cs => gd2FoldCands (gd2ApplyCand out c) cs

def gd2CandCount : List (Option (List Nat × Gd2Note)) → Nat
  | [] => 0
  | none :: cs => gd2CandCount cs
  | some _ :: cs => 1 + gd2CandCount cs

def gd2FoldCands_count (out : List Gd2Group) :
    ∀ (cs : List (Option (List Nat × Gd2Note))),
      gd2NoteCount (gd2FoldCands out cs) =
        gd2NoteCount out + gd2CandCount cs := by
  intro cs
  induction cs generalizing out with
  | nil => simp [gd2FoldCands, gd2CandCount]
  | cons c cs ih =>
      cases c with
      | none =>
          change gd2NoteCount (gd2FoldCands out cs) =
            gd2NoteCount out + gd2CandCount cs
          exact ih out
      | some p =>
          have hrec := ih (gd2ApplyCand out (some p))
          have h1 : gd2NoteCount (gd2ApplyCand out (some p)) =
              gd2NoteCount out + 1 := by
            unfold gd2ApplyCand
            exact gd2RecordNote_count out p.1 p.2
          change gd2NoteCount (gd2FoldCands (gd2ApplyCand out (some p)) cs) =
            gd2NoteCount out + (1 + gd2CandCount cs)
          rw [hrec, h1]
          omega

def gd2FoldGroups (out : List Gd2Group) :
    List (List (Option (List Nat × Gd2Note))) → List Gd2Group
  | [] => out
  | g :: gs => gd2FoldGroups (gd2FoldCands out g) gs

def gd2GroupCandCount :
    List (List (Option (List Nat × Gd2Note))) → Nat
  | [] => 0
  | g :: gs => gd2CandCount g + gd2GroupCandCount gs

def gd2FoldGroups_count (out : List Gd2Group) :
    ∀ (comments : List (List (Option (List Nat × Gd2Note)))),
      gd2NoteCount (gd2FoldGroups out comments) =
        gd2NoteCount out + gd2GroupCandCount comments := by
  intro comments
  induction comments generalizing out with
  | nil => simp [gd2FoldGroups, gd2GroupCandCount]
  | cons g gs ih =>
      unfold gd2FoldGroups gd2GroupCandCount
      rw [ih (gd2FoldCands out g), gd2FoldCands_count out g]
      omega

def gd2ScanNotes (comments : List (List (Option (List Nat × Gd2Note))))
    (out : List Gd2Group) : List Gd2Group :=
  gd2FoldGroups out comments

theorem godocScanNotes_contract (out : List Gd2Group) (marker : List Nat)
    (note : Gd2Note)
    (cs : List (Option (List Nat × Gd2Note)))
    (comments : List (List (Option (List Nat × Gd2Note)))) :
    gd2ScanNotes [] out = out ∧
    gd2ScanNotes [[]] out = out ∧
    gd2ScanNotes [[none]] out = out ∧
    gd2ScanNotes [[some (marker, note)]] out =
      gd2RecordNote out marker note ∧
    gd2ScanNotes comments out = gd2FoldGroups out comments ∧
    gd2NoteCount (gd2ScanNotes comments out) =
      gd2NoteCount out + gd2GroupCandCount comments ∧
    gd2NoteCount (gd2FoldCands out cs) =
      gd2NoteCount out + gd2CandCount cs ∧
    gd2NoteCount (gd2RecordNote out marker note) =
      gd2NoteCount out + 1 := by
  refine ⟨?_, ?_, ?_, ?_, rfl, ?_, ?_, ?_⟩
  · simp [gd2ScanNotes, gd2FoldGroups]
  · simp [gd2ScanNotes, gd2FoldGroups, gd2FoldCands]
  · simp [gd2ScanNotes, gd2FoldGroups, gd2FoldCands, gd2ApplyCand]
  · simp [gd2ScanNotes, gd2FoldGroups, gd2FoldCands, gd2ApplyCand]
  · exact gd2FoldGroups_count out comments
  · exact gd2FoldCands_count out cs
  · exact gd2RecordNote_count out marker note

structure Gd2Value where
  doc : List Nat
  names : List (List Nat)
deriving DecidableEq

structure Gd2Type where
  doc : List Nat
  name : List Nat
deriving DecidableEq

structure Gd2Func where
  doc : List Nat
  name : List Nat
deriving DecidableEq

structure Gd2Pkg where
  doc : List Nat
  name : List Nat
  importPath : List Nat
  imports : List (List Nat)
  filenames : List (List Nat)
  notes : List Gd2Group
  bugs : List (List Nat)
  consts : List Gd2Value
  vars : List Gd2Value
  types : List Gd2Type
  funcs : List Gd2Func
  examples : List Nat
deriving DecidableEq

def gd2AnyName (f : List Nat → Bool) : List (List Nat) → Bool
  | [] => false
  | n :: ns => f n || gd2AnyName f ns

def gd2AnyName_true_iff (f : List Nat → Bool) (names : List (List Nat)) :
    gd2AnyName f names = true ↔ ∃ n ∈ names, f n = true := by
  induction names with
  | nil => simp [gd2AnyName]
  | cons n rest ih =>
      unfold gd2AnyName
      rw [Bool.or_eq_true_iff]
      constructor
      · intro h
        rcases h with hf | hr
        · exact ⟨n, by simp, hf⟩
        · rcases ih.mp hr with ⟨x, hx, hfx⟩
          exact ⟨x, by simp [hx], hfx⟩
      · intro h
        rcases h with ⟨x, hx, hfx⟩
        rw [List.mem_cons] at hx
        rcases hx with rfl | htail
        · left; exact hfx
        · right; exact ih.mpr ⟨x, htail, hfx⟩

def gd2FilterPackage (p : Gd2Pkg) (f : List Nat → Bool) : Gd2Pkg :=
  { p with
    consts := p.consts.filter (fun v => gd2AnyName f v.names),
    vars := p.vars.filter (fun v => gd2AnyName f v.names),
    types := p.types.filter (fun t => f t.name),
    funcs := p.funcs.filter (fun fn => f fn.name) }

theorem godocPackageFilter_contract (p : Gd2Pkg) (f : List Nat → Bool)
    (v : Gd2Value) (t : Gd2Type) (fn : Gd2Func) (n : List Nat) :
    (gd2FilterPackage p f).doc = p.doc ∧
    (gd2FilterPackage p f).name = p.name ∧
    (gd2FilterPackage p f).importPath = p.importPath ∧
    (gd2FilterPackage p f).imports = p.imports ∧
    (gd2FilterPackage p f).filenames = p.filenames ∧
    (gd2FilterPackage p f).notes = p.notes ∧
    (gd2FilterPackage p f).bugs = p.bugs ∧
    (gd2FilterPackage p f).examples = p.examples ∧
    (v ∈ (gd2FilterPackage p f).consts ↔
      v ∈ p.consts ∧ ∃ x ∈ v.names, f x = true) ∧
    (v ∈ (gd2FilterPackage p f).vars ↔
      v ∈ p.vars ∧ ∃ x ∈ v.names, f x = true) ∧
    (t ∈ (gd2FilterPackage p f).types ↔
      t ∈ p.types ∧ f t.name = true) ∧
    (fn ∈ (gd2FilterPackage p f).funcs ↔
      fn ∈ p.funcs ∧ f fn.name = true) ∧
    gd2AnyName f [] = false ∧
    gd2AnyName f [n] = f n := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_, ?_, ?_, rfl, ?_⟩
  · simp [gd2FilterPackage, List.mem_filter, gd2AnyName_true_iff]
  · simp [gd2FilterPackage, List.mem_filter, gd2AnyName_true_iff]
  · simp [gd2FilterPackage, List.mem_filter]
  · simp [gd2FilterPackage, List.mem_filter]
  · simp [gd2AnyName]

structure Gd2AstFile where
  tag : Nat
deriving DecidableEq

inductive Gd2AstNode where
  | file (f : Gd2AstFile)
  | other (x : Nat)
deriving DecidableEq

structure Gd2AstPkg where
  files : List Gd2AstNode
deriving DecidableEq

structure Gd2DocError where
  kind : Nat
  message : List Nat
deriving DecidableEq

def gd2NodesToFiles : List Gd2AstNode → List Gd2AstFile
  | [] => []
  | .file f :: rest => f :: gd2NodesToFiles rest
  | .other _ :: rest => gd2NodesToFiles rest

def gd2NodesToFiles_len_le (nodes : List Gd2AstNode) :
    (gd2NodesToFiles nodes).length ≤ nodes.length := by
  induction nodes with
  | nil => simp [gd2NodesToFiles]
  | cons x rest ih =>
      cases x with
      | file f =>
          simp only [gd2NodesToFiles, List.length_cons]
          omega
      | other n =>
          simp only [gd2NodesToFiles, List.length_cons]
          omega

def gd2NodesToFiles_mem (nodes : List Gd2AstNode) (f : Gd2AstFile) :
    f ∈ gd2NodesToFiles nodes ↔ Gd2AstNode.file f ∈ nodes := by
  induction nodes with
  | nil => simp [gd2NodesToFiles]
  | cons x rest ih =>
      cases x with
      | file g =>
          simp only [gd2NodesToFiles, List.mem_cons]
          constructor
          · intro h
            rcases h with hfg | htail
            · left; rw [hfg]
            · right; exact ih.mp htail
          · intro h
            rcases h with heq | htail
            · left; injection heq with hfg
            · right; exact ih.mpr htail
      | other n =>
          simp only [gd2NodesToFiles, List.mem_cons]
          constructor
          · intro h
            right; exact ih.mp h
          · intro h
            rcases h with hbad | htail
            · cases hbad
            · exact ih.mpr htail

def gd2NoFilesMsg : List Nat := strC "go/doc: no files"

def gd2NewFromFiles (files : List Gd2AstFile) (path : List Nat) (mode : Nat)
    (build : List Gd2AstFile → List Nat → Nat → Gd2Pkg) :
    Except Gd2DocError Gd2Pkg :=
  if files.length = 0 then
    .error { kind := 3, message := gd2NoFilesMsg }
  else .ok (build files path mode)

def gd2New (pkg : Gd2AstPkg) (path : List Nat) (mode : Nat)
    (build : List Gd2AstFile → List Nat → Nat → Gd2Pkg) :
    Except Gd2DocError Gd2Pkg :=
  gd2NewFromFiles (gd2NodesToFiles pkg.files) path mode build

theorem godocNodesAndNewFromFiles_contract (nodes : List Gd2AstNode)
    (f : Gd2AstFile) (rest : List Gd2AstNode) (files : List Gd2AstFile)
    (path : List Nat) (mode x : Nat)
    (build : List Gd2AstFile → List Nat → Nat → Gd2Pkg)
    (pkg : Gd2AstPkg) (p : Gd2Pkg) :
    gd2NodesToFiles [] = [] ∧
    gd2NodesToFiles (.file f :: rest) = f :: gd2NodesToFiles rest ∧
    gd2NodesToFiles (.other x :: rest) = gd2NodesToFiles rest ∧
    (f ∈ gd2NodesToFiles nodes ↔ Gd2AstNode.file f ∈ nodes) ∧
    (gd2NodesToFiles nodes).length ≤ nodes.length ∧
    gd2NodesToFiles [.other 0, .file f] = [f] ∧
    gd2NewFromFiles [] path mode build =
      .error { kind := 3, message := gd2NoFilesMsg } ∧
    gd2NewFromFiles (f :: files) path mode build =
      .ok (build (f :: files) path mode) ∧
    (gd2NewFromFiles files path mode build = .ok p ↔
      files ≠ [] ∧ p = build files path mode) ∧
    (gd2NodesToFiles pkg.files = [] →
      gd2New pkg path mode build =
        .error { kind := 3, message := gd2NoFilesMsg }) ∧
    (gd2NodesToFiles pkg.files ≠ [] →
      gd2New pkg path mode build =
        .ok (build (gd2NodesToFiles pkg.files) path mode)) ∧
    gd2New pkg path mode build =
      gd2NewFromFiles (gd2NodesToFiles pkg.files) path mode build := by
  refine ⟨rfl, rfl, rfl, ?_, ?_, ?_, ?_, rfl, ?_, ?_, ?_, rfl⟩
  · exact gd2NodesToFiles_mem nodes f
  · exact gd2NodesToFiles_len_le nodes
  · simp [gd2NodesToFiles]
  · simp [gd2NewFromFiles]
  · cases files with
    | nil => simp [gd2NewFromFiles]
    | cons g gs => simp [gd2NewFromFiles, eq_comm]
  · intro h
    unfold gd2New
    rw [h]
    simp [gd2NewFromFiles]
  · intro hne
    unfold gd2New
    cases h : gd2NodesToFiles pkg.files with
    | nil => exact absurd h hne
    | cons y ys =>
        simp [gd2NewFromFiles]

def gd2StartsWith (text pre : List Nat) : Bool :=
  decide (text.take pre.length = pre)

def gd2IndexChar (ch : Nat) : List Nat → Option Nat
  | [] => none
  | x :: xs =>
      if x = ch then some 0
      else
        match gd2IndexChar ch xs with
        | some i => some (i + 1)
        | none => none

def gd2ExampleSplit (name : List Nat) : Option (List Nat × List Nat) :=
  if gd2StartsWith name (strC "Example") then
    let after := name.drop 7
    match gd2IndexChar 95 after with
    | none => some (after, [])
    | some idx => some (after.take idx, after.drop (idx + 1))
  else none

theorem godocExampleNaming_contract (name : List Nat) (ch x : Nat)
    (xs : List Nat) (idx : Nat) :
    gd2IndexChar ch [] = none ∧
    (x = ch → gd2IndexChar ch (x :: xs) = some 0) ∧
    (x ≠ ch → gd2IndexChar ch xs = none →
      gd2IndexChar ch (x :: xs) = none) ∧
    (x ≠ ch → gd2IndexChar ch xs = some idx →
      gd2IndexChar ch (x :: xs) = some (idx + 1)) ∧
    (gd2StartsWith name (strC "Example") = false →
      gd2ExampleSplit name = none) ∧
    (gd2StartsWith name (strC "Example") = true →
      gd2IndexChar 95 (name.drop 7) = none →
      gd2ExampleSplit name = some (name.drop 7, [])) ∧
    (gd2StartsWith name (strC "Example") = true →
      gd2IndexChar 95 (name.drop 7) = some idx →
      gd2ExampleSplit name =
        some ((name.drop 7).take idx, (name.drop 7).drop (idx + 1))) ∧
    gd2IndexChar 95 (strC "Foo_bar") = some 3 ∧
    gd2IndexChar 95 (strC "Foo") = none ∧
    gd2StartsWith (strC "ExampleFoo") (strC "Example") = true ∧
    gd2StartsWith (strC "Examp") (strC "Example") = false ∧
    gd2ExampleSplit (strC "Examp") = none ∧
    gd2ExampleSplit (strC "Example") = some ([], []) ∧
    gd2ExampleSplit (strC "ExampleFoo") = some (strC "Foo", []) ∧
    gd2ExampleSplit (strC "ExampleFoo_suffix") =
      some (strC "Foo", strC "suffix") ∧
    gd2ExampleSplit (strC "ExampleFoo_bar_baz") =
      some (strC "Foo", strC "bar_baz") ∧
    gd2ExampleSplit (strC "TestFoo_bar") = none := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, (by decide), (by decide), (by decide), (by decide), (by decide), (by decide), (by decide), (by decide), (by decide), (by decide)⟩
  · rfl
  · intro hx
    unfold gd2IndexChar
    rw [ite_eq_left hx]
  · intro hx hnone
    unfold gd2IndexChar
    rw [ite_eq_right hx, hnone]
  · intro hx hsome
    unfold gd2IndexChar
    rw [ite_eq_right hx, hsome]
  · intro hp
    unfold gd2ExampleSplit
    rw [ite_eq_right (by simp [hp])]
  · intro hp hnone
    unfold gd2ExampleSplit
    rw [ite_eq_left hp]
    dsimp only
    rw [hnone]
  · intro hp hsome
    unfold gd2ExampleSplit
    rw [ite_eq_left hp]
    dsimp only
    rw [hsome]

end GoDocMoreB2

end XDesign.Stdlib.CompatGoReflectMoreB
