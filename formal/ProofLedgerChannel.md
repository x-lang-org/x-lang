# X Stdlib Channel — Lean 4 Proof Ledger

This ledger records the Lean 4.37.1 model and machine-checked contracts in
`formal/XDesign/StdlibChannel.lean` (namespace `XDesign.Stdlib.Channel`) for
the pure-X bounded FIFO channel module
`stdlib/platform/sync/channel.x`.

## Scope

- Modeled:
  - Channel state as `(items : List α, head : Nat, capacity : Nat,
    closed : Bool)` with the live queue `visible c = items.drop head`,
    `length c = items.length - head`, `capacity`, `isClosed`, `isEmpty`, and
    the state invariant `Valid c := head ≤ items.length ∧ items.length ≤
    head + capacity`. Basic length/drop/empty accessor contracts and
    `length ≤ capacity` are proved (`valid_length_le_capacity`,
    `valid_head_le_length`, `length_eq_zero_iff_drop_nil`,
    `length_eq_zero_iff_valid_drained`, `length_eq_visible_length`,
    `isEmpty_eq_true_iff`, `isEmpty_eq_false_iff`).
  - `channel_buffered`: non-positive capacity rejected with `invalid_input`,
    positive capacity returns an empty open channel whose length is 0,
    invariant holds, and capacity is `capacity.toNat`
    (`buffered_nonpos`, `buffered_ok_of_pos`, `buffered_ok_iff`,
    `buffered_ok_length_zero`, `buffered_ok_valid`,
    `buffered_ok_not_closed`, `buffered_ok_capacity`,
    `buffered_ok_empty`).
  - `channel_compact` / `channel_close` / `channel_clear`: compaction
    preserves the observable queue sequence and length and is idempotent,
    valid, and preserves capacity/closed; close is idempotent and preserves
    queue/length/capacity/validity; clear empties the queue and is
    idempotent/valid (`compact_visible`, `compact_length`,
    `compact_capacity`, `compact_closed`, `compact_idempotent`,
    `compact_valid`, `close_closed`, `close_idempotent`, `close_length`,
    `close_visible`, `close_capacity`, `close_valid`, `close_isClosed`,
    `clear_length`, `clear_visible`, `clear_empty`, `clear_idempotent`,
    `clear_closed`, `clear_capacity`, `clear_valid`).
  - `channel_try_receive`: models the drop-head match, incrementing `head`,
    and compaction when the queue is fully consumed. Proved: valid state
    preservation and capacity/closed preservation, observable queue advances
    by one (`visible (try_receive c).1 = (visible c).drop 1`), length
    decrements (`length c - 1`), empty-open/empty-closed results, message
    head/ordering/membership and non-empty length, drained closed state,
    and pending-message delivery on closed channels
    (`tryReceive_of_visible_cons`, `head_lt_length_of_drop_cons`,
    `tryReceive_valid`, `tryReceive_visible`, `tryReceive_length`,
    `tryReceive_closed_preserved`, `tryReceive_capacity_preserved`,
    `tryReceive_valid_capacity`, `tryReceive_empty_open`,
    `tryReceive_empty_closed`, `tryReceive_message_head`,
    `tryReceive_message_mem`, `tryReceive_closed_drained`,
    `tryReceive_closed_pending`, `tryReceive_message_length_pos`).
  - `channel_try_send`: models the closed guard (`invalid_state`), full guard
    (`would_block`), and append with `items ++ [value]`. Proved exact
    closed/full/ok characterizations, value/length invariants, visibility
    append order, valid-state preservation and capacity/closed preservation,
    plus concrete examples (`trySend_closed_error`, `trySend_full_error`,
    `trySend_ok_exact`, `trySend_ok_iff`, `trySend_invalid_state_iff`,
    `trySend_would_block_iff`, `trySend_ok_length_succ`,
    `trySend_ok_valid`, `trySend_ok_visible`,
    `trySend_ok_preserves_bounds`, `trySend_examples`).
  - Blocking `channel_send` / `channel_receive` polling loops: loop guards
    `sendWaiting` (open and full) and `receiveWaiting` (open and empty),
    exact guard negation, fuel-indexed loops parameterised by an abstract
    `step` (one cooperative yield), wait/exit equations, immediate
    termination on closed channels (`invalid_state` for send; `closed` for
    drained receive; pending message for non-drained receive), termination
    after a yield that closes/frees/drains the channel, immediate success
    when space/message is available, and non-termination under a stuttering
    yield hook (`sendWaiting_iff`, `not_sendWaiting_iff`, `sendLoop_zero`,
    `sendLoop_wait`, `sendLoop_exit`, `sendLoop_closed_terminates`,
    `sendLoop_closed_after_step`, `sendLoop_space_ok`,
    `sendLoop_space_after_step`, `sendLoop_stutter_none`,
    `receiveWaiting_iff`, `not_receiveWaiting_iff`, `receiveLoop_zero`,
    `receiveLoop_wait`, `receiveLoop_exit`,
    `receiveLoop_closed_terminates`, `receiveLoop_closed_drained`,
    `receiveLoop_closed_pending`, `receiveLoop_message_terminates`,
    `receiveLoop_stutter_none`,
    `receiveLoop_closed_after_step_drained`).
  - FIFO ordering: sequential batched send `trySendAll` with capacity-fit
    framing (it preserves `Valid`, length, closed/capacity, and appends the
    sent values in order to `visible` when every send has room; closed/full
    immediate failure laws), receive-list draining `tryReceiveList` returning
    exactly the visible queue in order and leaving it empty/valid, and the
    end-to-end theorem that sending `vs` into an empty open channel with
    sufficient capacity then receiving the same number of messages delivers
    exactly `vs` in order (`trySendAll_nil`, `trySendAll_closed_cons`,
    `trySendAll_full_cons`, `trySendAll_fit`, `tryReceiveList_fifo`,
    `fifo_sent_received`, `tryReceive_examples`, `fifo_examples`).
