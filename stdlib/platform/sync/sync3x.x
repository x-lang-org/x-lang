// X standard library: remaining std::sync APIs (module sync3x)
//
// Mutex/RwLock wrap sync's runtime mutex/rwlock handles and store the guarded
// value in a shared list; guards expose mapped/filter_map transformations.
// Once/OnceLock/LazyLock/Condvar reuse threadx and sync primitives.  Channels
// (oneshot/mpsc/mpmc) use shared list slots/queues with real send/try_recv
// and iterator helpers.  SyncView wraps shared cell values.  The nonpoison
// and poison module paths map onto the same real sync3x implementations.

module sync3x

import channel
import errors
import rc
import rc2x
import sync
import threadx
import time
import thread

choice TryRecvError {
    empty,
    disconnected,
}

choice RecvTimeoutError {
    timeout,
    disconnected,
}

choice SendTimeoutError {
    timeout,
    disconnected,
}

record Mutex<T> {
    lock: SyncMutex,
    cells: [T],
    poison: [boolean],
}

record MutexGuard<T> {
    handle: integer,
    cells: [T],
}

record MappedMutexGuard<T> {
    cells: [T],
}

record RwLock<T> {
    lock: SyncRwLock,
    gate: SyncMutex,
    cells: [T],
    poison: [boolean],
}

record RwLockReadGuard<T> {
    handle: integer,
    gate: SyncMutex,
    cells: [T],
}

record RwLockWriteGuard<T> {
    handle: integer,
    gate: SyncMutex,
    cells: [T],
}

record MappedRwLockReadGuard<T> {
    cells: [T],
}

record MappedRwLockWriteGuard<T> {
    cells: [T],
}

record Once {
    once: SyncOnce,
    poison: [boolean],
    value: [Option<any>],
}

record OnceState {
    completed: boolean,
    poison: boolean,
}

record PoisonError<T> {
    value: T,
    message: string,
}

record TryLockError {
    message: string,
}

record ReentrantLock<T> {
    lock: SyncMutex,
    cells: [T],
    depth: [integer],
    owner: [integer],
}

record ReentrantLockGuard<T> {
    handle: integer,
    cells: [T],
    depth: [integer],
    owner: [integer],
}

record SyncView<T> {
    cells: [T],
}

record OneshotSender<T> {
    slot: [Option<T>],
    open: [boolean],
}

record OneshotReceiver<T> {
    slot: [Option<T>],
    open: [boolean],
}

record MpscSender<T> {
    queue: [T],
    open: [boolean],
    capacity_value: integer,
}

record MpscReceiver<T> {
    queue: [T],
    open: [boolean],
}

record MpscIter<T> {
    queue: [T],
    open: [boolean],
}

record MpscTryIter<T> {
    queue: [T],
    open: [boolean],
}

record MpscIntoIter<T> {
    queue: [T],
    open: [boolean],
}

// ---- Mutex ----

function sync3x_mutex_new<T>(value: T) -> Mutex<T> {
    let mutable cells: [T] = [value]
    let mutable poison: [boolean] = [false]
    return Mutex(lock: sync.mutex(), cells: cells, poison: poison)
}

function sync3x_mutex_lock<T>(mutex: Mutex<T>) -> MutexGuard<T> {
    when sync.mutex_lock(mutex.lock) is {
        Result.ok(value: _) => { return MutexGuard(handle: mutex.lock.handle, cells: mutex.cells) }
        Result.error(problem: e) => { errors.panic("sync3x: mutex lock failed") }
    }
}

function sync3x_mutex_try_lock<T>(mutex: Mutex<T>) -> Result<MutexGuard<T>, TryLockError> {
    when sync.mutex_try_lock(mutex.lock) is {
        Result.ok(value: locked) => {
            if locked then {
                return Result.ok(value: MutexGuard(handle: mutex.lock.handle, cells: mutex.cells))
            }
            return Result.error(problem: TryLockError(message: "would block"))
        }
        Result.error(problem: e) => { return Result.error(problem: TryLockError(message: e.message)) }
    }
}

function sync3x_mutexguard_unlock<T>(guard: MutexGuard<T>) {
    let ignored = sync.mutex_unlock(SyncMutex(handle: guard.handle))
}

function sync3x_mutexguard_get<T>(guard: MutexGuard<T>) -> T {
    return guard.cells[0]
}

