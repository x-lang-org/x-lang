/-
  XDesign.Stdlib.CompatRust2
  ---------------------------
  Lean 4 models and machine-checked contracts for the deterministic pure
  algorithmic/contract code in the compat-rust modules not covered by earlier
  ledgers:

  * `asyncx.x`    — shared-cursor async iterator polling and size hints
  * `cellx.x`     — Cell / RefCell / OnceCell / LazyCell / Pin state machines
  * `collx.x`     — sorted-map/set range, split, insert, append helpers
  * `coll2x.x`    — capacity checks, deque range/splice, map extract, wrappers
  * `f16x.x`      — binary16 classification, bit layout, half-even rounding
  * `f128x.x`     — double-double compare/clamp/copysign, split, bit views
  * `int128.x`    — 128-bit modular arithmetic, shifts, wrappers, bit counts
  * `layoutx.x`   — layout power-of-two/rounding/extend/repeat/allocator rules
  * `mem3x.x`     — assume flags, drop guard, MaybeUninit array/transpose
  * `memaux.x`    — Alignment, MaybeUninit, ManuallyDrop, swap/take/replace
  * `mirx.x`      — MIR instruction builder opcode/operand round-trips
  * `net3x.x`     — socket option conversion, IPv6 bit/segment packing
  * `netaddr.x`   — octet parsing, IPv4 predicates, IPv6 segment splitting
  * `os3x.x`      — permissions modes, open options, ancillary state, exit codes
  * `plat3x.x`    — BorrowedBuf/Cursor state, command env, prefix predicates
  * `rc.x`        — Rc/Arc/Weak refcount state transitions
  * `rc2x.x`      — raw-pointer/weak/uninitialized wrapper contracts
  * `simd.x`      — lane-wise arithmetic, masks, shuffles, reductions
  * `taskx.x`     — Poll/Waker/Context state and join behaviour
  * `traitsx.x`   — interface declaration inventory (ledger rationale only)
  * `transmutex.x`— scalar reinterpretation, dual numbers, workgroup geometry
  * `typeinfox.x` — type-info descriptor constructors and getters
  * `vecx.x`      — VecEx capacity/len invariants and mutation helpers

  Only Lean core (`Init`) is imported. No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`. Runtime failures and FFI calls are
  modelled as rejected `Option`/`Bool` branches or documented abstract
  contracts in `formal/ProofLedgerCompatRust2.md`.

  Sources were not modified. Several source-level anomalies found while
  modelling are recorded as counterexample theorems and listed in the ledger.
-/
import Init

namespace XDesign.Stdlib.CompatRust2

/-! ## Shared list lemmas -/

theorem mem_of_mem_take {α : Type} {x : α} {i : Nat} {l : List α}
    (h : x ∈ List.take i l) : x ∈ l := by
  rw [List.mem_iff_getElem?] at h
  obtain ⟨j, hj⟩ := h
  rw [List.mem_iff_getElem?]
  refine ⟨j, ?_⟩
  by_cases hlt : j < i
  · simp only [List.getElem?_take, if_pos hlt] at hj
    exact hj
  · simp only [List.getElem?_take, if_neg hlt] at hj
    simp at hj

theorem mem_of_mem_drop {α : Type} {x : α} {i : Nat} {l : List α}
    (h : x ∈ List.drop i l) : x ∈ l := by
  rw [List.mem_iff_getElem?] at h ⊢
  obtain ⟨j, hj⟩ := h
  refine ⟨i + j, ?_⟩
  rw [List.getElem?_drop] at hj
  exact hj

theorem mem_of_mem_map_fst {x : Int} {l : List (Int × Int)}
    (h : x ∈ List.map Prod.fst l) : ∃ e ∈ l, e.1 = x := by
  rw [List.mem_map] at h
  obtain ⟨e, he, rfl⟩ := h
  exact ⟨e, he, rfl⟩

theorem filter_not_length_add {α : Type} (p : α → Bool) (l : List α) :
    (List.filter p l).length + (List.filter (fun x => !p x) l).length = l.length := by
  induction l with
  | nil => simp
  | cons x xs ih =>
    cases h : p x <;> simp [List.filter, h, ih] <;> omega

/-! ## `asyncx.x` — shared-cursor async iterator -/

namespace AsyncX

inductive Poll (α : Type) where
  | ready (value : α)
  | pending

def pollIsReady {α : Type} : Poll α → Bool
  | Poll.ready _ => true
  | Poll.pending => false

def pollIsPending {α : Type} : Poll α → Bool
  | Poll.ready _ => false
  | Poll.pending => true

/-- `asyncx_from_iter` / `asyncx_into_async_iter`: fresh cursor at 0. -/
def fromIter {α : Type} (items : List α) : List α × Nat := (items, 0)

/-- `asyncx_poll_next` with the shared `[index]` cursor updated in place:
a ready end-of-stream leaves the cursor untouched, an item advances it by 1. -/
def pollNext {α : Type} (items : List α) (i : Nat) : Option α × Nat :=
  if i < items.length then (items[i]?, i + 1) else (none, i)

/-- `asyncx_size_hint` remaining count and upper bound, clamped at 0. -/
def sizeHint (len i : Nat) : (Nat × Nat) :=
  if i ≤ len then (len - i, len - i) else (0, 0)

def intoAsyncIter {α : Type} (source : List α × Nat) : List α × Nat :=
  (source.1, source.2)

theorem fromIter_index_zero {α : Type} (items : List α) :
    (fromIter items).1 = items ∧ (fromIter items).2 = 0 := by
  simp [fromIter]

theorem intoAsyncIter_preserves {α : Type} (items : List α) (i : Nat) :
    intoAsyncIter (items, i) = (items, i) := rfl

theorem pollNext_in_range {α : Type} (items : List α) (i : Nat)
    (h : i < items.length) :
    (pollNext items i).1 = items[i]? ∧ (pollNext items i).2 = i + 1 := by
  simp [pollNext, h]

theorem pollNext_out_of_range {α : Type} (items : List α) (i : Nat)
    (h : items.length ≤ i) :
    pollNext items i = (none, i) := by
  simp [pollNext, Nat.not_lt.mpr h]

theorem pollNext_some_mem {α : Type} (items : List α) (i : Nat) (x : α)
    (h : (pollNext items i).1 = some x) : x ∈ items := by
  unfold pollNext at h
  split at h
  · rename_i hlt
    rw [List.getElem?_eq_getElem hlt] at h
    simp at h
    subst h
    exact List.getElem_mem hlt
  · simp at h

theorem pollNext_none_iff {α : Type} (items : List α) (i : Nat) :
    (pollNext items i).1 = none ↔ items.length ≤ i := by
  unfold pollNext
  by_cases h : i < items.length
  · simp [pollNext, h, List.getElem?_eq_getElem h]
  · simp [pollNext, h, Nat.not_lt.mp h]

theorem pollNext_index_mono {α : Type} (items : List α) (i : Nat) :
    i ≤ (pollNext items i).2 := by
  unfold pollNext
  split <;> omega

theorem pollNext_index_le_max {α : Type} (items : List α) (i : Nat) :
    (pollNext items i).2 ≤ max i items.length := by
  unfold pollNext
  split
  · rename_i h; omega
  · omega

theorem pollNext_at_end_stable {α : Type} (items : List α) (i : Nat)
    (h : items.length ≤ i) :
    (pollNext items (pollNext items i).2).1 = none ∧
    (pollNext items (pollNext items i).2).2 = i := by
  have hres : pollNext items i = (none, i) := pollNext_out_of_range items i h
  constructor
  · simp [hres, (pollNext_none_iff items i).mpr h]
  · simp [hres]

theorem pollNext_advances_once {α : Type} (items : List α) (i : Nat)
    (h : i < items.length) :
    (pollNext items i).2 = i + 1 := by
  simp [pollNext, h]

theorem sizeHint_in_range (len i : Nat) (h : i ≤ len) :
    sizeHint len i = (len - i, len - i) := by
  simp [sizeHint, h]

theorem sizeHint_out_of_range (len i : Nat) (h : len < i) :
    sizeHint len i = (0, 0) := by
  simp [sizeHint, Nat.not_le.mpr h]

theorem sizeHint_fst_le_len (len i : Nat) : (sizeHint len i).1 ≤ len := by
  unfold sizeHint
  split
  · omega
  · omega

theorem sizeHint_eq_zero_at_end (len : Nat) :
    sizeHint len len = (0, 0) := by
  simp [sizeHint]

theorem pollNext_isSome_in_range {α : Type} (items : List α) (i : Nat)
    (h : i < items.length) :
    ∃ x, (pollNext items i).1 = some x := by
  refine ⟨items[i], ?_⟩
  simp [pollNext, h, List.getElem?_eq_getElem h]

theorem pollIsReady_iff {α : Type} (p : Poll α) :
    pollIsReady p = true ↔ ∃ v, p = Poll.ready v := by
  cases p <;> simp [pollIsReady]

theorem pollIsPending_iff {α : Type} (p : Poll α) :
    pollIsPending p = true ↔ p = Poll.pending := by
  cases p <;> simp [pollIsPending]

end AsyncX

/-! ## `cellx.x` — interior mutability state machines -/

namespace CellX

def cellNew {α : Type} (v : α) : Option α := some v

def cellGet {α : Type} (c : Option α) : Option α := c

def cellSet {α : Type} (_c : Option α) (v : α) : Option α := some v

def cellReplace {α : Type} (c : Option α) (v : α) : Option α × Option α :=
  (c, some v)

def cellTake {α : Type} (c : Option α) : Option α × Option α :=
  (c, none)

def cellSwap {α : Type} (a b : Option α) : Option α × Option α :=
  (b, a)

/-- `cellx_cell_update`: on an initialized cell, store `f x` and return it;
the `none` branch mirrors the source's runtime failure with no state change. -/
def cellUpdate {α : Type} (c : Option α) (f : α → α) : Option α × Option α :=
  match c with
  | some x => (some (f x), some (f x))
  | none => (none, none)

def cellAsArray {α : Type} (values : List α) : List (Option α) :=
  values.map (fun v => some v)

theorem cellNew_get {α : Type} (v : α) :
    cellGet (cellNew v) = some v := rfl

theorem cellSet_sets {α : Type} (c : Option α) (v : α) :
    cellGet (cellSet c v) = some v := rfl

theorem cellReplace_old {α : Type} (c : Option α) (v : α) :
    (cellReplace c v).1 = c ∧ (cellReplace c v).2 = some v := by
  simp [cellReplace]

theorem cellReplace_get_new {α : Type} (c : Option α) (v : α) :
    cellGet (cellReplace c v).2 = some v := rfl

theorem cellTake_old {α : Type} (c : Option α) :
    (cellTake c).1 = c ∧ (cellTake c).2 = none := by
  simp [cellTake]

theorem cellTake_twice_empty {α : Type} (c : Option α) :
    (cellTake (cellTake c).2).1 = none := rfl

theorem cellSwap_involutive {α : Type} (a b : Option α) :
    cellSwap (cellSwap a b).1 (cellSwap a b).2 = (a, b) := by
  simp [cellSwap]

theorem cellSwap_components {α : Type} (a b : Option α) :
    (cellSwap a b).1 = b ∧ (cellSwap a b).2 = a := by
  simp [cellSwap]

theorem cellUpdate_some {α : Type} (x : α) (f : α → α) :
    cellUpdate (some x) f = (some (f x), some (f x)) := rfl

theorem cellUpdate_none {α : Type} (f : α → α) :
    cellUpdate (none : Option α) f = (none, none) := rfl

theorem cellUpdate_get {α : Type} (x : α) (f : α → α) :
    (cellUpdate (some x) f).1 = some (f x) := rfl

theorem cellAsArray_length {α : Type} (values : List α) :
    (cellAsArray values).length = values.length := by
  simp [cellAsArray]

theorem cellAsArray_mem_some {α : Type} (values : List α) (o : Option α)
    (h : o ∈ cellAsArray values) : ∃ v, o = some v := by
  simp [cellAsArray] at h
  obtain ⟨v, _, rfl⟩ := h
  exact ⟨v, rfl⟩

theorem cellAsArray_getElem? {α : Type} (values : List α) (i : Nat) :
    (cellAsArray values)[i]? = (values[i]?).map (fun v => some v) := by
  unfold cellAsArray
  rw [List.getElem?_map]

/-! ### RefCell borrow counter -/

def refBorrow (s : Int) : Option Int :=
  if s < 0 then none else some (s + 1)

def refBorrowMut (s : Int) : Option Int :=
  if s ≠ 0 then none else some (-1)

def refTryBorrowOk (s : Int) : Bool := decide (¬ s < 0)

def refTryBorrowMutOk (s : Int) : Bool := decide (s = 0)

def refClone (s : Int) : Int := s + 1

def refDrop (s : Int) : Int := s - 1

def refMutDrop (s : Int) : Int := s + 1

def refUndoLeak (s : Int) : Int :=
  if s < 0 then s + 1 else s

def refTryBorrowUnguarded (s : Int) : Bool := decide (s = 0)

def refReplaceAllowed (s : Int) : Bool := decide (s = 0)

def refSwapAllowed (a b : Int) : Bool := decide (a = 0 ∧ b = 0)

theorem refBorrow_neg_none (s : Int) (h : s < 0) : refBorrow s = none := by
  simp [refBorrow, h]

theorem refBorrow_nonneg_some (s : Int) (h : ¬ s < 0) :
    refBorrow s = some (s + 1) := by
  simp [refBorrow, h]

theorem refBorrow_result_pos (s t : Int) (h : refBorrow s = some t) :
    0 < t := by
  unfold refBorrow at h
  split at h
  · simp at h
  · simp at h; omega

theorem refBorrowMut_zero : refBorrowMut 0 = some (-1) := by
  simp [refBorrowMut]

theorem refBorrowMut_nonzero_none (s : Int) (h : s ≠ 0) :
    refBorrowMut s = none := by
  simp [refBorrowMut, h]

theorem refBorrowMut_result_neg (s t : Int) (h : refBorrowMut s = some t) :
    t < 0 := by
  unfold refBorrowMut at h
  split at h
  · simp at h
  · simp at h; omega

theorem refBorrow_blocks_mut (s t : Int) (h : refBorrow s = some t) :
    refBorrowMut t = none := by
  have ht := refBorrow_result_pos s t h
  exact refBorrowMut_nonzero_none t (by omega)

theorem refBorrowMut_blocks_shared (s t : Int) (h : refBorrowMut s = some t) :
    refBorrow t = none := by
  have ht := refBorrowMut_result_neg s t h
  exact refBorrow_neg_none t ht

theorem refClone_drop_restore (s : Int) :
    refDrop (refClone s) = s := by
  simp [refClone, refDrop]

theorem refBorrow_drop_restore (s t : Int) (h : refBorrow s = some t) :
    refDrop t = s := by
  by_cases hs : s < 0
  · simp [refBorrow, hs] at h
  · simp [refBorrow, hs] at h
    subst h
    simp [refDrop]

theorem refOutstanding_positive (s t : Int) (h : refBorrow s = some t) :
    0 < t := refBorrow_result_pos s t h

theorem refMutDrop_after_borrow_mut :
    refMutDrop (-1) = 0 := by
  simp [refMutDrop]

theorem refUndoLeak_neg (s : Int) (h : s < 0) :
    refUndoLeak s = s + 1 := by
  simp [refUndoLeak, h]

theorem refUndoLeak_nonneg (s : Int) (h : ¬ s < 0) :
    refUndoLeak s = s := by
  simp [refUndoLeak, h]

theorem refUndoLeak_minus_one : refUndoLeak (-1) = 0 := by
  decide

theorem refTryBorrowOk_iff (s : Int) :
    refTryBorrowOk s = true ↔ refBorrow s ≠ none := by
  unfold refTryBorrowOk refBorrow
  by_cases h : s < 0 <;> simp [h]

theorem refTryBorrowMutOk_iff (s : Int) :
    refTryBorrowMutOk s = true ↔ refBorrowMut s ≠ none := by
  unfold refTryBorrowMutOk refBorrowMut
  by_cases h : s = 0 <;> simp [h]

theorem refTryBorrowUnguarded_iff (s : Int) :
    refTryBorrowUnguarded s = true ↔ s = 0 := by
  simp [refTryBorrowUnguarded]

theorem refReplaceAllowed_iff (s : Int) :
    refReplaceAllowed s = true ↔ s = 0 := by
  simp [refReplaceAllowed]

theorem refSwapAllowed_iff (a b : Int) :
    refSwapAllowed a b = true ↔ a = 0 ∧ b = 0 := by
  simp [refSwapAllowed]

theorem refSwapAllowed_symm (a b : Int) :
    refSwapAllowed a b = refSwapAllowed b a := by
  unfold refSwapAllowed
  simp [And.comm]

/-! ### OnceCell / LazyCell -/

/-- `cellx_oncecell_set`: `(newCell, errorPayload)` where the second component
is `none` on success and `some old` when already initialized. -/
def onceSet {α : Type} (cell : Option α) (v : α) : Option α × Option α :=
  match cell with
  | some old => (some old, some old)
  | none => (some v, none)

def onceTryInsert {α : Type} (cell : Option α) (v : α) : Option α × Option α :=
  onceSet cell v

def onceGetOrInit {α : Type} (cell : Option α) (v : α) : α × Option α :=
  match cell with
  | some x => (x, some x)
  | none => (v, some v)

def onceGetOrTryInit {α : Type} (cell : Option α) (init : Option α) :
    Option α × Option α :=
  match cell with
  | some x => (some x, some x)
  | none =>
      match init with
      | some v => (some v, some v)
      | none => (none, none)

def onceTake {α : Type} (cell : Option α) : Option α × Option α := (cell, none)

def lazyForce {α : Type} (cell : Option α) (v : α) : α × Option α :=
  onceGetOrInit cell v

theorem onceSet_none {α : Type} (v : α) :
    onceSet (none : Option α) v = (some v, none) := rfl

theorem onceSet_some {α : Type} (old v : α) :
    onceSet (some old) v = (some old, some old) := rfl

theorem onceSet_preserves_existing {α : Type} (old v : α) :
    (onceSet (some old) v).1 = some old := rfl

theorem onceSet_get_after_none {α : Type} (v : α) :
    cellGet (onceSet (none : Option α) v).1 = some v := rfl

theorem onceTryInsert_eq_onceSet {α : Type} (cell : Option α) (v : α) :
    onceTryInsert cell v = onceSet cell v := rfl

theorem onceGetOrInit_some {α : Type} (x v : α) :
    onceGetOrInit (some x) v = (x, some x) := rfl

theorem onceGetOrInit_none {α : Type} (v : α) :
    onceGetOrInit (none : Option α) v = (v, some v) := rfl

theorem onceGetOrInit_idempotent {α : Type} (cell : Option α) (v w : α) :
    (onceGetOrInit (onceGetOrInit cell v).2 w).1 = (onceGetOrInit cell v).1 := by
  cases cell <;> rfl

theorem onceGetOrInit_stores_value {α : Type} (x w : α) :
    (onceGetOrInit (some x) w).2 = some x := rfl

theorem onceGetOrTryInit_existing {α : Type} (x : α) (init : Option α) :
    onceGetOrTryInit (some x) init = (some x, some x) := by
  cases init <;> rfl

theorem onceGetOrTryInit_none_ok {α : Type} (v : α) :
    onceGetOrTryInit (none : Option α) (some v) = (some v, some v) := rfl

theorem onceGetOrTryInit_none_err {α : Type} :
    onceGetOrTryInit (none : Option α) none = (none, none) := rfl

theorem onceTake_clears {α : Type} (cell : Option α) :
    (onceTake cell).2 = none ∧ (onceTake cell).1 = cell := by
  simp [onceTake]

theorem lazyForce_some {α : Type} (x v : α) :
    lazyForce (some x) v = (x, some x) := rfl

theorem lazyForce_none {α : Type} (v : α) :
    lazyForce (none : Option α) v = (v, some v) := rfl

/-! ### Pin and UnsafeCell -/

structure PinState (α : Type) where
  value : α
  hooked : Bool

def pinNew {α : Type} (v : α) : PinState α := { value := v, hooked := false }

def pinGetRef {α : Type} (p : PinState α) : α := p.value

def pinIntoInner {α : Type} (p : PinState α) : α := p.value

def pinGetMut {α : Type} (p : PinState α) : Option α :=
  if p.hooked then none else some p.value

def pinSet {α : Type} (p : PinState α) (v : α) : Option (PinState α) :=
  if p.hooked then none else some { p with value := v }

structure UnsafeState (α : Type) where
  value : α

def unsafeNew {α : Type} (v : α) : UnsafeState α := { value := v }

def unsafeReplace {α : Type} (u : UnsafeState α) (v : α) :
    α × UnsafeState α := (u.value, { value := v })

theorem pinNew_hooked_false {α : Type} (v : α) :
    (pinNew v).hooked = false := rfl

theorem pinNew_getMut {α : Type} (v : α) :
    pinGetMut (pinNew v) = some v := rfl

theorem pinNew_getRef {α : Type} (v : α) :
    pinGetRef (pinNew v) = v := rfl

theorem pinHooked_getMut_none {α : Type} (v : α) :
    pinGetMut { value := v, hooked := true } = none := rfl

theorem pinHooked_set_none {α : Type} (v w : α) :
    pinSet { value := v, hooked := true } w = none := rfl

theorem pinUnhooked_set_updates {α : Type} (p : PinState α) (v : α)
    (h : p.hooked = false) :
    pinSet p v = some { p with value := v } := by
  cases p with
  | mk val hk =>
    simp at h
    subst h
    rfl

theorem pinUnhooked_set_value {α : Type} (v w : α) :
    (pinSet (pinNew v) w).map pinGetRef = some w := by
  simp [pinNew, pinSet, pinGetRef]

theorem pinGetRef_ignores_hook {α : Type} (v : α) :
    pinGetRef { value := v, hooked := true } = v := rfl

theorem pinIntoInner_ignores_hook {α : Type} (v : α) :
    pinIntoInner { value := v, hooked := true } = v := rfl

theorem unsafeNew_get {α : Type} (v : α) :
    (unsafeNew v).value = v := rfl

theorem unsafeReplace_returns_old {α : Type} (u : UnsafeState α) (v : α) :
    (unsafeReplace u v).1 = u.value := rfl

theorem unsafeReplace_new_value {α : Type} (u : UnsafeState α) (v : α) :
    (unsafeReplace u v).2.value = v := rfl

theorem unsafeReplace_twice {α : Type} (u : UnsafeState α) (v w : α) :
    (unsafeReplace (unsafeReplace u v).2 w).1 = v := rfl

end CellX

/-! ## `collx.x` — sorted-map/set scan and insertion helpers -/

namespace CollX

def keysOf : List (Int × Int) → List Int
  | [] => []
  | e :: es => e.1 :: keysOf es

def lowerBound (k : Int) : List (Int × Int) → Option (Int × Int)
  | [] => none
  | e :: es => if k ≤ e.1 then some e else lowerBound k es

def upperBound (k : Int) : List (Int × Int) → Option (Int × Int)
  | [] => none
  | e :: es => if k < e.1 then some e else upperBound k es

theorem lowerBound_some_spec (k : Int) (l : List (Int × Int))
    (e : Int × Int) (h : lowerBound k l = some e) :
    e ∈ l ∧ k ≤ e.1 := by
  induction l with
  | nil => simp [lowerBound] at h
  | cons x xs ih =>
    unfold lowerBound at h
    by_cases hk : k ≤ x.1
    · simp [hk] at h
      subst h
      exact ⟨by simp, hk⟩
    · simp [hk] at h
      have hrec := ih h
      exact ⟨by simp [hrec.1], hrec.2⟩

theorem lowerBound_none_spec (k : Int) (l : List (Int × Int))
    (h : lowerBound k l = none) :
    ∀ x ∈ l, x.1 < k := by
  induction l with
  | nil => intro x hx; simp at hx
  | cons e es ih =>
    unfold lowerBound at h
    by_cases hk : k ≤ e.1
    · simp [hk] at h
    · simp [hk] at h
      have hrec := ih h
      intro x hx
      simp at hx
      rcases hx with rfl | hx
      · omega
      · exact hrec x hx

theorem lowerBound_exists_some (k : Int) (l : List (Int × Int)) :
    (∃ e, lowerBound k l = some e) ↔ ∃ e ∈ l, k ≤ e.1 := by
  constructor
  · rintro ⟨e, he⟩
    exact ⟨e, (lowerBound_some_spec k l e he).1,
      (lowerBound_some_spec k l e he).2⟩
  · intro h
    induction l with
    | nil => simp at h
    | cons x xs ih =>
      by_cases hk : k ≤ x.1
      · refine ⟨x, ?_⟩
        simp [lowerBound, hk]
      · obtain ⟨e, he, hke⟩ := h
        simp at he
        rcases he with rfl | he
        · omega
        · simp only [lowerBound, if_neg hk]
          exact ih ⟨e, he, hke⟩

theorem upperBound_some_spec (k : Int) (l : List (Int × Int))
    (e : Int × Int) (h : upperBound k l = some e) :
    e ∈ l ∧ k < e.1 := by
  induction l with
  | nil => simp [upperBound] at h
  | cons x xs ih =>
    unfold upperBound at h
    by_cases hk : k < x.1
    · simp [hk] at h
      subst h
      exact ⟨by simp, hk⟩
    · simp [hk] at h
      have hrec := ih h
      exact ⟨by simp [hrec.1], hrec.2⟩

theorem upperBound_none_spec (k : Int) (l : List (Int × Int))
    (h : upperBound k l = none) :
    ∀ x ∈ l, x.1 ≤ k := by
  induction l with
  | nil => intro x hx; simp at hx
  | cons e es ih =>
    unfold upperBound at h
    by_cases hk : k < e.1
    · simp [hk] at h
    · simp [hk] at h
      have hrec := ih h
      intro x hx
      simp at hx
      rcases hx with rfl | hx
      · omega
      · exact hrec x hx

theorem upperBound_exists_some (k : Int) (l : List (Int × Int)) :
    (∃ e, upperBound k l = some e) ↔ ∃ e ∈ l, k < e.1 := by
  constructor
  · rintro ⟨e, he⟩
    have hr := upperBound_some_spec k l e he
    exact ⟨e, hr.1, hr.2⟩
  · intro h
    induction l with
    | nil => simp at h
    | cons x xs ih =>
      by_cases hk : k < x.1
      · refine ⟨x, ?_⟩
        simp [upperBound, hk]
      · obtain ⟨e, he, hke⟩ := h
        simp at he
        rcases he with rfl | he
        · omega
        · simp only [upperBound, if_neg hk]
          exact ih ⟨e, he, hke⟩

theorem lowerBound_append_below (k : Int) (l₁ l₂ : List (Int × Int))
    (hbelow : ∀ x ∈ l₁, x.1 < k) :
    lowerBound k (l₁ ++ l₂) = lowerBound k l₂ := by
  induction l₁ with
  | nil => simp [lowerBound]
  | cons x xs ih =>
    have hx : x.1 < k := hbelow x (by simp)
    have hxs : ∀ y ∈ xs, y.1 < k := fun y hy => hbelow y (by simp [hy])
    have hnot : ¬ k ≤ x.1 := by omega
    simp [lowerBound, hnot, ih hxs]

def inRange (low high : Int) (e : Int × Int) : Bool :=
  decide (low ≤ e.1 ∧ e.1 ≤ high)

def keysInRange (low high : Int) (l : List (Int × Int)) : List (Int × Int) :=
  List.filter (inRange low high) l

theorem keysInRange_mem (low high : Int) (l : List (Int × Int))
    (e : Int × Int) :
    e ∈ keysInRange low high l ↔
      e ∈ l ∧ low ≤ e.1 ∧ e.1 ≤ high := by
  simp [keysInRange, inRange]

theorem keysInRange_length_le (low high : Int) (l : List (Int × Int)) :
    (keysInRange low high l).length ≤ l.length :=
  List.length_filter_le _ _

def isBelow (k : Int) (e : Int × Int) : Bool := decide (e.1 < k)

/-- `collx_sorted_map_split_off` partition: entries `< key` vs entries `>= key`,
modelled as two filtered scans preserving entry order. -/
def splitOffAux (k : Int) (l : List (Int × Int)) :
    List (Int × Int) × List (Int × Int) :=
  (List.filter (isBelow k) l, List.filter (fun e => !isBelow k e) l)

theorem splitOffAux_fst_iff (k : Int) (l : List (Int × Int))
    (e : Int × Int) :
    e ∈ (splitOffAux k l).1 ↔ e ∈ l ∧ e.1 < k := by
  simp [splitOffAux, isBelow]

theorem splitOffAux_snd_iff (k : Int) (l : List (Int × Int))
    (e : Int × Int) :
    e ∈ (splitOffAux k l).2 ↔ e ∈ l ∧ k ≤ e.1 := by
  unfold splitOffAux isBelow
  rw [List.mem_filter]
  constructor
  · rintro ⟨he, hf⟩
    refine ⟨he, ?_⟩
    simp only [Bool.not_eq_true', decide_eq_false_iff_not] at hf
    omega
  · rintro ⟨he, hge⟩
    refine ⟨he, ?_⟩
    simp only [Bool.not_eq_true', decide_eq_false_iff_not]
    omega

theorem splitOffAux_fst_mem (k : Int) (l : List (Int × Int))
    (e : Int × Int) (h : e ∈ (splitOffAux k l).1) :
    e ∈ l ∧ e.1 < k :=
  (splitOffAux_fst_iff k l e).mp h

theorem splitOffAux_snd_mem (k : Int) (l : List (Int × Int))
    (e : Int × Int) (h : e ∈ (splitOffAux k l).2) :
    e ∈ l ∧ k ≤ e.1 :=
  (splitOffAux_snd_iff k l e).mp h

theorem splitOffAux_cover (k : Int) (l : List (Int × Int))
    (e : Int × Int) :
    e ∈ (splitOffAux k l).1 ∨ e ∈ (splitOffAux k l).2 ↔ e ∈ l := by
  by_cases h : e.1 < k
  · rw [or_iff_left]
    · rw [splitOffAux_fst_iff]; simp [h]
    · intro h2
      have hge := (splitOffAux_snd_mem k l e h2).2
      omega
  · rw [or_iff_right]
    · rw [splitOffAux_snd_iff]; simp [h]; omega
    · intro h1
      exact h (splitOffAux_fst_mem k l e h1).2

theorem splitOffAux_lengths (k : Int) (l : List (Int × Int)) :
    (splitOffAux k l).1.length + (splitOffAux k l).2.length = l.length := by
  unfold splitOffAux
  exact filter_not_length_add (isBelow k) l

theorem splitOffAux_left_le (k : Int) (l : List (Int × Int)) :
    (splitOffAux k l).1.length ≤ l.length := by
  have h := splitOffAux_lengths k l
  omega

theorem splitOffAux_right_le (k : Int) (l : List (Int × Int)) :
    (splitOffAux k l).2.length ≤ l.length := by
  have h := splitOffAux_lengths k l
  omega

def assocGet (k : Int) : List (Int × Int) → Option Int
  | [] => none
  | e :: es => if e.1 = k then some e.2 else assocGet k es

def assocSet (k v : Int) : List (Int × Int) → List (Int × Int)
  | [] => [(k, v)]
  | e :: es => if e.1 = k then (k, v) :: es else e :: assocSet k v es

theorem assocGet_some_mem (k : Int) (l : List (Int × Int)) (v : Int)
    (h : assocGet k l = some v) :
    ∃ e ∈ l, e.1 = k := by
  induction l with
  | nil => simp [assocGet] at h
  | cons e es ih =>
    unfold assocGet at h
    by_cases hk : e.1 = k
    · simp [hk] at h
      exact ⟨e, by simp, hk⟩
    · simp [hk] at h
      obtain ⟨x, hx, hkx⟩ := ih h
      exact ⟨x, by simp [hx], hkx⟩

theorem assocGet_set_self (k v : Int) (l : List (Int × Int)) :
    assocGet k (assocSet k v l) = some v := by
  induction l with
  | nil => simp [assocSet, assocGet]
  | cons e es ih =>
    unfold assocSet assocGet
    by_cases h : e.1 = k
    · simp [h]
    · simp [h, ih]

theorem assocGet_set_ne (k k' v : Int) (l : List (Int × Int))
    (hk : k' ≠ k) :
    assocGet k' (assocSet k v l) = assocGet k' l := by
  induction l with
  | nil =>
    have hneq : ¬ k = k' := fun h => hk h.symm
    simp [assocSet, assocGet, hneq]
  | cons e es ih =>
    by_cases h1 : e.1 = k
    · have hneq : ¬ k = k' := fun h => hk h.symm
      simp [assocSet, assocGet, h1, hneq]
    · by_cases h2 : e.1 = k'
      · simp [assocSet, assocGet, h1, h2, hk]
      · simp [assocSet, assocGet, h1, h2, hk, ih]

theorem keysOf_assocSet (k k' v : Int) (l : List (Int × Int)) :
    k' ∈ keysOf (assocSet k v l) ↔ k' = k ∨ k' ∈ keysOf l := by
  induction l with
  | nil => simp [assocSet, keysOf]
  | cons e es ih =>
    unfold assocSet
    by_cases h : e.1 = k
    · simp [h, keysOf]
    · simp [h, keysOf, ih]
      constructor
      · intro hh
        rcases hh with hk | hk | hm
        · exact Or.inr (Or.inl hk)
        · exact Or.inl hk
        · exact Or.inr (Or.inr hm)
      · intro hh
        rcases hh with hk | hk | hm
        · exact Or.inr (Or.inl hk)
        · exact Or.inl hk
        · exact Or.inr (Or.inr hm)

def fromEntries : List (Int × Int) → List (Int × Int)
  | [] => []
  | e :: es => assocSet e.1 e.2 (fromEntries es)

theorem keysOf_fromEntries (l : List (Int × Int)) (k : Int) :
    k ∈ keysOf (fromEntries l) ↔ ∃ e ∈ l, e.1 = k := by
  induction l with
  | nil => simp [fromEntries, keysOf]
  | cons e es ih =>
    unfold fromEntries
    rw [keysOf_assocSet]
    constructor
    · intro h
      rcases h with hk | hk
      · exact ⟨e, by simp, hk.symm⟩
      · obtain ⟨x, hx, hkx⟩ := ih.mp hk
        exact ⟨x, by simp [hx], hkx⟩
    · intro h
      obtain ⟨x, hx, hkx⟩ := h
      simp at hx
      rcases hx with rfl | hx
      · exact Or.inl hkx.symm
      · exact Or.inr (ih.mpr ⟨x, hx, hkx⟩)

def tryInsert (m : List (Int × Int)) (k v : Int) :
    Option Int × List (Int × Int) :=
  match assocGet k m with
  | some old => (some old, m)
  | none => (none, assocSet k v m)

theorem tryInsert_present (m : List (Int × Int)) (k v old : Int)
    (h : assocGet k m = some old) :
    tryInsert m k v = (some old, m) := by
  simp [tryInsert, h]

theorem tryInsert_absent (m : List (Int × Int)) (k v : Int)
    (h : assocGet k m = none) :
    tryInsert m k v = (none, assocSet k v m) := by
  simp [tryInsert, h]

theorem tryInsert_absent_lookup (m : List (Int × Int)) (k v : Int)
    (h : assocGet k m = none) :
    assocGet k (tryInsert m k v).2 = some v := by
  rw [tryInsert_absent m k v h]
  exact assocGet_set_self k v m

theorem tryInsert_absent_preserves (m : List (Int × Int)) (k k' v : Int)
    (h : assocGet k m = none) (hk : k' ≠ k) :
    assocGet k' (tryInsert m k v).2 = assocGet k' m := by
  rw [tryInsert_absent m k v h]
  exact assocGet_set_ne k k' v m hk

theorem tryInsert_present_unchanged (m : List (Int × Int)) (k v : Int)
    (h : ∃ old, assocGet k m = some old) :
    (tryInsert m k v).2 = m := by
  obtain ⟨old, hold⟩ := h
  rw [tryInsert_present m k v old hold]

theorem assocSet_mem_key (k v : Int) (l : List (Int × Int)) :
    ∃ e ∈ assocSet k v l, e.1 = k := by
  induction l with
  | nil => exact ⟨(k, v), by simp [assocSet], rfl⟩
  | cons e es ih =>
    unfold assocSet
    by_cases h : e.1 = k
    · refine ⟨(k, v), ?_, rfl⟩
      simp [h]
    · obtain ⟨x, hx, hkx⟩ := ih
      refine ⟨x, ?_, hkx⟩
      simp [h, hx]

theorem tryInsert_always_has_key (m : List (Int × Int)) (k v : Int) :
    ∃ e ∈ (tryInsert m k v).2, e.1 = k := by
  by_cases h : ∃ old, assocGet k m = some old
  · obtain ⟨old, hold⟩ := h
    rw [tryInsert_present m k v old hold]
    exact assocGet_some_mem k m old hold
  · have hnone : assocGet k m = none := by
      cases hg : assocGet k m with
      | none => rfl
      | some old => exact absurd ⟨old, hg⟩ h
    rw [tryInsert_absent m k v hnone]
    exact assocSet_mem_key k v m

def mapAppend (m : List (Int × Int)) : List (Int × Int) → List (Int × Int)
  | [] => m
  | e :: es => mapAppend (assocSet e.1 e.2 m) es

theorem mapAppend_keys (m other : List (Int × Int)) (k : Int) :
    k ∈ keysOf (mapAppend m other) ↔
      k ∈ keysOf m ∨ k ∈ keysOf other := by
  induction other generalizing m with
  | nil => simp [mapAppend, keysOf]
  | cons e es ih =>
    unfold mapAppend
    rw [ih (assocSet e.1 e.2 m), keysOf_assocSet]
    simp only [keysOf, List.mem_cons]
    constructor
    · intro h
      rcases h with h1 | h2
      · rcases h1 with hk | hm
        · exact Or.inr (Or.inl hk)
        · exact Or.inl hm
      · exact Or.inr (Or.inr h2)
    · intro h
      rcases h with hm | hk | h2
      · exact Or.inl (Or.inr hm)
      · exact Or.inl (Or.inl hk)
      · exact Or.inr h2

theorem mapAppend_single_get (m : List (Int × Int)) (k k' v : Int) :
    assocGet k (mapAppend m [(k', v)]) =
      if k = k' then some v else assocGet k m := by
  have h : mapAppend m [(k', v)] = assocSet k' v m := by
    simp [mapAppend]
  rw [h]
  by_cases hk : k = k'
  · subst hk
    simp [assocGet_set_self]
  · rw [assocGet_set_ne k' k v m hk]
    simp [hk]

def setAdd (x : Int) (s : List Int) : List Int × Bool :=
  if x ∈ s then (s, false) else (x :: s, true)

theorem setAdd_present (x : Int) (s : List Int) (h : x ∈ s) :
    setAdd x s = (s, false) := by
  simp [setAdd, h]

theorem setAdd_absent (x : Int) (s : List Int) (h : x ∉ s) :
    setAdd x s = (x :: s, true) := by
  simp [setAdd, h]

theorem setAdd_flag_true_iff (x : Int) (s : List Int) :
    (setAdd x s).2 = true ↔ x ∉ s := by
  unfold setAdd
  by_cases h : x ∈ s <;> simp [h]

theorem setAdd_flag_false_iff (x : Int) (s : List Int) :
    (setAdd x s).2 = false ↔ x ∈ s := by
  unfold setAdd
  by_cases h : x ∈ s <;> simp [h]

theorem setAdd_mem_self (x : Int) (s : List Int) :
    x ∈ (setAdd x s).1 := by
  unfold setAdd
  by_cases h : x ∈ s <;> simp [h]

theorem setAdd_preserves (x y : Int) (s : List Int) (h : y ∈ s) :
    y ∈ (setAdd x s).1 := by
  unfold setAdd
  by_cases hx : x ∈ s <;> simp [hx, h]

theorem setAdd_mem_iff (x y : Int) (s : List Int) :
    y ∈ (setAdd x s).1 ↔ y ∈ s ∨ y = x := by
  unfold setAdd
  by_cases h : x ∈ s
  · simp only [h, if_true]
    constructor
    · intro hy; exact Or.inl hy
    · intro hh
      rcases hh with hy | hxy
      · exact hy
      · rw [hxy]; exact h
  · simp only [h, if_false]
    constructor
    · intro hy
      rw [List.mem_cons] at hy
      rcases hy with hxy | hys
      · exact Or.inr hxy
      · exact Or.inl hys
    · intro hh
      rw [List.mem_cons]
      rcases hh with hys | hxy
      · exact Or.inr hys
      · exact Or.inl hxy

def setGetOrInsert (s : List Int) (x : Int) : List Int × Int :=
  if x ∈ s then (s, x) else (x :: s, x)

theorem setGetOrInsert_returns (s : List Int) (x : Int) :
    (setGetOrInsert s x).2 = x := by
  unfold setGetOrInsert
  by_cases h : x ∈ s <;> simp [h]

theorem setGetOrInsert_mem (s : List Int) (x : Int) :
    x ∈ (setGetOrInsert s x).1 := by
  unfold setGetOrInsert
  by_cases h : x ∈ s <;> simp [h]

theorem setGetOrInsert_present (s : List Int) (x : Int) (h : x ∈ s) :
    setGetOrInsert s x = (s, x) := by
  simp [setGetOrInsert, h]

theorem setGetOrInsert_absent (s : List Int) (x : Int) (h : x ∉ s) :
    setGetOrInsert s x = (x :: s, x) := by
  simp [setGetOrInsert, h]

def setAppend (s : List Int) : List Int → List Int × Bool
  | [] => (s, false)
  | x :: xs =>
      let r1 := setAdd x s
      let r2 := setAppend r1.1 xs
      (r2.1, r1.2 || r2.2)

theorem setAppend_nil (s : List Int) : setAppend s [] = (s, false) := rfl

theorem setAppend_cons (s : List Int) (x : Int) (xs : List Int) :
    setAppend s (x :: xs) =
      ((setAppend (setAdd x s).1 xs).1,
        (setAdd x s).2 || (setAppend (setAdd x s).1 xs).2) := rfl

theorem setAppend_mem_subset (s other : List Int) (y : Int)
    (h : y ∈ (setAppend s other).1) :
    y ∈ s ∨ y ∈ other := by
  induction other generalizing s with
  | nil =>
    rw [setAppend_nil] at h
    exact Or.inl h
  | cons x xs ih =>
    rw [setAppend_cons] at h
    have hmem := ih (setAdd x s).1 h
    rcases hmem with hm | hm
    · rcases (setAdd_mem_iff x y s).mp hm with hys | hxy
      · exact Or.inl hys
      · exact Or.inr (by simp [hxy])
    · exact Or.inr (by simp [hm])

theorem setAppend_preserves (s other : List Int) (y : Int)
    (h : y ∈ s) : y ∈ (setAppend s other).1 := by
  induction other generalizing s with
  | nil => rw [setAppend_nil]; exact h
  | cons x xs ih =>
    rw [setAppend_cons]
    dsimp only
    apply ih
    exact (setAdd_mem_iff x y s).mpr (Or.inl h)

theorem setAppend_adds (s other : List Int) (y : Int)
    (h : y ∈ other) : y ∈ (setAppend s other).1 := by
  induction other generalizing s with
  | nil => simp at h
  | cons x xs ih =>
    rw [setAppend_cons]
    dsimp only
    rcases List.mem_cons.mp h with hxy | hm
    · rw [hxy]
      exact setAppend_preserves (setAdd x s).1 xs x (setAdd_mem_self x s)
    · exact ih (setAdd x s).1 hm

theorem setAppend_changed_sound (s other : List Int)
    (h : (setAppend s other).2 = true) :
    ∃ x ∈ other, x ∉ s := by
  induction other generalizing s with
  | nil => rw [setAppend_nil] at h; simp at h
  | cons x xs ih =>
    rw [setAppend_cons] at h
    by_cases h1 : (setAdd x s).2 = true
    · have hxns : x ∉ s := (setAdd_flag_true_iff x s).mp h1
      exact ⟨x, by simp, hxns⟩
    · have h1f : (setAdd x s).2 = false := by
        cases hb : (setAdd x s).2 with
        | false => rfl
        | true => exact absurd hb h1
      have h2 : (setAppend (setAdd x s).1 xs).2 = true := by
        rw [h1f] at h
        simpa using h
      obtain ⟨y, hy, hyns⟩ := ih (setAdd x s).1 h2
      refine ⟨y, by simp [hy], ?_⟩
      intro hys
      exact hyns ((setAdd_mem_iff x y s).mpr (Or.inl hys))

theorem setAppend_no_change (s other : List Int)
    (h : (setAppend s other).2 = false) :
    (setAppend s other).1 = s ∧ ∀ x ∈ other, x ∈ s := by
  induction other generalizing s with
  | nil => rw [setAppend_nil]; simp
  | cons x xs ih =>
    rw [setAppend_cons] at h ⊢
    dsimp only at h ⊢
    have h1f : (setAdd x s).2 = false := by
      cases hb : (setAdd x s).2 with
      | false => rfl
      | true => rw [hb] at h; simp at h
    have h2f : (setAppend (setAdd x s).1 xs).2 = false := by
      rw [h1f] at h
      simpa using h
    have hxs : x ∈ s := (setAdd_flag_false_iff x s).mp h1f
    have rsame : (setAdd x s).1 = s :=
      congrArg Prod.fst (setAdd_present x s hxs)
    obtain ⟨hr, hall⟩ := ih (setAdd x s).1 h2f
    constructor
    · exact hr.trans rsame
    · intro y hy
      rcases List.mem_cons.mp hy with hxy | hy
      · rw [hxy]; exact hxs
      · have hy1 := hall y hy
        rcases (setAdd_mem_iff x y s).mp hy1 with hys | hyx
        · exact hys
        · rw [hyx]; exact hxs

end CollX

/-! ## `coll2x.x` — capacity checks, deque range/splice, extract, wrappers -/

namespace Coll2X

def MAX_I64 : Int := 9223372036854775807

/-- Shared capacity check used by deque/heap/map/set reserve helpers in
`coll2x.x`: reject negative `additional` or `len > MAX - additional`. -/
def reserveAccept (len additional : Int) : Bool :=
  decide (¬ additional < 0 ∧ len ≤ MAX_I64 - additional)

def tryReserveResult (len additional : Int) : Option Unit :=
  if reserveAccept len additional then some () else none

def shrinkAccept (minCapacity : Int) : Bool := decide (¬ minCapacity < 0)

theorem reserveAccept_iff (len additional : Int) :
    reserveAccept len additional = true ↔
      0 ≤ additional ∧ len + additional ≤ MAX_I64 := by
  unfold reserveAccept
  simp only [decide_eq_true_iff]
  constructor
  · rintro ⟨h1, h2⟩; omega
  · rintro ⟨h1, h2⟩; omega

theorem reserveAccept_negative_false (len : Int) (additional : Int)
    (h : additional < 0) : reserveAccept len additional = false := by
  unfold reserveAccept
  simp [h]

theorem reserveAccept_overflow_false (len additional : Int)
    (h1 : 0 ≤ additional) (h2 : MAX_I64 < len + additional) :
    reserveAccept len additional = false := by
  unfold reserveAccept
  have hnot : ¬ additional < 0 := by omega
  have hlen : ¬ len ≤ MAX_I64 - additional := by omega
  simp [hnot, hlen]

theorem reserveAccept_boundary (len additional : Int)
    (h1 : 0 ≤ additional) (h2 : len + additional = MAX_I64) :
    reserveAccept len additional = true := by
  rw [reserveAccept_iff]
  omega

theorem tryReserve_some_iff (len additional : Int) :
    tryReserveResult len additional = some () ↔
      0 ≤ additional ∧ len + additional ≤ MAX_I64 := by
  unfold tryReserveResult
  by_cases h : reserveAccept len additional = true
  · have hacc := (reserveAccept_iff len additional).mp h
    simp [h, hacc]
  · have hnacc : ¬ (0 ≤ additional ∧ len + additional ≤ MAX_I64) :=
      fun hp => h ((reserveAccept_iff len additional).mpr hp)
    simp [h, hnacc]

theorem tryReserve_none_iff (len additional : Int) :
    tryReserveResult len additional = none ↔
      additional < 0 ∨ MAX_I64 < len + additional := by
  unfold tryReserveResult
  by_cases h : reserveAccept len additional = true
  · have hacc := (reserveAccept_iff len additional).mp h
    have hnot : ¬ (additional < 0 ∨ MAX_I64 < len + additional) := by omega
    simp [h, hnot]
  · have hnacc : ¬ (0 ≤ additional ∧ len + additional ≤ MAX_I64) :=
      fun hp => h ((reserveAccept_iff len additional).mpr hp)
    have hr : additional < 0 ∨ MAX_I64 < len + additional := by omega
    simp [h, hr]

theorem shrinkAccept_iff (m : Int) :
    shrinkAccept m = true ↔ 0 ≤ m := by
  simp [shrinkAccept]

theorem shrinkAccept_negative_false (m : Int) (h : m < 0) :
    shrinkAccept m = false := by
  simp [shrinkAccept, h]

def dequeRangeList {α : Type} (items : List α) (start stop : Nat) : List α :=
  List.take (stop - start) (List.drop start items)

theorem dequeRangeList_length_le {α : Type} (items : List α) (start stop : Nat) :
    (dequeRangeList items start stop).length ≤ stop - start :=
  List.length_take_le _ _

theorem dequeRangeList_mem {α : Type} (items : List α) (start stop : Nat)
    (x : α) (h : x ∈ dequeRangeList items start stop) : x ∈ items := by
  unfold dequeRangeList at h
  exact mem_of_mem_drop (mem_of_mem_take h)

theorem dequeRangeList_empty_of_ge {α : Type} (items : List α)
    (start stop : Nat) (h : stop ≤ start) :
    dequeRangeList items start stop = [] := by
  unfold dequeRangeList
  have h0 : stop - start = 0 := by omega
  simp [h0]

theorem dequeRangeList_nil_of_start_ge {α : Type} (items : List α)
    (start stop : Nat) (h : items.length ≤ start) :
    dequeRangeList items start stop = [] := by
  unfold dequeRangeList
  simp [List.drop_eq_nil_iff.mpr h]

theorem dequeRangeList_take_self {α : Type} (items : List α) (start : Nat) :
    dequeRangeList items start start = [] := by
  simp [dequeRangeList]

/-- Fixed `coll2x_deque_swap_remove_front`: Rust swaps the indexed element
with the front (when `index != 0`) and then removes the front. -/
def dequeSwapRemoveFrontList {α : Type} (index : Int) (items : List α) :
    Option α × List α :=
  if h : 0 ≤ index ∧ index.toNat < items.length then
    let idx := index.toNat
    let removed := items[idx]'(by omega)
    let rest :=
      if h0 : idx = 0 then List.drop 1 items
      else (List.drop 1 (List.take idx items)) ++
        [items[0]'(by omega)] ++ List.drop (idx + 1) items
    (some removed, rest)
  else (none, items)

theorem dequeSwapRemoveFrontList_none_of_out_of_range {α : Type}
    (index : Int) (items : List α)
    (h : index < 0 ∨ items.length ≤ index.toNat) :
    dequeSwapRemoveFrontList index items = (none, items) := by
  unfold dequeSwapRemoveFrontList
  rw [dif_neg]
  rintro ⟨h0, hlt⟩
  rcases h with hneg | hlen <;> omega

theorem dequeSwapRemoveFrontList_example_two :
    dequeSwapRemoveFrontList 2 [1, 2, 3, 4] = (some 3, [2, 1, 4]) := by decide

theorem dequeSwapRemoveFrontList_example_zero :
    dequeSwapRemoveFrontList 0 [10, 20, 30] = (some 10, [20, 30]) := by decide

theorem dequeSwapRemoveFrontList_length {α : Type} (index : Int) (items : List α)
    (h : 0 ≤ index ∧ index.toNat < items.length) :
    (dequeSwapRemoveFrontList index items).2.length = items.length - 1 := by
  unfold dequeSwapRemoveFrontList
  rw [dif_pos h]
  dsimp only
  by_cases h0 : index.toNat = 0
  · simp [h0]
  · have hpos : 0 < index.toNat := by omega
    have hlt : index.toNat < items.length := h.2
    simp only [h0, dif_neg, not_false_eq_true, List.length_append, List.length_drop,
      List.length_take, List.length_singleton]
    omega

/-- Valid-range model of `coll2x_deque_extend_from_within`: source appends
copies of indices `[start, stop)`; valid range assumes `stop ≤ items.length`. -/
def extendWithinList {α : Type} (items : List α) (start stop : Nat) : List α :=
  items ++ List.take (stop - start) (List.drop start items)

theorem extendWithinList_prefix {α : Type} (items : List α) (start stop : Nat) :
    List.take items.length (extendWithinList items start stop) = items := by
  unfold extendWithinList
  exact List.take_left

theorem extendWithinList_mem {α : Type} (items : List α) (start stop : Nat)
    (x : α) (h : x ∈ extendWithinList items start stop) : x ∈ items := by
  unfold extendWithinList at h
  rw [List.mem_append] at h
  rcases h with h | h
  · exact h
  · exact mem_of_mem_drop (mem_of_mem_take h)

theorem extendWithinList_length {α : Type} (items : List α) (start stop : Nat)
    (hs : start ≤ stop) (he : stop ≤ items.length) :
    (extendWithinList items start stop).length = items.length + (stop - start) := by
  unfold extendWithinList
  simp only [List.length_append, List.length_take, List.length_drop]
  omega

theorem extendWithinList_start_ge_nil {α : Type} (items : List α)
    (start stop : Nat) (h : items.length ≤ start) :
    extendWithinList items start stop = items := by
  unfold extendWithinList
  simp [List.drop_eq_nil_iff.mpr h]

/-- `coll2x_deque_range` valid non-negative range: prefix of the dropped list. -/
def dequeRangeValid {α : Type} (items : List α) (start stop : Nat) : List α :=
  dequeRangeList items start stop

theorem dequeRangeValid_mem {α : Type} (items : List α) (start stop : Nat)
    (x : α) (h : x ∈ dequeRangeValid items start stop) : x ∈ items :=
  dequeRangeList_mem items start stop x h

/-- `coll2x_deque_splice` removed segment and post-splice list for a valid
range `start ≤ stop ≤ items.length`. -/
def spliceRemoved {α : Type} (items : List α) (start stop : Nat) : List α :=
  (List.drop start items).take (stop - start)

def spliceResult {α : Type} (items : List α) (start stop : Nat)
    (replacement : List α) : List α :=
  List.take start items ++ replacement ++ List.drop stop items

theorem spliceRemoved_mem {α : Type} (items : List α) (start stop : Nat)
    (x : α) (h : x ∈ spliceRemoved items start stop) : x ∈ items := by
  unfold spliceRemoved at h
  exact mem_of_mem_drop (mem_of_mem_take h)

theorem spliceRemoved_length {α : Type} (items : List α) (start stop : Nat)
    (hs : start ≤ stop) (he : stop ≤ items.length) :
    (spliceRemoved items start stop).length = stop - start := by
  unfold spliceRemoved
  simp only [List.length_take, List.length_drop]
  omega

theorem spliceResult_length {α : Type} (items : List α) (start stop : Nat)
    (replacement : List α) (hs : start ≤ stop) (he : stop ≤ items.length) :
    (spliceResult items start stop replacement).length =
      start + replacement.length + (items.length - stop) := by
  unfold spliceResult
  simp only [List.length_append, List.length_take, List.length_drop]
  omega

theorem spliceResult_contains_replacement {α : Type} (items : List α)
    (start stop : Nat) (replacement : List α) (x : α)
    (h : x ∈ replacement) : x ∈ spliceResult items start stop replacement := by
  unfold spliceResult
  simp [h]

theorem spliceResult_contains_prefix {α : Type} (items : List α)
    (start stop : Nat) (replacement : List α) (x : α)
    (h : x ∈ List.take start items) :
    x ∈ spliceResult items start stop replacement := by
  unfold spliceResult
  simp [h]

theorem spliceResult_contains_suffix {α : Type} (items : List α)
    (start stop : Nat) (replacement : List α) (x : α)
    (h : x ∈ List.drop stop items) :
    x ∈ spliceResult items start stop replacement := by
  unfold spliceResult
  simp [h]

theorem splice_drop_drop {α : Type} (items : List α) (start stop : Nat)
    (h : start ≤ stop) :
    List.drop (stop - start) (List.drop start items) = List.drop stop items := by
  rw [List.drop_drop]
  have heq : start + (stop - start) = stop := by omega
  rw [heq]

theorem splice_items_decomposition {α : Type} (items : List α) (start stop : Nat)
    (hs : start ≤ stop) :
    items = List.take start items ++ spliceRemoved items start stop ++
      List.drop stop items := by
  have h1 := (List.take_append_drop start items).symm
  have h2 := (List.take_append_drop (stop - start) (List.drop start items)).symm
  calc
    items = List.take start items ++ List.drop start items := h1
    _ = List.take start items ++
          (spliceRemoved items start stop ++
            List.drop (stop - start) (List.drop start items)) := by
        rw [spliceRemoved, ← h2]
    _ = List.take start items ++ spliceRemoved items start stop ++
          List.drop stop items := by
        rw [splice_drop_drop items start stop hs]
        exact (List.append_assoc _ _ _).symm

/-- `coll2x_map_get_disjoint_mut`: look up each requested key. -/
def mapGetDisjoint (m : List (Int × Int)) (keys : List Int) : List (Option Int) :=
  keys.map (fun k => CollX.assocGet k m)

theorem mapGetDisjoint_length (m : List (Int × Int)) (keys : List Int) :
    (mapGetDisjoint m keys).length = keys.length := by
  simp [mapGetDisjoint]

theorem mapGetDisjoint_getElem? (m : List (Int × Int)) (keys : List Int)
    (i : Nat) :
    (mapGetDisjoint m keys)[i]? = (keys[i]?).map (fun k => CollX.assocGet k m) := by
  unfold mapGetDisjoint
  rw [List.getElem?_map]

theorem mapGetDisjoint_some_iff (m : List (Int × Int)) (keys : List Int)
    (i : Nat) (k v : Int) (hk : keys[i]? = some k)
    (hget : (mapGetDisjoint m keys)[i]? = some (some v)) :
    CollX.assocGet k m = some v := by
  rw [mapGetDisjoint_getElem?] at hget
  rw [hk] at hget
  simpa using hget

/-- `coll2x_map_extract_if`: entries satisfying the predicate vs kept entries. -/
def extractIfRemoved (p : Int → Int → Bool) (l : List (Int × Int)) :
    List (Int × Int) :=
  List.filter (fun e => p e.1 e.2) l

def extractIfKept (p : Int → Int → Bool) (l : List (Int × Int)) :
    List (Int × Int) :=
  List.filter (fun e => !p e.1 e.2) l

theorem extractIfRemoved_mem (p : Int → Int → Bool) (l : List (Int × Int))
    (e : Int × Int) :
    e ∈ extractIfRemoved p l ↔ e ∈ l ∧ p e.1 e.2 = true := by
  simp [extractIfRemoved]

theorem extractIfKept_mem (p : Int → Int → Bool) (l : List (Int × Int))
    (e : Int × Int) :
    e ∈ extractIfKept p l ↔ e ∈ l ∧ p e.1 e.2 = false := by
  simp [extractIfKept]

theorem extractIf_disjoint (p : Int → Int → Bool) (l : List (Int × Int))
    (e : Int × Int) :
    ¬(e ∈ extractIfRemoved p l ∧ e ∈ extractIfKept p l) := by
  intro h
  have h1 := (extractIfRemoved_mem p l e).mp h.1
  have h2 := (extractIfKept_mem p l e).mp h.2
  rw [h1.2] at h2
  simp at h2

theorem extractIf_length_partition (p : Int → Int → Bool) (l : List (Int × Int)) :
    (extractIfRemoved p l).length + (extractIfKept p l).length = l.length := by
  unfold extractIfRemoved extractIfKept
  exact filter_not_length_add (fun e : Int × Int => p e.1 e.2) l

/-- `coll2x_vec_peekmut_pop`: empty gives none; otherwise source returns
the last element without removing it (modeled as `List.getLast?`). -/
def vecPeekMutPop {α : Type} (items : List α) : Option α :=
  items.getLast?

theorem vecPeekMutPop_empty {α : Type} :
    vecPeekMutPop ([] : List α) = none := rfl

theorem vecPeekMutPop_nonempty {α : Type} (items : List α)
    (h : items.length ≠ 0) :
    vecPeekMutPop items ≠ none := by
  unfold vecPeekMutPop
  intro hn
  have hnil : items ≠ [] := by
    intro he
    apply h
    simp [he]
  have hsome := (List.getLast?_isSome).mpr hnil
  rw [hn] at hsome
  simp at hsome

theorem vecPeekMutPop_nonempty_some {α : Type} (items : List α)
    (h : items.length ≠ 0) :
    ∃ pre x, items = pre ++ [x] ∧ vecPeekMutPop items = some x := by
  unfold vecPeekMutPop
  have hnil : items ≠ [] := by
    intro he
    apply h
    simp [he]
  have hsome := (List.getLast?_isSome).mpr hnil
  cases hl : items.getLast? with
  | none =>
    rw [hl] at hsome
    simp at hsome
  | some x =>
    obtain ⟨pre, hpre⟩ := List.getLast?_eq_some_iff.mp hl
    refine ⟨pre, x, hpre, ?_⟩
    simpa [hpre] using hl

theorem vecPeekMutPop_mem {α : Type} (items : List α) (x : α)
    (h : vecPeekMutPop items = some x) : x ∈ items := by
  unfold vecPeekMutPop at h
  obtain ⟨pre, hpre⟩ := List.getLast?_eq_some_iff.mp h
  rw [hpre]
  simp

theorem vecPeekMutPop_eq_getLast? {α : Type} (items : List α) :
    vecPeekMutPop items = items.getLast? := rfl

/-- `coll2x_vec_from_parts_in` / `coll2x_vec_into_parts`. -/
structure VecParts (α : Type) where
  items : List α
  capacity : Int

def vecFromPartsIn {α : Type} (items : List α) (cap : Int) : VecParts α :=
  { items := items, capacity := cap }

def vecIntoParts {α : Type} (v : VecParts α) : List α × Int :=
  (v.items, v.capacity)

theorem vecIntoParts_after_fromParts {α : Type} (items : List α) (cap : Int) :
    vecIntoParts (vecFromPartsIn items cap) = (items, cap) := rfl

theorem vecFromPartsIn_capacity {α : Type} (items : List α) (cap : Int) :
    (vecFromPartsIn items cap).capacity = cap := rfl

/-- `coll2x_set_entry` membership answer and wrapper constructors. -/
def setEntry (s : List Int) (x : Int) : Bool := decide (x ∈ s)

theorem setEntry_iff (s : List Int) (x : Int) :
    setEntry s x = true ↔ x ∈ s := by
  simp [setEntry]

structure CursorMut where
  key : Int

structure OccupiedEntry where
  key : Int
  value : Int

structure VacantEntry where
  key : Int

def cursorMutWithMutableKey (cur : CursorMut) (key : Int) : CursorMut :=
  { cur with key := key }

def occupiedNew (key value : Int) : OccupiedEntry :=
  { key := key, value := value }

def vacantNew (key : Int) : VacantEntry := { key := key }

theorem cursorMutWithMutableKey_key (cur : CursorMut) (key : Int) :
    (cursorMutWithMutableKey cur key).key = key := rfl

theorem occupiedNew_fields (key value : Int) :
    (occupiedNew key value).key = key ∧
    (occupiedNew key value).value = value := by
  simp [occupiedNew]

theorem vacantNew_key (key : Int) :
    (vacantNew key).key = key := rfl

/-- No-op wrapper contracts (`coll2x_vec_drain_keep_rest`, allocator queries,
spare-capacity slices, split-at-spare): modelled as identity on the tracked
list/capacity state. -/
def vecDrainAsSlice {α : Type} (items : List α) : List α := items

def vecDrainKeepRest {α : Type} (items : List α) (cap : Int) : List α × Int :=
  (items, cap)

def vecSplitAtSpareMut {α : Type} (items : List α) (cap : Int) :
    (List α × VecParts α) :=
  (items, vecFromPartsIn items cap)

theorem vecDrainKeepRest_preserves {α : Type} (items : List α) (cap : Int) :
    vecDrainKeepRest items cap = (items, cap) := rfl

theorem vecSplitAtSpareMut_fst {α : Type} (items : List α) (cap : Int) :
    (vecSplitAtSpareMut items cap).1 = items := rfl

theorem vecSplitAtSpareMut_snd_items {α : Type} (items : List α) (cap : Int) :
    (vecSplitAtSpareMut items cap).2.items = items := rfl

/-! ### `coll2x_heap_peekmut_pop` / `coll2x_heap_peekmut_refresh` sift-down -/

def heapLeft (parent : Nat) : Nat := parent * 2 + 1
def heapRight (parent : Nat) : Nat := heapLeft parent + 1

/-- Choose the larger child (right on strict tie-breaking `right > left`),
matching the `items[right] > items[left]` test in `coll2x.x`. -/
def heapChild (arr : List Nat) (parent : Nat) : Nat :=
  if heapRight parent < arr.length ∧
      arr.getD (heapRight parent) 0 > arr.getD (heapLeft parent) 0
  then heapRight parent else heapLeft parent

theorem heapChild_lt (arr : List Nat) (parent : Nat)
    (hleft : heapLeft parent < arr.length) :
    heapChild arr parent < arr.length := by
  unfold heapChild
  by_cases hc : heapRight parent < arr.length ∧
      arr.getD (heapRight parent) 0 > arr.getD (heapLeft parent) 0
  · rw [if_pos hc]; exact hc.1
  · rw [if_neg hc]; exact hleft

theorem heapChild_eq_left_or_right (arr : List Nat) (parent : Nat) :
    heapChild arr parent = heapLeft parent ∨
    heapChild arr parent = heapRight parent := by
  unfold heapChild
  by_cases hc : heapRight parent < arr.length ∧
      arr.getD (heapRight parent) 0 > arr.getD (heapLeft parent) 0
  · rw [if_pos hc]; exact Or.inr rfl
  · rw [if_neg hc]; exact Or.inl rfl

theorem heapChild_ge_left (arr : List Nat) (parent : Nat)
    (hleft : heapLeft parent < arr.length)
    (hright : heapRight parent < arr.length) :
    arr.getD (heapLeft parent) 0 ≤ arr.getD (heapChild arr parent) 0 := by
  unfold heapChild
  by_cases hc : heapRight parent < arr.length ∧
      arr.getD (heapRight parent) 0 > arr.getD (heapLeft parent) 0
  · rw [if_pos hc]; exact Nat.le_of_lt hc.2
  · rw [if_neg hc]; exact Nat.le_refl _

theorem heapChild_ge_right (arr : List Nat) (parent : Nat)
    (hleft : heapLeft parent < arr.length)
    (hright : heapRight parent < arr.length) :
    arr.getD (heapRight parent) 0 ≤ arr.getD (heapChild arr parent) 0 := by
  unfold heapChild
  by_cases hc : heapRight parent < arr.length ∧
      arr.getD (heapRight parent) 0 > arr.getD (heapLeft parent) 0
  · rw [if_pos hc]; exact Nat.le_refl _
  · rw [if_neg hc]
    have hnotgt : ¬ arr.getD (heapRight parent) 0 >
        arr.getD (heapLeft parent) 0 := fun hgt => hc ⟨hright, hgt⟩
    omega

/-- Fueled sift-down loop used by `coll2x_heap_peekmut_pop`: carry `last`
down the tree, moving the larger child up, then place `last` at the final
parent slot. -/
def heapSiftLoop (arr : List Nat) (parent : Nat) (last : Nat) (fuel : Nat) :
    List Nat :=
  match fuel with
  | 0 => arr.set parent last
  | fuel + 1 =>
    if heapLeft parent < arr.length then
      let child := heapChild arr parent
      if arr.getD child 0 > last then
        heapSiftLoop (arr.set parent (arr.getD child 0)) child last fuel
      else arr.set parent last
    else arr.set parent last

theorem heapSiftLoop_zero (arr : List Nat) (parent last : Nat) :
    heapSiftLoop arr parent last 0 = arr.set parent last := rfl

theorem heapSiftLoop_succ_noleft (arr : List Nat) (parent last fuel : Nat)
    (hleft : ¬ heapLeft parent < arr.length) :
    heapSiftLoop arr parent last (fuel + 1) = arr.set parent last := by
  simp [heapSiftLoop, hleft]

theorem heapSiftLoop_succ_stop (arr : List Nat) (parent last fuel : Nat)
    (hleft : heapLeft parent < arr.length)
    (hstop : ¬ arr.getD (heapChild arr parent) 0 > last) :
    heapSiftLoop arr parent last (fuel + 1) = arr.set parent last := by
  unfold heapSiftLoop
  dsimp only
  rw [if_pos hleft, if_neg hstop]

theorem heapSiftLoop_succ_step (arr : List Nat) (parent last fuel : Nat)
    (hleft : heapLeft parent < arr.length)
    (hgt : arr.getD (heapChild arr parent) 0 > last) :
    heapSiftLoop arr parent last (fuel + 1) =
      heapSiftLoop (arr.set parent (arr.getD (heapChild arr parent) 0))
        (heapChild arr parent) last fuel := by
  conv => lhs; unfold heapSiftLoop; dsimp only
  rw [if_pos hleft, if_pos hgt]

theorem heapSiftLoop_length (arr : List Nat) (parent last fuel : Nat) :
    (heapSiftLoop arr parent last fuel).length = arr.length := by
  induction fuel generalizing arr parent with
  | zero => simp [heapSiftLoop]
  | succ fuel ih =>
    by_cases hleft : heapLeft parent < arr.length
    · by_cases hgt : arr.getD (heapChild arr parent) 0 > last
      · rw [heapSiftLoop_succ_step arr parent last fuel hleft hgt,
          ih (arr.set parent (arr.getD (heapChild arr parent) 0))
            (heapChild arr parent), List.length_set]
      · rw [heapSiftLoop_succ_stop arr parent last fuel hleft hgt,
          List.length_set]
    · rw [heapSiftLoop_succ_noleft arr parent last fuel hleft, List.length_set]

theorem getD_mem_of_lt (arr : List Nat) (i : Nat) (h : i < arr.length) :
    arr.getD i 0 ∈ arr := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]
  simp

theorem heapSiftLoop_mem (arr : List Nat) (parent last fuel x : Nat)
    (h : x ∈ heapSiftLoop arr parent last fuel) :
    x = last ∨ x ∈ arr := by
  induction fuel generalizing arr parent with
  | zero =>
    have hset : x ∈ arr.set parent last := by
      simpa [heapSiftLoop] using h
    rcases List.mem_or_eq_of_mem_set hset with hmem | heq
    · exact Or.inr hmem
    · exact Or.inl heq
  | succ fuel ih =>
    by_cases hleft : heapLeft parent < arr.length
    · by_cases hgt : arr.getD (heapChild arr parent) 0 > last
      · rw [heapSiftLoop_succ_step arr parent last fuel hleft hgt] at h
        have hstep := ih _ _ h
        rcases hstep with heq | hmem
        · exact Or.inl heq
        · rcases List.mem_or_eq_of_mem_set hmem with hmem0 | heq
          · exact Or.inr hmem0
          · right
            have hchild := heapChild_lt arr parent hleft
            have hval := getD_mem_of_lt arr (heapChild arr parent) hchild
            rw [heq]
            exact hval
      · rw [heapSiftLoop_succ_stop arr parent last fuel hleft hgt] at h
        rcases List.mem_or_eq_of_mem_set h with hmem | heq
        · exact Or.inr hmem
        · exact Or.inl heq
    · rw [heapSiftLoop_succ_noleft arr parent last fuel hleft] at h
      rcases List.mem_or_eq_of_mem_set h with hmem | heq
      · exact Or.inr hmem
      · exact Or.inl heq

def heapSiftDown (arr : List Nat) (last : Nat) : List Nat :=
  heapSiftLoop arr 0 last arr.length

theorem heapSiftDown_length (arr : List Nat) (last : Nat) :
    (heapSiftDown arr last).length = arr.length :=
  heapSiftLoop_length arr 0 last arr.length

theorem heapSiftDown_mem (arr : List Nat) (last x : Nat)
    (h : x ∈ heapSiftDown arr last) : x = last ∨ x ∈ arr :=
  heapSiftLoop_mem arr 0 last arr.length x h

/-- `coll2x_heap_peekmut_pop`: empty heap yields none; otherwise return the
head (maximum for a valid heap) and sift the popped tail element down through
the remaining prefix. -/
def heapPeekMutPop (items : List Nat) : Option Nat × List Nat :=
  match items with
  | [] => (none, [])
  | top :: _ =>
    match items.getLast? with
    | none => (some top, [])
    | some last => (some top, heapSiftDown items.dropLast last)

theorem heapPeekMutPop_nil : heapPeekMutPop [] = (none, []) := rfl

theorem heapPeekMutPop_fst_cons (top : Nat) (rest : List Nat) :
    (heapPeekMutPop (top :: rest)).1 = some top := by
  cases hlast : (top :: rest).getLast? with
  | none => simp [heapPeekMutPop, hlast]
  | some last => simp [heapPeekMutPop, hlast]

theorem heapPeekMutPop_snd_cons (top : Nat) (rest : List Nat)
    (last : Nat) (hl : (top :: rest).getLast? = some last) :
    (heapPeekMutPop (top :: rest)).2 =
      heapSiftDown (top :: rest).dropLast last := by
  simp [heapPeekMutPop, hl]

theorem heapPeekMutPop_singleton (x : Nat) :
    heapPeekMutPop [x] = (some x, []) := by
  simp [heapPeekMutPop, heapSiftDown, heapSiftLoop]

theorem heapPeekMutPop_length (items : List Nat) :
    (heapPeekMutPop items).2.length = items.length - 1 := by
  cases items with
  | nil => rfl
  | cons top rest =>
    cases hlast : (top :: rest).getLast? with
    | none =>
      have hnil := List.getLast?_eq_none_iff.mp hlast
      exact False.elim (List.cons_ne_nil top rest hnil)
    | some last =>
      simp [heapPeekMutPop, hlast, heapSiftDown_length]

theorem heapPeekMutPop_snd_mem (items : List Nat) (x : Nat)
    (h : x ∈ (heapPeekMutPop items).2) : x ∈ items := by
  cases items with
  | nil => simp [heapPeekMutPop] at h
  | cons top rest =>
    cases hlast : (top :: rest).getLast? with
    | none => simp [heapPeekMutPop, hlast] at h
    | some last =>
      rw [heapPeekMutPop_snd_cons top rest last hlast] at h
      unfold heapSiftDown at h
      have hm := heapSiftLoop_mem (top :: rest).dropLast 0 last
        (top :: rest).dropLast.length x h
      rcases hm with heq | hdrop
      · rw [heq]
        exact List.mem_of_getLast? hlast
      · have hconcat := List.dropLast_concat_getLast
          (List.cons_ne_nil top rest)
        have hmem : x ∈ (top :: rest).dropLast ++
            [List.getLast (top :: rest) (List.cons_ne_nil top rest)] :=
          List.mem_append_left _ hdrop
        rw [hconcat] at hmem
        exact hmem

theorem heapPeekMutPop_fst_mem (items : List Nat) (top : Nat)
    (h : (heapPeekMutPop items).1 = some top) : top ∈ items := by
  cases items with
  | nil => simp [heapPeekMutPop] at h
  | cons x rest =>
    rw [heapPeekMutPop_fst_cons x rest] at h
    have hx : x = top := by injection h
    subst hx
    simp

theorem heapPeekMutPop_examples :
    heapPeekMutPop [] = (none, []) ∧
    heapPeekMutPop [10] = (some 10, []) ∧
    heapPeekMutPop [4, 3, 2, 1] = (some 4, [3, 1, 2]) ∧
    heapPeekMutPop [5, 4, 3, 2, 1] = (some 5, [4, 2, 3, 1]) ∧
    heapPeekMutPop [10, 5, 8] = (some 10, [8, 5]) ∧
    heapPeekMutPop [10, 5, 8, 1] = (some 10, [8, 5, 1]) ∧
    heapPeekMutPop [9, 8, 7, 6, 5, 4, 3, 2] =
      (some 9, [8, 6, 7, 2, 5, 4, 3]) := by decide

/-- Fueled swap-down loop used by `coll2x_heap_peekmut_refresh`. -/
def heapRefreshLoop (arr : List Nat) (parent : Nat) (fuel : Nat) : List Nat :=
  match fuel with
  | 0 => arr
  | fuel + 1 =>
    if heapLeft parent < arr.length then
      let child := heapChild arr parent
      if arr.getD child 0 > arr.getD parent 0 then
        let nxt := (arr.set parent (arr.getD child 0)).set child
          (arr.getD parent 0)
        heapRefreshLoop nxt child fuel
      else arr
    else arr

def heapPeekMutRefresh (items : List Nat) : List Nat :=
  heapRefreshLoop items 0 items.length

theorem heapRefreshLoop_length (arr : List Nat) (parent fuel : Nat) :
    (heapRefreshLoop arr parent fuel).length = arr.length := by
  induction fuel generalizing arr parent with
  | zero => rfl
  | succ fuel ih =>
    unfold heapRefreshLoop
    by_cases hleft : heapLeft parent < arr.length
    · simp only [hleft, if_true]
      by_cases hgt : arr.getD (heapChild arr parent) 0 > arr.getD parent 0
      · simp only [hgt, if_true]
        rw [ih ((arr.set parent (arr.getD (heapChild arr parent) 0)).set
          (heapChild arr parent) (arr.getD parent 0)) (heapChild arr parent)]
        simp [List.length_set]
      · simp only [hgt, if_false]
    · simp [hleft]

theorem heapRefreshLoop_mem (arr : List Nat) (parent fuel x : Nat)
    (h : x ∈ heapRefreshLoop arr parent fuel) : x ∈ arr := by
  induction fuel generalizing arr parent with
  | zero => exact h
  | succ fuel ih =>
    unfold heapRefreshLoop at h
    by_cases hleft : heapLeft parent < arr.length
    · simp only [hleft, if_true] at h
      by_cases hgt : arr.getD (heapChild arr parent) 0 > arr.getD parent 0
      · simp only [hgt, if_true] at h
        have ih' := ih _ _ h
        rcases List.mem_or_eq_of_mem_set ih' with hmid | heqParentVal
        · rcases List.mem_or_eq_of_mem_set hmid with hin | heqChildVal
          · exact hin
          · have hchild := heapChild_lt arr parent hleft
            have hval := getD_mem_of_lt arr (heapChild arr parent) hchild
            rw [heqChildVal]
            exact hval
        · have hparent : parent < arr.length := by
            unfold heapLeft at hleft; omega
          have hval := getD_mem_of_lt arr parent hparent
          rw [heqParentVal]
          exact hval
      · simp only [hgt, if_false] at h; exact h
    · simp [hleft] at h; exact h

theorem heapPeekMutRefresh_length (items : List Nat) :
    (heapPeekMutRefresh items).length = items.length :=
  heapRefreshLoop_length items 0 items.length

theorem heapPeekMutRefresh_mem (items : List Nat) (x : Nat)
    (h : x ∈ heapPeekMutRefresh items) : x ∈ items :=
  heapRefreshLoop_mem items 0 items.length x h

theorem heapPeekMutRefresh_nil : heapPeekMutRefresh [] = [] := rfl

theorem heapPeekMutRefresh_singleton (x : Nat) :
    heapPeekMutRefresh [x] = [x] := by
  simp [heapPeekMutRefresh, heapRefreshLoop, heapLeft]

theorem heapPeekMutRefresh_examples :
    heapPeekMutRefresh [4, 1, 3] = [4, 1, 3] ∧
    heapPeekMutRefresh [1, 4, 3, 2] = [4, 2, 3, 1] ∧
    heapPeekMutRefresh [2, 1, 5] = [5, 1, 2] := by decide

end Coll2X

/-! ## `layoutx.x` — layout geometry, alignment, repeat and allocator contracts -/

namespace LayoutX

def LAYOUT_MAX : Int := 9223372036854775807

def isPowerOfTwoNat (n : Nat) : Bool :=
  decide (n ≠ 0 ∧ n &&& (n - 1) = 0)

/-- `layoutx_is_power_of_two`: non-positive values are rejected before the
`v & (v - 1) == 0` test. -/
def isPowerOfTwo (v : Int) : Bool :=
  if v ≤ 0 then false else isPowerOfTwoNat v.toNat

theorem isPowerOfTwo_nonpos_false (v : Int) (h : v ≤ 0) :
    isPowerOfTwo v = false := by
  simp [isPowerOfTwo, h]

theorem isPowerOfTwoNat_zero : isPowerOfTwoNat 0 = false := by decide

theorem isPowerOfTwoNat_one : isPowerOfTwoNat 1 = true := by decide

theorem isPowerOfTwoNat_two : isPowerOfTwoNat 2 = true := by decide

theorem isPowerOfTwoNat_four : isPowerOfTwoNat 4 = true := by decide

theorem isPowerOfTwoNat_three : isPowerOfTwoNat 3 = false := by decide

theorem isPowerOfTwoNat_true_ne_zero (n : Nat) (h : isPowerOfTwoNat n = true) :
    n ≠ 0 := by
  unfold isPowerOfTwoNat at h
  have hp := of_decide_eq_true h
  exact hp.1

theorem isPowerOfTwo_one : isPowerOfTwo 1 = true := by decide

theorem isPowerOfTwo_four : isPowerOfTwo 4 = true := by decide

theorem isPowerOfTwo_three : isPowerOfTwo 3 = false := by decide

theorem isPowerOfTwo_neg_one : isPowerOfTwo (-1) = false := by decide

/-- `layoutx_round_up`: value rounded up to the next multiple of `align`. -/
def roundUp (value align : Nat) : Nat :=
  let r := value % align
  if r = 0 then value else value + (align - r)

theorem roundUp_eq_self_of_mod_zero (value align : Nat)
    (h : value % align = 0) : roundUp value align = value := by
  simp [roundUp, h]

theorem roundUp_mod_align (value align : Nat) (h : 0 < align) :
    roundUp value align % align = 0 := by
  unfold roundUp
  by_cases hr : value % align = 0
  · simp [hr]
  · have hlt : align - value % align < align := by
      have := Nat.mod_lt value h
      omega
    have hsum : value % align + (align - value % align) = align := by
      have := Nat.mod_lt value h
      omega
    simp only [hr, if_false]
    rw [Nat.add_mod, Nat.mod_eq_of_lt hlt, hsum, Nat.mod_self]

theorem roundUp_ge (value align : Nat) : value ≤ roundUp value align := by
  unfold roundUp
  by_cases hr : value % align = 0 <;> simp [hr] <;> omega

theorem roundUp_le_add (value align : Nat) :
    roundUp value align ≤ value + align := by
  unfold roundUp
  by_cases hr : value % align = 0 <;> simp [hr] <;> omega

theorem roundUp_lt_add (value align : Nat) (h : 0 < align) :
    roundUp value align < value + align := by
  unfold roundUp
  by_cases hr : value % align = 0
  · simp [hr]; omega
  · simp [hr]
    have := Nat.mod_lt value h
    omega

theorem roundUp_zero (align : Nat) : roundUp 0 align = 0 := by
  simp [roundUp]

theorem roundUp_idempotent (value align : Nat) (h : 0 < align) :
    roundUp (roundUp value align) align = roundUp value align :=
  roundUp_eq_self_of_mod_zero _ _ (roundUp_mod_align value align h)

theorem roundUp_eq_of_mod_eq (v w align : Nat)
    (h : v % align = w % align) (hpos : 0 < align) :
    roundUp v align - v = roundUp w align - w := by
  unfold roundUp
  rw [h]
  by_cases hr : w % align = 0 <;> simp [hr]

def paddingNeededFor (value align : Nat) : Nat :=
  if align = 0 then 0 else if value % align = 0 then 0 else align - value % align

theorem roundUp_eq_add_padding (value align : Nat) (h : 0 < align) :
    roundUp value align = value + paddingNeededFor value align := by
  unfold roundUp paddingNeededFor
  have hnz : align ≠ 0 := by omega
  by_cases hr : value % align = 0 <;> simp [hnz, hr]

theorem paddingNeededFor_lt_align (value align : Nat) (h : 0 < align) :
    paddingNeededFor value align < align := by
  unfold paddingNeededFor
  have hnz : align ≠ 0 := by omega
  by_cases hr : value % align = 0
  · simp [hnz, hr]; omega
  · simp [hnz, hr]
    have := Nat.mod_lt value h
    omega

theorem paddingNeededFor_zero_iff (value align : Nat) (h : 0 < align) :
    paddingNeededFor value align = 0 ↔ value % align = 0 := by
  unfold paddingNeededFor
  have hnz : align ≠ 0 := by omega
  by_cases hr : value % align = 0
  · simp [hnz, hr]
  · simp [hnz, hr]
    have := Nat.mod_lt value h
    omega

structure Layout where
  size : Nat
  align : Nat

/-- `layoutx_pad_to_align`. -/
def padToAlign (l : Layout) : Layout :=
  { l with size := roundUp l.size l.align }

theorem padToAlign_align (l : Layout) : (padToAlign l).align = l.align := rfl

theorem padToAlign_ge (l : Layout) : l.size ≤ (padToAlign l).size :=
  roundUp_ge l.size l.align

theorem padToAlign_size_mod (l : Layout) (h : 0 < l.align) :
    (padToAlign l).size % l.align = 0 :=
  roundUp_mod_align l.size l.align h

theorem padToAlign_idempotent (l : Layout) (h : 0 < l.align) :
    padToAlign (padToAlign l) = padToAlign l := by
  unfold padToAlign
  simp only
  rw [roundUp_idempotent _ _ h]

theorem padToAlign_size_zero (l : Layout) (h : l.size = 0) :
    (padToAlign l).size = 0 := by
  simp [padToAlign, h, roundUp]

/-- `layoutx_from_size_align` acceptance condition (alignment power of two,
non-negative size, and size rounded up to alignment <= isize::MAX). -/
def fromSizeAlignAccept (size align : Int) : Bool :=
  isPowerOfTwo align &&
  decide (0 ≤ size) &&
  decide (size ≤ LAYOUT_MAX - (align - 1))

def fromSizeAlign (size align : Int) : Option Layout :=
  if fromSizeAlignAccept size align = true then
    some { size := size.toNat, align := align.toNat }
  else none

theorem fromSizeAlign_invalid_align_none (size align : Int)
    (h : isPowerOfTwo align = false) :
    fromSizeAlign size align = none := by
  unfold fromSizeAlign fromSizeAlignAccept
  simp [h]

theorem fromSizeAlign_negative_size_none (size align : Int)
    (h : size < 0) :
    fromSizeAlign size align = none := by
  unfold fromSizeAlign fromSizeAlignAccept
  have hneg : ¬ (0 ≤ size) := by omega
  simp [hneg]

theorem fromSizeAlign_overflow_none (size align : Int)
    (h : LAYOUT_MAX - (align - 1) < size) :
    fromSizeAlign size align = none := by
  unfold fromSizeAlign fromSizeAlignAccept
  have hov : ¬ (size ≤ LAYOUT_MAX - (align - 1)) := by omega
  simp [hov]

theorem fromSizeAlign_accept_iff (size align : Int) :
    (∃ l, fromSizeAlign size align = some l) ↔
      isPowerOfTwo align = true ∧ 0 ≤ size ∧
        size ≤ LAYOUT_MAX - (align - 1) := by
  unfold fromSizeAlign fromSizeAlignAccept
  by_cases h : isPowerOfTwo align = true ∧ 0 ≤ size ∧
      size ≤ LAYOUT_MAX - (align - 1)
  · have hb : (isPowerOfTwo align && decide (0 ≤ size) &&
        decide (size ≤ LAYOUT_MAX - (align - 1))) = true := by
      rcases h with ⟨h1, h2, h3⟩
      simp [h1, h2, h3]
    simp [hb, h]
  · have hb : (isPowerOfTwo align && decide (0 ≤ size) &&
        decide (size ≤ LAYOUT_MAX - (align - 1))) = false := by
      have hn : ¬ (isPowerOfTwo align = true ∧ 0 ≤ size ∧
          size ≤ LAYOUT_MAX - (align - 1)) := h
      by_cases h1 : isPowerOfTwo align = true
      · by_cases h2 : 0 ≤ size
        · have h3 : ¬ size ≤ LAYOUT_MAX - (align - 1) := by
            intro h3; exact hn ⟨h1, h2, h3⟩
          simp [h1, h2, h3]
        · simp [h1, h2]
      · simp [h1]
    simp [hb, h]

theorem fromSizeAlign_accept_example : fromSizeAlignAccept 16 8 = true := by decide

theorem fromSizeAlign_reject_align_three : fromSizeAlignAccept 16 3 = false := by decide

theorem fromSizeAlign_reject_negative_size :
    fromSizeAlignAccept (-1) 8 = false := by decide

theorem fromSizeAlign_some_size_eq (size align : Int) (l : Layout)
    (h : fromSizeAlign size align = some l) (hsize : 0 ≤ size) :
    l.size = size.toNat := by
  unfold fromSizeAlign at h
  split at h
  · simp at h; subst h; rfl
  · simp at h

theorem fromSizeAlign_some_align_eq (size align : Int) (l : Layout)
    (h : fromSizeAlign size align = some l) :
    l.align = align.toNat := by
  unfold fromSizeAlign at h
  split at h
  · simp at h; subst h; rfl
  · simp at h

/-- `layoutx_extend`: place `second` at the offset of `first` rounded up to
`second.align`; result alignment is the maximum alignment. -/
def extend (first second : Layout) : Layout × Nat :=
  let offset := roundUp first.size second.align
  ({ size := offset + second.size, align := max first.align second.align }, offset)

theorem extend_align_eq_max (first second : Layout) :
    (extend first second).1.align = max first.align second.align := rfl

theorem extend_size_eq (first second : Layout) :
    (extend first second).1.size =
      roundUp first.size second.align + second.size := rfl

theorem extend_offset_eq (first second : Layout) :
    (extend first second).2 = roundUp first.size second.align := rfl

theorem extend_offset_ge_first (first second : Layout) :
    first.size ≤ (extend first second).2 := by
  simp [extend, roundUp_ge]

theorem extend_offset_mod_second (first second : Layout) (h : 0 < second.align) :
    (extend first second).2 % second.align = 0 := by
  simp [extend, roundUp_mod_align _ _ h]

theorem extend_offset_eq_size_of_aligned (first second : Layout)
    (h : first.size % second.align = 0) :
    (extend first second).2 = first.size := by
  simp [extend, roundUp_eq_self_of_mod_zero _ _ h]

theorem extend_total_ge_second (first second : Layout) :
    second.size ≤ (extend first second).1.size := by
  simp [extend]

theorem extend_total_ge_first (first second : Layout) :
    first.size ≤ (extend first second).1.size := by
  have hoff := extend_offset_ge_first first second
  simp [extend] at hoff ⊢
  omega

theorem extend_offset_le_total (first second : Layout) :
    (extend first second).2 ≤ (extend first second).1.size := by
  simp [extend]

theorem extend_padding_lt (first second : Layout) (h : 0 < second.align) :
    (extend first second).2 - first.size < second.align := by
  simp [extend]
  have hpad := roundUp_eq_add_padding first.size second.align h
  have hlt := paddingNeededFor_lt_align first.size second.align h
  rw [hpad]
  omega

/-- `layoutx_repeat` layout geometry for `count` copies. -/
def repeatLayout (l : Layout) (count : Nat) : Layout × Nat :=
  let stride := roundUp l.size l.align
  if count = 0 then
    ({ size := 0, align := l.align }, stride)
  else
    ({ size := stride * (count - 1) + l.size, align := l.align }, stride)

theorem repeatLayout_zero (l : Layout) :
    (repeatLayout l 0).1.size = 0 ∧
    (repeatLayout l 0).1.align = l.align ∧
    (repeatLayout l 0).2 = roundUp l.size l.align := by
  simp [repeatLayout]

theorem repeatLayout_one (l : Layout) :
    (repeatLayout l 1).1.size = l.size ∧
    (repeatLayout l 1).1.align = l.align := by
  simp [repeatLayout]

theorem repeatLayout_two (l : Layout) :
    (repeatLayout l 2).1.size = roundUp l.size l.align + l.size := by
  simp [repeatLayout]

theorem repeatLayout_stride_ge_size (l : Layout) :
    l.size ≤ (repeatLayout l 1).2 := by
  simp [repeatLayout, roundUp_ge]

theorem repeatLayout_stride_mod (l : Layout) (h : 0 < l.align) :
    (repeatLayout l 0).2 % l.align = 0 := by
  simp [repeatLayout, roundUp_mod_align _ _ h]

theorem repeatLayout_total_le (l : Layout) (count : Nat) :
    (repeatLayout l count).1.size ≤ count * roundUp l.size l.align := by
  unfold repeatLayout
  by_cases hc : count = 0
  · simp [hc]
  · simp only [hc, if_false]
    have hge : l.size ≤ roundUp l.size l.align := roundUp_ge l.size l.align
    have hcount : count - 1 + 1 = count := by omega
    calc
      roundUp l.size l.align * (count - 1) + l.size
          ≤ roundUp l.size l.align * (count - 1) +
              roundUp l.size l.align := by omega
      _ = roundUp l.size l.align * (count - 1 + 1) := by
        rw [Nat.mul_succ]
      _ = roundUp l.size l.align * count := by rw [hcount]
      _ = count * roundUp l.size l.align := by rw [Nat.mul_comm]

theorem repeatLayout_total_mod (l : Layout) (count : Nat)
    (h : 0 < l.align) (hc : count ≠ 0) :
    (repeatLayout l count).1.size % l.align = l.size % l.align := by
  unfold repeatLayout
  simp only [hc, if_false]
  have hsmod : roundUp l.size l.align % l.align = 0 :=
    roundUp_mod_align l.size l.align h
  have hlast : (roundUp l.size l.align * (count - 1)) % l.align = 0 := by
    rw [Nat.mul_mod]
    simp [hsmod]
  rw [Nat.add_mod, hlast, Nat.zero_add, Nat.mod_mod]

/-- `layoutx_array`: eight-byte words. -/
def arrayLayout (count : Nat) : Layout :=
  { size := 8 * count, align := 8 }

theorem arrayLayout_size (count : Nat) :
    (arrayLayout count).size = 8 * count := rfl

theorem arrayLayout_align (count : Nat) :
    (arrayLayout count).align = 8 := rfl

theorem arrayLayout_mod_eight (count : Nat) :
    (arrayLayout count).size % 8 = 0 := by
  unfold arrayLayout
  simp only
  rw [Nat.mul_mod_right]

theorem arrayLayout_zero : (arrayLayout 0).size = 0 := rfl

theorem arrayLayout_mono (a b : Nat) (h : a ≤ b) :
    (arrayLayout a).size ≤ (arrayLayout b).size := by
  simp [arrayLayout]
  omega

/-- `layoutx_adjust_alignment_to` / `layoutx_align_to`: raise alignment to
`max(l.align, align)`; alignment input validity is checked by the caller. -/
def adjustAlignment (l : Layout) (align : Nat) : Layout :=
  { l with align := max l.align align }

def alignTo (l : Layout) (align : Nat) : Layout × Nat :=
  (adjustAlignment l align, l.size)

theorem adjustAlignment_size (l : Layout) (align : Nat) :
    (adjustAlignment l align).size = l.size := rfl

theorem adjustAlignment_align (l : Layout) (align : Nat) :
    (adjustAlignment l align).align = max l.align align := rfl

theorem adjustAlignment_ge_old (l : Layout) (align : Nat) :
    l.align ≤ (adjustAlignment l align).align := by
  rw [adjustAlignment_align]
  exact Nat.le_max_left _ _

theorem adjustAlignment_ge_new (l : Layout) (align : Nat) :
    align ≤ (adjustAlignment l align).align := by
  rw [adjustAlignment_align]
  exact Nat.le_max_right _ _

theorem adjustAlignment_noop_of_le (l : Layout) (align : Nat)
    (h : align ≤ l.align) :
    adjustAlignment l align = l := by
  unfold adjustAlignment
  have hmax : max l.align align = l.align := by omega
  simp [hmax]

theorem alignTo_offset (l : Layout) (align : Nat) :
    (alignTo l align).2 = l.size := rfl

theorem alignTo_size (l : Layout) (align : Nat) :
    (alignTo l align).1.size = l.size := rfl

/-- `layoutx_dangling_ptr`: zero alignment gives null; otherwise the alignment
value itself is the aligned dangling address model. -/
def danglingPtr (align : Int) : Int :=
  if align ≤ 0 then 0 else align

theorem danglingPtr_nonpos (align : Int) (h : align ≤ 0) :
    danglingPtr align = 0 := by
  simp [danglingPtr, h]

theorem danglingPtr_pos (align : Int) (h : 0 < align) :
    danglingPtr align = align := by
  simp [danglingPtr, show ¬ align ≤ 0 by omega]

/-- Allocator API needs/exact checks from `layoutx_allocator_*`. -/
def allocatorAllocateAccept (align : Int) : Bool :=
  decide (0 < align)

def allocatorGrowAccept (oldSize align newSize : Int) : Bool :=
  decide (oldSize ≤ newSize ∧ newSize ≤ LAYOUT_MAX - (align - 1))

def allocatorShrinkAccept (oldSize newSize : Int) : Bool :=
  decide (0 ≤ newSize ∧ newSize ≤ oldSize)

theorem allocatorAllocate_positive (align : Int) (h : 0 < align) :
    allocatorAllocateAccept align = true := by
  simp [allocatorAllocateAccept, h]

theorem allocatorAllocate_nonpos (align : Int) (h : align ≤ 0) :
    allocatorAllocateAccept align = false := by
  simp [allocatorAllocateAccept, show ¬ 0 < align by omega]

theorem allocatorGrow_reject_smaller (oldSize align newSize : Int)
    (h : newSize < oldSize) :
    allocatorGrowAccept oldSize align newSize = false := by
  unfold allocatorGrowAccept
  have hn : ¬ oldSize ≤ newSize := by omega
  simp [hn]

theorem allocatorGrow_reject_overflow (oldSize align newSize : Int)
    (h : LAYOUT_MAX - (align - 1) < newSize) :
    allocatorGrowAccept oldSize align newSize = false := by
  unfold allocatorGrowAccept
  have hn : ¬ newSize ≤ LAYOUT_MAX - (align - 1) := by omega
  simp [hn]

theorem allocatorGrow_accept (oldSize align newSize : Int)
    (h1 : oldSize ≤ newSize)
    (h2 : newSize ≤ LAYOUT_MAX - (align - 1)) :
    allocatorGrowAccept oldSize align newSize = true := by
  simp [allocatorGrowAccept, h1, h2]

theorem allocatorShrink_reject_larger (oldSize newSize : Int)
    (h : oldSize < newSize) :
    allocatorShrinkAccept oldSize newSize = false := by
  unfold allocatorShrinkAccept
  have hn : ¬ newSize ≤ oldSize := by omega
  simp [hn]

theorem allocatorShrink_reject_negative (oldSize newSize : Int)
    (h : newSize < 0) :
    allocatorShrinkAccept oldSize newSize = false := by
  unfold allocatorShrinkAccept
  have hn : ¬ 0 ≤ newSize := by omega
  simp [hn]

theorem allocatorShrink_accept (oldSize newSize : Int)
    (h1 : 0 ≤ newSize) (h2 : newSize ≤ oldSize) :
    allocatorShrinkAccept oldSize newSize = true := by
  simp [allocatorShrinkAccept, h1, h2]

/-- Global alloc-error hook list model (`layoutx_set_alloc_error_hook`,
`layoutx_take_alloc_error_hook`, `layoutx_dispatch_alloc_error`). -/
def setHook {α : Type} (_hooks : List α) (hook : α) : List α := [hook]

def takeHook {α : Type} (hooks : List α) : Option α × List α :=
  match hooks.getLast? with
  | none => (none, hooks)
  | some h => (some h, hooks.dropLast)

def dispatchHook {α : Type} (hooks : List α) : Option α :=
  hooks.getLast?

theorem setHook_length {α : Type} (hooks : List α) (h : α) :
    (setHook hooks h).length = 1 := rfl

theorem setHook_getLast {α : Type} (hooks : List α) (h : α) :
    (setHook hooks h).getLast? = some h := rfl

theorem dispatchHook_setHook {α : Type} (hooks : List α) (h : α) :
    dispatchHook (setHook hooks h) = some h := rfl

theorem dispatchHook_nil {α : Type} :
    dispatchHook ([] : List α) = none := rfl

theorem dispatchHook_some_mem {α : Type} (hooks : List α) (h : α)
    (hh : dispatchHook hooks = some h) : h ∈ hooks := by
  unfold dispatchHook at hh
  obtain ⟨pre, hpre⟩ := List.getLast?_eq_some_iff.mp hh
  rw [hpre]
  simp

theorem dispatchHook_snoc {α : Type} (pre : List α) (h : α) :
    dispatchHook (pre ++ [h]) = some h := by
  unfold dispatchHook
  rw [List.getLast?_append]
  simp

theorem takeHook_nil {α : Type} :
    takeHook ([] : List α) = (none, []) := rfl

theorem takeHook_none_iff {α : Type} (hooks : List α) :
    (takeHook hooks).1 = none ↔ hooks = [] := by
  unfold takeHook
  cases h : hooks.getLast? with
  | none =>
    have hempty : hooks = [] := List.getLast?_eq_none_iff.mp h
    simp [hempty]
  | some x =>
    have hne : hooks ≠ [] := by
      intro he
      rw [he] at h
      simp at h
    simp [hne]

theorem takeHook_some_removes_last {α : Type} (pre : List α) (h : α) :
    takeHook (pre ++ [h]) = (some h, pre) := by
  unfold takeHook
  rw [List.getLast?_append]
  simp [List.dropLast_concat]

end LayoutX

/-! ## `memaux.x` — Alignment arithmetic, MaybeUninit tracking, swap/take/replace -/

namespace MemAuxX

/-- `memaux_is_valid_alignment`: positive power of two. -/
def isValidAlignment (v : Int) : Bool := LayoutX.isPowerOfTwo v

theorem isValidAlignment_iff (v : Int) :
    isValidAlignment v = true ↔
      0 < v ∧ LayoutX.isPowerOfTwoNat v.toNat = true := by
  unfold isValidAlignment LayoutX.isPowerOfTwo
  by_cases h : v ≤ 0
  · rw [if_pos h]
    constructor
    · intro hf; simp at hf
    · intro hp; omega
  · rw [if_neg h]
    constructor
    · intro hp; exact ⟨by omega, hp⟩
    · intro hp; exact hp.2

def alignmentNew (v : Int) : Option Int :=
  if isValidAlignment v then some v else none

theorem alignmentNew_some_iff (v : Int) :
    alignmentNew v = some v ↔ isValidAlignment v = true := by
  unfold alignmentNew; split <;> simp_all

theorem alignmentNew_nonpos_none (v : Int) (h : v ≤ 0) :
    alignmentNew v = none := by
  have hv := LayoutX.isPowerOfTwo_nonpos_false v h
  simp [alignmentNew, isValidAlignment, hv]

theorem alignmentNew_accepts_one : alignmentNew 1 = some 1 := by decide

theorem alignmentNew_accepts_eight : alignmentNew 8 = some 8 := by decide

theorem alignmentNew_rejects_three : alignmentNew 3 = none := by decide

theorem alignmentNew_rejects_zero : alignmentNew 0 = none := by decide

theorem alignmentNew_rejects_negative : alignmentNew (-4) = none := by decide

def alignmentMin : Int := 1

theorem alignmentMin_valid : isValidAlignment alignmentMin = true := by decide

def alignmentMask (a : Int) : Int := a - 1

theorem alignmentMask_lt (a : Int) (h : 0 < a) : alignmentMask a < a := by
  simp [alignmentMask]; omega

theorem alignmentMask_one : alignmentMask 1 = 0 := by decide

def log2Aux : Nat → Nat → Nat
  | 0, _ => 0
  | fuel + 1, n =>
      if n ≤ 1 then 0
      else log2Aux fuel (n / 2) + 1

/-- `memaux_alignment_log2` (for valid powers of two). -/
def alignmentLog2 (a : Nat) : Nat := log2Aux 64 a

theorem alignmentLog2_one : alignmentLog2 1 = 0 := by
  simp [alignmentLog2, log2Aux]

theorem alignmentLog2_two : alignmentLog2 2 = 1 := by
  simp [alignmentLog2, log2Aux]

theorem alignmentLog2_four : alignmentLog2 4 = 2 := by
  simp [alignmentLog2, log2Aux]

theorem alignmentLog2_eight : alignmentLog2 8 = 3 := by
  simp [alignmentLog2, log2Aux]

def alignmentOfValue : Int := 1

theorem alignmentOfValue_valid : isValidAlignment alignmentOfValue = true := by decide

/-! ### MaybeUninit initialized/uninitialized tracking -/

def muNew {α : Type} (v : α) : Option α := some v
def muUninit {α : Type} : Option α := none
def muZeroed {α : Type} : Option α := none
def muWrite {α : Type} (_slot : Option α) (v : α) : Option α := some v
def muRead {α : Type} (slot : Option α) : Option α := slot
def muReadState {α : Type} (slot : Option α) : Option α × Option α := (slot, none)
def muDrop {α : Type} (_slot : Option α) : Option α := none

theorem muUninit_none {α : Type} : (muUninit : Option α) = none := rfl

theorem muZeroed_none {α : Type} : (muZeroed : Option α) = none := rfl

theorem muNew_read {α : Type} (v : α) :
    muRead (muNew v) = some v := rfl

theorem muWrite_read {α : Type} (c : Option α) (v : α) :
    muRead (muWrite c v) = some v := rfl

theorem muRead_uninit {α : Type} :
    muRead (muUninit : Option α) = none := rfl

theorem muReadState_clears {α : Type} (slot : Option α) :
    (muReadState slot).2 = none := rfl

theorem muReadState_returns {α : Type} (slot : Option α) :
    (muReadState slot).1 = slot := rfl

theorem muReadState_twice_none {α : Type} (slot : Option α) :
    (muReadState (muReadState slot).2).1 = none := rfl

theorem muReadState_some {α : Type} (v : α) :
    muReadState (some v) = (some v, none) := rfl

theorem muDrop_none {α : Type} (slot : Option α) :
    muDrop slot = none := rfl

theorem muWrite_after_drop {α : Type} (slot : Option α) (v : α) :
    muRead (muWrite (muDrop slot) v) = some v := rfl

theorem muWrite_overwrites {α : Type} (old v : α) :
    muWrite (some old) v = some v := rfl

/-! ### ManuallyDrop / MaybeDangling wrappers -/

def mdNew {α : Type} (v : α) : α := v
def mdIntoInner {α : Type} (x : α) : α := x
def mdTake {α : Type} (x : α) : α := x
def mdDrop {α : Type} (x : α) : α := x

theorem mdNew_intoInner {α : Type} (v : α) :
    mdIntoInner (mdNew v) = v := rfl

theorem mdTake_returns {α : Type} (v : α) :
    mdTake (mdNew v) = v := rfl

theorem mdDrop_preserves {α : Type} (v : α) :
    mdDrop v = v := rfl

def danglingNew {α : Type} (v : α) : α := v
def danglingIntoInner {α : Type} (x : α) : α := x
def danglingAsRef {α : Type} (x : α) : α := x
def danglingAsMut {α : Type} (x : α) : α := x

theorem danglingNew_intoInner {α : Type} (v : α) :
    danglingIntoInner (danglingNew v) = v := rfl

theorem danglingAsRef_new {α : Type} (v : α) :
    danglingAsRef (danglingNew v) = v := rfl

theorem danglingAsMut_new {α : Type} (v : α) :
    danglingAsMut (danglingNew v) = v := rfl

/-! ### swap / take / replace -/

def swapFirst {α : Type} : List α → List α → List α × List α
  | x :: xs, y :: ys => (y :: xs, x :: ys)
  | a, b => (a, b)

theorem swapFirst_cons {α : Type} (x : α) (xs : List α) (y : α) (ys : List α) :
    swapFirst (x :: xs) (y :: ys) = (y :: xs, x :: ys) := rfl

theorem swapFirst_empty_left {α : Type} (b : List α) :
    swapFirst [] b = ([], b) := rfl

theorem swapFirst_empty_right {α : Type} (a : List α) :
    swapFirst a [] = (a, []) := by
  cases a with
  | nil => rfl
  | cons x xs => simp [swapFirst]

theorem swapFirst_lengths {α : Type} (a b : List α) :
    (swapFirst a b).1.length = a.length ∧
    (swapFirst a b).2.length = b.length := by
  cases a with
  | nil => simp [swapFirst]
  | cons x xs =>
    cases b with
    | nil => simp [swapFirst]
    | cons y ys => simp [swapFirst]

theorem swapFirst_involutive {α : Type} (a b : List α) :
    swapFirst (swapFirst a b).1 (swapFirst a b).2 = (a, b) := by
  cases a with
  | nil => simp [swapFirst]
  | cons x xs =>
    cases b with
    | nil => simp [swapFirst]
    | cons y ys => simp [swapFirst]

theorem swapFirst_union_mem {α : Type} (a b : List α) (x : α) :
    (x ∈ (swapFirst a b).1 ∨ x ∈ (swapFirst a b).2) ↔ x ∈ a ∨ x ∈ b := by
  cases a with
  | nil => simp [swapFirst]
  | cons ya ys =>
    cases b with
    | nil => simp [swapFirst]
    | cons yb yb' =>
      simp [swapFirst]
      constructor
      · intro h
        rcases h with h | h
        · rcases h with rfl | h
          · exact Or.inr (Or.inl rfl)
          · exact Or.inl (Or.inr h)
        · rcases h with rfl | h
          · exact Or.inl (Or.inl rfl)
          · exact Or.inr (Or.inr h)
      · intro h
        rcases h with h | h
        · rcases h with rfl | h
          · exact Or.inr (Or.inl rfl)
          · exact Or.inl (Or.inr h)
        · rcases h with rfl | h
          · exact Or.inl (Or.inl rfl)
          · exact Or.inr (Or.inr h)

def takeSlot {α : Type} (slot : Option α) : Option α × Option α := (slot, none)

theorem takeSlot_old {α : Type} (slot : Option α) :
    (takeSlot slot).1 = slot := rfl

theorem takeSlot_clears {α : Type} (slot : Option α) :
    (takeSlot slot).2 = none := rfl

theorem takeSlot_twice_empty {α : Type} (slot : Option α) :
    (takeSlot (takeSlot slot).2).1 = none := rfl

def replaceSlot {α : Type} (slot : Option α) (v : α) : Option α × Option α :=
  match slot with
  | some old => (some old, some v)
  | none => (none, none)

theorem replaceSlot_some {α : Type} (old v : α) :
    replaceSlot (some old) v = (some old, some v) := rfl

theorem replaceSlot_none {α : Type} (v : α) :
    replaceSlot (none : Option α) v = (none, none) := rfl

theorem replaceSlot_returns_old {α : Type} (slot : Option α) (v : α) :
    (replaceSlot slot v).1 = slot := by
  cases slot <;> rfl

theorem replaceSlot_some_stores {α : Type} (old v : α) :
    (replaceSlot (some old) v).2 = some v ∧
    (replaceSlot (some old) v).1 = some old := by
  simp [replaceSlot]

theorem replaceSlot_none_fails {α : Type} (v : α) :
    replaceSlot (none : Option α) v = (none, none) := rfl

theorem replaceSlot_after_store_returns_stored {α : Type} (old v : α) :
    (replaceSlot (replaceSlot (some old) v).2 v).1 = some v := by
  simp [replaceSlot]

def needsDrop {α : Type} (_x : α) : Bool := false

theorem needsDrop_false {α : Type} (x : α) : needsDrop x = false := rfl

def forgetValue {α : Type} (x : α) : α := x
def dropValue {α : Type} (x : α) : α := x

theorem forgetValue_eq {α : Type} (x : α) : forgetValue x = x := rfl
theorem dropValue_eq {α : Type} (x : α) : dropValue x = x := rfl

end MemAuxX

/-! ## `mem3x.x` — uniform word sizes, Assume flags, DropGuard, metadata -/

namespace Mem3X

def memSizeOf : Nat := 8
def memAlignOf : Nat := 8

theorem memSizeOf_eq_eight : memSizeOf = 8 := rfl
theorem memAlignOf_eq_eight : memAlignOf = 8 := rfl
theorem memSizeOf_mod_eight : memSizeOf % 8 = 0 := by decide
theorem memAlignOf_power_two : LayoutX.isPowerOfTwoNat memAlignOf = true := by decide
theorem memMinAlign_eq_eight : memAlignOf = 8 := rfl

/-- `mem3x_forget_unsized` delegates to the shared `memaux.forget` contract. -/
def forgetUnsized {α : Type} (x : α) : α := MemAuxX.forgetValue x

theorem forgetUnsized_delegates {α : Type} (x : α) :
    forgetUnsized x = MemAuxX.forgetValue x := rfl

theorem forgetUnsized_eq {α : Type} (x : α) : forgetUnsized x = x := rfl

structure Assume where
  alignment : Bool
  lifetimes : Bool
  safety : Bool
  validity : Bool
  deriving DecidableEq

def assumeNothing : Assume :=
  { alignment := false, lifetimes := false, safety := false, validity := false }

def assumeAlignment : Assume :=
  { alignment := true, lifetimes := false, safety := false, validity := false }

def assumeLifetimes : Assume :=
  { alignment := false, lifetimes := true, safety := false, validity := false }

def assumeSafety : Assume :=
  { alignment := false, lifetimes := false, safety := true, validity := false }

def assumeValidity : Assume :=
  { alignment := false, lifetimes := false, safety := false, validity := true }

/-- Rust `Assume::and` combines assumption obligations with bitwise OR. -/
def assumeAnd (a b : Assume) : Assume :=
  { alignment := a.alignment || b.alignment,
    lifetimes := a.lifetimes || b.lifetimes,
    safety := a.safety || b.safety,
    validity := a.validity || b.validity }

def assumeButNot (a b : Assume) : Assume :=
  { alignment := a.alignment && !b.alignment,
    lifetimes := a.lifetimes && !b.lifetimes,
    safety := a.safety && !b.safety,
    validity := a.validity && !b.validity }

/-- Integer bitmask values assigned by the source constructors. -/
def assumeMaskValue (a : Assume) : Nat :=
  (if a.alignment then 1 else 0) + (if a.lifetimes then 2 else 0) +
  (if a.safety then 4 else 0) + (if a.validity then 8 else 0)

theorem assumeNothing_mask : assumeMaskValue assumeNothing = 0 := rfl
theorem assumeAlignment_mask : assumeMaskValue assumeAlignment = 1 := rfl
theorem assumeLifetimes_mask : assumeMaskValue assumeLifetimes = 2 := rfl
theorem assumeSafety_mask : assumeMaskValue assumeSafety = 4 := rfl
theorem assumeValidity_mask : assumeMaskValue assumeValidity = 8 := rfl

theorem assumeAnd_comm (a b : Assume) : assumeAnd a b = assumeAnd b a := by
  cases a; cases b
  simp [assumeAnd, Bool.or_comm]

theorem assumeAnd_idempotent (a : Assume) : assumeAnd a a = a := by
  cases a; simp [assumeAnd]

theorem assumeAnd_nothing_left (a : Assume) :
    assumeAnd assumeNothing a = a := by
  cases a; simp [assumeAnd, assumeNothing]

theorem assumeAnd_nothing_right (a : Assume) :
    assumeAnd a assumeNothing = a := by
  cases a; simp [assumeAnd, assumeNothing]

theorem assumeAnd_assoc (a b c : Assume) :
    assumeAnd (assumeAnd a b) c = assumeAnd a (assumeAnd b c) := by
  cases a; cases b; cases c
  simp [assumeAnd, Bool.or_assoc]

theorem assumeAnd_alignment_safety :
    assumeAnd assumeAlignment assumeSafety =
      { alignment := true, lifetimes := false, safety := true, validity := false } := by
  decide

theorem assumeAnd_alignment_safety_mask :
    assumeMaskValue (assumeAnd assumeAlignment assumeSafety) = 5 := by decide

theorem assumeButNot_self (a : Assume) :
    assumeButNot a a = assumeNothing := by
  cases a; simp [assumeButNot, assumeNothing]

theorem assumeButNot_nothing_right (a : Assume) :
    assumeButNot a assumeNothing = a := by
  cases a; simp [assumeButNot, assumeNothing]

theorem assumeButNot_nothing_left (a : Assume) :
    assumeButNot assumeNothing a = assumeNothing := by
  cases a; simp [assumeButNot, assumeNothing]

theorem bool_or_and_not_self (x y : Bool) : (x || (x && !y)) = x := by
  cases x <;> simp

theorem assumeButNot_subset (a b : Assume) :
    assumeAnd a (assumeButNot a b) = a := by
  cases a; cases b
  simp [assumeAnd, assumeButNot, bool_or_and_not_self]

theorem assumeAlignment_but_not_safety :
    assumeButNot assumeSafety assumeAlignment = assumeSafety := by decide

theorem assumeValidity_but_not_lifetimes :
    assumeButNot assumeValidity assumeLifetimes = assumeValidity := by decide

structure DropGuard (α : Type) where
  value : α
  dismissed : Bool

def dropguardNew {α : Type} (v : α) : DropGuard α :=
  { value := v, dismissed := false }

def dropguardDismiss {α : Type} (g : DropGuard α) : DropGuard α :=
  { g with dismissed := true }

theorem dropguardNew_not_dismissed {α : Type} (v : α) :
    (dropguardNew v).dismissed = false := rfl

theorem dropguardNew_value {α : Type} (v : α) :
    (dropguardNew v).value = v := rfl

theorem dropguardDismiss_sets_true {α : Type} (g : DropGuard α) :
    (dropguardDismiss g).dismissed = true := rfl

theorem dropguardDismiss_preserves_value {α : Type} (g : DropGuard α) :
    (dropguardDismiss g).value = g.value := rfl

theorem dropguardDismiss_idempotent {α : Type} (g : DropGuard α) :
    dropguardDismiss (dropguardDismiss g) = dropguardDismiss g := rfl

/-- `mem3x_maybeuninit_array_assume_init`: read all slots and clear them. -/
def arrayAssumeInit {α : Type} (slots : List (Option α)) :
    List (Option α) × List (Option α) :=
  (slots, slots.map (fun _ => (none : Option α)))

theorem arrayAssumeInit_fst_eq {α : Type} (slots : List (Option α)) :
    (arrayAssumeInit slots).1 = slots := rfl

theorem arrayAssumeInit_lengths {α : Type} (slots : List (Option α)) :
    (arrayAssumeInit slots).1.length = slots.length ∧
    (arrayAssumeInit slots).2.length = slots.length := by
  simp [arrayAssumeInit]

theorem arrayAssumeInit_remaining_none {α : Type} (slots : List (Option α))
    (o : Option α) (h : o ∈ (arrayAssumeInit slots).2) : o = none := by
  unfold arrayAssumeInit at h
  simp only [List.mem_map] at h
  obtain ⟨o0, _, ho0⟩ := h
  rw [← ho0]

theorem arrayAssumeInit_all_some_output_some {α : Type} (slots : List (Option α))
    (hall : ∀ o ∈ slots, ∃ v, o = some v) :
    ∀ o ∈ (arrayAssumeInit slots).1, ∃ v, o = some v := by
  intro o ho
  simp [arrayAssumeInit] at ho
  exact hall o ho

/-- `mem3x_maybeuninit_transpose`: `MaybeUninit<Option<T>> -> Option<MaybeUninit<T>>`. -/
def transposeMaybeUninit {α : Type} (slot : Option (Option α)) : Option (Option α) :=
  match slot with
  | some (some v) => some (some v)
  | _ => none

theorem transposeMaybeUninit_some_some {α : Type} (v : α) :
    transposeMaybeUninit (some (some v)) = some (some v) := rfl

theorem transposeMaybeUninit_some_none {α : Type} :
    transposeMaybeUninit (some (none : Option α)) = none := rfl

theorem transposeMaybeUninit_none {α : Type} :
    transposeMaybeUninit (none : Option (Option α)) = none := rfl

theorem transposeMaybeUninit_isSome_iff {α : Type} (slot : Option (Option α)) :
    (transposeMaybeUninit slot).isSome = true ↔ ∃ v, slot = some (some v) := by
  cases slot with
  | none => simp [transposeMaybeUninit]
  | some inner =>
    cases inner with
    | none => simp [transposeMaybeUninit]
    | some v => simp [transposeMaybeUninit]

structure MirDiscriminant where
  value : Int

/-- Runtime-visible core choice shapes for `mem3x_discriminant_value`'s dynamic
    `is Option` / `is Result` tests; arbitrary user choices are `.other`. -/
inductive DiscriminantChoiceM where
  | optionSome
  | optionNone
  | resultOk
  | resultError
  | other
  deriving DecidableEq, Repr

def discriminantNew (value : Int) : MirDiscriminant := { value := value }

def discriminantOfValue (v : DiscriminantChoiceM) : MirDiscriminant :=
  match v with
  | .optionSome => { value := 0 }
  | .optionNone => { value := 1 }
  | .resultOk => { value := 0 }
  | .resultError => { value := 1 }
  | .other => { value := 0 }

theorem discriminantNew_value (value : Int) :
    (discriminantNew value).value = value := rfl

theorem discriminantOfValue_option_some :
    (discriminantOfValue .optionSome).value = 0 := rfl

theorem discriminantOfValue_option_none :
    (discriminantOfValue .optionNone).value = 1 := rfl

theorem discriminantOfValue_result_ok :
    (discriminantOfValue .resultOk).value = 0 := rfl

theorem discriminantOfValue_result_error :
    (discriminantOfValue .resultError).value = 1 := rfl

/-- Non-Option/Result choices retain the explicit zero fallback. -/
theorem discriminantOfValue_zero :
    (discriminantOfValue .other).value = 0 := rfl

theorem discriminantOfValue_examples :
    (discriminantOfValue .optionSome).value = 0 ∧
    (discriminantOfValue .optionNone).value = 1 ∧
    (discriminantOfValue .resultOk).value = 0 ∧
    (discriminantOfValue .resultError).value = 1 ∧
    (discriminantOfValue .other).value = 0 := by decide

structure DynMeta where
  sizeBytes : Int
  alignBytes : Int

def dynmetaNew (size align : Int) : DynMeta :=
  { sizeBytes := size, alignBytes := align }

def dynmetaSize (m : DynMeta) : Int := m.sizeBytes
def dynmetaAlign (m : DynMeta) : Int := m.alignBytes
def dynmetaLayout (m : DynMeta) : Int × Int := (m.sizeBytes, m.alignBytes)

theorem dynmetaNew_size (size align : Int) :
    dynmetaSize (dynmetaNew size align) = size := rfl

theorem dynmetaNew_align (size align : Int) :
    dynmetaAlign (dynmetaNew size align) = align := rfl

theorem dynmetaNew_layout (size align : Int) :
    dynmetaLayout (dynmetaNew size align) = (size, align) := rfl

theorem discriminantChoiceM_exhaustive (v : DiscriminantChoiceM) :
    v = .optionSome ∨ v = .optionNone ∨ v = .resultOk ∨
    v = .resultError ∨ v = .other := by
  cases v <;> simp

theorem discriminantNew_injective (a b : Int)
    (h : discriminantNew a = discriminantNew b) : a = b := by
  injection h

theorem mirDiscriminant_ext (a b : MirDiscriminant) (h : a.value = b.value) :
    a = b := by
  cases a with
  | mk av =>
    cases b with
    | mk bv =>
      dsimp only at h ⊢
      subst h
      rfl

theorem discriminantOfValue_eq_new (v : DiscriminantChoiceM) :
    discriminantOfValue v =
      discriminantNew (discriminantOfValue v).value := by
  cases v <;> rfl

theorem discriminantOfValue_value_zero_or_one (v : DiscriminantChoiceM) :
    (discriminantOfValue v).value = 0 ∨
    (discriminantOfValue v).value = 1 := by
  cases v <;> decide

theorem discriminantOfValue_value_eq_zero_iff (v : DiscriminantChoiceM) :
    (discriminantOfValue v).value = 0 ↔
      v = .optionSome ∨ v = .resultOk ∨ v = .other := by
  cases v <;> decide

theorem discriminantOfValue_value_eq_one_iff (v : DiscriminantChoiceM) :
    (discriminantOfValue v).value = 1 ↔
      v = .optionNone ∨ v = .resultError := by
  cases v <;> decide

theorem discriminantOfValue_option_result_collision :
    (discriminantOfValue .optionSome).value =
      (discriminantOfValue .resultOk).value ∧
    (discriminantOfValue .optionNone).value =
      (discriminantOfValue .resultError).value ∧
    (discriminantOfValue .optionSome).value =
      (discriminantOfValue .other).value := by
  decide

theorem forgetUnsized_forgetUnsized {α : Type} (x : α) :
    forgetUnsized (forgetUnsized x) = x := rfl

theorem forgetUnsized_comp {α : Type} (x : α) :
    forgetUnsized (forgetUnsized x) = MemAuxX.forgetValue x := rfl

theorem forgetUnsized_after_drop {α : Type} (x : α) :
    forgetUnsized (MemAuxX.dropValue x) = x := rfl

theorem forgetUnsized_dropguardNew {α : Type} (v : α) :
    (forgetUnsized (dropguardNew v)).value = v := rfl

end Mem3X

/-! ## `mirx.x` — MIR instruction builder round-trips -/

namespace MirX

inductive BasicBlock where
  | normal_block (index : Int)
  | cleanup_block (index : Int)

inductive UnwindTerminateReason where
  | abi_reason
  | in_cleanup

structure MirPlace where
  placeName : String
  placeOffset : Int

structure MirOp where
  opcode : String
  target : Int
  value : Int

def mirOp (opcode : String) (target value : Int) : MirOp :=
  { opcode := opcode, target := target, value := value }

/-- `mirx_assume` succeeds for true conditions and rejects false. -/
def mirAssume (condition : Bool) : Option MirOp :=
  if condition then some { opcode := "assume", target := 0, value := 1 } else none

theorem mirAssume_true :
    mirAssume true = some { opcode := "assume", target := 0, value := 1 } := rfl

theorem mirAssume_false : mirAssume false = none := rfl

theorem mirAssume_accepts (condition : Bool) :
    (mirAssume condition).isSome = true ↔ condition = true := by
  cases condition <;> simp [mirAssume]

def basicBlockNormal (index : Int) : BasicBlock := BasicBlock.normal_block index

def basicBlockCleanup (index : Int) : BasicBlock := BasicBlock.cleanup_block index

def basicBlockIndex : BasicBlock → Int
  | BasicBlock.normal_block i => i
  | BasicBlock.cleanup_block i => i

def basicBlockIsNormal : BasicBlock → Bool
  | BasicBlock.normal_block _ => true
  | BasicBlock.cleanup_block _ => false

theorem basicBlockNormal_index (index : Int) :
    basicBlockIndex (basicBlockNormal index) = index := rfl

theorem basicBlockCleanup_index (index : Int) :
    basicBlockIndex (basicBlockCleanup index) = index := rfl

theorem basicBlockNormal_isNormal (index : Int) :
    basicBlockIsNormal (basicBlockNormal index) = true := rfl

theorem basicBlockCleanup_notNormal (index : Int) :
    basicBlockIsNormal (basicBlockCleanup index) = false := rfl

theorem basicBlockNormal_ne_cleanup (i j : Int) :
    BasicBlock.normal_block i ≠ BasicBlock.cleanup_block j := by
  intro h; cases h

def mirCall (target fn : Int) : MirOp := mirOp "call" target fn
def mirCastPtrToPtr (target value : Int) : MirOp := mirOp "cast_ptr_to_ptr" target value
def mirCastTransmute (target value : Int) : MirOp := mirOp "cast_transmute" target value
def mirCastUnsize (target value : Int) : MirOp := mirOp "cast_unsize" target value
def mirChecked (target value : Int) : MirOp := mirOp "checked" target value
def mirDiscriminant (target value : Int) : MirOp := mirOp "discriminant" target value
def mirDrop (target value : Int) : MirOp := mirOp "drop" target value
def mirField (target field : Int) : MirOp := mirOp "field" target field
def mirGoto (target : Int) : MirOp := mirOp "goto" target 0
def mirMove (target value : Int) : MirOp := mirOp "move" target value
def mirOffset (target value : Int) : MirOp := mirOp "offset" target value
def mirPtrMetadata (target value : Int) : MirOp := mirOp "ptr_metadata" target value
def mirReturnValue (value : Int) : MirOp := mirOp "return" 0 value
def mirReturnTo (target : Int) : MirOp := mirOp "return_to" target 0
def mirReturnToArg (target : Int) : MirOp := mirOp "return_to_arg" target 0
def mirSetDiscriminant (target value : Int) : MirOp := mirOp "set_discriminant" target value
def mirStatic (name : String) : MirOp := mirOp "static" 0 name.length
def mirStaticMut (name : String) : MirOp := mirOp "static_mut" 0 name.length
def mirStorageDead (idx : Int) : MirOp := mirOp "storage_dead" idx 0
def mirStorageLive (idx : Int) : MirOp := mirOp "storage_live" idx 0
def mirTailCall (target fn : Int) : MirOp := mirOp "tail_call" target fn
def mirVariant (target value : Int) : MirOp := mirOp "variant" target value
def mirRaw (opcode : String) : MirOp := mirOp opcode 0 0
def mirPlace (name : String) (offset : Int) : MirPlace :=
  { placeName := name, placeOffset := offset }
def mirrorRustcPeek {α : Type} (v : α) : α := v

theorem mirCall_fields (target fn : Int) :
    (mirCall target fn).opcode = "call" ∧
    (mirCall target fn).target = target ∧
    (mirCall target fn).value = fn := by simp [mirCall, mirOp]

theorem mirCastTransmute_fields (target value : Int) :
    (mirCastTransmute target value).opcode = "cast_transmute" ∧
    (mirCastTransmute target value).target = target ∧
    (mirCastTransmute target value).value = value := by simp [mirCastTransmute, mirOp]

theorem mirCastUnsize_fields (target value : Int) :
    (mirCastUnsize target value).opcode = "cast_unsize" ∧
    (mirCastUnsize target value).target = target ∧
    (mirCastUnsize target value).value = value := by simp [mirCastUnsize, mirOp]

theorem mirChecked_fields (target value : Int) :
    (mirChecked target value).opcode = "checked" ∧
    (mirChecked target value).target = target ∧
    (mirChecked target value).value = value := by simp [mirChecked, mirOp]

theorem mirDiscriminant_fields (target value : Int) :
    (mirDiscriminant target value).opcode = "discriminant" ∧
    (mirDiscriminant target value).target = target ∧
    (mirDiscriminant target value).value = value := by simp [mirDiscriminant, mirOp]

theorem mirDrop_fields (target value : Int) :
    (mirDrop target value).opcode = "drop" ∧
    (mirDrop target value).target = target ∧
    (mirDrop target value).value = value := by simp [mirDrop, mirOp]

theorem mirField_fields (target field : Int) :
    (mirField target field).opcode = "field" ∧
    (mirField target field).target = target ∧
    (mirField target field).value = field := by simp [mirField, mirOp]

theorem mirGoto_fields (target : Int) :
    (mirGoto target).opcode = "goto" ∧
    (mirGoto target).target = target ∧ (mirGoto target).value = 0 := by simp [mirGoto, mirOp]

theorem mirMove_fields (target value : Int) :
    (mirMove target value).opcode = "move" ∧
    (mirMove target value).target = target ∧ (mirMove target value).value = value := by
  simp [mirMove, mirOp]

theorem mirOffset_fields (target value : Int) :
    (mirOffset target value).opcode = "offset" ∧
    (mirOffset target value).target = target ∧ (mirOffset target value).value = value := by
  simp [mirOffset, mirOp]

theorem mirReturnValue_fields (value : Int) :
    (mirReturnValue value).opcode = "return" ∧
    (mirReturnValue value).target = 0 ∧ (mirReturnValue value).value = value := by
  simp [mirReturnValue, mirOp]

theorem mirStatic_length (name : String) :
    (mirStatic name).opcode = "static" ∧
    (mirStatic name).target = 0 ∧ (mirStatic name).value = name.length := by
  simp [mirStatic, mirOp]

theorem mirStorageLive_fields (idx : Int) :
    (mirStorageLive idx).opcode = "storage_live" ∧
    (mirStorageLive idx).target = idx ∧ (mirStorageLive idx).value = 0 := by
  simp [mirStorageLive, mirOp]

theorem mirTailCall_fields (target fn : Int) :
    (mirTailCall target fn).opcode = "tail_call" ∧
    (mirTailCall target fn).target = target ∧ (mirTailCall target fn).value = fn := by
  simp [mirTailCall, mirOp]

theorem mirVariant_fields (target value : Int) :
    (mirVariant target value).opcode = "variant" ∧
    (mirVariant target value).target = target ∧ (mirVariant target value).value = value := by
  simp [mirVariant, mirOp]

theorem mirRaw_fields (opcode : String) :
    (mirRaw opcode).opcode = opcode ∧ (mirRaw opcode).target = 0 ∧
    (mirRaw opcode).value = 0 := by simp [mirRaw, mirOp]

theorem mirPlace_fields (name : String) (offset : Int) :
    (mirPlace name offset).placeName = name ∧
    (mirPlace name offset).placeOffset = offset := by simp [mirPlace]

theorem mirrorRustcPeek_id {α : Type} (v : α) : mirrorRustcPeek v = v := rfl

def mirUnwindTerminateReasonOp (reason : UnwindTerminateReason) : MirOp :=
  match reason with
  | UnwindTerminateReason.abi_reason => mirOp "unwind_terminate_reason" 0 0
  | UnwindTerminateReason.in_cleanup => mirOp "unwind_terminate_reason" 0 1

theorem mirUnwind_abi_value :
    (mirUnwindTerminateReasonOp UnwindTerminateReason.abi_reason).value = 0 := rfl

theorem mirUnwind_cleanup_value :
    (mirUnwindTerminateReasonOp UnwindTerminateReason.in_cleanup).value = 1 := rfl

theorem mirUnwind_opcode (r : UnwindTerminateReason) :
    (mirUnwindTerminateReasonOp r).opcode = "unwind_terminate_reason" := by
  cases r <;> rfl

end MirX

/-! ## `net3x.x` — socket option conversions and IPv6 bit/segment packing -/

namespace Net3X

inductive Shutdown where
  | readShutdown
  | writeShutdown
  | bothShutdown
  deriving DecidableEq

def shutdownCode : Shutdown → Nat
  | Shutdown.readShutdown => 0
  | Shutdown.writeShutdown => 1
  | Shutdown.bothShutdown => 2

theorem shutdownCode_injective {a b : Shutdown}
    (h : shutdownCode a = shutdownCode b) : a = b := by
  cases a <;> cases b <;> simp [shutdownCode] at h ⊢

theorem shutdown_read_ne_write :
    Shutdown.readShutdown ≠ Shutdown.writeShutdown := by decide

theorem shutdown_read_ne_both :
    Shutdown.readShutdown ≠ Shutdown.bothShutdown := by decide

theorem shutdown_write_ne_both :
    Shutdown.writeShutdown ≠ Shutdown.bothShutdown := by decide

/-- Socket option integer-to-boolean conversion (`!= 0`). -/
def optionIntToBool (v : Int) : Bool := v != 0

/-- Boolean-to-socket-option integer conversion (`1` / `0`). -/
def boolToOptionInt (b : Bool) : Int := if b then 1 else 0

theorem optionIntToBool_zero : optionIntToBool 0 = false := by decide

theorem optionIntToBool_one : optionIntToBool 1 = true := by decide

theorem optionIntToBool_neg_one : optionIntToBool (-1) = true := by decide

theorem boolToOptionInt_true : boolToOptionInt true = 1 := rfl

theorem boolToOptionInt_false : boolToOptionInt false = 0 := rfl

theorem optionIntToBool_roundtrip (b : Bool) :
    optionIntToBool (boolToOptionInt b) = b := by
  cases b <;> decide

/-- `net3x_tcp_take_error`: code 0 means "no pending error", non-zero wraps
the code in an error payload. -/
def socketErrorFromCode (code : Int) : Option Int :=
  if code = 0 then none else some code

theorem socketError_zero : socketErrorFromCode 0 = none := rfl

theorem socketError_nonzero (code : Int) (h : code ≠ 0) :
    socketErrorFromCode code = some code := by
  simp [socketErrorFromCode, h]

theorem socketError_isSome_iff (code : Int) :
    (socketErrorFromCode code).isSome = true ↔ code ≠ 0 := by
  unfold socketErrorFromCode
  by_cases h : code = 0 <;> simp [h]

theorem socketError_preserves_code (code : Int)
    (h : socketErrorFromCode code = some code) : code ≠ 0 := by
  intro hz
  subst hz
  simp [socketErrorFromCode] at h

/-- Documented default socket option values returned by `net3x_*`. -/
def tcpTtlDefault : Int := 64
def listenerTtlDefault : Int := 64
def udpTtlDefault : Int := 64
def multicastTtlDefault : Int := 1
def multicastLoopDefault : Bool := true
def broadcastDefault : Bool := false
def listenerOnlyV6Default : Bool := false

theorem tcpTtlDefault_eq : tcpTtlDefault = 64 := rfl
theorem listenerTtlDefault_eq : listenerTtlDefault = 64 := rfl
theorem udpTtlDefault_eq : udpTtlDefault = 64 := rfl
theorem multicastTtlDefault_eq : multicastTtlDefault = 1 := rfl
theorem multicastLoopDefault_true : multicastLoopDefault = true := rfl
theorem broadcastDefault_false : broadcastDefault = false := rfl
theorem listenerOnlyV6Default_false : listenerOnlyV6Default = false := rfl

/-- IPv6 v6-only flowinfo / scope-id stubs are constant zero and setters are
identity on the address. -/
def socketV6Flowinfo {α : Type} (_socket : α) : Int := 0
def socketV6ScopeId {α : Type} (_socket : α) : Int := 0
def socketV6SetFlowinfo {α : Type} (socket : α) (_value : Int) : α := socket
def socketV6SetScopeId {α : Type} (socket : α) (_value : Int) : α := socket

theorem socketV6Flowinfo_zero {α : Type} (socket : α) :
    socketV6Flowinfo socket = 0 := rfl

theorem socketV6ScopeId_zero {α : Type} (socket : α) :
    socketV6ScopeId socket = 0 := rfl

theorem socketV6SetFlowinfo_identity {α : Type} (socket : α) (v : Int) :
    socketV6SetFlowinfo socket v = socket := rfl

theorem socketV6SetScopeId_identity {α : Type} (socket : α) (v : Int) :
    socketV6SetScopeId socket v = socket := rfl

/-- `net3x_ipv6_from_bits`: split two 64-bit words into eight 16-bit segments
from most significant to least significant. -/
def ipv6SegmentsFromBits (high low : Nat) : List Nat :=
  [ (high / 2 ^ 48) % 65536,
    (high / 2 ^ 32) % 65536,
    (high / 2 ^ 16) % 65536,
    high % 65536,
    (low / 2 ^ 48) % 65536,
    (low / 2 ^ 32) % 65536,
    (low / 2 ^ 16) % 65536,
    low % 65536 ]

theorem ipv6SegmentsFromBits_length (high low : Nat) :
    (ipv6SegmentsFromBits high low).length = 8 := rfl

theorem ipv6SegmentsFromBits_bounds (high low seg : Nat)
    (h : seg ∈ ipv6SegmentsFromBits high low) : seg < 65536 := by
  simp [ipv6SegmentsFromBits] at h
  rcases h with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl <;>
    exact Nat.mod_lt _ (by decide)

theorem ipv6SegmentsFromBits_first (high low : Nat) :
    (ipv6SegmentsFromBits high low)[0]? = some ((high / 2 ^ 48) % 65536) := rfl

theorem ipv6SegmentsFromBits_fourth (high low : Nat) :
    (ipv6SegmentsFromBits high low)[3]? = some (high % 65536) := rfl

theorem ipv6SegmentsFromBits_fifth (high low : Nat) :
    (ipv6SegmentsFromBits high low)[4]? = some ((low / 2 ^ 48) % 65536) := rfl

theorem ipv6SegmentsFromBits_last (high low : Nat) :
    (ipv6SegmentsFromBits high low)[7]? = some (low % 65536) := rfl

theorem ipv6SegmentsFromBits_example_one :
    ipv6SegmentsFromBits 1 0 = [0, 0, 0, 1, 0, 0, 0, 0] := by decide

theorem ipv6SegmentsFromBits_example_low_one :
    ipv6SegmentsFromBits 0 1 = [0, 0, 0, 0, 0, 0, 0, 1] := by decide

theorem ipv6SegmentsFromBits_example_ffff :
    ipv6SegmentsFromBits 65535 65535 = [0, 0, 0, 65535, 0, 0, 0, 65535] := by decide

end Net3X

/-! ## `netaddr.x` — address parsing, octet predicates, IPv6 segmentation -/

namespace NetAddrX

def checkOctets : List Int → Option (List Nat)
  | [] => some []
  | v :: vs =>
      if 0 ≤ v ∧ v ≤ 255 then
        match checkOctets vs with
        | some rest => some (v.toNat :: rest)
        | none => none
      else none

theorem checkOctets_map_of_all (parts : List Int)
    (hall : ∀ v ∈ parts, 0 ≤ v ∧ v ≤ 255) :
    checkOctets parts = some (parts.map Int.toNat) := by
  induction parts with
  | nil => rfl
  | cons v vs ih =>
    have hv : 0 ≤ v ∧ v ≤ 255 := hall v (by simp)
    have hvs : ∀ x ∈ vs, 0 ≤ x ∧ x ≤ 255 :=
      fun x hx => hall x (by simp [hx])
    simp [checkOctets, hv, ih hvs]

theorem checkOctets_some_spec (parts : List Int) (out : List Nat)
    (h : checkOctets parts = some out) :
    out = parts.map Int.toNat ∧ ∀ v ∈ parts, 0 ≤ v ∧ v ≤ 255 := by
  induction parts generalizing out with
  | nil =>
    simp [checkOctets] at h
    subst h
    simp
  | cons v vs ih =>
    unfold checkOctets at h
    by_cases hv : 0 ≤ v ∧ v ≤ 255
    · rw [if_pos hv] at h
      cases hrec : checkOctets vs with
      | none => rw [hrec] at h; simp at h
      | some rest =>
        rw [hrec] at h
        simp at h
        subst h
        have hrest := ih rest hrec
        constructor
        · simp [hrest.1]
        · intro x hx
          rw [List.mem_cons] at hx
          rcases hx with rfl | hx
          · exact hv
          · exact hrest.2 x hx
    · rw [if_neg hv] at h
      simp at h

/-- `netaddr_parse_octets` on pre-split integer parts: exactly four in-range
octets. -/
def parseOctets (parts : List Int) : Option (List Nat) :=
  if parts.length = 4 then checkOctets parts else none

theorem parseOctets_some_iff (parts : List Int) (out : List Nat) :
    parseOctets parts = some out ↔
      parts.length = 4 ∧ out = parts.map Int.toNat ∧
        ∀ v ∈ parts, 0 ≤ v ∧ v ≤ 255 := by
  unfold parseOctets
  by_cases hl : parts.length = 4
  · rw [if_pos hl]
    constructor
    · intro h
      have hb := checkOctets_some_spec parts out h
      exact ⟨hl, hb.1, hb.2⟩
    · rintro ⟨_, hout, hall⟩
      rw [hout]
      exact checkOctets_map_of_all parts hall
  · rw [if_neg hl]
    constructor
    · intro h; simp at h
    · rintro ⟨hlen, _⟩; exact absurd hlen hl

theorem parseOctets_wrong_length_none (parts : List Int)
    (h : parts.length ≠ 4) : parseOctets parts = none := by
  unfold parseOctets
  rw [if_neg h]

theorem parseOctets_output_length (parts : List Int) (out : List Nat)
    (h : parseOctets parts = some out) : out.length = 4 := by
  have hspec := (parseOctets_some_iff parts out).mp h
  rw [hspec.2.1, List.length_map, hspec.1]

theorem parseOctets_output_bounds (parts : List Int) (out : List Nat)
    (h : parseOctets parts = some out) :
    ∀ x ∈ out, x ≤ 255 := by
  have hspec := (parseOctets_some_iff parts out).mp h
  intro x hx
  rw [hspec.2.1, List.mem_map] at hx
  obtain ⟨v, hv, rfl⟩ := hx
  have hb := hspec.2.2 v hv
  have hle : v ≤ 255 := hb.2
  have hnonneg : 0 ≤ v := hb.1
  have hnat : (v.toNat : Nat) ≤ 255 := by
    have := Int.toNat_of_nonneg hnonneg
    omega
  exact hnat

theorem parseOctets_reject_negative :
    parseOctets [-1, 0, 0, 0] = none := by decide

theorem parseOctets_reject_256 :
    parseOctets [1, 2, 3, 256] = none := by decide

theorem parseOctets_reject_three :
    parseOctets [1, 2, 3] = none := by decide

theorem parseOctets_accept_localhost :
    parseOctets [127, 0, 0, 1] = some [127, 0, 0, 1] := by decide

/-- IPv4 packing from four bounded octets. -/
def ipv4ToBits4 (a b c d : Nat) : Nat :=
  ((a % 256) * 16777216) + ((b % 256) * 65536) +
  ((c % 256) * 256) + (d % 256)

theorem ipv4ToBits4_lt (a b c d : Nat) :
    ipv4ToBits4 a b c d < 4294967296 := by
  unfold ipv4ToBits4
  have ha : a % 256 < 256 := Nat.mod_lt _ (by decide)
  have hb : b % 256 < 256 := Nat.mod_lt _ (by decide)
  have hc : c % 256 < 256 := Nat.mod_lt _ (by decide)
  have hd : d % 256 < 256 := Nat.mod_lt _ (by decide)
  omega

theorem ipv4ToBits4_max :
    ipv4ToBits4 255 255 255 255 = 4294967295 := by decide

theorem ipv4ToBits4_localhost :
    ipv4ToBits4 127 0 0 1 = 2130706433 := by decide

def byteAt (bits shift : Nat) : Nat := (bits / 2 ^ shift) % 256

theorem byteAt_lt (bits shift : Nat) : byteAt bits shift < 256 :=
  Nat.mod_lt _ (by decide)

def ipv4FromBitsOctets (bits : Nat) : List Nat :=
  [ byteAt bits 24, byteAt bits 16, byteAt bits 8, byteAt bits 0 ]

theorem ipv4FromBitsOctets_length (bits : Nat) :
    (ipv4FromBitsOctets bits).length = 4 := rfl

theorem ipv4FromBitsOctets_bounds (bits x : Nat)
    (h : x ∈ ipv4FromBitsOctets bits) : x < 256 := by
  simp [ipv4FromBitsOctets] at h
  rcases h with rfl | rfl | rfl | rfl <;> exact byteAt_lt bits _

theorem ipv4FromBitsOctets_localhost :
    ipv4FromBitsOctets 2130706433 = [127, 0, 0, 1] := by decide

theorem parseOctets_accept_10 :
    parseOctets [10, 0, 0, 1] = some [10, 0, 0, 1] := by decide

/-- Special IPv4 range predicates over parsed octet lists. -/
def ipv4IsBroadcast : List Nat → Bool
  | [a, b, c, d] => decide (a = 255 ∧ b = 255 ∧ c = 255 ∧ d = 255)
  | _ => false

def ipv4IsPrivate : List Nat → Bool
  | [a, b, _, _] =>
      decide (a = 10 ∨ (a = 172 ∧ 16 ≤ b ∧ b ≤ 31) ∨ (a = 192 ∧ b = 168))
  | _ => false

def ipv4IsLoopback : List Nat → Bool
  | [a, _, _, _] => decide (a = 127)
  | _ => false

def ipv4IsUnspecified : List Nat → Bool
  | [a, b, c, d] => decide (a = 0 ∧ b = 0 ∧ c = 0 ∧ d = 0)
  | _ => false

def ipv4IsLinkLocal : List Nat → Bool
  | [a, b, _, _] => decide (a = 169 ∧ b = 254)
  | _ => false

def ipv4IsMulticast : List Nat → Bool
  | [a, _, _, _] => decide (224 ≤ a ∧ a ≤ 239)
  | _ => false

def ipv4IsDocumentation : List Nat → Bool
  | [a, b, c, _] =>
      decide ((a = 192 ∧ b = 0 ∧ c = 2) ∨
        (a = 198 ∧ b = 51 ∧ c = 100) ∨
        (a = 203 ∧ b = 0 ∧ c = 113))
  | _ => false

def ipv4IsBenchmarking : List Nat → Bool
  | [a, b, _, _] => decide (a = 198 ∧ (b = 18 ∨ b = 19))
  | _ => false

def ipv4IsShared : List Nat → Bool
  | [a, b, _, _] => decide (a = 100 ∧ 64 ≤ b ∧ b ≤ 127)
  | _ => false

def ipv4IsReserved : List Nat → Bool
  | [a, _, _, _] => decide (240 ≤ a)
  | _ => false

def ipv4IsGlobal (o : List Nat) : Bool :=
  !ipv4IsUnspecified o && !ipv4IsLoopback o && !ipv4IsBroadcast o &&
  !ipv4IsMulticast o && !ipv4IsPrivate o && !ipv4IsLinkLocal o &&
  !ipv4IsDocumentation o && !ipv4IsBenchmarking o && !ipv4IsShared o &&
  !ipv4IsReserved o

theorem ipv4_private_not_global (o : List Nat) (h : ipv4IsPrivate o = true) :
    ipv4IsGlobal o = false := by
  unfold ipv4IsGlobal; simp [h]

theorem ipv4_loopback_not_global (o : List Nat) (h : ipv4IsLoopback o = true) :
    ipv4IsGlobal o = false := by
  unfold ipv4IsGlobal; simp [h]

theorem ipv4_broadcast_not_global (o : List Nat) (h : ipv4IsBroadcast o = true) :
    ipv4IsGlobal o = false := by
  unfold ipv4IsGlobal; simp [h]

theorem ipv4_multicast_not_global (o : List Nat) (h : ipv4IsMulticast o = true) :
    ipv4IsGlobal o = false := by
  unfold ipv4IsGlobal; simp [h]

theorem ipv4_unspecified_not_global (o : List Nat)
    (h : ipv4IsUnspecified o = true) : ipv4IsGlobal o = false := by
  unfold ipv4IsGlobal; simp [h]

theorem ipv4_linklocal_not_global (o : List Nat) (h : ipv4IsLinkLocal o = true) :
    ipv4IsGlobal o = false := by
  unfold ipv4IsGlobal; simp [h]

theorem ipv4_documentation_not_global (o : List Nat)
    (h : ipv4IsDocumentation o = true) : ipv4IsGlobal o = false := by
  unfold ipv4IsGlobal; simp [h]

theorem ipv4_benchmarking_not_global (o : List Nat)
    (h : ipv4IsBenchmarking o = true) : ipv4IsGlobal o = false := by
  unfold ipv4IsGlobal; simp [h]

theorem ipv4_shared_not_global (o : List Nat) (h : ipv4IsShared o = true) :
    ipv4IsGlobal o = false := by
  unfold ipv4IsGlobal; simp [h]

theorem ipv4_reserved_not_global (o : List Nat) (h : ipv4IsReserved o = true) :
    ipv4IsGlobal o = false := by
  unfold ipv4IsGlobal; simp [h]

theorem ipv4_private_10 : ipv4IsPrivate [10, 0, 0, 1] = true := by decide
theorem ipv4_private_172_16 : ipv4IsPrivate [172, 16, 0, 1] = true := by decide
theorem ipv4_private_172_31 : ipv4IsPrivate [172, 31, 255, 255] = true := by decide
theorem ipv4_private_172_15_false : ipv4IsPrivate [172, 15, 255, 255] = false := by decide
theorem ipv4_private_172_32_false : ipv4IsPrivate [172, 32, 0, 1] = false := by decide
theorem ipv4_private_192_168 : ipv4IsPrivate [192, 168, 1, 1] = true := by decide
theorem ipv4_private_192_169_false : ipv4IsPrivate [192, 169, 0, 0] = false := by decide
theorem ipv4_loopback_127 : ipv4IsLoopback [127, 0, 0, 1] = true := by decide
theorem ipv4_loopback_126_false : ipv4IsLoopback [126, 255, 255, 255] = false := by decide
theorem ipv4_broadcast_true : ipv4IsBroadcast [255, 255, 255, 255] = true := by decide
theorem ipv4_broadcast_false : ipv4IsBroadcast [255, 255, 255, 254] = false := by decide
theorem ipv4_multicast_224 : ipv4IsMulticast [224, 0, 0, 1] = true := by decide
theorem ipv4_multicast_239 : ipv4IsMulticast [239, 255, 255, 255] = true := by decide
theorem ipv4_multicast_223_false : ipv4IsMulticast [223, 255, 255, 255] = false := by decide
theorem ipv4_multicast_240_false : ipv4IsMulticast [240, 0, 0, 1] = false := by decide
theorem ipv4_shared_100_64 : ipv4IsShared [100, 64, 0, 1] = true := by decide
theorem ipv4_shared_100_127 : ipv4IsShared [100, 127, 255, 255] = true := by decide
theorem ipv4_shared_100_63_false : ipv4IsShared [100, 63, 255, 255] = false := by decide
theorem ipv4_shared_100_128_false : ipv4IsShared [100, 128, 0, 1] = false := by decide
theorem ipv4_documentation_192 : ipv4IsDocumentation [192, 0, 2, 1] = true := by decide
theorem ipv4_documentation_198 : ipv4IsDocumentation [198, 51, 100, 7] = true := by decide
theorem ipv4_documentation_203 : ipv4IsDocumentation [203, 0, 113, 9] = true := by decide
theorem ipv4_benchmarking_18 : ipv4IsBenchmarking [198, 18, 0, 1] = true := by decide
theorem ipv4_benchmarking_19 : ipv4IsBenchmarking [198, 19, 255, 255] = true := by decide
theorem ipv4_benchmarking_20_false : ipv4IsBenchmarking [198, 20, 0, 1] = false := by decide
theorem ipv4_reserved_240 : ipv4IsReserved [240, 0, 0, 1] = true := by decide
theorem ipv4_reserved_239_false : ipv4IsReserved [239, 0, 0, 1] = false := by decide
theorem ipv4_global_8_8_8_8 : ipv4IsGlobal [8, 8, 8, 8] = true := by decide
theorem ipv4_global_10_0_0_1_false : ipv4IsGlobal [10, 0, 0, 1] = false := by decide
theorem ipv4_linklocal_169_254 : ipv4IsLinkLocal [169, 254, 1, 1] = true := by decide
theorem ipv4_linklocal_169_253_false : ipv4IsLinkLocal [169, 253, 1, 1] = false := by decide

/-- Hex segment formatting model: drop leading zero nibbles, keep at least one. -/
def hexNibbles (v : Nat) : List Nat :=
  [ (v / 4096) % 16, (v / 256) % 16, (v / 16) % 16, v % 16 ]

def dropLeadingZeros : List Nat → List Nat
  | [] => []
  | x :: rest => if x = 0 then dropLeadingZeros rest else x :: rest

def hexSegmentDigits (v : Nat) : List Nat :=
  match dropLeadingZeros (hexNibbles v) with
  | [] => [0]
  | d => d

theorem hexNibbles_length (v : Nat) : (hexNibbles v).length = 4 := rfl

theorem hexNibbles_bounds (v d : Nat) (h : d ∈ hexNibbles v) : d < 16 := by
  simp [hexNibbles] at h
  rcases h with rfl | rfl | rfl | rfl <;> exact Nat.mod_lt _ (by decide)

theorem dropLeadingZeros_length_le (l : List Nat) :
    (dropLeadingZeros l).length ≤ l.length := by
  induction l with
  | nil => simp [dropLeadingZeros]
  | cons x xs ih =>
    by_cases hx : x = 0
    · simp [dropLeadingZeros, hx]
      omega
    · simp [dropLeadingZeros, hx]

theorem dropLeadingZeros_mem_sub (l : List Nat) (d : Nat)
    (h : d ∈ dropLeadingZeros l) : d ∈ l := by
  induction l with
  | nil => simp [dropLeadingZeros] at h
  | cons x xs ih =>
    by_cases hx : x = 0
    · simp [dropLeadingZeros, hx] at h
      have hih := ih h
      simp [hih]
    · simp only [dropLeadingZeros, if_neg hx] at h
      exact h

theorem hexSegmentDigits_nonempty (v : Nat) :
    hexSegmentDigits v ≠ [] := by
  unfold hexSegmentDigits
  cases h : dropLeadingZeros (hexNibbles v) with
  | nil => simp [h]
  | cons d rest => simp [h]

theorem hexSegmentDigits_length_le (v : Nat) :
    (hexSegmentDigits v).length ≤ 4 := by
  unfold hexSegmentDigits
  cases h : dropLeadingZeros (hexNibbles v) with
  | nil => simp [h]
  | cons d rest =>
    simp only [h]
    have h1 := dropLeadingZeros_length_le (hexNibbles v)
    rw [h] at h1
    have h2 : (hexNibbles v).length = 4 := hexNibbles_length v
    omega

theorem hexSegmentDigits_bounds (v d : Nat)
    (h : d ∈ hexSegmentDigits v) : d < 16 := by
  unfold hexSegmentDigits at h
  cases hd : dropLeadingZeros (hexNibbles v) with
  | nil =>
    rw [hd] at h
    simp at h
    subst h
    decide
  | cons x xs =>
    rw [hd] at h
    have hdrop : d ∈ dropLeadingZeros (hexNibbles v) := by
      rw [hd]; exact h
    exact hexNibbles_bounds v d (dropLeadingZeros_mem_sub (hexNibbles v) d hdrop)

theorem hexSegmentDigits_zero : hexSegmentDigits 0 = [0] := by decide
theorem hexSegmentDigits_255 : hexSegmentDigits 255 = [15, 15] := by decide
theorem hexSegmentDigits_4096 : hexSegmentDigits 4096 = [1, 0, 0, 0] := by decide
theorem hexSegmentDigits_4660 : hexSegmentDigits 4660 = [1, 2, 3, 4] := by decide
theorem hexSegmentDigits_ffff : hexSegmentDigits 65535 = [15, 15, 15, 15] := by decide

def hexDigitChar (d : Nat) : Nat :=
  if d < 10 then 48 + d else 97 + (d - 10)

theorem hexDigitChar_bounds (d : Nat) (h : d < 16) :
    48 ≤ hexDigitChar d ∧ hexDigitChar d ≤ 102 := by
  unfold hexDigitChar
  by_cases hd : d < 10 <;> simp [hd] <;> omega

theorem hexDigitChar_zero : hexDigitChar 0 = 48 := by decide
theorem hexDigitChar_ten : hexDigitChar 10 = 97 := by decide
theorem hexDigitChar_fifteen : hexDigitChar 15 = 102 := by decide

/-- IPv6 predicate helpers over parsed 16-bit segments. -/
def ipv6IsLoopbackSegments : List Nat → Bool
  | [0, 0, 0, 0, 0, 0, 0, 1] => true
  | _ => false

def ipv6IsUnspecifiedSegments : List Nat → Bool
  | [0, 0, 0, 0, 0, 0, 0, 0] => true
  | _ => false

def ipv6IsMulticastSegments : List Nat → Bool
  | [a, _, _, _, _, _, _, _] => decide (65280 ≤ a ∧ a ≤ 65535)
  | _ => false

def ipv6IsUniqueLocalSegments : List Nat → Bool
  | [a, _, _, _, _, _, _, _] => decide ((a &&& 65024) = 64512)
  | _ => false

def ipv6IsLinkLocalSegments : List Nat → Bool
  | [a, _, _, _, _, _, _, _] => decide ((a &&& 65472) = 65152)
  | _ => false

def ipv6IsDocumentationSegments : List Nat → Bool
  | [8193, 3512, _, _, _, _, _, _] => true
  | _ => false

def ipv6IsBenchmarkingSegments : List Nat → Bool
  | [8193, 2, _, _, _, _, _, _] => true
  | _ => false

def ipv6IsIpv4MappedSegments : List Nat → Bool
  | [0, 0, 0, 0, 0, 65535, _, _] => true
  | _ => false

def ipv6IsUnicastSegments (segs : List Nat) : Bool :=
  !ipv6IsMulticastSegments segs

def ipv6IsUnicastGlobalSegments (segs : List Nat) : Bool :=
  !ipv6IsUnspecifiedSegments segs && !ipv6IsLoopbackSegments segs &&
  !ipv6IsMulticastSegments segs && !ipv6IsLinkLocalSegments segs &&
  !ipv6IsUniqueLocalSegments segs && !ipv6IsDocumentationSegments segs

def ipv6IsGlobalSegments (segs : List Nat) : Bool :=
  ipv6IsUnicastGlobalSegments segs

theorem ipv6_multicast_not_unicast (segs : List Nat)
    (h : ipv6IsMulticastSegments segs = true) :
    ipv6IsUnicastSegments segs = false := by
  unfold ipv6IsUnicastSegments; simp [h]

theorem ipv6_unspecified_not_global (segs : List Nat)
    (h : ipv6IsUnspecifiedSegments segs = true) :
    ipv6IsGlobalSegments segs = false := by
  unfold ipv6IsGlobalSegments ipv6IsUnicastGlobalSegments; simp [h]

theorem ipv6_loopback_not_global (segs : List Nat)
    (h : ipv6IsLoopbackSegments segs = true) :
    ipv6IsGlobalSegments segs = false := by
  unfold ipv6IsGlobalSegments ipv6IsUnicastGlobalSegments; simp [h]

theorem ipv6_multicast_not_global (segs : List Nat)
    (h : ipv6IsMulticastSegments segs = true) :
    ipv6IsGlobalSegments segs = false := by
  unfold ipv6IsGlobalSegments ipv6IsUnicastGlobalSegments; simp [h]

theorem ipv6_linklocal_not_global (segs : List Nat)
    (h : ipv6IsLinkLocalSegments segs = true) :
    ipv6IsGlobalSegments segs = false := by
  unfold ipv6IsGlobalSegments ipv6IsUnicastGlobalSegments; simp [h]

theorem ipv6_uniquelocal_not_global (segs : List Nat)
    (h : ipv6IsUniqueLocalSegments segs = true) :
    ipv6IsGlobalSegments segs = false := by
  unfold ipv6IsGlobalSegments ipv6IsUnicastGlobalSegments; simp [h]

theorem ipv6_documentation_not_global (segs : List Nat)
    (h : ipv6IsDocumentationSegments segs = true) :
    ipv6IsGlobalSegments segs = false := by
  unfold ipv6IsGlobalSegments ipv6IsUnicastGlobalSegments; simp [h]

theorem ipv6_loopback_true :
    ipv6IsLoopbackSegments [0, 0, 0, 0, 0, 0, 0, 1] = true := by decide

theorem ipv6_loopback_false :
    ipv6IsLoopbackSegments [0, 0, 0, 0, 0, 0, 0, 2] = false := by decide

theorem ipv6_unspecified_true :
    ipv6IsUnspecifiedSegments [0, 0, 0, 0, 0, 0, 0, 0] = true := by decide

theorem ipv6_multicast_ff00 :
    ipv6IsMulticastSegments [65280, 0, 0, 0, 0, 0, 0, 1] = true := by decide

theorem ipv6_multicast_ffff :
    ipv6IsMulticastSegments [65535, 0, 0, 0, 0, 0, 0, 0] = true := by decide

theorem ipv6_multicast_feff_false :
    ipv6IsMulticastSegments [65279, 0, 0, 0, 0, 0, 0, 1] = false := by decide

theorem ipv6_uniquelocal_fc00 :
    ipv6IsUniqueLocalSegments [64512, 0, 0, 0, 0, 0, 0, 1] = true := by decide

theorem ipv6_uniquelocal_fd00 :
    ipv6IsUniqueLocalSegments [64768, 0, 0, 0, 0, 0, 0, 1] = true := by decide

theorem ipv6_uniquelocal_fbff_false :
    ipv6IsUniqueLocalSegments [64000, 0, 0, 0, 0, 0, 0, 1] = false := by decide

theorem ipv6_linklocal_fe80 :
    ipv6IsLinkLocalSegments [65152, 0, 0, 0, 0, 0, 0, 1] = true := by decide

theorem ipv6_linklocal_fec0_false :
    ipv6IsLinkLocalSegments [65216, 0, 0, 0, 0, 0, 0, 1] = false := by decide

theorem ipv6_documentation_true :
    ipv6IsDocumentationSegments [8193, 3512, 0, 0, 0, 0, 0, 1] = true := by decide

theorem ipv6_benchmarking_true :
    ipv6IsBenchmarkingSegments [8193, 2, 0, 0, 0, 0, 0, 1] = true := by decide

theorem ipv6_ipv4mapped_true :
    ipv6IsIpv4MappedSegments [0, 0, 0, 0, 0, 65535, 258, 772] = true := by decide

theorem ipv6_ipv4mapped_false :
    ipv6IsIpv4MappedSegments [0, 0, 0, 0, 1, 65535, 258, 772] = false := by decide

theorem ipv6_global_2001_4860 :
    ipv6IsGlobalSegments [8193, 18528, 0, 0, 0, 0, 0, 1] = true := by decide

inductive Ipv6MulticastScope where
  | interfaceLocal
  | linkLocal
  | realmLocal
  | adminLocal
  | siteLocal
  | unassigned6
  | unassigned7
  | organizationLocal
  | unassigned9
  | unassignedA
  | unassignedB
  | unassignedC
  | unassignedD
  | global
  deriving DecidableEq

def multicastScopeFromSegments (segs : List Nat) : Ipv6MulticastScope :=
  if segs.length ≠ 8 then Ipv6MulticastScope.unassigned9
  else
    match segs with
    | [] => Ipv6MulticastScope.unassigned9
    | s0 :: _ =>
        let sc := s0 % 16
        if sc = 1 then Ipv6MulticastScope.interfaceLocal
        else if sc = 2 then Ipv6MulticastScope.linkLocal
        else if sc = 3 then Ipv6MulticastScope.realmLocal
        else if sc = 4 then Ipv6MulticastScope.adminLocal
        else if sc = 5 then Ipv6MulticastScope.siteLocal
        else if sc = 6 then Ipv6MulticastScope.unassigned6
        else if sc = 7 then Ipv6MulticastScope.unassigned7
        else if sc = 8 then Ipv6MulticastScope.organizationLocal
        else if sc = 9 then Ipv6MulticastScope.unassigned9
        else if sc = 10 then Ipv6MulticastScope.unassignedA
        else if sc = 11 then Ipv6MulticastScope.unassignedB
        else if sc = 12 then Ipv6MulticastScope.unassignedC
        else if sc = 13 then Ipv6MulticastScope.unassignedD
        else Ipv6MulticastScope.global

theorem multicastScope_interface_local :
    multicastScopeFromSegments [65281, 0, 0, 0, 0, 0, 0, 1] =
      Ipv6MulticastScope.interfaceLocal := by decide

theorem multicastScope_link_local :
    multicastScopeFromSegments [65282, 0, 0, 0, 0, 0, 0, 1] =
      Ipv6MulticastScope.linkLocal := by decide

theorem multicastScope_site_local :
    multicastScopeFromSegments [65285, 0, 0, 0, 0, 0, 0, 1] =
      Ipv6MulticastScope.siteLocal := by decide

theorem multicastScope_organization :
    multicastScopeFromSegments [65288, 0, 0, 0, 0, 0, 0, 1] =
      Ipv6MulticastScope.organizationLocal := by decide

theorem multicastScope_global_fourteen :
    multicastScopeFromSegments [65294, 0, 0, 0, 0, 0, 0, 1] =
      Ipv6MulticastScope.global := by decide

theorem multicastScope_invalid_length :
    multicastScopeFromSegments [65281] = Ipv6MulticastScope.unassigned9 := by decide

/-- IPv4 octets extracted from the low 32 bits of an IPv4-mapped IPv6 address
(segments 6 and 7). -/
def ipv4MappedOctets (segs : List Nat) : List Nat :=
  match segs with
  | [_, _, _, _, _, _, s6, s7] =>
      [s6 / 256, s6 % 256, s7 / 256, s7 % 256]
  | _ => []

theorem ipv4MappedOctets_example :
    ipv4MappedOctets [0, 0, 0, 0, 0, 65535, 258, 772] = [1, 2, 3, 4] := by decide

theorem ipv4MappedOctets_wrong_length :
    ipv4MappedOctets [0, 0, 0, 0, 0, 65535, 258] = [] := rfl

end NetAddrX

/-! ## f16x: half-precision bit fields, classification, negation and rounding -/

namespace F16X

def f16Bits (b : Nat) : Nat := b % 65536
def f16FromBits (b : Nat) : Nat := f16Bits b
def f16ToBits (b : Nat) : Nat := f16Bits b
def f16Mag (b : Nat) : Nat := f16Bits b % 32768
def f16Sign (b : Nat) : Nat := f16Bits b / 32768
def f16Exp (b : Nat) : Nat := f16Mag b / 1024
def f16Frac (b : Nat) : Nat := f16Mag b % 1024

theorem f16Bits_lt (b : Nat) : f16Bits b < 65536 :=
  Nat.mod_lt _ (by decide)

theorem f16Mag_lt (b : Nat) : f16Mag b < 32768 :=
  Nat.mod_lt _ (by decide)

theorem f16Exp_lt (b : Nat) : f16Exp b < 32 := by
  unfold f16Exp
  exact Nat.div_lt_of_lt_mul
    (by have h := f16Mag_lt b; omega : f16Mag b < 1024 * 32)

theorem f16Frac_lt (b : Nat) : f16Frac b < 1024 :=
  Nat.mod_lt _ (by decide)

theorem f16Sign_lt (b : Nat) : f16Sign b < 2 := by
  unfold f16Sign
  exact Nat.div_lt_of_lt_mul
    (by have h := f16Bits_lt b; omega : f16Bits b < 32768 * 2)

theorem f16Mag_decomp (b : Nat) :
    f16Mag b = f16Frac b + 1024 * f16Exp b := by
  unfold f16Frac f16Exp
  exact (Nat.mod_add_div (f16Mag b) 1024).symm

theorem f16From_toBits (b : Nat) : f16ToBits (f16FromBits b) = f16Bits b := by
  unfold f16FromBits f16ToBits f16Bits
  exact Nat.mod_mod b 65536

theorem f16To_fromBits (b : Nat) : f16FromBits (f16ToBits b) = f16Bits b := by
  unfold f16FromBits f16ToBits f16Bits
  exact Nat.mod_mod b 65536

theorem f16Sign_eq_zero_iff (b : Nat) :
    f16Sign b = 0 ↔ f16Bits b < 32768 := by
  unfold f16Sign
  exact Nat.div_eq_zero_iff_lt (by decide)

theorem f16Sign_eq_one_iff (b : Nat) :
    f16Sign b = 1 ↔ 32768 ≤ f16Bits b := by
  unfold f16Sign
  have h := f16Bits_lt b
  constructor
  · intro hd
    by_cases hlt : f16Bits b < 32768
    · have hz : f16Bits b / 32768 = 0 := Nat.div_eq_of_lt hlt
      rw [hz] at hd
      omega
    · omega
  · intro hge
    exact Nat.div_eq_of_lt_le (by omega : 1 * 32768 ≤ f16Bits b)
      (by omega : f16Bits b < (1 + 1) * 32768)

def f16IsNan (b : Nat) : Prop := f16Exp b = 31 ∧ f16Frac b ≠ 0
def f16IsInf (b : Nat) : Prop := f16Exp b = 31 ∧ f16Frac b = 0
def f16IsFinite (b : Nat) : Prop := f16Exp b ≠ 31
def f16IsNormal (b : Nat) : Prop := f16Exp b ≠ 0 ∧ f16Exp b ≠ 31
def f16IsSubnormal (b : Nat) : Prop := f16Exp b = 0 ∧ f16Frac b ≠ 0
def f16IsZero (b : Nat) : Prop := f16Mag b = 0
def f16IsSignNeg (b : Nat) : Prop := 32768 ≤ f16Bits b
def f16IsSignPos (b : Nat) : Prop := ¬ f16IsSignNeg b

theorem f16IsFinite_iff (b : Nat) :
    f16IsFinite b ↔ ¬ f16IsNan b ∧ ¬ f16IsInf b := by
  unfold f16IsFinite f16IsNan f16IsInf
  constructor
  · intro h
    constructor
    · intro hn; exact h hn.1
    · intro hi; exact h hi.1
  · intro h h31
    apply h.1
    exact ⟨h31, by intro hf; apply h.2; exact ⟨h31, hf⟩⟩

theorem f16_classify_partition (b : Nat) :
    f16IsNan b ∨ f16IsInf b ∨ f16IsNormal b ∨ f16IsSubnormal b ∨ f16IsZero b := by
  unfold f16IsNan f16IsInf f16IsNormal f16IsSubnormal f16IsZero
  by_cases h31 : f16Exp b = 31
  · by_cases hf : f16Frac b = 0
    · right; left; exact ⟨h31, hf⟩
    · left; exact ⟨h31, hf⟩
  · by_cases h0 : f16Exp b = 0
    · by_cases hm : f16Mag b = 0
      · right; right; right; right; exact hm
      · right; right; right; left
        refine ⟨h0, ?_⟩
        intro hf
        apply hm
        rw [f16Mag_decomp, h0, hf]
    · right; right; left; exact ⟨h0, h31⟩

theorem f16IsNan_not_inf (b : Nat) : f16IsNan b → ¬ f16IsInf b := by
  intro hn hi
  unfold f16IsNan at hn
  unfold f16IsInf at hi
  exact hn.2 hi.2

theorem f16IsNan_not_normal (b : Nat) : f16IsNan b → ¬ f16IsNormal b := by
  intro hn hnorm
  unfold f16IsNan at hn
  unfold f16IsNormal at hnorm
  exact hnorm.2 hn.1

theorem f16IsInf_not_normal (b : Nat) : f16IsInf b → ¬ f16IsNormal b := by
  intro hi hnorm
  unfold f16IsInf at hi
  unfold f16IsNormal at hnorm
  exact hnorm.2 hi.1

theorem f16IsNormal_not_subnormal (b : Nat) :
    f16IsNormal b → ¬ f16IsSubnormal b := by
  intro hn hs
  unfold f16IsNormal at hn
  unfold f16IsSubnormal at hs
  exact hn.1 hs.1

theorem f16IsNormal_not_zero (b : Nat) : f16IsNormal b → ¬ f16IsZero b := by
  intro hn hz
  unfold f16IsNormal at hn
  unfold f16IsZero at hz
  have hd := f16Mag_decomp b
  rw [hz] at hd
  have hzero : f16Exp b = 0 := by omega
  exact hn.1 hzero

theorem f16IsSubnormal_not_zero (b : Nat) :
    f16IsSubnormal b → ¬ f16IsZero b := by
  intro hs hz
  unfold f16IsSubnormal at hs
  unfold f16IsZero at hz
  have hd := f16Mag_decomp b
  rw [hz, hs.1] at hd
  exact hs.2 (by omega)

theorem f16Sign_neg_iff (b : Nat) :
    f16Sign b = 1 ↔ f16IsSignNeg b := by
  unfold f16IsSignNeg
  exact f16Sign_eq_one_iff b

theorem f16Sign_zero_iff_pos (b : Nat) :
    f16Sign b = 0 ↔ f16IsSignPos b := by
  unfold f16IsSignPos f16IsSignNeg
  rw [f16Sign_eq_zero_iff]
  omega

theorem f16Sign_zero_or_one (b : Nat) : f16Sign b = 0 ∨ f16Sign b = 1 := by
  have h := f16Sign_lt b
  omega

def f16Neg (b : Nat) : Nat := (f16Bits b + 32768) % 65536

theorem f16Neg_lt (b : Nat) : f16Neg b < 65536 :=
  Nat.mod_lt _ (by decide)

theorem f16Bits_neg (b : Nat) : f16Bits (f16Neg b) = f16Neg b :=
  Nat.mod_eq_of_lt (f16Neg_lt b)

theorem f16Neg_of_lt (b : Nat) (h : f16Bits b < 32768) :
    f16Neg b = f16Bits b + 32768 := by
  unfold f16Neg
  exact Nat.mod_eq_of_lt (by omega)

theorem f16Neg_of_ge (b : Nat) (h : 32768 ≤ f16Bits b) :
    f16Neg b = f16Bits b - 32768 := by
  unfold f16Neg
  have hx := f16Bits_lt b
  have hge' : 65536 ≤ f16Bits b + 32768 := by omega
  rw [Nat.mod_eq_sub_mod hge']
  have hsub : f16Bits b + 32768 - 65536 = f16Bits b - 32768 := by omega
  rw [hsub]
  exact Nat.mod_eq_of_lt (by omega)

theorem f16Neg_involutive (b : Nat) : f16Neg (f16Neg b) = f16Bits b := by
  have hx := f16Bits_lt b
  by_cases h : f16Bits b < 32768
  · have hneg : f16Neg b = f16Bits b + 32768 := f16Neg_of_lt b h
    have hge : 32768 ≤ f16Bits (f16Neg b) := by rw [f16Bits_neg, hneg]; omega
    rw [f16Neg_of_ge (f16Neg b) hge, f16Bits_neg, hneg]
    omega
  · have hge : 32768 ≤ f16Bits b := by omega
    have hneg : f16Neg b = f16Bits b - 32768 := f16Neg_of_ge b hge
    have hlt : f16Bits (f16Neg b) < 32768 := by rw [f16Bits_neg, hneg]; omega
    rw [f16Neg_of_lt (f16Neg b) hlt, f16Bits_neg, hneg]
    omega

theorem f16Mag_neg (b : Nat) : f16Mag (f16Neg b) = f16Mag b := by
  unfold f16Mag
  rw [f16Bits_neg]
  have hx := f16Bits_lt b
  by_cases h : f16Bits b < 32768
  · rw [f16Neg_of_lt b h, Nat.add_mod, Nat.mod_self, Nat.add_zero]
    exact Nat.mod_mod _ _
  · have hge : 32768 ≤ f16Bits b := by omega
    rw [f16Neg_of_ge b hge]
    have hxeq : f16Bits b = 32768 + (f16Bits b - 32768) := by omega
    have h1 : (32768 + (f16Bits b - 32768)) % 32768
        = (f16Bits b - 32768) % 32768 := by
      rw [Nat.add_mod, Nat.mod_self, Nat.zero_add, Nat.mod_mod]
    calc
      (f16Bits b - 32768) % 32768
          = (32768 + (f16Bits b - 32768)) % 32768 := h1.symm
      _ = f16Bits b % 32768 := by rw [← hxeq]

theorem f16Exp_neg (b : Nat) : f16Exp (f16Neg b) = f16Exp b := by
  unfold f16Exp
  rw [f16Mag_neg]

theorem f16Frac_neg (b : Nat) : f16Frac (f16Neg b) = f16Frac b := by
  unfold f16Frac
  rw [f16Mag_neg]

theorem f16IsNan_neg (b : Nat) : f16IsNan (f16Neg b) ↔ f16IsNan b := by
  unfold f16IsNan
  rw [f16Exp_neg, f16Frac_neg]

theorem f16IsInf_neg (b : Nat) : f16IsInf (f16Neg b) ↔ f16IsInf b := by
  unfold f16IsInf
  rw [f16Exp_neg, f16Frac_neg]

theorem f16IsFinite_neg (b : Nat) : f16IsFinite (f16Neg b) ↔ f16IsFinite b := by
  unfold f16IsFinite
  rw [f16Exp_neg]

theorem f16IsNormal_neg (b : Nat) : f16IsNormal (f16Neg b) ↔ f16IsNormal b := by
  unfold f16IsNormal
  rw [f16Exp_neg]

theorem f16IsSubnormal_neg (b : Nat) :
    f16IsSubnormal (f16Neg b) ↔ f16IsSubnormal b := by
  unfold f16IsSubnormal
  rw [f16Exp_neg, f16Frac_neg]

theorem f16IsZero_neg (b : Nat) : f16IsZero (f16Neg b) ↔ f16IsZero b := by
  unfold f16IsZero
  rw [f16Mag_neg]

theorem f16IsSignNeg_neg (b : Nat) :
    f16IsSignNeg (f16Neg b) ↔ ¬ f16IsSignNeg b := by
  unfold f16IsSignNeg
  have hx := f16Bits_lt b
  by_cases h : f16Bits b < 32768
  · rw [f16Bits_neg, f16Neg_of_lt b h]
    constructor <;> intro hh <;> omega
  · rw [f16Bits_neg, f16Neg_of_ge b (by omega)]
    constructor <;> intro hh <;> omega

def f16Abs (b : Nat) : Nat := f16Mag b

theorem f16Abs_lt (b : Nat) : f16Abs b < 32768 := f16Mag_lt b

theorem f16Abs_neg (b : Nat) : f16Abs (f16Neg b) = f16Abs b := f16Mag_neg b

theorem f16Abs_idempotent (b : Nat) : f16Abs (f16Abs b) = f16Abs b := by
  unfold f16Abs f16Mag
  have hx : f16Bits b % 32768 < 65536 := by
    have := Nat.mod_lt (f16Bits b) (by decide : 0 < 32768)
    omega
  rw [show f16Bits (f16Bits b % 32768) = f16Bits b % 32768 from
    Nat.mod_eq_of_lt hx]
  exact Nat.mod_mod (f16Bits b) 32768

theorem f16Mag_abs_eq (b : Nat) : f16Mag (f16Abs b) = f16Mag b := by
  unfold f16Abs
  exact f16Abs_idempotent b

theorem f16Exp_abs (b : Nat) : f16Exp (f16Abs b) = f16Exp b := by
  unfold f16Exp
  rw [f16Mag_abs_eq]

theorem f16Frac_abs (b : Nat) : f16Frac (f16Abs b) = f16Frac b := by
  unfold f16Frac
  rw [f16Mag_abs_eq]

def f16IsNanB (b : Nat) : Bool :=
  decide (f16Exp b = 31) && decide (f16Frac b ≠ 0)

theorem f16IsNanB_iff (b : Nat) : f16IsNanB b = true ↔ f16IsNan b := by
  unfold f16IsNanB f16IsNan
  simp

def f16NextUp (b : Nat) : Nat :=
  let x := f16Bits b
  if f16IsNanB b || x == 31744 then x
  else if x == 64512 then 64511
  else if x == 32768 then 1
  else if x < 32768 then x + 1
  else x - 1

def f16NextDown (b : Nat) : Nat := f16Neg (f16NextUp (f16Neg b))

theorem f16NextUp_pos_inf : f16NextUp 31744 = 31744 := by decide
theorem f16NextUp_neg_inf : f16NextUp 64512 = 64511 := by decide
theorem f16NextUp_nan : f16NextUp 32256 = 32256 := by decide
theorem f16NextUp_max_pos : f16NextUp 31743 = 31744 := by decide
theorem f16NextUp_zero : f16NextUp 0 = 1 := by decide
theorem f16NextUp_neg_one : f16NextUp 48128 = 48127 := by decide

theorem f16NextUp_nan_stays (b : Nat) (h : f16IsNan b) :
    f16NextUp b = f16Bits b := by
  unfold f16NextUp
  have hb : f16IsNanB b = true := (f16IsNanB_iff b).mpr h
  simp [hb]

theorem f16NextUp_neg_zero : f16NextUp 32768 = 1 := by decide

theorem f16NextUp_neg_zero_not_nan : ¬ f16IsNan (f16NextUp 32768) := by
  rw [f16NextUp_neg_zero]
  unfold f16IsNan
  decide

theorem f16NextDown_zero : f16NextDown 0 = 32769 := by decide

theorem f16NextDown_neg_zero : f16NextDown 32768 = 32769 := by decide

def f16RoundHalfEven (sig shift : Nat) : Nat :=
  if shift = 0 then sig
  else
    let unit := 2 ^ shift
    let q := sig / unit
    let rem := sig % unit
    let half := unit / 2
    if rem > half ∨ (rem = half ∧ q % 2 = 1) then q + 1 else q

theorem f16RoundHalfEven_zero_shift (sig : Nat) :
    f16RoundHalfEven sig 0 = sig := by
  simp [f16RoundHalfEven]

theorem f16RoundHalfEven_bounds (sig shift : Nat) :
    sig / (2 ^ shift) ≤ f16RoundHalfEven sig shift ∧
    f16RoundHalfEven sig shift ≤ sig / (2 ^ shift) + 1 := by
  unfold f16RoundHalfEven
  by_cases hs : shift = 0
  · simp [hs]
  · simp only [hs, if_false]
    split <;> omega

theorem f16RoundHalfEven_sample_ties :
    f16RoundHalfEven 1 1 = 0 ∧ f16RoundHalfEven 3 1 = 2 ∧
    f16RoundHalfEven 5 1 = 2 ∧ f16RoundHalfEven 7 1 = 4 := by decide

theorem f16RoundHalfEven_sample_exact :
    f16RoundHalfEven 2 1 = 1 ∧ f16RoundHalfEven 4 1 = 2 ∧
    f16RoundHalfEven 6 1 = 3 := by decide

theorem f16RoundHalfEven_sample_above_below :
    f16RoundHalfEven 5 2 = 1 ∧ f16RoundHalfEven 7 2 = 2 := by decide

theorem f16RoundHalfEven_f64_ties :
    f16RoundHalfEven 2199023255552 42 = 0 ∧
    f16RoundHalfEven 6597069766656 42 = 2 ∧
    f16RoundHalfEven 10995116277760 42 = 2 ∧
    f16RoundHalfEven 15393162788864 42 = 4 := by decide

theorem f16RoundHalfEven_f64_above_below :
    f16RoundHalfEven 10995116277761 42 = 3 ∧
    f16RoundHalfEven 10995116277759 42 = 2 := by decide

/-! ### Copysign, sign interactions and IEEE-754 category classification -/

instance f16IsSignNegDecidable (b : Nat) : Decidable (f16IsSignNeg b) := by
  unfold f16IsSignNeg
  infer_instance

instance f16IsNanDecidable (b : Nat) : Decidable (f16IsNan b) := by
  unfold f16IsNan
  infer_instance

instance f16IsInfDecidable (b : Nat) : Decidable (f16IsInf b) := by
  unfold f16IsInf
  infer_instance

instance f16IsZeroDecidable (b : Nat) : Decidable (f16IsZero b) := by
  unfold f16IsZero
  infer_instance

instance f16IsSubnormalDecidable (b : Nat) : Decidable (f16IsSubnormal b) := by
  unfold f16IsSubnormal
  infer_instance

def f16Copysign (a b : Nat) : Nat :=
  f16Mag a + (if f16IsSignNeg b then 32768 else 0)

theorem f16Copysign_lt (a b : Nat) : f16Copysign a b < 65536 := by
  unfold f16Copysign
  have ha := f16Mag_lt a
  split <;> omega

theorem f16Bits_copysign (a b : Nat) :
    f16Bits (f16Copysign a b) = f16Copysign a b :=
  Nat.mod_eq_of_lt (f16Copysign_lt a b)

theorem f16Mag_copysign (a b : Nat) :
    f16Mag (f16Copysign a b) = f16Mag a := by
  unfold f16Mag
  rw [f16Bits_copysign]
  unfold f16Copysign
  have ha := f16Mag_lt a
  by_cases hb : f16IsSignNeg b
  · rw [if_pos hb, Nat.add_mod, Nat.mod_self, Nat.add_zero, Nat.mod_mod]
    exact Nat.mod_eq_of_lt ha
  · rw [if_neg hb, Nat.add_zero]
    exact Nat.mod_eq_of_lt ha

theorem f16Exp_copysign (a b : Nat) :
    f16Exp (f16Copysign a b) = f16Exp a := by
  unfold f16Exp
  rw [f16Mag_copysign]

theorem f16Frac_copysign (a b : Nat) :
    f16Frac (f16Copysign a b) = f16Frac a := by
  unfold f16Frac
  rw [f16Mag_copysign]

theorem f16IsSignNeg_copysign_iff (a b : Nat) :
    f16IsSignNeg (f16Copysign a b) ↔ f16IsSignNeg b := by
  have ha := f16Mag_lt a
  unfold f16IsSignNeg
  rw [f16Bits_copysign]
  unfold f16Copysign
  simp only [f16IsSignNeg]
  by_cases hb : 32768 ≤ f16Bits b
  · rw [if_pos hb]
    constructor <;> intro h <;> omega
  · rw [if_neg hb, Nat.add_zero]
    constructor
    · intro h; omega
    · intro h; exact False.elim (hb h)

theorem f16IsNan_copysign (a b : Nat) :
    f16IsNan (f16Copysign a b) ↔ f16IsNan a := by
  unfold f16IsNan
  rw [f16Exp_copysign, f16Frac_copysign]

theorem f16IsInf_copysign (a b : Nat) :
    f16IsInf (f16Copysign a b) ↔ f16IsInf a := by
  unfold f16IsInf
  rw [f16Exp_copysign, f16Frac_copysign]

theorem f16IsFinite_copysign (a b : Nat) :
    f16IsFinite (f16Copysign a b) ↔ f16IsFinite a := by
  unfold f16IsFinite
  rw [f16Exp_copysign]

theorem f16IsNormal_copysign (a b : Nat) :
    f16IsNormal (f16Copysign a b) ↔ f16IsNormal a := by
  unfold f16IsNormal
  rw [f16Exp_copysign]

theorem f16IsSubnormal_copysign (a b : Nat) :
    f16IsSubnormal (f16Copysign a b) ↔ f16IsSubnormal a := by
  unfold f16IsSubnormal
  rw [f16Exp_copysign, f16Frac_copysign]

theorem f16IsZero_copysign (a b : Nat) :
    f16IsZero (f16Copysign a b) ↔ f16IsZero a := by
  unfold f16IsZero
  rw [f16Mag_copysign]

theorem f16Copysign_neg_a (a b : Nat) :
    f16Copysign (f16Neg a) b = f16Copysign a b := by
  unfold f16Copysign
  rw [f16Mag_neg]

theorem f16Copysign_of_pos (a b : Nat) (h : ¬ f16IsSignNeg b) :
    f16Copysign a b = f16Mag a := by
  unfold f16Copysign
  rw [if_neg h, Nat.add_zero]

theorem f16Copysign_of_neg (a b : Nat) (h : f16IsSignNeg b) :
    f16Copysign a b = f16Mag a + 32768 := by
  unfold f16Copysign
  rw [if_pos h]

theorem f16Copysign_neg_b (a b : Nat) :
    f16Copysign a (f16Neg b) = f16Neg (f16Copysign a b) := by
  have ha := f16Mag_lt a
  by_cases hb : f16IsSignNeg b
  · have hnb : ¬ f16IsSignNeg (f16Neg b) :=
      fun h => (f16IsSignNeg_neg b).mp h hb
    rw [f16Copysign_of_pos a (f16Neg b) hnb]
    have hval : f16Copysign a b = f16Mag a + 32768 :=
      f16Copysign_of_neg a b hb
    have hge : 32768 ≤ f16Bits (f16Copysign a b) := by
      rw [f16Bits_copysign, hval]
      omega
    rw [f16Neg_of_ge _ hge, f16Bits_copysign, hval]
    omega
  · have hnegb : f16IsSignNeg (f16Neg b) := (f16IsSignNeg_neg b).mpr hb
    rw [f16Copysign_of_neg a (f16Neg b) hnegb]
    have hval : f16Copysign a b = f16Mag a := f16Copysign_of_pos a b hb
    have hlt : f16Bits (f16Copysign a b) < 32768 := by
      rw [f16Bits_copysign, hval]
      exact ha
    rw [f16Neg_of_lt _ hlt, f16Bits_copysign, hval]

theorem f16Copysign_self (a : Nat) :
    f16Copysign a a = f16Bits a := by
  have hdiv : f16Bits a = f16Mag a + 32768 * (f16Bits a / 32768) :=
    (Nat.mod_add_div (f16Bits a) 32768).symm
  unfold f16Copysign
  by_cases hb : f16IsSignNeg a
  · have hs : f16Bits a / 32768 = 1 := (f16Sign_eq_one_iff a).mpr hb
    rw [hdiv, if_pos hb, hs]
  · have hs : f16Bits a / 32768 = 0 :=
      (f16Sign_zero_iff_pos a).mpr (by unfold f16IsSignPos; exact hb)
    rw [hdiv, if_neg hb, hs]

theorem f16Copysign_examples :
    f16Copysign 15360 65535 = 48128 ∧
    f16Copysign 48128 15360 = 15360 ∧
    f16Copysign 15360 31744 = 15360 ∧
    f16Copysign 48128 32256 = 15360 := by decide

/-- IEEE-754 floating-point category used by `numbers_fp_category`:
0 NaN, 1 infinity, 2 zero, 3 subnormal, 4 normal. -/
def f16FpCategory (b : Nat) : Nat :=
  if f16IsNan b then 0
  else if f16IsInf b then 1
  else if f16IsZero b then 2
  else if f16IsSubnormal b then 3
  else 4

theorem f16FpCategory_nan (b : Nat) (h : f16IsNan b) :
    f16FpCategory b = 0 := by
  simp [f16FpCategory, h]

theorem f16FpCategory_inf (b : Nat) (hn : ¬ f16IsNan b) (h : f16IsInf b) :
    f16FpCategory b = 1 := by
  simp [f16FpCategory, hn, h]

theorem f16FpCategory_zero (b : Nat) (hn : ¬ f16IsNan b)
    (hi : ¬ f16IsInf b) (h : f16IsZero b) :
    f16FpCategory b = 2 := by
  simp [f16FpCategory, hn, hi, h]

theorem f16FpCategory_subnormal (b : Nat) (hn : ¬ f16IsNan b)
    (hi : ¬ f16IsInf b) (hz : ¬ f16IsZero b) (h : f16IsSubnormal b) :
    f16FpCategory b = 3 := by
  simp [f16FpCategory, hn, hi, hz, h]

theorem f16FpCategory_normal (b : Nat) (h : f16IsNormal b) :
    f16FpCategory b = 4 := by
  have hn : ¬ f16IsNan b := fun hn => f16IsNan_not_normal b hn h
  have hi : ¬ f16IsInf b := fun hi => f16IsInf_not_normal b hi h
  have hz : ¬ f16IsZero b := f16IsNormal_not_zero b h
  have hs : ¬ f16IsSubnormal b := f16IsNormal_not_subnormal b h
  simp [f16FpCategory, hn, hi, hz, hs]

theorem f16FpCategory_lt_five (b : Nat) : f16FpCategory b < 5 := by
  unfold f16FpCategory
  split
  · omega
  · split
    · omega
    · split
      · omega
      · split
        · omega
        · omega

theorem f16FpCategory_eq_zero_iff (b : Nat) :
    f16FpCategory b = 0 ↔ f16IsNan b := by
  unfold f16FpCategory
  by_cases hn : f16IsNan b
  · simp [hn]
  · by_cases hi : f16IsInf b
    · simp [hn, hi]
    · by_cases hz : f16IsZero b
      · simp [hn, hi, hz]
      · by_cases hs : f16IsSubnormal b
        · simp [hn, hi, hz, hs]
        · simp [hn, hi, hz, hs]

theorem f16FpCategory_eq_one_iff (b : Nat) :
    f16FpCategory b = 1 ↔ f16IsInf b := by
  unfold f16FpCategory
  by_cases hn : f16IsNan b
  · have hni : ¬ f16IsInf b := fun hi => f16IsNan_not_inf b hn hi
    simp [hn, hni]
  · by_cases hi : f16IsInf b
    · simp [hn, hi]
    · by_cases hz : f16IsZero b
      · simp [hn, hi, hz]
      · by_cases hs : f16IsSubnormal b
        · simp [hn, hi, hz, hs]
        · simp [hn, hi, hz, hs]

theorem f16FpCategory_eq_two_iff (b : Nat) :
    f16FpCategory b = 2 ↔ f16IsZero b := by
  unfold f16FpCategory
  by_cases hn : f16IsNan b
  · have hnz : ¬ f16IsZero b := by
      intro hz
      unfold f16IsNan at hn
      unfold f16IsZero at hz
      have hd := f16Mag_decomp b
      rw [hz, hn.1] at hd
      exact hn.2 (by omega)
    simp [hn, hnz]
  · by_cases hi : f16IsInf b
    · have hiz : ¬ f16IsZero b := by
        intro hz
        unfold f16IsInf at hi
        unfold f16IsZero at hz
        have hd := f16Mag_decomp b
        rw [hz, hi.1, hi.2] at hd
        omega
      simp [hn, hi, hiz]
    · by_cases hz : f16IsZero b
      · simp [hn, hi, hz]
      · by_cases hs : f16IsSubnormal b
        · simp [hn, hi, hz, hs]
        · simp [hn, hi, hz, hs]

theorem f16FpCategory_eq_three_iff (b : Nat) :
    f16FpCategory b = 3 ↔ f16IsSubnormal b := by
  unfold f16FpCategory
  by_cases hn : f16IsNan b
  · have hns : ¬ f16IsSubnormal b := by
      intro hs
      unfold f16IsNan at hn
      unfold f16IsSubnormal at hs
      have h1 := hn.1
      have h2 := hs.1
      omega
    simp [hn, hns]
  · by_cases hi : f16IsInf b
    · have his : ¬ f16IsSubnormal b := by
        intro hs
        unfold f16IsInf at hi
        unfold f16IsSubnormal at hs
        have h1 := hi.1
        have h2 := hs.1
        omega
      simp [hn, hi, his]
    · by_cases hz : f16IsZero b
      · have hzs : ¬ f16IsSubnormal b := by
          intro hs
          unfold f16IsSubnormal at hs
          unfold f16IsZero at hz
          have hd := f16Mag_decomp b
          rw [hz, hs.1] at hd
          exact hs.2 (by omega)
        simp [hn, hi, hz, hzs]
      · by_cases hs : f16IsSubnormal b
        · simp [hn, hi, hz, hs]
        · simp [hn, hi, hz, hs]

theorem f16FpCategory_eq_four_iff (b : Nat) :
    f16FpCategory b = 4 ↔ f16IsNormal b := by
  unfold f16FpCategory
  by_cases hn : f16IsNan b
  · have hnn : ¬ f16IsNormal b := fun h => f16IsNan_not_normal b hn h
    simp [hn, hnn]
  · by_cases hi : f16IsInf b
    · have hin : ¬ f16IsNormal b := fun h => f16IsInf_not_normal b hi h
      simp [hn, hi, hin]
    · by_cases hz : f16IsZero b
      · have hzn : ¬ f16IsNormal b := by
          intro hnorm
          exact f16IsNormal_not_zero b hnorm hz
        simp [hn, hi, hz, hzn]
      · by_cases hs : f16IsSubnormal b
        · have hsn : ¬ f16IsNormal b := by
            intro hnorm
            exact f16IsNormal_not_subnormal b hnorm hs
          simp [hn, hi, hz, hs, hsn]
        · simp only [if_neg hn, if_neg hi, if_neg hz, if_neg hs]
          rcases f16_classify_partition b with h | h | h | h | h
          · exact False.elim (hn h)
          · exact False.elim (hi h)
          · exact ⟨fun _ => h, fun _ => trivial⟩
          · exact False.elim (hs h)
          · exact False.elim (hz h)

theorem f16FpCategory_neg (b : Nat) :
    f16FpCategory (f16Neg b) = f16FpCategory b := by
  unfold f16FpCategory
  simp [f16IsNan_neg, f16IsInf_neg, f16IsZero_neg, f16IsSubnormal_neg]

theorem f16FpCategory_copysign (a b : Nat) :
    f16FpCategory (f16Copysign a b) = f16FpCategory a := by
  unfold f16FpCategory
  simp [f16IsNan_copysign, f16IsInf_copysign, f16IsZero_copysign,
    f16IsSubnormal_copysign]

theorem f16FpCategory_examples :
    f16FpCategory 32256 = 0 ∧
    f16FpCategory 31744 = 1 ∧
    f16FpCategory 64512 = 1 ∧
    f16FpCategory 0 = 2 ∧
    f16FpCategory 32768 = 2 ∧
    f16FpCategory 1 = 3 ∧
    f16FpCategory 1023 = 3 ∧
    f16FpCategory 1024 = 4 ∧
    f16FpCategory 15360 = 4 ∧
    f16FpCategory 48128 = 4 := by decide

end F16X

/-! ## f128x: double-double ordering, clamping, sign helpers and binary128 bit layout -/

namespace F128X

structure F128Z where
  hi : Int
  lo : Int
  deriving DecidableEq

def f128Z (hi lo : Int) : F128Z := ⟨hi, lo⟩

/-- Fixed Euclidean quotient on high components: floor for positive divisors,
ceil for negative divisors (matches `int128`-style Euclidean rounding). -/
def f128DivEuclidZ (a b : F128Z) : F128Z := f128Z (Int.ediv a.hi b.hi) 0

theorem f128DivEuclidZ_neg_seven_three :
    f128DivEuclidZ (f128Z (-7) 0) (f128Z 3 0) = f128Z (-3) 0 := by decide

theorem f128DivEuclidZ_seven_neg_three :
    f128DivEuclidZ (f128Z 7 0) (f128Z (-3) 0) = f128Z (-2) 0 := by decide

theorem f128DivEuclidZ_neg_seven_neg_three :
    f128DivEuclidZ (f128Z (-7) 0) (f128Z (-3) 0) = f128Z 3 0 := by decide

def f128Neg (a : F128Z) : F128Z := ⟨-a.hi, -a.lo⟩

def f128Cmp (a b : F128Z) : Int :=
  if a.hi < b.hi then -1
  else if a.hi > b.hi then 1
  else if a.lo < b.lo then -1
  else if a.lo > b.lo then 1
  else 0

theorem f128Cmp_refl (a : F128Z) : f128Cmp a a = 0 := by
  unfold f128Cmp
  simp

theorem f128Cmp_eq_zero_iff (a b : F128Z) :
    f128Cmp a b = 0 ↔ a.hi = b.hi ∧ a.lo = b.lo := by
  unfold f128Cmp
  by_cases h1 : a.hi < b.hi
  · have hne : a.hi ≠ b.hi := by omega
    simp [h1, hne]
  · by_cases h2 : a.hi > b.hi
    · have hne : a.hi ≠ b.hi := by omega
      simp [h1, h2, hne]
    · have heq : a.hi = b.hi := by omega
      by_cases h3 : a.lo < b.lo
      · have hne : a.lo ≠ b.lo := by omega
        simp [h1, h2, h3, heq, hne]
      · by_cases h4 : a.lo > b.lo
        · have hne : a.lo ≠ b.lo := by omega
          simp [h1, h2, h3, h4, heq, hne]
        · have hloeq : a.lo = b.lo := by omega
          simp [h1, h2, h3, h4, heq, hloeq]

theorem f128Cmp_lt_iff (a b : F128Z) :
    f128Cmp a b < 0 ↔ a.hi < b.hi ∨ (a.hi = b.hi ∧ a.lo < b.lo) := by
  unfold f128Cmp
  by_cases h1 : a.hi < b.hi
  · simp [h1]
  · by_cases h2 : a.hi > b.hi
    · have hne : a.hi ≠ b.hi := by omega
      simp [h1, h2, hne]
    · have heq : a.hi = b.hi := by omega
      by_cases h3 : a.lo < b.lo
      · simp [h1, h2, h3, heq]
      · by_cases h4 : a.lo > b.lo
        · have hne : a.lo ≠ b.lo := by omega
          simp [h1, h2, h3, h4, heq, hne]
        · have hloeq : a.lo = b.lo := by omega
          simp [h1, h2, h3, h4, heq, hloeq]

theorem f128Cmp_le_iff (a b : F128Z) :
    f128Cmp a b ≤ 0 ↔ a.hi < b.hi ∨ (a.hi = b.hi ∧ a.lo ≤ b.lo) := by
  unfold f128Cmp
  by_cases h1 : a.hi < b.hi
  · simp [h1]
  · by_cases h2 : a.hi > b.hi
    · have hne : a.hi ≠ b.hi := by omega
      simp [h1, h2, hne]
    · have heq : a.hi = b.hi := by omega
      by_cases h3 : a.lo < b.lo
      · simp [h1, h2, h3, heq]
        omega
      · by_cases h4 : a.lo > b.lo
        · have hne : a.lo ≠ b.lo := by omega
          simp [h1, h2, h3, h4, heq, hne]
        · have hloeq : a.lo = b.lo := by omega
          simp [h1, h2, h3, h4, heq, hloeq]

theorem f128Cmp_antisym (a b : F128Z) :
    f128Cmp a b = - f128Cmp b a := by
  unfold f128Cmp
  by_cases h1 : a.hi < b.hi
  · have hb1 : ¬ b.hi < a.hi := by omega
    have hb2 : b.hi > a.hi := by omega
    simp [h1, hb1, hb2]
  · by_cases h2 : a.hi > b.hi
    · have hb1 : b.hi < a.hi := by omega
      simp [h1, h2, hb1]
    · have heq : a.hi = b.hi := by omega
      have hb1 : ¬ b.hi < a.hi := by omega
      have hb2 : ¬ b.hi > a.hi := by omega
      by_cases h3 : a.lo < b.lo
      · have hb3 : ¬ b.lo < a.lo := by omega
        have hb4 : b.lo > a.lo := by omega
        simp [h1, h2, h3, hb1, hb2, hb3, hb4]
      · by_cases h4 : a.lo > b.lo
        · have hb3 : b.lo < a.lo := by omega
          have hb4 : ¬ b.lo > a.lo := by omega
          simp [h1, h2, h3, h4, hb1, hb2, hb3, hb4]
        · have hloeq : a.lo = b.lo := by omega
          have hb3 : ¬ b.lo < a.lo := by omega
          have hb4 : ¬ b.lo > a.lo := by omega
          simp [h1, h2, h3, h4, hb1, hb2, hb3, hb4]

theorem f128Cmp_trichotomy (a b : F128Z) :
    f128Cmp a b = -1 ∨ f128Cmp a b = 0 ∨ f128Cmp a b = 1 := by
  by_cases h1 : a.hi < b.hi
  · have hv : f128Cmp a b = -1 := by unfold f128Cmp; simp [h1]
    rw [hv]; exact Or.inl rfl
  · by_cases h2 : a.hi > b.hi
    · have hv : f128Cmp a b = 1 := by unfold f128Cmp; simp [h1, h2]
      rw [hv]; exact Or.inr (Or.inr rfl)
    · have heq : a.hi = b.hi := by omega
      by_cases h3 : a.lo < b.lo
      · have hv : f128Cmp a b = -1 := by unfold f128Cmp; simp [h1, h2, h3]
        rw [hv]; exact Or.inl rfl
      · by_cases h4 : a.lo > b.lo
        · have hv : f128Cmp a b = 1 := by unfold f128Cmp; simp [h1, h2, h3, h4]
          rw [hv]; exact Or.inr (Or.inr rfl)
        · have hloeq : a.lo = b.lo := by omega
          have hv : f128Cmp a b = 0 := by unfold f128Cmp; simp [h1, h2, h3, h4]
          rw [hv]; exact Or.inr (Or.inl rfl)

def f128Max (a b : F128Z) : F128Z :=
  if f128Cmp a b ≥ 0 then a else b

def f128Min (a b : F128Z) : F128Z :=
  if f128Cmp a b ≤ 0 then a else b

def f128Clamp (a lo hi : F128Z) : F128Z :=
  if f128Cmp a lo < 0 then lo
  else if f128Cmp a hi > 0 then hi
  else a

theorem f128Max_eq_left (a b : F128Z) (h : 0 ≤ f128Cmp a b) :
    f128Max a b = a := by
  unfold f128Max
  exact if_pos h

theorem f128Max_eq_right (a b : F128Z) (h : ¬ 0 ≤ f128Cmp a b) :
    f128Max a b = b := by
  unfold f128Max
  exact if_neg h

theorem f128Min_eq_left (a b : F128Z) (h : f128Cmp a b ≤ 0) :
    f128Min a b = a := by
  unfold f128Min
  exact if_pos h

theorem f128Min_eq_right (a b : F128Z) (h : ¬ f128Cmp a b ≤ 0) :
    f128Min a b = b := by
  unfold f128Min
  exact if_neg h

theorem f128Max_self (a : F128Z) : f128Max a a = a := by
  unfold f128Max
  rw [f128Cmp_refl]
  exact if_pos (by decide)

theorem f128Min_self (a : F128Z) : f128Min a a = a := by
  unfold f128Min
  rw [f128Cmp_refl]
  exact if_pos (by decide)

theorem f128Clamp_below (a lo hi : F128Z) (h : f128Cmp a lo < 0) :
    f128Clamp a lo hi = lo := by
  unfold f128Clamp
  exact if_pos h

theorem f128Clamp_above (a lo hi : F128Z)
    (hlo : ¬ f128Cmp a lo < 0) (hhi : 0 < f128Cmp a hi) :
    f128Clamp a lo hi = hi := by
  unfold f128Clamp
  rw [if_neg hlo]
  exact if_pos hhi

theorem f128Clamp_mid (a lo hi : F128Z)
    (hlo : ¬ f128Cmp a lo < 0) (hhi : ¬ 0 < f128Cmp a hi) :
    f128Clamp a lo hi = a := by
  unfold f128Clamp
  rw [if_neg hlo, if_neg hhi]

theorem f128Clamp_returns (a lo hi : F128Z) :
    f128Clamp a lo hi = lo ∨ f128Clamp a lo hi = hi ∨ f128Clamp a lo hi = a := by
  unfold f128Clamp
  by_cases h1 : f128Cmp a lo < 0
  · rw [if_pos h1]; exact Or.inl rfl
  · rw [if_neg h1]
    by_cases h2 : f128Cmp a hi > 0
    · rw [if_pos h2]; exact Or.inr (Or.inl rfl)
    · rw [if_neg h2]; exact Or.inr (Or.inr rfl)

theorem f128Neg_involutive (a : F128Z) : f128Neg (f128Neg a) = a := by
  cases a with
  | mk hi lo =>
      unfold f128Neg
      simp

def f128Abs (a : F128Z) : F128Z :=
  if a.hi < 0 then f128Neg a else a

def f128Copysign (a b : F128Z) : F128Z :=
  if (a.hi < 0) = (b.hi < 0) then a else f128Neg a

theorem f128Abs_hi_nonneg (a : F128Z) : 0 ≤ (f128Abs a).hi := by
  unfold f128Abs
  by_cases h : a.hi < 0
  · rw [if_pos h]
    unfold f128Neg
    simp only
    omega
  · rw [if_neg h]
    omega

theorem f128Abs_idempotent (a : F128Z) :
    f128Abs (f128Abs a) = f128Abs a := by
  by_cases h : a.hi < 0
  · have ha : f128Abs a = f128Neg a := by
      unfold f128Abs; exact if_pos h
    have hpos : ¬ (f128Neg a).hi < 0 := by
      unfold f128Neg; simp only; omega
    have hnb : f128Abs (f128Neg a) = f128Neg a := by
      unfold f128Abs; exact if_neg hpos
    rw [ha]
    exact hnb
  · have ha : f128Abs a = a := by
      unfold f128Abs; exact if_neg h
    rw [ha]
    unfold f128Abs
    exact if_neg h

theorem f128Abs_neg_of_hi_ne (a : F128Z) (ha : a.hi ≠ 0) :
    f128Abs (f128Neg a) = f128Abs a := by
  by_cases h : a.hi < 0
  · have ha' : f128Abs a = f128Neg a := by
      unfold f128Abs; exact if_pos h
    have hpos : ¬ (f128Neg a).hi < 0 := by
      unfold f128Neg; simp only; omega
    have hnb : f128Abs (f128Neg a) = f128Neg a := by
      unfold f128Abs; exact if_neg hpos
    rw [ha']
    exact hnb
  · have hpos : 0 < a.hi := by omega
    have ha' : f128Abs a = a := by
      unfold f128Abs; exact if_neg h
    have hneg : (f128Neg a).hi < 0 := by
      unfold f128Neg; simp only; omega
    have hnb : f128Abs (f128Neg a) = f128Neg (f128Neg a) := by
      unfold f128Abs; exact if_pos hneg
    rw [ha', hnb, f128Neg_involutive a]

theorem f128Copysign_same (a b : F128Z)
    (h : (a.hi < 0) = (b.hi < 0)) : f128Copysign a b = a := by
  unfold f128Copysign
  exact if_pos h

theorem f128Copysign_diff (a b : F128Z)
    (h : (a.hi < 0) ≠ (b.hi < 0)) : f128Copysign a b = f128Neg a := by
  unfold f128Copysign
  exact if_neg h

theorem f128Copysign_sign_of_hi_ne (a b : F128Z) (ha : a.hi ≠ 0) :
    (f128Copysign a b).hi < 0 ↔ b.hi < 0 := by
  unfold f128Copysign
  by_cases h : (a.hi < 0) = (b.hi < 0)
  · rw [if_pos h]
    rw [← h]
  · rw [if_neg h]
    unfold f128Neg
    simp only
    by_cases hb : b.hi < 0
    · by_cases hg : a.hi < 0
      · exact absurd (propext ⟨fun _ => hb, fun _ => hg⟩) h
      · have hlt : -a.hi < 0 := by omega
        exact iff_of_true hlt hb
    · by_cases hg : a.hi < 0
      · have hnlt : ¬ (-a.hi < 0) := by omega
        exact iff_of_false hnlt hb
      · exact absurd (propext ⟨fun h' => absurd h' hg, fun h' => absurd h' hb⟩) h

theorem f128Copysign_idempotent (a b : F128Z) (ha : a.hi ≠ 0) :
    f128Copysign (f128Copysign a b) b = f128Copysign a b := by
  have hs : ((f128Copysign a b).hi < 0) = (b.hi < 0) :=
    propext (f128Copysign_sign_of_hi_ne a b ha)
  exact f128Copysign_same (f128Copysign a b) b hs

def f128Split (value : Int) : Int × Int :=
  let p := value * 134217729
  let big := p - (p - value)
  let small := value - big
  (big, small)

theorem f128Split_fst (value : Int) : (f128Split value).1 = value := by
  unfold f128Split
  dsimp only
  omega

theorem f128Split_snd (value : Int) : (f128Split value).2 = 0 := by
  unfold f128Split
  dsimp only
  omega

theorem f128Split_recombine (value : Int) :
    (f128Split value).1 + (f128Split value).2 = value := by
  unfold f128Split
  dsimp only
  omega

structure F128Bits where
  l0 : Nat
  l1 : Nat
  l2 : Nat
  l3 : Nat
  deriving DecidableEq

def f128ExpMask : F128Bits := ⟨0, 0, 0, 2147418112⟩
def f128MantMask : F128Bits := ⟨4294967295, 4294967295, 4294967295, 65535⟩
def f128SignMask : F128Bits := ⟨0, 0, 0, 2147483648⟩

def f128WellBits (bits : F128Bits) : Prop :=
  bits.l0 < 4294967296 ∧ bits.l1 < 4294967296 ∧
  bits.l2 < 4294967296 ∧ bits.l3 < 4294967296

def f128DecodeSignNat (bits : F128Bits) : Nat :=
  (bits.l3 / 2147483648) % 2

def f128DecodeExp (bits : F128Bits) : Nat :=
  (bits.l3 / 65536) % 32768

def f128DecodeHigh (bits : F128Bits) : Nat :=
  (bits.l3 % 65536) * 137438953472 + bits.l2 * 32 +
    ((bits.l1 / 134217728) % 32)

def f128DecodeLow (bits : F128Bits) : Nat :=
  (bits.l1 % 134217728) * 4294967296 + bits.l0

def f128BitsZero : F128Bits := ⟨0, 0, 0, 0⟩
def f128BitsNegZero : F128Bits := ⟨0, 0, 0, 2147483648⟩
def f128BitsInf : F128Bits := ⟨0, 0, 0, 2147418112⟩
def f128BitsNan : F128Bits := ⟨0, 0, 0, 2147450880⟩

/-- Sign-bit toggle modeling `f128x_neg`'s bitwise sign flip. -/
def f128FlipSignBits (bits : F128Bits) : F128Bits :=
  { bits with l3 := bits.l3 ^^^ 2147483648 }

theorem f128FlipSignBits_zero :
    f128FlipSignBits f128BitsZero = f128BitsNegZero := by decide

theorem f128FlipSignBits_negZero :
    f128FlipSignBits f128BitsNegZero = f128BitsZero := by decide

theorem f128FlipSignBits_involutive (bits : F128Bits) :
    f128FlipSignBits (f128FlipSignBits bits) = bits := by
  cases bits with
  | mk l0 l1 l2 l3 =>
      unfold f128FlipSignBits
      simp only [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem f128SignMask_l3 : f128SignMask.l3 = 2147483648 := rfl
theorem f128ExpMask_l3 : f128ExpMask.l3 = 32767 * 65536 := by decide
theorem f128MantMask_l3 : f128MantMask.l3 = 65535 := rfl
theorem f128MantMask_l0_succ : f128MantMask.l0 + 1 = 4294967296 := by decide

theorem f128ExpMask_disjoint_sign :
    f128ExpMask.l3 &&& f128SignMask.l3 = 0 := by decide
theorem f128MantMask_disjoint_sign :
    f128MantMask.l3 &&& f128SignMask.l3 = 0 := by decide
theorem f128MantMask_disjoint_exp :
    f128MantMask.l3 &&& f128ExpMask.l3 = 0 := by decide

theorem f128DecodeExp_lt (bits : F128Bits) : f128DecodeExp bits < 32768 :=
  Nat.mod_lt _ (by decide)

theorem f128DecodeSignNat_lt (bits : F128Bits) : f128DecodeSignNat bits < 2 :=
  Nat.mod_lt _ (by decide)

theorem f128WellBits_constants :
    f128WellBits f128BitsZero ∧ f128WellBits f128BitsNegZero ∧
    f128WellBits f128BitsInf ∧ f128WellBits f128BitsNan := by
  unfold f128WellBits f128BitsZero f128BitsNegZero f128BitsInf f128BitsNan
  decide

theorem f128DecodeHigh_lt (bits : F128Bits) (h : f128WellBits bits) :
    f128DecodeHigh bits < 9007199254740992 := by
  unfold f128DecodeHigh
  rcases h with ⟨h0, h1, h2, h3⟩
  have hm : bits.l3 % 65536 < 65536 := Nat.mod_lt _ (by decide)
  have hq : (bits.l1 / 134217728) % 32 < 32 := Nat.mod_lt _ (by decide)
  omega

theorem f128DecodeLow_lt (bits : F128Bits) (h : f128WellBits bits) :
    f128DecodeLow bits < 576460752303423488 := by
  unfold f128DecodeLow
  rcases h with ⟨h0, h1, h2, h3⟩
  have hm : bits.l1 % 134217728 < 134217728 := Nat.mod_lt _ (by decide)
  omega

theorem f128BitsZero_decode :
    f128DecodeSignNat f128BitsZero = 0 ∧ f128DecodeExp f128BitsZero = 0 ∧
    f128DecodeHigh f128BitsZero = 0 ∧ f128DecodeLow f128BitsZero = 0 := by decide

theorem f128BitsNegZero_decode :
    f128DecodeSignNat f128BitsNegZero = 1 ∧ f128DecodeExp f128BitsNegZero = 0 ∧
    f128DecodeHigh f128BitsNegZero = 0 ∧ f128DecodeLow f128BitsNegZero = 0 := by decide

theorem f128BitsInf_decode :
    f128DecodeSignNat f128BitsInf = 0 ∧ f128DecodeExp f128BitsInf = 32767 ∧
    f128DecodeHigh f128BitsInf = 0 ∧ f128DecodeLow f128BitsInf = 0 := by decide

theorem f128BitsNan_decode :
    f128DecodeSignNat f128BitsNan = 0 ∧ f128DecodeExp f128BitsNan = 32767 ∧
    f128DecodeHigh f128BitsNan = 4503599627370496 ∧ f128DecodeLow f128BitsNan = 0 := by decide

end F128X

/-! ## int128: big-integer modular arithmetic, shifts, conversion predicates and bug witnesses -/

namespace Int128X

def M128 : Nat := 2 ^ 128
def H128 : Nat := 2 ^ 127
def U64_LIMIT : Nat := 2 ^ 64
def I64_SIGN : Nat := 2 ^ 63

theorem M128_pos : 0 < M128 := by
  unfold M128
  exact Nat.pow_pos (by decide)

theorem M128_two_H128 : 2 * H128 = M128 := by decide

theorem H128_lt_M128 : H128 < M128 := by decide

theorem mod128_lt (x : Nat) : x % M128 < M128 := Nat.mod_lt _ M128_pos

def mod128 (x : Nat) : Nat := x % M128

theorem mod128_is_mod (x : Nat) : mod128 x = x % M128 := rfl

theorem mod128_lt' (x : Nat) : mod128 x < M128 := mod128_lt x

theorem mod128_mod128 (x : Nat) : mod128 (mod128 x) = mod128 x := by
  unfold mod128
  exact Nat.mod_mod x M128

def add128 (a b : Nat) : Nat := (mod128 a + mod128 b) % M128

theorem add128_well (a b : Nat) : add128 a b < M128 :=
  Nat.mod_lt _ M128_pos

theorem add128_comm (a b : Nat) : add128 a b = add128 b a := by
  unfold add128
  rw [Nat.add_comm (mod128 a) (mod128 b)]

theorem add_assoc_mod (x y z : Nat) :
    (((x + y) % M128) + z) % M128 = (x + ((y + z) % M128)) % M128 := by
  rw [Nat.mod_add_mod (x + y) M128 z]
  rw [Nat.add_assoc]
  rw [Nat.add_mod_mod x (y + z) M128]

theorem add128_assoc (a b c : Nat) :
    add128 (add128 a b) c = add128 a (add128 b c) := by
  simp only [add128, mod128, Nat.mod_mod]
  exact add_assoc_mod (a % M128) (b % M128) (c % M128)

theorem add128_zero_right (a : Nat) : add128 a 0 = mod128 a := by
  unfold add128 mod128
  rw [Nat.zero_mod, Nat.add_zero, Nat.mod_mod]

theorem add128_zero_left (a : Nat) : add128 0 a = mod128 a := by
  rw [add128_comm]
  exact add128_zero_right a

def neg128 (x : Nat) : Nat := (M128 - mod128 x) % M128

theorem neg128_well (x : Nat) : neg128 x < M128 :=
  Nat.mod_lt _ M128_pos

theorem neg128_zero : neg128 0 = 0 := by
  unfold neg128 mod128
  rw [Nat.zero_mod, Nat.sub_zero, Nat.mod_self]

theorem neg128_one : neg128 1 = M128 - 1 := by
  unfold neg128 mod128
  have hM : 1 < M128 := by unfold M128; decide
  have h1 : 1 % M128 = 1 := Nat.mod_eq_of_lt hM
  have h2 : M128 - 1 < M128 := by omega
  rw [h1, Nat.mod_eq_of_lt h2]

theorem add128_neg_right (a : Nat) : add128 a (neg128 a) = 0 := by
  simp only [add128, neg128, mod128, Nat.mod_mod]
  have hx := Nat.mod_lt a M128_pos
  by_cases h : a % M128 = 0
  · rw [h]
    simp [Nat.mod_self]
  · have hlt : M128 - a % M128 < M128 := by omega
    have hsum : a % M128 + (M128 - a % M128) = M128 := by omega
    rw [Nat.add_mod_mod (a % M128) (M128 - a % M128) M128]
    rw [hsum, Nat.mod_self]

theorem add128_neg_left (a : Nat) : add128 (neg128 a) a = 0 := by
  rw [add128_comm]
  exact add128_neg_right a

theorem neg128_neg128 (a : Nat) : neg128 (neg128 a) = mod128 a := by
  simp only [neg128, mod128, Nat.mod_mod]
  have hx := Nat.mod_lt a M128_pos
  by_cases h : a % M128 = 0
  · rw [h]
    simp [Nat.mod_self]
  · have hlt : M128 - a % M128 < M128 := by omega
    rw [Nat.mod_eq_of_lt hlt]
    have hrew : M128 - (M128 - a % M128) = a % M128 := by omega
    rw [hrew, Nat.mod_mod]

def sub128 (a b : Nat) : Nat :=
  (mod128 a + (M128 - mod128 b)) % M128

theorem sub128_well (a b : Nat) : sub128 a b < M128 :=
  Nat.mod_lt _ M128_pos

theorem sub128_eq_add_neg (a b : Nat) :
    sub128 a b = add128 a (neg128 b) := by
  simp only [sub128, add128, neg128, mod128, Nat.mod_mod]
  rw [Nat.add_mod_mod]

theorem sub128_self (a : Nat) : sub128 a a = 0 := by
  rw [sub128_eq_add_neg]
  exact add128_neg_right a

def mul128 (a b : Nat) : Nat := (mod128 a * mod128 b) % M128

theorem mul128_well (a b : Nat) : mul128 a b < M128 :=
  Nat.mod_lt _ M128_pos

theorem mul128_comm (a b : Nat) : mul128 a b = mul128 b a := by
  unfold mul128
  rw [Nat.mul_comm (mod128 a) (mod128 b)]

theorem mul_assoc_mod (x y z : Nat) :
    (((x * y) % M128) * z) % M128 = (x * ((y * z) % M128)) % M128 := by
  rw [Nat.mod_mul_mod (x * y) z M128]
  rw [Nat.mul_mod_mod x (y * z) M128]
  rw [Nat.mul_assoc]

theorem mul128_assoc (a b c : Nat) :
    mul128 (mul128 a b) c = mul128 a (mul128 b c) := by
  simp only [mul128, mod128, Nat.mod_mod]
  exact mul_assoc_mod (a % M128) (b % M128) (c % M128)

theorem mul128_one_left (a : Nat) : mul128 1 a = mod128 a := by
  simp only [mul128, mod128, Nat.mod_mod]
  have h1 : 1 % M128 = 1 := by unfold M128; decide
  rw [h1, Nat.one_mul, Nat.mod_mod]

theorem mul128_one_right (a : Nat) : mul128 a 1 = mod128 a := by
  rw [mul128_comm]
  exact mul128_one_left a

theorem mul128_zero_left (a : Nat) : mul128 0 a = 0 := by
  unfold mul128 mod128
  rw [Nat.zero_mod, Nat.zero_mul, Nat.zero_mod]

theorem mul128_zero_right (a : Nat) : mul128 a 0 = 0 := by
  rw [mul128_comm]
  exact mul128_zero_left a

theorem mul_distrib_add_mod (x y z : Nat) :
    (((x + y) % M128) * z) % M128 =
    (((x * z) % M128) + ((y * z) % M128)) % M128 := by
  rw [Nat.mod_mul_mod (x + y) z M128]
  rw [Nat.add_mul]
  have h1 : (((x * z) % M128) + ((y * z) % M128)) % M128
      = (x * z + y * z) % M128 := by
    rw [Nat.mod_add_mod (x * z) M128 (y * z % M128)]
    rw [Nat.add_mod_mod (x * z) (y * z) M128]
  exact h1.symm

theorem mul128_distrib_add (a b c : Nat) :
    mul128 (add128 a b) c = add128 (mul128 a c) (mul128 b c) := by
  simp only [mul128, add128, mod128, Nat.mod_mod]
  exact mul_distrib_add_mod (a % M128) (b % M128) (c % M128)

def shl128 (a amount : Nat) : Nat :=
  if amount = 0 then mod128 a
  else if 128 ≤ amount then 0
  else (mod128 a * 2 ^ amount) % M128

def shr128 (a amount : Nat) : Nat :=
  if amount = 0 then mod128 a
  else if 128 ≤ amount then 0
  else mod128 a / 2 ^ amount

theorem shl128_zero_amount (a : Nat) : shl128 a 0 = mod128 a := by
  unfold shl128
  rw [if_pos rfl]

theorem shr128_zero_amount (a : Nat) : shr128 a 0 = mod128 a := by
  unfold shr128
  rw [if_pos rfl]

theorem shl128_large (a amount : Nat) (h : 128 ≤ amount) : shl128 a amount = 0 := by
  unfold shl128
  have hne : amount ≠ 0 := by omega
  rw [if_neg hne, if_pos h]

theorem shr128_large (a amount : Nat) (h : 128 ≤ amount) : shr128 a amount = 0 := by
  unfold shr128
  have hne : amount ≠ 0 := by omega
  rw [if_neg hne, if_pos h]

theorem shl128_well (a amount : Nat) : shl128 a amount < M128 := by
  unfold shl128
  by_cases h0 : amount = 0
  · rw [if_pos h0]; exact mod128_lt' a
  · rw [if_neg h0]
    by_cases hge : 128 ≤ amount
    · rw [if_pos hge]; exact M128_pos
    · rw [if_neg hge]; exact Nat.mod_lt _ M128_pos

theorem shr128_well (a amount : Nat) : shr128 a amount < M128 := by
  unfold shr128
  by_cases h0 : amount = 0
  · rw [if_pos h0]; exact mod128_lt' a
  · rw [if_neg h0]
    by_cases hge : 128 ≤ amount
    · rw [if_pos hge]; exact M128_pos
    · rw [if_neg hge]
      exact Nat.lt_of_le_of_lt (Nat.div_le_self (mod128 a) (2 ^ amount)) (mod128_lt' a)

theorem shl128_zero (amount : Nat) : shl128 0 amount = 0 := by
  unfold shl128 mod128
  by_cases h0 : amount = 0
  · rw [if_pos h0]; exact Nat.zero_mod M128
  · rw [if_neg h0]
    by_cases hge : 128 ≤ amount
    · rw [if_pos hge]
    · rw [if_neg hge]
      rw [Nat.zero_mod, Nat.zero_mul, Nat.zero_mod]

theorem shr128_zero (amount : Nat) : shr128 0 amount = 0 := by
  unfold shr128 mod128
  by_cases h0 : amount = 0
  · rw [if_pos h0]; exact Nat.zero_mod M128
  · rw [if_neg h0]
    by_cases hge : 128 ≤ amount
    · rw [if_pos hge]
    · rw [if_neg hge]
      rw [Nat.zero_mod, Nat.zero_div]

theorem shr128_shl128_of_lt (a amount : Nat) (h : amount < 128)
    (hfit : (mod128 a) * 2 ^ amount < M128) :
    shr128 (shl128 a amount) amount = mod128 a := by
  have hshl : shl128 a amount = (mod128 a) * 2 ^ amount := by
    unfold shl128
    by_cases h0 : amount = 0
    · rw [if_pos h0, h0, Nat.pow_zero, Nat.mul_one]
    · rw [if_neg h0, if_neg (by omega)]
      exact Nat.mod_eq_of_lt hfit
  by_cases h0 : amount = 0
  · rw [h0] at hshl ⊢
    rw [Nat.pow_zero, Nat.mul_one] at hshl
    rw [hshl]
    unfold shr128
    rw [if_pos rfl]
    exact mod128_mod128 a
  · have hne : amount ≠ 0 := h0
    rw [hshl]
    unfold shr128
    rw [if_neg hne, if_neg (by omega)]
    have hmod_eq : mod128 ((mod128 a) * 2 ^ amount) = (mod128 a) * 2 ^ amount := by
      unfold mod128
      exact Nat.mod_eq_of_lt hfit
    rw [hmod_eq]
    have hpos : 0 < 2 ^ amount := Nat.pow_pos (by decide : 0 < 2)
    rw [Nat.mul_comm (mod128 a) (2 ^ amount)]
    exact Nat.mul_div_right (mod128 a) hpos

theorem shl128_roundtrip_example :
    shr128 (shl128 5 3) 3 = 5 := by decide

theorem shl128_roundtrip_example2 :
    shr128 (shl128 123456789 80) 80 = 123456789 := by
  have hm := mod128_lt' 123456789
  -- concrete check is simpler and fast
  decide

theorem shr128_roundtrip_boundary :
    shr128 (shl128 1 127) 127 = 1 ∧ shr128 (shl128 1 128) 128 = 0 := by decide

def fitsU64 (x : Nat) : Prop := mod128 x < U64_LIMIT

def fitsI64 (x : Nat) : Prop :=
  mod128 x < I64_SIGN ∨ M128 - I64_SIGN ≤ mod128 x

theorem fitsU64_zero : fitsU64 0 := by
  unfold fitsU64 mod128 U64_LIMIT
  decide

theorem fitsU64_max : fitsU64 (U64_LIMIT - 1) := by
  unfold fitsU64 mod128 U64_LIMIT
  decide

theorem fitsU64_rejects_two64 : ¬ fitsU64 U64_LIMIT := by
  unfold fitsU64 mod128 U64_LIMIT
  decide

theorem fitsI64_max : fitsI64 (I64_SIGN - 1) := by
  unfold fitsI64 mod128 I64_SIGN M128
  decide

theorem fitsI64_rejects_min_positive : ¬ fitsI64 I64_SIGN := by
  unfold fitsI64 mod128 I64_SIGN M128
  decide

theorem fitsI64_min_negative : fitsI64 (M128 - I64_SIGN) := by
  unfold fitsI64 mod128 I64_SIGN M128
  decide

theorem fitsI64_rejects_below_min : ¬ fitsI64 (M128 - I64_SIGN - 1) := by
  unfold fitsI64 mod128 I64_SIGN M128
  decide

def fromU64 (x : Nat) : Nat := mod128 x
def toU64Raw (x : Nat) : Nat := mod128 x % U64_LIMIT

theorem fromU64_toU64Raw (x : Nat) (h : x < U64_LIMIT) :
    toU64Raw (fromU64 x) = x := by
  have hltM : x < M128 := by
    have hle : U64_LIMIT < M128 := by unfold U64_LIMIT M128; decide
    omega
  have hx : x % M128 = x := Nat.mod_eq_of_lt hltM
  unfold toU64Raw fromU64 mod128
  calc
    (x % M128 % M128) % U64_LIMIT
        = (x % M128) % U64_LIMIT := by rw [Nat.mod_mod x M128]
    _ = x % U64_LIMIT := by rw [hx]
    _ = x := Nat.mod_eq_of_lt h

theorem toU64Raw_drops_high_bits (x : Nat) :
    toU64Raw x = toU64Raw (mod128 x) := by
  unfold toU64Raw mod128
  rw [Nat.mod_mod]

def negBit (x : Nat) : Bool := decide (H128 ≤ mod128 x)

theorem negBit_zero : negBit 0 = false := by decide
theorem negBit_one : negBit 1 = false := by decide
theorem negBit_min : negBit H128 = true := by decide
theorem negBit_max : negBit (M128 - 1) = true := by decide

def cmpUnsigned (a b : Nat) : Int :=
  let x := mod128 a
  let y := mod128 b
  if x < y then -1 else if x > y then 1 else 0

def cmpSigned (a b : Nat) : Int :=
  let an := negBit a
  let bn := negBit b
  if an ≠ bn then (if an then -1 else 1)
  else if an then -cmpUnsigned a b
  else cmpUnsigned a b

def abs128 (x : Nat) : Nat :=
  if negBit x then neg128 x else mod128 x

/-- Fixed Rust truncating signed division: quotient truncates toward zero,
remainder carries the sign of the dividend. -/
def divTruncSigned (a b : Nat) : Nat :=
  let x := mod128 a
  let y := mod128 b
  if y = 0 then 0
  else
    let ua := abs128 x
    let ub := abs128 y
    let q := ua / ub
    if negBit x ≠ negBit y then neg128 q else mod128 q

def remTruncSigned (a b : Nat) : Nat :=
  let x := mod128 a
  let y := mod128 b
  if y = 0 then 0
  else
    let ua := abs128 x
    let ub := abs128 y
    let r := ua % ub
    if negBit x then neg128 r else mod128 r

def divFloorSigned (a b : Nat) : Nat :=
  let q := divTruncSigned a b
  let r := remTruncSigned a b
  if r ≠ 0 ∧ negBit a ≠ negBit b then sub128 q 1 else q

def checkedDivSigned (a b : Nat) : Option Nat :=
  let x := mod128 a
  let y := mod128 b
  if y = 0 then none
  else if x = H128 ∧ y = M128 - 1 then none
  else some (divTruncSigned x y)

def checkedRemSigned (a b : Nat) : Option Nat :=
  let x := mod128 a
  let y := mod128 b
  if y = 0 then none
  else if x = H128 ∧ y = M128 - 1 then none
  else some (remTruncSigned x y)

theorem divTruncSigned_neg_seven_three :
    divTruncSigned (neg128 7) 3 = neg128 2 := by decide

theorem remTruncSigned_neg_seven_three :
    remTruncSigned (neg128 7) 3 = neg128 1 := by decide

theorem divTruncSigned_seven_neg_three :
    divTruncSigned 7 (neg128 3) = neg128 2 := by decide

theorem remTruncSigned_seven_neg_three :
    remTruncSigned 7 (neg128 3) = 1 := by decide

theorem divTruncSigned_neg_seven_neg_three :
    divTruncSigned (neg128 7) (neg128 3) = 2 := by decide

theorem remTruncSigned_neg_seven_neg_three :
    remTruncSigned (neg128 7) (neg128 3) = neg128 1 := by decide

theorem checkedDivSigned_neg_seven_three :
    checkedDivSigned (neg128 7) 3 = some (neg128 2) := by decide

theorem checkedRemSigned_seven_neg_three :
    checkedRemSigned 7 (neg128 3) = some 1 := by decide

theorem checkedDivSigned_zero_none :
    checkedDivSigned 7 0 = none := by decide

theorem checkedDivSigned_min_minus_one_none :
    checkedDivSigned H128 (M128 - 1) = none := by decide

theorem checkedRemSigned_min_minus_one_none :
    checkedRemSigned H128 (M128 - 1) = none := by decide

theorem divFloorSigned_seven_neg_three :
    divFloorSigned 7 (neg128 3) = neg128 3 := by decide

theorem divFloorSigned_neg_seven_three :
    divFloorSigned (neg128 7) 3 = neg128 3 := by decide

def checkedAdd (a b : Nat) (signed : Bool) : Option Nat :=
  let x := mod128 a
  let y := mod128 b
  let s := add128 x y
  if signed then
    if negBit x = negBit y ∧ negBit s ≠ negBit x then none else some s
  else
    if s < x then none else some s

def checkedSub (a b : Nat) (signed : Bool) : Option Nat :=
  let x := mod128 a
  let y := mod128 b
  let s := sub128 x y
  if signed then
    if negBit x ≠ negBit y ∧ negBit s ≠ negBit x then none else some s
  else
    if x < y then none else some s

/-- Fixed signed multiplication check: verify the unsigned magnitude product
fits in 128 bits, then enforce the signed range (`H128` for negative results,
`H128 - 1` for nonnegative results). -/
def checkedMul (a b : Nat) (signed : Bool) : Option Nat :=
  let x := mod128 a
  let y := mod128 b
  let p := mul128 x y
  if !signed then
    if x = 0 ∨ y = 0 then some p
    else
      let q := p / y
      let r := p % y
      if r ≠ 0 ∨ q ≠ x then none else some p
  else
    if x = 0 ∨ y = 0 then some p
    else
      let ua := abs128 x
      let ub := abs128 y
      let up := mul128 ua ub
      let q := up / ub
      let r := up % ub
      if r ≠ 0 ∨ q ≠ ua then none
      else
        let neg := negBit x ≠ negBit y
        if neg then
          if cmpUnsigned up H128 > 0 then none
          else some (neg128 up)
        else
          if cmpUnsigned up (H128 - 1) > 0 then none
          else some up

def checkedNeg (a : Nat) (signed : Bool) : Option Nat :=
  if signed ∧ mod128 a = H128 then none else some (neg128 a)

def checkedAbs (a : Nat) : Option Nat :=
  if mod128 a = H128 then none
  else if negBit a then some (neg128 a)
  else some (mod128 a)

theorem checkedAdd_unsigned_accept_example :
    checkedAdd 1 2 false = some 3 := by decide

theorem checkedAdd_unsigned_overflow_example :
    checkedAdd (M128 - 1) 1 false = none := by decide

theorem checkedAdd_signed_accept_negative :
    checkedAdd 1 (M128 - 1) true = some 0 := by decide

theorem checkedAdd_signed_accept_min_plus_one :
    checkedAdd H128 1 true = some (H128 + 1) := by decide

theorem checkedAdd_signed_reject_positive_overflow :
    checkedAdd (H128 - 1) 1 true = none := by decide

theorem checkedAdd_signed_reject_negative_overflow :
    checkedAdd H128 (M128 - 1) true = none := by decide

theorem checkedSub_unsigned_accept_example :
    checkedSub 5 3 false = some 2 := by decide

theorem checkedSub_unsigned_underflow_example :
    checkedSub 0 1 false = none := by decide

theorem checkedSub_signed_accept_negative :
    checkedSub 0 (M128 - 1) true = some 1 := by decide

theorem checkedSub_signed_reject_min_minus_one :
    checkedSub H128 1 true = none := by decide

theorem checkedSub_signed_accept_min_minus_neg_one :
    checkedSub H128 (M128 - 1) true = some (H128 + 1) := by decide

theorem checkedNeg_min_signed_rejects :
    checkedNeg H128 true = none := by decide

theorem checkedNeg_min_unsigned_accepts :
    checkedNeg H128 false = some H128 := by decide

theorem checkedNeg_one_signed :
    checkedNeg 1 true = some (M128 - 1) := by decide

theorem checkedAbs_min_rejects :
    checkedAbs H128 = none := by decide

theorem checkedAbs_minus_one :
    checkedAbs (M128 - 1) = some 1 := by decide

theorem checkedAbs_five : checkedAbs 5 = some 5 := by decide

theorem checkedMul_unsigned_example :
    checkedMul 6 7 false = some 42 := by decide

theorem checkedMul_unsigned_overflow_example :
    checkedMul H128 2 false = none := by decide

theorem checkedMul_signed_negative_valid_pattern :
    mul128 2 (M128 - 1) = M128 - 2 := by decide

theorem checkedMul_signed_accept_valid_negative :
    checkedMul 2 (M128 - 1) true = some (M128 - 2) := by decide

theorem checkedMul_signed_accept_minus_one_times_minus_one :
    checkedMul (M128 - 1) (M128 - 1) true = some 1 := by decide

theorem checkedMul_signed_reject_positive_overflow :
    checkedMul (H128 - 1) 2 true = none := by decide

theorem checkedMul_signed_reject_min_times_two :
    checkedMul H128 2 true = none := by decide

theorem checkedMul_signed_reject_min_times_minus_one :
    checkedMul H128 (M128 - 1) true = none := by decide

def saturatingAdd (a b : Nat) (signed : Bool) : Nat :=
  match checkedAdd a b signed with
  | some v => v
  | none =>
      if signed then (if negBit a then H128 else H128 - 1)
      else M128 - 1

def saturatingSub (a b : Nat) (signed : Bool) : Nat :=
  match checkedSub a b signed with
  | some v => v
  | none =>
      if signed then (if negBit a then H128 else H128 - 1)
      else 0

def saturatingMul (a b : Nat) (signed : Bool) : Nat :=
  match checkedMul a b signed with
  | some v => v
  | none =>
      if !signed then M128 - 1
      else
        let neg := negBit a ≠ negBit b
        if neg then H128 else H128 - 1

theorem saturatingSub_unsigned_underflow_fixed :
    saturatingSub 0 1 false = 0 := by decide

theorem saturatingMul_unsigned_overflow_fixed :
    saturatingMul H128 2 false = M128 - 1 := by decide

theorem saturatingAdd_signed_positive_overflow_fixed :
    saturatingAdd (H128 - 1) 1 true = H128 - 1 := by decide

theorem saturatingSub_signed_positive_overflow_fixed :
    saturatingSub (H128 - 1) (M128 - 1) true = H128 - 1 := by decide

theorem saturatingSub_signed_negative_underflow_fixed :
    saturatingSub H128 1 true = H128 := by decide

theorem saturatingMul_signed_negative_overflow_fixed :
    saturatingMul H128 2 true = H128 := by decide

theorem saturatingMul_signed_positive_overflow_fixed :
    saturatingMul (H128 - 1) 2 true = H128 - 1 := by decide

theorem saturatingMul_signed_min_times_minus_one_fixed :
    saturatingMul H128 (M128 - 1) true = H128 - 1 := by decide

theorem saturatingAdd_unsigned_example :
    saturatingAdd (M128 - 1) 1 false = M128 - 1 := by decide

/-- Fixed non-power branch of `int128_next_power_of_two`: for a value whose
128-bit width is `width`, the source returns `1 << width` (overflowing to zero
when `width ≥ 128`, detected by the checked wrapper). -/
def nextPowerOfTwoSource (width : Nat) : Nat :=
  shl128 1 width

theorem nextPowerOfTwoSource_eq (width : Nat) (h : width < 128) :
    nextPowerOfTwoSource width = 2 ^ width := by
  unfold nextPowerOfTwoSource shl128
  by_cases h0 : width = 0
  · subst width
    simp [mod128, M128]
  · rw [if_neg h0, if_neg (by omega : ¬ 128 ≤ width)]
    have hone : mod128 1 = 1 := by
      unfold mod128
      exact Nat.mod_eq_of_lt (by unfold M128; decide)
    rw [hone, Nat.one_mul]
    exact Nat.mod_eq_of_lt (by
      have hpow := Nat.pow_lt_pow_right (by decide : 1 < 2) h
      unfold M128
      exact hpow)

theorem nextPowerOfTwoSource_three_width :
    nextPowerOfTwoSource 3 = 8 := by decide

theorem nextPowerOfTwoSource_two_width :
    nextPowerOfTwoSource 2 = 4 := by decide

theorem nextPowerOfTwoSource_overflow_width :
    nextPowerOfTwoSource 128 = 0 := by decide

theorem nextPowerOfTwoSource_larger_than_input (width : Nat)
    (hwide : width < 128) (hpos : 1 ≤ width) :
    2 ^ (width - 1) < nextPowerOfTwoSource width := by
  rw [nextPowerOfTwoSource_eq width hwide]
  exact Nat.pow_lt_pow_right (by decide : 1 < 2) (by omega : width - 1 < width)

theorem checkedNeg_none_iff (a : Nat) (signed : Bool) :
    checkedNeg a signed = none ↔
      signed = true ∧ mod128 a = H128 := by
  unfold checkedNeg
  by_cases h : signed = true ∧ mod128 a = H128
  · simp [h]
  · rw [if_neg h]
    simp [h]

theorem checkedNeg_some_neg128 (a : Nat) (signed : Bool)
    (h : ¬ (signed = true ∧ mod128 a = H128)) :
    checkedNeg a signed = some (neg128 a) := by
  unfold checkedNeg
  rw [if_neg h]

theorem checkedAbs_none_iff (a : Nat) :
    checkedAbs a = none ↔ mod128 a = H128 := by
  unfold checkedAbs
  by_cases h : mod128 a = H128
  · simp [h]
  · by_cases hb : negBit a <;> simp [h, hb]

theorem checkedAbs_eq_some_abs128 (a : Nat) (h : mod128 a ≠ H128) :
    checkedAbs a = some (abs128 a) := by
  unfold checkedAbs abs128
  by_cases hb : negBit a <;> simp [h, hb]

theorem saturatingAdd_of_checked (a b : Nat) (signed : Bool) (v : Nat)
    (h : checkedAdd a b signed = some v) :
    saturatingAdd a b signed = v := by
  unfold saturatingAdd
  rw [h]

theorem saturatingSub_of_checked (a b : Nat) (signed : Bool) (v : Nat)
    (h : checkedSub a b signed = some v) :
    saturatingSub a b signed = v := by
  unfold saturatingSub
  rw [h]

theorem saturatingMul_of_checked (a b : Nat) (signed : Bool) (v : Nat)
    (h : checkedMul a b signed = some v) :
    saturatingMul a b signed = v := by
  unfold saturatingMul
  rw [h]

theorem saturatingAdd_none_unsigned (a b : Nat)
    (h : checkedAdd a b false = none) :
    saturatingAdd a b false = M128 - 1 := by
  unfold saturatingAdd
  rw [h]
  simp

theorem saturatingSub_none_unsigned (a b : Nat)
    (h : checkedSub a b false = none) :
    saturatingSub a b false = 0 := by
  unfold saturatingSub
  rw [h]
  simp

theorem saturatingMul_none_unsigned (a b : Nat)
    (h : checkedMul a b false = none) :
    saturatingMul a b false = M128 - 1 := by
  unfold saturatingMul
  rw [h]
  simp

end Int128X

/-! ## os3x: permissions, open options, ancillary data, exit status and metadata builders -/

namespace Os3X

def modeWritableBits (mode : Nat) : Nat := mode &&& 146

def permReadonly (mode : Nat) : Prop := modeWritableBits mode = 0

def setReadonly (mode : Nat) (ro : Bool) : Nat :=
  if ro then mode ^^^ modeWritableBits mode
  else mode ||| 146

theorem mode_xor_clear_writable (mode : Nat) :
    (mode ^^^ (mode &&& 146)) &&& 146 = 0 := by
  rw [Nat.and_xor_distrib_right]
  have h : (mode &&& 146) &&& 146 = mode &&& 146 := by
    rw [Nat.and_assoc, Nat.and_self]
  rw [h, Nat.xor_self]

theorem perms_setReadonly_true (mode : Nat) :
    permReadonly (setReadonly mode true) := by
  unfold permReadonly setReadonly modeWritableBits
  simp only [if_true]
  exact mode_xor_clear_writable mode

theorem perms_setReadonly_false (mode : Nat) :
    ¬ permReadonly (setReadonly mode false) := by
  unfold permReadonly setReadonly modeWritableBits
  simp only [Bool.false_eq_true, if_false]
  rw [Nat.and_or_distrib_right]
  have h146 : 146 &&& 146 = 146 := Nat.and_self 146
  rw [h146]
  intro hzero
  have hle : 146 ≤ (mode &&& 146) ||| 146 := Nat.right_le_or
  omega

theorem perms_setReadonly_false_of_readonly (mode : Nat) (h : permReadonly mode) :
    setReadonly mode false = mode ||| 146 := by
  unfold setReadonly
  simp only [Bool.false_eq_true, if_false]

theorem perms_setReadonly_true_idempotent (mode : Nat) :
    setReadonly (setReadonly mode true) true = setReadonly mode true := by
  unfold setReadonly modeWritableBits
  simp only [if_true]
  rw [mode_xor_clear_writable mode, Nat.xor_zero]

theorem perms_setReadonly_examples :
    setReadonly 0 false = 146 ∧ setReadonly 420 true = 292 ∧
    permReadonly 292 ∧ ¬ permReadonly 420 := by
  unfold permReadonly modeWritableBits
  decide

structure OpenOptX where
  flags : Nat
  mode : Nat
  access : Nat
  share : Nat
  attrs : Nat
  qos : Nat

def openOptNew : OpenOptX :=
  { flags := 0, mode := 438, access := 0, share := 0, attrs := 0, qos := 0 }

def openOptCustomFlags (o : OpenOptX) (v : Nat) : OpenOptX := { o with flags := v }
def openOptMode (o : OpenOptX) (v : Nat) : OpenOptX := { o with mode := v }
def openOptAccess (o : OpenOptX) (v : Nat) : OpenOptX := { o with access := v }
def openOptShare (o : OpenOptX) (v : Nat) : OpenOptX := { o with share := v }
def openOptAttrs (o : OpenOptX) (v : Nat) : OpenOptX := { o with attrs := v }
def openOptQos (o : OpenOptX) (v : Nat) : OpenOptX := { o with qos := v }
def openOptFreezeAccess (o : OpenOptX) : OpenOptX := o
def openOptFreezeWrite (o : OpenOptX) : OpenOptX := o

theorem openOptNew_fields :
    openOptNew.flags = 0 ∧ openOptNew.mode = 438 ∧ openOptNew.access = 0 ∧
    openOptNew.share = 0 ∧ openOptNew.attrs = 0 ∧ openOptNew.qos = 0 := by
  decide

theorem openOptCustomFlags_fields (o : OpenOptX) (v : Nat) :
    (openOptCustomFlags o v).flags = v ∧
    (openOptCustomFlags o v).mode = o.mode := by
  simp [openOptCustomFlags]

theorem openOptMode_fields (o : OpenOptX) (v : Nat) :
    (openOptMode o v).mode = v ∧ (openOptMode o v).flags = o.flags := by
  simp [openOptMode]

theorem openOptAccess_fields (o : OpenOptX) (v : Nat) :
    (openOptAccess o v).access = v ∧ (openOptAccess o v).mode = o.mode := by
  simp [openOptAccess]

theorem openOptShare_fields (o : OpenOptX) (v : Nat) :
    (openOptShare o v).share = v ∧ (openOptShare o v).mode = o.mode := by
  simp [openOptShare]

theorem openOptAttrs_fields (o : OpenOptX) (v : Nat) :
    (openOptAttrs o v).attrs = v ∧ (openOptAttrs o v).mode = o.mode := by
  simp [openOptAttrs]

theorem openOptQos_fields (o : OpenOptX) (v : Nat) :
    (openOptQos o v).qos = v ∧ (openOptQos o v).mode = o.mode := by
  simp [openOptQos]

theorem openOptFreeze_identity (o : OpenOptX) :
    openOptFreezeAccess o = o ∧ openOptFreezeWrite o = o := by
  simp [openOptFreezeAccess, openOptFreezeWrite]

structure SocketCredX where
  pid : Nat
  uid : Nat
  gid : Nat

structure AncillaryX where
  fds : List Nat
  creds : List SocketCredX
  truncated : Bool

def ancillaryNew (capacity : Nat) : AncillaryX :=
  { fds := [], creds := [], truncated := false }

def ancillaryClear (a : AncillaryX) : AncillaryX :=
  { a with fds := [], creds := [], truncated := false }

def ancillaryIsEmpty (a : AncillaryX) : Prop := a.fds = [] ∧ a.creds = []

def ancillaryLen (a : AncillaryX) : Nat := a.fds.length + a.creds.length

def ancillaryCapacity (a : AncillaryX) : Nat := ancillaryLen a

def ancillaryAddFds (a : AncillaryX) (fds : List Nat) : AncillaryX :=
  { a with fds := a.fds ++ fds }

def ancillaryAddCred (a : AncillaryX) (pid uid gid : Nat) : AncillaryX :=
  { a with creds := a.creds ++ [⟨pid, uid, gid⟩] }

theorem ancillaryNew_empty (cap : Nat) :
    ancillaryIsEmpty (ancillaryNew cap) ∧ (ancillaryNew cap).truncated = false := by
  simp [ancillaryIsEmpty, ancillaryNew]

theorem ancillaryNew_len (cap : Nat) : ancillaryLen (ancillaryNew cap) = 0 := by
  simp [ancillaryLen, ancillaryNew]

theorem ancillaryClear_empty (a : AncillaryX) :
    ancillaryIsEmpty (ancillaryClear a) ∧ (ancillaryClear a).truncated = false := by
  simp [ancillaryIsEmpty, ancillaryClear]

theorem ancillaryClear_len (a : AncillaryX) : ancillaryLen (ancillaryClear a) = 0 := by
  simp [ancillaryLen, ancillaryClear]

theorem ancillaryCapacity_eq_len (a : AncillaryX) :
    ancillaryCapacity a = ancillaryLen a := rfl

theorem ancillaryAddFds_len (a : AncillaryX) (fds : List Nat) :
    ancillaryLen (ancillaryAddFds a fds) = ancillaryLen a + fds.length := by
  simp [ancillaryLen, ancillaryAddFds, Nat.add_assoc, Nat.add_left_comm, Nat.add_comm]

theorem ancillaryAddCred_len (a : AncillaryX) (pid uid gid : Nat) :
    ancillaryLen (ancillaryAddCred a pid uid gid) = ancillaryLen a + 1 := by
  simp [ancillaryLen, ancillaryAddCred, Nat.add_assoc]

theorem ancillaryAddCred_preserves_fds (a : AncillaryX) (pid uid gid : Nat) :
    (ancillaryAddCred a pid uid gid).fds = a.fds := rfl

theorem ancillaryAddFds_preserves_creds (a : AncillaryX) (fds : List Nat) :
    (ancillaryAddFds a fds).creds = a.creds := rfl

structure ExitStatusX where
  raw : Int

def exitFromRaw (raw : Int) : ExitStatusX := ⟨raw⟩

def exitIntoRaw (s : ExitStatusX) : Int := s.raw

def exitSignal (s : ExitStatusX) : Option Int :=
  if s.raw < 0 then some (-s.raw) else none

theorem exitFromInto_roundtrip (raw : Int) : exitIntoRaw (exitFromRaw raw) = raw := rfl

theorem exitSignal_negative (raw : Int) (h : raw < 0) :
    exitSignal (exitFromRaw raw) = some (-raw) := by
  unfold exitSignal exitFromRaw
  exact if_pos h

theorem exitSignal_nonnegative (raw : Int) (h : ¬ raw < 0) :
    exitSignal (exitFromRaw raw) = none := by
  unfold exitSignal exitFromRaw
  exact if_neg h

theorem exitSignal_neg_positive (raw : Int) (h : raw < 0) :
    ∃ n, exitSignal (exitFromRaw raw) = some n ∧ 0 < n := by
  refine ⟨-raw, exitSignal_negative raw h, ?_⟩
  omega

theorem exitSignal_examples :
    exitSignal (exitFromRaw (-9)) = some 9 ∧
    exitSignal (exitFromRaw 0) = none ∧
    exitSignal (exitFromRaw 5) = none := by decide

structure DirBuilderX where
  path_text : String
  mode : Nat

def dirBuilderNew : DirBuilderX := { path_text := "", mode := 511 }

def dirBuilderExtMode (b : DirBuilderX) (mode : Nat) : DirBuilderX :=
  { b with mode := mode }

theorem dirBuilderNew_fields :
    dirBuilderNew.mode = 511 ∧ dirBuilderNew.path_text = "" := by decide

theorem dirBuilderExtMode_fields (b : DirBuilderX) (mode : Nat) :
    (dirBuilderExtMode b mode).mode = mode ∧
    (dirBuilderExtMode b mode).path_text = b.path_text := by
  simp [dirBuilderExtMode]

structure DirX where
  path_text : String

def dirNew (p : String) : DirX := ⟨p⟩

theorem dirNew_path (p : String) : (dirNew p).path_text = p := rfl

structure UnixSocketAddrX where
  socket_path : String

def socketAddrAsPathname (a : UnixSocketAddrX) : Option String :=
  if a.socket_path = "" then none else some a.socket_path

def socketAddrIsUnnamed (a : UnixSocketAddrX) : Prop := a.socket_path = ""

theorem socketAddrAsPathname_none_iff (a : UnixSocketAddrX) :
    socketAddrAsPathname a = none ↔ socketAddrIsUnnamed a := by
  unfold socketAddrAsPathname socketAddrIsUnnamed
  by_cases h : a.socket_path = ""
  · simp [h]
  · simp [h]

theorem socketAddrAsPathname_some (a : UnixSocketAddrX) (h : ¬ socketAddrIsUnnamed a) :
    socketAddrAsPathname a = some a.socket_path := by
  unfold socketAddrAsPathname socketAddrIsUnnamed at *
  exact if_neg h

theorem socketAddr_examples :
    socketAddrAsPathname ⟨""⟩ = none ∧
    socketAddrAsPathname ⟨"/tmp/sock"⟩ = some "/tmp/sock" ∧
    socketAddrIsUnnamed ⟨""⟩ := by
  unfold socketAddrIsUnnamed
  decide

/-- XDG base-directory list splitting: drop empty entries; fall back to the
default list when no non-empty entry survives. -/
def xdgSplitList (raw : List String) (default : List String) : List String :=
  let kept := raw.filter (fun s => !s.isEmpty)
  if kept = [] then default else kept

def xdgSplitColon (s : String) : List String :=
  let parts := s.splitOn ":"
  parts.filter (fun p => !p.isEmpty)

theorem xdgSplitList_nil_raw (default : List String) :
    xdgSplitList [] default = default := by
  simp [xdgSplitList]

theorem xdgSplitList_default_of_only_empty (default : List String) :
    xdgSplitList [""] default = default := by
  simp [xdgSplitList]

theorem xdgSplitList_keeps (default : List String) (s : String) (h : !s.isEmpty) :
    xdgSplitList [s] default = [s] := by
  simp [xdgSplitList, h]

theorem xdgSplitList_examples :
    xdgSplitList ["/first", "/second", "", "/third", ""] ["/etc/xdg"] =
      ["/first", "/second", "/third"] ∧
    xdgSplitList [] ["/etc/xdg"] = ["/etc/xdg"] := by
  decide

structure XdgDirsIterX where
  items : List String
  pos : Nat
  deriving DecidableEq, Repr

def xdgDirsIterNew (items : List String) : XdgDirsIterX := ⟨items, 0⟩

def xdgDirsIterNext (it : XdgDirsIterX) : Option String × XdgDirsIterX :=
  match it.items.drop it.pos with
  | [] => (none, it)
  | x :: _ => (some x, { it with pos := it.pos + 1 })

def xdgDirsIterRemaining (it : XdgDirsIterX) : List String :=
  it.items.drop it.pos

theorem xdgDirsIterRemaining_eq_drop (it : XdgDirsIterX) :
    xdgDirsIterRemaining it = it.items.drop it.pos := rfl

theorem xdgDirsIterNext_none_iff (it : XdgDirsIterX) :
    (xdgDirsIterNext it).1 = none ↔ it.items.drop it.pos = [] := by
  unfold xdgDirsIterNext
  cases hd : it.items.drop it.pos with
  | nil => simp
  | cons x xs => simp

theorem xdgDirsIterNext_advances (it : XdgDirsIterX) (x : String) (xs : List String)
    (h : it.items.drop it.pos = x :: xs) :
    (xdgDirsIterNext it).2.pos = it.pos + 1 ∧
    (xdgDirsIterNext it).1 = some x := by
  unfold xdgDirsIterNext
  rw [h]
  simp

theorem xdgDirsIterNext_at_end (it : XdgDirsIterX)
    (h : it.items.drop it.pos = []) :
    xdgDirsIterNext it = (none, it) := by
  unfold xdgDirsIterNext
  rw [h]

theorem xdgDirsIter_remaining_length (it : XdgDirsIterX) :
    (xdgDirsIterRemaining it).length = it.items.length - it.pos := by
  unfold xdgDirsIterRemaining
  rw [List.length_drop]

theorem xdgDirsIter_remaining_le (it : XdgDirsIterX) :
    (xdgDirsIterRemaining it).length ≤ it.items.length := by
  rw [xdgDirsIter_remaining_length]
  omega

theorem xdgDirsIter_remaining_at_end (it : XdgDirsIterX)
    (h : it.items.length ≤ it.pos) :
    xdgDirsIterRemaining it = [] := by
  unfold xdgDirsIterRemaining
  exact List.drop_eq_nil_of_le h

theorem xdgDirsIter_examples :
    xdgDirsIterNew ["/a", "/b"] = ⟨["/a", "/b"], 0⟩ ∧
    (xdgDirsIterNext (xdgDirsIterNew ["/a", "/b"])).1 = some "/a" ∧
    (xdgDirsIterNext (xdgDirsIterNew ["/a", "/b"])).2.pos = 1 ∧
    xdgDirsIterRemaining (xdgDirsIterNew ["/a", "/b"]) = ["/a", "/b"] ∧
    xdgDirsIterRemaining ⟨["/a", "/b"], 1⟩ = ["/b"] ∧
    xdgDirsIterNext ⟨["/a"], 1⟩ = (none, ⟨["/a"], 1⟩) := by
  decide

end Os3X

/-! ## plat3x: borrowed buffers, I/O wrapper state, vectored writes and command environments -/

namespace Plat3X

structure BBufX where
  data : List Nat
  filled : Nat
  initCount : Nat

def bbufNew (start cap : Nat) : BBufX :=
  { data := List.replicate cap 0, filled := start, initCount := start }

def bbufCapacity (b : BBufX) : Nat := b.data.length
def bbufLen (b : BBufX) : Nat := b.filled
def bbufIsInit (b : BBufX) (i : Nat) : Prop := i < b.initCount

def bbufClear (b : BBufX) : BBufX := { b with filled := 0, initCount := 0 }

def bbufSetInit (b : BBufX) (length : Nat) : BBufX :=
  { b with initCount := length, filled := Nat.min b.filled length }

def bbufFilledBytes (b : BBufX) : List Nat := b.data.take b.filled
def bbufUnfilledBytes (b : BBufX) : List Nat := b.data.drop b.filled

theorem bbufNew_capacity (start cap : Nat) : bbufCapacity (bbufNew start cap) = cap := by
  simp [bbufCapacity, bbufNew]

theorem bbufNew_fields (start cap : Nat) :
    (bbufNew start cap).filled = start ∧ (bbufNew start cap).initCount = start := by
  simp [bbufNew]

theorem bbufClear_fields (b : BBufX) :
    (bbufClear b).filled = 0 ∧ (bbufClear b).initCount = 0 ∧
    bbufCapacity (bbufClear b) = bbufCapacity b := by
  simp [bbufClear, bbufCapacity]

theorem bbufClear_not_isInit (b : BBufX) (i : Nat) : ¬ bbufIsInit (bbufClear b) i := by
  simp [bbufIsInit, bbufClear]

theorem bbufSetInit_initCount (b : BBufX) (l : Nat) :
    (bbufSetInit b l).initCount = l := rfl

theorem bbufSetInit_filled_le (b : BBufX) (l : Nat) :
    (bbufSetInit b l).filled ≤ b.filled ∧ (bbufSetInit b l).filled ≤ l := by
  simp [bbufSetInit, Nat.min_le_left, Nat.min_le_right]

theorem bbufSetInit_isInit_iff (b : BBufX) (l i : Nat) :
    bbufIsInit (bbufSetInit b l) i ↔ i < l := by
  simp [bbufIsInit, bbufSetInit]

theorem bbufSetInit_capacity (b : BBufX) (l : Nat) :
    bbufCapacity (bbufSetInit b l) = bbufCapacity b := rfl

theorem bbufFilledBytes_length (b : BBufX) :
    (bbufFilledBytes b).length = Nat.min b.filled b.data.length := by
  simp [bbufFilledBytes]

theorem bbufUnfilledBytes_length (b : BBufX) :
    (bbufUnfilledBytes b).length = b.data.length - b.filled := by
  simp [bbufUnfilledBytes]

structure BCursorX where
  buf : BBufX
  pos : Nat

def bcurNew (b : BBufX) : BCursorX := { buf := b, pos := b.filled }

def bcurAdvance (c : BCursorX) (count : Nat) : BCursorX :=
  { buf := { c.buf with filled := Nat.max c.buf.filled (c.pos + count) },
    pos := c.pos + count }

def bcurAdvanceChecked (c : BCursorX) (count : Nat) : Option BCursorX :=
  if c.pos + count ≤ c.buf.data.length then some (bcurAdvance c count) else none

def bcurCapacity (c : BCursorX) : Nat := c.buf.data.length
def bcurIsInit (c : BCursorX) (i : Nat) : Prop := bbufIsInit c.buf i
def bcurReborrow (c : BCursorX) : BCursorX := c

def bcurEnsureInit (c : BCursorX) : BCursorX :=
  { c with buf := { c.buf with initCount := c.buf.data.length } }

def bcurAppendMeta (c : BCursorX) (len : Nat) : BCursorX :=
  let remaining := c.buf.data.length - c.pos
  let written := Nat.min len remaining
  let newPos := c.pos + written
  { buf := { c.buf with filled := Nat.max c.buf.filled newPos }, pos := newPos }

theorem bcurNew_pos (b : BBufX) : (bcurNew b).pos = b.filled := rfl

theorem bcurAdvance_pos (c : BCursorX) (count : Nat) :
    (bcurAdvance c count).pos = c.pos + count := rfl

theorem bcurAdvance_filled (c : BCursorX) (count : Nat) :
    (bcurAdvance c count).buf.filled = Nat.max c.buf.filled (c.pos + count) := rfl

theorem bcurAdvance_filled_ge_old (c : BCursorX) (count : Nat) :
    c.buf.filled ≤ (bcurAdvance c count).buf.filled := by
  simp [bcurAdvance, Nat.le_max_left]

theorem bcurAdvance_filled_ge_pos (c : BCursorX) (count : Nat) :
    c.pos + count ≤ (bcurAdvance c count).buf.filled := by
  simp [bcurAdvance, Nat.le_max_right]

theorem bcurAdvance_capacity (c : BCursorX) (count : Nat) :
    bcurCapacity (bcurAdvance c count) = bcurCapacity c := rfl

theorem bcurAdvanceChecked_some (c : BCursorX) (count : Nat)
    (h : c.pos + count ≤ c.buf.data.length) :
    bcurAdvanceChecked c count = some (bcurAdvance c count) := by
  unfold bcurAdvanceChecked
  exact if_pos h

theorem bcurAdvanceChecked_none (c : BCursorX) (count : Nat)
    (h : ¬ c.pos + count ≤ c.buf.data.length) :
    bcurAdvanceChecked c count = none := by
  unfold bcurAdvanceChecked
  exact if_neg h

theorem bcurAdvanceChecked_accepts_iff (c : BCursorX) (count : Nat) :
    (∃ c', bcurAdvanceChecked c count = some c') ↔ c.pos + count ≤ c.buf.data.length := by
  unfold bcurAdvanceChecked
  by_cases h : c.pos + count ≤ c.buf.data.length <;> simp [h]

theorem bcurAdvanceChecked_pos (c c' : BCursorX) (count : Nat)
    (h : bcurAdvanceChecked c count = some c') : c'.pos = c.pos + count := by
  by_cases hc : c.pos + count ≤ c.buf.data.length
  · rw [bcurAdvanceChecked_some c count hc] at h
    injection h with hEq
    rw [← hEq]
    rfl
  · rw [bcurAdvanceChecked_none c count hc] at h
    cases h

theorem bcurEnsureInit_initCount (c : BCursorX) :
    (bcurEnsureInit c).buf.initCount = bcurCapacity c := rfl

theorem bcurEnsureInit_isInit_iff (c : BCursorX) (i : Nat) :
    bbufIsInit (bcurEnsureInit c).buf i ↔ i < bcurCapacity c := by
  simp [bbufIsInit, bcurEnsureInit, bcurCapacity]

theorem bcurReborrow_identity (c : BCursorX) : bcurReborrow c = c := rfl

theorem bcurAppendMeta_pos_le_capacity (c : BCursorX) (len : Nat)
    (hpos : c.pos ≤ c.buf.data.length) :
    (bcurAppendMeta c len).pos ≤ c.buf.data.length := by
  unfold bcurAppendMeta
  dsimp only
  have hle : Nat.min len (c.buf.data.length - c.pos) ≤ c.buf.data.length - c.pos :=
    Nat.min_le_right _ _
  omega

theorem bcurAppendMeta_filled_ge_old (c : BCursorX) (len : Nat) :
    c.buf.filled ≤ (bcurAppendMeta c len).buf.filled := by
  unfold bcurAppendMeta
  exact Nat.le_max_left _ _

theorem bcurAppendMeta_filled_ge_pos (c : BCursorX) (len : Nat) :
    (bcurAppendMeta c len).pos ≤ (bcurAppendMeta c len).buf.filled := by
  unfold bcurAppendMeta
  exact Nat.le_max_right _ _

theorem bcurAppendMeta_capacity (c : BCursorX) (len : Nat) :
    bcurCapacity (bcurAppendMeta c len) = bcurCapacity c := rfl

structure TakeX where
  inner : Nat
  limit : Nat
  pos : Nat

def takeNew (inner limit : Nat) : TakeX := { inner := inner, limit := limit, pos := 0 }

def takeSetLimit (t : TakeX) (limit : Nat) : TakeX := { t with limit := limit }

theorem takeNew_fields (inner limit : Nat) :
    (takeNew inner limit).inner = inner ∧
    (takeNew inner limit).limit = limit ∧
    (takeNew inner limit).pos = 0 := by
  simp [takeNew]

theorem takeSetLimit_fields (t : TakeX) (limit : Nat) :
    (takeSetLimit t limit).limit = limit ∧
    (takeSetLimit t limit).inner = t.inner ∧
    (takeSetLimit t limit).pos = t.pos := by
  simp [takeSetLimit]

structure ChainX where
  first : Nat
  second : Nat

def chainNew (a b : Nat) : ChainX := { first := a, second := b }

theorem chainNew_getters (a b : Nat) :
    (chainNew a b).first = a ∧ (chainNew a b).second = b := by
  simp [chainNew]

structure CursorX where
  data : List Nat

def cursorNew (data : List Nat) : CursorX := ⟨data⟩

def cursorSplitAt (c : CursorX) (idx : Nat) : List Nat × List Nat :=
  (c.data.take idx, c.data.drop idx)

theorem cursorSplit_append (c : CursorX) (idx : Nat) :
    (cursorSplitAt c idx).1 ++ (cursorSplitAt c idx).2 = c.data :=
  List.take_append_drop idx c.data

theorem cursorSplit_fst_length_le (c : CursorX) (idx : Nat) :
    (cursorSplitAt c idx).1.length ≤ c.data.length := by
  simp [cursorSplitAt, List.length_take]
  omega

theorem cursorSplit_fst_length_le_at (c : CursorX) (idx : Nat) :
    (cursorSplitAt c idx).1.length ≤ idx := by
  simp [cursorSplitAt, List.length_take]
  exact Nat.min_le_left _ _

inductive SeekFromX where
  | start (v : Int)
  | current (v : Int)
  | end (v : Int)

def seekFromStart (v : Int) : SeekFromX := SeekFromX.start v
def seekFromCurrent (v : Int) : SeekFromX := SeekFromX.current v
def seekFromEnd (v : Int) : SeekFromX := SeekFromX.end v

theorem seekFromStart_inj {a b : Int} (h : seekFromStart a = seekFromStart b) : a = b := by
  injection h

theorem seekFromCurrent_inj {a b : Int} (h : seekFromCurrent a = seekFromCurrent b) : a = b := by
  injection h

theorem seekFromEnd_inj {a b : Int} (h : seekFromEnd a = seekFromEnd b) : a = b := by
  injection h

def writeVectoredTotal (chunks : List Nat) : Nat := chunks.sum

theorem writeVectoredTotal_nil : writeVectoredTotal [] = 0 := by
  simp [writeVectoredTotal]

theorem writeVectoredTotal_cons (h : Nat) (t : List Nat) :
    writeVectoredTotal (h :: t) = h + writeVectoredTotal t := by
  simp [writeVectoredTotal]

theorem writeVectoredTotal_append (a b : List Nat) :
    writeVectoredTotal (a ++ b) = writeVectoredTotal a + writeVectoredTotal b := by
  simp [writeVectoredTotal, List.sum_append]

theorem writeVectoredTotal_single (a : Nat) : writeVectoredTotal [a] = a := by
  simp [writeVectoredTotal]

def skipUntil (xs : List Nat) (delim : Nat) : Nat :=
  match xs with
  | [] => 0
  | b :: bs => if b = delim then 1 else 1 + skipUntil bs delim

theorem skipUntil_nil (delim : Nat) : skipUntil [] delim = 0 := rfl

theorem skipUntil_head_delim (delim : Nat) (xs : List Nat) :
    skipUntil (delim :: xs) delim = 1 := by
  simp [skipUntil]

theorem skipUntil_cons_ne (b : Nat) (xs : List Nat) (delim : Nat) (h : b ≠ delim) :
    skipUntil (b :: xs) delim = 1 + skipUntil xs delim := by
  simp [skipUntil, h]

theorem skipUntil_le_length (xs : List Nat) (delim : Nat) :
    skipUntil xs delim ≤ xs.length := by
  induction xs with
  | nil => simp [skipUntil]
  | cons b bs ih =>
      unfold skipUntil
      by_cases h : b = delim
      · simp [h]
      · simp [h]
        omega

theorem skipUntil_absent (xs : List Nat) (delim : Nat) (h : delim ∉ xs) :
    skipUntil xs delim = xs.length := by
  induction xs with
  | nil => simp [skipUntil]
  | cons b bs ih =>
      have hb : b ≠ delim := by intro he; apply h; simp [he]
      have hmem : delim ∉ bs := by intro hm; apply h; simp [hm]
      rw [skipUntil_cons_ne b bs delim hb, ih hmem]
      simp only [List.length_cons]
      omega

theorem skipUntil_examples :
    skipUntil [1, 2, 3] 2 = 2 ∧ skipUntil [1, 3, 4] 9 = 3 ∧
    skipUntil [] 0 = 0 := by decide

def envLookup (k : Nat) (l : List (Nat × Nat)) : Option Nat :=
  match l with
  | [] => none
  | (k', v) :: t => if k' = k then some v else envLookup k t

def envSet (l : List (Nat × Nat)) (k v : Nat) : List (Nat × Nat) :=
  (k, v) :: l

theorem envLookup_set_same (l : List (Nat × Nat)) (k v : Nat) :
    envLookup k (envSet l k v) = some v := by
  simp [envLookup, envSet]

theorem envLookup_set_other (l : List (Nat × Nat)) (k k' v : Nat) (h : k' ≠ k) :
    envLookup k' (envSet l k v) = envLookup k' l := by
  simp only [envLookup, envSet]
  rw [if_neg (Ne.symm h)]

structure CommandX where
  program : Nat
  args : List Nat
  cwd : Nat
  stdinData : List Nat
  env : List (Nat × Nat)
  envClear : Bool
  stdout : Nat
  stderr : Nat

def cmdNew (program : Nat) : CommandX :=
  { program := program, args := [], cwd := 0, stdinData := [],
    env := [], envClear := false, stdout := 0, stderr := 0 }

def cmdEnv (c : CommandX) (k v : Nat) : CommandX :=
  { c with env := envSet c.env k v }

def cmdEnvClear (c : CommandX) : CommandX :=
  { c with env := [], envClear := true }

def cmdGetCurrentDir (c : CommandX) : Option Nat :=
  if c.cwd = 0 then none else some c.cwd

theorem cmdNew_fields (p : Nat) :
    (cmdNew p).program = p ∧ (cmdNew p).env = [] ∧
    (cmdNew p).envClear = false ∧ (cmdNew p).stdout = 0 ∧ (cmdNew p).stderr = 0 := by
  simp [cmdNew]

theorem cmdEnv_preserves_program (c : CommandX) (k v : Nat) :
    (cmdEnv c k v).program = c.program := rfl

theorem cmdEnv_lookup_same (c : CommandX) (k v : Nat) :
    envLookup k (cmdEnv c k v).env = some v := by
  exact envLookup_set_same c.env k v

theorem cmdEnvClear_fields (c : CommandX) :
    (cmdEnvClear c).env = [] ∧ (cmdEnvClear c).envClear = true ∧
    (cmdEnvClear c).program = c.program := by
  simp [cmdEnvClear]

theorem cmdGetCurrentDir_none_iff (c : CommandX) :
    cmdGetCurrentDir c = none ↔ c.cwd = 0 := by
  unfold cmdGetCurrentDir
  by_cases h : c.cwd = 0
  · simp [h]
  · simp [h]

theorem cmdGetCurrentDir_some (c : CommandX) (h : c.cwd ≠ 0) :
    cmdGetCurrentDir c = some c.cwd := by
  unfold cmdGetCurrentDir
  exact if_neg h

def osReserveOk (len additional : Nat) : Prop :=
  additional ≤ 9223372036854775807 ∧ len + additional ≤ 9223372036854775807

theorem osReserveOk_zero (len : Nat) (h : len ≤ 9223372036854775807) :
    osReserveOk len 0 := by
  unfold osReserveOk
  omega

theorem osReserveOk_overflow_rejected (len additional : Nat)
    (h : 9223372036854775807 < len + additional) : ¬ osReserveOk len additional := by
  unfold osReserveOk
  omega

theorem osReserveOk_additional_bound (len additional : Nat)
    (h : osReserveOk len additional) : additional ≤ 9223372036854775807 := h.1

theorem osReserveOk_examples :
    osReserveOk 0 9223372036854775807 ∧
    ¬ osReserveOk 1 9223372036854775807 ∧
    ¬ osReserveOk 0 9223372036854775808 := by
  unfold osReserveOk
  decide

end Plat3X

/-! ## rc: reference-count state transitions for Rc/Weak/Arc and Boxed values -/

namespace RC

structure RcS where
  strong : Int
  weak : Int
  value : Nat

def rcNew (v : Nat) : RcS := { strong := 1, weak := 0, value := v }
def rcClone (s : RcS) : RcS := { s with strong := s.strong + 1 }
def rcStrong (s : RcS) : Int := s.strong
def rcWeakCount (s : RcS) : Int := s.weak
def rcDowngrade (s : RcS) : RcS := { s with weak := s.weak + 1 }

def rcUpgrade (s : RcS) : Option RcS :=
  if s.strong ≤ 0 then none else some { s with strong := s.strong + 1 }

def rcDrop (s : RcS) : RcS :=
  if 0 < s.strong then { s with strong := s.strong - 1 } else s

def rcWeakDrop (s : RcS) : RcS :=
  if 0 < s.weak then { s with weak := s.weak - 1 } else s

def rcTryUnwrap (s : RcS) : Option (Nat × RcS) :=
  if s.strong = 1 then some (s.value, { s with strong := 0 }) else none

def rcIntoInner (s : RcS) : Option Nat :=
  if s.strong = 1 then some s.value else none

def rcUnwrapOrClone (s : RcS) : Nat × RcS :=
  if s.strong = 1 then (s.value, { s with strong := 0 }) else (s.value, s)

def rcMakeMut (s : RcS) : RcS × RcS :=
  if s.strong = 1 then (s, s) else (rcDrop s, rcNew s.value)

def rcGet (s : RcS) : Nat := s.value
def rcSet (s : RcS) (v : Nat) : Nat × RcS := (s.value, { s with value := v })
def rcReplace (s : RcS) (v : Nat) : Nat × RcS := (s.value, { s with value := v })
def rcGetMut (s : RcS) : Option Nat := if s.strong = 1 then some s.value else none
def rcIsUnique (s : RcS) : Prop := s.strong = 1
def rcWeakExpired (s : RcS) : Prop := s.strong ≤ 0

def rcSwap (a b : RcS) : RcS × RcS :=
  ({ a with value := b.value }, { b with value := a.value })

theorem rcNew_counts (v : Nat) : (rcNew v).strong = 1 ∧ (rcNew v).weak = 0 := by
  simp [rcNew]

theorem rcNew_value (v : Nat) : (rcNew v).value = v := rfl

theorem rcClone_strong (s : RcS) : (rcClone s).strong = s.strong + 1 := rfl

theorem rcClone_preserves (s : RcS) :
    (rcClone s).weak = s.weak ∧ (rcClone s).value = s.value := by
  simp [rcClone]

theorem rcDowngrade_fields (s : RcS) :
    (rcDowngrade s).weak = s.weak + 1 ∧
    (rcDowngrade s).strong = s.strong ∧ (rcDowngrade s).value = s.value := by
  simp [rcDowngrade]

theorem rcUpgrade_none_iff (s : RcS) : rcUpgrade s = none ↔ s.strong ≤ 0 := by
  unfold rcUpgrade
  by_cases h : s.strong ≤ 0 <;> simp [h]

theorem rcUpgrade_some (s : RcS) (h : ¬ s.strong ≤ 0) :
    rcUpgrade s = some { s with strong := s.strong + 1 } := by
  unfold rcUpgrade
  exact if_neg h

theorem rcDowngrade_upgrade (s : RcS) (h : 0 < s.strong) :
    rcUpgrade (rcDowngrade s) =
      some { s with strong := s.strong + 1, weak := s.weak + 1 } := by
  have hnot : ¬ s.strong ≤ 0 := by omega
  unfold rcDowngrade rcUpgrade
  exact if_neg hnot

theorem rcDrop_positive (s : RcS) (h : 0 < s.strong) :
    (rcDrop s).strong = s.strong - 1 := by
  unfold rcDrop
  rw [if_pos h]

theorem rcDrop_nonpositive (s : RcS) (h : ¬ 0 < s.strong) : rcDrop s = s := by
  unfold rcDrop
  exact if_neg h

theorem rcDrop_preserves (s : RcS) :
    (rcDrop s).weak = s.weak ∧ (rcDrop s).value = s.value := by
  unfold rcDrop
  by_cases h : 0 < s.strong <;> simp [h]

theorem rcDrop_strong_nonneg (s : RcS) (h : 0 ≤ s.strong) :
    0 ≤ (rcDrop s).strong := by
  unfold rcDrop
  by_cases hp : 0 < s.strong
  · rw [if_pos hp]
    dsimp only
    omega
  · rw [if_neg hp]; exact h

theorem rcWeakDrop_positive (s : RcS) (h : 0 < s.weak) :
    (rcWeakDrop s).weak = s.weak - 1 := by
  unfold rcWeakDrop
  rw [if_pos h]

theorem rcWeakDrop_nonpositive (s : RcS) (h : ¬ 0 < s.weak) : rcWeakDrop s = s := by
  unfold rcWeakDrop
  exact if_neg h

theorem rcTryUnwrap_ok (s : RcS) (h : s.strong = 1) :
    rcTryUnwrap s = some (s.value, { s with strong := 0 }) := by
  unfold rcTryUnwrap
  exact if_pos h

theorem rcTryUnwrap_none (s : RcS) (h : s.strong ≠ 1) : rcTryUnwrap s = none := by
  unfold rcTryUnwrap
  exact if_neg h

theorem rcTryUnwrap_ok_props (s : RcS) (v : Nat) (st : RcS)
    (h : rcTryUnwrap s = some (v, st)) :
    v = s.value ∧ st.strong = 0 ∧ st.weak = s.weak ∧ st.value = s.value := by
  by_cases hs : s.strong = 1
  · rw [rcTryUnwrap_ok s hs] at h
    injection h with hpair
    injection hpair with hv hst
    rw [← hv, ← hst]
    simp
  · rw [rcTryUnwrap_none s hs] at h
    cases h

theorem rcTryUnwrap_none_iff (s : RcS) : rcTryUnwrap s = none ↔ s.strong ≠ 1 := by
  unfold rcTryUnwrap
  by_cases h : s.strong = 1 <;> simp [h]

theorem rcIntoInner_ok (s : RcS) (h : s.strong = 1) :
    rcIntoInner s = some s.value := by
  unfold rcIntoInner
  exact if_pos h

theorem rcIntoInner_none (s : RcS) (h : s.strong ≠ 1) : rcIntoInner s = none := by
  unfold rcIntoInner
  exact if_neg h

theorem rcIntoInner_some_iff (s : RcS) (v : Nat) :
    rcIntoInner s = some v ↔ s.strong = 1 ∧ v = s.value := by
  unfold rcIntoInner
  by_cases h : s.strong = 1
  · simp [h]
    constructor <;> intro hv <;> omega
  · simp [h]

theorem rcUnwrapOrClone_unique (s : RcS) (h : s.strong = 1) :
    rcUnwrapOrClone s = (s.value, { s with strong := 0 }) := by
  unfold rcUnwrapOrClone
  exact if_pos h

theorem rcUnwrapOrClone_shared (s : RcS) (h : s.strong ≠ 1) :
    rcUnwrapOrClone s = (s.value, s) := by
  unfold rcUnwrapOrClone
  exact if_neg h

theorem rcMakeMut_unique (s : RcS) (h : s.strong = 1) : rcMakeMut s = (s, s) := by
  unfold rcMakeMut
  exact if_pos h

theorem rcMakeMut_shared (s : RcS) (h : s.strong ≠ 1) :
    (rcMakeMut s).1 = rcDrop s ∧ (rcMakeMut s).2 = rcNew s.value := by
  unfold rcMakeMut
  rw [if_neg h]
  exact ⟨rfl, rfl⟩

theorem rcMakeMut_shared_result (s : RcS) (h : s.strong ≠ 1) :
    (rcMakeMut s).2.strong = 1 ∧ (rcMakeMut s).2.weak = 0 ∧
    (rcMakeMut s).2.value = s.value := by
  have hh := rcMakeMut_shared s h
  rw [hh.2]
  simp [rcNew]

theorem rcSet_fields (s : RcS) (v : Nat) :
    (rcSet s v).1 = s.value ∧ (rcSet s v).2.value = v := by
  simp [rcSet]

theorem rcGet_matches_value (s : RcS) : rcGet s = s.value := rfl

theorem rcGetMut_some_iff (s : RcS) (v : Nat) :
    rcGetMut s = some v ↔ s.strong = 1 ∧ v = s.value := by
  unfold rcGetMut
  by_cases h : s.strong = 1
  · simp [h]
    constructor <;> intro hv <;> omega
  · simp [h]

theorem rcIsUnique_iff (s : RcS) : rcIsUnique s ↔ s.strong = 1 := Iff.rfl

theorem rcWeakExpired_iff (s : RcS) : rcWeakExpired s ↔ s.strong ≤ 0 := Iff.rfl

theorem rcExpired_after_tryUnwrap (s : RcS) (v : Nat) (st : RcS)
    (h : rcTryUnwrap s = some (v, st)) : rcWeakExpired st := by
  have hp := rcTryUnwrap_ok_props s v st h
  unfold rcWeakExpired
  rw [hp.2.1]
  omega

theorem rcSwap_values (a b : RcS) :
    (rcSwap a b).1.value = b.value ∧ (rcSwap a b).2.value = a.value := by
  simp [rcSwap]

theorem rcSwap_involutive (a b : RcS) :
    rcSwap (rcSwap a b).1 (rcSwap a b).2 = (a, b) := by
  unfold rcSwap
  simp

-- Arc mirrors the same count state with single-thread-at-a-time semantics.

def arcNew := rcNew
def arcClone := rcClone
def arcDowngrade := rcDowngrade
def arcUpgrade := rcUpgrade
def arcDrop := rcDrop
def arcWeakDrop := rcWeakDrop
def arcMakeMut := rcMakeMut
def arcGet := rcGet

theorem arcNew_counts (v : Nat) :
    (arcNew v).strong = 1 ∧ (arcNew v).weak = 0 := rcNew_counts v

theorem arcClone_increments (s : RcS) : (arcClone s).strong = s.strong + 1 := rfl

theorem arcDowngrade_increments_weak (s : RcS) :
    (arcDowngrade s).weak = s.weak + 1 := rfl

theorem arcUpgrade_none_iff (s : RcS) : arcUpgrade s = none ↔ s.strong ≤ 0 :=
  rcUpgrade_none_iff s

theorem arcDrop_positive (s : RcS) (h : 0 < s.strong) :
    (arcDrop s).strong = s.strong - 1 := rcDrop_positive s h

theorem arcMakeMut_unique (s : RcS) (h : s.strong = 1) : arcMakeMut s = (s, s) :=
  rcMakeMut_unique s h

theorem arcDowngrade_upgrade (s : RcS) (h : 0 < s.strong) :
    arcUpgrade (arcDowngrade s) =
      some { s with strong := s.strong + 1, weak := s.weak + 1 } :=
  rcDowngrade_upgrade s h

-- Boxed values.

structure BoxS where
  value : Nat

def boxedNew (v : Nat) : BoxS := ⟨v⟩
def boxedGet (b : BoxS) : Nat := b.value
def boxedSet (b : BoxS) (v : Nat) : Nat × BoxS := (b.value, { b with value := v })
def boxedIntoInner (b : BoxS) : Nat := b.value
def boxedLeak (b : BoxS) : Nat := b.value
def boxedAsRef (b : BoxS) : Nat := b.value

theorem boxedNew_get (v : Nat) : boxedGet (boxedNew v) = v := rfl

theorem boxedSet_returns_old (b : BoxS) (v : Nat) :
    (boxedSet b v).1 = b.value ∧ (boxedSet b v).2.value = v := by
  simp [boxedSet]

theorem boxedGet_set (b : BoxS) (v : Nat) :
    boxedGet (boxedSet b v).2 = v := rfl

theorem boxedIntoInner_eq_get (b : BoxS) : boxedIntoInner b = boxedGet b := rfl

theorem boxedLeak_eq_get (b : BoxS) : boxedLeak b = boxedGet b := rfl

theorem boxedAsRef_eq_get (b : BoxS) : boxedAsRef b = boxedGet b := rfl

end RC

/-! ## rc2x: count reset helpers, uninitialized boxes, unique wrappers and boxed iteration -/

namespace RC2X

open RC

def weakNew : RcS := { strong := 0, weak := 0, value := 0 }

theorem weakNew_counts : weakNew.strong = 0 ∧ weakNew.weak = 0 := by
  simp [weakNew]

theorem weakNew_expired : rcWeakExpired weakNew := by
  unfold rcWeakExpired
  simp [weakNew]

def incrementStrong (s : RcS) : RcS := { s with strong := s.strong + 1 }
def decrementStrong (s : RcS) : RcS :=
  if s.strong > 0 then { s with strong := s.strong - 1 } else s

theorem incrementStrong_count (s : RcS) : (incrementStrong s).strong = s.strong + 1 := rfl

theorem decrementStrong_clamps_zero (s : RcS) (h : s.strong = 0) :
    (decrementStrong s).strong = 0 := by
  simp [decrementStrong, h]

theorem decrementStrong_strong_le (s : RcS) :
    (decrementStrong s).strong ≤ s.strong := by
  unfold decrementStrong
  by_cases h : s.strong > 0
  · simp only [h, if_true]
    omega
  · simp only [h, if_false]
    omega

theorem incrementStrong_decrementStrong (s : RcS) (h : 0 ≤ s.strong) :
    decrementStrong (incrementStrong s) = s := by
  unfold decrementStrong incrementStrong
  have hpos : s.strong + 1 > 0 := by omega
  simp [hpos]

theorem decrementStrong_preserves (s : RcS) :
    (decrementStrong s).weak = s.weak ∧ (decrementStrong s).value = s.value := by
  unfold decrementStrong
  by_cases h : s.strong > 0 <;> simp [h]

theorem incrementStrong_preserves (s : RcS) :
    (incrementStrong s).weak = s.weak ∧ (incrementStrong s).value = s.value := by
  simp [incrementStrong]

def resetCounts (s : RcS) : RcS := { s with strong := 1, weak := 0 }

theorem resetCounts_fields (s : RcS) :
    (resetCounts s).strong = 1 ∧ (resetCounts s).weak = 0 ∧
    (resetCounts s).value = s.value := by
  simp [resetCounts]

theorem resetCounts_idempotent (s : RcS) : resetCounts (resetCounts s) = resetCounts s := by
  unfold resetCounts
  simp

def boxNewUninit : Option Nat := none
def boxNewZeroed : Option Nat := none
def boxNewSlice (length : Nat) : List (Option Nat) := List.replicate length none
def boxNewZeroedSlice (length : Nat) : List (Option Nat) := boxNewSlice length

theorem boxNewUninit_isNone : boxNewUninit = none := rfl
theorem boxNewZeroed_isNone : boxNewZeroed = none := rfl

theorem boxNewSlice_length (length : Nat) : (boxNewSlice length).length = length := by
  simp [boxNewSlice]

theorem boxNewZeroedSlice_length (length : Nat) : (boxNewZeroedSlice length).length = length :=
  boxNewSlice_length length

def boxMap (f : Nat → Nat) (v : Nat) : Nat := f v
def boxTryMap (f : Nat → Option Nat) (v : Nat) : Option Nat := f v
def boxTake (v : Nat) : Option Nat := some v
def boxCloneFromRef (v : Nat) : Nat := v
def boxIntoBoxedSlice (v : Nat) : List Nat := [v]
def boxWrite (v newValue : Nat) : Nat × Nat := (v, newValue)

theorem boxMap_apply (f : Nat → Nat) (v : Nat) : boxMap f v = f v := rfl

theorem boxTryMap_some (f : Nat → Option Nat) (v w : Nat) (h : f v = some w) :
    boxTryMap f v = some w := h

theorem boxTryMap_none (f : Nat → Option Nat) (v : Nat) (h : f v = none) :
    boxTryMap f v = none := h

theorem boxTake_some (v : Nat) : boxTake v = some v := rfl

theorem boxCloneFromRef_eq (v : Nat) : boxCloneFromRef v = v := rfl

theorem boxIntoBoxedSlice_length (v : Nat) : (boxIntoBoxedSlice v).length = 1 := rfl

theorem boxWrite_fields (v newValue : Nat) :
    (boxWrite v newValue).1 = v ∧ (boxWrite v newValue).2 = newValue := by
  simp [boxWrite]

structure UniqueArcX where
  inner : RcS

def uniqueArcNew (v : Nat) : UniqueArcX := { inner := rcNew v }
def uniqueArcIntoArc (u : UniqueArcX) : RcS := u.inner
def uniqueArcDowngrade (u : UniqueArcX) : RcS := rcDowngrade u.inner
def uniqueArcMap (u : UniqueArcX) (f : Nat → Nat) : UniqueArcX :=
  { inner := rcNew (f u.inner.value) }
def uniqueArcTryMap (u : UniqueArcX) (f : Nat → Option Nat) : Option UniqueArcX :=
  match f u.inner.value with
  | some w => some { inner := rcNew w }
  | none => none

theorem uniqueArcNew_counts (v : Nat) :
    (uniqueArcNew v).inner.strong = 1 ∧ (uniqueArcNew v).inner.weak = 0 :=
  rcNew_counts v

theorem uniqueArcIntoArc_identity (u : UniqueArcX) : uniqueArcIntoArc u = u.inner := rfl

theorem uniqueArcDowngrade_weak (u : UniqueArcX) :
    (uniqueArcDowngrade u).weak = u.inner.weak + 1 := rfl

theorem uniqueArcMap_value (u : UniqueArcX) (f : Nat → Nat) :
    (uniqueArcMap u f).inner.value = f u.inner.value := rfl

theorem uniqueArcMap_counts (u : UniqueArcX) (f : Nat → Nat) :
    (uniqueArcMap u f).inner.strong = 1 ∧ (uniqueArcMap u f).inner.weak = 0 :=
  rcNew_counts (f u.inner.value)

theorem uniqueArcTryMap_some (u : UniqueArcX) (f : Nat → Option Nat) (w : Nat)
    (h : f u.inner.value = some w) :
    uniqueArcTryMap u f = some { inner := rcNew w } := by
  unfold uniqueArcTryMap
  rw [h]

theorem uniqueArcTryMap_none (u : UniqueArcX) (f : Nat → Option Nat)
    (h : f u.inner.value = none) : uniqueArcTryMap u f = none := by
  unfold uniqueArcTryMap
  rw [h]

structure UniqueRcX where
  inner : RcS

def uniqueRcNew (v : Nat) : UniqueRcX := { inner := rcNew v }
def uniqueRcIntoRc (u : UniqueRcX) : RcS := u.inner
def uniqueRcDowngrade (u : UniqueRcX) : RcS := rcDowngrade u.inner

theorem uniqueRcNew_counts (v : Nat) :
    (uniqueRcNew v).inner.strong = 1 ∧ (uniqueRcNew v).inner.weak = 0 :=
  rcNew_counts v

theorem uniqueRcIntoRc_identity (u : UniqueRcX) : uniqueRcIntoRc u = u.inner := rfl

theorem uniqueRcDowngrade_weak (u : UniqueRcX) :
    (uniqueRcDowngrade u).weak = u.inner.weak + 1 := rfl

def boxedIterNew (items : List Nat) : List Nat × Nat := (items, 0)

def boxedIterNext (items : List Nat) (idx : Nat) : Option (Nat × Nat) :=
  match items[idx]? with
  | some v => some (v, idx + 1)
  | none => none

theorem boxedIterNext_none_iff (items : List Nat) (idx : Nat) :
    boxedIterNext items idx = none ↔ items[idx]? = none := by
  unfold boxedIterNext
  cases items[idx]? <;> simp

theorem boxedIterNext_some (items : List Nat) (idx v : Nat)
    (h : items[idx]? = some v) :
    boxedIterNext items idx = some (v, idx + 1) := by
  unfold boxedIterNext
  rw [h]

theorem boxedIterNext_none_out_of_range (items : List Nat) (idx : Nat)
    (h : items.length ≤ idx) : boxedIterNext items idx = none := by
  rw [boxedIterNext_none_iff]
  exact List.getElem?_eq_none_iff.mpr h

theorem boxedIterNext_examples :
    boxedIterNext [10, 20] 0 = some (10, 1) ∧
    boxedIterNext [10, 20] 1 = some (20, 2) ∧
    boxedIterNext [10, 20] 2 = none := by decide

structure ThinBoxX where
  value : Nat

def thinBoxNew (v : Nat) : ThinBoxX := ⟨v⟩
def thinBoxIntoInner (b : ThinBoxX) : Nat := b.value

theorem thinBoxNew_intoInner (v : Nat) : thinBoxIntoInner (thinBoxNew v) = v := rfl

end RC2X

/-! ## simd: lane-wise helpers, masks, permutations and resize/shift contracts -/

namespace SimdX

def simdLength (xs : List Nat) : Nat := xs.length

def splat (lanes v : Nat) : List Nat := List.replicate lanes v

def mapLanes (f : Nat → Nat) (xs : List Nat) : List Nat := xs.map f

def mapLanes2 (f : Nat → Nat → Nat) : List Nat → List Nat → List Nat
  | [], [] => []
  | a :: as, b :: bs => f a b :: mapLanes2 f as bs
  | _, _ => []

def shiftMod64 (s : Nat) : Nat := s % 64

def shlLane (a s : Nat) : Nat := a * 2 ^ shiftMod64 s
def shrLane (a s : Nat) : Nat := a / 2 ^ shiftMod64 s

def reduceAll : List Bool → Bool
  | [] => true
  | b :: bs => b && reduceAll bs

def reduceAny : List Bool → Bool
  | [] => false
  | b :: bs => b || reduceAny bs

def bitAt (v i : Nat) : Bool := decide ((v / 2 ^ i) % 2 = 1)

def maskFromBits (v lanes : Nat) : List Bool :=
  (List.range lanes).map (fun i => bitAt v i)

def maskToBitsAux : Nat → List Bool → Nat
  | _, [] => 0
  | i, b :: bs => (if b then 2 ^ i else 0) + maskToBitsAux (i + 1) bs

def maskToBits (m : List Bool) : Nat := maskToBitsAux 0 m

def reverseLanes (xs : List Nat) : List Nat := xs.reverse

def rotateLeft (xs : List Nat) (count : Nat) : List Nat :=
  match xs with
  | [] => []
  | _ :: _ =>
      let sh := count % xs.length
      xs.drop sh ++ xs.take sh

def rotateRight (xs : List Nat) (count : Nat) : List Nat :=
  match xs with
  | [] => []
  | _ :: _ =>
      let s := xs.length
      rotateLeft xs ((s - count % s) % s)

def shiftLeftZeros (xs : List Nat) (count : Nat) : List Nat :=
  xs.drop count ++ List.replicate (Nat.min count xs.length) 0

def shiftRightZeros (xs : List Nat) (count : Nat) : List Nat :=
  List.replicate (Nat.min count xs.length) 0 ++ xs.take (xs.length - count)

def selectLanes : List Bool → List Nat → List Nat → List Nat
  | [], [], [] => []
  | m :: ms, x :: xs, y :: ys =>
      (if m then x else y) :: selectLanes ms xs ys
  | _, _, _ => []

def interleaveLanes : List Nat → List Nat → List Nat
  | [], [] => []
  | x :: xs, y :: ys => x :: y :: interleaveLanes xs ys
  | _, _ => []

def resizeLanes (xs : List Nat) (lanes v : Nat) : List Nat :=
  xs.take lanes ++ List.replicate (lanes - xs.length) v

theorem simdLength_eq (xs : List Nat) : simdLength xs = xs.length := rfl

theorem splat_length (lanes v : Nat) : (splat lanes v).length = lanes := by
  simp [splat]

theorem splat_zero (v : Nat) : splat 0 v = [] := rfl

theorem splat_one (v : Nat) : splat 1 v = [v] := rfl

theorem splat_all_eq (lanes v x : Nat) (h : x ∈ splat lanes v) : x = v := by
  simp [splat] at h
  exact h.2

theorem mapLanes_length (f : Nat → Nat) (xs : List Nat) :
    (mapLanes f xs).length = xs.length := by
  simp [mapLanes]

theorem mapLanes_splat (f : Nat → Nat) (lanes v : Nat) :
    mapLanes f (splat lanes v) = splat lanes (f v) := by
  simp [mapLanes, splat]

theorem mapLanes_map (f g : Nat → Nat) (xs : List Nat) :
    mapLanes f (mapLanes g xs) = mapLanes (fun x => f (g x)) xs := by
  simp [mapLanes, List.map_map]

theorem mapLanes2_length (f : Nat → Nat → Nat) (xs ys : List Nat)
    (h : xs.length = ys.length) :
    (mapLanes2 f xs ys).length = xs.length := by
  induction xs generalizing ys with
  | nil =>
      cases ys with
      | nil => rfl
      | cons y ys => simp at h
  | cons x xs ih =>
      cases ys with
      | nil => simp at h
      | cons y ys =>
          have h' : xs.length = ys.length := by simp at h; omega
          simp [mapLanes2, ih ys h']

theorem mapLanes2_add_comm (xs ys : List Nat) (h : xs.length = ys.length) :
    mapLanes2 (fun a b => a + b) xs ys = mapLanes2 (fun a b => a + b) ys xs := by
  induction xs generalizing ys with
  | nil =>
      cases ys with
      | nil => rfl
      | cons y ys => simp at h
  | cons x xs ih =>
      cases ys with
      | nil => simp at h
      | cons y ys =>
          have h' : xs.length = ys.length := by simp at h; omega
          simp [mapLanes2, Nat.add_comm, ih ys h']

theorem shiftMod64_add64 (s : Nat) : shiftMod64 (s + 64) = shiftMod64 s := by
  unfold shiftMod64
  rw [Nat.add_mod, Nat.mod_self, Nat.add_zero, Nat.mod_mod]

theorem shlLane_add64 (a s : Nat) : shlLane a (s + 64) = shlLane a s := by
  simp [shlLane, shiftMod64_add64]

theorem shrLane_add64 (a s : Nat) : shrLane a (s + 64) = shrLane a s := by
  simp [shrLane, shiftMod64_add64]

theorem shlLane_zero (a : Nat) : shlLane a 0 = a := by
  simp [shlLane, shiftMod64]

theorem shrLane_zero (a : Nat) : shrLane a 0 = a := by
  simp [shrLane, shiftMod64]

theorem reduceAll_nil : reduceAll [] = true := rfl
theorem reduceAll_true_cons (bs : List Bool) : reduceAll (true :: bs) = reduceAll bs := rfl
theorem reduceAll_false_cons (bs : List Bool) : reduceAll (false :: bs) = false := rfl
theorem reduceAny_nil : reduceAny [] = false := rfl
theorem reduceAny_true_cons (bs : List Bool) : reduceAny (true :: bs) = true := rfl
theorem reduceAny_false_cons (bs : List Bool) : reduceAny (false :: bs) = reduceAny bs := rfl

theorem reduceAll_append (xs ys : List Bool) :
    reduceAll (xs ++ ys) = (reduceAll xs && reduceAll ys) := by
  induction xs with
  | nil => simp [reduceAll]
  | cons b bs ih =>
      cases b <;> simp [reduceAll, ih]

theorem reduceAny_append (xs ys : List Bool) :
    reduceAny (xs ++ ys) = (reduceAny xs || reduceAny ys) := by
  induction xs with
  | nil => simp [reduceAny]
  | cons b bs ih =>
      cases b <;> simp [reduceAny, ih]

theorem reduceAll_append_iff (xs ys : List Bool) :
    reduceAll (xs ++ ys) = true ↔ reduceAll xs = true ∧ reduceAll ys = true := by
  rw [reduceAll_append]
  cases reduceAll xs <;> cases reduceAll ys <;> simp

theorem reduceAny_append_iff (xs ys : List Bool) :
    reduceAny (xs ++ ys) = false ↔ reduceAny xs = false ∧ reduceAny ys = false := by
  rw [reduceAny_append]
  cases reduceAny xs <;> cases reduceAny ys <;> simp

theorem maskFromBits_length (v lanes : Nat) : (maskFromBits v lanes).length = lanes := by
  simp [maskFromBits]

theorem maskFromBits_zero (lanes : Nat) :
    maskFromBits 0 lanes = List.replicate lanes false := by
  simp [maskFromBits, bitAt]
  rw [List.map_const', List.length_range]

theorem maskToBits_nil : maskToBits [] = 0 := rfl

theorem maskToBits_examples :
    maskToBits [true, false, true] = 5 ∧
    maskFromBits 5 3 = [true, false, true] := by decide

theorem reverseLanes_length (xs : List Nat) : (reverseLanes xs).length = xs.length := by
  simp [reverseLanes]

theorem reverseLanes_involutive (xs : List Nat) :
    reverseLanes (reverseLanes xs) = xs := by
  unfold reverseLanes
  exact List.reverse_reverse xs

theorem rotateLeft_length (xs : List Nat) (count : Nat) :
    (rotateLeft xs count).length = xs.length := by
  cases xs with
  | nil => simp [rotateLeft]
  | cons a tl =>
      unfold rotateLeft
      dsimp only
      rw [List.length_append, List.length_drop, List.length_take]
      have hlen : 0 < (a :: tl).length := by simp
      have hlt := Nat.mod_lt count hlen
      have hle : count % (a :: tl).length ≤ (a :: tl).length := by omega
      rw [Nat.min_eq_left hle]
      omega

theorem rotateLeft_zero (xs : List Nat) : rotateLeft xs 0 = xs := by
  cases xs with
  | nil => rfl
  | cons a tl =>
      unfold rotateLeft
      simp

theorem rotateLeft_length_multiple (xs : List Nat) (hne : xs ≠ []) :
    rotateLeft xs xs.length = xs := by
  cases xs with
  | nil => contradiction
  | cons a tl =>
      unfold rotateLeft
      simp [Nat.mod_self]

theorem rotateRight_length (xs : List Nat) (count : Nat) :
    (rotateRight xs count).length = xs.length := by
  cases xs with
  | nil => simp [rotateRight]
  | cons a tl =>
      unfold rotateRight
      dsimp only
      exact rotateLeft_length (a :: tl)
        (((a :: tl).length - count % (a :: tl).length) % (a :: tl).length)

theorem rotate_examples :
    rotateLeft [1, 2, 3, 4] 1 = [2, 3, 4, 1] ∧
    rotateRight [1, 2, 3, 4] 1 = [4, 1, 2, 3] := by decide

theorem shiftLeftZeros_length (xs : List Nat) (count : Nat) :
    (shiftLeftZeros xs count).length = xs.length := by
  unfold shiftLeftZeros
  rw [List.length_append, List.length_drop, List.length_replicate]
  simp only [Nat.min_eq_min]
  by_cases h : count ≤ xs.length
  · rw [Nat.min_eq_left h]
    omega
  · have hge : xs.length ≤ count := by omega
    rw [Nat.min_eq_right hge]
    have hzero : xs.length - count = 0 := by omega
    rw [hzero]
    omega

theorem shiftRightZeros_length (xs : List Nat) (count : Nat) :
    (shiftRightZeros xs count).length = xs.length := by
  unfold shiftRightZeros
  rw [List.length_append, List.length_replicate, List.length_take]
  simp only [Nat.min_eq_min]
  by_cases h : count ≤ xs.length
  · have hmin1 : min count xs.length = count := Nat.min_eq_left h
    have hle : xs.length - count ≤ xs.length := by omega
    have hmin2 : min (xs.length - count) xs.length = xs.length - count :=
      Nat.min_eq_left hle
    rw [hmin1, hmin2]
    omega
  · have hge : xs.length ≤ count := by omega
    have hmin1 : min count xs.length = xs.length := Nat.min_eq_right hge
    have hsub : xs.length - count = 0 := by omega
    have hmin2 : min 0 xs.length = 0 := Nat.min_eq_left (by omega)
    rw [hmin1, hsub, hmin2]
    omega

theorem shiftZeros_examples :
    shiftLeftZeros [1, 2, 3] 1 = [2, 3, 0] ∧
    shiftRightZeros [1, 2, 3] 1 = [0, 1, 2] := by decide

theorem selectLanes_length (mask : List Bool) (a b : List Nat)
    (ha : a.length = mask.length) (hb : b.length = mask.length) :
    (selectLanes mask a b).length = mask.length := by
  induction mask generalizing a b with
  | nil =>
      cases a with
      | nil =>
          cases b with
          | nil => rfl
          | cons y ys => simp at hb
      | cons x xs => simp at ha
  | cons m ms ih =>
      cases a with
      | nil => simp at ha
      | cons x xs =>
          cases b with
          | nil => simp at hb
          | cons y ys =>
              have ha' : xs.length = ms.length := by simp at ha; omega
              have hb' : ys.length = ms.length := by simp at hb; omega
              simp [selectLanes, ih xs ys ha' hb']

theorem selectLanes_example :
    selectLanes [true, false, true] [1, 2, 3] [4, 5, 6] = [1, 5, 3] := by decide

theorem interleaveLanes_length (a b : List Nat) (h : a.length = b.length) :
    (interleaveLanes a b).length = a.length + b.length := by
  induction a generalizing b with
  | nil =>
      cases b with
      | nil => simp [interleaveLanes]
      | cons y ys => simp at h
  | cons x xs ih =>
      cases b with
      | nil => simp at h
      | cons y ys =>
          have h' : xs.length = ys.length := by simp at h; omega
          simp [interleaveLanes, ih ys h']
          omega

theorem interleaveLanes_example :
    interleaveLanes [1, 2] [3, 4] = [1, 3, 2, 4] := by decide

theorem resizeLanes_length (xs : List Nat) (lanes v : Nat) :
    (resizeLanes xs lanes v).length = lanes := by
  unfold resizeLanes
  rw [List.length_append, List.length_take, List.length_replicate]
  by_cases h : lanes ≤ xs.length
  · have hmin : min lanes xs.length = lanes := Nat.min_eq_left h
    have hzero : lanes - xs.length = 0 := by omega
    rw [hmin, hzero]
    omega
  · have hge : xs.length ≤ lanes := by omega
    have hmin : min lanes xs.length = xs.length := Nat.min_eq_right hge
    rw [hmin]
    omega

theorem resizeLanes_example :
    resizeLanes [1, 2] 4 9 = [1, 2, 9, 9] ∧
    resizeLanes [1, 2, 3] 2 9 = [1, 2] := by decide

theorem mapLanes_lanes_example :
    mapLanes (fun x => x + 1) (splat 3 4) = [5, 5, 5] := by decide

end SimdX

/-! ## taskx: poll/waker/context state, future helpers and join semantics -/

namespace TaskX

inductive PollT where
  | ready (value : Nat)
  | pending

def pollIsReady : PollT → Bool
  | PollT.ready _ => true
  | PollT.pending => false

def pollIsPending : PollT → Bool
  | PollT.ready _ => false
  | PollT.pending => true

def pollMap (f : Nat → Nat) : PollT → PollT
  | PollT.ready v => PollT.ready (f v)
  | PollT.pending => PollT.pending

def pollJoin (a b : PollT) : PollT :=
  match a, b with
  | PollT.ready x, PollT.ready y => PollT.ready (x + y)
  | _, _ => PollT.pending

theorem pollIsReady_ready (v : Nat) : pollIsReady (PollT.ready v) = true := rfl

theorem pollIsReady_pending : pollIsReady PollT.pending = false := rfl

theorem pollIsPending_ready (v : Nat) : pollIsPending (PollT.ready v) = false := rfl

theorem pollIsPending_pending : pollIsPending PollT.pending = true := rfl

theorem pollIsPending_iff_not_ready (p : PollT) :
    pollIsPending p = true ↔ pollIsReady p = false := by
  cases p <;> simp [pollIsReady, pollIsPending]

theorem pollMap_ready (f : Nat → Nat) (v : Nat) :
    pollMap f (PollT.ready v) = PollT.ready (f v) := rfl

theorem pollMap_pending (f : Nat → Nat) :
    pollMap f PollT.pending = PollT.pending := rfl

theorem pollMap_preserves_ready (f : Nat → Nat) (p : PollT) :
    pollIsReady (pollMap f p) = pollIsReady p := by
  cases p <;> rfl

theorem pollJoin_ready_iff (a b : PollT) :
    pollIsReady (pollJoin a b) = true ↔
      pollIsReady a = true ∧ pollIsReady b = true := by
  cases a <;> cases b <;> simp [pollJoin, pollIsReady]

theorem pollJoin_value (a b : Nat) :
    pollJoin (PollT.ready a) (PollT.ready b) = PollT.ready (a + b) := rfl

theorem pollJoin_pending_left (b : PollT) : pollJoin PollT.pending b = PollT.pending := by
  cases b <;> rfl

theorem pollJoin_pending_right (a : PollT) : pollJoin a PollT.pending = PollT.pending := by
  cases a <;> rfl

structure RawWakerX where
  data : Int
  vtable : Int

structure RawWakerVTableX where
  clone_fn : Int
  wake_fn : Int
  wake_by_ref_fn : Int
  drop_fn : Int

structure WakerX where
  data : Int
  id : Int

structure LocalWakerX where
  data : Int
  id : Int

def wakerNew (data : Int) : WakerX := { data := data, id := 1 }
def wakerFromFnPtr : WakerX := { data := 0, id := 1 }
def wakerFromRaw (raw : RawWakerX) : WakerX := { data := raw.data, id := raw.vtable }
def wakerNoop : WakerX := { data := 0, id := 0 }

def localWakerNew (data : Int) : LocalWakerX := { data := data, id := 1 }
def localWakerFromRaw (raw : RawWakerX) : LocalWakerX :=
  { data := raw.data, id := raw.vtable }
def localWakerNoop : LocalWakerX := { data := 0, id := 0 }

def rawWakerNew (data vtable : Int) : RawWakerX := { data := data, vtable := vtable }

def rawWakerVTableNew (clone wake byRef drop : Int) : RawWakerVTableX :=
  { clone_fn := clone, wake_fn := wake, wake_by_ref_fn := byRef, drop_fn := drop }

def wakerWillWake (a b : WakerX) : Prop := a.id = b.id ∧ a.data = b.data

def localWakerWillWake (a b : LocalWakerX) : Prop := a.id = b.id ∧ a.data = b.data

theorem wakerNew_fields (data : Int) :
    (wakerNew data).data = data ∧ (wakerNew data).id = 1 := by simp [wakerNew]

theorem wakerFromRaw_fields (raw : RawWakerX) :
    (wakerFromRaw raw).data = raw.data ∧ (wakerFromRaw raw).id = raw.vtable := by
  simp [wakerFromRaw]

theorem wakerNoop_fields : wakerNoop.data = 0 ∧ wakerNoop.id = 0 := by simp [wakerNoop]

theorem wakerWillWake_refl (a : WakerX) : wakerWillWake a a := ⟨rfl, rfl⟩

theorem wakerWillWake_symm (a b : WakerX) (h : wakerWillWake a b) : wakerWillWake b a :=
  ⟨h.1.symm, h.2.symm⟩

theorem wakerWillWake_trans (a b c : WakerX)
    (hab : wakerWillWake a b) (hbc : wakerWillWake b c) : wakerWillWake a c :=
  ⟨hab.1.trans hbc.1, hab.2.trans hbc.2⟩

theorem wakerNew_willWake_same (data : Int) :
    wakerWillWake (wakerNew data) (wakerNew data) := ⟨rfl, rfl⟩

theorem wakerWillWake_fromRaw_iff (a b : RawWakerX) :
    wakerWillWake (wakerFromRaw a) (wakerFromRaw b) ↔
      a.vtable = b.vtable ∧ a.data = b.data := by
  unfold wakerWillWake wakerFromRaw
  constructor
  · intro h; exact ⟨h.1, h.2⟩
  · intro h; exact ⟨h.1, h.2⟩

theorem localWakerNew_fields (data : Int) :
    (localWakerNew data).data = data ∧ (localWakerNew data).id = 1 := by
  simp [localWakerNew]

theorem localWakerNoop_fields :
    localWakerNoop.data = 0 ∧ localWakerNoop.id = 0 := by simp [localWakerNoop]

theorem localWakerWillWake_refl (a : LocalWakerX) : localWakerWillWake a a := ⟨rfl, rfl⟩

theorem rawWakerNew_fields (data vtable : Int) :
    (rawWakerNew data vtable).data = data ∧ (rawWakerNew data vtable).vtable = vtable := by
  simp [rawWakerNew]

theorem rawWakerVTable_fields (c w r d : Int) :
    (rawWakerVTableNew c w r d).clone_fn = c ∧
    (rawWakerVTableNew c w r d).wake_fn = w ∧
    (rawWakerVTableNew c w r d).wake_by_ref_fn = r ∧
    (rawWakerVTableNew c w r d).drop_fn = d := by
  simp [rawWakerVTableNew]

structure TaskContextX where
  mainWaker : WakerX
  localWaker : LocalWakerX
  ext : Int

structure ContextBuilderX where
  builderWaker : WakerX
  builderLocal : LocalWakerX
  builderExt : Int

def contextNew (w : WakerX) : TaskContextX :=
  { mainWaker := w, localWaker := localWakerNoop, ext := 0 }

def contextFromWaker (w : WakerX) : TaskContextX := contextNew w

def contextBuilderNew : ContextBuilderX :=
  { builderWaker := wakerNoop, builderLocal := localWakerNoop, builderExt := 0 }

def builderWaker (b : ContextBuilderX) (w : WakerX) : ContextBuilderX :=
  { b with builderWaker := w }

def builderLocal (b : ContextBuilderX) (w : LocalWakerX) : ContextBuilderX :=
  { b with builderLocal := w }

def builderExt (b : ContextBuilderX) (v : Int) : ContextBuilderX :=
  { b with builderExt := v }

def builderBuild (b : ContextBuilderX) : TaskContextX :=
  { mainWaker := b.builderWaker, localWaker := b.builderLocal, ext := b.builderExt }

theorem contextNew_fields (w : WakerX) :
    (contextNew w).mainWaker = w ∧ (contextNew w).localWaker = localWakerNoop ∧
    (contextNew w).ext = 0 := by simp [contextNew]

theorem contextFromWaker_eq (w : WakerX) : contextFromWaker w = contextNew w := rfl

theorem contextBuilderNew_fields :
    contextBuilderNew.builderWaker = wakerNoop ∧
    contextBuilderNew.builderLocal = localWakerNoop ∧
    contextBuilderNew.builderExt = 0 := by simp [contextBuilderNew]

theorem builderWaker_fields (b : ContextBuilderX) (w : WakerX) :
    (builderWaker b w).builderWaker = w ∧
    (builderWaker b w).builderLocal = b.builderLocal ∧
    (builderWaker b w).builderExt = b.builderExt := by simp [builderWaker]

theorem builderLocal_fields (b : ContextBuilderX) (w : LocalWakerX) :
    (builderLocal b w).builderLocal = w ∧
    (builderLocal b w).builderWaker = b.builderWaker ∧
    (builderLocal b w).builderExt = b.builderExt := by simp [builderLocal]

theorem builderExt_fields (b : ContextBuilderX) (v : Int) :
    (builderExt b v).builderExt = v ∧
    (builderExt b v).builderWaker = b.builderWaker ∧
    (builderExt b v).builderLocal = b.builderLocal := by simp [builderExt]

theorem builderBuild_fields (b : ContextBuilderX) :
    (builderBuild b).mainWaker = b.builderWaker ∧
    (builderBuild b).localWaker = b.builderLocal ∧
    (builderBuild b).ext = b.builderExt := by simp [builderBuild]

structure ReadyFutureX where
  value : Nat

structure PollFnX where
  action : Unit → PollT

def futureReady (v : Nat) : ReadyFutureX := { value := v }
def futurePoll (f : ReadyFutureX) : PollT := PollT.ready f.value
def futureReadyIntoInner (f : ReadyFutureX) : Nat := f.value
def pollFnNew (action : Unit → PollT) : PollFnX := { action := action }
def pollFnCall (f : PollFnX) : PollT := f.action ()
def futureAsyncDrop (v : Nat) : Nat := v

theorem futureReady_value (v : Nat) : (futureReady v).value = v := rfl

theorem futureReady_intoInner (v : Nat) : futureReadyIntoInner (futureReady v) = v := rfl

theorem futurePoll_ready (v : Nat) : futurePoll (futureReady v) = PollT.ready v := rfl

theorem futurePoll_isReady (f : ReadyFutureX) : pollIsReady (futurePoll f) = true := rfl

theorem pollFnCall_apply (action : Unit → PollT) :
    pollFnCall (pollFnNew action) = action () := rfl

theorem futureAsyncDrop_identity (v : Nat) : futureAsyncDrop v = v := rfl

end TaskX

/-! ## transmutex: bit reinterpretation helpers, dual numbers and workgroup geometry -/

namespace TransmuteX

def bytesToIntAux : List Nat → Nat
  | [] => 0
  | b :: bs => (b % 256) + 256 * bytesToIntAux bs

def bytesToInteger (data : List Nat) : Option Nat :=
  if data.length ≤ 8 then some (bytesToIntAux data) else none

def integerToBytes (v : Nat) : List Nat :=
  (List.range 8).map (fun i => (v / 2 ^ (8 * i)) % 256)

theorem integerToBytes_length (v : Nat) : (integerToBytes v).length = 8 := by
  simp [integerToBytes]

theorem bytesToIntAux_nil : bytesToIntAux [] = 0 := rfl

theorem bytesToIntAux_cons (b : Nat) (bs : List Nat) :
    bytesToIntAux (b :: bs) = (b % 256) + 256 * bytesToIntAux bs := rfl

theorem bytesToInteger_reject (data : List Nat) (h : 8 < data.length) :
    bytesToInteger data = none := by
  unfold bytesToInteger
  rw [if_neg (by omega)]

theorem bytesToInteger_accept (data : List Nat) (h : data.length ≤ 8) :
    bytesToInteger data = some (bytesToIntAux data) := by
  unfold bytesToInteger
  rw [if_pos h]

theorem bytesToInteger_some_iff (data : List Nat) :
    (∃ n, bytesToInteger data = some n) ↔ data.length ≤ 8 := by
  unfold bytesToInteger
  by_cases h : data.length ≤ 8 <;> simp [h]

theorem transmutex_bytes_examples :
    bytesToInteger (integerToBytes 513) = some 513 ∧
    bytesToInteger [1, 2] = some 513 ∧
    bytesToInteger [1, 2, 3, 4, 5, 6, 7, 8, 9] = none := by decide

def integerToBool (v : Nat) : Bool := decide (v % 2 = 1)
def boolToInteger (b : Bool) : Nat := if b then 1 else 0

theorem boolToInteger_roundtrip (b : Bool) : integerToBool (boolToInteger b) = b := by
  cases b <;> simp [integerToBool, boolToInteger]

theorem integerToBool_even (k : Nat) : integerToBool (2 * k) = false := by
  simp [integerToBool]

theorem integerToBool_odd (k : Nat) : integerToBool (2 * k + 1) = true := by
  simp [integerToBool]

theorem boolToInteger_range (b : Bool) : boolToInteger b ≤ 1 := by
  cases b <;> simp [boolToInteger]

def integerToChar (v : Nat) : Nat := v % 1114112
def charToInteger (c : Nat) : Nat := c
def u8ToChar (v : Nat) : Nat := v % 256
def charToU8 (c : Nat) : Nat := c % 256
def f16ToU16 (v : Nat) : Nat := v % 65536

theorem integerToChar_lt (v : Nat) : integerToChar v < 1114112 :=
  Nat.mod_lt _ (by decide)

theorem u8ToChar_lt (v : Nat) : u8ToChar v < 256 :=
  Nat.mod_lt _ (by decide)

theorem charToU8_lt (c : Nat) : charToU8 c < 256 :=
  Nat.mod_lt _ (by decide)

theorem charToU8_u8ToChar (v : Nat) : charToU8 (u8ToChar v) = v % 256 := by
  simp [charToU8, u8ToChar, Nat.mod_mod]

theorem u8ToChar_charToU8 (v : Nat) (h : v < 256) : charToU8 (u8ToChar v) = v := by
  unfold charToU8 u8ToChar
  rw [Nat.mod_mod]
  exact Nat.mod_eq_of_lt h

theorem f16ToU16_lt (v : Nat) : f16ToU16 v < 65536 :=
  Nat.mod_lt _ (by decide)

theorem transmutex_char_examples :
    integerToChar 1114112 = 0 ∧ u8ToChar 257 = 1 ∧
    charToU8 257 = 1 ∧ f16ToU16 65536 = 0 := by decide

def transmuteCopyBits (source destination : Nat) : Nat := source
def transmuteIdentity (value : Nat) : Nat := value
def transmuteUnchecked (value : Nat) : Nat := value
def transmuteCopy (source destination : Nat) : Nat := source
def transmutePrefix (source destination : Nat) : Nat := source
def transmuteNeo (value : Nat) : Nat := value

theorem transmute_identity_family (v : Nat) :
    transmuteIdentity v = v ∧ transmuteUnchecked v = v ∧ transmuteNeo v = v := by
  simp [transmuteIdentity, transmuteUnchecked, transmuteNeo]

theorem transmute_copy_family (source destination : Nat) :
    transmuteCopyBits source destination = source ∧
    transmuteCopy source destination = source ∧
    transmutePrefix source destination = source := by
  simp [transmuteCopyBits, transmuteCopy, transmutePrefix]

structure DualI where
  val : Int
  der : Int

def dualNew (v d : Int) : DualI := { val := v, der := d }
def dualConst (v : Int) : DualI := { val := v, der := 0 }
def dualVariable (v : Int) : DualI := { val := v, der := 1 }

def dualAdd (a b : DualI) : DualI :=
  { val := a.val + b.val, der := a.der + b.der }

def dualSub (a b : DualI) : DualI :=
  { val := a.val - b.val, der := a.der - b.der }

def dualMul (a b : DualI) : DualI :=
  { val := a.val * b.val, der := a.der * b.val + a.val * b.der }

def autoDeriv (f : DualI → DualI) (point : Int) : Int :=
  (f (dualVariable point)).der

theorem dualConst_der (v : Int) : (dualConst v).der = 0 := rfl

theorem dualVariable_der (v : Int) : (dualVariable v).der = 1 := rfl

theorem dualNew_fields (v d : Int) : (dualNew v d).val = v ∧ (dualNew v d).der = d := by
  simp [dualNew]

theorem dualAdd_fields (a b : DualI) :
    (dualAdd a b).val = a.val + b.val ∧
    (dualAdd a b).der = a.der + b.der := by
  simp [dualAdd]

theorem dualSub_fields (a b : DualI) :
    (dualSub a b).val = a.val - b.val ∧
    (dualSub a b).der = a.der - b.der := by
  simp [dualSub]

theorem dualMul_value (a b : DualI) : (dualMul a b).val = a.val * b.val := rfl

theorem dualMul_derivative (a b : DualI) :
    (dualMul a b).der = a.der * b.val + a.val * b.der := rfl

theorem dualMul_const_derivative (a : DualI) (c : Int) :
    (dualMul a (dualConst c)).der = a.der * c := by
  simp [dualMul, dualConst]

theorem dualMul_variable_const (a : DualI) (c : Int) :
    (dualMul a (dualConst c)).val = a.val * c := by
  simp [dualMul, dualConst]

theorem autoDeriv_variable (point : Int) :
    autoDeriv (fun (x : DualI) => dualVariable x.val) point = 1 := rfl

theorem autoDeriv_constant (c point : Int) : autoDeriv (fun _ => dualConst c) point = 0 := rfl

theorem autoDeriv_identity (point : Int) : autoDeriv (fun x => x) point = 1 := rfl

def dualZero : DualI := { val := 0, der := 0 }
def dualOne : DualI := { val := 1, der := 0 }

theorem dualAdd_comm (a b : DualI) : dualAdd a b = dualAdd b a := by
  cases a; cases b
  simp [dualAdd, Int.add_comm]

theorem dualAdd_assoc (a b c : DualI) :
    dualAdd (dualAdd a b) c = dualAdd a (dualAdd b c) := by
  cases a; cases b; cases c
  simp [dualAdd, Int.add_assoc]

theorem dualAdd_zero_right (a : DualI) : dualAdd a dualZero = a := by
  cases a; simp [dualAdd, dualZero]

theorem dualAdd_zero_left (a : DualI) : dualAdd dualZero a = a := by
  cases a; simp [dualAdd, dualZero]

theorem dualMul_comm (a b : DualI) : dualMul a b = dualMul b a := by
  cases a; cases b
  simp [dualMul, Int.mul_comm, Int.add_comm]

theorem dualMul_assoc (a b c : DualI) :
    dualMul (dualMul a b) c = dualMul a (dualMul b c) := by
  cases a; cases b; cases c
  simp [dualMul, Int.mul_comm, Int.mul_left_comm, Int.add_comm,
    Int.add_left_comm, Int.mul_add]

theorem dualMul_one_left (a : DualI) : dualMul dualOne a = a := by
  cases a; simp [dualMul, dualOne]

theorem dualMul_one_right (a : DualI) : dualMul a dualOne = a := by
  cases a; simp [dualMul, dualOne]

theorem autoDeriv_add (f g : DualI → DualI) (point : Int) :
    autoDeriv (fun x => dualAdd (f x) (g x)) point =
      autoDeriv f point + autoDeriv g point := rfl

theorem autoDeriv_sub (f g : DualI → DualI) (point : Int) :
    autoDeriv (fun x => dualSub (f x) (g x)) point =
      autoDeriv f point - autoDeriv g point := rfl

theorem autoDeriv_mul (f g : DualI → DualI) (point : Int) :
    autoDeriv (fun x => dualMul (f x) (g x)) point =
      (f (dualVariable point)).der * (g (dualVariable point)).val +
      (f (dualVariable point)).val * (g (dualVariable point)).der := rfl

theorem autoDeriv_square (point : Int) :
    autoDeriv (fun x => dualMul x x) point = point + point := by
  simp [autoDeriv, dualMul, dualVariable]

theorem autoDeriv_linear (a b point : Int) :
    autoDeriv (fun x => dualAdd (dualConst b) (dualMul (dualConst a) x))
      point = a := by
  simp [autoDeriv, dualAdd, dualMul, dualConst, dualVariable]

structure WorkgroupConfigX where
  size : Nat
  groups : Nat
  ptr : Nat

def workgroupSize (size groups : Nat) : Option WorkgroupConfigX :=
  if size = 0 ∨ groups = 0 then none
  else some { size := size, groups := groups, ptr := size * groups * 8 }

def workgroupMem (w : WorkgroupConfigX) : Nat := w.size * 8
def dispatchPointer (w : WorkgroupConfigX) : Nat := w.ptr

theorem workgroupSize_none_iff (size groups : Nat) :
    workgroupSize size groups = none ↔ size = 0 ∨ groups = 0 := by
  unfold workgroupSize
  by_cases h : size = 0 ∨ groups = 0 <;> simp [h]

theorem workgroupSize_some (size groups : Nat) (h : ¬ (size = 0 ∨ groups = 0)) :
    workgroupSize size groups =
      some { size := size, groups := groups, ptr := size * groups * 8 } := by
  unfold workgroupSize
  exact if_neg h

theorem workgroupSize_fields (size groups : Nat) (h : ¬ (size = 0 ∨ groups = 0)) :
    ∃ w, workgroupSize size groups = some w ∧
      w.size = size ∧ w.groups = groups ∧ w.ptr = size * groups * 8 := by
  refine ⟨{ size := size, groups := groups, ptr := size * groups * 8 }, ?_, rfl, rfl, rfl⟩
  exact workgroupSize_some size groups h

theorem workgroupMem_eq (w : WorkgroupConfigX) : workgroupMem w = w.size * 8 := rfl

theorem dispatchPointer_eq (w : WorkgroupConfigX) : dispatchPointer w = w.ptr := rfl

theorem dispatchPointer_eq_mem_mul_groups (w : WorkgroupConfigX) :
    w.ptr = w.size * w.groups * 8 →
    w.ptr = workgroupMem w * w.groups := by
  intro h
  rw [h]
  simp [workgroupMem, Nat.mul_assoc, Nat.mul_comm, Nat.mul_left_comm]

theorem workgroupSize_ptr_eq (size groups : Nat) (h : ¬ (size = 0 ∨ groups = 0)) :
    ∃ w, workgroupSize size groups = some w ∧ w.ptr = size * groups * 8 := by
  obtain ⟨w, hw, _, _, hp⟩ := workgroupSize_fields size groups h
  exact ⟨w, hw, hp⟩

structure CapabilityM where
  name : String
  category : String
  supported : Bool
  helper : String
  deriving DecidableEq

def capabilityTableM : List CapabilityM :=
  [ ⟨"transmute", "scalar", true, "transmutex_transmute"⟩,
    ⟨"transmute_unchecked", "scalar", true, "transmutex_transmute_unchecked"⟩,
    ⟨"transmute_copy", "scalar", true, "transmutex_transmute_copy"⟩,
    ⟨"transmute_neo", "scalar", true, "transmutex_transmute_neo"⟩,
    ⟨"transmute_prefix", "scalar", true, "transmutex_transmute_prefix"⟩,
    ⟨"scalar_bit_reinterpret", "scalar", true,
      "transmutex_integer_to_bytes/bytes_to_integer/f64_to_u64/u64_to_f64/f32_to_u32/u32_to_f32"⟩,
    ⟨"maybeuninit_as_bytes", "maybeuninit", true,
      "transmutex_maybeuninit_as_bytes"⟩,
    ⟨"maybeuninit_as_bytes_mut", "maybeuninit", false,
      "transmutex_maybeuninit_as_bytes_mut"⟩,
    ⟨"autodiff", "intrinsic", true, "transmutex_autodiff_derivative"⟩,
    ⟨"gpu_workgroup_size", "gpu", true, "transmutex_workgroup_size"⟩,
    ⟨"gpu_dispatch_pointer", "gpu", true, "transmutex_dispatch_pointer"⟩ ]

def capabilityFindM (name : String) : Option CapabilityM :=
  capabilityTableM.find? (fun e => decide (e.name = name))

def capabilitySupportedM (name : String) : Bool :=
  match capabilityFindM name with
  | some e => e.supported
  | none => false

theorem transmutex_capability_table_length :
    capabilityTableM.length = 11 := rfl

theorem transmutex_capability_supported_examples :
    capabilitySupportedM "transmute" = true ∧
    capabilitySupportedM "autodiff" = true ∧
    capabilitySupportedM "maybeuninit_as_bytes_mut" = false ∧
    capabilitySupportedM "not_a_capability" = false := by decide

theorem transmutex_capability_find_example :
    capabilityFindM "transmute" =
      some ⟨"transmute", "scalar", true, "transmutex_transmute"⟩ := rfl

theorem workgroupSize_ptr_pos (size groups : Nat)
    (h : ¬ (size = 0 ∨ groups = 0)) :
    ∃ w, workgroupSize size groups = some w ∧ 0 < w.ptr := by
  refine ⟨{ size := size, groups := groups, ptr := size * groups * 8 },
    workgroupSize_some size groups h, ?_⟩
  have hs : 0 < size := Nat.pos_of_ne_zero (fun h0 => h (Or.inl h0))
  have hg : 0 < groups := Nat.pos_of_ne_zero (fun h0 => h (Or.inr h0))
  exact Nat.mul_pos (Nat.mul_pos hs hg) (by decide)

theorem capabilityTableM_category_counts :
    (capabilityTableM.filter (fun e => e.category = "scalar")).length = 6 ∧
    (capabilityTableM.filter (fun e => e.category = "maybeuninit")).length = 2 ∧
    (capabilityTableM.filter (fun e => e.category = "intrinsic")).length = 1 ∧
    (capabilityTableM.filter (fun e => e.category = "gpu")).length = 2 := by
  decide

theorem capabilityTableM_supported_counts :
    (capabilityTableM.filter (fun e => e.supported = true)).length = 10 ∧
    (capabilityTableM.filter (fun e => e.supported = false)).length = 1 := by
  decide

theorem capabilityTableM_supported_entries :
    capabilitySupportedM "transmute" = true ∧
    capabilitySupportedM "transmute_unchecked" = true ∧
    capabilitySupportedM "transmute_copy" = true ∧
    capabilitySupportedM "transmute_neo" = true ∧
    capabilitySupportedM "transmute_prefix" = true ∧
    capabilitySupportedM "scalar_bit_reinterpret" = true ∧
    capabilitySupportedM "maybeuninit_as_bytes" = true ∧
    capabilitySupportedM "maybeuninit_as_bytes_mut" = false ∧
    capabilitySupportedM "autodiff" = true ∧
    capabilitySupportedM "gpu_workgroup_size" = true ∧
    capabilitySupportedM "gpu_dispatch_pointer" = true ∧
    capabilitySupportedM "not_a_capability" = false := by
  decide

theorem capabilityFindM_some_mem (name : String) (e : CapabilityM)
    (h : capabilityFindM name = some e) : e ∈ capabilityTableM := by
  unfold capabilityFindM at h
  exact List.mem_of_find?_eq_some h

theorem capabilityFindM_some_name (name : String) (e : CapabilityM)
    (h : capabilityFindM name = some e) : e.name = name := by
  unfold capabilityFindM at h
  have hp : (fun e : CapabilityM => decide (e.name = name)) e = true :=
    List.find?_some (l := capabilityTableM)
      (p := fun e : CapabilityM => decide (e.name = name)) (a := e) h
  exact of_decide_eq_true hp

theorem capabilityFindM_none_iff (name : String) :
    capabilityFindM name = none ↔
      ∀ e ∈ capabilityTableM, e.name ≠ name := by
  unfold capabilityFindM
  rw [List.find?_eq_none]
  constructor
  · intro h e he heq
    apply h e he
    simp [heq]
  · intro h e he hdec
    exact h e he (of_decide_eq_true hdec)

theorem capabilitySupportedM_of_findM_none (name : String)
    (h : capabilityFindM name = none) :
    capabilitySupportedM name = false := by
  simp [capabilitySupportedM, h]

theorem capabilitySupportedM_of_findM_some (name : String) (e : CapabilityM)
    (h : capabilityFindM name = some e) :
    capabilitySupportedM name = e.supported := by
  simp [capabilitySupportedM, h]

theorem capabilityFindM_maybeuninit_as_bytes_mut :
    ∃ e, capabilityFindM "maybeuninit_as_bytes_mut" = some e ∧
      e.category = "maybeuninit" ∧ e.supported = false := by
  exact ⟨⟨"maybeuninit_as_bytes_mut", "maybeuninit", false,
    "transmutex_maybeuninit_as_bytes_mut"⟩, rfl, rfl, rfl⟩

theorem capabilityFindM_autodiff :
    ∃ e, capabilityFindM "autodiff" = some e ∧
      e.category = "intrinsic" ∧ e.supported = true ∧
      e.helper = "transmutex_autodiff_derivative" := by
  exact ⟨⟨"autodiff", "intrinsic", true,
    "transmutex_autodiff_derivative"⟩, rfl, rfl, rfl, rfl⟩

end TransmuteX

/-! ## typeinfox: type-kind/ABI/generic descriptors and metadata getters -/

namespace TypeInfoX

inductive TypeKindX where
  | array | bool_kind | char_kind | dyn_trait | enum_kind | float_kind
  | fn_ptr | int_kind | other | pointer | reference | slice | str_kind
  | struct_kind | tuple | union_kind

inductive AbiX where
  | extern_c | extern_rust | named (value : String)

inductive GenericX where
  | const_param (value : Int)
  | lifetime_param (value : String)
  | type_param (value : String)

structure FieldIdX where
  field_name : String
  field_offset : Int
  field_type_id : Int

structure FnPtrInfoX where
  is_splatted : Bool

structure TraitImplX where
  vtable : Int

structure TypeX where
  type_name : String
  kind : TypeKindX
  size : Int

def typekindArray : TypeKindX := TypeKindX.array
def typekindBool : TypeKindX := TypeKindX.bool_kind
def typekindChar : TypeKindX := TypeKindX.char_kind
def typekindFnPtr : TypeKindX := TypeKindX.fn_ptr
def typekindInt : TypeKindX := TypeKindX.int_kind

def abiExternC : AbiX := AbiX.extern_c
def abiExternRust : AbiX := AbiX.extern_rust
def abiNamed (name : String) : AbiX := AbiX.named name

def genericConst (v : Int) : GenericX := GenericX.const_param v
def genericLifetime (name : String) : GenericX := GenericX.lifetime_param name
def genericType (name : String) : GenericX := GenericX.type_param name

def fieldIdNew (name : String) (offset tid : Int) : FieldIdX :=
  { field_name := name, field_offset := offset, field_type_id := tid }

def fieldIdName (id : FieldIdX) : String := id.field_name
def fieldIdOffset (id : FieldIdX) : Int := id.field_offset
def fieldIdTypeId (id : FieldIdX) : Int := id.field_type_id

def fnPtrNew (splatted : Bool) : FnPtrInfoX := { is_splatted := splatted }
def fnPtrSplatted (v : FnPtrInfoX) : Bool := v.is_splatted

def traitImplNew (vtable : Int) : TraitImplX := { vtable := vtable }
def traitImplVtable (v : TraitImplX) : Int := v.vtable

def typeOf (name : String) (kind : TypeKindX) (size : Int) : TypeX :=
  { type_name := name, kind := kind, size := size }

def typeName (t : TypeX) : String := t.type_name
def typeKind (t : TypeX) : TypeKindX := t.kind
def typeSize (t : TypeX) : Int := t.size

theorem typekind_constructor_distinct :
    typekindArray ≠ typekindBool ∧ typekindBool ≠ typekindInt := by
  constructor
  · intro h; cases h
  · intro h; cases h

theorem abi_extern_distinct : abiExternC ≠ abiExternRust := by
  intro h; cases h

theorem abi_named_inj {a b : String} (h : abiNamed a = abiNamed b) : a = b := by
  injection h

theorem named_abi_constructor_distinct (name : String) :
    abiNamed name ≠ abiExternC ∧ abiNamed name ≠ abiExternRust := by
  constructor <;> intro h <;> cases h

theorem generic_const_inj {a b : Int} (h : genericConst a = genericConst b) : a = b := by
  injection h

theorem generic_lifetime_inj {a b : String}
    (h : genericLifetime a = genericLifetime b) : a = b := by
  injection h

theorem generic_type_inj {a b : String} (h : genericType a = genericType b) : a = b := by
  injection h

theorem generic_const_ne_type (a : Int) (b : String) :
    genericConst a ≠ genericType b := by
  intro h; cases h

theorem generic_lifetime_ne_type (a b : String) :
    genericLifetime a ≠ genericType b := by
  intro h; cases h

theorem fieldIdNew_fields (name : String) (offset tid : Int) :
    (fieldIdNew name offset tid).field_name = name ∧
    (fieldIdNew name offset tid).field_offset = offset ∧
    (fieldIdNew name offset tid).field_type_id = tid := by
  simp [fieldIdNew]

theorem fieldId_eta (id : FieldIdX) :
    fieldIdNew id.field_name id.field_offset id.field_type_id = id := by
  cases id
  rfl

theorem fieldId_getters_roundtrip (id : FieldIdX) :
    fieldIdName id = id.field_name ∧ fieldIdOffset id = id.field_offset ∧
    fieldIdTypeId id = id.field_type_id := by
  simp [fieldIdName, fieldIdOffset, fieldIdTypeId]

theorem fnPtrNew_getter (splatted : Bool) :
    fnPtrSplatted (fnPtrNew splatted) = splatted := by
  simp [fnPtrNew, fnPtrSplatted]

theorem fnPtr_eta (v : FnPtrInfoX) : fnPtrNew v.is_splatted = v := by
  cases v
  rfl

theorem traitImplNew_getter (vtable : Int) :
    traitImplVtable (traitImplNew vtable) = vtable := by
  simp [traitImplNew, traitImplVtable]

theorem traitImpl_eta (v : TraitImplX) : traitImplNew v.vtable = v := by
  cases v
  rfl

theorem typeOf_fields (name : String) (kind : TypeKindX) (size : Int) :
    (typeOf name kind size).type_name = name ∧
    (typeOf name kind size).kind = kind ∧
    (typeOf name kind size).size = size := by
  simp [typeOf]

theorem type_getters_roundtrip (t : TypeX) :
    typeName t = t.type_name ∧ typeKind t = t.kind ∧ typeSize t = t.size := by
  simp [typeName, typeKind, typeSize]

theorem typeOf_eta (t : TypeX) : typeOf t.type_name t.kind t.size = t := by
  cases t
  rfl

end TypeInfoX

/-! ## vecx: growth/capacity accounting and vector state transitions -/

namespace VecX

structure VecX where
  items : List Nat
  capacity : Nat

def vecNew : VecX := { items := [], capacity := 0 }

def vecWithCapacity (cap : Nat) : VecX := { items := [], capacity := cap }

def vecLen (v : VecX) : Nat := v.items.length
def vecCapacity (v : VecX) : Nat := v.capacity
def vecIsEmpty (v : VecX) : Prop := v.items = []
def vecInv (v : VecX) : Prop := v.items.length ≤ v.capacity

def growTo (v : VecX) (needed : Nat) : VecX :=
  if v.capacity < needed then
    let next := max (max (v.capacity * 2) needed) 4
    { v with capacity := next }
  else v

def vecPush (v : VecX) (x : Nat) : VecX :=
  let items := v.items ++ [x]
  growTo { v with items := items } items.length

def vecPushWithin (v : VecX) (x : Nat) : Option VecX :=
  if v.items.length < v.capacity then some (vecPush v x) else none

def vecPop (v : VecX) : Option (Nat × VecX) :=
  match v.items.getLast? with
  | some x => some (x, { v with items := v.items.dropLast })
  | none => none

def vecClear (v : VecX) : VecX := { v with items := [] }

def listInsertAt (xs : List Nat) (idx x : Nat) : List Nat :=
  xs.take idx ++ x :: xs.drop idx

def vecInsert (v : VecX) (idx x : Nat) : VecX :=
  if idx ≤ v.items.length then
    let items := listInsertAt v.items idx x
    growTo { v with items := items } items.length
  else v

def listRemoveAt (xs : List Nat) (idx : Nat) : List Nat :=
  xs.take idx ++ xs.drop (idx + 1)

def vecRemove (v : VecX) (idx : Nat) : Option VecX :=
  if idx < v.items.length then
    some { v with items := listRemoveAt v.items idx }
  else none

def vecExtend (v : VecX) (other : List Nat) : VecX :=
  let items := v.items ++ other
  growTo { v with items := items } items.length

def vecTruncate (v : VecX) (length : Nat) : VecX :=
  { v with items := v.items.take length }

def vecResize (v : VecX) (length value : Nat) : VecX :=
  let items := v.items.take length ++ List.replicate (length - v.items.length) value
  let cap := if items.length > v.capacity then items.length else v.capacity
  { items := items, capacity := cap }

def vecReserve (v : VecX) (additional : Nat) : VecX :=
  let target := v.items.length + additional
  if target > v.capacity then { v with capacity := target } else v

def vecTryReserve (v : VecX) (additional : Nat) : Option VecX :=
  some (vecReserve v additional)

def vecShrinkToFit (v : VecX) : VecX :=
  { v with capacity := v.items.length }

def vecShrinkTo (v : VecX) (minCapacity : Nat) : VecX :=
  let target := max v.items.length minCapacity
  if target < v.capacity then { v with capacity := target } else v

def vecSetLen (v : VecX) (newLen : Nat) : Option VecX :=
  if newLen ≤ v.items.length then some (vecTruncate v newLen) else none

def vecSplitOff (v : VecX) (idx : Nat) : VecX × VecX :=
  let rest := v.items.take idx
  let tail := v.items.drop idx
  ({ v with items := rest }, { items := tail, capacity := tail.length })

def vecRetain (v : VecX) (pred : Nat → Bool) : VecX :=
  { v with items := v.items.filter pred }

def vecAppend (v other : VecX) : VecX × VecX :=
  let items := v.items ++ other.items
  let dst := growTo { v with items := items } items.length
  let src := { other with items := [] }
  (dst, src)

def vecDrain (v : VecX) (start stop : Nat) : List Nat × VecX :=
  if start ≤ stop ∧ stop ≤ v.items.length then
    let removed := (v.items.drop start).take (stop - start)
    let rest := v.items.take start ++ v.items.drop stop
    (removed, { v with items := rest })
  else ([], v)

def vecPopIf (v : VecX) (pred : Nat → Bool) : Option (Nat × VecX) :=
  match v.items.getLast? with
  | some x => if pred x then some (x, { v with items := v.items.dropLast }) else none
  | none => none

def vecExtractIf (v : VecX) (pred : Nat → Bool) : VecX :=
  { v with items := v.items.filter (fun x => !pred x) }

theorem vecNew_fields : vecNew.items = [] ∧ vecNew.capacity = 0 := by
  simp [vecNew]

theorem vecWithCapacity_fields (cap : Nat) :
    (vecWithCapacity cap).items = [] ∧ (vecWithCapacity cap).capacity = cap := by
  simp [vecWithCapacity]

theorem vecWithCapacity_inv (cap : Nat) : vecInv (vecWithCapacity cap) := by
  simp [vecInv, vecWithCapacity]

theorem vecIsEmpty_iff_len_zero (v : VecX) : vecIsEmpty v ↔ vecLen v = 0 := by
  unfold vecIsEmpty vecLen
  exact List.length_eq_zero_iff.symm

theorem vecLen_eq_capacity (v : VecX) : vecCapacity v = v.capacity := rfl

theorem growTo_items (v : VecX) (needed : Nat) :
    (growTo v needed).items = v.items := by
  unfold growTo
  by_cases h : v.capacity < needed <;> simp [h]

theorem growTo_capacity_ge_needed (v : VecX) (needed : Nat) :
    needed ≤ (growTo v needed).capacity := by
  unfold growTo
  by_cases h : v.capacity < needed
  · rw [if_pos h]
    dsimp only
    have h1 : needed ≤ max (v.capacity * 2) needed := Nat.le_max_right _ _
    have h2 : max (v.capacity * 2) needed ≤
        max (max (v.capacity * 2) needed) 4 := Nat.le_max_left _ _
    omega
  · rw [if_neg h]
    omega

theorem growTo_capacity_ge_old (v : VecX) (needed : Nat) :
    v.capacity ≤ (growTo v needed).capacity := by
  unfold growTo
  by_cases h : v.capacity < needed
  · rw [if_pos h]
    dsimp only
    have h1 : v.capacity ≤ v.capacity * 2 := by omega
    have h2 : v.capacity * 2 ≤ max (v.capacity * 2) needed := Nat.le_max_left _ _
    have h3 : max (v.capacity * 2) needed ≤
        max (max (v.capacity * 2) needed) 4 := Nat.le_max_left _ _
    omega
  · rw [if_neg h]
    exact Nat.le_refl _

theorem growTo_noop (v : VecX) (needed : Nat) (h : needed ≤ v.capacity) :
    growTo v needed = v := by
  unfold growTo
  rw [if_neg (by omega)]

theorem growTo_capacity_four_if_grows (v : VecX) (needed : Nat)
    (h : v.capacity < needed) : 4 ≤ (growTo v needed).capacity := by
  unfold growTo
  rw [if_pos h]
  dsimp only
  exact Nat.le_max_right _ _

theorem growTo_preserves_inv (v : VecX) (needed : Nat) (h : vecInv v) :
    vecInv (growTo v needed) := by
  unfold vecInv at *
  rw [growTo_items]
  exact Nat.le_trans h (growTo_capacity_ge_old v needed)

theorem vecPush_items (v : VecX) (x : Nat) :
    (vecPush v x).items = v.items ++ [x] := by
  unfold vecPush
  rw [growTo_items]

theorem vecPush_length (v : VecX) (x : Nat) :
    (vecPush v x).items.length = v.items.length + 1 := by
  rw [vecPush_items]
  simp

theorem vecPush_capacity_ge_len (v : VecX) (x : Nat) :
    (vecPush v x).items.length ≤ (vecPush v x).capacity := by
  unfold vecPush
  have hcap := growTo_capacity_ge_needed { v with items := v.items ++ [x] }
    (v.items ++ [x]).length
  have hitems := growTo_items { v with items := v.items ++ [x] } (v.items ++ [x]).length
  rw [hitems]
  exact hcap

theorem vecPush_preserves_inv (v : VecX) (x : Nat) (h : vecInv v) :
    vecInv (vecPush v x) := by
  unfold vecInv
  exact vecPush_capacity_ge_len v x

theorem vecPushWithin_some (v : VecX) (x : Nat) (h : v.items.length < v.capacity) :
    vecPushWithin v x = some (vecPush v x) := by
  unfold vecPushWithin
  exact if_pos h

theorem vecPushWithin_none (v : VecX) (x : Nat) (h : ¬ v.items.length < v.capacity) :
    vecPushWithin v x = none := by
  unfold vecPushWithin
  exact if_neg h

theorem vecPushWithin_none_iff_full (v : VecX) (x : Nat) :
    vecPushWithin v x = none ↔ v.capacity ≤ v.items.length := by
  unfold vecPushWithin
  by_cases h : v.items.length < v.capacity <;> simp [h] <;> omega

theorem vecPushWithin_capacity_eq (v : VecX) (x : Nat)
    (h : v.items.length < v.capacity) :
    (vecPush v x).capacity = v.capacity := by
  unfold vecPush growTo
  dsimp only
  rw [if_neg (by simp; omega : ¬ v.capacity < (v.items ++ [x]).length)]

theorem vecInsert_length (v : VecX) (idx x : Nat) (h : idx ≤ v.items.length) :
    (vecInsert v idx x).items.length = v.items.length + 1 := by
  unfold vecInsert
  rw [if_pos h]
  rw [growTo_items]
  dsimp only
  unfold listInsertAt
  rw [List.length_append, List.length_take]
  simp only [List.length_cons, List.length_drop]
  have hmin : min idx v.items.length = idx := Nat.min_eq_left h
  rw [hmin]
  omega

theorem vecInsert_capacity_ge_length (v : VecX) (idx x : Nat)
    (h : idx ≤ v.items.length) :
    (vecInsert v idx x).items.length ≤ (vecInsert v idx x).capacity := by
  unfold vecInsert
  rw [if_pos h]
  have hcap := growTo_capacity_ge_needed
    { v with items := listInsertAt v.items idx x }
    (listInsertAt v.items idx x).length
  have hitems := growTo_items
    { v with items := listInsertAt v.items idx x }
    (listInsertAt v.items idx x).length
  rw [hitems]
  exact hcap

theorem vecInsert_out_of_range (v : VecX) (idx x : Nat)
    (h : ¬ idx ≤ v.items.length) : vecInsert v idx x = v := by
  unfold vecInsert
  exact if_neg h

theorem vecClear_fields (v : VecX) :
    (vecClear v).items = [] ∧ (vecClear v).capacity = v.capacity := by
  simp [vecClear]

theorem vecClear_isEmpty (v : VecX) : vecIsEmpty (vecClear v) := by
  simp [vecIsEmpty, vecClear]

theorem listRemoveAt_length (xs : List Nat) (idx : Nat) (h : idx < xs.length) :
    (listRemoveAt xs idx).length = xs.length - 1 := by
  unfold listRemoveAt
  rw [List.length_append, List.length_take, List.length_drop]
  have hmin : min idx xs.length = idx := Nat.min_eq_left (by omega)
  rw [hmin]
  omega

theorem vecRemove_length (v : VecX) (idx : Nat) (h : idx < v.items.length) :
    ∃ v', vecRemove v idx = some v' ∧
      v'.items.length = v.items.length - 1 ∧ v'.capacity = v.capacity := by
  refine ⟨{ v with items := listRemoveAt v.items idx }, ?_, ?_, rfl⟩
  · unfold vecRemove
    rw [if_pos h]
  · dsimp only
    exact listRemoveAt_length v.items idx h

theorem vecRemove_none (v : VecX) (idx : Nat) (h : ¬ idx < v.items.length) :
    vecRemove v idx = none := by
  unfold vecRemove
  exact if_neg h

theorem vecPop_nil (cap : Nat) : vecPop { items := [], capacity := cap } = none := by
  simp [vecPop]

theorem vecPop_capacity (v : VecX) (r : Nat × VecX)
    (h : vecPop v = some r) : r.2.capacity = v.capacity := by
  unfold vecPop at h
  cases hlast : v.items.getLast? with
  | none =>
      simp [hlast] at h
  | some x =>
      simp [hlast] at h
      cases h
      rfl

theorem vecExtend_items (v : VecX) (other : List Nat) :
    (vecExtend v other).items = v.items ++ other := by
  unfold vecExtend
  rw [growTo_items]

theorem vecExtend_length (v : VecX) (other : List Nat) :
    (vecExtend v other).items.length = v.items.length + other.length := by
  rw [vecExtend_items, List.length_append]

theorem vecExtend_capacity_ge_len (v : VecX) (other : List Nat) :
    (vecExtend v other).items.length ≤ (vecExtend v other).capacity := by
  unfold vecExtend
  have hcap := growTo_capacity_ge_needed
    { v with items := v.items ++ other } (v.items ++ other).length
  have hitems := growTo_items
    { v with items := v.items ++ other } (v.items ++ other).length
  rw [hitems]
  exact hcap

theorem vecTruncate_length_le (v : VecX) (length : Nat) :
    (vecTruncate v length).items.length ≤ v.items.length ∧
    (vecTruncate v length).items.length ≤ length := by
  unfold vecTruncate
  simp [List.length_take]
  constructor
  · exact Nat.min_le_right _ _
  · exact Nat.min_le_left _ _

theorem vecTruncate_capacity (v : VecX) (length : Nat) :
    (vecTruncate v length).capacity = v.capacity := rfl

theorem vecTruncate_preserves_inv (v : VecX) (length : Nat) (h : vecInv v) :
    vecInv (vecTruncate v length) := by
  unfold vecInv at *
  have h1 := (vecTruncate_length_le v length).1
  have h2 : (vecTruncate v length).capacity = v.capacity := rfl
  omega

theorem vecResize_length (v : VecX) (length value : Nat) :
    (vecResize v length value).items.length = length := by
  unfold vecResize
  rw [List.length_append, List.length_take, List.length_replicate]
  by_cases h : length ≤ v.items.length
  · have hmin : min length v.items.length = length := Nat.min_eq_left h
    have hzero : length - v.items.length = 0 := by omega
    rw [hmin, hzero]
    omega
  · have hge : v.items.length ≤ length := by omega
    have hmin : min length v.items.length = v.items.length := Nat.min_eq_right hge
    rw [hmin]
    omega

theorem vecResize_capacity_ge_length (v : VecX) (length value : Nat) :
    (vecResize v length value).items.length ≤ (vecResize v length value).capacity := by
  unfold vecResize
  dsimp only
  by_cases h : (v.items.take length ++ List.replicate (length - v.items.length) value).length > v.capacity
  · rw [if_pos h]
    exact Nat.le_refl _
  · rw [if_neg h]
    omega

theorem vecResize_capacity_ge_old (v : VecX) (length value : Nat) :
    v.capacity ≤ (vecResize v length value).capacity := by
  unfold vecResize
  dsimp only
  by_cases h : (v.items.take length ++ List.replicate (length - v.items.length) value).length > v.capacity
  · rw [if_pos h]
    omega
  · rw [if_neg h]
    omega

theorem vecReserve_capacity_ge_target (v : VecX) (additional : Nat) :
    v.items.length + additional ≤ (vecReserve v additional).capacity := by
  unfold vecReserve
  dsimp only
  by_cases h : v.items.length + additional > v.capacity
  · rw [if_pos h]
    dsimp only
    omega
  · rw [if_neg h]
    omega

theorem vecReserve_capacity_ge_old (v : VecX) (additional : Nat) :
    v.capacity ≤ (vecReserve v additional).capacity := by
  unfold vecReserve
  dsimp only
  by_cases h : v.items.length + additional > v.capacity
  · rw [if_pos h]
    dsimp only
    omega
  · rw [if_neg h]
    exact Nat.le_refl _

theorem vecReserve_preserves_items (v : VecX) (additional : Nat) :
    (vecReserve v additional).items = v.items := by
  unfold vecReserve
  dsimp only
  by_cases h : v.items.length + additional > v.capacity <;> simp [h]

theorem vecReserve_noop (v : VecX) (additional : Nat)
    (h : v.items.length + additional ≤ v.capacity) :
    vecReserve v additional = v := by
  unfold vecReserve
  dsimp only
  rw [if_neg (by omega)]

theorem vecTryReserve_some (v : VecX) (additional : Nat) :
    vecTryReserve v additional = some (vecReserve v additional) := rfl

theorem vecTryReserve_capacity_ge_target (v : VecX) (additional : Nat) :
    ∀ r, vecTryReserve v additional = some r →
      v.items.length + additional ≤ r.capacity := by
  intro r h
  rw [vecTryReserve_some] at h
  injection h with hr
  rw [← hr]
  exact vecReserve_capacity_ge_target v additional

theorem vecShrinkToFit_fields (v : VecX) :
    (vecShrinkToFit v).items = v.items ∧
    (vecShrinkToFit v).capacity = v.items.length := by
  simp [vecShrinkToFit]

theorem vecShrinkTo_capacity_le_old (v : VecX) (minCapacity : Nat) :
    (vecShrinkTo v minCapacity).capacity ≤ v.capacity := by
  unfold vecShrinkTo
  dsimp only
  by_cases h : max v.items.length minCapacity < v.capacity
  · rw [if_pos h]
    dsimp only
    omega
  · rw [if_neg h]
    exact Nat.le_refl _

theorem vecShrinkTo_capacity_ge_len (v : VecX) (minCapacity : Nat) (hinv : vecInv v) :
    v.items.length ≤ (vecShrinkTo v minCapacity).capacity := by
  unfold vecShrinkTo
  dsimp only
  by_cases h : max v.items.length minCapacity < v.capacity
  · rw [if_pos h]
    dsimp only
    exact Nat.le_max_left _ _
  · rw [if_neg h]
    exact hinv

theorem vecSetLen_some (v : VecX) (newLen : Nat) (h : newLen ≤ v.items.length) :
    vecSetLen v newLen = some (vecTruncate v newLen) := by
  unfold vecSetLen
  exact if_pos h

theorem vecSetLen_none (v : VecX) (newLen : Nat) (h : ¬ newLen ≤ v.items.length) :
    vecSetLen v newLen = none := by
  unfold vecSetLen
  exact if_neg h

theorem vecSetLen_some_length (v : VecX) (newLen : Nat) (r : VecX)
    (h : vecSetLen v newLen = some r) : r.items.length ≤ newLen := by
  unfold vecSetLen at h
  by_cases hle : newLen ≤ v.items.length
  · rw [if_pos hle] at h
    injection h with hr
    rw [← hr]
    exact (vecTruncate_length_le v newLen).2
  · rw [if_neg hle] at h
    cases h

theorem vecSplitOff_partition (v : VecX) (idx : Nat) :
    (vecSplitOff v idx).1.items ++ (vecSplitOff v idx).2.items = v.items := by
  unfold vecSplitOff
  dsimp only
  exact List.take_append_drop idx v.items

theorem vecSplitOff_tail_capacity (v : VecX) (idx : Nat) :
    (vecSplitOff v idx).2.capacity = (vecSplitOff v idx).2.items.length := rfl

theorem vecSplitOff_tail_items (v : VecX) (idx : Nat) :
    (vecSplitOff v idx).2.items = v.items.drop idx := rfl

theorem vecSplitOff_rest_items (v : VecX) (idx : Nat) :
    (vecSplitOff v idx).1.items = v.items.take idx := rfl

theorem vecRetain_length_le (v : VecX) (pred : Nat → Bool) :
    (vecRetain v pred).items.length ≤ v.items.length := by
  unfold vecRetain
  exact List.length_filter_le pred v.items

theorem vecRetain_capacity (v : VecX) (pred : Nat → Bool) :
    (vecRetain v pred).capacity = v.capacity := rfl

theorem vecRetain_preserves_inv (v : VecX) (pred : Nat → Bool) (h : vecInv v) :
    vecInv (vecRetain v pred) := by
  unfold vecInv at *
  have hle := vecRetain_length_le v pred
  have hcap : (vecRetain v pred).capacity = v.capacity := rfl
  omega

theorem vecAppend_dst_items (v other : VecX) :
    (vecAppend v other).1.items = v.items ++ other.items := by
  unfold vecAppend
  rw [growTo_items]

theorem vecAppend_src_items (v other : VecX) :
    (vecAppend v other).2.items = [] := rfl

theorem vecAppend_src_capacity (v other : VecX) :
    (vecAppend v other).2.capacity = other.capacity := rfl

theorem vecAppend_dst_capacity_ge_len (v other : VecX) :
    (vecAppend v other).1.items.length ≤ (vecAppend v other).1.capacity := by
  unfold vecAppend
  dsimp only
  have hcap := growTo_capacity_ge_needed
    { v with items := v.items ++ other.items } (v.items ++ other.items).length
  have hitems := growTo_items
    { v with items := v.items ++ other.items } (v.items ++ other.items).length
  rw [hitems]
  exact hcap

theorem vecAppend_dst_length (v other : VecX) :
    (vecAppend v other).1.items.length = v.items.length + other.items.length := by
  rw [vecAppend_dst_items, List.length_append]

theorem vecDrain_capacity (v : VecX) (start stop : Nat) :
    (vecDrain v start stop).2.capacity = v.capacity := by
  unfold vecDrain
  dsimp only
  by_cases h : start ≤ stop ∧ stop ≤ v.items.length
  · rw [if_pos h]
  · rw [if_neg h]

theorem vecPopIf_capacity (v : VecX) (pred : Nat → Bool) (r : Nat × VecX)
    (h : vecPopIf v pred = some r) : r.2.capacity = v.capacity := by
  unfold vecPopIf at h
  cases hlast : v.items.getLast? with
  | none => simp [hlast] at h
  | some x =>
      simp [hlast] at h
      by_cases hp : pred x
      · simp [hp] at h
        cases h
        rfl
      · simp [hp] at h

theorem vecExtractIf_length_le (v : VecX) (pred : Nat → Bool) :
    (vecExtractIf v pred).items.length ≤ v.items.length := by
  unfold vecExtractIf
  exact List.length_filter_le _ v.items

theorem vecExtractIf_capacity (v : VecX) (pred : Nat → Bool) :
    (vecExtractIf v pred).capacity = v.capacity := rfl

end VecX

/-! ## traitsx: interface-only module

`stdlib/ext/compat-rust/traitsx.x` contains only `interface` declarations
(Add, Mul, Ord, PartialEq, Fn*, Deref*, Clone, Copy, etc.).  There are no
executable function bodies, constants or runtime state to model here.  The
contracts of its operational counterparts are covered by the models above
and in the existing ProofLedgerCollections / ProofLedgerNumerics /
ProofLedgerCompatPure ledgers; see ProofLedgerCompatRust2.md for the
per-interface rationale.
-/


/-! ## Deepening pass: heap order, heap-sort and element-order contracts (Rust2) -/

namespace Coll2X

/-- Max-heap parent invariant for the `coll2x` BinaryHeap model. -/
def MaxHeap (l : List Nat) : Prop :=
  ∀ i (hi : i < l.length) (_hpos : 0 < i),
    l[i] ≤ l[(i - 1) / 2]'(by have := Nat.div_le_self (i - 1) 2; omega)

theorem maxHeap_nil : MaxHeap [] := by
  intro i hi; simp at hi

theorem maxHeap_singleton (x : Nat) : MaxHeap [x] := by
  intro i hi hpos
  have h1 : i < 1 := hi
  omega

theorem maxHeap_root_ge (l : List Nat) (hm : MaxHeap l) :
    ∀ (j : Nat) (hj : j < l.length), l[j] ≤ l[0] := by
  intro j
  induction j using Nat.strongRecOn with
  | ind j ih =>
      intro hj
      by_cases hj0 : j = 0
      · subst hj0
        exact Nat.le_refl _
      · have hpos : 0 < j := Nat.pos_of_ne_zero hj0
        let p := (j - 1) / 2
        have hp_lt : p < j := by
          unfold p
          have := Nat.div_le_self (j - 1) 2
          omega
        have hplen : p < l.length := Nat.lt_trans hp_lt hj
        have hedge : l[j] ≤ l[p] := hm j hj hpos
        have hih := ih p hp_lt hplen
        exact Nat.le_trans hedge hih

theorem maxHeap_root_ge_mem (l : List Nat) (hm : MaxHeap l) (hn : l ≠ []) (x : Nat)
    (hx : x ∈ l) :
    ∃ top, l = top :: l.tail ∧ x ≤ top := by
  cases l with
  | nil => exact absurd rfl hn
  | cons top rest =>
      refine ⟨top, rfl, ?_⟩
      obtain ⟨j, hj, hEq⟩ := List.mem_iff_getElem.mp hx
      have hle : (top :: rest)[j] ≤ (top :: rest)[0]'(by simp) :=
        maxHeap_root_ge (top :: rest) hm j hj
      rw [hEq] at hle
      simpa using hle

theorem heapPeekMutPop_top_eq (top : Nat) (rest : List Nat) :
    (heapPeekMutPop (top :: rest)).1 = some top :=
  heapPeekMutPop_fst_cons top rest

theorem heapPeekMutPop_max_root (l : List Nat) (hm : MaxHeap l) (hn : l ≠ [])
    (x : Nat) (hx : (heapPeekMutPop l).1 = some x) :
    ∀ y ∈ l, y ≤ x := by
  cases l with
  | nil => exact absurd rfl hn
  | cons top rest =>
      have htop : (heapPeekMutPop (top :: rest)).1 = some top :=
        heapPeekMutPop_fst_cons top rest
      have hxt : top = x := Option.some.inj (htop.symm.trans hx)
      subst hxt
      intro y hy
      obtain ⟨j, hj, hEq⟩ := List.mem_iff_getElem.mp hy
      have hle : (top :: rest)[j] ≤ (top :: rest)[0]'(by simp) :=
        maxHeap_root_ge (top :: rest) hm j hj
      rw [hEq] at hle
      simpa using hle

/-- Repeated `coll2x_heap_peekmut_pop` extraction as a heap-sort model. -/
def heapSortLoop : Nat → List Nat → List Nat
  | 0, _ => []
  | fuel + 1, [] => []
  | fuel + 1, a =>
      match heapPeekMutPop a with
      | (some top, rest) => top :: heapSortLoop fuel rest
      | (none, _) => []

theorem heapSortLoop_length (fuel : Nat) (a : List Nat) :
    (heapSortLoop fuel a).length = min fuel a.length := by
  induction fuel generalizing a with
  | zero => simp [heapSortLoop]
  | succ fuel ih =>
      cases a with
      | nil => simp [heapSortLoop]
      | cons top rest =>
          unfold heapSortLoop
          cases hpop : heapPeekMutPop (top :: rest) with
          | mk o rest' =>
              cases o with
              | none =>
                  have hf : (heapPeekMutPop (top :: rest)).1 = some top :=
                    heapPeekMutPop_fst_cons top rest
                  rw [hpop] at hf
                  simp at hf
              | some y =>
                  have hlen : rest'.length = rest.length := by
                    have hpl := heapPeekMutPop_length (top :: rest)
                    rw [hpop] at hpl
                    simp only [List.length_cons] at hpl ⊢
                    omega
                  have hrec := ih rest'
                  simp only [List.length_cons, hrec, hlen]
                  omega

theorem heapSortLoop_mem (fuel : Nat) (a : List Nat) (x : Nat) :
    x ∈ heapSortLoop fuel a → x ∈ a := by
  induction fuel generalizing a with
  | zero => intro h; simp [heapSortLoop] at h
  | succ fuel ih =>
      intro h
      cases a with
      | nil => simp [heapSortLoop] at h
      | cons top rest =>
          unfold heapSortLoop at h
          cases hpop : heapPeekMutPop (top :: rest) with
          | mk o rest' =>
              cases o with
              | none =>
                  have hf : (heapPeekMutPop (top :: rest)).1 = some top :=
                    heapPeekMutPop_fst_cons top rest
                  rw [hpop] at hf
                  simp at hf
              | some y =>
                  rw [hpop] at h
                  simp only [List.mem_cons] at h
                  rcases h with hxy | hmem
                  · rw [hxy]
                    exact heapPeekMutPop_fst_mem (top :: rest) y (by rw [hpop])
                  · have hmem' : x ∈ rest' := ih rest' hmem
                    exact heapPeekMutPop_snd_mem (top :: rest) x (by rw [hpop]; exact hmem')

theorem heapSortLoop_length_le (fuel : Nat) (a : List Nat) :
    (heapSortLoop fuel a).length ≤ a.length ∧ (heapSortLoop fuel a).length ≤ fuel := by
  rw [heapSortLoop_length]
  exact ⟨Nat.min_le_right _ _, Nat.min_le_left _ _⟩

theorem heapSiftDown_length_eq (arr : List Nat) (last : Nat) :
    (heapSiftDown arr last).length = arr.length :=
  heapSiftDown_length arr last

theorem heapPeekMutRefresh_len (items : List Nat) :
    (heapPeekMutRefresh items).length = items.length :=
  heapPeekMutRefresh_length items

theorem heapPeekMutRefresh_sorted_head (items : List Nat) (x : Nat)
    (h : (heapPeekMutRefresh items).head? = some x) :
    ∃ y, items.head? = some y := by
  cases items with
  | nil =>
      have hnil : heapPeekMutRefresh [] = [] := heapPeekMutRefresh_nil
      rw [hnil] at h
      simp at h
  | cons y rest => exact ⟨y, rfl⟩

/-- `MaxHeap` is closed under pointwise-monotone maps. -/
theorem maxHeap_map_monotone (f : Nat → Nat) (hf : ∀ a b, a ≤ b → f a ≤ f b)
    (l : List Nat) (hm : MaxHeap l) :
    MaxHeap (l.map f) := by
  intro i hi hpos
  rw [List.length_map] at hi
  have hset : (l.map f)[i]'(by rw [List.length_map]; exact hi) = f (l[i]'(by exact hi)) :=
    List.getElem_map f
  have hsetp : (l.map f)[(i - 1) / 2]'(by
      rw [List.length_map]
      have := Nat.div_le_self (i - 1) 2
      omega) = f (l[(i - 1) / 2]'(by
        have := Nat.div_le_self (i - 1) 2
        omega)) := List.getElem_map f
  rw [hset, hsetp]
  exact hf _ _ (hm i hi hpos)

theorem heapPeekMutPop_when_nonempty (top : Nat) (rest : List Nat) :
    (heapPeekMutPop (top :: rest)).1.isSome = true := by
  rw [heapPeekMutPop_fst_cons top rest]
  rfl

theorem heapPeekMutPop_pop_of_nil_fst : (heapPeekMutPop []).1 = none := rfl

theorem heapPeekMutPop_count_after_one_length (l : List Nat) (hn : l ≠ []) :
    (heapPeekMutPop l).2.length + 1 = l.length := by
  have := heapPeekMutPop_length l
  have hpos : 0 < l.length := by
    cases l with
    | nil => exact absurd rfl hn
    | cons _ _ => simp
  omega

end Coll2X

/-! ## Deepening pass, part 2: f16/f128 arithmetic and representation contracts -/

namespace F16X

/-- Round-to-nearest-even for a 16-bit significand accumulator (mirrors the
`q`/`rem`/`half` branch structure of `f16x_from_float`). -/
def f16RoundEven11 (expField : Nat) (frac : Nat) (sticky : Bool) : Nat :=
  if frac < 1024 then expField * 1024 + frac
  else if frac = 1024 ∧ !sticky ∧ expField % 2 = 0 then expField * 1024 + frac - 1024
  else (expField + 1) * 1024

theorem f16RoundEven11_range (e f : Nat) (hs : Bool) (he : e < 32) (hf : f < 1024) :
    f16RoundEven11 e f hs = e * 1024 + f := by
  unfold f16RoundEven11
  simp [hf]

theorem f16RoundEven11_half_even (e : Nat) (he : e % 2 = 0) :
    f16RoundEven11 e 1024 false = e * 1024 := by
  unfold f16RoundEven11
  have h1 : ¬ 1024 < 1024 := by omega
  have h2 : 1024 = 1024 ∧ (!false) = true ∧ e % 2 = 0 := ⟨rfl, rfl, he⟩
  simp [h1, h2]

theorem f16RoundEven11_half_odd (e : Nat) (he : e % 2 = 1) :
    f16RoundEven11 e 1024 false = (e + 1) * 1024 := by
  unfold f16RoundEven11
  have h1 : ¬ 1024 < 1024 := by omega
  have h2 : ¬ (1024 = 1024 ∧ (!false) = true ∧ e % 2 = 0) := by
    intro h; omega
  simp [h1, h2]
  omega

theorem f16RoundEven11_half_sticky (e : Nat) :
    f16RoundEven11 e 1024 true = (e + 1) * 1024 := by
  unfold f16RoundEven11
  have h1 : ¬ 1024 < 1024 := by omega
  have h2 : ¬ (1024 = 1024 ∧ (!true) = true ∧ e % 2 = 0) := by
    intro h; simp at h
  simp [h1, h2]

theorem f16RoundEven11_above_half (e f : Nat) (hs : Bool) (hlo : 1024 < f) (hhi : f < 2048) :
    f16RoundEven11 e f hs = (e + 1) * 1024 := by
  unfold f16RoundEven11
  have h1 : ¬ f < 1024 := by omega
  have h2 : f ≠ 1024 := by omega
  simp [h1, h2]

theorem f16Abs_eq_mag (b : Nat) : f16Abs b = f16Mag b := rfl

theorem f16Abs_lt_32768_eq (b : Nat) : f16Abs b < 32768 := f16Abs_lt b

theorem f16Neg_lt_65536_eq (b : Nat) : f16Neg b < 65536 := f16Neg_lt b

theorem f16Neg_of_lt_32768 (b : Nat) (h : f16Bits b < 32768) :
    f16Neg b = f16Bits b + 32768 := f16Neg_of_lt b h

theorem f16Neg_of_ge_32768 (b : Nat) (h : 32768 ≤ f16Bits b) :
    f16Neg b = f16Bits b - 32768 := by
  have := f16Neg_of_ge b h
  exact this

theorem f16Mag_neg_eq' (b : Nat) : f16Mag (f16Neg b) = f16Mag b := f16Mag_neg b

theorem f16Exp_neg_eq' (b : Nat) : f16Exp (f16Neg b) = f16Exp b := f16Exp_neg b

theorem f16Frac_neg_eq' (b : Nat) : f16Frac (f16Neg b) = f16Frac b := f16Frac_neg b

theorem f16Copysign_eq_mag_pos_b (a b : Nat) (h : ¬ f16IsSignNeg b) :
    f16Copysign a b = f16Mag a := by
  unfold f16Copysign
  simp [h]

theorem f16Copysign_eq_neg_add (a b : Nat) (h : f16IsSignNeg b) :
    f16Copysign a b = f16Mag a + 32768 := by
  unfold f16Copysign
  simp [h]

/-- `f16_total_cmp`-style ordering helper: unsigned bit-pattern ordering after
sign-magnitude folding. -/
def f16TotalCmpKey (b : Nat) : Nat :=
  if f16IsSignNeg b then 65536 - f16Bits b else f16Bits b + 32768

theorem f16TotalCmpKey_lt_65536 (b : Nat) : f16TotalCmpKey b < 65536 := by
  unfold f16TotalCmpKey
  have hb := f16Bits_lt b
  by_cases h : f16IsSignNeg b
  · simp only [h, ite_true]
    unfold f16IsSignNeg at h
    omega
  · simp only [h, ite_false]
    unfold f16IsSignNeg at h
    omega

theorem f16TotalCmpKey_zero (b : Nat) (h : f16Bits b = 0) :
    f16TotalCmpKey b = 32768 := by
  unfold f16TotalCmpKey f16IsSignNeg
  simp [h]

theorem f16TotalCmpKey_neg_zero (b : Nat) (h : f16Bits b = 32768) :
    f16TotalCmpKey b = 32768 := by
  unfold f16TotalCmpKey f16IsSignNeg
  simp [h]

end F16X

namespace F128X

theorem f128Neg_involutive' (a : F128Z) : f128Neg (f128Neg a) = a := by
  unfold f128Neg
  cases a with
  | mk hi lo =>
      simp

theorem f128Neg_hi' (a : F128Z) : (f128Neg a).hi = -a.hi := rfl

theorem f128Neg_lo' (a : F128Z) : (f128Neg a).lo = -a.lo := rfl

theorem f128Cmp_gt_iff (a b : F128Z) :
    f128Cmp a b > 0 ↔ b.hi < a.hi ∨ (a.hi = b.hi ∧ b.lo < a.lo) := by
  have h := f128Cmp_lt_iff b a
  have hanti := f128Cmp_antisym a b
  constructor
  · intro hgt
    have hlt : f128Cmp b a < 0 := by omega
    rw [h] at hlt
    rcases hlt with h1 | ⟨h2, h3⟩
    · exact Or.inl h1
    · exact Or.inr ⟨h2.symm, h3⟩
  · rintro (h1 | ⟨h2, h3⟩)
    · have hlt : f128Cmp b a < 0 := h.mpr (Or.inl h1)
      omega
    · have hlt : f128Cmp b a < 0 := h.mpr (Or.inr ⟨h2.symm, h3⟩)
      omega

theorem f128Cmp_total (a b : F128Z) :
    f128Cmp a b = -1 ∨ f128Cmp a b = 0 ∨ f128Cmp a b = 1 :=
  f128Cmp_trichotomy a b

theorem f128Cmp_refl_zero (a : F128Z) : f128Cmp a a = 0 := f128Cmp_refl a

theorem f128Cmp_eq_zero_fields (a b : F128Z)
    (h : f128Cmp a b = 0) : a.hi = b.hi ∧ a.lo = b.lo :=
  (f128Cmp_eq_zero_iff a b).mp h

end F128X

/-! ## Deepening pass, part 3: Int128 compare, byte-wire and popcount contracts -/

namespace Int128X

theorem mod128_of_lt {x : Nat} (h : x < M128) : mod128 x = x :=
  Nat.mod_eq_of_lt h

theorem mod128_zero : mod128 0 = 0 := rfl

theorem mod128_one : mod128 1 = 1 := by decide

theorem add128_eq_mod (a b : Nat) : add128 a b = mod128 (a + b) := by
  unfold add128 mod128
  exact (Nat.add_mod a b M128).symm

theorem neg128_eq_mod (a : Nat) : neg128 a = mod128 (M128 - mod128 a) := rfl

theorem mul128_eq_mod (a b : Nat) : mul128 a b = mod128 (a * b) := by
  unfold mul128 mod128
  exact (Nat.mul_mod a b M128).symm

theorem add128_mod_left (a b : Nat) :
    add128 (mod128 a) b = add128 a b := by
  unfold add128 mod128
  rw [Nat.mod_mod]

theorem mul128_mod_left (a b : Nat) :
    mul128 (mod128 a) b = mul128 a b := by
  unfold mul128 mod128
  rw [Nat.mod_mod]

theorem shl128_eq_zero_of_ge (a amount : Nat) (h : 128 ≤ amount) :
    shl128 a amount = 0 := shl128_large a amount h

theorem shr128_eq_zero_of_ge (a amount : Nat) (h : 128 ≤ amount) :
    shr128 a amount = 0 := shr128_large a amount h

theorem negBit_iff (x : Nat) : negBit x = true ↔ H128 ≤ mod128 x := by
  simp [negBit]

theorem cmpUnsigned_refl (a : Nat) : cmpUnsigned a a = 0 := by
  unfold cmpUnsigned
  simp

theorem cmpUnsigned_antisym (a b : Nat) :
    cmpUnsigned a b = -cmpUnsigned b a := by
  unfold cmpUnsigned
  by_cases h1 : mod128 a < mod128 b
  · have h2 : ¬ mod128 b < mod128 a := by omega
    have h3 : ¬ mod128 a > mod128 b := by omega
    have h4 : mod128 b > mod128 a := h1
    simp [h1, h2, h3, h4]
  · by_cases h3 : mod128 a > mod128 b
    · have h2 : mod128 b < mod128 a := h3
      have h4 : ¬ mod128 b > mod128 a := by omega
      simp [h1, h2, h3, h4]
    · have heq : mod128 a = mod128 b := by omega
      have h2 : ¬ mod128 b < mod128 a := by omega
      have h4 : ¬ mod128 b > mod128 a := by omega
      simp [h1, h2, h3, h4, heq]

theorem cmpSigned_refl (a : Nat) : cmpSigned a a = 0 := by
  unfold cmpSigned
  simp [cmpUnsigned_refl]

theorem abs128_zero : abs128 0 = 0 := by decide

theorem abs128_lt_M128 (x : Nat) : abs128 x < M128 := by
  unfold abs128
  split
  · exact neg128_well _
  · exact mod128_lt' _

theorem abs128_of_nonneg (x : Nat) (h : negBit x = false) :
    abs128 x = mod128 x := by
  unfold abs128
  simp [h]

theorem abs128_of_neg (x : Nat) (h : negBit x = true) :
    abs128 x = neg128 x := by
  unfold abs128
  simp [h]

theorem divTruncSigned_zero_divisor (a : Nat) :
    divTruncSigned a 0 = 0 := by
  unfold divTruncSigned
  have h0 : mod128 0 = 0 := rfl
  simp [h0]

theorem remTruncSigned_zero_divisor (a : Nat) :
    remTruncSigned a 0 = 0 := by
  unfold remTruncSigned
  have h0 : mod128 0 = 0 := rfl
  simp [h0]

theorem checkedDivSigned_zero (a : Nat) :
    checkedDivSigned a 0 = none := by
  unfold checkedDivSigned
  have h0 : mod128 0 = 0 := rfl
  simp [h0]

theorem checkedRemSigned_zero (a : Nat) :
    checkedRemSigned a 0 = none := by
  unfold checkedRemSigned
  have h0 : mod128 0 = 0 := rfl
  simp [h0]

theorem add128_mod (a b : Nat) : add128 (mod128 a) (mod128 b) = add128 a b := by
  unfold add128 mod128
  rw [Nat.mod_mod, Nat.mod_mod]

theorem sub128_mod (a b : Nat) : sub128 (mod128 a) (mod128 b) = sub128 a b := by
  unfold sub128 mod128
  rw [Nat.mod_mod, Nat.mod_mod]

theorem checkedAdd_some_spec (a b : Nat) (signed : Bool) (v : Nat)
    (h : checkedAdd a b signed = some v) :
    v = add128 a b := by
  unfold checkedAdd at h
  dsimp only at h
  split at h
  · split at h
    · simp at h
    · injection h with hv
      rw [← hv, add128_mod]
  · split at h
    · simp at h
    · injection h with hv
      rw [← hv, add128_mod]

theorem checkedSub_some_spec (a b : Nat) (signed : Bool) (v : Nat)
    (h : checkedSub a b signed = some v) :
    v = sub128 a b := by
  unfold checkedSub at h
  dsimp only at h
  split at h
  · split at h
    · simp at h
    · injection h with hv
      rw [← hv, sub128_mod]
  · split at h
    · simp at h
    · injection h with hv
      rw [← hv, sub128_mod]

theorem add128_zero_left' (a : Nat) : add128 0 a = mod128 a :=
  add128_zero_left a

theorem mul128_zero_left' (a : Nat) : mul128 0 a = 0 :=
  mul128_zero_left a

end Int128X

/-! ## Deepening pass, part 4: transmute capability semantics and rc/cell/task states -/

namespace TransmuteX

theorem capabilityTableM_all_names_nonempty :
    capabilityTableM.all (fun e => decide (e.name ≠ "")) = true := by decide

theorem capabilityTableM_all_categories_nonempty :
    capabilityTableM.all (fun e => decide (e.category ≠ "")) = true := by decide

theorem capabilityTableM_all_helpers_nonempty :
    capabilityTableM.all (fun e => decide (e.helper ≠ "")) = true := by decide

theorem capabilityTableM_name_nonempty (e : CapabilityM) (he : e ∈ capabilityTableM) :
    e.name ≠ "" := by
  have hall := capabilityTableM_all_names_nonempty
  rw [List.all_eq_true] at hall
  exact of_decide_eq_true (hall e he)

theorem capabilityTableM_category_nonempty (e : CapabilityM) (he : e ∈ capabilityTableM) :
    e.category ≠ "" := by
  have hall := capabilityTableM_all_categories_nonempty
  rw [List.all_eq_true] at hall
  exact of_decide_eq_true (hall e he)

theorem capabilityTableM_names_distinct :
    (capabilityTableM.map CapabilityM.name).Nodup := by decide

theorem capabilitySupportedM_iff_exists_supported (name : String) :
    capabilitySupportedM name = true ↔
      ∃ e ∈ capabilityTableM, e.name = name ∧ e.supported = true := by
  unfold capabilitySupportedM capabilityFindM
  cases h : capabilityTableM.find? (fun e => decide (e.name = name)) with
  | none =>
      have hnone : ∀ e ∈ capabilityTableM, e.name ≠ name := by
        intro e he heq
        have hdec : decide (e.name = name) = true := decide_eq_true heq
        exact (List.find?_eq_none.mp h) e he hdec
      constructor
      · intro hf; simp at hf
      · rintro ⟨e, he, hname, _⟩
        exact absurd hname (hnone e he)
  | some e =>
      have hmem := List.mem_of_find?_eq_some h
      have hname : e.name = name := by
        have := List.find?_some (p := fun e : CapabilityM => decide (e.name = name)) h
        simpa using of_decide_eq_true this
      show e.supported = true ↔ _
      constructor
      · intro hs
        exact ⟨e, hmem, hname, hs⟩
      · rintro ⟨e', he', hname', hs'⟩
        have heqname : e'.name = e.name := hname'.trans hname.symm
        have huniq : e' = e := by
          unfold capabilityTableM at hmem he'
          simp only [List.mem_cons, List.mem_singleton, List.not_mem_nil, or_false] at hmem he'
          rcases hmem with h1|h1|h1|h1|h1|h1|h1|h1|h1|h1|h1 <;>
            rcases he' with h2|h2|h2|h2|h2|h2|h2|h2|h2|h2|h2 <;>
            first
              | (subst h1; subst h2; rfl)
              | (subst h1; subst h2; exact absurd heqname (by decide))
        rw [huniq] at hs'
        exact hs'

/-- Unsupported capability lookups never return names absent from the table. -/
theorem capabilitySupportedM_true_imp_exists (name : String)
    (h : capabilitySupportedM name = true) :
    ∃ e ∈ capabilityTableM, e.name = name := by
  obtain ⟨e, he, hn, _⟩ := (capabilitySupportedM_iff_exists_supported name).mp h
  exact ⟨e, he, hn⟩

theorem capabilitySupportedM_false_absent (name : String)
    (h : ∀ e ∈ capabilityTableM, e.name ≠ name) :
    capabilitySupportedM name = false := by
  unfold capabilitySupportedM capabilityFindM
  rw [List.find?_eq_none.mpr (fun e he hdec => h e he (of_decide_eq_true hdec))]

theorem capabilityTableM_has_supported (name : String) (e : CapabilityM)
    (hfind : capabilityFindM name = some e) (hs : e.supported = true) :
    capabilitySupportedM name = true :=
  (capabilitySupportedM_iff_exists_supported name).mpr
    ⟨e, capabilityFindM_some_mem name e hfind, capabilityFindM_some_name name e hfind, hs⟩

end TransmuteX

namespace RC

theorem rcNew_strong_eq_one (v : Nat) : (rcNew v).strong = 1 := rfl

theorem rcClone_increments_strong (s : RcS) : (rcClone s).strong = s.strong + 1 := rfl

theorem rcClone_drop_restore_strong (s : RcS) (h : 0 ≤ s.strong) :
    (rcDrop (rcClone s)).strong = s.strong := by
  unfold rcDrop rcClone
  have hp : 0 < s.strong + 1 := by omega
  simp [hp]

theorem rcClone_downgrade_upgrade_isSome (s : RcS) (h : 0 < s.strong) :
    (rcUpgrade (rcClone (rcDowngrade s))).isSome = true := by
  unfold rcUpgrade rcClone rcDowngrade
  have hnot : ¬ s.strong + 1 ≤ 0 := by omega
  rw [if_neg hnot]
  rfl

theorem rcMakeMut_unique_preserves (s : RcS) (h : s.strong = 1) :
    (rcMakeMut s).1 = s ∧ (rcMakeMut s).2 = s := by
  unfold rcMakeMut
  simp [h]

theorem rcSwap_fields (a b : RcS) :
    (rcSwap a b).1.strong = a.strong ∧ (rcSwap a b).2.strong = b.strong ∧
    (rcSwap a b).1.weak = a.weak ∧ (rcSwap a b).2.weak = b.weak := by
  simp [rcSwap]

theorem rcSwap_twice_values (a b : RcS) :
    (rcSwap (rcSwap a b).1 (rcSwap a b).2).1.value = a.value ∧
    (rcSwap (rcSwap a b).1 (rcSwap a b).2).2.value = b.value := by
  simp [rcSwap]

theorem rcSet_old (s : RcS) (v : Nat) : (rcSet s v).1 = s.value := rfl

theorem rcReplace_old (s : RcS) (v : Nat) : (rcReplace s v).1 = s.value := rfl

theorem boxedIntoInner_id (v : Nat) : boxedIntoInner (boxedNew v) = v := rfl

theorem rcDrop_le_strong (s : RcS) (h : 0 ≤ s.strong) :
    (rcDrop s).strong ≤ s.strong := by
  unfold rcDrop
  by_cases hp : 0 < s.strong
  · rw [if_pos hp]
    dsimp only
    omega
  · rw [if_neg hp]
    omega

theorem rcUpgrade_strong_eq (s t : RcS) (h : rcUpgrade s = some t) :
    t.strong = s.strong + 1 := by
  unfold rcUpgrade at h
  by_cases hp : s.strong ≤ 0
  · simp [hp] at h
  · have hnot : ¬ s.strong ≤ 0 := hp
    simp [hnot] at h
    rw [← h]

theorem rcWeakExpired_iff_zero_or_neg (s : RcS) :
    rcWeakExpired s ↔ s.strong ≤ 0 := Iff.rfl

end RC

namespace RC2X

open RC

theorem incrementStrong_count_eq (s : RcS) :
    (incrementStrong s).strong = s.strong + 1 := rfl

theorem decrementStrong_zero_strong (s : RcS) (h : s.strong = 0) :
    (decrementStrong s).strong = 0 := by
  unfold decrementStrong
  simp [h]

theorem decrementStrong_weak_preserved (s : RcS) :
    (decrementStrong s).weak = s.weak ∧ (decrementStrong s).value = s.value := by
  unfold decrementStrong
  split <;> simp

theorem resetCounts_idemp (s : RcS) : resetCounts (resetCounts s) = resetCounts s := by
  simp [resetCounts]

theorem boxNewSlice_mem (length : Nat) (x : Option Nat) :
    x ∈ boxNewSlice length ↔ x = none ∧ length ≠ 0 := by
  unfold boxNewSlice
  rw [List.mem_replicate]
  constructor
  · rintro ⟨h, hx⟩; exact ⟨hx, h⟩
  · rintro ⟨hx, h⟩; exact ⟨h, hx⟩

theorem boxWrite_returns_old (v newValue : Nat) :
    (boxWrite v newValue).1 = v ∧ (boxWrite v newValue).2 = newValue := by
  simp [boxWrite]

theorem boxMap_const (f : Nat → Nat) (v : Nat) : boxMap f v = f v := rfl

theorem uniqueArcNew_inner (v : Nat) : (uniqueArcNew v).inner = rcNew v := rfl

theorem uniqueArcDowngrade_inner (u : UniqueArcX) :
    uniqueArcDowngrade u = rcDowngrade u.inner := rfl

theorem boxedIterNew_items (items : List Nat) :
    (boxedIterNew items).1 = items := rfl

theorem boxedIterNew_index_zero (items : List Nat) :
    (boxedIterNew items).2 = 0 := rfl

end RC2X

namespace CellX

theorem cellSet_replaces {α : Type} (c : Option α) (v : α) :
    cellSet c v = some v := rfl

theorem cellGet_new_of_some {α : Type} (v : α) :
    cellGet (some v) = some v := rfl

theorem cellTake_new_correct {α : Type} (v : α) :
    (cellTake (cellNew v)).1 = some v ∧ (cellTake (cellNew v)).2 = none := by
  unfold cellNew cellTake
  exact ⟨rfl, rfl⟩

theorem refMutDrop_borrowMut_cancel :
    refMutDrop (-1) = 0 := by
  simp [refMutDrop]

theorem refUndoLeak_ge_self (s : Int) : s ≤ refUndoLeak s := by
  unfold refUndoLeak
  by_cases h : s < 0
  · rw [if_pos h]; omega
  · rw [if_neg h]; omega

theorem onceTake_roundtrip {α : Type} (cell : Option α) :
    (onceTake cell).1 = cell := rfl

theorem onceGetOrInit_twice {α : Type} (v w : α) :
    (onceGetOrInit (onceGetOrInit none v).2 w).1 = v := rfl

theorem pinNew_state {α : Type} (v : α) :
    (pinNew v).value = v ∧ (pinNew v).hooked = false := by
  simp [pinNew]

theorem lazyForce_id_some {α : Type} (x v : α) :
    (lazyForce (some x) v).1 = x := rfl

end CellX

namespace AsyncX

theorem fromIter_zero_items {α : Type} (items : List α) :
    (fromIter items).2 = 0 := rfl

theorem intoAsyncIter_id {α : Type} (x : List α × Nat) :
    intoAsyncIter x = x := rfl

theorem sizeHint_fst_eq_snd (len i : Nat) :
    (sizeHint len i).1 = (sizeHint len i).2 := by
  unfold sizeHint
  split <;> rfl

theorem pollNext_none_at_end' {α : Type} (items : List α) (i : Nat)
    (h : items.length ≤ i) :
    (pollNext items i).1 = none := (pollNext_none_iff items i).mpr h

theorem pollNext_sizeHint_zero_at_end {α : Type} (items : List α) :
    sizeHint items.length items.length = (0, 0) :=
  sizeHint_eq_zero_at_end items.length

end AsyncX

namespace TaskX

theorem pollMap_comp (f g : Nat → Nat) (p : PollT) :
    pollMap f (pollMap g p) = pollMap (fun x => f (g x)) p := by
  cases p <;> rfl

theorem pollMap_pending' (f : Nat → Nat) : pollMap f PollT.pending = PollT.pending := rfl

theorem pollJoin_comm (a b : PollT) : pollJoin a b = pollJoin b a := by
  cases a <;> cases b <;> simp [pollJoin, Nat.add_comm]

theorem pollJoin_assoc (a b c : PollT) :
    pollJoin (pollJoin a b) c = pollJoin a (pollJoin b c) := by
  cases a <;> cases b <;> cases c <;> simp [pollJoin, Nat.add_assoc]

theorem pollJoin_ready_values (a b : Nat) :
    pollJoin (PollT.ready a) (PollT.ready b) = PollT.ready (a + b) := rfl

theorem builderBuild_waker (b : ContextBuilderX) :
    (builderBuild b).mainWaker = b.builderWaker := rfl

theorem contextNew_ext_zero (w : WakerX) : (contextNew w).ext = 0 := rfl

theorem futurePoll_pending_fn (f : Unit → PollT) (h : f () = PollT.pending) :
    pollIsPending (pollFnCall (pollFnNew f)) = true := by
  simp [pollFnCall, pollFnNew, h, pollIsPending]

end TaskX

/-! ## Deepening pass, part 5: ops/numbers/range/str/slice/bstr/cstr helper contracts -/

namespace OpsAux

inductive CoState where
  | yielded (value : Int)
  | complete (value : Int)
deriving DecidableEq

def coYielded (v : Int) : CoState := .yielded v
def coComplete (v : Int) : CoState := .complete v

def coIsYielded : CoState → Bool
  | .yielded _ => true
  | .complete _ => false

def coValue : CoState → Int
  | .yielded v => v
  | .complete v => v

theorem coYielded_is_yielded (v : Int) : coIsYielded (coYielded v) = true := rfl
theorem coComplete_not_yielded (v : Int) : coIsYielded (coComplete v) = false := rfl
theorem coValue_yielded (v : Int) : coValue (coYielded v) = v := rfl
theorem coValue_complete (v : Int) : coValue (coComplete v) = v := rfl
theorem coYielded_inj (a b : Int) (h : coYielded a = coYielded b) : a = b := by
  injection h
theorem coComplete_inj (a b : Int) (h : coComplete a = coComplete b) : a = b := by
  injection h
theorem coYielded_ne_complete (a b : Int) : coYielded a ≠ coComplete b := by
  intro h
  injection h

inductive OneSidedBound where
  | startInclusive
  | endEx
  | endInclusive
deriving DecidableEq

def oneSidedCode : OneSidedBound → Nat
  | .startInclusive => 0
  | .endEx => 1
  | .endInclusive => 2

theorem oneSidedCode_inj {a b : OneSidedBound} (h : oneSidedCode a = oneSidedCode b) : a = b := by
  cases a <;> cases b <;> simp [oneSidedCode] at h ⊢

theorem oneSidedCode_range (b : OneSidedBound) : oneSidedCode b < 3 := by
  cases b <;> decide

def opsIntersectL (a _b : Int) : Int := a
theorem opsIntersectL_eq (a b : Int) : opsIntersectL a b = a := rfl

def opsIntoBoundsL (v : Int) : Int := v
theorem opsIntoBoundsL_id (v : Int) : opsIntoBoundsL v = v := rfl

end OpsAux

namespace NumbersAux

def fpCategoryCode (isNan isInf isZero isSubnormal : Bool) : Nat :=
  if isNan then 0
  else if isInf then 1
  else if isZero then 2
  else if isSubnormal then 3
  else 4

theorem fpCategoryCode_range (a b c d : Bool) : fpCategoryCode a b c d < 5 := by
  unfold fpCategoryCode
  cases a <;> cases b <;> cases c <;> cases d <;> decide

theorem fpCategoryCode_nan (b c d : Bool) : fpCategoryCode true b c d = 0 := rfl
theorem fpCategoryCode_inf (c d : Bool) : fpCategoryCode false true c d = 1 := rfl
theorem fpCategoryCode_zero (d : Bool) : fpCategoryCode false false true d = 2 := rfl
theorem fpCategoryCode_subnormal : fpCategoryCode false false false true = 3 := rfl
theorem fpCategoryCode_normal : fpCategoryCode false false false false = 4 := rfl

def swap16 (v : Nat) : Nat := (v % 256) * 256 + (v / 256) % 256

theorem swap16_idempotent_small (v : Nat) (h : v < 256) : swap16 v = v * 256 := by
  unfold swap16
  have h1 : v % 256 = v := Nat.mod_eq_of_lt h
  have h2 : v / 256 = 0 := Nat.div_eq_of_lt h
  rw [h1, h2]
  simp

theorem swap16_range (v : Nat) (h : v < 65536) : swap16 v < 65536 := by
  unfold swap16
  have hlo : v % 256 < 256 := Nat.mod_lt _ (by decide)
  have hhi : (v / 256) % 256 < 256 := Nat.mod_lt _ (by decide)
  omega

theorem swap16_high (v : Nat) (hlo : v % 256 = 0) (h1 : v / 256 < 256) :
    swap16 v = v / 256 := by
  unfold swap16
  rw [hlo, Nat.mod_eq_of_lt h1]
  simp

theorem swap16_example : swap16 4660 = 13330 ∧ swap16 255 = 65280 := by decide

def saturatingToNonZero (x : Int) : Int := if x = 0 then 1 else x

theorem saturatingToNonZero_ne_zero (x : Int) : saturatingToNonZero x ≠ 0 := by
  unfold saturatingToNonZero
  by_cases h : x = 0
  · rw [if_pos h]; decide
  · rw [if_neg h]; exact h

theorem saturatingToNonZero_of_nonzero (x : Int) (h : x ≠ 0) :
    saturatingToNonZero x = x := by
  simp [saturatingToNonZero, h]

theorem saturatingToNonZero_zero : saturatingToNonZero 0 = 1 := rfl

def intErrorCodeFromKind (empty overflow invalid : Bool) : Nat :=
  if empty then 0 else if overflow then 2 else if invalid then 1 else 0

theorem intErrorCodeFromKind_bounds (a b c : Bool) : intErrorCodeFromKind a b c ≤ 2 := by
  unfold intErrorCodeFromKind
  cases a <;> cases b <;> cases c <;> decide

end NumbersAux

namespace RangeAux

structure RangeIx where
  value : Int
  done : Bool
  stop : Int

def rangeNextL (it : RangeIx) : Option Int × RangeIx :=
  if it.done then (none, it)
  else if it.value > it.stop then (none, { it with done := true })
  else (some it.value, { value := it.value + 1, done := decide (it.value = it.stop), stop := it.stop })

theorem rangeNextL_done (it : RangeIx) (h : it.done = true) :
    rangeNextL it = (none, it) := by simp [rangeNextL, h]

theorem rangeNextL_empty (it : RangeIx) (hd : it.done = false) (h : it.stop < it.value) :
    rangeNextL it = (none, { it with done := true }) := by
  unfold rangeNextL
  have hgt : it.value > it.stop := by omega
  simp [hd, hgt]

theorem rangeNextL_step (it : RangeIx) (hd : it.done = false) (h : it.value ≤ it.stop) :
    rangeNextL it = (some it.value,
      { value := it.value + 1, done := decide (it.value = it.stop), stop := it.stop }) := by
  unfold rangeNextL
  have hnot : ¬ it.value > it.stop := by omega
  simp [hd, hnot]

theorem rangeNextL_advances (it : RangeIx) (v : Int) (it' : RangeIx)
    (h : rangeNextL it = (some v, it')) : it'.value = it.value + 1 := by
  unfold rangeNextL at h
  by_cases hd : it.done = true
  · simp [hd] at h
  · by_cases hgt : it.value > it.stop
    · simp [hd, hgt] at h
    · simp [hd, hgt] at h
      rw [← h.2]

theorem rangeNextL_value_eq (it : RangeIx) (v : Int) (it' : RangeIx)
    (h : rangeNextL it = (some v, it')) : v = it.value := by
  unfold rangeNextL at h
  by_cases hd : it.done = true
  · simp [hd] at h
  · by_cases hgt : it.value > it.stop
    · simp [hd, hgt] at h
    · simp [hd, hgt] at h
      rw [← h.1]

theorem rangeNextL_final_done (it : RangeIx) (hd : it.done = false) (h : it.value = it.stop) :
    rangeNextL it = (some it.value, { value := it.value + 1, done := true, stop := it.stop }) := by
  have hnotgt : ¬ it.value > it.stop := by omega
  unfold rangeNextL
  simp [hd, hnotgt, h]

end RangeAux

namespace StrAux

def startsWithAL (pre text : List Nat) : Bool := decide (text.take pre.length = pre)

def endsWithAL (text suf : List Nat) : Bool := decide (text.drop (text.length - suf.length) = suf)

theorem startsWithAL_append (pre rest : List Nat) :
    startsWithAL pre (pre ++ rest) = true := by
  unfold startsWithAL
  rw [List.take_left]
  exact decide_eq_true rfl

theorem startsWithAL_nil (text : List Nat) : startsWithAL [] text = true := by
  simp [startsWithAL]

theorem endsWithAL_append (pre suf : List Nat) :
    endsWithAL (pre ++ suf) suf = true := by
  unfold endsWithAL
  have hlen : (pre ++ suf).length - suf.length = pre.length := by
    simp [List.length_append]
  rw [hlen, List.drop_left]
  exact decide_eq_true rfl

def containsSubL (needle hay : List Nat) : Bool :=
  (List.range (hay.length + 1)).any (fun i => decide ((hay.drop i).take needle.length = needle))

theorem containsSubL_nil (hay : List Nat) : containsSubL [] hay = true := by
  unfold containsSubL
  rw [List.any_eq_true]
  refine ⟨0, by simp, ?_⟩
  simp

theorem containsSubL_self (text : List Nat) : containsSubL text text = true := by
  unfold containsSubL
  rw [List.any_eq_true]
  refine ⟨0, by simp, ?_⟩
  simp

theorem utf16PairValue_bounds (hi lo : Nat)
    (h1 : 55296 ≤ hi) (h2 : hi ≤ 56319) (h3 : 56320 ≤ lo) (h4 : lo ≤ 57343) :
    65536 ≤ 65536 + (hi - 55296) * 1024 + (lo - 56320) ∧
      65536 + (hi - 55296) * 1024 + (lo - 56320) ≤ 1114111 := by
  omega

end StrAux

namespace SliceAux

def uninitSlotsL (length : Nat) : List (Option Nat) := List.replicate length none

theorem uninitSlotsL_length (length : Nat) : (uninitSlotsL length).length = length := by
  simp [uninitSlotsL]

theorem uninitSlotsL_mem (length : Nat) (x : Option Nat) :
    x ∈ uninitSlotsL length ↔ x = none ∧ length ≠ 0 := by
  unfold uninitSlotsL
  rw [List.mem_replicate]
  exact ⟨fun h => ⟨h.2, h.1⟩, fun h => ⟨h.2, h.1⟩⟩

def assumeInitValues : List (Option Nat) → Option (List Nat)
  | [] => some []
  | none :: _ => none
  | some v :: rest =>
      match assumeInitValues rest with
      | some vs => some (v :: vs)
      | none => none

theorem assumeInitValues_nil : assumeInitValues [] = some [] := rfl

theorem assumeInitValues_some_cons (v : Nat) (rest : List (Option Nat)) (vs : List Nat)
    (h : assumeInitValues rest = some vs) :
    assumeInitValues (some v :: rest) = some (v :: vs) := by
  simp [assumeInitValues, h]

theorem assumeInitValues_one_none_none (v : Nat) (tail : List (Option Nat)) :
    assumeInitValues (some v :: none :: tail) = none := by
  simp [assumeInitValues]

def disjointCheck (items : List Nat) : List Int → Option (List Nat)
  | [] => some []
  | i :: is =>
      if i < 0 then none
      else if h : i.toNat < items.length then
        if (is.map (fun j => decide (j = i))).contains true then none
        else
          match disjointCheck items is with
          | some rest => some (items[i.toNat] :: rest)
          | none => none
      else none

theorem disjointCheck_nil (items : List Nat) : disjointCheck items [] = some [] := rfl

theorem disjointCheck_neg (items : List Nat) (i : Int) (is : List Int) (h : i < 0) :
    disjointCheck items (i :: is) = none := by
  unfold disjointCheck
  rw [if_pos h]

end SliceAux

namespace ByteStrAux

def escapeAsciiByteL2 (v : Nat) : List Nat :=
  if v = 9 then [92, 116]
  else if v = 10 then [92, 110]
  else if v = 13 then [92, 114]
  else if v = 92 then [92, 92]
  else if v = 34 then [92, 34]
  else if 32 ≤ v ∧ v ≤ 126 then [v]
  else [92, 120, 48, 48]

theorem escapeAsciiByteL2_len_ge (v : Nat) : 1 ≤ (escapeAsciiByteL2 v).length := by
  unfold escapeAsciiByteL2
  by_cases h1 : v = 9
  · simp [h1]
  · by_cases h2 : v = 10
    · simp [h1, h2]
    · by_cases h3 : v = 13
      · simp [h1, h2, h3]
      · by_cases h4 : v = 92
        · simp [h1, h2, h3, h4]
        · by_cases h5 : v = 34
          · simp [h1, h2, h3, h4, h5]
          · by_cases h6 : 32 ≤ v ∧ v ≤ 126
            · simp [h1, h2, h3, h4, h5, h6]
            · simp [h1, h2, h3, h4, h5, h6]

theorem escapeAsciiByteL2_tab : escapeAsciiByteL2 9 = [92, 116] := by decide
theorem escapeAsciiByteL2_lf : escapeAsciiByteL2 10 = [92, 110] := by decide
theorem escapeAsciiByteL2_cr : escapeAsciiByteL2 13 = [92, 114] := by decide

def boundaryAfter (data : List Nat) (idx : Nat) : Bool :=
  if idx > data.length then false
  else decide (∀ b ∈ data.take idx, b < 128)

theorem boundaryAfter_zero (data : List Nat) : boundaryAfter data 0 = true := by
  unfold boundaryAfter
  simp

theorem boundaryAfter_gt_false (data : List Nat) (idx : Nat) (h : data.length < idx) :
    boundaryAfter data idx = false := by
  unfold boundaryAfter
  have : idx > data.length := by omega
  simp [this]

end ByteStrAux

namespace CStrAux

/-- Recursive model of the source's first-NUL scan loop (`contentEnd`), which
is definitionally: empty -> 0; leading NUL -> 0; otherwise 1 + tail scan. -/
def contentEndL : List Nat → Nat
  | [] => 0
  | 0 :: _ => 0
  | _ :: bs => 1 + contentEndL bs

theorem contentEndL_le_length (data : List Nat) : contentEndL data ≤ data.length := by
  induction data with
  | nil => simp [contentEndL]
  | cons b bs ih =>
      cases b with
      | zero => simp [contentEndL]
      | succ b =>
          simp only [contentEndL, List.length_cons]
          omega

theorem contentEndL_nil : contentEndL [] = 0 := rfl

theorem contentEndL_cons_zero (rest : List Nat) : contentEndL (0 :: rest) = 0 := rfl

theorem contentEndL_cons_nonzero (b : Nat) (rest : List Nat) (h : b ≠ 0) :
    contentEndL (b :: rest) = 1 + contentEndL rest := by
  cases b with
  | zero => exact absurd rfl h
  | succ b => rfl

theorem contentEndL_append_zero (pre : List Nat) (hpre : ∀ b ∈ pre, b ≠ 0) (rest : List Nat) :
    contentEndL (pre ++ 0 :: rest) = pre.length := by
  induction pre with
  | nil => rfl
  | cons b bs ih =>
      have hb : b ≠ 0 := hpre b List.mem_cons_self
      have hbs : ∀ x ∈ bs, x ≠ 0 := fun x hx => hpre x (List.mem_cons_of_mem b hx)
      simp only [List.cons_append, List.length_cons]
      rw [contentEndL_cons_nonzero b (bs ++ 0 :: rest) hb, ih hbs]
      omega

theorem contentEndL_append_no_zero (pre a rest : List Nat) (hpre : ∀ b ∈ pre, b ≠ 0) :
    contentEndL (pre ++ a ++ rest) = pre.length + contentEndL (a ++ rest) := by
  induction pre with
  | nil => simp [contentEndL]
  | cons b bs ih =>
      have hb : b ≠ 0 := hpre b List.mem_cons_self
      have hbs : ∀ x ∈ bs, x ≠ 0 := fun x hx => hpre x (List.mem_cons_of_mem b hx)
      rw [show (b :: bs) ++ a ++ rest = b :: (bs ++ a ++ rest) from rfl]
      rw [contentEndL_cons_nonzero b (bs ++ a ++ rest) hb, ih hbs]
      simp only [List.length_cons]
      omega

end CStrAux

end XDesign.Stdlib.CompatRust2
