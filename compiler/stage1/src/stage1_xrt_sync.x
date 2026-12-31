// X stage1 runtime-core pure-X deterministic synchronization model
// (module stage1_xrt_sync)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic,
// single-threaded pure-X model of the `_runtime_sync_*`, `_runtime_thread_*`,
// and `_runtime_wait_channel_change` primitive families from
// `compiler/lib/runtime_source.ml`.  It covers all 49 inventory symbols in
// those categories (40 sync, 8 thread, 1 wait).  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only
// exercised by `compiler/stage1/tests/xrt_sync_smoke.x`.  It creates no OS
// threads, locks, condition variables, or atomics, calls no `_runtime_*`
// builtin, and does not replace any C symbol.
//
// Design constraints:
//   - Pure X source only.  Imports `stage1_xrt` (for `Stage1XrtError` in the
//     error adapter and FNV-1a snapshot fingerprinting) and `math` (wrapping
//     64-bit add/sub for atomic arithmetic).  No C, no OS calls, no
//     third-party dependencies.
//   - Deterministic: all state lives in an explicit `Stage1XrtSyncState`
//     value passed by the caller (mutable where an operation changes it).
//     There is no global mutable state, no wall/monotonic clock, no
//     randomness, no hash-map iteration, no locale, no host thread id, and no
//     OS scheduling.  Every result, handle, counter, snapshot, and error
//     message depends only on the call sequence.
//   - No panics: invalid handles, wrong object kinds, invalid memory orders,
//     negative timeouts, non-positive wait-group deltas, count overflows,
//     slot exhaustion, misuse (unlocking an unheld mutex, destroying a locked
//     object), and every operation that would block in the C runtime return
//     `Result.error` with a typed `Stage1XrtSyncError` (kind + runtime-style
//     status code + message prefixed `stage1_xrt_sync: `).  The C runtime
//     panics on allocation exhaustion, spawn failure, and bad argument types;
//     this model never panics.
//   - Single-threaded: callers must mutate state only through this API.
//     Callers drive modeled threads explicitly (see "Thread model").
//
// Runtime mapping table (all entries wired through the pure-X runtime assembly, Round 3):
//
//   C runtime primitive                              pure-X model function
//   -----------------------------------------------  -----------------------------------------
//   _runtime_sync_new_mutex()                        mutex_new(state)
//   _runtime_sync_new_rwlock()                       rwlock_new(state)
//   _runtime_sync_new_atomic_integer(initial)        atomic_int_new(state, initial = 0)
//   _runtime_sync_new_atomic_boolean(initial)        atomic_bool_new(state, initial = false)
//   _runtime_sync_new_wait_group()                   wait_group_new(state)
//   _runtime_sync_new_once()                         once_new(state)
//   _runtime_sync_new_condvar()                      condvar_new(state)
//   _runtime_sync_destroy(handle)                    destroy(state, handle)
//   _runtime_sync_mutex_lock(handle)                 mutex_lock(state, handle)
//   _runtime_sync_mutex_try_lock(handle)             mutex_try_lock(state, handle)
//   _runtime_sync_mutex_unlock(handle)               mutex_unlock(state, handle)
//   _runtime_sync_rwlock_read_lock(handle)           rwlock_read_lock(state, handle)
//   _runtime_sync_rwlock_write_lock(handle)          rwlock_write_lock(state, handle)
//   _runtime_sync_rwlock_try_read_lock(handle)       rwlock_try_read_lock(state, handle)
//   _runtime_sync_rwlock_try_write_lock(handle)      rwlock_try_write_lock(state, handle)
//   _runtime_sync_rwlock_read_unlock(handle)         rwlock_read_unlock(state, handle)
//   _runtime_sync_rwlock_write_unlock(handle)        rwlock_write_unlock(state, handle)
//   _runtime_sync_atomic_int_load(h, order)          atomic_int_load(state, h, order = 4)
//   _runtime_sync_atomic_int_store(h, v, order)      atomic_int_store(state, h, v, order = 4)
//   _runtime_sync_atomic_int_add(h, d, order)        atomic_int_add(state, h, d, order = 4)
//   _runtime_sync_atomic_int_sub(h, d, order)        atomic_int_sub(state, h, d, order = 4)
//   _runtime_sync_atomic_int_and(h, m, order)        atomic_int_and(state, h, m, order = 4)
//   _runtime_sync_atomic_int_or(h, m, order)         atomic_int_or(state, h, m, order = 4)
//   _runtime_sync_atomic_int_xor(h, m, order)        atomic_int_xor(state, h, m, order = 4)
//   _runtime_sync_atomic_int_swap(h, v, order)       atomic_int_swap(state, h, v, order = 4)
//   _runtime_sync_atomic_int_compare_exchange(...)   atomic_int_compare_exchange(state, h, expected, desired, order = 4)
//   _runtime_sync_atomic_bool_load(h, order)         atomic_bool_load(state, h, order = 4)
//   _runtime_sync_atomic_bool_store(h, v, order)     atomic_bool_store(state, h, v, order = 4)
//   _runtime_sync_atomic_bool_swap(h, v, order)      atomic_bool_swap(state, h, v, order = 4)
//   _runtime_sync_atomic_bool_compare_exchange(...)  atomic_bool_compare_exchange(state, h, expected, desired, order = 4)
//   _runtime_sync_fence(order)                       fence(state, order = 4)
//   _runtime_sync_wg_add(handle, delta)              wait_group_add(state, handle, delta)
//   _runtime_sync_wg_done(handle)                    wait_group_done(state, handle)
//   _runtime_sync_wg_wait(handle)                    wait_group_wait(state, handle)
//   _runtime_sync_once_begin(handle)                 once_begin(state, handle)
//   _runtime_sync_once_finish(handle)                once_finish(state, handle)
//   _runtime_sync_condvar_wait(cond, mutex)          condvar_wait(state, cond, mutex)
//   _runtime_sync_condvar_wait_timeout(c, m, ns)     condvar_wait_timeout(state, cond, mutex, timeout_ns)
//   _runtime_sync_condvar_notify_one(cond)           condvar_notify_one(state, cond)
//   _runtime_sync_condvar_notify_all(cond)           condvar_notify_all(state, cond)
//   _runtime_thread_current_id()                     thread_current_id(state)
//   _runtime_thread_yield()                          thread_yield(state)
//   _runtime_thread_available_parallelism()          thread_available_parallelism(state)
//   _runtime_thread_spawn(closure)                   thread_spawn(state, action)
//   _runtime_thread_spawn_with_stack(closure, size)  thread_spawn_with_stack(state, action, stack_size)
//   _runtime_thread_join(handle)                     thread_join(state, handle)
//   _runtime_thread_is_finished(handle)              thread_is_finished(state, handle)
//   _runtime_thread_detach(handle)                   thread_detach(state, handle)
//   _runtime_wait_channel_change()                   wait_channel_change(state)
//                                                    (+ notify_channel_change(state) latch)
//
// Model-only helpers (no direct C runtime primitive; documented counterparts):
//   state_new(), state_new_with_parallelism(p), verify(state), stats(state),
//   snapshot_text(state), snapshot_fingerprint(state),
//   object_count/object_slot_count/object_handle_valid/object_kind,
//   object_kind_name/object_kind_code, error_kind_name/error_kind_status,
//   error_to_xrt,
//   mutex_owner/mutex_is_locked, rwlock_reader_count/rwlock_writer,
//   condvar_notify_pending/condvar_broadcast_pending/condvar_has_pending,
//   wait_group_try_wait/wait_group_count, once_state/once_owner/once_is_done,
//   semaphore_new/acquire/try_acquire/release/count/wait_timeout
//     (stdlib ioext.semaphore_* is a counting semaphore over an atomic integer),
//   barrier_new/wait/arrived/generation/threshold
//     (stdlib threadx.barrier_* is a barrier over mutex + condvar),
//   thread_run/thread_switch/thread_info/thread_id_of/thread_set_parallelism,
//   thread_count/thread_slot_count/thread_state_name,
//   notify_channel_change.
//
// Public API (qualified as stage1_xrt_sync.<name>; declarations carry the
// `stage1_xrt_sync_` prefix):
//
//   Constants:
//     MAX_OBJECTS = 512             // matches X_MAX_SYNC
//     MAX_THREADS = 256             // matches X_MAX_THREAD_HANDLES
//     MAIN_THREAD_ID = 1
//     FIRST_THREAD_ID = 2           // first spawned modeled thread id
//     DEFAULT_PARALLELISM = 1
//     MAX_PARALLELISM = 256
//     ORDER_RELAXED = 0, ORDER_CONSUME = 1, ORDER_ACQUIRE = 1,
//     ORDER_RELEASE = 2, ORDER_ACQUIRE_RELEASE = 3, ORDER_SEQUENTIAL = 4
//     ONCE_NOT_STARTED = 0, ONCE_RUNNING = 1, ONCE_FINISHED = 2
//     INT64_MAX = 9223372036854775807
//     INT64_MIN = -9223372036854775807 - 1
//
//   Types:
//     choice Stage1XrtSyncErrorKind {
//       sync_invalid_input, sync_out_of_range, sync_would_block,
//       sync_invalid_state }
//     record Stage1XrtSyncError { kind, status, message }
//     choice Stage1XrtSyncKind { kind_mutex, kind_rwlock, kind_atomic_int,
//       kind_atomic_bool, kind_wait_group, kind_once, kind_condvar,
//       kind_semaphore, kind_barrier }
//     record Stage1XrtSyncReader { thread_id, count }
//     record Stage1XrtSyncObject        // one handle slot (internal fields)
//     choice Stage1XrtSyncThreadState { thread_ready, thread_running,
//       thread_finished }
//     record Stage1XrtSyncThread        // one thread handle slot
//     record Stage1XrtSyncState         // all model state + lifetime counters
//     record Stage1XrtSyncCompareExchange { swapped, actual }
//     record Stage1XrtSyncBoolCompareExchange { swapped, actual }
//     record Stage1XrtSyncBarrierWait { leader, completed, generation, arrived }
//     record Stage1XrtSyncThreadInfo { handle, thread_id, state, detached,
//       stack_size, has_result, result }
//     record Stage1XrtSyncStats { live_objects, object_slots, live_threads,
//       thread_slots, allocations, destroys, contentions, mutex_locks,
//       mutex_try_locks, mutex_unlocks, rwlock_read_locks,
//       rwlock_write_locks, rwlock_read_unlocks, rwlock_write_unlocks,
//       condvar_waits, condvar_woken, condvar_timed_out, condvar_would_block,
//       condvar_notify_ones, condvar_notify_alls, atomic_ops, fences,
//       wait_group_adds, wait_group_dones, wait_group_waits,
//       wait_group_would_block, once_begins, once_finishes,
//       semaphore_acquires, semaphore_releases, semaphore_would_block,
//       barrier_waits, barrier_advances, thread_spawns, thread_runs,
//       thread_joins, thread_detaches, thread_yields }
//
//   State lifecycle and observers:
//     state_new() -> Stage1XrtSyncState
//     state_new_with_parallelism(parallelism)
//       -> Result<Stage1XrtSyncState, Stage1XrtSyncError>   // 1..MAX_PARALLELISM
//     verify(state) -> Result<unit, Stage1XrtSyncError>
//     stats(state) -> Stage1XrtSyncStats
//     snapshot_text(state) -> string
//     snapshot_fingerprint(state) -> integer                // FNV-1a 64
//     object_count(state) / object_slot_count(state) -> integer
//     object_handle_valid(state, handle) -> boolean
//     object_kind(state, handle) -> Result<Stage1XrtSyncKind, Stage1XrtSyncError>
//     object_kind_name(kind) -> string
//     object_kind_code(kind) -> integer                     // 1..9
//     error_kind_name(kind) -> string
//     error_kind_status(kind) -> integer                    // 4, 6, 9 or 11
//     error_to_xrt(err) -> Stage1XrtError
//
//   Object lifecycle:
//     mutex_new / rwlock_new / condvar_new / wait_group_new / once_new
//       / atomic_int_new(state, initial = 0)
//       / atomic_bool_new(state, initial = false)
//       / semaphore_new(state, initial) / barrier_new(state, threshold)
//       -> Result<integer, Stage1XrtSyncError>              // handle 1..MAX_OBJECTS
//     destroy(state, handle) -> Result<unit, Stage1XrtSyncError>
//       // any kind; refuses while the object is in active use
//
//   Mutex (non-reentrant):
//     mutex_lock(state, handle) -> Result<unit, Stage1XrtSyncError>
//     mutex_try_lock(state, handle) -> Result<boolean, Stage1XrtSyncError>
//     mutex_unlock(state, handle) -> Result<unit, Stage1XrtSyncError>
//     mutex_owner(state, handle) -> Result<integer, Stage1XrtSyncError>
//       // 0 when unheld, else modeled thread id
//     mutex_is_locked(state, handle) -> Result<boolean, Stage1XrtSyncError>
//
//   RwLock (per-thread reader counts, exclusive writer):
//     rwlock_read_lock / rwlock_write_lock / rwlock_try_read_lock
//       / rwlock_try_write_lock / rwlock_read_unlock
//       / rwlock_write_unlock (state, handle)
//       -> Result<unit|boolean, Stage1XrtSyncError>
//     rwlock_reader_count(state, handle) -> Result<integer, Stage1XrtSyncError>
//     rwlock_writer(state, handle) -> Result<integer, Stage1XrtSyncError>
//
//   Condition variable (latched notifications):
//     condvar_wait(state, cond, mutex) -> Result<unit, Stage1XrtSyncError>
//     condvar_wait_timeout(state, cond, mutex, timeout_ns)
//       -> Result<boolean, Stage1XrtSyncError>
//     condvar_notify_one(state, cond) -> Result<unit, Stage1XrtSyncError>
//     condvar_notify_all(state, cond) -> Result<unit, Stage1XrtSyncError>
//     condvar_notify_pending(state, cond) -> Result<integer, Stage1XrtSyncError>
//     condvar_broadcast_pending(state, cond) -> Result<boolean, Stage1XrtSyncError>
//     condvar_has_pending(state, cond) -> Result<boolean, Stage1XrtSyncError>
//
//   Wait group:
//     wait_group_add(state, handle, delta) -> Result<unit, Stage1XrtSyncError>
//     wait_group_done(state, handle) -> Result<unit, Stage1XrtSyncError>
//     wait_group_wait(state, handle) -> Result<unit, Stage1XrtSyncError>
//     wait_group_try_wait(state, handle) -> Result<boolean, Stage1XrtSyncError>
//     wait_group_count(state, handle) -> Result<integer, Stage1XrtSyncError>
//
//   Once:
//     once_begin(state, handle) -> Result<boolean, Stage1XrtSyncError>
//     once_finish(state, handle) -> Result<unit, Stage1XrtSyncError>
//     once_state(state, handle) -> Result<integer, Stage1XrtSyncError>
//     once_owner(state, handle) -> Result<integer, Stage1XrtSyncError>
//     once_is_done(state, handle) -> Result<boolean, Stage1XrtSyncError>
//
//   Atomics and fence (order must be an integer 0..4):
//     atomic_int_load / atomic_int_store / atomic_int_add / atomic_int_sub
//       / atomic_int_and / atomic_int_or / atomic_int_xor / atomic_int_swap
//       / atomic_int_compare_exchange(state, handle, ..., order = 4)
//       -> Result<integer|unit|Stage1XrtSyncCompareExchange, Stage1XrtSyncError>
//     atomic_bool_load / atomic_bool_store / atomic_bool_swap
//       / atomic_bool_compare_exchange(state, handle, ..., order = 4)
//       -> Result<boolean|unit|Stage1XrtSyncBoolCompareExchange, Stage1XrtSyncError>
//     fence(state, order = 4) -> Result<unit, Stage1XrtSyncError>
//
//   Semaphore (model-only, counting):
//     semaphore_acquire(state, handle) -> Result<unit, Stage1XrtSyncError>
//     semaphore_try_acquire(state, handle) -> Result<boolean, Stage1XrtSyncError>
//     semaphore_release(state, handle, count = 1) -> Result<integer, Stage1XrtSyncError>
//     semaphore_wait_timeout(state, handle, timeout_ns)
//       -> Result<boolean, Stage1XrtSyncError>
//     semaphore_count(state, handle) -> Result<integer, Stage1XrtSyncError>
//
//   Barrier (model-only):
//     barrier_wait(state, handle) -> Result<Stage1XrtSyncBarrierWait, Stage1XrtSyncError>
//     barrier_arrived / barrier_generation / barrier_threshold(state, handle)
//       -> Result<integer, Stage1XrtSyncError>
//
//   Threads:
//     thread_spawn(state, action: function(Stage1XrtSyncState) -> integer)
//       -> Result<integer, Stage1XrtSyncError>
//     thread_spawn_with_stack(state, action, stack_size)
//       -> Result<integer, Stage1XrtSyncError>
//     thread_run(state, handle) -> Result<integer, Stage1XrtSyncError>
//     thread_join(state, handle) -> Result<integer, Stage1XrtSyncError>
//     thread_is_finished(state, handle) -> boolean
//     thread_detach(state, handle) -> Result<unit, Stage1XrtSyncError>
//     thread_yield(state)
//     thread_current_id(state) -> integer
//     thread_available_parallelism(state) -> integer
//     thread_set_parallelism(state, count) -> Result<unit, Stage1XrtSyncError>
//     thread_switch(state, thread_id) -> Result<unit, Stage1XrtSyncError>
//     thread_info(state, handle) -> Result<Stage1XrtSyncThreadInfo, Stage1XrtSyncError>
//     thread_id_of(state, handle) -> Result<integer, Stage1XrtSyncError>
//     thread_count(state) / thread_slot_count(state) -> integer
//     thread_state_name(state) -> string
//
//   Channel-change wait (language channel scheduling hook):
//     wait_channel_change(state) -> Result<unit, Stage1XrtSyncError>
//     notify_channel_change(state)
//
// Error model and status mapping:
//   `Stage1XrtSyncError.status` follows the runtime convention (0 is success
//   and is never stored; any non-zero status is ErrorKind code + 1, see
//   stdlib/core/lang/errors.x):
//     kind                    status  runtime category   typical model cause
//     ----------------------  ------  -----------------  --------------------------------
//     sync_invalid_input      4       invalid_input      bad memory order, negative
//                                                         timeout, non-positive delta
//     sync_out_of_range       6       out_of_range       wait-group/semaphore overflow,
//                                                         slot/handle/id exhaustion
//     sync_would_block        9       would_block        operation that would block
//     sync_invalid_state      11      invalid_state      invalid/wrong-kind handle,
//                                                         misuse, verify failure
//   Messages are prefixed `stage1_xrt_sync: ` and reuse the C runtime's
//   operation prefixes (`sync.mutex.lock: ...`, `sync.atomic_integer.add: ...`,
//   `thread.join: ...`) where a counterpart exists.  Runtime errno/Win32 wait
//   failure text (status 10) is not modeled because the model never performs a
//   platform wait.
//
// Blocking and scheduling model (deviations from the C runtime):
//   The C runtime blocks the calling OS thread for contended locks, condition
//   waits, wait-group waits, once initialization, and thread joins.  This
//   module is single-threaded and never blocks, sleeps, spins, or yields to an
//   OS scheduler.  Deterministic replacements:
//     - A lock attempt that finds the mutex/rwlock held by another modeled
//       thread returns sync_would_block (status 9) and leaves the object
//       unchanged.  try_lock/try_read_lock/try_write_lock return ok(false).
//     - Mutexes and rwlocks are non-reentrant on every platform: a relock by
//       the owner returns sync_would_block with "already held/locked by the
//       current thread".  (The C runtime's Win32 CRITICAL_SECTION is
//       reentrant while POSIX pthread mutexes are not; the model picks the
//       non-reentrant rule and documents the difference.)
//     - Unlocking an unheld object, or by a thread that does not own it,
//       returns sync_invalid_state instead of undefined behavior.
//     - Condition variables latch notifications: notify_one increments a
//       pending counter and notify_all sets a broadcast flag, both consumed by
//       a later wait/wait_timeout.  Real OS condition variables discard
//       notifications when no thread is waiting; latching lets a single-
//       threaded test exercise the success path.  `condvar_wait` requires the
//       current modeled thread to own the mutex; on success the mutex stays
//       owned (the atomic release/reacquire is modeled as instantaneous); with
//       no pending notification it returns sync_would_block and the mutex
//       remains owned.  `condvar_wait_timeout` returns ok(false) when no
//       notification is pending (modeled immediate timeout; no time passes).
//     - `wait_group_wait` returns ok when the count is zero and
//       sync_would_block when it is nonzero (the count is unchanged).
//     - `once_begin` returns ok(true) to the thread that transitions 0 -> 1,
//       ok(false) when the state is already 2, and sync_would_block while the
//       state is 1 (the runtime spins until the owner finishes).
//       `once_finish` unconditionally stores state 2 (matching the runtime).
//     - `wait_channel_change` consumes a latched channel notification
//       (`notify_channel_change`, or any future channel event hook) and returns
//       sync_would_block when none is pending.  The runtime waits on a global
//       condition variable broadcast by channel operations.
//     - `destroy` is stricter than the runtime: it refuses (invalid_state) to
//       destroy a locked mutex/rwlock, a wait group with a nonzero count, a
//       once whose initializer is running, or a barrier with parked arrivals.
//       The runtime destroys such objects unconditionally (undefined behavior
//       if they are still in use).
//
// Thread model:
//   Spawned threads are explicit state machines, not OS threads.  Handles are
//   slots 1..MAX_THREADS (lowest free slot reused, matching the runtime's
//   X_MAX_THREAD_HANDLES scan).  Modeled thread ids are assigned monotonically
//   from FIRST_THREAD_ID (2); the main modeled thread has id MAIN_THREAD_ID
//   (1) and is the initial `current_thread`.  `thread_spawn` registers an
//   action `function(Stage1XrtSyncState) -> integer` and returns a handle; the
//   thread starts in `thread_ready` and does not run concurrently.
//   `thread_run(state, handle)` executes the action synchronously with
//   `current_thread` set to the thread's id (restored afterwards), stores the
//   integer result, marks the thread `thread_finished`, and releases the slot
//   immediately if the thread was detached.  `thread_join(state, handle)`
//   models "wait until finished": it executes a ready thread's action, then
//   returns the stored result and frees the slot (the runtime join frees the
//   slot as well).  The result is captured before the slot is released, so a
//   ready thread whose action detaches itself still yields its result and
//   frees its slot.  Joining a detached thread, a freed handle, or the running
//   current thread returns sync_invalid_state; joining a thread that is
//   running on another modeled thread returns sync_would_block.
//   `thread_is_finished` returns true for out-of-range and unused handles,
//   matching the runtime's total boolean result.  `thread_detach` frees a
//   finished thread's slot immediately and otherwise marks the thread detached
//   so its slot is freed when the action finishes (including when the action
//   detaches itself while running).
//   `thread_switch(state, thread_id)` is a model-only scheduler step that
//   changes `current_thread` to the main thread or to a live (ready/running)
//   spawned thread so callers can exercise ownership and contention rules
//   deterministically.  `thread_run`/`thread_join` save and restore
//   `current_thread`; if the saved thread is the one that just finished (or is
//   otherwise no longer live), `current_thread` falls back to MAIN_THREAD_ID.
//   `thread_spawn_with_stack` clamps negative stack sizes to 0 like the
//   runtime; the value is stored as modeled metadata only.  Thread actions
//   return a single integer payload (the runtime closure may return any
//   value; the model restricts payloads to integers).
//
// Object/handle model:
//   - Object handles are slots 1..MAX_OBJECTS (512, matching X_MAX_SYNC).
//     Allocation reuses the lowest free slot (matching x_sync_alloc); slots
//     are dense up to the high-water slot count (`object_slot_count`).
//     Handles of destroyed objects are invalid until reused.
//   - Atomic integer arithmetic wraps in 64-bit two's complement
//     (math.wrapping_add/sub) matching the runtime's uint64_t-based add/sub.
//     add/sub return the new value; and/or/xor/swap return the previous value;
//     compare_exchange returns { swapped, actual } where actual is `desired`
//     on success and the observed current value on failure.
//   - All memory orders 0..4 are validated and otherwise treated identically
//     (sequentially consistent), matching the runtime.  An invalid order is
//     reported before handle validation, matching the runtime's check order.
//     Argument validation order also mirrors the runtime: wait_group_add
//     validates delta before the handle; condvar_wait_timeout validates the
//     timeout before the handles.
//   - Semaphores and barriers are model-only conveniences: the stdlib
//     implements a counting semaphore in ioext over a sync atomic integer and
//     a barrier in threadx over a mutex + condvar; no `_runtime_sync_*`
//     primitive exists for either.  `semaphore_new` rejects negative initial
//     counts (ioext clamps them to 0).  `barrier_wait` returns an outcome
//     record: non-final arrivals record the arrival and return
//     `completed = false` (the runtime/stdlib barrier blocks); the
//     threshold-th arrival returns `leader = true`, `completed = true`, and
//     advances the generation.
//
// Stats counter meanings (Stage1XrtSyncStats):
//   live_objects / live_threads       currently used object / thread slots
//   object_slots / thread_slots       high-water slot list lengths
//   allocations / destroys            successful new / destroy calls
//   contentions                       lock/try_lock attempts that found the
//                                     object held (mutex and rwlock)
//   mutex_locks                       successful mutex acquisitions
//                                     (lock and try_lock)
//   mutex_try_locks / mutex_unlocks   try_lock calls / successful unlocks
//   rwlock_read_locks / write_locks   successful acquisitions (incl. try)
//   rwlock_read_unlocks / write_unlocks  successful unlocks
//   condvar_waits                     validated wait/wait_timeout calls
//   condvar_woken                     waits satisfied by a notification
//   condvar_timed_out                 wait_timeout calls returning false
//   condvar_would_block               condvar_wait calls returning would_block
//   condvar_notify_ones / notify_alls successful notify calls
//   atomic_ops                        successful atomic load/store/rmw/cex
//   fences                            successful fence calls
//   wait_group_adds / dones           successful add / done calls
//   wait_group_waits                  validated wait calls
//   wait_group_would_block            wait calls returning would_block
//   once_begins / once_finishes       validated once_begin / once_finish calls
//   semaphore_acquires                successful acquire/try_acquire/timeout
//   semaphore_releases                successful release calls
//   semaphore_would_block             acquire/try_acquire/timeout failures
//   barrier_waits / barrier_advances  barrier_wait calls / completions
//   thread_spawns                     successful spawn calls
//   thread_runs                       action executions (run or join auto-run)
//   thread_joins / thread_detaches    successful join / detach calls
//   thread_yields                     thread_yield calls
//   Per-object `op_count` counts validated operations on that object;
//   `contention_count` counts lock attempts that found it held.

