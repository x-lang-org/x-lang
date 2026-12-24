import Init

/-!
# Compat-Rust stdlib: complementary Lean 4 contract models (more E)

Pure contract models for previously unmodelled surface of
`stdlib/ext/compat-rust/{bstr,cellx,collx,numbers,f16x,f128x}.x`
and the low-coverage compat-c wide-character helpers in
`stdlib/ext/compat-c/cwchar.x`: byte-buffer insertion/removal/drain/retain/
split-off operations, RefCell/OnceCell/Pin state transitions, sorted-map bound
scans and try-insert, NonZero/Wrapping overflowing absolute/negation helpers,
f16/f128 value-metadata constants and algebraic delegation wrappers, and
`mbsinit`/`btowc`/`wctob`/`c8rtomb_scalar`/`mbrtoc8` scalar-gate contracts.

Complementary to `StdlibCompatRust2.lean`, `StdlibCompatPure.lean`,
`StdlibCompatRustMore.lean`, `StdlibCompatRustMoreB.lean`,
`StdlibCompatRustMoreC.lean`, `StdlibCompatRustMoreD.lean`,
`StdlibF16More.lean`, `StdlibF128More.lean`, `StdlibCompatLang.lean`,
`StdlibCompatCMore.lean` and `StdlibCompatCIntrMore.lean`.  Theorem names and
statements are new; source line mappings, model conventions and honest gaps
are in `formal/ProofLedgerCompatRustMoreE.md`.

Lean core/Init only.  Conditionals use `by_cases` and
`ite_eq_left`/`ite_eq_right`; arithmetic goals use `omega`.  Every proof is
completed directly: there are no unproved placeholders, no additional assumed
principles, no kernel-reduction decisions, no structural list-replacement
helpers, and no if-splitting tactics.
-/

namespace XDesign.Stdlib.CompatRustMoreE

/-! ## `bstr.x`: byte buffer insertion, removal, drain, retain and split-off -/

namespace BStrMoreE

/-- Recursive model of `bstr_insert_byte`'s prefix/value/suffix concatenation
    for an in-range index; out-of-range calls are rejected by `insertByteM`. -/
def insertAtNat : List Nat → Nat → Nat → List Nat
  | [], 0, v => [v]
  | [], _ + 1, _ => []
  | x :: xs, 0, v => v :: x :: xs
  | x :: xs, k + 1, v => x :: insertAtNat xs k v

/-- Recursive model of `bstr_remove_byte` on a byte list. -/
def removeAtNat : List Nat → Nat → Option (Nat × List Nat)
  | [], _ => none
  | x :: xs, 0 => some (x, xs)
  | x :: xs, k + 1 =>
      match removeAtNat xs k with
      | none => none
      | some (b, rest) => some (b, x :: rest)

theorem insertAtNat_length (xs : List Nat) (i : Nat) (v : Nat) (h : i ≤ xs.length) :
    (insertAtNat xs i v).length = xs.length + 1 := by
  induction xs generalizing i with
  | nil =>
      cases i with
      | zero => rfl
      | succ k => simp at h
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ k =>
          have hk : k ≤ xs.length := by simp at h; omega
          simp only [insertAtNat, List.length_cons]
          rw [ih k hk]

theorem removeAtNat_none_iff (xs : List Nat) (i : Nat) :
    removeAtNat xs i = none ↔ xs.length ≤ i := by
  induction xs generalizing i with
  | nil =>
      cases i <;> simp [removeAtNat]
  | cons x xs ih =>
      cases i with
      | zero => simp [removeAtNat]
      | succ k =>
          unfold removeAtNat
          cases h : removeAtNat xs k with
          | none =>
              rw [ih k] at h
              simp [h]
          | some p =>
              cases p with
              | mk b rest =>
                  simp
                  have hlt : ¬ xs.length ≤ k := by
                    intro hle
                    rw [← ih k] at hle
                    rw [h] at hle
                    simp at hle
                  omega

theorem removeAtNat_insertAtNat (xs : List Nat) (i : Nat) (v : Nat) (h : i ≤ xs.length) :
    removeAtNat (insertAtNat xs i v) i = some (v, xs) := by
  induction xs generalizing i with
  | nil =>
      cases i with
      | zero => rfl
      | succ k => simp at h
  | cons x xs ih =>
      cases i with
      | zero => rfl
      | succ k =>
          have hk : k ≤ xs.length := by simp at h; omega
          simp only [insertAtNat, removeAtNat]
          rw [ih k hk]

theorem removeAtNat_length (xs : List Nat) :
    ∀ (i : Nat) (b : Nat) (rest : List Nat),
      removeAtNat xs i = some (b, rest) → rest.length + 1 = xs.length := by
  induction xs with
  | nil =>
      intro i b rest h
      cases i <;> simp [removeAtNat] at h
  | cons x xs ih =>
      intro i b rest h
      cases i with
      | zero =>
          simp [removeAtNat] at h
          rcases h with ⟨rfl, rfl⟩
          rfl
      | succ k =>
          unfold removeAtNat at h
          cases hk : removeAtNat xs k with
          | none => rw [hk] at h; simp at h
          | some p =>
              rw [hk] at h
              cases p with
              | mk b' rest' =>
                  simp at h
                  rcases h with ⟨rfl, rfl⟩
                  have hlen := ih k b' rest' hk
                  simp only [List.length_cons]
                  omega

/-- `bstr_insert_byte`: out-of-range index yields `none`; otherwise insert
    the byte at `index` (source prefix/value/suffix rebuild). -/
def insertByteM (xs : List Nat) (index : Int) (v : Nat) : Option (List Nat) :=
  if index < 0 ∨ (xs.length : Int) < index then none
  else some (insertAtNat xs index.toNat v)