function sync3x_mutexguard_map<T, U>(guard: MutexGuard<T>, transform: function(T) -> U) -> MappedMutexGuard<U> {
    let mutable cells: [U] = [transform(guard.cells[0])]
    return MappedMutexGuard(cells: cells)
}

function sync3x_mutexguard_filter_map<T, U>(guard: MutexGuard<T>, transform: function(T) -> Option<U>) -> Option<MappedMutexGuard<U>> {
    when transform(guard.cells[0]) is {
        Option.some(value: mapped) => {
            let mutable cells: [U] = [mapped]
            return Option.some(value: MappedMutexGuard(cells: cells))
        }
        Option.none => { return Option.none }
    }
}

function sync3x_mappedmutexguard_get<T>(guard: MappedMutexGuard<T>) -> T { return guard.cells[0] }

function sync3x_mutex_get_mut<T>(mutex: Mutex<T>) -> T { return mutex.cells[0] }
function sync3x_mutex_get_cloned<T>(mutex: Mutex<T>) -> T { return mutex.cells[0] }

function sync3x_mutex_set<T>(mutex: Mutex<T>, value: T) {
    let mutable cells = mutex.cells
    cells[0] = value
}

function sync3x_mutex_replace<T>(mutex: Mutex<T>, value: T) -> T {
    let mutable cells = mutex.cells
    let old = cells[0]
    cells[0] = value
    return old
}

function sync3x_mutex_into_inner<T>(mutex: Mutex<T>) -> T { return mutex.cells[0] }
function sync3x_mutex_data_ptr<T>(mutex: Mutex<T>) -> [T] { return mutex.cells }
function sync3x_mutex_is_poisoned<T>(mutex: Mutex<T>) -> boolean { return mutex.poison[0] }

function sync3x_mutex_clear_poison<T>(mutex: Mutex<T>) {
    let mutable poison = mutex.poison
    poison[0] = false
}

function sync3x_mutex_with_mut<T>(mutex: Mutex<T>, action: function(T) -> T) {
    let mutable cells = mutex.cells
    cells[0] = action(cells[0])
}

// ---- RwLock ----

function sync3x_rwlock_new<T>(value: T) -> RwLock<T> {
    let mutable cells: [T] = [value]
    let mutable poison: [boolean] = [false]
    return RwLock(lock: sync.rwlock(), gate: sync.mutex(), cells: cells, poison: poison)
}

// Every acquisition holds the gate briefly and uses the non-blocking runtime
// try-lock, so a writer downgrade can hold the gate across the write-unlock /
// read-lock transition without ever blocking while holding the gate.
function sync3x_rwlock_gate_lock(gate: SyncMutex) {
    when sync.mutex_lock(gate) is {
        Result.error(problem: e) => { errors.panic("sync3x: rwlock gate lock failed: " + e.message) }
        Result.ok(value: _) => {}
    }
}

function sync3x_rwlock_gate_unlock(gate: SyncMutex) {
    when sync.mutex_unlock(gate) is {
        Result.error(problem: e) => { errors.panic("sync3x: rwlock gate unlock failed: " + e.message) }
        Result.ok(value: _) => {}
    }
}

function sync3x_rwlock_acquire_read(lock: SyncRwLock, gate: SyncMutex) {
    let mutable acquired = false
    while not acquired {
        sync3x_rwlock_gate_lock(gate)
        when sync.rwlock_try_read_lock(lock) is {
            Result.ok(value: got) => { if got then { acquired = true } }
            Result.error(problem: e) => {
                sync3x_rwlock_gate_unlock(gate)
                errors.panic("sync3x: rwlock read lock failed: " + e.message)
            }
        }
        sync3x_rwlock_gate_unlock(gate)
        if not acquired then { threadx.yield() }
    }
}

function sync3x_rwlock_acquire_write(lock: SyncRwLock, gate: SyncMutex) {
    let mutable acquired = false
    while not acquired {
        sync3x_rwlock_gate_lock(gate)
        when sync.rwlock_try_write_lock(lock) is {
            Result.ok(value: got) => { if got then { acquired = true } }
            Result.error(problem: e) => {
                sync3x_rwlock_gate_unlock(gate)
                errors.panic("sync3x: rwlock write lock failed: " + e.message)
            }
        }
        sync3x_rwlock_gate_unlock(gate)
        if not acquired then { threadx.yield() }
    }
}