- Not modeled here:
  - Real concurrency: concurrent tasks, shared mutable channel races,
    preemption, memory model and the runtime lock released by
    `_runtime_thread_yield`. The yield hook `step` is an arbitrary state
    transformer; the loop theorems state what happens if/when the yield
    produces a ready state, not that a scheduler will ever produce one.
  - Fairness, deadlock detection and liveness for open channels with no
    producer/consumer: only the stuttering-yield non-termination and
    closed/space/message readiness theorems are proved.
  - Error messages and numeric error codes (only `ErrorKind` is retained);
    on error the source leaves the channel unchanged, while the functional
    model returns `Result.error` without carrying a channel state (loop
    results likewise stop with `some (.error _)`).
  - `Channel<T>` language-level unbuffered synchronous channels and
    `wait for any` (not part of `channel.x`), plus runtime `items` list
    representation, growth/reallocation and GC behavior.
  - Non-`Nat`/overflowing capacity values: `channel_buffered` rejects
    `capacity <= 0` and converts positive `Int` via `Int.toNat`; direct
    construction of a `Channel` with non-positive capacity or violating
    `Valid` is outside the proved contracts (operations take `Valid` where
    length bounds are needed).

## Theorems (90)

- State/invariant helpers: `valid_length_le_capacity`, `valid_head_le_length`,
  `length_eq_zero_iff_drop_nil`, `length_eq_zero_iff_valid_drained`,
  `length_eq_visible_length`, `isEmpty_eq_true_iff`, `isEmpty_eq_false_iff`.
- `channel_buffered`: `buffered_nonpos`, `buffered_ok_of_pos`,
  `buffered_ok_iff`, `buffered_ok_length_zero`, `buffered_ok_valid`,
  `buffered_ok_not_closed`, `buffered_ok_capacity`, `buffered_ok_empty`.