module stage1_xrt_sync

import stage1_xrt
import math

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_SYNC_MAX_OBJECTS = 512
constant STAGE1_XRT_SYNC_MAX_THREADS = 256
constant STAGE1_XRT_SYNC_MAIN_THREAD_ID = 1
constant STAGE1_XRT_SYNC_FIRST_THREAD_ID = 2
constant STAGE1_XRT_SYNC_DEFAULT_PARALLELISM = 1
constant STAGE1_XRT_SYNC_MAX_PARALLELISM = 256
constant STAGE1_XRT_SYNC_ORDER_RELAXED = 0
constant STAGE1_XRT_SYNC_ORDER_CONSUME = 1
constant STAGE1_XRT_SYNC_ORDER_ACQUIRE = 1
constant STAGE1_XRT_SYNC_ORDER_RELEASE = 2
constant STAGE1_XRT_SYNC_ORDER_ACQUIRE_RELEASE = 3
constant STAGE1_XRT_SYNC_ORDER_SEQUENTIAL = 4
constant STAGE1_XRT_SYNC_ONCE_NOT_STARTED = 0
constant STAGE1_XRT_SYNC_ONCE_RUNNING = 1
constant STAGE1_XRT_SYNC_ONCE_FINISHED = 2
constant STAGE1_XRT_SYNC_INT64_MAX = 9223372036854775807
constant STAGE1_XRT_SYNC_INT64_MIN = -9223372036854775807 - 1