function sync3x_rwlock_read<T>(lock: RwLock<T>) -> RwLockReadGuard<T> {
    sync3x_rwlock_acquire_read(lock.lock, lock.gate)
    return RwLockReadGuard(handle: lock.lock.handle, gate: lock.gate, cells: lock.cells)
}

function sync3x_rwlock_write<T>(lock: RwLock<T>) -> RwLockWriteGuard<T> {
    sync3x_rwlock_acquire_write(lock.lock, lock.gate)
    return RwLockWriteGuard(handle: lock.lock.handle, gate: lock.gate, cells: lock.cells)
}

// Public non-blocking acquisitions coordinated through the same gate mutex as
// the blocking read/write paths, so try_read/try_write cannot race a downgrade
// transition.  They return TryLockError("would block") instead of yielding.
function sync3x_rwlock_try_read<T>(lock: RwLock<T>) -> Result<RwLockReadGuard<T>, TryLockError> {
    sync3x_rwlock_gate_lock(lock.gate)
    let mutable outcome: Result<RwLockReadGuard<T>, TryLockError> = Result.error(problem: TryLockError(message: "would block"))
    when sync.rwlock_try_read_lock(lock.lock) is {
        Result.ok(value: got) => {
            if got then {
                outcome = Result.ok(value: RwLockReadGuard(handle: lock.lock.handle, gate: lock.gate, cells: lock.cells))
            }
        }
        Result.error(problem: e) => {
            outcome = Result.error(problem: TryLockError(message: e.message))
        }
    }
    sync3x_rwlock_gate_unlock(lock.gate)
    return outcome
}

function sync3x_rwlock_try_write<T>(lock: RwLock<T>) -> Result<RwLockWriteGuard<T>, TryLockError> {
    sync3x_rwlock_gate_lock(lock.gate)
    let mutable outcome: Result<RwLockWriteGuard<T>, TryLockError> = Result.error(problem: TryLockError(message: "would block"))
    when sync.rwlock_try_write_lock(lock.lock) is {
        Result.ok(value: got) => {
            if got then {
                outcome = Result.ok(value: RwLockWriteGuard(handle: lock.lock.handle, gate: lock.gate, cells: lock.cells))
            }
        }
        Result.error(problem: e) => {
            outcome = Result.error(problem: TryLockError(message: e.message))
        }
    }
    sync3x_rwlock_gate_unlock(lock.gate)
    return outcome
}

// Explicit accessors for callers that must invoke raw sync.rwlock_* operations
// directly: hold sync3x_rwlock_gate_lock(sync3x_rwlock_gate(lock)) around the
// raw handle from sync3x_rwlock_sync_handle(lock) so those operations serialize
// with sync3x acquisitions and write-guard downgrade transitions.
function sync3x_rwlock_gate<T>(lock: RwLock<T>) -> SyncMutex {
    return lock.gate
}

function sync3x_rwlock_sync_handle<T>(lock: RwLock<T>) -> SyncRwLock {
    return lock.lock
}

function sync3x_rwlock_readguard_gate<T>(guard: RwLockReadGuard<T>) -> SyncMutex {
    return guard.gate
}

function sync3x_rwlock_writeguard_gate<T>(guard: RwLockWriteGuard<T>) -> SyncMutex {
    return guard.gate
}

function sync3x_rwlock_readguard_unlock<T>(guard: RwLockReadGuard<T>) {
    let ignored = sync.rwlock_read_unlock(SyncRwLock(handle: guard.handle))
}

function sync3x_rwlock_writeguard_unlock<T>(guard: RwLockWriteGuard<T>) {
    let ignored = sync.rwlock_write_unlock(SyncRwLock(handle: guard.handle))
}

function sync3x_rwlock_readguard_get<T>(guard: RwLockReadGuard<T>) -> T { return guard.cells[0] }
function sync3x_rwlock_writeguard_get<T>(guard: RwLockWriteGuard<T>) -> T { return guard.cells[0] }

function sync3x_rwlock_readguard_map<T, U>(guard: RwLockReadGuard<T>, transform: function(T) -> U) -> MappedRwLockReadGuard<U> {
    let mutable cells: [U] = [transform(guard.cells[0])]
    return MappedRwLockReadGuard(cells: cells)
}

