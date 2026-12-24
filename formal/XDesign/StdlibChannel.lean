/-
  XDesign.Stdlib.Channel
  ----------------------
  Lean model and proofs for the pure-X bounded FIFO channel module
  `stdlib/platform/sync/channel.x`.

  Model conventions
  * A channel is the record `(items : List α, head : Nat, capacity : Nat,
    closed : Bool)`.  The live queue is `items.drop head`; `length` is
    `items.length - head` (Nat subtraction clamps invalid states to 0).
  * `Valid c` is the state invariant `head ≤ items.length` and
    `items.length ≤ head + capacity`, i.e. the logical length is at most
    `capacity`.
  * Operations returning modified channels are modelled functionally
    (`try_send : Result (Channel α) ErrorKind`; `try_receive : Channel α ×
    Receive α`).  Error records are represented by `ErrorKind` only.
  * Blocking `send`/`receive` polling loops are modelled as fuel-indexed
    loops parameterised by an abstract `step : Channel α → Channel α` that
    stands for the state visible after one `_runtime_thread_yield`; the
    cooperative scheduler and inter-task races are not modelled.
-/

import XDesign.StdlibErrors

namespace XDesign.Stdlib.Channel

open XDesign.Stdlib.Errors

/-- X `choice ChannelReceive<T>`. -/
inductive Receive (α : Type u) where
  | message (value : α)
  | empty
  | closed
  deriving Repr, DecidableEq

/-- X `record Channel<T>`. -/
structure Channel (α : Type u) where
  items : List α
  head : Nat
  capacity : Nat
  closed : Bool
  deriving Repr, DecidableEq

/-- Logical number of buffered items (`items.length - head`). -/
def length (c : Channel α) : Nat :=
  c.items.length - c.head

/-- The live FIFO sequence of buffered items. -/
def visible (c : Channel α) : List α :=
  c.items.drop c.head

/-- Capacity field accessor. -/
def capacity (c : Channel α) : Nat := c.capacity

/-- Closed-flag accessor. -/
def isClosed (c : Channel α) : Bool := c.closed

/-- Empty predicate (`channel_length == 0`). -/
def isEmpty (c : Channel α) : Bool := decide (length c = 0)

/-- State invariant: valid head and bounded logical length. -/
def Valid (c : Channel α) : Prop :=
  c.head ≤ c.items.length ∧ c.items.length ≤ c.head + c.capacity

theorem valid_length_le_capacity (c : Channel α) (h : Valid c) :
    length c ≤ c.capacity := by
  unfold Valid at h
  unfold length
  omega

theorem valid_head_le_length (c : Channel α) (h : Valid c) :
    c.head ≤ c.items.length := h.1

theorem length_eq_zero_iff_drop_nil (c : Channel α) :
    length c = 0 ↔ c.items.drop c.head = [] := by
  unfold length
  rw [List.drop_eq_nil_iff]
  omega

theorem length_eq_zero_iff_valid_drained (c : Channel α) (h : Valid c) :
    length c = 0 ↔ visible c = [] := by
  unfold visible
  exact length_eq_zero_iff_drop_nil c

theorem length_eq_visible_length (c : Channel α) :
    length c = (visible c).length := by
  unfold length visible
  rw [List.length_drop]

theorem isEmpty_eq_true_iff (c : Channel α) :
    isEmpty c = true ↔ length c = 0 := by
  unfold isEmpty
  constructor
  · exact of_decide_eq_true
  · intro h; exact decide_eq_true h

theorem isEmpty_eq_false_iff (c : Channel α) :
    isEmpty c = false ↔ length c ≠ 0 := by
  unfold isEmpty
  constructor
  · exact of_decide_eq_false
  · intro h; exact decide_eq_false h

/-! ## `channel_buffered` -/

/-- `channel_buffered`: reject non-positive capacities, otherwise create an
    empty open channel. -/
def buffered (capacity : Int) : Result (Channel α) ErrorKind :=
  if capacity ≤ 0 then .error .invalid_input
  else .ok { items := [], head := 0, capacity := capacity.toNat, closed := false }

theorem buffered_nonpos (capacity : Int) (h : capacity ≤ 0) :
    buffered (α := α) capacity = .error .invalid_input := by
  simp [buffered, h]