// ---------------------------------------------------------------- types

choice Stage1XrtSyncErrorKind {
    sync_invalid_input,
    sync_out_of_range,
    sync_would_block,
    sync_invalid_state,
}

record Stage1XrtSyncError {
    kind: Stage1XrtSyncErrorKind,
    status: integer,
    message: string,
}

choice Stage1XrtSyncKind {
    kind_mutex,
    kind_rwlock,
    kind_atomic_int,
    kind_atomic_bool,
    kind_wait_group,
    kind_once,
    kind_condvar,
    kind_semaphore,
    kind_barrier,
}

record Stage1XrtSyncReader {
    thread_id: integer,
    count: integer,
}

record Stage1XrtSyncObject {
    used: boolean,
    kind: Stage1XrtSyncKind,
    mutex_owner: integer,
    rw_writer: integer,
    rw_readers: [Stage1XrtSyncReader],
    int_value: integer,
    bool_value: boolean,
    cond_notify_pending: integer,
    cond_broadcast_pending: boolean,
    wg_count: integer,
    once_state: integer,
    once_owner: integer,
    sem_count: integer,
    barrier_threshold: integer,
    barrier_arrived: integer,
    barrier_generation: integer,
    op_count: integer,
    contention_count: integer,
}

choice Stage1XrtSyncThreadState {
    thread_ready,
    thread_running,
    thread_finished,
}

record Stage1XrtSyncThread {
    used: boolean,
    thread_id: integer,
    state: Stage1XrtSyncThreadState,
    detached: boolean,
    stack_size: integer,
    has_result: boolean,
    result: integer,
    action: function(Stage1XrtSyncState) -> integer,
}

record Stage1XrtSyncState {
    objects: [Stage1XrtSyncObject],
    threads: [Stage1XrtSyncThread],
    current_thread: integer,
    next_thread_id: integer,
    parallelism: integer,
    channel_notifications: integer,
    allocations: integer,
    destroys: integer,
    contentions: integer,
    mutex_locks: integer,
    mutex_try_locks: integer,
    mutex_unlocks: integer,
    rwlock_read_locks: integer,
    rwlock_write_locks: integer,
    rwlock_read_unlocks: integer,
    rwlock_write_unlocks: integer,
    condvar_waits: integer,
    condvar_woken: integer,
    condvar_timed_out: integer,
    condvar_would_block: integer,
    condvar_notify_ones: integer,
    condvar_notify_alls: integer,
    atomic_ops: integer,
    fences: integer,
    wait_group_adds: integer,
    wait_group_dones: integer,
    wait_group_waits: integer,
    wait_group_would_block: integer,
    once_begins: integer,
    once_finishes: integer,
    semaphore_acquires: integer,
    semaphore_releases: integer,
    semaphore_would_block: integer,
    barrier_waits: integer,
    barrier_advances: integer,
    thread_spawns: integer,
    thread_runs: integer,
    thread_joins: integer,
    thread_detaches: integer,
    thread_yields: integer,
}

record Stage1XrtSyncCompareExchange {
    swapped: boolean,
    actual: integer,
}

record Stage1XrtSyncBoolCompareExchange {
    swapped: boolean,
    actual: boolean,
}

record Stage1XrtSyncBarrierWait {
    leader: boolean,
    completed: boolean,
    generation: integer,
    arrived: integer,
}

record Stage1XrtSyncThreadInfo {
    handle: integer,
    thread_id: integer,
    state: Stage1XrtSyncThreadState,
    detached: boolean,
    stack_size: integer,
    has_result: boolean,
    result: integer,
}

record Stage1XrtSyncStats {
    live_objects: integer,
    object_slots: integer,
    live_threads: integer,
    thread_slots: integer,
    allocations: integer,
    destroys: integer,
    contentions: integer,
    mutex_locks: integer,
    mutex_try_locks: integer,
    mutex_unlocks: integer,
    rwlock_read_locks: integer,
    rwlock_write_locks: integer,
    rwlock_read_unlocks: integer,
    rwlock_write_unlocks: integer,
    condvar_waits: integer,
    condvar_woken: integer,
    condvar_timed_out: integer,
    condvar_would_block: integer,
    condvar_notify_ones: integer,
    condvar_notify_alls: integer,
    atomic_ops: integer,
    fences: integer,
    wait_group_adds: integer,
    wait_group_dones: integer,
    wait_group_waits: integer,
    wait_group_would_block: integer,
    once_begins: integer,
    once_finishes: integer,
    semaphore_acquires: integer,
    semaphore_releases: integer,
    semaphore_would_block: integer,
    barrier_waits: integer,
    barrier_advances: integer,
    thread_spawns: integer,
    thread_runs: integer,
    thread_joins: integer,
    thread_detaches: integer,
    thread_yields: integer,
}

// ---------------------------------------------------------------- error helpers

function stage1_xrt_sync_error_kind_status(kind: Stage1XrtSyncErrorKind) -> integer {
    when kind is {
        Stage1XrtSyncErrorKind.sync_invalid_input => { return 4 }
        Stage1XrtSyncErrorKind.sync_out_of_range => { return 6 }
        Stage1XrtSyncErrorKind.sync_would_block => { return 9 }
        Stage1XrtSyncErrorKind.sync_invalid_state => { return 11 }
    }
    return 11
}

function stage1_xrt_sync_error_kind_name(kind: Stage1XrtSyncErrorKind) -> string {
    when kind is {
        Stage1XrtSyncErrorKind.sync_invalid_input => { return "invalid_input" }
        Stage1XrtSyncErrorKind.sync_out_of_range => { return "out_of_range" }
        Stage1XrtSyncErrorKind.sync_would_block => { return "would_block" }
        Stage1XrtSyncErrorKind.sync_invalid_state => { return "invalid_state" }
    }
    return "unknown"
}

function stage1_xrt_sync_error_to_xrt(err: Stage1XrtSyncError) -> Stage1XrtError {
    return Stage1XrtError(message: err.message)
}

function stage1_xrt_sync_internal_error(kind: Stage1XrtSyncErrorKind, detail: string) -> Stage1XrtSyncError {
    return Stage1XrtSyncError(
        kind: kind,
        status: stage1_xrt_sync_error_kind_status(kind),
        message: "stage1_xrt_sync: " + detail)
}

function stage1_xrt_sync_internal_err_input(detail: string) -> Stage1XrtSyncError {
    return stage1_xrt_sync_internal_error(Stage1XrtSyncErrorKind.sync_invalid_input, detail)
}

function stage1_xrt_sync_internal_err_range(detail: string) -> Stage1XrtSyncError {
    return stage1_xrt_sync_internal_error(Stage1XrtSyncErrorKind.sync_out_of_range, detail)
}

function stage1_xrt_sync_internal_err_block(detail: string) -> Stage1XrtSyncError {
    return stage1_xrt_sync_internal_error(Stage1XrtSyncErrorKind.sync_would_block, detail)
}

function stage1_xrt_sync_internal_err_state(detail: string) -> Stage1XrtSyncError {
    return stage1_xrt_sync_internal_error(Stage1XrtSyncErrorKind.sync_invalid_state, detail)
}

function stage1_xrt_sync_internal_verify_fail(detail: string) -> Stage1XrtSyncError {
    return stage1_xrt_sync_internal_err_state("verify: " + detail)
}

// ---------------------------------------------------------------- kind helpers

function stage1_xrt_sync_object_kind_code(kind: Stage1XrtSyncKind) -> integer {
    when kind is {
        Stage1XrtSyncKind.kind_mutex => { return 1 }
        Stage1XrtSyncKind.kind_rwlock => { return 2 }
        Stage1XrtSyncKind.kind_atomic_int => { return 3 }
        Stage1XrtSyncKind.kind_atomic_bool => { return 4 }
        Stage1XrtSyncKind.kind_wait_group => { return 5 }
        Stage1XrtSyncKind.kind_once => { return 6 }
        Stage1XrtSyncKind.kind_condvar => { return 7 }
        Stage1XrtSyncKind.kind_semaphore => { return 8 }
        Stage1XrtSyncKind.kind_barrier => { return 9 }
    }
    return 0
}

function stage1_xrt_sync_object_kind_name(kind: Stage1XrtSyncKind) -> string {
    when kind is {
        Stage1XrtSyncKind.kind_mutex => { return "mutex" }
        Stage1XrtSyncKind.kind_rwlock => { return "rwlock" }
        Stage1XrtSyncKind.kind_atomic_int => { return "atomic_integer" }
        Stage1XrtSyncKind.kind_atomic_bool => { return "atomic_boolean" }
        Stage1XrtSyncKind.kind_wait_group => { return "wait_group" }
        Stage1XrtSyncKind.kind_once => { return "once" }
        Stage1XrtSyncKind.kind_condvar => { return "condvar" }
        Stage1XrtSyncKind.kind_semaphore => { return "semaphore" }
        Stage1XrtSyncKind.kind_barrier => { return "barrier" }
    }
    return "unknown"
}

function stage1_xrt_sync_internal_kind_equal(a: Stage1XrtSyncKind, b: Stage1XrtSyncKind) -> boolean {
    return stage1_xrt_sync_object_kind_code(a) == stage1_xrt_sync_object_kind_code(b)
}

function stage1_xrt_sync_thread_state_name(state: Stage1XrtSyncThreadState) -> string {
    when state is {
        Stage1XrtSyncThreadState.thread_ready => { return "ready" }
        Stage1XrtSyncThreadState.thread_running => { return "running" }
        Stage1XrtSyncThreadState.thread_finished => { return "finished" }
    }
    return "unknown"
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_sync_internal_sat_inc(value: integer) -> integer {
    if value >= STAGE1_XRT_SYNC_INT64_MAX then {
        return STAGE1_XRT_SYNC_INT64_MAX
    }
    return value + 1
}

function stage1_xrt_sync_internal_order_valid(order: integer) -> boolean {
    return order >= 0 and order <= 4
}

function stage1_xrt_sync_internal_bad_order() -> Stage1XrtSyncError {
    return stage1_xrt_sync_internal_err_input("sync: memory order must be an integer from 0 to 4")
}

function stage1_xrt_sync_internal_empty_object() -> Stage1XrtSyncObject {
    let mutable readers: [Stage1XrtSyncReader] = []
    return Stage1XrtSyncObject(
        used: false,
        kind: Stage1XrtSyncKind.kind_mutex,
        mutex_owner: 0,
        rw_writer: 0,
        rw_readers: readers,
        int_value: 0,
        bool_value: false,
        cond_notify_pending: 0,
        cond_broadcast_pending: false,
        wg_count: 0,
        once_state: 0,
        once_owner: 0,
        sem_count: 0,
        barrier_threshold: 0,
        barrier_arrived: 0,
        barrier_generation: 0,
        op_count: 0,
        contention_count: 0)
}

function stage1_xrt_sync_internal_new_object(kind: Stage1XrtSyncKind) -> Stage1XrtSyncObject {
    let mutable obj = stage1_xrt_sync_internal_empty_object()
    obj.used = true
    obj.kind = kind
    return obj
}

function stage1_xrt_sync_internal_empty_thread() -> Stage1XrtSyncThread {
    return Stage1XrtSyncThread(
        used: false,
        thread_id: 0,
        state: Stage1XrtSyncThreadState.thread_finished,
        detached: false,
        stack_size: 0,
        has_result: false,
        result: 0,
        action: function(state: Stage1XrtSyncState) -> integer { return 0 })
}

function stage1_xrt_sync_internal_make_thread(thread_id: integer, action: function(Stage1XrtSyncState) -> integer, stack_size: integer) -> Stage1XrtSyncThread {
    return Stage1XrtSyncThread(
        used: true,
        thread_id: thread_id,
        state: Stage1XrtSyncThreadState.thread_ready,
        detached: false,
        stack_size: stack_size,
        has_result: false,
        result: 0,
        action: action)
}

function stage1_xrt_sync_internal_object_index(state: Stage1XrtSyncState, handle: integer) -> integer {
    if handle < 1 or handle > STAGE1_XRT_SYNC_MAX_OBJECTS then {
        return -1
    }
    let index = handle - 1
    if index >= state.objects.length() then {
        return -1
    }
    if not state.objects[index].used then {
        return -1
    }
    return index
}

function stage1_xrt_sync_internal_require_object(state: Stage1XrtSyncState, handle: integer, expected: Stage1XrtSyncKind, op: string, what: string) -> Result<integer, Stage1XrtSyncError> {
    let index = stage1_xrt_sync_internal_object_index(state, handle)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state(op + ": invalid " + what + " handle"))
    }
    if not stage1_xrt_sync_internal_kind_equal(state.objects[index].kind, expected) then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state(op + ": invalid " + what + " handle"))
    }
    return Result.ok(value: index)
}