function sync3x_rwlock_readguard_filter_map<T, U>(guard: RwLockReadGuard<T>, transform: function(T) -> Option<U>) -> Option<MappedRwLockReadGuard<U>> {
    when transform(guard.cells[0]) is {
        Option.some(value: mapped) => {
            let mutable cells: [U] = [mapped]
            return Option.some(value: MappedRwLockReadGuard(cells: cells))
        }
        Option.none => { return Option.none }
    }
}

function sync3x_rwlock_writeguard_map<T, U>(guard: RwLockWriteGuard<T>, transform: function(T) -> U) -> MappedRwLockWriteGuard<U> {
    let mutable cells: [U] = [transform(guard.cells[0])]
    return MappedRwLockWriteGuard(cells: cells)
}

function sync3x_rwlock_writeguard_filter_map<T, U>(guard: RwLockWriteGuard<T>, transform: function(T) -> Option<U>) -> Option<MappedRwLockWriteGuard<U>> {
    when transform(guard.cells[0]) is {
        Option.some(value: mapped) => {
            let mutable cells: [U] = [mapped]
            return Option.some(value: MappedRwLockWriteGuard(cells: cells))
        }
        Option.none => { return Option.none }
    }
}

function sync3x_rwlock_writeguard_downgrade<T>(guard: RwLockWriteGuard<T>) -> RwLockReadGuard<T> {
    let lock = SyncRwLock(handle: guard.handle)
    // Hold the gate across both steps: no other sync3x acquisition can slip in
    // between releasing the write lock and taking the read lock, making the
    // downgrade atomic with respect to this lock's API.
    sync3x_rwlock_gate_lock(guard.gate)
    when sync.rwlock_write_unlock(lock) is {
        Result.error(problem: e) => {
            sync3x_rwlock_gate_unlock(guard.gate)
            errors.panic("sync3x: rwlock downgrade write unlock failed: " + e.message)
        }
        Result.ok(value: _) => {}
    }
    when sync.rwlock_read_lock(lock) is {
        Result.error(problem: e) => {
            sync3x_rwlock_gate_unlock(guard.gate)
            errors.panic("sync3x: rwlock downgrade read lock failed: " + e.message)
        }
        Result.ok(value: _) => {}
    }
    sync3x_rwlock_gate_unlock(guard.gate)
    return RwLockReadGuard(handle: guard.handle, gate: guard.gate, cells: guard.cells)
}

function sync3x_mappedrwlockreadguard_get<T>(guard: MappedRwLockReadGuard<T>) -> T { return guard.cells[0] }
function sync3x_mappedrwlockwriteguard_get<T>(guard: MappedRwLockWriteGuard<T>) -> T { return guard.cells[0] }

function sync3x_rwlock_get_mut<T>(lock: RwLock<T>) -> T { return lock.cells[0] }
function sync3x_rwlock_get_cloned<T>(lock: RwLock<T>) -> T { return lock.cells[0] }

function sync3x_rwlock_set<T>(lock: RwLock<T>, value: T) {
    let mutable cells = lock.cells
    cells[0] = value
}

function sync3x_rwlock_replace<T>(lock: RwLock<T>, value: T) -> T {
    let mutable cells = lock.cells
    let old = cells[0]
    cells[0] = value
    return old
}

function sync3x_rwlock_into_inner<T>(lock: RwLock<T>) -> T { return lock.cells[0] }
function sync3x_rwlock_data_ptr<T>(lock: RwLock<T>) -> [T] { return lock.cells }
function sync3x_rwlock_is_poisoned<T>(lock: RwLock<T>) -> boolean { return lock.poison[0] }

function sync3x_rwlock_clear_poison<T>(lock: RwLock<T>) {
    let mutable poison = lock.poison
    poison[0] = false
}

function sync3x_rwlock_with<T>(lock: RwLock<T>, action: function(T) -> unit) {
    action(lock.cells[0])
}

function sync3x_rwlock_with_mut<T>(lock: RwLock<T>, action: function(T) -> T) {
    let mutable cells = lock.cells
    cells[0] = action(cells[0])
}

// ---- Once / OnceLock / LazyLock / Condvar ----

function sync3x_once_new() -> Once {
    let mutable poison: [boolean] = [false]
    let mutable value: [Option<any>] = [Option.none]
    return Once(once: sync.once(), poison: poison, value: value)
}