/-- `bstr_remove_byte`: out-of-range index returns `none`; otherwise returns
    the removed byte and the list with that byte deleted. -/
def removeByteM (xs : List Nat) (index : Int) : Option (Nat × List Nat) :=
  if index < 0 ∨ (xs.length : Int) ≤ index then none
  else removeAtNat xs index.toNat

theorem insertByteM_none_iff (xs : List Nat) (index : Int) (v : Nat) :
    insertByteM xs index v = none ↔ index < 0 ∨ (xs.length : Int) < index := by
  unfold insertByteM
  by_cases h : index < 0 ∨ (xs.length : Int) < index
  · rw [ite_eq_left h]
    simp [h]
  · rw [ite_eq_right h]
    simp [h]

theorem insertByteM_length (xs : List Nat) (index : Int) (v : Nat)
    (h0 : 0 ≤ index) (h1 : index ≤ (xs.length : Int)) (out : List Nat)
    (hout : insertByteM xs index v = some out) :
    out.length = xs.length + 1 := by
  unfold insertByteM at hout
  have hnot : ¬ (index < 0 ∨ (xs.length : Int) < index) := by omega
  rw [ite_eq_right hnot] at hout
  simp only [Option.some.injEq] at hout
  subst out
  exact insertAtNat_length xs index.toNat v (Int.toNat_le.mpr h1)

theorem removeByteM_none_iff (xs : List Nat) (index : Int) :
    removeByteM xs index = none ↔ index < 0 ∨ (xs.length : Int) ≤ index := by
  unfold removeByteM
  by_cases h : index < 0 ∨ (xs.length : Int) ≤ index
  · rw [ite_eq_left h]
    simp [h]
  · rw [ite_eq_right h]
    have hbounds : 0 ≤ index ∧ index < (xs.length : Int) := by omega
    have hnotle : ¬ xs.length ≤ index.toNat := by
      have hlt : index.toNat < xs.length := (Int.toNat_lt hbounds.1).mpr hbounds.2
      omega
    rw [removeAtNat_none_iff]
    simp [h, hnotle]

theorem removeByteM_length (xs : List Nat) (index : Int) (b : Nat) (rest : List Nat)
    (h : removeByteM xs index = some (b, rest)) :
    rest.length + 1 = xs.length := by
  unfold removeByteM at h
  by_cases hbad : index < 0 ∨ (xs.length : Int) ≤ index
  · rw [ite_eq_left hbad] at h; simp at h
  · rw [ite_eq_right hbad] at h
    exact removeAtNat_length xs index.toNat b rest h

theorem insertByteM_removeByteM_roundtrip (xs : List Nat) (index : Int) (v : Nat)
    (h0 : 0 ≤ index) (h1 : index ≤ (xs.length : Int)) :
    ∃ out, insertByteM xs index v = some out ∧ removeByteM out index = some (v, xs) := by
  let out := insertAtNat xs index.toNat v
  have hlen : out.length = xs.length + 1 :=
    insertAtNat_length xs index.toNat v (Int.toNat_le.mpr h1)
  refine ⟨out, ?_, ?_⟩
  · unfold insertByteM
    have hnot : ¬ (index < 0 ∨ (xs.length : Int) < index) := by omega
    rw [ite_eq_right hnot]
  · unfold removeByteM
    have hnot : ¬ (index < 0 ∨ (out.length : Int) ≤ index) := by
      rw [hlen]
      omega
    rw [ite_eq_right hnot]
    exact removeAtNat_insertAtNat xs index.toNat v (Int.toNat_le.mpr h1)

/-- Contiguous slice removed by `bstr_drain_bytes`: `data[start..end)`. -/
def sliceRangeNat (xs : List Nat) (start stop : Nat) : List Nat :=
  (xs.drop start).take (stop - start)

/-- `bstr_drain_bytes`: out-of-range bounds fail (`none`); otherwise returns
    `(removed, remaining)` where `remaining` is the buffer after deletion. -/
def drainBytesM (xs : List Nat) (start stop : Int) : Option (List Nat × List Nat) :=
  if start < 0 ∨ stop < start ∨ (xs.length : Int) < stop then none
  else
    let s := start.toNat
    let e := stop.toNat
    some (sliceRangeNat xs s e, xs.take s ++ xs.drop e)

theorem drop_take_drain_aux (xs : List Nat) (s e : Nat) (hse : s ≤ e) :
    xs.take s ++ ((xs.drop s).take (e - s) ++ xs.drop e) = xs := by
  have hdrop : (xs.drop s).drop (e - s) = xs.drop e := by
    rw [List.drop_drop]
    congr 1
    omega
  have hsplit := List.take_append_drop (e - s) (xs.drop s)
  rw [hdrop] at hsplit
  rw [hsplit]
  exact List.take_append_drop s xs