function stage1_xrt_sync_internal_require_atomic(state: Stage1XrtSyncState, handle: integer, expected: Stage1XrtSyncKind, op: string) -> Result<integer, Stage1XrtSyncError> {
    let index = stage1_xrt_sync_internal_object_index(state, handle)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state(op + ": invalid atomic handle"))
    }
    if not stage1_xrt_sync_internal_kind_equal(state.objects[index].kind, expected) then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state(op + ": invalid atomic handle"))
    }
    return Result.ok(value: index)
}

function stage1_xrt_sync_internal_alloc_object(mutable state: Stage1XrtSyncState, kind: Stage1XrtSyncKind, op: string) -> Result<integer, Stage1XrtSyncError> {
    let count = state.objects.length()
    let mutable index = 0
    while index < count {
        if not state.objects[index].used then {
            state.objects[index] = stage1_xrt_sync_internal_new_object(kind)
            state.allocations = stage1_xrt_sync_internal_sat_inc(state.allocations)
            return Result.ok(value: index + 1)
        }
        index += 1
    }
    if count >= STAGE1_XRT_SYNC_MAX_OBJECTS then {
        return Result.error(problem: stage1_xrt_sync_internal_err_range(op + ": too many synchronization objects"))
    }
    state.objects.push(stage1_xrt_sync_internal_new_object(kind))
    state.allocations = stage1_xrt_sync_internal_sat_inc(state.allocations)
    return Result.ok(value: count + 1)
}

function stage1_xrt_sync_internal_thread_index(state: Stage1XrtSyncState, handle: integer) -> integer {
    if handle < 1 or handle > STAGE1_XRT_SYNC_MAX_THREADS then {
        return -1
    }
    let index = handle - 1
    if index >= state.threads.length() then {
        return -1
    }
    if not state.threads[index].used then {
        return -1
    }
    return index
}

function stage1_xrt_sync_internal_alloc_thread(mutable state: Stage1XrtSyncState, action: function(Stage1XrtSyncState) -> integer, stack_size: integer) -> Result<integer, Stage1XrtSyncError> {
    if state.next_thread_id >= STAGE1_XRT_SYNC_INT64_MAX then {
        return Result.error(problem: stage1_xrt_sync_internal_err_range("thread.spawn: thread id space exhausted"))
    }
    let count = state.threads.length()
    let mutable index = 0
    while index < count {
        if not state.threads[index].used then {
            state.threads[index] = stage1_xrt_sync_internal_make_thread(state.next_thread_id, action, stack_size)
            state.next_thread_id = state.next_thread_id + 1
            state.thread_spawns = stage1_xrt_sync_internal_sat_inc(state.thread_spawns)
            return Result.ok(value: index + 1)
        }
        index += 1
    }
    if count >= STAGE1_XRT_SYNC_MAX_THREADS then {
        return Result.error(problem: stage1_xrt_sync_internal_err_range("thread.spawn: too many thread handles"))
    }
    state.threads.push(stage1_xrt_sync_internal_make_thread(state.next_thread_id, action, stack_size))
    state.next_thread_id = state.next_thread_id + 1
    state.thread_spawns = stage1_xrt_sync_internal_sat_inc(state.thread_spawns)
    return Result.ok(value: count + 1)
}

function stage1_xrt_sync_internal_reader_index(obj: Stage1XrtSyncObject, thread_id: integer) -> integer {
    let mutable index = 0
    while index < obj.rw_readers.length() {
        if obj.rw_readers[index].thread_id == thread_id then {
            return index
        }
        index += 1
    }
    return -1
}

function stage1_xrt_sync_internal_reader_total(obj: Stage1XrtSyncObject) -> integer {
    let mutable total = 0
    let mutable index = 0
    while index < obj.rw_readers.length() {
        total = total + obj.rw_readers[index].count
        index += 1
    }
    return total
}

function stage1_xrt_sync_internal_add_reader(mutable obj: Stage1XrtSyncObject, thread_id: integer) {
    let mutable readers = obj.rw_readers
    let index = stage1_xrt_sync_internal_reader_index(obj, thread_id)
    if index >= 0 then {
        let mutable entry = readers[index]
        entry.count = entry.count + 1
        readers[index] = entry
    } else {
        readers.push(Stage1XrtSyncReader(thread_id: thread_id, count: 1))
    }
    obj.rw_readers = readers
}

function stage1_xrt_sync_internal_remove_reader_at(mutable readers: [Stage1XrtSyncReader], index: integer) {
    let mutable cursor = index
    while cursor + 1 < readers.length() {
        readers[cursor] = readers[cursor + 1]
        cursor += 1
    }
    readers.pop()
}

function stage1_xrt_sync_internal_thread_id_live(state: Stage1XrtSyncState, thread_id: integer) -> boolean {
    if thread_id == STAGE1_XRT_SYNC_MAIN_THREAD_ID then {
        return true
    }
    let mutable index = 0
    while index < state.threads.length() {
        let th = state.threads[index]
        if th.used and th.thread_id == thread_id then {
            when th.state is {
                Stage1XrtSyncThreadState.thread_finished => { return false }
                Stage1XrtSyncThreadState.thread_ready => { return true }
                Stage1XrtSyncThreadState.thread_running => { return true }
            }
        }
        index += 1
    }
    return false
}

// ---------------------------------------------------------------- state lifecycle

function stage1_xrt_sync_state_new() -> Stage1XrtSyncState {
    let mutable objects: [Stage1XrtSyncObject] = []
    let mutable threads: [Stage1XrtSyncThread] = []
    return Stage1XrtSyncState(
        objects: objects,
        threads: threads,
        current_thread: STAGE1_XRT_SYNC_MAIN_THREAD_ID,
        next_thread_id: STAGE1_XRT_SYNC_FIRST_THREAD_ID,
        parallelism: STAGE1_XRT_SYNC_DEFAULT_PARALLELISM,
        channel_notifications: 0,
        allocations: 0,
        destroys: 0,
        contentions: 0,
        mutex_locks: 0,
        mutex_try_locks: 0,
        mutex_unlocks: 0,
        rwlock_read_locks: 0,
        rwlock_write_locks: 0,
        rwlock_read_unlocks: 0,
        rwlock_write_unlocks: 0,
        condvar_waits: 0,
        condvar_woken: 0,
        condvar_timed_out: 0,
        condvar_would_block: 0,
        condvar_notify_ones: 0,
        condvar_notify_alls: 0,
        atomic_ops: 0,
        fences: 0,
        wait_group_adds: 0,
        wait_group_dones: 0,
        wait_group_waits: 0,
        wait_group_would_block: 0,
        once_begins: 0,
        once_finishes: 0,
        semaphore_acquires: 0,
        semaphore_releases: 0,
        semaphore_would_block: 0,
        barrier_waits: 0,
        barrier_advances: 0,
        thread_spawns: 0,
        thread_runs: 0,
        thread_joins: 0,
        thread_detaches: 0,
        thread_yields: 0)
}

function stage1_xrt_sync_state_new_with_parallelism(parallelism: integer) -> Result<Stage1XrtSyncState, Stage1XrtSyncError> {
    if parallelism < 1 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_input("state.new: parallelism must be at least 1"))
    }
    if parallelism > STAGE1_XRT_SYNC_MAX_PARALLELISM then {
        return Result.error(problem: stage1_xrt_sync_internal_err_range(
            "state.new: parallelism exceeds model limit " + string(STAGE1_XRT_SYNC_MAX_PARALLELISM)))
    }
    let mutable state = stage1_xrt_sync_state_new()
    state.parallelism = parallelism
    return Result.ok(value: state)
}

// ---------------------------------------------------------------- object observers

function stage1_xrt_sync_object_count(state: Stage1XrtSyncState) -> integer {
    let mutable count = 0
    let mutable index = 0
    while index < state.objects.length() {
        if state.objects[index].used then {
            count += 1
        }
        index += 1
    }
    return count
}

function stage1_xrt_sync_object_slot_count(state: Stage1XrtSyncState) -> integer {
    return state.objects.length()
}

function stage1_xrt_sync_object_handle_valid(state: Stage1XrtSyncState, handle: integer) -> boolean {
    return stage1_xrt_sync_internal_object_index(state, handle) >= 0
}

function stage1_xrt_sync_object_kind(state: Stage1XrtSyncState, handle: integer) -> Result<Stage1XrtSyncKind, Stage1XrtSyncError> {
    let index = stage1_xrt_sync_internal_object_index(state, handle)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("object.kind: invalid handle"))
    }
    return Result.ok(value: state.objects[index].kind)
}

function stage1_xrt_sync_destroy(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    let index = stage1_xrt_sync_internal_object_index(state, handle)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.destroy: invalid handle"))
    }
    let obj = state.objects[index]
    when obj.kind is {
        Stage1XrtSyncKind.kind_mutex => {
            if obj.mutex_owner != 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.destroy: mutex is locked"))
            }
        }
        Stage1XrtSyncKind.kind_rwlock => {
            if obj.rw_writer != 0 or stage1_xrt_sync_internal_reader_total(obj) > 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.destroy: rwlock is locked"))
            }
        }
        Stage1XrtSyncKind.kind_wait_group => {
            if obj.wg_count != 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.destroy: wait_group count is not zero"))
            }
        }
        Stage1XrtSyncKind.kind_once => {
            if obj.once_state == STAGE1_XRT_SYNC_ONCE_RUNNING then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.destroy: once initializer is running"))
            }
        }
        Stage1XrtSyncKind.kind_barrier => {
            if obj.barrier_arrived > 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.destroy: barrier has parked arrivals"))
            }
        }
        Stage1XrtSyncKind.kind_atomic_int => { }
        Stage1XrtSyncKind.kind_atomic_bool => { }
        Stage1XrtSyncKind.kind_condvar => { }
        Stage1XrtSyncKind.kind_semaphore => { }
    }
    state.objects[index] = stage1_xrt_sync_internal_empty_object()
    state.destroys = stage1_xrt_sync_internal_sat_inc(state.destroys)
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- mutex

function stage1_xrt_sync_mutex_new(mutable state: Stage1XrtSyncState) -> Result<integer, Stage1XrtSyncError> {
    return stage1_xrt_sync_internal_alloc_object(state, Stage1XrtSyncKind.kind_mutex, "sync.mutex")
}

function stage1_xrt_sync_mutex_lock(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_mutex, "sync.mutex.lock", "mutex") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.mutex_owner == 0 then {
                obj.mutex_owner = state.current_thread
                state.mutex_locks = stage1_xrt_sync_internal_sat_inc(state.mutex_locks)
                return Result.ok(value: ())
            }
            obj.contention_count = stage1_xrt_sync_internal_sat_inc(obj.contention_count)
            state.contentions = stage1_xrt_sync_internal_sat_inc(state.contentions)
            if obj.mutex_owner == state.current_thread then {
                return Result.error(problem: stage1_xrt_sync_internal_err_block(
                    "sync.mutex.lock: would block (already held by the current thread)"))
            }
            return Result.error(problem: stage1_xrt_sync_internal_err_block(
                "sync.mutex.lock: would block (held by thread " + string(obj.mutex_owner) + ")"))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.mutex.lock: invalid mutex handle"))
}

function stage1_xrt_sync_mutex_try_lock(mutable state: Stage1XrtSyncState, handle: integer) -> Result<boolean, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_mutex, "sync.mutex.try_lock", "mutex") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            state.mutex_try_locks = stage1_xrt_sync_internal_sat_inc(state.mutex_try_locks)
            if obj.mutex_owner == 0 then {
                obj.mutex_owner = state.current_thread
                state.mutex_locks = stage1_xrt_sync_internal_sat_inc(state.mutex_locks)
                return Result.ok(value: true)
            }
            obj.contention_count = stage1_xrt_sync_internal_sat_inc(obj.contention_count)
            state.contentions = stage1_xrt_sync_internal_sat_inc(state.contentions)
            return Result.ok(value: false)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.mutex.try_lock: invalid mutex handle"))
}

function stage1_xrt_sync_mutex_unlock(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_mutex, "sync.mutex.unlock", "mutex") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.mutex_owner == 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.mutex.unlock: mutex is not locked"))
            }
            if obj.mutex_owner != state.current_thread then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state(
                    "sync.mutex.unlock: mutex is held by thread " + string(obj.mutex_owner)))
            }
            obj.mutex_owner = 0
            state.mutex_unlocks = stage1_xrt_sync_internal_sat_inc(state.mutex_unlocks)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.mutex.unlock: invalid mutex handle"))
}

function stage1_xrt_sync_mutex_owner(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_mutex, "sync.mutex.owner", "mutex") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].mutex_owner) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.mutex.owner: invalid mutex handle"))
}

function stage1_xrt_sync_mutex_is_locked(state: Stage1XrtSyncState, handle: integer) -> Result<boolean, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_mutex, "sync.mutex.is_locked", "mutex") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].mutex_owner != 0) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.mutex.is_locked: invalid mutex handle"))
}

// ---------------------------------------------------------------- rwlock

function stage1_xrt_sync_rwlock_new(mutable state: Stage1XrtSyncState) -> Result<integer, Stage1XrtSyncError> {
    return stage1_xrt_sync_internal_alloc_object(state, Stage1XrtSyncKind.kind_rwlock, "sync.rwlock")
}