theorem buffered_ok_of_pos (capacity : Int) (h : 0 < capacity) :
    buffered (α := α) capacity =
      .ok { items := [], head := 0, capacity := capacity.toNat, closed := false } := by
  have h' : ¬ capacity ≤ 0 := by omega
  simp [buffered, h']

theorem buffered_ok_iff (capacity : Int) (c : Channel α) :
    buffered (α := α) capacity = .ok c ↔
      0 < capacity ∧
      c = { items := [], head := 0, capacity := capacity.toNat, closed := false } := by
  unfold buffered
  by_cases h : capacity ≤ 0
  · have hpos : ¬ 0 < capacity := by omega
    simp [h, hpos]
  · have hpos : 0 < capacity := by omega
    simp [h, hpos]
    constructor <;> intro hc <;> exact hc.symm

theorem buffered_ok_length_zero (capacity : Int) (c : Channel α)
    (h : buffered (α := α) capacity = .ok c) :
    length c = 0 := by
  have hc := (buffered_ok_iff capacity c).mp h
  rw [hc.2]
  unfold length
  simp

theorem buffered_ok_valid (capacity : Int) (c : Channel α)
    (h : buffered (α := α) capacity = .ok c) :
    Valid c := by
  have hc := (buffered_ok_iff capacity c).mp h
  rw [hc.2]
  unfold Valid
  simp

theorem buffered_ok_not_closed (capacity : Int) (c : Channel α)
    (h : buffered (α := α) capacity = .ok c) :
    c.closed = false := by
  have hc := (buffered_ok_iff capacity c).mp h
  rw [hc.2]

theorem buffered_ok_capacity (capacity : Int) (c : Channel α)
    (h : buffered (α := α) capacity = .ok c) :
    c.capacity = capacity.toNat := by
  have hc := (buffered_ok_iff capacity c).mp h
  rw [hc.2]

theorem buffered_ok_empty (capacity : Int) (c : Channel α)
    (h : buffered (α := α) capacity = .ok c) :
    isEmpty c = true :=
  (isEmpty_eq_true_iff c).mpr (buffered_ok_length_zero capacity c h)

/-! ## `channel_compact`, `channel_close`, `channel_clear` -/

/-- `channel_compact`: clear storage once `head` reaches `items.length`. -/
def compact (c : Channel α) : Channel α :=
  if c.head ≥ c.items.length then { c with items := [], head := 0 } else c

theorem compact_visible (c : Channel α) : visible (compact c) = visible c := by
  unfold compact visible
  by_cases h : c.head ≥ c.items.length
  · rw [if_pos h]
    dsimp only
    have hle : c.items.length ≤ c.head := by omega
    rw [List.drop_of_length_le hle]
    rfl
  · rw [if_neg h]

theorem compact_length (c : Channel α) : length (compact c) = length c := by
  unfold compact length
  by_cases h : c.head ≥ c.items.length
  · rw [if_pos h]
    dsimp only
    simp only [List.length_nil, Nat.zero_sub]
    omega
  · rw [if_neg h]

theorem compact_capacity (c : Channel α) :
    (compact c).capacity = c.capacity := by
  unfold compact
  by_cases h : c.head ≥ c.items.length
  · rw [if_pos h]
  · rw [if_neg h]

theorem compact_closed (c : Channel α) : (compact c).closed = c.closed := by
  unfold compact
  by_cases h : c.head ≥ c.items.length
  · rw [if_pos h]
  · rw [if_neg h]

theorem compact_idempotent (c : Channel α) :
    compact (compact c) = compact c := by
  by_cases h : c.head ≥ c.items.length
  · have hcomp : compact c = { c with items := [], head := 0 } := by
      unfold compact; rw [if_pos h]
    rw [hcomp]
    simp [compact]
  · have hcomp : compact c = c := by
      unfold compact; rw [if_neg h]
    rw [hcomp]
    exact hcomp

theorem compact_valid (c : Channel α) (hv : Valid c) : Valid (compact c) := by
  unfold compact
  by_cases h : c.head ≥ c.items.length
  · rw [if_pos h]
    unfold Valid
    simp
  · rw [if_neg h]
    exact hv

/-- `channel_close`: mark the channel closed. -/
def close (c : Channel α) : Channel α :=
  { c with closed := true }

theorem close_closed (c : Channel α) : (close c).closed = true := rfl

theorem close_idempotent (c : Channel α) : close (close c) = close c := rfl

theorem close_length (c : Channel α) : length (close c) = length c := rfl

theorem close_visible (c : Channel α) : visible (close c) = visible c := rfl

theorem close_capacity (c : Channel α) : (close c).capacity = c.capacity := rfl

theorem close_valid (c : Channel α) (hv : Valid c) : Valid (close c) := hv

theorem close_isClosed (c : Channel α) : isClosed (close c) = true := rfl

/-- `channel_clear`: drop all buffered items. -/
def clear (c : Channel α) : Channel α :=
  { c with items := [], head := 0 }

theorem clear_length (c : Channel α) : length (clear c) = 0 := by
  unfold clear length
  simp

theorem clear_visible (c : Channel α) : visible (clear c) = [] := by
  unfold clear visible
  simp

theorem clear_empty (c : Channel α) : isEmpty (clear c) = true :=
  (isEmpty_eq_true_iff (clear c)).mpr (clear_length c)

theorem clear_idempotent (c : Channel α) : clear (clear c) = clear c := rfl

theorem clear_closed (c : Channel α) : (clear c).closed = c.closed := rfl

theorem clear_capacity (c : Channel α) : (clear c).capacity = c.capacity := rfl

theorem clear_valid (c : Channel α) : Valid (clear c) := by
  unfold clear Valid
  simp

/-! ## `channel_try_receive` -/

/-- `channel_try_receive`: take the head of the live queue, incrementing
    `head` and compacting when the queue becomes fully consumed. -/
def tryReceive (c : Channel α) : Channel α × Receive α :=
  match c.items.drop c.head with
  | [] => (c, if c.closed = true then .closed else .empty)
  | v :: rest =>
      let c1 := { c with head := c.head + 1 }
      (compact c1, .message v)

/-- If the live queue starts with `v`, `try_receive` returns `v`. -/
theorem tryReceive_of_visible_cons (c : Channel α) (v : α) (rest : List α)
    (h : visible c = v :: rest) :
    tryReceive c = (compact { c with head := c.head + 1 }, .message v) := by
  unfold visible at h
  unfold tryReceive
  rw [h]

theorem head_lt_length_of_drop_cons (c : Channel α) (v : α) (rest : List α)
    (h : c.items.drop c.head = v :: rest) :
    c.head < c.items.length := by
  by_cases hge : c.head ≥ c.items.length
  · have hnil : c.items.drop c.head = [] := by
      apply List.drop_of_length_le
      omega
    rw [h] at hnil
    simp at hnil
  · omega

theorem tryReceive_valid (c : Channel α) (hv : Valid c) :
    Valid (tryReceive c).1 := by
  unfold tryReceive
  cases hdrop : c.items.drop c.head with
  | nil => exact hv
  | cons v rest =>
      dsimp only
      apply compact_valid
      unfold Valid at hv ⊢
      dsimp only at ⊢
      have hlt := head_lt_length_of_drop_cons c v rest hdrop
      constructor <;> omega

theorem tryReceive_visible (c : Channel α) (hv : Valid c) :
    visible (tryReceive c).1 = (visible c).drop 1 := by
  unfold tryReceive
  cases hdrop : c.items.drop c.head with
  | nil =>
      dsimp only
      unfold visible
      rw [hdrop]
      simp
  | cons v rest =>
      dsimp only
      rw [compact_visible]
      unfold visible
      dsimp only
      rw [List.drop_drop]

theorem tryReceive_length (c : Channel α) (hv : Valid c) :
    length (tryReceive c).1 = length c - 1 := by
  unfold tryReceive
  cases hdrop : c.items.drop c.head with
  | nil =>
      dsimp only
      have hlen0 : length c = 0 :=
        (length_eq_zero_iff_drop_nil c).mpr hdrop
      omega
  | cons v rest =>
      dsimp only
      rw [compact_length]
      unfold length
      dsimp only
      have hlt := head_lt_length_of_drop_cons c v rest hdrop
      omega

theorem tryReceive_closed_preserved (c : Channel α) :
    (tryReceive c).1.closed = c.closed := by
  unfold tryReceive
  cases hdrop : c.items.drop c.head with
  | nil => rfl
  | cons v rest =>
      dsimp only
      exact compact_closed _

theorem tryReceive_capacity_preserved (c : Channel α) :
    (tryReceive c).1.capacity = c.capacity := by
  unfold tryReceive
  cases hdrop : c.items.drop c.head with
  | nil => rfl
  | cons v rest =>
      dsimp only
      exact compact_capacity _

theorem tryReceive_valid_capacity (c : Channel α) (hv : Valid c) :
    Valid (tryReceive c).1 ∧ (tryReceive c).1.capacity = c.capacity :=
  ⟨tryReceive_valid c hv, tryReceive_capacity_preserved c⟩

theorem tryReceive_empty_open (c : Channel α) (hclosed : c.closed = false)
    (hempty : length c = 0) :
    tryReceive c = (c, .empty) := by
  unfold tryReceive
  have hdrop : c.items.drop c.head = [] :=
    (length_eq_zero_iff_drop_nil c).mp hempty
  rw [hdrop]
  simp [hclosed]

theorem tryReceive_empty_closed (c : Channel α) (hclosed : c.closed = true)
    (hempty : length c = 0) :
    tryReceive c = (c, .closed) := by
  unfold tryReceive
  have hdrop : c.items.drop c.head = [] :=
    (length_eq_zero_iff_drop_nil c).mp hempty
  rw [hdrop]
  simp [hclosed]

theorem tryReceive_message_head (c : Channel α) (hv : Valid c)
    (c' : Channel α) (v : α)
    (h : tryReceive c = (c', .message v)) :
    visible c = v :: visible c' := by
  unfold tryReceive at h
  cases hdrop : c.items.drop c.head with
  | nil =>
      rw [hdrop] at h
      dsimp only at h
      by_cases hc : c.closed = true
      · rw [if_pos hc] at h
        simp at h
      · rw [if_neg hc] at h
        simp at h
  | cons v0 rest =>
      rw [hdrop] at h
      dsimp only at h
      have hfst : compact { c with head := c.head + 1 } = c' := congrArg Prod.fst h
      have hsnd : Receive.message v0 = Receive.message v := congrArg Prod.snd h
      have hv0 : v0 = v := by injection hsnd
      subst hv0
      rw [← hfst]
      rw [compact_visible]
      unfold visible
      have hnext : c.items.drop (c.head + 1) = rest := by
        rw [← List.drop_drop (i := 1) (j := c.head) (l := c.items)]
        rw [hdrop]
        rfl
      dsimp only
      rw [hnext]
      exact hdrop

theorem tryReceive_message_mem (c : Channel α) (hv : Valid c)
    (c' : Channel α) (v : α)
    (h : tryReceive c = (c', .message v)) :
    v ∈ visible c := by
  have hvis := tryReceive_message_head c hv c' v h
  rw [hvis]
  simp

theorem tryReceive_closed_drained (c : Channel α) (hclosed : c.closed = true)
    (hempty : length c = 0) :
    tryReceive c = (c, .closed) :=
  tryReceive_empty_closed c hclosed hempty

theorem tryReceive_closed_pending (c : Channel α) (hv : Valid c)
    (hpos : 0 < length c) :
    ∃ v c', tryReceive c = (c', .message v) := by
  have hne : c.items.drop c.head ≠ [] := by
    intro hnil
    have hlen0 : length c = 0 := (length_eq_zero_iff_drop_nil c).mpr hnil
    omega
  cases hdrop : c.items.drop c.head with
  | nil => exact absurd hdrop hne
  | cons v rest =>
      exact ⟨v, compact { c with head := c.head + 1 },
        tryReceive_of_visible_cons c v rest hdrop⟩

theorem tryReceive_message_length_pos (c : Channel α) (hv : Valid c)
    (c' : Channel α) (v : α)
    (h : tryReceive c = (c', .message v)) :
    0 < length c := by
  have hvis := tryReceive_message_head c hv c' v h
  unfold visible at hvis
  have hne : c.items.drop c.head ≠ [] := by
    rw [hvis]
    simp
  by_cases hz : length c = 0
  · exact absurd ((length_eq_zero_iff_drop_nil c).mp hz) hne
  · omega

/-! ## `channel_try_send` -/

/-- `channel_try_send`: reject closed channels (`invalid_state`), reject full
    channels (`would_block`), otherwise append to the backing list. -/
def trySend (c : Channel α) (v : α) : Result (Channel α) ErrorKind :=
  if c.closed = true then .error .invalid_state
  else if length c ≥ c.capacity then .error .would_block
  else .ok { c with items := c.items ++ [v] }

theorem trySend_closed_error (c : Channel α) (v : α) (h : c.closed = true) :
    trySend c v = .error .invalid_state := by
  simp [trySend, h]

theorem trySend_full_error (c : Channel α) (v : α)
    (hclosed : c.closed = false) (hfull : length c ≥ c.capacity) :
    trySend c v = .error .would_block := by
  unfold trySend
  have hne : ¬ (c.closed = true) := by rw [hclosed]; decide
  simp [hne, hfull]

theorem trySend_ok_exact (c : Channel α) (v : α)
    (hclosed : c.closed = false) (hroom : length c < c.capacity) :
    trySend c v = .ok { c with items := c.items ++ [v] } := by
  unfold trySend
  have hne : ¬ (c.closed = true) := by rw [hclosed]; decide
  have hnf : ¬ (length c ≥ c.capacity) := by omega
  simp [hne, hnf]

theorem trySend_ok_iff (c : Channel α) (v : α) (c' : Channel α) :
    trySend c v = .ok c' ↔
      c.closed = false ∧ length c < c.capacity ∧
      c' = { c with items := c.items ++ [v] } := by
  unfold trySend
  by_cases hc : c.closed = true
  · simp [hc]
  · have hcf : c.closed = false := by
      cases h : c.closed <;> simp_all
    by_cases hfull : length c ≥ c.capacity
    · have hlt : ¬ length c < c.capacity := by omega
      simp [hc, hfull, hcf, hlt]
    · have hroom : length c < c.capacity := by omega
      simp [hc, hfull, hcf, hroom, eq_comm]

theorem trySend_invalid_state_iff (c : Channel α) (v : α) :
    trySend c v = .error .invalid_state ↔ c.closed = true := by
  unfold trySend
  by_cases hc : c.closed = true
  · simp [hc]
  · have hcf : c.closed = false := by
      cases h : c.closed <;> simp_all
    by_cases hfull : length c ≥ c.capacity
    · simp [hc, hfull, hcf]
    · simp [hc, hfull, hcf]

theorem trySend_would_block_iff (c : Channel α) (v : α) :
    trySend c v = .error .would_block ↔
      c.closed = false ∧ length c ≥ c.capacity := by
  unfold trySend
  by_cases hc : c.closed = true
  · have hnf : ¬ (c.closed = false) := by rw [hc]; decide
    simp [hc, hnf]
  · have hcf : c.closed = false := by
      cases h : c.closed <;> simp_all
    by_cases hfull : length c ≥ c.capacity
    · simp [hc, hfull, hcf]
    · simp [hc, hfull, hcf]

theorem trySend_ok_length_succ (c : Channel α) (v : α) (c' : Channel α)
    (hv : Valid c) (h : trySend c v = .ok c') :
    length c' = length c + 1 := by
  have hc := (trySend_ok_iff c v c').mp h
  rw [hc.2.2]
  unfold length
  simp only [List.length_append, List.length_singleton]
  have hle := hv.1
  omega

theorem trySend_ok_valid (c : Channel α) (v : α) (c' : Channel α)
    (hv : Valid c) (h : trySend c v = .ok c') :
    Valid c' := by
  have hc := (trySend_ok_iff c v c').mp h
  rw [hc.2.2]
  have hroom : length c < c.capacity := hc.2.1
  unfold length at hroom
  unfold Valid at hv ⊢
  simp only [List.length_append, List.length_singleton]
  constructor <;> omega

theorem trySend_ok_visible (c : Channel α) (v : α) (c' : Channel α)
    (hv : Valid c) (h : trySend c v = .ok c') :
    visible c' = visible c ++ [v] := by
  have hc := (trySend_ok_iff c v c').mp h
  rw [hc.2.2]
  unfold visible
  rw [List.drop_append]
  have hle := hv.1
  have hdrop0 : c.head - c.items.length = 0 := Nat.sub_eq_zero_of_le hle
  rw [hdrop0]
  simp

theorem trySend_ok_preserves_bounds (c : Channel α) (v : α) (c' : Channel α)
    (hv : Valid c) (h : trySend c v = .ok c') :
    Valid c' ∧ length c' = length c + 1 ∧
      length c' ≤ c'.capacity ∧ c'.capacity = c.capacity ∧
      c'.closed = c.closed := by
  have hc := (trySend_ok_iff c v c').mp h
  refine ⟨trySend_ok_valid c v c' hv h,
    trySend_ok_length_succ c v c' hv h, ?_, ?_, ?_⟩
  · have hvv := trySend_ok_valid c v c' hv h
    exact valid_length_le_capacity c' hvv
  · rw [hc.2.2]
  · rw [hc.2.2]

theorem trySend_examples :
    let c : Channel Nat := { items := [], head := 0, capacity := 2, closed := false }
    trySend c 7 = .ok { c with items := [7] } ∧
    trySend { c with closed := true } 7 = .error .invalid_state ∧
    trySend { c with items := [1, 2], capacity := 2 } 7 = .error .would_block := by
  decide

/-! ## Blocking polling loops (`channel_send`, `channel_receive`) -/

/-- Loop guard of `channel_send`: open and full. -/
def sendWaiting (c : Channel α) : Prop :=
  c.closed ≠ true ∧ c.capacity ≤ length c

/-- Loop guard of `channel_receive`: open and empty. -/
def receiveWaiting (c : Channel α) : Prop :=
  c.closed ≠ true ∧ length c = 0

instance decidableSendWaiting (c : Channel α) : Decidable (sendWaiting c) := by
  unfold sendWaiting
  infer_instance

instance decidableReceiveWaiting (c : Channel α) : Decidable (receiveWaiting c) := by
  unfold receiveWaiting
  infer_instance

/-- Fuel-indexed model of the `channel_send` polling loop: each `step`
    represents the channel after one cooperative yield; when the guard is
    false the loop returns `try_send`. -/
def sendLoop (step : Channel α → Channel α) : Nat → Channel α → α →
    Option (Result (Channel α) ErrorKind)
  | 0, c, v => none
  | fuel + 1, c, v =>
      if sendWaiting c then sendLoop step fuel (step c) v
      else some (trySend c v)

/-- Fuel-indexed model of the `channel_receive` polling loop. -/
def receiveLoop (step : Channel α → Channel α) : Nat → Channel α →
    Option (Channel α × Receive α)
  | 0, c => none
  | fuel + 1, c =>
      if receiveWaiting c then receiveLoop step fuel (step c)
      else some (tryReceive c)

theorem sendWaiting_iff (c : Channel α) :
    sendWaiting c ↔ c.closed ≠ true ∧ c.capacity ≤ length c := Iff.rfl

theorem not_sendWaiting_iff (c : Channel α) :
    ¬ sendWaiting c ↔ c.closed = true ∨ length c < c.capacity := by
  unfold sendWaiting
  by_cases hc : c.closed = true
  · constructor
    · intro _; exact Or.inl hc
    · intro _ hw; exact hw.1 hc
  · constructor
    · intro hw
      have hnotle : ¬ c.capacity ≤ length c := fun hle => hw ⟨hc, hle⟩
      exact Or.inr (by omega)
    · intro h hw
      rcases h with hcl | hlt
      · exact hc hcl
      · have := hw.2; omega

theorem sendLoop_zero (step : Channel α → Channel α) (c : Channel α) (v : α) :
    sendLoop step 0 c v = none := rfl

theorem sendLoop_wait (step : Channel α → Channel α) (fuel : Nat)
    (c : Channel α) (v : α) (h : sendWaiting c) :
    sendLoop step (fuel + 1) c v = sendLoop step fuel (step c) v := by
  simp [sendLoop, h]

theorem sendLoop_exit (step : Channel α → Channel α) (fuel : Nat)
    (c : Channel α) (v : α) (h : ¬ sendWaiting c) :
    sendLoop step (fuel + 1) c v = some (trySend c v) := by
  simp [sendLoop, h]

/-- A closed channel immediately exits the send loop and reports
    `invalid_state` from `try_send`. -/
theorem sendLoop_closed_terminates (step : Channel α → Channel α)
    (c : Channel α) (v : α) (h : c.closed = true) :
    ∀ fuel, sendLoop step (fuel + 1) c v = some (.error .invalid_state) := by
  intro fuel
  have hnot : ¬ sendWaiting c := by
    unfold sendWaiting
    intro hw
    exact hw.1 h
  rw [sendLoop_exit step fuel c v hnot, trySend_closed_error c v h]

/-- One yield that closes the channel causes the send loop to terminate with
    `invalid_state`. -/
theorem sendLoop_closed_after_step (step : Channel α → Channel α)
    (c : Channel α) (v : α) (hwait : sendWaiting c)
    (hclosed : (step c).closed = true) :
    ∀ fuel, sendLoop step (fuel + 2) c v = some (.error .invalid_state) := by
  intro fuel
  have hstep : fuel + 2 = (fuel + 1) + 1 := by omega
  rw [hstep, sendLoop_wait step (fuel + 1) c v hwait]
  exact sendLoop_closed_terminates step (step c) v hclosed fuel

/-- An open channel with space exits the send loop immediately and succeeds. -/
theorem sendLoop_space_ok (step : Channel α → Channel α)
    (c : Channel α) (v : α) (hclosed : c.closed = false)
    (hroom : length c < c.capacity) :
    ∀ fuel, sendLoop step (fuel + 1) c v =
      some (.ok { c with items := c.items ++ [v] }) := by
  intro fuel
  have hnot : ¬ sendWaiting c := by
    unfold sendWaiting
    intro hw
    have := hw.2
    omega
  rw [sendLoop_exit step fuel c v hnot, trySend_ok_exact c v hclosed hroom]

/-- One yield that frees space causes the send loop to terminate with a
    successful `try_send`. -/
theorem sendLoop_space_after_step (step : Channel α → Channel α)
    (c : Channel α) (v : α) (hwait : sendWaiting c)
    (hclosed : (step c).closed = false)
    (hroom : length (step c) < (step c).capacity) :
    ∀ fuel, sendLoop step (fuel + 2) c v =
      some (.ok { step c with items := (step c).items ++ [v] }) := by
  intro fuel
  have hstep : fuel + 2 = (fuel + 1) + 1 := by omega
  rw [hstep, sendLoop_wait step (fuel + 1) c v hwait]
  exact sendLoop_space_ok step (step c) v hclosed hroom fuel

/-- Without progress from the yield hook, a full open channel keeps blocking. -/
theorem sendLoop_stutter_none (step : Channel α → Channel α)
    (c : Channel α) (v : α) (hwait : sendWaiting c) (hfix : step c = c) :
    ∀ fuel, sendLoop step fuel c v = none := by
  intro fuel
  induction fuel with
  | zero => rfl
  | succ fuel ih =>
      rw [sendLoop_wait step fuel c v hwait, hfix, ih]

theorem receiveWaiting_iff (c : Channel α) :
    receiveWaiting c ↔ c.closed ≠ true ∧ length c = 0 := Iff.rfl

theorem not_receiveWaiting_iff (c : Channel α) :
    ¬ receiveWaiting c ↔ c.closed = true ∨ length c ≠ 0 := by
  unfold receiveWaiting
  by_cases hc : c.closed = true
  · constructor
    · intro _; exact Or.inl hc
    · intro _ hw; exact hw.1 hc
  · constructor
    · intro hw
      have hne : length c ≠ 0 := by
        intro hz; exact hw ⟨hc, hz⟩
      exact Or.inr hne
    · intro h hw
      rcases h with hcl | hne
      · exact hc hcl
      · exact hne hw.2

theorem receiveLoop_zero (step : Channel α → Channel α) (c : Channel α) :
    receiveLoop step 0 c = none := rfl

theorem receiveLoop_wait (step : Channel α → Channel α) (fuel : Nat)
    (c : Channel α) (h : receiveWaiting c) :
    receiveLoop step (fuel + 1) c = receiveLoop step fuel (step c) := by
  simp [receiveLoop, h]

theorem receiveLoop_exit (step : Channel α → Channel α) (fuel : Nat)
    (c : Channel α) (h : ¬ receiveWaiting c) :
    receiveLoop step (fuel + 1) c = some (tryReceive c) := by
  simp [receiveLoop, h]

/-- A closed channel exits the receive loop immediately; the result is
    whatever `try_receive` reports (pending message or `closed`). -/
theorem receiveLoop_closed_terminates (step : Channel α → Channel α)
    (c : Channel α) (h : c.closed = true) :
    ∀ fuel, receiveLoop step (fuel + 1) c = some (tryReceive c) := by
  intro fuel
  have hnot : ¬ receiveWaiting c := by
    unfold receiveWaiting
    intro hw
    exact hw.1 h
  rw [receiveLoop_exit step fuel c hnot]

/-- A closed and drained channel terminates with `closed`. -/
theorem receiveLoop_closed_drained (step : Channel α → Channel α)
    (c : Channel α) (hclosed : c.closed = true) (hempty : length c = 0) :
    ∀ fuel, receiveLoop step (fuel + 1) c = some (c, .closed) := by
  intro fuel
  rw [receiveLoop_closed_terminates step c hclosed fuel,
    tryReceive_empty_closed c hclosed hempty]

/-- A closed channel with pending buffered items still delivers them in
    FIFO order before reporting `closed`. -/
theorem receiveLoop_closed_pending (step : Channel α → Channel α)
    (c : Channel α) (hv : Valid c) (hclosed : c.closed = true)
    (hpos : 0 < length c) :
    ∀ fuel, ∃ v c', receiveLoop step (fuel + 1) c = some (c', .message v) := by
  intro fuel
  obtain ⟨v, c', htr⟩ := tryReceive_closed_pending c hv hpos
  rw [receiveLoop_closed_terminates step c hclosed fuel, htr]
  exact ⟨v, c', rfl⟩

/-- A non-empty channel exits the receive loop immediately with the head
    message. -/
theorem receiveLoop_message_terminates (step : Channel α → Channel α)
    (c : Channel α) (hv : Valid c) (hne : length c ≠ 0) :
    ∀ fuel, ∃ v c', receiveLoop step (fuel + 1) c = some (c', .message v) := by
  intro fuel
  have hpos : 0 < length c := by omega
  obtain ⟨v, c', htr⟩ := tryReceive_closed_pending c hv hpos
  have hnot : ¬ receiveWaiting c := by
    unfold receiveWaiting
    intro hw
    exact hne hw.2
  rw [receiveLoop_exit step fuel c hnot, htr]
  exact ⟨v, c', rfl⟩

/-- An open empty channel keeps blocking without yield progress. -/
theorem receiveLoop_stutter_none (step : Channel α → Channel α)
    (c : Channel α) (hwait : receiveWaiting c) (hfix : step c = c) :
    ∀ fuel, receiveLoop step fuel c = none := by
  intro fuel
  induction fuel with
  | zero => rfl
  | succ fuel ih =>
      rw [receiveLoop_wait step fuel c hwait, hfix, ih]

/-- One yield that closes and drains the channel makes the receive loop
    terminate with `closed`. -/
theorem receiveLoop_closed_after_step_drained (step : Channel α → Channel α)
    (c : Channel α) (hwait : receiveWaiting c)
    (hclosed : (step c).closed = true) (hempty : length (step c) = 0) :
    ∀ fuel, receiveLoop step (fuel + 2) c = some (step c, .closed) := by
  intro fuel
  have hstep : fuel + 2 = (fuel + 1) + 1 := by omega
  rw [hstep, receiveLoop_wait step (fuel + 1) c hwait]
  exact receiveLoop_closed_drained step (step c) hclosed hempty fuel

/-! ## FIFO ordering: batched send / receive -/

/-- Sequential `try_send` of a list of values; stops at the first failure. -/
def trySendAll (c : Channel α) : List α → Option (Channel α)
  | [] => some c
  | v :: rest =>
      match trySend c v with
      | .ok c' => trySendAll c' rest
      | .error _ => none

theorem trySendAll_nil (c : Channel α) : trySendAll c [] = some c := rfl

theorem trySendAll_closed_cons (c : Channel α) (v : α) (rest : List α)
    (h : c.closed = true) :
    trySendAll c (v :: rest) = none := by
  unfold trySendAll
  rw [trySend_closed_error c v h]

theorem trySendAll_full_cons (c : Channel α) (v : α) (rest : List α)
    (hclosed : c.closed = false) (hfull : length c ≥ c.capacity) :
    trySendAll c (v :: rest) = none := by
  unfold trySendAll
  rw [trySend_full_error c v hclosed hfull]

/-- Sending a list of values into a channel with enough room preserves the
    invariant, keeps the channel open, and appends the values in order to the
    observable queue. -/
theorem trySendAll_fit : ∀ (c : Channel α) (vs : List α),
    Valid c → c.closed = false → length c + vs.length ≤ c.capacity →
    ∃ c', trySendAll c vs = some c' ∧ Valid c' ∧
      length c' = length c + vs.length ∧
      visible c' = visible c ++ vs ∧
      c'.closed = false ∧ c'.capacity = c.capacity := by
  intro c vs
  induction vs generalizing c with
  | nil =>
      intro hv hclosed hfit
      refine ⟨c, rfl, hv, ?_, ?_, hclosed, rfl⟩
      · simp
      · simp
  | cons v rest ih =>
      intro hv hclosed hfit
      have hroom : length c < c.capacity := by
        have hlen := hfit
        simp only [List.length_cons] at hlen
        omega
      let c1 : Channel α := { c with items := c.items ++ [v] }
      have hsend : trySend c v = .ok c1 := trySend_ok_exact c v hclosed hroom
      have hvalid1 : Valid c1 := trySend_ok_valid c v c1 hv hsend
      have hlen1 : length c1 = length c + 1 :=
        trySend_ok_length_succ c v c1 hv hsend
      have hvis1 : visible c1 = visible c ++ [v] :=
        trySend_ok_visible c v c1 hv hsend
      have hclosed1 : c1.closed = false := by
        have hk := (trySend_ok_iff c v c1).mp hsend
        rw [hk.2.2]
        simp [hclosed]
      have hcap1 : c1.capacity = c.capacity := by
        have hk := (trySend_ok_iff c v c1).mp hsend
        rw [hk.2.2]
      have hfitRest : length c1 + rest.length ≤ c1.capacity := by
        have hlen := hfit
        simp only [List.length_cons] at hlen
        rw [hlen1, hcap1]
        omega
      obtain ⟨c2, hsendAll, hvalid2, hlen2, hvis2, hclosed2, hcap2⟩ :=
        ih c1 hvalid1 hclosed1 hfitRest
      have hsendAll' : trySendAll c (v :: rest) = some c2 := by
        unfold trySendAll
        rw [hsend]
        exact hsendAll
      refine ⟨c2, hsendAll', hvalid2, ?_, ?_, hclosed2, ?_⟩
      · rw [hlen2, hlen1]
        simp only [List.length_cons]
        omega
      · rw [hvis2, hvis1]
        simp [List.append_assoc]
      · exact hcap2.trans hcap1

/-- Receive up to `vs.length` messages in FIFO order. -/
def tryReceiveList (c : Channel α) : List α → Channel α × List α
  | [] => (c, [])
  | _ :: rest =>
      let r := tryReceive c
      match r with
      | (c1, .message v) =>
          let tail := tryReceiveList c1 rest
          (tail.1, v :: tail.2)
      | (c1, _) => (c1, [])

/-- Draining a channel whose visible queue equals `vs` returns exactly `vs`
    in order and leaves the channel empty and valid. -/
theorem tryReceiveList_fifo : ∀ (c : Channel α) (vs : List α),
    Valid c → visible c = vs →
    (tryReceiveList c vs).2 = vs ∧
    Valid (tryReceiveList c vs).1 ∧
    visible (tryReceiveList c vs).1 = [] := by
  intro c vs
  induction vs generalizing c with
  | nil =>
      intro hv hvis
      refine ⟨rfl, hv, hvis⟩
  | cons v rest ih =>
      intro hv hvis
      have hstep : tryReceive c =
          (compact { c with head := c.head + 1 }, .message v) :=
        tryReceive_of_visible_cons c v rest hvis
      have hv1 : Valid (tryReceive c).1 := tryReceive_valid c hv
      have hvis1 : visible (tryReceive c).1 = rest := by
        have h := tryReceive_visible c hv
        rw [hvis] at h
        simpa using h
      have hrec := ih (tryReceive c).1 hv1 hvis1
      have hunfold : tryReceiveList c (v :: rest) =
          let tail := tryReceiveList (tryReceive c).1 rest
          (tail.1, v :: tail.2) := by
        simp [tryReceiveList, hstep]
      refine ⟨?_, ?_, ?_⟩
      · rw [hunfold]
        dsimp only
        rw [hrec.1]
      · rw [hunfold]
        dsimp only
        exact hrec.2.1
      · rw [hunfold]
        dsimp only
        exact hrec.2.2

/-- End-to-end FIFO ordering: messages sent in order `vs` into an empty open
    channel with sufficient capacity are received in the same order `vs`. -/
theorem fifo_sent_received (c : Channel α) (vs : List α)
    (hv : Valid c) (hclosed : c.closed = false) (hempty : length c = 0)
    (hcap : vs.length ≤ c.capacity) :
    ∃ c', trySendAll c vs = some c' ∧
      (tryReceiveList c' vs).2 = vs ∧
      Valid c' ∧ length c' = vs.length ∧
      length (tryReceiveList c' vs).1 = 0 ∧
      visible (tryReceiveList c' vs).1 = [] := by
  have hvis0 : visible c = [] := by
    unfold visible
    exact (length_eq_zero_iff_drop_nil c).mp hempty
  have hfit : length c + vs.length ≤ c.capacity := by
    rw [hempty]
    omega
  obtain ⟨c', hsend, hv', hlen', hvis', _hclosed', _hcap'⟩ :=
    trySendAll_fit c vs hv hclosed hfit
  have hvisVs : visible c' = vs := by
    rw [hvis', hvis0]
    simp
  have hrec := tryReceiveList_fifo c' vs hv' hvisVs
  have hfinal_len0 : length (tryReceiveList c' vs).1 = 0 :=
    (length_eq_zero_iff_drop_nil (tryReceiveList c' vs).1).mpr hrec.2.2
  refine ⟨c', hsend, hrec.1, hv', ?_, hfinal_len0, hrec.2.2⟩
  rw [hlen', hempty]
  simp

theorem tryReceive_examples :
    let c : Channel Nat :=
      { items := [10, 20], head := 0, capacity := 2, closed := false }
    tryReceive c =
        ({ c with head := 1 }, .message 10) ∧
    tryReceive { c with head := 1 } =
        ({ items := [], head := 0, capacity := 2, closed := false }, .message 20) ∧
    tryReceive { c with head := 2 } = ({ c with head := 2 }, .empty) ∧
    tryReceive { c with head := 2, closed := true } =
      ({ c with head := 2, closed := true }, .closed) := by
  decide

theorem fifo_examples :
    visible { items := [1, 2, 3], head := 1, capacity := 4, closed := false } = [2, 3] ∧
    length { items := [1, 2, 3], head := 1, capacity := 4, closed := false } = 2 ∧
    trySendAll { items := [], head := 0, capacity := 2, closed := false } [5, 6] =
      some { items := [5, 6], head := 0, capacity := 2, closed := false } ∧
    (tryReceiveList { items := [5, 6], head := 0, capacity := 2, closed := false } [0, 0]).2 =
      [5, 6] := by
  decide

end XDesign.Stdlib.Channel