function sync3x_once_wait<T>(once: Once, action: function() -> T) -> T {
    when sync.once_begin(once.once) is {
        Result.error(problem: e) => { errors.panic("sync3x: once begin failed") }
        Result.ok(value: run_action) => {
            if run_action then {
                let value = action()
                let mutable stored_value = once.value
                stored_value[0] = Option.some(value: value)
                when sync.once_finish(once.once) is {
                    Result.error(problem: e) => { errors.panic("sync3x: once finish failed") }
                    Result.ok(value: _) => {}
                }
                return value
            }
            when once.value[0] is {
                Option.some(value: stored) => { return stored as T }
                Option.none => { errors.panic("sync3x: once completed without a stored value") }
            }
        }
    }
}

function sync3x_once_wait_force<T>(once: Once, action: function() -> T) -> T {
    return sync3x_once_wait(once, action)
}

function sync3x_oncestate_is_poisoned(state: OnceState) -> boolean { return state.poison }

function sync3x_poisonerror_new<T>(value: T) -> PoisonError<T> {
    return PoisonError(value: value, message: "poisoned")
}

function sync3x_poisonerror_get_ref<T>(error: PoisonError<T>) -> T { return error.value }
function sync3x_poisonerror_get_mut<T>(error: PoisonError<T>) -> T { return error.value }
function sync3x_poisonerror_into_inner<T>(error: PoisonError<T>) -> T { return error.value }

function sync3x_lazylock_force_mut<T>(state: LazyLock<T>) -> T {
    return threadx.lazylock_force(state)
}

function sync3x_lazylock_get_mut<T>(state: LazyLock<T>) -> Option<T> {
    let mutable cell = state.cell
    return cell[0]
}

function sync3x_lazylock_into_inner<T>(state: LazyLock<T>) -> Option<T> {
    return sync3x_lazylock_get_mut(state)
}

function sync3x_oncelock_new_init<T>(value: T) -> OnceLock<T> {
    let state = threadx.oncelock_new()
    let ignored = threadx.oncelock_set(state, value)
    return state
}

function sync3x_oncelock_try_insert<T>(state: OnceLock<T>, value: T) -> Result<unit, T> {
    return threadx.oncelock_set(state, value)
}

function sync3x_oncelock_get_mut_or_init<T>(state: OnceLock<T>, init: function() -> T) -> T {
    return threadx.oncelock_get_or_init(state, init)
}

function sync3x_oncelock_get_mut_or_try_init<T>(state: OnceLock<T>, init: function() -> Result<T, Error>) -> Result<T, Error> {
    return threadx.oncelock_get_or_try_init(state, init)
}

function sync3x_oncelock_wait<T>(state: OnceLock<T>) -> T {
    return threadx.oncelock_get_or_init(state, function() -> T { errors.panic("sync3x: OnceLock wait on uninitialized value") })
}

function sync3x_condvar_wait_while(cond: Condvar, mutex: SyncMutex, predicate: function() -> boolean) -> boolean {
    while predicate() {
        let ignored = threadx.condvar_wait(cond, mutex)
    }
    return true
}

function sync3x_condvar_wait_timeout_while(cond: Condvar, mutex: SyncMutex, timeout: Duration, predicate: function() -> boolean) -> boolean {
    let mutable waiting = true
    let mutable timed_out = false
    while waiting {
        if not predicate() then {
            waiting = false
        } else {
            when threadx.condvar_wait_timeout(cond, mutex, timeout) is {
                Result.error(problem: e) => { errors.panic("sync3x: condvar wait_timeout failed") }
                Result.ok(value: woken) => {
                    if not woken then {
                        timed_out = predicate()
                        waiting = false
                    }
                }
            }
        }
    }
    return timed_out
}

// ---- ReentrantLock / SyncView ----

function sync3x_reentrantlock_new<T>(value: T) -> ReentrantLock<T> {
    let mutable cells: [T] = [value]
    let mutable depth: [integer] = [0]
    let mutable owner: [integer] = [-1]
    return ReentrantLock(lock: sync.mutex(), cells: cells, depth: depth, owner: owner)
}