function stage1_xrt_sync_rwlock_read_lock(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_rwlock, "sync.rwlock.read_lock", "rwlock") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.rw_writer != 0 then {
                obj.contention_count = stage1_xrt_sync_internal_sat_inc(obj.contention_count)
                state.contentions = stage1_xrt_sync_internal_sat_inc(state.contentions)
                if obj.rw_writer == state.current_thread then {
                    return Result.error(problem: stage1_xrt_sync_internal_err_block(
                        "sync.rwlock.read_lock: would block (already write-locked by the current thread)"))
                }
                return Result.error(problem: stage1_xrt_sync_internal_err_block(
                    "sync.rwlock.read_lock: would block (write-locked by thread " + string(obj.rw_writer) + ")"))
            }
            stage1_xrt_sync_internal_add_reader(obj, state.current_thread)
            state.rwlock_read_locks = stage1_xrt_sync_internal_sat_inc(state.rwlock_read_locks)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.rwlock.read_lock: invalid rwlock handle"))
}

function stage1_xrt_sync_rwlock_write_lock(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_rwlock, "sync.rwlock.write_lock", "rwlock") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.rw_writer != 0 then {
                obj.contention_count = stage1_xrt_sync_internal_sat_inc(obj.contention_count)
                state.contentions = stage1_xrt_sync_internal_sat_inc(state.contentions)
                if obj.rw_writer == state.current_thread then {
                    return Result.error(problem: stage1_xrt_sync_internal_err_block(
                        "sync.rwlock.write_lock: would block (already write-locked by the current thread)"))
                }
                return Result.error(problem: stage1_xrt_sync_internal_err_block(
                    "sync.rwlock.write_lock: would block (write-locked by thread " + string(obj.rw_writer) + ")"))
            }
            let total = stage1_xrt_sync_internal_reader_total(obj)
            if total > 0 then {
                obj.contention_count = stage1_xrt_sync_internal_sat_inc(obj.contention_count)
                state.contentions = stage1_xrt_sync_internal_sat_inc(state.contentions)
                return Result.error(problem: stage1_xrt_sync_internal_err_block(
                    "sync.rwlock.write_lock: would block (read-locked by " + string(total) + " reader(s))"))
            }
            obj.rw_writer = state.current_thread
            state.rwlock_write_locks = stage1_xrt_sync_internal_sat_inc(state.rwlock_write_locks)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.rwlock.write_lock: invalid rwlock handle"))
}

function stage1_xrt_sync_rwlock_try_read_lock(mutable state: Stage1XrtSyncState, handle: integer) -> Result<boolean, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_rwlock, "sync.rwlock.try_read_lock", "rwlock") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.rw_writer != 0 then {
                obj.contention_count = stage1_xrt_sync_internal_sat_inc(obj.contention_count)
                state.contentions = stage1_xrt_sync_internal_sat_inc(state.contentions)
                return Result.ok(value: false)
            }
            stage1_xrt_sync_internal_add_reader(obj, state.current_thread)
            state.rwlock_read_locks = stage1_xrt_sync_internal_sat_inc(state.rwlock_read_locks)
            return Result.ok(value: true)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.rwlock.try_read_lock: invalid rwlock handle"))
}

function stage1_xrt_sync_rwlock_try_write_lock(mutable state: Stage1XrtSyncState, handle: integer) -> Result<boolean, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_rwlock, "sync.rwlock.try_write_lock", "rwlock") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.rw_writer != 0 or stage1_xrt_sync_internal_reader_total(obj) > 0 then {
                obj.contention_count = stage1_xrt_sync_internal_sat_inc(obj.contention_count)
                state.contentions = stage1_xrt_sync_internal_sat_inc(state.contentions)
                return Result.ok(value: false)
            }
            obj.rw_writer = state.current_thread
            state.rwlock_write_locks = stage1_xrt_sync_internal_sat_inc(state.rwlock_write_locks)
            return Result.ok(value: true)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.rwlock.try_write_lock: invalid rwlock handle"))
}

function stage1_xrt_sync_rwlock_read_unlock(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_rwlock, "sync.rwlock.read_unlock", "rwlock") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            let mutable readers = obj.rw_readers
            let reader_index = stage1_xrt_sync_internal_reader_index(obj, state.current_thread)
            if reader_index < 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state(
                    "sync.rwlock.read_unlock: current thread does not hold a read lock"))
            }
            let mutable entry = readers[reader_index]
            entry.count = entry.count - 1
            if entry.count == 0 then {
                stage1_xrt_sync_internal_remove_reader_at(readers, reader_index)
            } else {
                readers[reader_index] = entry
            }
            obj.rw_readers = readers
            state.rwlock_read_unlocks = stage1_xrt_sync_internal_sat_inc(state.rwlock_read_unlocks)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.rwlock.read_unlock: invalid rwlock handle"))
}

function stage1_xrt_sync_rwlock_write_unlock(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_rwlock, "sync.rwlock.write_unlock", "rwlock") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.rw_writer == 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.rwlock.write_unlock: rwlock is not write-locked"))
            }
            if obj.rw_writer != state.current_thread then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state(
                    "sync.rwlock.write_unlock: rwlock is write-locked by thread " + string(obj.rw_writer)))
            }
            obj.rw_writer = 0
            state.rwlock_write_unlocks = stage1_xrt_sync_internal_sat_inc(state.rwlock_write_unlocks)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.rwlock.write_unlock: invalid rwlock handle"))
}

function stage1_xrt_sync_rwlock_reader_count(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_rwlock, "sync.rwlock.reader_count", "rwlock") is {
        Result.ok(value: index) => {
            return Result.ok(value: stage1_xrt_sync_internal_reader_total(state.objects[index]))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.rwlock.reader_count: invalid rwlock handle"))
}

function stage1_xrt_sync_rwlock_writer(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_rwlock, "sync.rwlock.writer", "rwlock") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].rw_writer) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.rwlock.writer: invalid rwlock handle"))
}

// ---------------------------------------------------------------- condvar

function stage1_xrt_sync_condvar_new(mutable state: Stage1XrtSyncState) -> Result<integer, Stage1XrtSyncError> {
    return stage1_xrt_sync_internal_alloc_object(state, Stage1XrtSyncKind.kind_condvar, "sync.condvar")
}

function stage1_xrt_sync_internal_condvar_consume(mutable obj: Stage1XrtSyncObject) -> boolean {
    if obj.cond_broadcast_pending then {
        obj.cond_broadcast_pending = false
        return true
    }
    if obj.cond_notify_pending > 0 then {
        obj.cond_notify_pending = obj.cond_notify_pending - 1
        return true
    }
    return false
}

function stage1_xrt_sync_condvar_wait(mutable state: Stage1XrtSyncState, cond_handle: integer, mutex_handle: integer) -> Result<unit, Stage1XrtSyncError> {
    let cond_index = stage1_xrt_sync_internal_object_index(state, cond_handle)
    if cond_index < 0 or not stage1_xrt_sync_internal_kind_equal(state.objects[cond_index].kind, Stage1XrtSyncKind.kind_condvar) then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.condvar.wait: invalid condition variable handle"))
    }
    let mutex_index = stage1_xrt_sync_internal_object_index(state, mutex_handle)
    if mutex_index < 0 or not stage1_xrt_sync_internal_kind_equal(state.objects[mutex_index].kind, Stage1XrtSyncKind.kind_mutex) then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.condvar.wait: invalid mutex handle"))
    }
    let mutable cond_obj = state.objects[cond_index]
    let mutex_obj = state.objects[mutex_index]
    cond_obj.op_count = stage1_xrt_sync_internal_sat_inc(cond_obj.op_count)
    if mutex_obj.mutex_owner == 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state(
            "sync.condvar.wait: mutex is not held by the current thread"))
    }
    if mutex_obj.mutex_owner != state.current_thread then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state(
            "sync.condvar.wait: mutex is held by thread " + string(mutex_obj.mutex_owner) + ", not the current thread"))
    }
    state.condvar_waits = stage1_xrt_sync_internal_sat_inc(state.condvar_waits)
    if stage1_xrt_sync_internal_condvar_consume(cond_obj) then {
        state.condvar_woken = stage1_xrt_sync_internal_sat_inc(state.condvar_woken)
        return Result.ok(value: ())
    }
    state.condvar_would_block = stage1_xrt_sync_internal_sat_inc(state.condvar_would_block)
    return Result.error(problem: stage1_xrt_sync_internal_err_block(
        "sync.condvar.wait: would block (no notification pending)"))
}

function stage1_xrt_sync_condvar_wait_timeout(mutable state: Stage1XrtSyncState, cond_handle: integer, mutex_handle: integer, timeout_ns: integer) -> Result<boolean, Stage1XrtSyncError> {
    if timeout_ns < 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_input(
            "sync.condvar.wait_timeout: timeout must not be negative"))
    }
    let cond_index = stage1_xrt_sync_internal_object_index(state, cond_handle)
    if cond_index < 0 or not stage1_xrt_sync_internal_kind_equal(state.objects[cond_index].kind, Stage1XrtSyncKind.kind_condvar) then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state(
            "sync.condvar.wait_timeout: invalid condition variable handle"))
    }
    let mutex_index = stage1_xrt_sync_internal_object_index(state, mutex_handle)
    if mutex_index < 0 or not stage1_xrt_sync_internal_kind_equal(state.objects[mutex_index].kind, Stage1XrtSyncKind.kind_mutex) then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state(
            "sync.condvar.wait_timeout: invalid mutex handle"))
    }
    let mutable cond_obj = state.objects[cond_index]
    let mutex_obj = state.objects[mutex_index]
    cond_obj.op_count = stage1_xrt_sync_internal_sat_inc(cond_obj.op_count)
    if mutex_obj.mutex_owner == 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state(
            "sync.condvar.wait_timeout: mutex is not held by the current thread"))
    }
    if mutex_obj.mutex_owner != state.current_thread then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state(
            "sync.condvar.wait_timeout: mutex is held by thread " + string(mutex_obj.mutex_owner) + ", not the current thread"))
    }
    state.condvar_waits = stage1_xrt_sync_internal_sat_inc(state.condvar_waits)
    if stage1_xrt_sync_internal_condvar_consume(cond_obj) then {
        state.condvar_woken = stage1_xrt_sync_internal_sat_inc(state.condvar_woken)
        return Result.ok(value: true)
    }
    state.condvar_timed_out = stage1_xrt_sync_internal_sat_inc(state.condvar_timed_out)
    return Result.ok(value: false)
}

function stage1_xrt_sync_condvar_notify_one(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_condvar, "sync.condvar.notify_one", "condition variable") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            obj.cond_notify_pending = stage1_xrt_sync_internal_sat_inc(obj.cond_notify_pending)
            state.condvar_notify_ones = stage1_xrt_sync_internal_sat_inc(state.condvar_notify_ones)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.condvar.notify_one: invalid condition variable handle"))
}

function stage1_xrt_sync_condvar_notify_all(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_condvar, "sync.condvar.notify_all", "condition variable") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            obj.cond_broadcast_pending = true
            state.condvar_notify_alls = stage1_xrt_sync_internal_sat_inc(state.condvar_notify_alls)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.condvar.notify_all: invalid condition variable handle"))
}

function stage1_xrt_sync_condvar_notify_pending(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_condvar, "sync.condvar.notify_pending", "condition variable") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].cond_notify_pending) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.condvar.notify_pending: invalid condition variable handle"))
}

function stage1_xrt_sync_condvar_broadcast_pending(state: Stage1XrtSyncState, handle: integer) -> Result<boolean, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_condvar, "sync.condvar.broadcast_pending", "condition variable") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].cond_broadcast_pending) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.condvar.broadcast_pending: invalid condition variable handle"))
}

function stage1_xrt_sync_condvar_has_pending(state: Stage1XrtSyncState, handle: integer) -> Result<boolean, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_condvar, "sync.condvar.has_pending", "condition variable") is {
        Result.ok(value: index) => {
            let obj = state.objects[index]
            return Result.ok(value: obj.cond_broadcast_pending or obj.cond_notify_pending > 0)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.condvar.has_pending: invalid condition variable handle"))
}

// ---------------------------------------------------------------- wait group

function stage1_xrt_sync_wait_group_new(mutable state: Stage1XrtSyncState) -> Result<integer, Stage1XrtSyncError> {
    return stage1_xrt_sync_internal_alloc_object(state, Stage1XrtSyncKind.kind_wait_group, "sync.wait_group")
}

function stage1_xrt_sync_wait_group_add(mutable state: Stage1XrtSyncState, handle: integer, delta: integer) -> Result<unit, Stage1XrtSyncError> {
    if delta <= 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_input("sync.wait_group.add: delta must be positive"))
    }
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_wait_group, "sync.wait_group.add", "wait group") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.wg_count > STAGE1_XRT_SYNC_INT64_MAX - delta then {
                return Result.error(problem: stage1_xrt_sync_internal_err_range("sync.wait_group.add: count overflow"))
            }
            obj.wg_count = obj.wg_count + delta
            state.wait_group_adds = stage1_xrt_sync_internal_sat_inc(state.wait_group_adds)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.wait_group.add: invalid wait group handle"))
}

function stage1_xrt_sync_wait_group_done(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_wait_group, "sync.wait_group.done", "wait group") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.wg_count <= 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.wait_group.done: counter is already zero"))
            }
            obj.wg_count = obj.wg_count - 1
            state.wait_group_dones = stage1_xrt_sync_internal_sat_inc(state.wait_group_dones)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.wait_group.done: invalid wait group handle"))
}

function stage1_xrt_sync_wait_group_wait(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_wait_group, "sync.wait_group.wait", "wait group") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            state.wait_group_waits = stage1_xrt_sync_internal_sat_inc(state.wait_group_waits)
            if obj.wg_count == 0 then {
                return Result.ok(value: ())
            }
            state.wait_group_would_block = stage1_xrt_sync_internal_sat_inc(state.wait_group_would_block)
            return Result.error(problem: stage1_xrt_sync_internal_err_block(
                "sync.wait_group.wait: would block (count " + string(obj.wg_count) + ")"))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.wait_group.wait: invalid wait group handle"))
}