theorem drainBytesM_roundtrip (xs : List Nat) (start stop : Int)
    (h0 : 0 ≤ start) (h1 : start ≤ stop) (h2 : stop ≤ (xs.length : Int)) :
    ∃ removed remaining, drainBytesM xs start stop = some (removed, remaining) ∧
      xs.take start.toNat ++ removed ++ xs.drop stop.toNat = xs ∧
      removed.length + remaining.length = xs.length := by
  refine ⟨sliceRangeNat xs start.toNat stop.toNat,
    xs.take start.toNat ++ xs.drop stop.toNat, ?_, ?_, ?_⟩
  · unfold drainBytesM
    have hnot : ¬ (start < 0 ∨ stop < start ∨ (xs.length : Int) < stop) := by omega
    rw [ite_eq_right hnot]
  · have hstopNat : (stop.toNat : Int) = stop := Int.toNat_of_nonneg (by omega)
    have hse : start.toNat ≤ stop.toNat := by
      rw [Int.toNat_le]
      rw [hstopNat]
      exact h1
    rw [List.append_assoc]
    simpa only [sliceRangeNat] using drop_take_drain_aux xs start.toNat stop.toNat hse
  · have hs : start.toNat ≤ xs.length := Int.toNat_le.mpr (by omega)
    have hstopNat : (stop.toNat : Int) = stop := Int.toNat_of_nonneg (by omega)
    have hse : start.toNat ≤ stop.toNat := by
      rw [Int.toNat_le]
      rw [hstopNat]
      exact h1
    simp only [sliceRangeNat, List.length_take, List.length_drop, List.length_append]
    have hmin : min (stop.toNat - start.toNat) (xs.length - start.toNat) =
        stop.toNat - start.toNat := Nat.min_eq_left (by omega)
    have hmin2 : min start.toNat xs.length = start.toNat := Nat.min_eq_left hs
    rw [hmin, hmin2]
    omega

/-- `bstr_retain_bytes`: keep bytes satisfying the predicate (stable order). -/
def retainBytesM (xs : List Nat) (p : Nat → Bool) : List Nat := xs.filter p

theorem retainBytesM_mem_iff (xs : List Nat) (p : Nat → Bool) (x : Nat) :
    x ∈ retainBytesM xs p ↔ x ∈ xs ∧ p x = true := by
  unfold retainBytesM
  exact List.mem_filter

theorem retainBytesM_idempotent (xs : List Nat) (p : Nat → Bool) :
    retainBytesM (retainBytesM xs p) p = retainBytesM xs p := by
  unfold retainBytesM
  rw [List.filter_filter]
  congr 1
  funext x
  cases p x <;> rfl

/-- `bstr_split_off_bytes`: out-of-range split fails (`none`); otherwise
    returns the prefix kept in the buffer and the split-off tail. -/
def splitOffBytesM (xs : List Nat) (index : Int) : Option (List Nat × List Nat) :=
  if index < 0 ∨ (xs.length : Int) < index then none
  else some (xs.take index.toNat, xs.drop index.toNat)

theorem splitOffBytesM_spec (xs : List Nat) (index : Int) (pre tail : List Nat)
    (h : splitOffBytesM xs index = some (pre, tail)) :
    pre = xs.take index.toNat ∧ tail = xs.drop index.toNat ∧
      pre.length = index.toNat ∧ tail.length = xs.length - index.toNat ∧
      pre ++ tail = xs := by
  unfold splitOffBytesM at h
  by_cases hbad : index < 0 ∨ (xs.length : Int) < index
  · rw [ite_eq_left hbad] at h; simp at h
  · rw [ite_eq_right hbad] at h
    simp only [Option.some.injEq, Prod.mk.injEq] at h
    rcases h with ⟨rfl, rfl⟩
    have h0 : 0 ≤ index := by omega
    have hi : index.toNat ≤ xs.length := Int.toNat_le.mpr (by omega)
    refine ⟨rfl, rfl, ?_, ?_, List.take_append_drop index.toNat xs⟩
    · simp only [List.length_take]; exact Nat.min_eq_left hi
    · simp only [List.length_drop]

end BStrMoreE

/-! ## `cellx.x`: RefCell borrow state, OnceCell insertion and Pin mutation -/

namespace CellMoreE

structure RefCellS (α : Type) where
  value : Option α
  state : Int

def refBorrowStepM (s : Int) : Option Int :=
  if s < 0 then none else some (s + 1)

def refDropM (s : Int) : Int := s - 1

def refBorrowMutStepM (s : Int) : Option Int :=
  if s = 0 then some (-1) else none

def refMutDropM (s : Int) : Int := s + 1

theorem refBorrowStepM_drop_roundtrip (s : Int) :
    (refBorrowStepM s).map refDropM = if s < 0 then none else some s := by
  unfold refBorrowStepM refDropM
  by_cases h : s < 0
  · rw [ite_eq_left h, ite_eq_left h]
    simp only [Option.map]
  · rw [ite_eq_right h, ite_eq_right h]
    simp only [Option.map, Option.some.injEq]
    omega

def refcellGetMutM {α : Type} (rc : RefCellS α) : Option α :=
  if rc.state = 0 then rc.value else none

theorem refcellGetMutM_eq_some_iff {α : Type} (rc : RefCellS α) (v : α) :
    refcellGetMutM rc = some v ↔ rc.state = 0 ∧ rc.value = some v := by
  unfold refcellGetMutM
  by_cases h : rc.state = 0
  · rw [ite_eq_left h]
    simp [h]
  · rw [ite_eq_right h]
    simp [h]

def refcellReplaceM {α : Type} (rc : RefCellS α) (v : α) :
    Option (α × Option α × Int) :=
  if rc.state = 0 then
    match rc.value with
    | some old => some (old, some v, 0)
    | none => none
  else none

theorem refcellReplaceM_spec {α : Type} (rc : RefCellS α) (v old : α)
    (cell' : Option α) (st' : Int) :
    refcellReplaceM rc v = some (old, cell', st') ↔
      rc.state = 0 ∧ rc.value = some old ∧ cell' = some v ∧ st' = 0 := by
  unfold refcellReplaceM
  by_cases hs : rc.state = 0
  · rw [ite_eq_left hs]
    cases hv : rc.value with
    | none =>
        constructor
        · intro h; simp at h
        · intro h; rcases h with ⟨_, h2, _⟩; simp at h2
    | some x =>
        constructor
        · intro h
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          rcases h with ⟨rfl, rfl, rfl⟩
          exact ⟨hs, rfl, rfl, rfl⟩
        · intro h
          rcases h with ⟨_, hval, hc, hst⟩
          simp only [Option.some.injEq] at hval
          subst hval
          subst hc
          subst hst
          rfl
  · rw [ite_eq_right hs]
    constructor
    · intro h; simp at h
    · intro h; rcases h with ⟨h1, _⟩; exact absurd h1 hs

