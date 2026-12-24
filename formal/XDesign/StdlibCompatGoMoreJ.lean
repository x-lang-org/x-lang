/-
  XDesign.Stdlib.CompatGoMoreJ
  ----------------------------
  Additional Lean 4 contract models for small Go compatibility modules under
  `stdlib/ext/compat-go/`:

  * `goweak.x` — `GoWeakPointer` as a strongly-retaining handle with a
    `present` flag, make/value/clear semantics (`GoWeakMoreJ`);
  * `goiter.x` — `GoIterSeq` pull/stop cursor state machine and take
    enumeration (`GoIterMoreJ`);
  * `gounique.x` — key-addressed handle registry with get/put/make
    (`GoUniqueMoreJ`);
  * `goextra.x` — `with_handle` state guards and available-buffer result
    (`GoExtraMoreJ`);
  * `gostructs.x` — `HostLayout` zero reserved marker (`GoStructsMoreJ`).

  Earlier ledgers inspected: `StdlibCompatGoMore` through `CompatGoMoreI`
  (`ProofLedgerCompatGoMoreG.md`, `ProofLedgerCompatGoMoreH.md`,
  `ProofLedgerCompatGoMoreI.md`) and `StdlibCompatGo2`/`StdlibCompatPure`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`, no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CompatGoMoreJ

def strC (s : String) : List Nat := s.toList.map Char.toNat


namespace GoWeakMoreJ

structure WeakPtr where
  value : Nat
  present : Bool
  deriving DecidableEq

def gWeakMake (v : Nat) : WeakPtr := ⟨v, true⟩

def gWeakValue (p : WeakPtr) : Option Nat :=
  if p.present then some p.value else none

def gWeakClear (p : WeakPtr) : WeakPtr := { p with present := false }

theorem goweak_make_value (v : Nat) : gWeakValue (gWeakMake v) = some v := by
  simp [gWeakMake, gWeakValue]

theorem goweak_clear_value (p : WeakPtr) : gWeakValue (gWeakClear p) = none := by
  unfold gWeakValue gWeakClear
  simp

theorem goweak_clear_present (p : WeakPtr) : (gWeakClear p).present = false := rfl

theorem goweak_clear_idempotent (p : WeakPtr) :
    gWeakClear (gWeakClear p) = gWeakClear p := by
  cases p <;> rfl

theorem goweak_examples :
    gWeakValue (gWeakMake 42) = some 42 ∧
    gWeakValue (gWeakClear (gWeakMake 42)) = none ∧
    (gWeakMake 0).present = true ∧
    (gWeakClear (gWeakMake 0)).value = 0 := by decide

end GoWeakMoreJ

namespace GoIterMoreJ

structure IterState where
  remaining : List Nat
  stopped : Bool
  deriving DecidableEq

def gIterNext (s : IterState) : Option Nat × IterState :=
  if s.stopped then (none, s)
  else
    match s.remaining with
    | [] => (none, s)
    | x :: xs => (some x, ⟨xs, false⟩)

def gIterStop (s : IterState) : IterState := { s with stopped := true }

def gIterTake (count : Nat) (s : IterState) : List Nat × IterState :=
  match count with
  | 0 => ([], s)
  | k + 1 =>
      match gIterNext s with
      | (none, s') => ([], s')
      | (some x, s') =>
          let p := gIterTake k s'
          (x :: p.1, p.2)

theorem goiter_next_stopped (s : IterState) :
    (gIterNext (gIterStop s)).1 = none := by
  unfold gIterNext gIterStop
  simp

theorem goiter_next_empty (s : IterState) (h : s.remaining = []) :
    (gIterNext s).1 = none := by
  unfold gIterNext
  by_cases hs : s.stopped
  · simp [hs]
  · simp [hs, h]

theorem goiter_next_cons (s : IterState) (x : Nat) (xs : List Nat)
    (h : s.remaining = x :: xs) (hs : s.stopped = false) :
    (gIterNext s).1 = some x ∧ (gIterNext s).2.remaining = xs ∧
      (gIterNext s).2.stopped = false := by
  unfold gIterNext
  simp [h, hs]

theorem goiter_examples :
    (gIterTake 3 ⟨[1, 2], false⟩).1 = [1, 2] ∧
    (gIterTake 3 ⟨[1, 2], false⟩).2 = ⟨[], false⟩ ∧
    (gIterTake 1 ⟨[1, 2], false⟩).1 = [1] ∧
    (gIterTake 1 ⟨[1, 2], false⟩).2 = ⟨[2], false⟩ ∧
    (gIterTake 2 (gIterStop ⟨[1, 2], false⟩)).1 = [] ∧
    (gIterTake 2 ⟨[], false⟩).1 = [] := by decide

theorem goiter_stop_then_take (n : Nat) (s : IterState) :
    gIterTake n (gIterStop s) = ([], gIterStop s) := by
  cases n with
  | zero => rfl
  | succ k =>
      unfold gIterTake
      have hnext : gIterNext (gIterStop s) = (none, gIterStop s) := by
        unfold gIterNext gIterStop
        simp
      simp [hnext]

end GoIterMoreJ

namespace GoUniqueMoreJ

structure UniqueHandle where
  key : List Nat
  value : Nat
  deriving DecidableEq

abbrev Registry := List (List Nat × UniqueHandle)

def gUniqueGet (reg : Registry) (key : List Nat) : Option UniqueHandle :=
  match reg with
  | [] => none
  | (k, h) :: rest => if k = key then some h else gUniqueGet rest key

def gUniquePut (reg : Registry) (key : List Nat) (h : UniqueHandle) : Registry :=
  (key, h) :: reg

def gUniqueMake (reg : Registry) (key : List Nat) (value : Nat) :
    UniqueHandle × Registry :=
  match gUniqueGet reg key with
  | some h => (h, reg)
  | none =>
      let h : UniqueHandle := ⟨key, value⟩
      (h, gUniquePut reg key h)

theorem gounique_get_nil (key : List Nat) : gUniqueGet [] key = none := rfl

theorem gounique_get_put (reg : Registry) (key : List Nat) (h : UniqueHandle) :
    gUniqueGet (gUniquePut reg key h) key = some h := by
  unfold gUniqueGet gUniquePut
  simp

theorem gounique_make_existing (reg : Registry) (key : List Nat) (value : Nat)
    (h : UniqueHandle) (hfound : gUniqueGet reg key = some h) :
    (gUniqueMake reg key value).1 = h ∧ (gUniqueMake reg key value).2 = reg := by
  unfold gUniqueMake
  simp [hfound]

theorem gounique_make_new (reg : Registry) (key : List Nat) (value : Nat)
    (hno : gUniqueGet reg key = none) :
    (gUniqueMake reg key value).1.key = key ∧
    (gUniqueMake reg key value).1.value = value ∧
    (gUniqueMake reg key value).2 = gUniquePut reg key (gUniqueMake reg key value).1 ∧
    gUniqueGet (gUniqueMake reg key value).2 key = some (gUniqueMake reg key value).1 := by
  unfold gUniqueMake
  simp [hno, gUniquePut, gUniqueGet]

theorem gounique_make_twice (reg : Registry) (key : List Nat) (v1 v2 : Nat) :
    (gUniqueMake (gUniqueMake reg key v1).2 key v2).1 =
      (gUniqueMake reg key v1).1 := by
  unfold gUniqueMake
  cases hget : gUniqueGet reg key with
  | some h =>
      simp [hget]
  | none =>
      simp [hget, gUniquePut, gUniqueGet]

theorem gounique_examples :
    gUniqueGet [(strC "k", ⟨strC "k", 7⟩)] (strC "k") = some ⟨strC "k", 7⟩ ∧
    gUniqueGet [(strC "a", ⟨strC "a", 1⟩)] (strC "b") = none ∧
    (gUniqueMake [] (strC "x") 9).1.value = 9 ∧
    (gUniqueMake [] (strC "x") 9).1.key = strC "x" := by decide

end GoUniqueMoreJ

namespace GoExtraMoreJ

def gExtraWithHandle (started finished : Bool) (handle : Nat) : Option Nat :=
  if !started then none
  else if finished then none
  else some handle

def gExtraAvailableBuffer : List Nat := []

theorem goextra_with_handle_not_started (finished : Bool) (handle : Nat) :
    gExtraWithHandle false finished handle = none := by
  simp [gExtraWithHandle]

theorem goextra_with_handle_finished (handle : Nat) :
    gExtraWithHandle true true handle = none := by
  simp [gExtraWithHandle]

theorem goextra_with_handle_ok (handle : Nat) :
    gExtraWithHandle true false handle = some handle := by
  simp [gExtraWithHandle]

theorem goextra_with_handle_contract (started finished : Bool) (handle : Nat) :
    gExtraWithHandle started finished handle = some handle ↔
      started = true ∧ finished = false := by
  unfold gExtraWithHandle
  by_cases hs : started <;> by_cases hf : finished <;> simp [hs, hf]

theorem goextra_available_buffer_contract : gExtraAvailableBuffer = [] := rfl

end GoExtraMoreJ

namespace GoStructsMoreJ

def gStructsHostLayoutReserved : Nat := 0

theorem gostructs_host_layout_contract : gStructsHostLayoutReserved = 0 := rfl

end GoStructsMoreJ

end XDesign.Stdlib.CompatGoMoreJ