function stage1_xrt_sync_wait_group_try_wait(state: Stage1XrtSyncState, handle: integer) -> Result<boolean, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_wait_group, "sync.wait_group.try_wait", "wait group") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].wg_count == 0) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.wait_group.try_wait: invalid wait group handle"))
}

function stage1_xrt_sync_wait_group_count(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_wait_group, "sync.wait_group.count", "wait group") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].wg_count) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.wait_group.count: invalid wait group handle"))
}

// ---------------------------------------------------------------- once

function stage1_xrt_sync_once_new(mutable state: Stage1XrtSyncState) -> Result<integer, Stage1XrtSyncError> {
    return stage1_xrt_sync_internal_alloc_object(state, Stage1XrtSyncKind.kind_once, "sync.once")
}

function stage1_xrt_sync_once_begin(mutable state: Stage1XrtSyncState, handle: integer) -> Result<boolean, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_once, "sync.once.begin", "once") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            state.once_begins = stage1_xrt_sync_internal_sat_inc(state.once_begins)
            if obj.once_state == STAGE1_XRT_SYNC_ONCE_NOT_STARTED then {
                obj.once_state = STAGE1_XRT_SYNC_ONCE_RUNNING
                obj.once_owner = state.current_thread
                return Result.ok(value: true)
            }
            if obj.once_state == STAGE1_XRT_SYNC_ONCE_RUNNING then {
                if obj.once_owner == state.current_thread then {
                    return Result.error(problem: stage1_xrt_sync_internal_err_block(
                        "sync.once.begin: would block (initializer is already running on the current thread)"))
                }
                return Result.error(problem: stage1_xrt_sync_internal_err_block(
                    "sync.once.begin: would block (initializer is running on thread " + string(obj.once_owner) + ")"))
            }
            return Result.ok(value: false)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.once.begin: invalid once handle"))
}

function stage1_xrt_sync_once_finish(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_once, "sync.once.finish", "once") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            obj.once_state = STAGE1_XRT_SYNC_ONCE_FINISHED
            obj.once_owner = 0
            state.once_finishes = stage1_xrt_sync_internal_sat_inc(state.once_finishes)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.once.finish: invalid once handle"))
}

function stage1_xrt_sync_once_state(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_once, "sync.once.state", "once") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].once_state) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.once.state: invalid once handle"))
}

function stage1_xrt_sync_once_owner(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_once, "sync.once.owner", "once") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].once_owner) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.once.owner: invalid once handle"))
}

function stage1_xrt_sync_once_is_done(state: Stage1XrtSyncState, handle: integer) -> Result<boolean, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_once, "sync.once.is_done", "once") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].once_state == STAGE1_XRT_SYNC_ONCE_FINISHED) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.once.is_done: invalid once handle"))
}

// ---------------------------------------------------------------- atomics

function stage1_xrt_sync_atomic_int_new(mutable state: Stage1XrtSyncState, initial: integer = 0) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_alloc_object(state, Stage1XrtSyncKind.kind_atomic_int, "sync.atomic_integer") is {
        Result.ok(value: handle) => {
            let mutable obj = state.objects[handle - 1]
            obj.int_value = initial
            return Result.ok(value: handle)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_range("sync.atomic_integer: too many synchronization objects"))
}

function stage1_xrt_sync_atomic_bool_new(mutable state: Stage1XrtSyncState, initial: boolean = false) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_alloc_object(state, Stage1XrtSyncKind.kind_atomic_bool, "sync.atomic_boolean") is {
        Result.ok(value: handle) => {
            let mutable obj = state.objects[handle - 1]
            obj.bool_value = initial
            return Result.ok(value: handle)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_range("sync.atomic_boolean: too many synchronization objects"))
}

function stage1_xrt_sync_atomic_int_load(mutable state: Stage1XrtSyncState, handle: integer, order: integer = 4) -> Result<integer, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_int, "sync.atomic_integer.load") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: obj.int_value)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_integer.load: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_int_store(mutable state: Stage1XrtSyncState, handle: integer, value: integer, order: integer = 4) -> Result<unit, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_int, "sync.atomic_integer.store") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            obj.int_value = value
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_integer.store: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_int_add(mutable state: Stage1XrtSyncState, handle: integer, delta: integer, order: integer = 4) -> Result<integer, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_int, "sync.atomic_integer.add") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            let updated = math.wrapping_add(obj.int_value, delta)
            obj.int_value = updated
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: updated)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_integer.add: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_int_sub(mutable state: Stage1XrtSyncState, handle: integer, delta: integer, order: integer = 4) -> Result<integer, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_int, "sync.atomic_integer.sub") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            let updated = math.wrapping_sub(obj.int_value, delta)
            obj.int_value = updated
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: updated)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_integer.sub: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_int_and(mutable state: Stage1XrtSyncState, handle: integer, mask: integer, order: integer = 4) -> Result<integer, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_int, "sync.atomic_integer.and") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            let previous = obj.int_value
            obj.int_value = previous & mask
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: previous)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_integer.and: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_int_or(mutable state: Stage1XrtSyncState, handle: integer, mask: integer, order: integer = 4) -> Result<integer, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_int, "sync.atomic_integer.or") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            let previous = obj.int_value
            obj.int_value = previous | mask
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: previous)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_integer.or: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_int_xor(mutable state: Stage1XrtSyncState, handle: integer, mask: integer, order: integer = 4) -> Result<integer, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_int, "sync.atomic_integer.xor") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            let previous = obj.int_value
            obj.int_value = previous ^ mask
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: previous)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_integer.xor: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_int_swap(mutable state: Stage1XrtSyncState, handle: integer, value: integer, order: integer = 4) -> Result<integer, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_int, "sync.atomic_integer.swap") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            let previous = obj.int_value
            obj.int_value = value
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: previous)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_integer.swap: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_int_compare_exchange(mutable state: Stage1XrtSyncState, handle: integer, expected: integer, desired: integer, order: integer = 4) -> Result<Stage1XrtSyncCompareExchange, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_int, "sync.atomic_integer.compare_exchange") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            let previous = obj.int_value
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            if previous == expected then {
                obj.int_value = desired
                return Result.ok(value: Stage1XrtSyncCompareExchange(swapped: true, actual: desired))
            }
            return Result.ok(value: Stage1XrtSyncCompareExchange(swapped: false, actual: previous))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_integer.compare_exchange: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_bool_load(mutable state: Stage1XrtSyncState, handle: integer, order: integer = 4) -> Result<boolean, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_bool, "sync.atomic_boolean.load") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: obj.bool_value)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_boolean.load: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_bool_store(mutable state: Stage1XrtSyncState, handle: integer, value: boolean, order: integer = 4) -> Result<unit, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_bool, "sync.atomic_boolean.store") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            obj.bool_value = value
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_boolean.store: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_bool_swap(mutable state: Stage1XrtSyncState, handle: integer, value: boolean, order: integer = 4) -> Result<boolean, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_bool, "sync.atomic_boolean.swap") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            let previous = obj.bool_value
            obj.bool_value = value
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            return Result.ok(value: previous)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_boolean.swap: invalid atomic handle"))
}

function stage1_xrt_sync_atomic_bool_compare_exchange(mutable state: Stage1XrtSyncState, handle: integer, expected: boolean, desired: boolean, order: integer = 4) -> Result<Stage1XrtSyncBoolCompareExchange, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    when stage1_xrt_sync_internal_require_atomic(state, handle, Stage1XrtSyncKind.kind_atomic_bool, "sync.atomic_boolean.compare_exchange") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            let previous = obj.bool_value
            state.atomic_ops = stage1_xrt_sync_internal_sat_inc(state.atomic_ops)
            if previous == expected then {
                obj.bool_value = desired
                return Result.ok(value: Stage1XrtSyncBoolCompareExchange(swapped: true, actual: desired))
            }
            return Result.ok(value: Stage1XrtSyncBoolCompareExchange(swapped: false, actual: previous))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("sync.atomic_boolean.compare_exchange: invalid atomic handle"))
}

function stage1_xrt_sync_fence(mutable state: Stage1XrtSyncState, order: integer = 4) -> Result<unit, Stage1XrtSyncError> {
    if not stage1_xrt_sync_internal_order_valid(order) then {
        return Result.error(problem: stage1_xrt_sync_internal_bad_order())
    }
    state.fences = stage1_xrt_sync_internal_sat_inc(state.fences)
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- semaphore (model-only)

function stage1_xrt_sync_semaphore_new(mutable state: Stage1XrtSyncState, initial: integer) -> Result<integer, Stage1XrtSyncError> {
    if initial < 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_input("semaphore.new: initial count must not be negative"))
    }
    when stage1_xrt_sync_internal_alloc_object(state, Stage1XrtSyncKind.kind_semaphore, "semaphore.new") is {
        Result.ok(value: handle) => {
            let mutable obj = state.objects[handle - 1]
            obj.sem_count = initial
            return Result.ok(value: handle)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_range("semaphore.new: too many synchronization objects"))
}

function stage1_xrt_sync_semaphore_acquire(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_semaphore, "semaphore.acquire", "semaphore") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.sem_count > 0 then {
                obj.sem_count = obj.sem_count - 1
                state.semaphore_acquires = stage1_xrt_sync_internal_sat_inc(state.semaphore_acquires)
                return Result.ok(value: ())
            }
            obj.contention_count = stage1_xrt_sync_internal_sat_inc(obj.contention_count)
            state.semaphore_would_block = stage1_xrt_sync_internal_sat_inc(state.semaphore_would_block)
            return Result.error(problem: stage1_xrt_sync_internal_err_block(
                "semaphore.acquire: would block (no permits available)"))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("semaphore.acquire: invalid semaphore handle"))
}

function stage1_xrt_sync_semaphore_try_acquire(mutable state: Stage1XrtSyncState, handle: integer) -> Result<boolean, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_semaphore, "semaphore.try_acquire", "semaphore") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.sem_count > 0 then {
                obj.sem_count = obj.sem_count - 1
                state.semaphore_acquires = stage1_xrt_sync_internal_sat_inc(state.semaphore_acquires)
                return Result.ok(value: true)
            }
            obj.contention_count = stage1_xrt_sync_internal_sat_inc(obj.contention_count)
            state.semaphore_would_block = stage1_xrt_sync_internal_sat_inc(state.semaphore_would_block)
            return Result.ok(value: false)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("semaphore.try_acquire: invalid semaphore handle"))
}

function stage1_xrt_sync_semaphore_release(mutable state: Stage1XrtSyncState, handle: integer, count: integer = 1) -> Result<integer, Stage1XrtSyncError> {
    if count <= 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_input("semaphore.release: count must be positive"))
    }
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_semaphore, "semaphore.release", "semaphore") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.sem_count > STAGE1_XRT_SYNC_INT64_MAX - count then {
                return Result.error(problem: stage1_xrt_sync_internal_err_range("semaphore.release: count overflow"))
            }
            obj.sem_count = obj.sem_count + count
            state.semaphore_releases = stage1_xrt_sync_internal_sat_inc(state.semaphore_releases)
            return Result.ok(value: obj.sem_count)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("semaphore.release: invalid semaphore handle"))
}

function stage1_xrt_sync_semaphore_wait_timeout(mutable state: Stage1XrtSyncState, handle: integer, timeout_ns: integer) -> Result<boolean, Stage1XrtSyncError> {
    if timeout_ns < 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_input("semaphore.wait_timeout: timeout must not be negative"))
    }
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_semaphore, "semaphore.wait_timeout", "semaphore") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            if obj.sem_count > 0 then {
                obj.sem_count = obj.sem_count - 1
                state.semaphore_acquires = stage1_xrt_sync_internal_sat_inc(state.semaphore_acquires)
                return Result.ok(value: true)
            }
            obj.contention_count = stage1_xrt_sync_internal_sat_inc(obj.contention_count)
            state.semaphore_would_block = stage1_xrt_sync_internal_sat_inc(state.semaphore_would_block)
            return Result.ok(value: false)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("semaphore.wait_timeout: invalid semaphore handle"))
}

function stage1_xrt_sync_semaphore_count(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_semaphore, "semaphore.count", "semaphore") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].sem_count) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("semaphore.count: invalid semaphore handle"))
}

// ---------------------------------------------------------------- barrier (model-only)

function stage1_xrt_sync_barrier_new(mutable state: Stage1XrtSyncState, threshold: integer) -> Result<integer, Stage1XrtSyncError> {
    if threshold <= 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_input("barrier.new: threshold must be positive"))
    }
    when stage1_xrt_sync_internal_alloc_object(state, Stage1XrtSyncKind.kind_barrier, "barrier.new") is {
        Result.ok(value: handle) => {
            let mutable obj = state.objects[handle - 1]
            obj.barrier_threshold = threshold
            return Result.ok(value: handle)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_range("barrier.new: too many synchronization objects"))
}

function stage1_xrt_sync_barrier_wait(mutable state: Stage1XrtSyncState, handle: integer) -> Result<Stage1XrtSyncBarrierWait, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_barrier, "barrier.wait", "barrier") is {
        Result.ok(value: index) => {
            let mutable obj = state.objects[index]
            obj.op_count = stage1_xrt_sync_internal_sat_inc(obj.op_count)
            state.barrier_waits = stage1_xrt_sync_internal_sat_inc(state.barrier_waits)
            obj.barrier_arrived = obj.barrier_arrived + 1
            if obj.barrier_arrived >= obj.barrier_threshold then {
                obj.barrier_arrived = 0
                obj.barrier_generation = stage1_xrt_sync_internal_sat_inc(obj.barrier_generation)
                state.barrier_advances = stage1_xrt_sync_internal_sat_inc(state.barrier_advances)
                return Result.ok(value: Stage1XrtSyncBarrierWait(
                    leader: true,
                    completed: true,
                    generation: obj.barrier_generation,
                    arrived: 0))
            }
            return Result.ok(value: Stage1XrtSyncBarrierWait(
                leader: false,
                completed: false,
                generation: obj.barrier_generation,
                arrived: obj.barrier_arrived))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("barrier.wait: invalid barrier handle"))
}