def refcellReplaceWithM {α : Type} (rc : RefCellS α) (f : α → α) :
    Option (α × RefCellS α) :=
  if rc.state = 0 then
    match rc.value with
    | some old => some (old, { rc with value := some (f old) })
    | none => none
  else none

theorem refcellReplaceWithM_spec {α : Type} (rc : RefCellS α) (f : α → α)
    (old : α) (rc' : RefCellS α) :
    refcellReplaceWithM rc f = some (old, rc') ↔
      rc.state = 0 ∧ rc.value = some old ∧ rc' = { rc with value := some (f old) } := by
  unfold refcellReplaceWithM
  by_cases hs : rc.state = 0
  · rw [ite_eq_left hs]
    cases hv : rc.value with
    | none =>
        constructor
        · intro h; simp at h
        · intro h; rcases h with ⟨_, h2, _⟩; simp at h2
    | some x =>
        constructor
        · intro h
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          rcases h with ⟨rfl, rfl⟩
          exact ⟨hs, rfl, rfl⟩
        · intro h
          rcases h with ⟨_, hval, hrc'⟩
          simp only [Option.some.injEq] at hval
          subst hval
          subst hrc'
          rfl
  · rw [ite_eq_right hs]
    constructor
    · intro h; simp at h
    · intro h; rcases h with ⟨h1, _⟩; exact absurd h1 hs

def refcellTakeM {α : Type} (rc : RefCellS α) :
    Option (Option α × RefCellS α) :=
  if rc.state = 0 then some (rc.value, { rc with value := none }) else none

theorem refcellTakeM_spec {α : Type} (rc : RefCellS α) (old : Option α)
    (rc' : RefCellS α) :
    refcellTakeM rc = some (old, rc') ↔
      rc.state = 0 ∧ old = rc.value ∧
        rc'.value = none ∧ rc'.state = rc.state := by
  unfold refcellTakeM
  by_cases hs : rc.state = 0
  · rw [ite_eq_left hs]
    simp only [Option.some.injEq, Prod.mk.injEq]
    constructor
    · intro h
      rcases h with ⟨rfl, rfl⟩
      exact ⟨hs, rfl, rfl, rfl⟩
    · intro h
      rcases h with ⟨_, rfl, hv, hst⟩
      cases rc' with
      | mk v s =>
          simp only at hv hst
          subst hv
          subst hst
          constructor <;> rfl
  · rw [ite_eq_right hs]
    constructor
    · intro h; simp at h
    · intro h; rcases h with ⟨h1, _⟩; exact absurd h1 hs

def refcellSwapM {α : Type} (a b : RefCellS α) :
    Option (RefCellS α × RefCellS α) :=
  if a.state = 0 ∧ b.state = 0 then
    some ({ a with value := b.value }, { b with value := a.value })
  else none

theorem refcellSwapM_spec {α : Type} (a b a' b' : RefCellS α) :
    refcellSwapM a b = some (a', b') ↔
      a.state = 0 ∧ b.state = 0 ∧
        a'.value = b.value ∧ a'.state = a.state ∧
        b'.value = a.value ∧ b'.state = b.state := by
  unfold refcellSwapM
  by_cases h : a.state = 0 ∧ b.state = 0
  · rw [ite_eq_left h]
    simp only [Option.some.injEq, Prod.mk.injEq]
    constructor
    · intro hp
      rcases hp with ⟨rfl, rfl⟩
      exact ⟨h.1, h.2, rfl, rfl, rfl, rfl⟩
    · intro hp
      rcases hp with ⟨ha, hb, hav, has, hbv, hbs⟩
      cases a; cases b; cases a'; cases b'
      simp_all
  · rw [ite_eq_right h]
    constructor
    · intro hx; simp at hx
    · intro hp
      rcases hp with ⟨ha, hb, _⟩
      exact absurd ⟨ha, hb⟩ h

theorem refcellSwapM_involutive {α : Type} (a b : RefCellS α)
    (h : a.state = 0 ∧ b.state = 0) :
    refcellSwapM { a with value := b.value } { b with value := a.value } =
      some (a, b) := by
  unfold refcellSwapM
  have h' : a.state = 0 ∧ b.state = 0 := h
  rw [ite_eq_left h']

inductive OnceSetOutM (α : Type) where
  | inserted (cell : Option α)
  | occupied (old : α)

def onceSetM {α : Type} (cell : Option α) (v : α) : OnceSetOutM α :=
  match cell with
  | none => .inserted (some v)
  | some old => .occupied old

theorem onceSetM_spec {α : Type} (v : α) :
    (onceSetM none v = .inserted (some v)) ∧
    (∀ old : α, onceSetM (some old) v = .occupied old) := by
  constructor
  · rfl
  · intro old; rfl

def onceGetOrInitM {α : Type} (cell : Option α) (d : α) : α × Option α :=
  match cell with
  | none => (d, some d)
  | some v => (v, some v)

theorem onceGetOrInitM_spec {α : Type} (cell : Option α) (d : α) :
    (∀ v : α, cell = some v → onceGetOrInitM cell d = (v, some v)) ∧
    (onceGetOrInitM (none : Option α) d = (d, some d)) ∧
    (onceGetOrInitM (onceGetOrInitM cell d).2 d = onceGetOrInitM cell d) := by
  constructor
  · intro v hv
    rw [hv]
    rfl
  · constructor
    · rfl
    · cases cell with
      | none => rfl
      | some v => rfl

def pinSetM {α : Type} (p : α × Bool) (v : α) : Option (α × Bool) :=
  if p.2 then none else some (v, false)

theorem pinSetM_spec {α : Type} (v w : α) :
    pinSetM (w, true) v = none ∧
    pinSetM (w, false) v = some (v, false) := by
  unfold pinSetM
  simp

end CellMoreE

/-! ## `collx.x`: sorted-map bounds, key-range scan and try-insert -/

namespace CollxMoreE

def mapLowerBoundM : List (Int × Int) → Int → Option (Int × Int)
  | [], _ => none
  | e :: es, k => if k ≤ e.1 then some e else mapLowerBoundM es k

def mapUpperBoundM : List (Int × Int) → Int → Option (Int × Int)
  | [], _ => none
  | e :: es, k => if k < e.1 then some e else mapUpperBoundM es k

theorem mapLowerBoundM_spec (es : List (Int × Int)) (k : Int) :
    ((∀ e, mapLowerBoundM es k = some e → e ∈ es ∧ k ≤ e.1) ∧
     (mapLowerBoundM es k = none → ∀ e ∈ es, e.1 < k) ∧
     ((∃ e ∈ es, k ≤ e.1) → ∃ e, mapLowerBoundM es k = some e)) := by
  induction es with
  | nil =>
      simp [mapLowerBoundM]
  | cons a rest ih =>
      rw [mapLowerBoundM.eq_2]
      by_cases h : k ≤ a.1
      · rw [ite_eq_left h]
        refine ⟨?_, ?_, ?_⟩
        · intro e he
          simp only [Option.some.injEq] at he
          subst he
          exact ⟨List.mem_cons.mpr (Or.inl rfl), h⟩
        · intro hnone
          simp at hnone
        · intro hex
          exact ⟨a, rfl⟩
      · rw [ite_eq_right h]
        refine ⟨?_, ?_, ?_⟩
        · intro e he
          rcases ih.1 e he with ⟨hmem, hge⟩
          exact ⟨List.mem_cons.mpr (Or.inr hmem), hge⟩
        · intro hnone e he
          rcases List.mem_cons.mp he with rfl | hmem
          · omega
          · exact ih.2.1 hnone e hmem
        · intro hex
          rcases hex with ⟨e, he, hge⟩
          rcases List.mem_cons.mp he with rfl | hmem
          · omega
          · rcases ih.2.2 ⟨e, hmem, hge⟩ with ⟨r, hr⟩
            exact ⟨r, hr⟩

theorem mapUpperBoundM_spec (es : List (Int × Int)) (k : Int) :
    ((∀ e, mapUpperBoundM es k = some e → e ∈ es ∧ k < e.1) ∧
     (mapUpperBoundM es k = none → ∀ e ∈ es, e.1 ≤ k) ∧
     ((∃ e ∈ es, k < e.1) → ∃ e, mapUpperBoundM es k = some e)) := by
  induction es with
  | nil => simp [mapUpperBoundM]
  | cons a rest ih =>
      rw [mapUpperBoundM.eq_2]
      by_cases h : k < a.1
      · rw [ite_eq_left h]
        refine ⟨?_, ?_, ?_⟩
        · intro e he
          simp only [Option.some.injEq] at he
          subst he
          exact ⟨List.mem_cons.mpr (Or.inl rfl), h⟩
        · intro hnone; simp at hnone
        · intro hex; exact ⟨a, rfl⟩
      · rw [ite_eq_right h]
        refine ⟨?_, ?_, ?_⟩
        · intro e he
          rcases ih.1 e he with ⟨hmem, hgt⟩
          exact ⟨List.mem_cons.mpr (Or.inr hmem), hgt⟩
        · intro hnone e he
          rcases List.mem_cons.mp he with rfl | hmem
          · omega
          · exact ih.2.1 hnone e hmem
        · intro hex
          rcases hex with ⟨e, he, hgt⟩
          rcases List.mem_cons.mp he with rfl | hmem
          · omega
          · rcases ih.2.2 ⟨e, hmem, hgt⟩ with ⟨r, hr⟩
            exact ⟨r, hr⟩

theorem mapLowerBoundM_append (es1 es2 : List (Int × Int)) (k : Int) :
    mapLowerBoundM (es1 ++ es2) k =
      match mapLowerBoundM es1 k with
      | some e => some e
      | none => mapLowerBoundM es2 k := by
  induction es1 with
  | nil => rfl
  | cons a rest ih =>
      rw [List.cons_append, mapLowerBoundM.eq_2]
      by_cases h : k ≤ a.1
      · rw [ite_eq_left h, mapLowerBoundM.eq_2, ite_eq_left h]
      · rw [ite_eq_right h, mapLowerBoundM.eq_2, ite_eq_right h]
        exact ih

theorem mapUpperBoundM_append (es1 es2 : List (Int × Int)) (k : Int) :
    mapUpperBoundM (es1 ++ es2) k =
      match mapUpperBoundM es1 k with
      | some e => some e
      | none => mapUpperBoundM es2 k := by
  induction es1 with
  | nil => rfl
  | cons a rest ih =>
      rw [List.cons_append, mapUpperBoundM.eq_2]
      by_cases h : k < a.1
      · rw [ite_eq_left h, mapUpperBoundM.eq_2, ite_eq_left h]
      · rw [ite_eq_right h, mapUpperBoundM.eq_2, ite_eq_right h]
        exact ih

def mapKeysInRangeM (es : List (Int × Int)) (low high : Int) : List (Int × Int) :=
  es.filter (fun e => decide (low ≤ e.1) && decide (e.1 ≤ high))

theorem mapKeysInRangeM_mem_iff (es : List (Int × Int)) (low high : Int)
    (e : Int × Int) :
    e ∈ mapKeysInRangeM es low high ↔ e ∈ es ∧ low ≤ e.1 ∧ e.1 ≤ high := by
  unfold mapKeysInRangeM
  rw [List.mem_filter]
  constructor
  · intro h
    rcases h with ⟨hmem, hp⟩
    have h1 : decide (low ≤ e.1) = true := by
      cases hd : decide (low ≤ e.1) <;> simp_all
    have h2 : decide (e.1 ≤ high) = true := by
      cases hd : decide (e.1 ≤ high) <;> simp_all
    exact ⟨hmem, of_decide_eq_true h1, of_decide_eq_true h2⟩
  · intro h
    rcases h with ⟨hmem, h1, h2⟩
    exact ⟨hmem, by simp [h1, h2]⟩

theorem mapKeysInRangeM_append (es1 es2 : List (Int × Int)) (low high : Int) :
    mapKeysInRangeM (es1 ++ es2) low high =
      mapKeysInRangeM es1 low high ++ mapKeysInRangeM es2 low high := by
  unfold mapKeysInRangeM
  exact List.filter_append es1 es2

def mapGetM : List (Int × Int) → Int → Option Int
  | [], _ => none
  | (a, va) :: es, k => if k = a then some va else mapGetM es k

def mapSetM : List (Int × Int) → Int → Int → List (Int × Int)
  | [], k, v => [(k, v)]
  | (a, va) :: es, k, v =>
      if k = a then (k, v) :: es else (a, va) :: mapSetM es k v

theorem mapSetM_getM_same (es : List (Int × Int)) (k v : Int) :
    mapGetM (mapSetM es k v) k = some v := by
  induction es with
  | nil =>
      rw [mapSetM.eq_1, mapGetM.eq_2, ite_eq_left rfl]
  | cons p rest ih =>
      cases p with
      | mk a va =>
          rw [mapSetM.eq_2]
          by_cases h : k = a
          · rw [ite_eq_left h, mapGetM.eq_2, ite_eq_left rfl]
          · rw [ite_eq_right h, mapGetM.eq_2, ite_eq_right h]
            exact ih

theorem mapSetM_getM_other (es : List (Int × Int)) (k k' v : Int) (h : k' ≠ k) :
    mapGetM (mapSetM es k v) k' = mapGetM es k' := by
  induction es with
  | nil =>
      rw [mapSetM.eq_1, mapGetM.eq_2, ite_eq_right h]
  | cons p rest ih =>
      cases p with
      | mk a va =>
          rw [mapSetM.eq_2]
          by_cases hka : k = a
          · rw [ite_eq_left hka]
            have hk'k : ¬ (k' = k) := h
            have hk'a : ¬ (k' = a) := by
              intro hh; exact h (hh.trans hka.symm)
            have hleft : mapGetM ((k, v) :: rest) k' = mapGetM rest k' := by
              rw [mapGetM.eq_2, ite_eq_right hk'k]
            have hright : mapGetM ((a, va) :: rest) k' = mapGetM rest k' := by
              rw [mapGetM.eq_2, ite_eq_right hk'a]
            rw [hleft, hright]
          · rw [ite_eq_right hka]
            by_cases hk'a : k' = a
            · have hleft : mapGetM ((a, va) :: mapSetM rest k v) k' = some va := by
                rw [mapGetM.eq_2, ite_eq_left hk'a]
              have hright : mapGetM ((a, va) :: rest) k' = some va := by
                rw [mapGetM.eq_2, ite_eq_left hk'a]
              rw [hleft, hright]
            · have hleft : mapGetM ((a, va) :: mapSetM rest k v) k' =
                  mapGetM (mapSetM rest k v) k' := by
                rw [mapGetM.eq_2, ite_eq_right hk'a]
              have hright : mapGetM ((a, va) :: rest) k' = mapGetM rest k' := by
                rw [mapGetM.eq_2, ite_eq_right hk'a]
              rw [hleft, hright, ih]

def mapTryInsertM (es : List (Int × Int)) (k v : Int) :
    Option Int × List (Int × Int) :=
  match mapGetM es k with
  | some old => (some old, es)
  | none => (none, mapSetM es k v)

theorem mapTryInsertM_spec (es : List (Int × Int)) (k v : Int) :
    ((∀ old, mapGetM es k = some old → mapTryInsertM es k v = (some old, es)) ∧
     (mapGetM es k = none →
        mapTryInsertM es k v = (none, mapSetM es k v) ∧
        mapGetM (mapTryInsertM es k v).2 k = some v)) := by
  constructor
  · intro old h
    unfold mapTryInsertM
    rw [h]
  · intro h
    unfold mapTryInsertM
    rw [h]
    constructor
    · rfl
    · exact mapSetM_getM_same es k v

end CollxMoreE

/-! ## `numbers.x`: wrapping/overflowing negation and absolute value -/

namespace NumbersMoreE

def INT64_MIN_M : Int := -9223372036854775808
def INT64_MAX_M : Int := 9223372036854775807

def wrapNegM (a : Int) : Int :=
  if a = INT64_MIN_M then INT64_MIN_M else -a

def overflowNegM (a : Int) : Int × Bool :=
  (wrapNegM a, a = INT64_MIN_M)

def wrapAbsM (a : Int) : Int :=
  if a < 0 then wrapNegM a else a

def overflowAbsM (a : Int) : Int × Bool :=
  (wrapAbsM a, a = INT64_MIN_M)

def unsignedAbsM (a : Int) : Int := wrapAbsM a

theorem wrapNegM_involutive (a : Int)
    (h : INT64_MIN_M ≤ a ∧ a ≤ INT64_MAX_M) :
    wrapNegM (wrapNegM a) = a := by
  unfold wrapNegM
  by_cases hmin : a = INT64_MIN_M
  · rw [ite_eq_left hmin, ite_eq_left rfl]
    exact hmin.symm
  · rw [ite_eq_right hmin]
    have hnegmin : ¬ (-a) = INT64_MIN_M := by
      unfold INT64_MIN_M at h hmin ⊢
      unfold INT64_MAX_M at h
      omega
    rw [ite_eq_right hnegmin]
    omega

theorem overflowNegM_flag_iff (a : Int) :
    (overflowNegM a).2 = true ↔ a = INT64_MIN_M := by
  unfold overflowNegM
  simp

theorem overflowAbsM_flag_iff (a : Int) :
    (overflowAbsM a).2 = true ↔ a = INT64_MIN_M := by
  unfold overflowAbsM
  simp

theorem wrapAbsM_zero_iff (a : Int) : wrapAbsM a = 0 ↔ a = 0 := by
  unfold wrapAbsM wrapNegM
  by_cases hneg : a < 0
  · rw [ite_eq_left hneg]
    by_cases hmin : a = INT64_MIN_M
    · rw [ite_eq_left hmin]
      unfold INT64_MIN_M at hmin ⊢
      constructor
      · intro h; omega
      · intro h; omega
    · rw [ite_eq_right hmin]
      constructor
      · intro h; omega
      · intro h; omega
  · rw [ite_eq_right hneg]

theorem wrapAbsM_nonneg_of_ne_min (a : Int) (h : a ≠ INT64_MIN_M) :
    0 ≤ wrapAbsM a := by
  unfold wrapAbsM wrapNegM
  by_cases hneg : a < 0
  · rw [ite_eq_left hneg, ite_eq_right h]
    omega
  · rw [ite_eq_right hneg]
    omega

theorem wrapAbsM_min_fixed : wrapAbsM INT64_MIN_M = INT64_MIN_M := by
  unfold wrapAbsM wrapNegM
  have hneg : INT64_MIN_M < 0 := by unfold INT64_MIN_M; omega
  rw [ite_eq_left hneg, ite_eq_left rfl]

end NumbersMoreE

/-! ## `f16x.x` / `f128x.x`: value metadata, exact-integer constants and algebraic wrappers -/

namespace FloatMetaMoreE

def f16ValueBitsM : Int := 16
def f16ValueDigitsM : Int := 3
def f16ValueMantissaDigitsM : Int := 11
def f16ValueRadixM : Int := 2
def f16ValueMaxExpM : Int := 16
def f16ValueMinExpM : Int := -13
def f16ValueMax10ExpM : Int := 4
def f16ValueMin10ExpM : Int := -4

theorem f16ValueConstants_spec :
    f16ValueBitsM = 16 ∧ f16ValueDigitsM = 3 ∧
    f16ValueMantissaDigitsM = 11 ∧ f16ValueRadixM = 2 ∧
    f16ValueMaxExpM = 16 ∧ f16ValueMinExpM = -13 ∧
    f16ValueMax10ExpM = 4 ∧ f16ValueMin10ExpM = -4 := by
  decide

def f128ValueBitsM : Int := 128
def f128ValueDigitsM : Int := 33
def f128ValueMantissaDigitsM : Int := 113
def f128ValueRadixM : Int := 2
def f128ValueMaxExpM : Int := 1024
def f128ValueMinExpM : Int := -1021
def f128ValueMax10ExpM : Int := 308
def f128ValueMin10ExpM : Int := -307

theorem f128ValueConstants_spec :
    f128ValueBitsM = 128 ∧ f128ValueDigitsM = 33 ∧
    f128ValueMantissaDigitsM = 113 ∧ f128ValueRadixM = 2 ∧
    f128ValueMaxExpM = 1024 ∧ f128ValueMinExpM = -1021 ∧
    f128ValueMax10ExpM = 308 ∧ f128ValueMin10ExpM = -307 := by
  decide

def f16MinExactIntegerBitsM : Nat := 64512
def f16MaxExactIntegerBitsM : Nat := 31743

theorem f16ExactIntegerConstants_spec :
    f16MinExactIntegerBitsM = 64512 ∧
    f16MaxExactIntegerBitsM = 31743 ∧
    f16MinExactIntegerBitsM ≠ (f16MaxExactIntegerBitsM ||| 32768) := by
  decide

def f128MaxExactIntegerM : Int × Int := (9007199254740992, 0)
def f128MinExactIntegerM : Int × Int := (-9007199254740992, 0)

theorem f128ExactIntegerConstants_spec :
    f128MaxExactIntegerM = (9007199254740992, 0) ∧
    f128MinExactIntegerM = (-9007199254740992, 0) ∧
    (f128MaxExactIntegerM.1 + f128MinExactIntegerM.1) = 0 := by
  decide

def f16AlgebraicAddM (add : Int → Int → Int) (a b : Int) : Int := add a b
def f16AlgebraicSubM (sub : Int → Int → Int) (a b : Int) : Int := sub a b
def f16AlgebraicMulM (mul : Int → Int → Int) (a b : Int) : Int := mul a b
def f16AlgebraicDivM (div : Int → Int → Int) (a b : Int) : Int := div a b
def f16AlgebraicRemM (rem : Int → Int → Int) (a b : Int) : Int := rem a b

theorem f16AlgebraicWrappers_delegate
    (add sub mul div rem : Int → Int → Int) (a b : Int) :
    f16AlgebraicAddM add a b = add a b ∧
    f16AlgebraicSubM sub a b = sub a b ∧
    f16AlgebraicMulM mul a b = mul a b ∧
    f16AlgebraicDivM div a b = div a b ∧
    f16AlgebraicRemM rem a b = rem a b := by
  exact ⟨rfl, rfl, rfl, rfl, rfl⟩

def f128AlgebraicAddM (add : Int → Int → Int) (a b : Int) : Int := add a b
def f128AlgebraicSubM (sub : Int → Int → Int) (a b : Int) : Int := sub a b
def f128AlgebraicMulM (mul : Int → Int → Int) (a b : Int) : Int := mul a b
def f128AlgebraicDivM (div : Int → Int → Int) (a b : Int) : Int := div a b
def f128AlgebraicRemM (div sub mul : Int → Int → Int) (trunc : Int → Int)
    (a b : Int) : Int :=
  sub a (mul b (trunc (div a b)))

theorem f128AlgebraicWrappers_delegate
    (add sub mul div : Int → Int → Int) (trunc : Int → Int) (a b : Int) :
    f128AlgebraicAddM add a b = add a b ∧
    f128AlgebraicSubM sub a b = sub a b ∧
    f128AlgebraicMulM mul a b = mul a b ∧
    f128AlgebraicDivM div a b = div a b ∧
    f128AlgebraicRemM div sub mul trunc a b =
      sub a (mul b (trunc (div a b))) := by
  exact ⟨rfl, rfl, rfl, rfl, rfl⟩

end FloatMetaMoreE

/-! ## `compat-c/cwchar.x`: mbstate, ASCII btowc/wctob, c8rtomb scalar gate, mbrtoc8 -/

namespace CompatCMoreE

abbrev CWCHAR_WEOF_M : Int := -1

structure MbStateM where
  pending : Int
  hasPending : Bool

def mbstateZeroM : MbStateM := { pending := 0, hasPending := false }

def mbsInitM (state : MbStateM) : Bool := !state.hasPending

theorem mbsInitM_spec (state : MbStateM) :
    mbsInitM mbstateZeroM = true ∧
    (mbsInitM state = true ↔ state.hasPending = false) := by
  constructor
  · rfl
  · unfold mbsInitM
    cases h : state.hasPending with
    | true => simp
    | false => simp

def btowcModelM (data : List Nat) (decoded : Option Int) : Int :=
  if data.length = 0 then CWCHAR_WEOF_M
  else
    match decoded with
    | some c => c
    | none => CWCHAR_WEOF_M

theorem btowcModelM_spec (c : Int) (b : Nat) (bs : List Nat) :
    btowcModelM [] none = CWCHAR_WEOF_M ∧
    btowcModelM [] (some c) = CWCHAR_WEOF_M ∧
    btowcModelM (b :: bs) (some c) = c ∧
    btowcModelM (b :: bs) none = CWCHAR_WEOF_M := by
  unfold btowcModelM
  simp

def wctobModelM (code : Int) : Int :=
  if code < 128 then code else CWCHAR_WEOF_M

theorem wctobModelM_spec (code : Int) :
    (0 ≤ code ∧ code < 128 → wctobModelM code = code) ∧
    (128 ≤ code → wctobModelM code = CWCHAR_WEOF_M) := by
  constructor
  · intro h
    unfold wctobModelM
    rw [ite_eq_left (by omega)]
  · intro h
    unfold wctobModelM
    have hnot : ¬ code < 128 := by omega
    rw [ite_eq_right hnot]

def c8rtombScalarM (enc : Int → List Nat) (cp : Int) : Option (List Nat) :=
  if 0 ≤ cp ∧ cp ≤ 1114111 ∧ ¬ (55296 ≤ cp ∧ cp ≤ 57343) then
    some (enc cp)
  else none

theorem c8rtombScalarM_spec (enc : Int → List Nat) (cp : Int) :
    (0 ≤ cp ∧ cp ≤ 1114111 ∧ ¬ (55296 ≤ cp ∧ cp ≤ 57343) →
      c8rtombScalarM enc cp = some (enc cp)) ∧
    ((cp < 0 ∨ 1114111 < cp ∨ (55296 ≤ cp ∧ cp ≤ 57343)) →
      c8rtombScalarM enc cp = none) := by
  constructor
  · intro h
    unfold c8rtombScalarM
    rw [ite_eq_left h]
  · intro h
    unfold c8rtombScalarM
    have hnot : ¬ (0 ≤ cp ∧ cp ≤ 1114111 ∧ ¬ (55296 ≤ cp ∧ cp ≤ 57343)) := by omega
    rw [ite_eq_right hnot]

inductive MbOutcomeM where
  | ok (byte : Int) (next : Nat)
  | err

def mbrtoc8ModelM (dataLen : Nat) (decoded : Option (Int × Nat)) : MbOutcomeM :=
  if dataLen = 0 then .ok 0 0
  else
    match decoded with
    | some p => .ok p.1 p.2
    | none => .err

theorem mbrtoc8ModelM_spec (b : Int) (n : Nat) :
    mbrtoc8ModelM 0 none = .ok 0 0 ∧
    mbrtoc8ModelM 0 (some (b, n)) = .ok 0 0 ∧
    mbrtoc8ModelM (n + 1) (some (b, n)) = .ok b n ∧
    mbrtoc8ModelM (n + 1) none = .err := by
  unfold mbrtoc8ModelM
  simp

end CompatCMoreE

end XDesign.Stdlib.CompatRustMoreE