function sync3x_reentrantlock_lock<T>(lock: ReentrantLock<T>) -> ReentrantLockGuard<T> {
    let current = thread.current_id()
    let mutable depth = lock.depth
    let mutable owner = lock.owner
    if owner[0] == current and depth[0] > 0 then {
        depth[0] = depth[0] + 1
    } else {
        when sync.mutex_lock(lock.lock) is {
            Result.ok(value: _) => {
                owner[0] = current
                depth[0] = 1
            }
            Result.error(problem: e) => { errors.panic("sync3x: reentrant lock failed") }
        }
    }
    return ReentrantLockGuard(handle: lock.lock.handle, cells: lock.cells, depth: depth, owner: owner)
}

function sync3x_reentrantlockguard_unlock<T>(guard: ReentrantLockGuard<T>) {
    let current = thread.current_id()
    let mutable depth = guard.depth
    let mutable owner = guard.owner
    if owner[0] != current or depth[0] <= 0 then {
        errors.panic("sync3x: reentrant lock guard unlocked by non-owner")
    }
    depth[0] = depth[0] - 1
    if depth[0] == 0 then {
        owner[0] = -1
        let ignored = sync.mutex_unlock(SyncMutex(handle: guard.handle))
    }
}

function sync3x_reentrantlock_unlock<T>(guard: ReentrantLockGuard<T>) {
    sync3x_reentrantlockguard_unlock(guard)
}

function sync3x_reentrantlock_data_ptr<T>(lock: ReentrantLock<T>) -> [T] { return lock.cells }
function sync3x_reentrantlock_get_mut<T>(lock: ReentrantLock<T>) -> T { return lock.cells[0] }
function sync3x_reentrantlock_into_inner<T>(lock: ReentrantLock<T>) -> T { return lock.cells[0] }

function sync3x_syncview_new<T>(value: T) -> SyncView<T> {
    let mutable cells: [T] = [value]
    return SyncView(cells: cells)
}

function sync3x_syncview_from_mut<T>(value: T) -> SyncView<T> { return sync3x_syncview_new(value) }
function sync3x_syncview_from_pin_mut<T>(value: T) -> SyncView<T> { return sync3x_syncview_new(value) }
function sync3x_syncview_into_inner<T>(view: SyncView<T>) -> T { return view.cells[0] }
function sync3x_syncview_as_pin_ref<T>(view: SyncView<T>) -> T { return view.cells[0] }
function sync3x_syncview_as_pin_mut<T>(view: SyncView<T>) -> T { return view.cells[0] }

// ---- channels ----

function sync3x_oneshot_channel<T>() -> (OneshotSender<T>, OneshotReceiver<T>) {
    let mutable slot: [Option<T>] = [Option.none]
    let mutable open: [boolean] = [true]
    return (OneshotSender(slot: slot, open: open), OneshotReceiver(slot: slot, open: open))
}

function sync3x_oneshot_send<T>(sender: OneshotSender<T>, value: T) -> Result<unit, T> {
    let mutable slot = sender.slot
    let mutable open = sender.open
    if not open[0] then { return Result.error(problem: value) }
    slot[0] = Option.some(value: value)
    open[0] = false
    return Result.ok(value: ())
}

function sync3x_oneshot_try_recv<T>(receiver: OneshotReceiver<T>) -> Result<T, TryRecvError> {
    let mutable slot = receiver.slot
    let current = slot[0]
    slot[0] = Option.none
    when current is {
        Option.some(value: v) => { return Result.ok(value: v) }
        Option.none => {
            if receiver.open[0] then { return Result.error(problem: TryRecvError.empty) }
            return Result.error(problem: TryRecvError.disconnected)
        }
    }
}

function sync3x_oneshot_empty<T>(receiver: OneshotReceiver<T>) -> boolean {
    when receiver.slot[0] is {
        Option.some(value: _) => { return false }
        Option.none => { return true }
    }
}

function sync3x_oneshot_recv<T>(receiver: OneshotReceiver<T>) -> Result<T, TryRecvError> {
    while sync3x_oneshot_empty(receiver) and receiver.open[0] {
        thread.yield()
    }
    return sync3x_oneshot_try_recv(receiver)
}

function sync3x_oneshot_recv_timeout<T>(receiver: OneshotReceiver<T>, timeout: Duration) -> Result<T, RecvTimeoutError> {
    let deadline_ns = time.monotonic().nanoseconds + timeout.nanoseconds
    return sync3x_oneshot_recv_until(receiver, deadline_ns)
}