function stage1_xrt_sync_barrier_arrived(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_barrier, "barrier.arrived", "barrier") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].barrier_arrived) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("barrier.arrived: invalid barrier handle"))
}

function stage1_xrt_sync_barrier_generation(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_barrier, "barrier.generation", "barrier") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].barrier_generation) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("barrier.generation: invalid barrier handle"))
}

function stage1_xrt_sync_barrier_threshold(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    when stage1_xrt_sync_internal_require_object(state, handle, Stage1XrtSyncKind.kind_barrier, "barrier.threshold", "barrier") is {
        Result.ok(value: index) => { return Result.ok(value: state.objects[index].barrier_threshold) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("barrier.threshold: invalid barrier handle"))
}

// ---------------------------------------------------------------- threads

function stage1_xrt_sync_thread_spawn(mutable state: Stage1XrtSyncState, action: function(Stage1XrtSyncState) -> integer) -> Result<integer, Stage1XrtSyncError> {
    return stage1_xrt_sync_internal_alloc_thread(state, action, 0)
}

function stage1_xrt_sync_thread_spawn_with_stack(mutable state: Stage1XrtSyncState, action: function(Stage1XrtSyncState) -> integer, stack_size: integer) -> Result<integer, Stage1XrtSyncError> {
    let mutable stack = stack_size
    if stack < 0 then {
        stack = 0
    }
    return stage1_xrt_sync_internal_alloc_thread(state, action, stack)
}

function stage1_xrt_sync_internal_execute_thread(mutable state: Stage1XrtSyncState, index: integer) -> integer {
    let mutable th = state.threads[index]
    let saved_thread = state.current_thread
    let action = th.action
    th.state = Stage1XrtSyncThreadState.thread_running
    state.current_thread = th.thread_id
    let value = action(state)
    th.state = Stage1XrtSyncThreadState.thread_finished
    th.has_result = true
    th.result = value
    th.action = function(state: Stage1XrtSyncState) -> integer { return 0 }
    state.thread_runs = stage1_xrt_sync_internal_sat_inc(state.thread_runs)
    if saved_thread != th.thread_id and stage1_xrt_sync_internal_thread_id_live(state, saved_thread) then {
        state.current_thread = saved_thread
    } else {
        state.current_thread = STAGE1_XRT_SYNC_MAIN_THREAD_ID
    }
    if th.detached then {
        state.threads[index] = stage1_xrt_sync_internal_empty_thread()
    }
    return value
}

function stage1_xrt_sync_thread_run(mutable state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    if handle < 1 or handle > STAGE1_XRT_SYNC_MAX_THREADS then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.run: invalid thread handle"))
    }
    let index = handle - 1
    if index >= state.threads.length() or not state.threads[index].used then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.run: invalid or already joined thread handle"))
    }
    let th = state.threads[index]
    when th.state is {
        Stage1XrtSyncThreadState.thread_running => {
            return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.run: thread is already running"))
        }
        Stage1XrtSyncThreadState.thread_finished => {
            return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.run: thread has already finished"))
        }
        Stage1XrtSyncThreadState.thread_ready => { }
    }
    let value = stage1_xrt_sync_internal_execute_thread(state, index)
    return Result.ok(value: value)
}

function stage1_xrt_sync_thread_join(mutable state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    if handle < 1 or handle > STAGE1_XRT_SYNC_MAX_THREADS then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.join: invalid thread handle"))
    }
    let index = handle - 1
    if index >= state.threads.length() or not state.threads[index].used then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.join: invalid or already joined thread handle"))
    }
    let th = state.threads[index]
    if th.detached then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.join: thread was detached"))
    }
    let mutable result = 0
    when th.state is {
        Stage1XrtSyncThreadState.thread_running => {
            if state.current_thread == th.thread_id then {
                return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.join: cannot join the current thread"))
            }
            return Result.error(problem: stage1_xrt_sync_internal_err_block("thread.join: would block (thread is still running)"))
        }
        Stage1XrtSyncThreadState.thread_finished => { result = th.result }
        Stage1XrtSyncThreadState.thread_ready => {
            result = stage1_xrt_sync_internal_execute_thread(state, index)
        }
    }
    state.threads[index] = stage1_xrt_sync_internal_empty_thread()
    state.thread_joins = stage1_xrt_sync_internal_sat_inc(state.thread_joins)
    return Result.ok(value: result)
}

function stage1_xrt_sync_thread_is_finished(state: Stage1XrtSyncState, handle: integer) -> boolean {
    if handle < 1 or handle > STAGE1_XRT_SYNC_MAX_THREADS then {
        return true
    }
    let index = handle - 1
    if index >= state.threads.length() then {
        return true
    }
    if not state.threads[index].used then {
        return true
    }
    when state.threads[index].state is {
        Stage1XrtSyncThreadState.thread_finished => { return true }
        Stage1XrtSyncThreadState.thread_ready => { return false }
        Stage1XrtSyncThreadState.thread_running => { return false }
    }
    return true
}

function stage1_xrt_sync_thread_detach(mutable state: Stage1XrtSyncState, handle: integer) -> Result<unit, Stage1XrtSyncError> {
    if handle < 1 or handle > STAGE1_XRT_SYNC_MAX_THREADS then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.detach: invalid thread handle"))
    }
    let index = handle - 1
    if index >= state.threads.length() or not state.threads[index].used or state.threads[index].detached then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.detach: invalid or already detached thread handle"))
    }
    let mutable th = state.threads[index]
    th.detached = true
    state.thread_detaches = stage1_xrt_sync_internal_sat_inc(state.thread_detaches)
    when th.state is {
        Stage1XrtSyncThreadState.thread_finished => {
            state.threads[index] = stage1_xrt_sync_internal_empty_thread()
        }
        Stage1XrtSyncThreadState.thread_ready => { }
        Stage1XrtSyncThreadState.thread_running => { }
    }
    return Result.ok(value: ())
}

function stage1_xrt_sync_thread_yield(mutable state: Stage1XrtSyncState) {
    state.thread_yields = stage1_xrt_sync_internal_sat_inc(state.thread_yields)
}

function stage1_xrt_sync_thread_current_id(state: Stage1XrtSyncState) -> integer {
    return state.current_thread
}

function stage1_xrt_sync_thread_available_parallelism(state: Stage1XrtSyncState) -> integer {
    return state.parallelism
}

function stage1_xrt_sync_thread_set_parallelism(mutable state: Stage1XrtSyncState, count: integer) -> Result<unit, Stage1XrtSyncError> {
    if count < 1 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_input("thread.available_parallelism: count must be at least 1"))
    }
    if count > STAGE1_XRT_SYNC_MAX_PARALLELISM then {
        return Result.error(problem: stage1_xrt_sync_internal_err_range(
            "thread.available_parallelism: count exceeds model limit " + string(STAGE1_XRT_SYNC_MAX_PARALLELISM)))
    }
    state.parallelism = count
    return Result.ok(value: ())
}

function stage1_xrt_sync_thread_switch(mutable state: Stage1XrtSyncState, thread_id: integer) -> Result<unit, Stage1XrtSyncError> {
    if thread_id == state.current_thread then {
        return Result.ok(value: ())
    }
    if thread_id == STAGE1_XRT_SYNC_MAIN_THREAD_ID then {
        state.current_thread = STAGE1_XRT_SYNC_MAIN_THREAD_ID
        return Result.ok(value: ())
    }
    let mutable index = 0
    while index < state.threads.length() {
        let th = state.threads[index]
        if th.used and th.thread_id == thread_id then {
            when th.state is {
                Stage1XrtSyncThreadState.thread_finished => {
                    return Result.error(problem: stage1_xrt_sync_internal_err_state(
                        "thread.switch: thread " + string(thread_id) + " has finished"))
                }
                Stage1XrtSyncThreadState.thread_ready => {
                    state.current_thread = thread_id
                    return Result.ok(value: ())
                }
                Stage1XrtSyncThreadState.thread_running => {
                    state.current_thread = thread_id
                    return Result.ok(value: ())
                }
            }
        }
        index += 1
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.switch: unknown thread " + string(thread_id)))
}

function stage1_xrt_sync_thread_info(state: Stage1XrtSyncState, handle: integer) -> Result<Stage1XrtSyncThreadInfo, Stage1XrtSyncError> {
    let index = stage1_xrt_sync_internal_thread_index(state, handle)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.info: invalid thread handle"))
    }
    let th = state.threads[index]
    return Result.ok(value: Stage1XrtSyncThreadInfo(
        handle: handle,
        thread_id: th.thread_id,
        state: th.state,
        detached: th.detached,
        stack_size: th.stack_size,
        has_result: th.has_result,
        result: th.result))
}

function stage1_xrt_sync_thread_id_of(state: Stage1XrtSyncState, handle: integer) -> Result<integer, Stage1XrtSyncError> {
    let index = stage1_xrt_sync_internal_thread_index(state, handle)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_err_state("thread.id_of: invalid thread handle"))
    }
    return Result.ok(value: state.threads[index].thread_id)
}

function stage1_xrt_sync_thread_count(state: Stage1XrtSyncState) -> integer {
    let mutable count = 0
    let mutable index = 0
    while index < state.threads.length() {
        if state.threads[index].used then {
            count += 1
        }
        index += 1
    }
    return count
}

function stage1_xrt_sync_thread_slot_count(state: Stage1XrtSyncState) -> integer {
    return state.threads.length()
}

// ---------------------------------------------------------------- channel-change wait

function stage1_xrt_sync_notify_channel_change(mutable state: Stage1XrtSyncState) {
    state.channel_notifications = stage1_xrt_sync_internal_sat_inc(state.channel_notifications)
}

function stage1_xrt_sync_wait_channel_change(mutable state: Stage1XrtSyncState) -> Result<unit, Stage1XrtSyncError> {
    if state.channel_notifications > 0 then {
        state.channel_notifications = state.channel_notifications - 1
        return Result.ok(value: ())
    }
    return Result.error(problem: stage1_xrt_sync_internal_err_block(
        "wait.channel_change: would block (no channel change pending)"))
}

// ---------------------------------------------------------------- stats, snapshot, verify

function stage1_xrt_sync_stats(state: Stage1XrtSyncState) -> Stage1XrtSyncStats {
    return Stage1XrtSyncStats(
        live_objects: stage1_xrt_sync_object_count(state),
        object_slots: state.objects.length(),
        live_threads: stage1_xrt_sync_thread_count(state),
        thread_slots: state.threads.length(),
        allocations: state.allocations,
        destroys: state.destroys,
        contentions: state.contentions,
        mutex_locks: state.mutex_locks,
        mutex_try_locks: state.mutex_try_locks,
        mutex_unlocks: state.mutex_unlocks,
        rwlock_read_locks: state.rwlock_read_locks,
        rwlock_write_locks: state.rwlock_write_locks,
        rwlock_read_unlocks: state.rwlock_read_unlocks,
        rwlock_write_unlocks: state.rwlock_write_unlocks,
        condvar_waits: state.condvar_waits,
        condvar_woken: state.condvar_woken,
        condvar_timed_out: state.condvar_timed_out,
        condvar_would_block: state.condvar_would_block,
        condvar_notify_ones: state.condvar_notify_ones,
        condvar_notify_alls: state.condvar_notify_alls,
        atomic_ops: state.atomic_ops,
        fences: state.fences,
        wait_group_adds: state.wait_group_adds,
        wait_group_dones: state.wait_group_dones,
        wait_group_waits: state.wait_group_waits,
        wait_group_would_block: state.wait_group_would_block,
        once_begins: state.once_begins,
        once_finishes: state.once_finishes,
        semaphore_acquires: state.semaphore_acquires,
        semaphore_releases: state.semaphore_releases,
        semaphore_would_block: state.semaphore_would_block,
        barrier_waits: state.barrier_waits,
        barrier_advances: state.barrier_advances,
        thread_spawns: state.thread_spawns,
        thread_runs: state.thread_runs,
        thread_joins: state.thread_joins,
        thread_detaches: state.thread_detaches,
        thread_yields: state.thread_yields)
}