- `channel_compact` / `channel_close` / `channel_clear`:
  `compact_visible`, `compact_length`, `compact_capacity`, `compact_closed`,
  `compact_idempotent`, `compact_valid`, `close_closed`, `close_idempotent`,
  `close_length`, `close_visible`, `close_capacity`, `close_valid`,
  `close_isClosed`, `clear_length`, `clear_visible`, `clear_empty`,
  `clear_idempotent`, `clear_closed`, `clear_capacity`, `clear_valid`.
- `channel_try_receive`: `tryReceive_of_visible_cons`,
  `head_lt_length_of_drop_cons`, `tryReceive_valid`, `tryReceive_visible`,
  `tryReceive_length`, `tryReceive_closed_preserved`,
  `tryReceive_capacity_preserved`, `tryReceive_valid_capacity`,
  `tryReceive_empty_open`, `tryReceive_empty_closed`,
  `tryReceive_message_head`, `tryReceive_message_mem`,
  `tryReceive_closed_drained`, `tryReceive_closed_pending`,
  `tryReceive_message_length_pos`.
- `channel_try_send`: `trySend_closed_error`, `trySend_full_error`,
  `trySend_ok_exact`, `trySend_ok_iff`, `trySend_invalid_state_iff`,
  `trySend_would_block_iff`, `trySend_ok_length_succ`,
  `trySend_ok_valid`, `trySend_ok_visible`,
  `trySend_ok_preserves_bounds`, `trySend_examples`.
- Blocking polling loops: `sendWaiting_iff`, `not_sendWaiting_iff`,
  `sendLoop_zero`, `sendLoop_wait`, `sendLoop_exit`,
  `sendLoop_closed_terminates`, `sendLoop_closed_after_step`,
  `sendLoop_space_ok`, `sendLoop_space_after_step`,
  `sendLoop_stutter_none`, `receiveWaiting_iff`,
  `not_receiveWaiting_iff`, `receiveLoop_zero`, `receiveLoop_wait`,
  `receiveLoop_exit`, `receiveLoop_closed_terminates`,
  `receiveLoop_closed_drained`, `receiveLoop_closed_pending`,
  `receiveLoop_message_terminates`, `receiveLoop_stutter_none`,
  `receiveLoop_closed_after_step_drained`.
- FIFO ordering: `trySendAll_nil`, `trySendAll_closed_cons`,
  `trySendAll_full_cons`, `trySendAll_fit`, `tryReceiveList_fifo`,
  `fifo_sent_received`, `tryReceive_examples`, `fifo_examples`.

## Build and axiom check

- Build: `cd formal && PATH=/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH lake build`
  → `Build completed successfully (119 jobs)` (Lean 4.37.1).
- No `sorry`, `admit`, `native_decide`, or custom `axiom` in the new file
  (grep-verified after stripping comments).

## Honest gaps

- The blocking `send`/`receive` loops are modelled with a fuel bound and an
  abstract `step : Channel α → Channel α` representing the state visible
  after one `_runtime_thread_yield`. The real runtime schedules other tasks
  during the yield; this model proves only the pure loop-control contracts
  (guard equivalence, wait/exit equations, immediate termination and
  termination after a yield that reaches a closed/space/message state) and
  the stutter case. Concurrent interleavings, data races, fairness, and
  mutual exclusion between `send`, `receive`, `close` and `clear` are not
  modelled or proved.
- Error paths in the functional model return `Result.error` without the
  post-state; the source leaves the channel record unchanged on error. The
  theorem `trySend_closed_error`/`trySend_full_error` therefore describes
  the error kind only, not state preservation across an error call.
- Only `ErrorKind` is retained from X's `Error`; messages and error codes
  are dropped. The runtime's `Channel<T>` language-level channels, the
  thread-yield primitive itself, and list growth/GC/performance invariants
  are not modelled.
- Capacity conversion assumes the `channel_buffered` guard
  `capacity > 0`; arbitrary manually constructed records with invalid
  `head`/`items`/`capacity` relationships fall outside `Valid` and the
  length-decrement/ordering laws that assume it.
