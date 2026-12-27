// X standard library: library-level threads and locking helpers (module threadx)
//
// Wraps the runtime thread handle primitives (_runtime_thread_spawn*,
// _runtime_thread_join, _runtime_thread_is_finished, _runtime_thread_detach),
// condition variables (_runtime_sync_condvar_*) and fence/atomic extras with
// Rust std::thread / sync counterparts: Builder, JoinHandle, Thread, Scope,
// Condvar, LazyLock, OnceLock, Barrier and fence.

module threadx

import errors
import sync
import time
import thread

record ThreadHandle {
    handle: integer,
}

record Thread {
    id: integer,
    name: string,
}

record Builder {
    name: string,
    stack_size: integer,
}

record Scope {
    handles: [ThreadHandle],
}

record Condvar {
    handle: integer,
}

record BarrierWaitResult {
    leader: boolean,
}

record Barrier {
    mutex: SyncMutex,
    cond: Condvar,
    threshold: integer,
    state: [integer],
}

record LazyLock<T> {
    mutex: SyncMutex,
    init: function() -> T,
    cell: [Option<T>],
}

record OnceLock<T> {
    mutex: SyncMutex,
    cell: [Option<T>],
}

function threadx_lock(mutex: SyncMutex) {
    when sync.mutex_lock(mutex) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { errors.panic("threadx: lock failed: " + e.message) }
    }
}

function threadx_unlock(mutex: SyncMutex) {
    when sync.mutex_unlock(mutex) is {
        Result.ok(value: _) => {}
        Result.error(problem: e) => { errors.panic("threadx: unlock failed: " + e.message) }
    }
}

function threadx_spawn<T>(action: function() -> T) -> Result<ThreadHandle, Error> {
    let handle = thread.spawn(action)
    return Result.ok(value: ThreadHandle(handle: handle))
}

function threadx_spawn_with_stack<T>(action: function() -> T, stack_size: integer) -> Result<ThreadHandle, Error> {
    let handle = thread.spawn_with_stack(action, stack_size)
    return Result.ok(value: ThreadHandle(handle: handle))
}