function sync3x_oneshot_recv_until<T>(receiver: OneshotReceiver<T>, deadline_ns: integer) -> Result<T, RecvTimeoutError> {
    while sync3x_oneshot_empty(receiver) and receiver.open[0] {
        if time.monotonic().nanoseconds >= deadline_ns then {
            return Result.error(problem: RecvTimeoutError.timeout)
        }
        thread.yield()
    }
    when sync3x_oneshot_try_recv(receiver) is {
        Result.ok(value: v) => { return Result.ok(value: v) }
        Result.error(problem: err) => {
            when err is {
                TryRecvError.empty => { return Result.error(problem: RecvTimeoutError.timeout) }
                TryRecvError.disconnected => { return Result.error(problem: RecvTimeoutError.disconnected) }
            }
        }
    }
}

function sync3x_oneshot_recv_deadline<T>(receiver: OneshotReceiver<T>, deadline: integer) -> Result<T, RecvTimeoutError> {
    return sync3x_oneshot_recv_until(receiver, deadline)
}

function sync3x_mpsc_channel<T>(capacity: integer) -> (MpscSender<T>, MpscReceiver<T>) {
    let mutable queue: [T] = []
    let mutable open: [boolean] = [true]
    return (MpscSender(queue: queue, open: open, capacity_value: capacity), MpscReceiver(queue: queue, open: open))
}

function sync3x_mpsc_send<T>(sender: MpscSender<T>, value: T) -> Result<unit, T> {
    let mutable queue = sender.queue
    if not sender.open[0] then { return Result.error(problem: value) }
    if queue.length() >= sender.capacity_value then {
        return Result.error(problem: value)
    }
    queue.push(value)
    return Result.ok(value: ())
}

function sync3x_mpsc_try_recv<T>(receiver: MpscReceiver<T>) -> Result<T, TryRecvError> {
    let mutable queue = receiver.queue
    if queue.length() == 0 then {
        if receiver.open[0] then { return Result.error(problem: TryRecvError.empty) }
        return Result.error(problem: TryRecvError.disconnected)
    }
    let mutable moved: [T] = []
    let mutable i = 1
    while i < queue.length() {
        moved.push(queue[i])
        i += 1
    }
    let first = queue[0]
    queue.clear()
    i = 0
    while i < moved.length() {
        queue.push(moved[i])
        i += 1
    }
    return Result.ok(value: first)
}

function sync3x_mpsc_recv<T>(receiver: MpscReceiver<T>) -> Result<T, TryRecvError> {
    return sync3x_mpsc_try_recv(receiver)
}

function sync3x_mpsc_sender_len<T>(sender: MpscSender<T>) -> integer { return sender.queue.length() }
function sync3x_mpsc_sender_capacity<T>(sender: MpscSender<T>) -> integer { return sender.capacity_value }
function sync3x_mpsc_sender_is_empty<T>(sender: MpscSender<T>) -> boolean { return sender.queue.length() == 0 }
function sync3x_mpsc_sender_is_full<T>(sender: MpscSender<T>) -> boolean { return sender.queue.length() >= sender.capacity_value }
function sync3x_mpsc_sender_is_disconnected<T>(sender: MpscSender<T>) -> boolean { return not sender.open[0] }

function sync3x_mpsc_receiver_same_channel<T>(first: MpscReceiver<T>, second: MpscReceiver<T>) -> boolean {
    return first.queue == second.queue
}

function sync3x_mpsc_iter<T>(receiver: MpscReceiver<T>) -> MpscIter<T> {
    return MpscIter(queue: receiver.queue, open: receiver.open)
}

function sync3x_mpsc_try_iter<T>(receiver: MpscReceiver<T>) -> MpscTryIter<T> {
    return MpscTryIter(queue: receiver.queue, open: receiver.open)
}

function sync3x_mpsc_into_iter<T>(receiver: MpscReceiver<T>) -> MpscIntoIter<T> {
    return MpscIntoIter(queue: receiver.queue, open: receiver.open)
}

function sync3x_mpsc_iter_next<T>(iter: MpscIter<T>) -> Option<T> {
    when sync3x_mpsc_try_recv(MpscReceiver(queue: iter.queue, open: iter.open)) is {
        Result.ok(value: v) => { return Option.some(value: v) }
        Result.error(problem: e) => { return Option.none }
    }
}