function stage1_xrt_sync_snapshot_text(state: Stage1XrtSyncState) -> string {
    let mutable out = new_string_builder()
    out.append("S current=")
    out.append(string(state.current_thread))
    out.append(" next_thread=")
    out.append(string(state.next_thread_id))
    out.append(" parallelism=")
    out.append(string(state.parallelism))
    out.append(" channel_notifications=")
    out.append(string(state.channel_notifications))
    out.append("\n")
    let mutable index = 0
    while index < state.objects.length() {
        let obj = state.objects[index]
        if obj.used then {
            out.append("O ")
            out.append(string(index + 1))
            out.append(" ")
            out.append(stage1_xrt_sync_object_kind_name(obj.kind))
            when obj.kind is {
                Stage1XrtSyncKind.kind_mutex => {
                    out.append(" owner=")
                    out.append(string(obj.mutex_owner))
                }
                Stage1XrtSyncKind.kind_rwlock => {
                    out.append(" writer=")
                    out.append(string(obj.rw_writer))
                    out.append(" readers=")
                    out.append(string(stage1_xrt_sync_internal_reader_total(obj)))
                }
                Stage1XrtSyncKind.kind_atomic_int => {
                    out.append(" value=")
                    out.append(string(obj.int_value))
                }
                Stage1XrtSyncKind.kind_atomic_bool => {
                    out.append(" value=")
                    if obj.bool_value then { out.append("1") } else { out.append("0") }
                }
                Stage1XrtSyncKind.kind_wait_group => {
                    out.append(" count=")
                    out.append(string(obj.wg_count))
                }
                Stage1XrtSyncKind.kind_once => {
                    out.append(" state=")
                    out.append(string(obj.once_state))
                    out.append(" owner=")
                    out.append(string(obj.once_owner))
                }
                Stage1XrtSyncKind.kind_condvar => {
                    out.append(" pending=")
                    out.append(string(obj.cond_notify_pending))
                    out.append(" broadcast=")
                    if obj.cond_broadcast_pending then { out.append("1") } else { out.append("0") }
                }
                Stage1XrtSyncKind.kind_semaphore => {
                    out.append(" count=")
                    out.append(string(obj.sem_count))
                }
                Stage1XrtSyncKind.kind_barrier => {
                    out.append(" threshold=")
                    out.append(string(obj.barrier_threshold))
                    out.append(" arrived=")
                    out.append(string(obj.barrier_arrived))
                    out.append(" generation=")
                    out.append(string(obj.barrier_generation))
                }
            }
            out.append(" ops=")
            out.append(string(obj.op_count))
            out.append(" contentions=")
            out.append(string(obj.contention_count))
            out.append("\n")
        }
        index += 1
    }
    let mutable thread_index = 0
    while thread_index < state.threads.length() {
        let th = state.threads[thread_index]
        if th.used then {
            out.append("T ")
            out.append(string(thread_index + 1))
            out.append(" id=")
            out.append(string(th.thread_id))
            out.append(" state=")
            out.append(stage1_xrt_sync_thread_state_name(th.state))
            out.append(" detached=")
            if th.detached then { out.append("1") } else { out.append("0") }
            out.append(" stack=")
            out.append(string(th.stack_size))
            out.append(" has_result=")
            if th.has_result then { out.append("1") } else { out.append("0") }
            out.append(" result=")
            out.append(string(th.result))
            out.append("\n")
        }
        thread_index += 1
    }
    out.append("C allocations=")
    out.append(string(state.allocations))
    out.append(" destroys=")
    out.append(string(state.destroys))
    out.append(" contentions=")
    out.append(string(state.contentions))
    out.append(" mutex_locks=")
    out.append(string(state.mutex_locks))
    out.append(" mutex_try_locks=")
    out.append(string(state.mutex_try_locks))
    out.append(" mutex_unlocks=")
    out.append(string(state.mutex_unlocks))
    out.append(" rwlock_read_locks=")
    out.append(string(state.rwlock_read_locks))
    out.append(" rwlock_write_locks=")
    out.append(string(state.rwlock_write_locks))
    out.append(" rwlock_read_unlocks=")
    out.append(string(state.rwlock_read_unlocks))
    out.append(" rwlock_write_unlocks=")
    out.append(string(state.rwlock_write_unlocks))
    out.append(" condvar_waits=")
    out.append(string(state.condvar_waits))
    out.append(" condvar_woken=")
    out.append(string(state.condvar_woken))
    out.append(" condvar_timed_out=")
    out.append(string(state.condvar_timed_out))
    out.append(" condvar_would_block=")
    out.append(string(state.condvar_would_block))
    out.append(" condvar_notify_ones=")
    out.append(string(state.condvar_notify_ones))
    out.append(" condvar_notify_alls=")
    out.append(string(state.condvar_notify_alls))
    out.append(" atomic_ops=")
    out.append(string(state.atomic_ops))
    out.append(" fences=")
    out.append(string(state.fences))
    out.append(" wait_group_adds=")
    out.append(string(state.wait_group_adds))
    out.append(" wait_group_dones=")
    out.append(string(state.wait_group_dones))
    out.append(" wait_group_waits=")
    out.append(string(state.wait_group_waits))
    out.append(" wait_group_would_block=")
    out.append(string(state.wait_group_would_block))
    out.append(" once_begins=")
    out.append(string(state.once_begins))
    out.append(" once_finishes=")
    out.append(string(state.once_finishes))
    out.append(" semaphore_acquires=")
    out.append(string(state.semaphore_acquires))
    out.append(" semaphore_releases=")
    out.append(string(state.semaphore_releases))
    out.append(" semaphore_would_block=")
    out.append(string(state.semaphore_would_block))
    out.append(" barrier_waits=")
    out.append(string(state.barrier_waits))
    out.append(" barrier_advances=")
    out.append(string(state.barrier_advances))
    out.append(" thread_spawns=")
    out.append(string(state.thread_spawns))
    out.append(" thread_runs=")
    out.append(string(state.thread_runs))
    out.append(" thread_joins=")
    out.append(string(state.thread_joins))
    out.append(" thread_detaches=")
    out.append(string(state.thread_detaches))
    out.append(" thread_yields=")
    out.append(string(state.thread_yields))
    out.append("\n")
    return out.to_string()
}

function stage1_xrt_sync_snapshot_fingerprint(state: Stage1XrtSyncState) -> integer {
    return stage1_xrt.fnv1a64_string(stage1_xrt_sync_snapshot_text(state))
}

function stage1_xrt_sync_verify(state: Stage1XrtSyncState) -> Result<unit, Stage1XrtSyncError> {
    if state.objects.length() > STAGE1_XRT_SYNC_MAX_OBJECTS then {
        return Result.error(problem: stage1_xrt_sync_internal_verify_fail("object slot count exceeds MAX_OBJECTS"))
    }
    if state.threads.length() > STAGE1_XRT_SYNC_MAX_THREADS then {
        return Result.error(problem: stage1_xrt_sync_internal_verify_fail("thread slot count exceeds MAX_THREADS"))
    }
    if state.parallelism < 1 or state.parallelism > STAGE1_XRT_SYNC_MAX_PARALLELISM then {
        return Result.error(problem: stage1_xrt_sync_internal_verify_fail("parallelism is out of range"))
    }
    if state.next_thread_id < STAGE1_XRT_SYNC_FIRST_THREAD_ID then {
        return Result.error(problem: stage1_xrt_sync_internal_verify_fail("next_thread_id is below FIRST_THREAD_ID"))
    }
    if state.channel_notifications < 0 then {
        return Result.error(problem: stage1_xrt_sync_internal_verify_fail("channel_notifications is negative"))
    }

    // Counters must be non-negative.
    let mutable counters: [integer] = []
    counters.push(state.allocations)
    counters.push(state.destroys)
    counters.push(state.contentions)
    counters.push(state.mutex_locks)
    counters.push(state.mutex_try_locks)
    counters.push(state.mutex_unlocks)
    counters.push(state.rwlock_read_locks)
    counters.push(state.rwlock_write_locks)
    counters.push(state.rwlock_read_unlocks)
    counters.push(state.rwlock_write_unlocks)
    counters.push(state.condvar_waits)
    counters.push(state.condvar_woken)
    counters.push(state.condvar_timed_out)
    counters.push(state.condvar_would_block)
    counters.push(state.condvar_notify_ones)
    counters.push(state.condvar_notify_alls)
    counters.push(state.atomic_ops)
    counters.push(state.fences)
    counters.push(state.wait_group_adds)
    counters.push(state.wait_group_dones)
    counters.push(state.wait_group_waits)
    counters.push(state.wait_group_would_block)
    counters.push(state.once_begins)
    counters.push(state.once_finishes)
    counters.push(state.semaphore_acquires)
    counters.push(state.semaphore_releases)
    counters.push(state.semaphore_would_block)
    counters.push(state.barrier_waits)
    counters.push(state.barrier_advances)
    counters.push(state.thread_spawns)
    counters.push(state.thread_runs)
    counters.push(state.thread_joins)
    counters.push(state.thread_detaches)
    counters.push(state.thread_yields)
    let mutable counter_index = 0
    while counter_index < counters.length() {
        if counters[counter_index] < 0 then {
            return Result.error(problem: stage1_xrt_sync_internal_verify_fail(
                "negative counter at index " + string(counter_index)))
        }
        counter_index += 1
    }

    // Object slot invariants.
    let mutable object_index = 0
    while object_index < state.objects.length() {
        let obj = state.objects[object_index]
        let label = "object " + string(object_index + 1)
        if obj.used then {
            if obj.op_count < 0 or obj.contention_count < 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " has a negative counter"))
            }
            when obj.kind is {
                Stage1XrtSyncKind.kind_mutex => {
                    if obj.mutex_owner < 0 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " mutex owner is negative"))
                    }
                }
                Stage1XrtSyncKind.kind_rwlock => {
                    if obj.rw_writer < 0 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " rwlock writer is negative"))
                    }
                    if obj.rw_writer != 0 and obj.rw_readers.length() > 0 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " rwlock is both write-locked and read-locked"))
                    }
                    let mutable reader_index = 0
                    while reader_index < obj.rw_readers.length() {
                        let reader = obj.rw_readers[reader_index]
                        if reader.thread_id < 1 or reader.count <= 0 then {
                            return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " has an invalid rwlock reader entry"))
                        }
                        let mutable other_index = reader_index + 1
                        while other_index < obj.rw_readers.length() {
                            if obj.rw_readers[other_index].thread_id == reader.thread_id then {
                                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " has duplicate rwlock reader threads"))
                            }
                            other_index += 1
                        }
                        reader_index += 1
                    }
                }
                Stage1XrtSyncKind.kind_atomic_int => { }
                Stage1XrtSyncKind.kind_atomic_bool => { }
                Stage1XrtSyncKind.kind_wait_group => {
                    if obj.wg_count < 0 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " wait group count is negative"))
                    }
                }
                Stage1XrtSyncKind.kind_once => {
                    if obj.once_state < STAGE1_XRT_SYNC_ONCE_NOT_STARTED or obj.once_state > STAGE1_XRT_SYNC_ONCE_FINISHED then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " once state is out of range"))
                    }
                    if obj.once_owner < 0 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " once owner is negative"))
                    }
                    if obj.once_state == STAGE1_XRT_SYNC_ONCE_RUNNING and obj.once_owner < 1 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " running once has no owner"))
                    }
                    if obj.once_state != STAGE1_XRT_SYNC_ONCE_RUNNING and obj.once_owner != 0 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " idle once still has an owner"))
                    }
                }
                Stage1XrtSyncKind.kind_condvar => {
                    if obj.cond_notify_pending < 0 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " condvar pending count is negative"))
                    }
                }
                Stage1XrtSyncKind.kind_semaphore => {
                    if obj.sem_count < 0 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " semaphore count is negative"))
                    }
                }
                Stage1XrtSyncKind.kind_barrier => {
                    if obj.barrier_threshold < 1 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " barrier threshold must be positive"))
                    }
                    if obj.barrier_arrived < 0 or obj.barrier_arrived >= obj.barrier_threshold then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " barrier arrived is out of range"))
                    }
                    if obj.barrier_generation < 0 then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " barrier generation is negative"))
                    }
                }
            }
        } else {
            if obj.mutex_owner != 0 or obj.rw_writer != 0 or obj.rw_readers.length() != 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " unused slot retains lock state"))
            }
            if obj.int_value != 0 or obj.bool_value then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " unused slot retains an atomic value"))
            }
            if obj.cond_notify_pending != 0 or obj.cond_broadcast_pending then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " unused slot retains condvar state"))
            }
            if obj.wg_count != 0 or obj.once_state != 0 or obj.once_owner != 0 or obj.sem_count != 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " unused slot retains wait-group/once/semaphore state"))
            }
            if obj.barrier_threshold != 0 or obj.barrier_arrived != 0 or obj.barrier_generation != 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " unused slot retains barrier state"))
            }
            if obj.op_count != 0 or obj.contention_count != 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " unused slot retains counters"))
            }
        }
        object_index += 1
    }

    // Thread slot invariants.
    let mutable thread_index = 0
    while thread_index < state.threads.length() {
        let th = state.threads[thread_index]
        let label = "thread " + string(thread_index + 1)
        if th.used then {
            if th.thread_id < STAGE1_XRT_SYNC_FIRST_THREAD_ID then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " id is below FIRST_THREAD_ID"))
            }
            if th.thread_id >= state.next_thread_id then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " id is not below next_thread_id"))
            }
            if th.stack_size < 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " stack size is negative"))
            }
            let mutable other_index = thread_index + 1
            while other_index < state.threads.length() {
                if state.threads[other_index].used and state.threads[other_index].thread_id == th.thread_id then {
                    return Result.error(problem: stage1_xrt_sync_internal_verify_fail("duplicate live thread id"))
                }
                other_index += 1
            }
            when th.state is {
                Stage1XrtSyncThreadState.thread_ready => {
                    if th.has_result then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " ready thread has a result"))
                    }
                }
                Stage1XrtSyncThreadState.thread_running => {
                    if th.has_result then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " running thread has a result"))
                    }
                }
                Stage1XrtSyncThreadState.thread_finished => {
                    if not th.has_result then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " finished thread has no result"))
                    }
                    if th.detached then {
                        return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " detached finished slot was not released"))
                    }
                }
            }
        } else {
            if th.thread_id != 0 or th.detached or th.has_result or th.result != 0 or th.stack_size != 0 then {
                return Result.error(problem: stage1_xrt_sync_internal_verify_fail(label + " unused slot is not clean"))
            }
        }
        thread_index += 1
    }

    // The modeled current thread must be main or a live spawned thread.
    if not stage1_xrt_sync_internal_thread_id_live(state, state.current_thread) then {
        return Result.error(problem: stage1_xrt_sync_internal_verify_fail("current_thread is not a live thread"))
    }
    return Result.ok(value: ())
}