function threadx_join<T>(handle: ThreadHandle) -> Result<T, Error> {
    let (status, payload) = thread.join(handle.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function threadx_join_unit(handle: ThreadHandle) -> Result<unit, Error> {
    let (status, payload) = thread.join(handle.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function threadx_is_finished(handle: ThreadHandle) -> boolean {
    return thread.is_finished(handle.handle)
}

function threadx_detach(handle: ThreadHandle) -> Result<unit, Error> {
    let (status, payload) = thread.detach(handle.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function threadx_yield() {
    thread.yield()
}

function threadx_current_id() -> integer {
    return thread.current_id()
}

function threadx_available_parallelism() -> integer {
    return thread.available_parallelism()
}

function threadx_sleep(duration: Duration) {
    time.sleep(duration)
}

function threadx_park() {
    thread.yield()
}

function threadx_park_timeout(duration: Duration) {
    time.sleep(duration)
}

function threadx_current() -> Thread {
    return Thread(id: thread.current_id(), name: "")
}

function threadx_thread_id(thread: Thread) -> integer {
    return thread.id
}

function threadx_thread_name(thread: Thread) -> Option<string> {
    if thread.name == "" then { return Option.none }
    return Option.some(value: thread.name)
}

function threadx_builder_new() -> Builder {
    return Builder(name: "", stack_size: 0)
}

function threadx_builder_name(builder: Builder, name: string) -> Builder {
    return Builder(name: name, stack_size: builder.stack_size)
}

function threadx_builder_stack_size(builder: Builder, size: integer) -> Builder {
    return Builder(name: builder.name, stack_size: size)
}

function threadx_builder_spawn<T>(builder: Builder, action: function() -> T) -> Result<ThreadHandle, Error> {
    if builder.stack_size > 0 then {
        return threadx_spawn_with_stack(action, builder.stack_size)
    }
    return threadx_spawn(action)
}

function threadx_builder_spawn_unchecked<T>(builder: Builder, action: function() -> T) -> Result<ThreadHandle, Error> {
    return threadx_builder_spawn(builder, action)
}

function threadx_builder_spawn_scoped<T>(builder: Builder, action: function() -> T) -> Result<ThreadHandle, Error> {
    return threadx_builder_spawn(builder, action)
}

function threadx_scope_spawn<T>(scope: Scope, action: function() -> T) -> Result<ThreadHandle, Error> {
    when threadx_spawn(action) is {
        Result.ok(value: handle) => {
            let mutable handles = scope.handles
            handles.push(handle)
            return Result.ok(value: handle)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function threadx_scope(action: function(Scope) -> unit) -> Result<unit, Error> {
    let mutable handles: [ThreadHandle] = []
    let scope = Scope(handles: handles)
    action(scope)
    let mutable failure = Option.none
    let mutable i = 0
    while i < handles.length() {
        when threadx_join_unit(handles[i]) is {
            Result.ok(value: _) => {}
            Result.error(problem: e) => {
                when failure is {
                    Option.none => { failure = Option.some(value: e) }
                    Option.some(value: _) => {}
                }
            }
        }
        i = i + 1
    }
    when failure is {
        Option.some(value: e) => { return Result.error(problem: e) }
        Option.none => { return Result.ok(value: ()) }
    }
}

// ---- condition variables ----

function threadx_condvar_new() -> Condvar {
    return Condvar(handle: _runtime_sync_new_condvar())
}

function threadx_condvar_wait(cond: Condvar, mutex: SyncMutex) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_condvar_wait(cond.handle, mutex.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function threadx_condvar_wait_timeout(cond: Condvar, mutex: SyncMutex, timeout: Duration) -> Result<boolean, Error> {
    let (status, payload) = _runtime_sync_condvar_wait_timeout(cond.handle, mutex.handle, timeout.nanoseconds)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function threadx_condvar_notify_one(cond: Condvar) {
    let (status, payload) = _runtime_sync_condvar_notify_one(cond.handle)
    if status != 0 then { errors.panic("threadx: condvar notify_one failed") }
}

function threadx_condvar_notify_all(cond: Condvar) {
    let (status, payload) = _runtime_sync_condvar_notify_all(cond.handle)
    if status != 0 then { errors.panic("threadx: condvar notify_all failed") }
}

function threadx_condvar_destroy(cond: Condvar) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_destroy(cond.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function threadx_fence(order: MemoryOrder = MemoryOrder.sequential) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_fence(sync.order_code(order))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function threadx_atomic_sub(atom: SyncAtomicInteger, delta: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    let (status, payload) = _runtime_sync_atomic_int_sub(atom.handle, delta, sync.order_code(order))
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: payload)
}

function threadx_atomic_and(atom: SyncAtomicInteger, mask: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    let (status, payload) = _runtime_sync_atomic_int_and(atom.handle, mask, sync.order_code(order))
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: payload)
}

function threadx_atomic_or(atom: SyncAtomicInteger, mask: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    let (status, payload) = _runtime_sync_atomic_int_or(atom.handle, mask, sync.order_code(order))
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: payload)
}

function threadx_atomic_xor(atom: SyncAtomicInteger, mask: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    let (status, payload) = _runtime_sync_atomic_int_xor(atom.handle, mask, sync.order_code(order))
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: payload)
}

// ---- Barrier ----

function threadx_barrier_new(threads: integer) -> Barrier {
    if threads <= 0 then { errors.panic("threadx: barrier size must be positive") }
    let mutable state: [integer] = [0, 0]
    return Barrier(mutex: sync.mutex(), cond: threadx_condvar_new(), threshold: threads, state: state)
}

function threadx_barrier_wait(barrier: Barrier) -> BarrierWaitResult {
    threadx_lock(barrier.mutex)
    let mutable st = barrier.state
    st[0] = st[0] + 1
    let generation = st[1]
    let mutable leader = false
    if st[0] >= barrier.threshold then {
        st[0] = 0
        st[1] = generation + 1
        leader = true
        threadx_condvar_notify_all(barrier.cond)
    } else {
        while st[1] == generation {
            when threadx_condvar_wait(barrier.cond, barrier.mutex) is {
                Result.ok(value: _) => {}
                Result.error(problem: e) => { errors.panic("threadx: barrier wait failed: " + e.message) }
            }
        }
    }
    threadx_unlock(barrier.mutex)
    return BarrierWaitResult(leader: leader)
}

// ---- LazyLock / OnceLock ----

function threadx_lazylock_new<T>(init: function() -> T) -> LazyLock<T> {
    let mutable cell: [Option<T>] = [Option.none]
    return LazyLock(mutex: sync.mutex(), init: init, cell: cell)
}

function threadx_lazylock_force<T>(state: LazyLock<T>) -> T {
    threadx_lock(state.mutex)
    let mutable cell = state.cell
    when cell[0] is {
        Option.some(value: v) => {
            threadx_unlock(state.mutex)
            return v
        }
        Option.none => {
            let f = state.init
            let v = f()
            cell[0] = Option.some(value: v)
            threadx_unlock(state.mutex)
            return v
        }
    }
}

function threadx_lazylock_get<T>(state: LazyLock<T>) -> T {
    return threadx_lazylock_force(state)
}

function threadx_oncelock_new<T>() -> OnceLock<T> {
    let mutable cell: [Option<T>] = [Option.none]
    return OnceLock(mutex: sync.mutex(), cell: cell)
}

function threadx_oncelock_get<T>(state: OnceLock<T>) -> Option<T> {
    return state.cell[0]
}

function threadx_oncelock_set<T>(state: OnceLock<T>, value: T) -> Result<unit, T> {
    threadx_lock(state.mutex)
    let mutable cell = state.cell
    when cell[0] is {
        Option.some(value: old) => {
            threadx_unlock(state.mutex)
            return Result.error(problem: old)
        }
        Option.none => {
            cell[0] = Option.some(value: value)
            threadx_unlock(state.mutex)
            return Result.ok(value: ())
        }
    }
}

function threadx_oncelock_get_or_init<T>(state: OnceLock<T>, init: function() -> T) -> T {
    threadx_lock(state.mutex)
    let mutable cell = state.cell
    when cell[0] is {
        Option.some(value: v) => {
            threadx_unlock(state.mutex)
            return v
        }
        Option.none => {
            let v = init()
            cell[0] = Option.some(value: v)
            threadx_unlock(state.mutex)
            return v
        }
    }
}

function threadx_oncelock_get_or_try_init<T>(state: OnceLock<T>, init: function() -> Result<T, Error>) -> Result<T, Error> {
    threadx_lock(state.mutex)
    let mutable cell = state.cell
    when cell[0] is {
        Option.some(value: v) => {
            threadx_unlock(state.mutex)
            return Result.ok(value: v)
        }
        Option.none => {
            let r = init()
            when r is {
                Result.ok(value: v) => {
                    cell[0] = Option.some(value: v)
                    threadx_unlock(state.mutex)
                    return Result.ok(value: v)
                }
                Result.error(problem: e) => {
                    threadx_unlock(state.mutex)
                    return Result.error(problem: e)
                }
            }
        }
    }
}

function threadx_oncelock_take<T>(state: OnceLock<T>) -> Option<T> {
    threadx_lock(state.mutex)
    let mutable cell = state.cell
    let result = cell[0]
    cell[0] = Option.none
    threadx_unlock(state.mutex)
    return result
}

function threadx_oncelock_into_inner<T>(state: OnceLock<T>) -> Option<T> {
    return threadx_oncelock_take(state)
}

function threadx_oncelock_is_initialized<T>(state: OnceLock<T>) -> boolean {
    when state.cell[0] is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
}

function threadx_oncelock_get_mut<T>(state: OnceLock<T>) -> Option<T> {
    return state.cell[0]
}

function threadx_barrier_is_leader(result: BarrierWaitResult) -> boolean {
    return result.leader
}

function threadx_handle_thread(handle: ThreadHandle) -> Thread {
    return Thread(id: handle.handle, name: "")
}
