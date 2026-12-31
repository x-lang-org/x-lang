// X standard library: synchronization and atomic primitives (module sync)
//
// Mutex, RwLock, WaitGroup, Once and atomics are backed by the operating
// system synchronization objects (Win32 critical sections/SRWLOCK/condition
// variables on Windows, pthreads elsewhere).  Atomic memory orders are
// validated by the API; the current runtime implements every order with
// sequentially consistent semantics, which is always a valid stronger order.
// Synchronization objects must be destroyed with the matching destroy
// function when no longer used.  The Once API keeps its explicit begin/finish
// protocol; callback-based wrappers are not part of this module subset.

module sync

import errors

choice MemoryOrder {
    relaxed,
    consume,
    acquire,
    release,
    acquire_release,
    sequential,
}

record SyncMutex {
    handle: integer,
}

record SyncRwLock {
    handle: integer,
}

record SyncAtomicInteger {
    handle: integer,
}

record SyncAtomicBoolean {
    handle: integer,
}

record SyncWaitGroup {
    handle: integer,
}

record SyncOnce {
    handle: integer,
}

record SyncCompareExchange {
    swapped: boolean,
    actual: integer,
}

record SyncBoolCompareExchange {
    swapped: boolean,
    actual: boolean,
}

function sync_order_code(order: MemoryOrder) -> integer {
    when order is {
        MemoryOrder.relaxed => { return 0 }
        // consume is implemented as acquire (a stronger, valid ordering)
        MemoryOrder.consume => { return 1 }
        MemoryOrder.acquire => { return 1 }
        MemoryOrder.release => { return 2 }
        MemoryOrder.acquire_release => { return 3 }
        MemoryOrder.sequential => { return 4 }
    }
}

function sync_mutex() -> SyncMutex {
    return SyncMutex(handle: _runtime_sync_new_mutex())
}

function sync_rwlock() -> SyncRwLock {
    return SyncRwLock(handle: _runtime_sync_new_rwlock())
}

function sync_atomic_integer(initial: integer = 0) -> SyncAtomicInteger {
    return SyncAtomicInteger(handle: _runtime_sync_new_atomic_integer(initial))
}

function sync_atomic_boolean(initial: boolean = false) -> SyncAtomicBoolean {
    return SyncAtomicBoolean(handle: _runtime_sync_new_atomic_boolean(initial))
}

function sync_wait_group() -> SyncWaitGroup {
    return SyncWaitGroup(handle: _runtime_sync_new_wait_group())
}

function sync_once() -> SyncOnce {
    return SyncOnce(handle: _runtime_sync_new_once())
}

function sync_mutex_lock(mutex: SyncMutex) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_mutex_lock(mutex.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_mutex_try_lock(mutex: SyncMutex) -> Result<boolean, Error> {
    let (status, payload) = _runtime_sync_mutex_try_lock(mutex.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function sync_mutex_unlock(mutex: SyncMutex) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_mutex_unlock(mutex.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_rwlock_read_lock(lock: SyncRwLock) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_rwlock_read_lock(lock.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_rwlock_write_lock(lock: SyncRwLock) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_rwlock_write_lock(lock.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_rwlock_try_read_lock(lock: SyncRwLock) -> Result<boolean, Error> {
    let (status, payload) = _runtime_sync_rwlock_try_read_lock(lock.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function sync_rwlock_try_write_lock(lock: SyncRwLock) -> Result<boolean, Error> {
    let (status, payload) = _runtime_sync_rwlock_try_write_lock(lock.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function sync_rwlock_read_unlock(lock: SyncRwLock) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_rwlock_read_unlock(lock.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_rwlock_write_unlock(lock: SyncRwLock) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_rwlock_write_unlock(lock.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_atomic_integer_load(atom: SyncAtomicInteger, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    let (status, payload) = _runtime_sync_atomic_int_load(atom.handle, sync_order_code(order))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function sync_atomic_integer_store(atom: SyncAtomicInteger, value: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<unit, Error> {
    let swapped = sync_atomic_integer_swap(atom, value, order)
    when swapped is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: ())
}

function sync_atomic_integer_add(atom: SyncAtomicInteger, delta: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    let (status, payload) = _runtime_sync_atomic_int_add(atom.handle, delta, sync_order_code(order))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function sync_atomic_integer_swap(atom: SyncAtomicInteger, value: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    let mutable done = false
    let mutable previous = 0
    while not done {
        let loaded = sync_atomic_integer_load(atom, order)
        when loaded is {
            Result.ok(value: current) => {
                let exchanged = sync_atomic_integer_compare_exchange(atom, current, value, order)
                when exchanged is {
                    Result.ok(value: result) => {
                        if result.swapped then {
                            previous = current
                            done = true
                        }
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: previous)
}

function sync_atomic_integer_compare_exchange(atom: SyncAtomicInteger, expected: integer, desired: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<SyncCompareExchange, Error> {
    let (status, payload) = _runtime_sync_atomic_int_compare_exchange(atom.handle, expected, desired, sync_order_code(order))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (swapped, actual) = payload
    return Result.ok(value: SyncCompareExchange(swapped: swapped, actual: actual))
}

function sync_atomic_boolean_load(atom: SyncAtomicBoolean, order: MemoryOrder = MemoryOrder.sequential) -> Result<boolean, Error> {
    let (status, payload) = _runtime_sync_atomic_bool_load(atom.handle, sync_order_code(order))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function sync_atomic_boolean_store(atom: SyncAtomicBoolean, value: boolean, order: MemoryOrder = MemoryOrder.sequential) -> Result<unit, Error> {
    let swapped = sync_atomic_boolean_swap(atom, value, order)
    when swapped is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: ())
}

function sync_atomic_boolean_swap(atom: SyncAtomicBoolean, value: boolean, order: MemoryOrder = MemoryOrder.sequential) -> Result<boolean, Error> {
    let mutable done = false
    let mutable previous = false
    while not done {
        let loaded = sync_atomic_boolean_load(atom, order)
        when loaded is {
            Result.ok(value: current) => {
                let exchanged = sync_atomic_boolean_compare_exchange(atom, current, value, order)
                when exchanged is {
                    Result.ok(value: result) => {
                        if result.swapped then {
                            previous = current
                            done = true
                        }
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: previous)
}

function sync_atomic_boolean_compare_exchange(atom: SyncAtomicBoolean, expected: boolean, desired: boolean, order: MemoryOrder = MemoryOrder.sequential) -> Result<SyncBoolCompareExchange, Error> {
    let (status, payload) = _runtime_sync_atomic_bool_compare_exchange(atom.handle, expected, desired, sync_order_code(order))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    let (swapped, actual) = payload
    return Result.ok(value: SyncBoolCompareExchange(swapped: swapped, actual: actual))
}

function sync_wait_group_add(group: SyncWaitGroup, delta: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_wg_add(group.handle, delta)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_wait_group_done(group: SyncWaitGroup) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_wg_done(group.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_wait_group_wait(group: SyncWaitGroup) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_wg_wait(group.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_once_begin(once: SyncOnce) -> Result<boolean, Error> {
    let (status, payload) = _runtime_sync_once_begin(once.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function sync_once_finish(once: SyncOnce) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_once_finish(once.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_destroy_handle(handle: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_sync_destroy(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function sync_mutex_destroy(mutex: SyncMutex) -> Result<unit, Error> {
    return sync_destroy_handle(mutex.handle)
}

function sync_rwlock_destroy(lock: SyncRwLock) -> Result<unit, Error> {
    return sync_destroy_handle(lock.handle)
}

function sync_atomic_integer_destroy(atom: SyncAtomicInteger) -> Result<unit, Error> {
    return sync_destroy_handle(atom.handle)
}

function sync_atomic_boolean_destroy(atom: SyncAtomicBoolean) -> Result<unit, Error> {
    return sync_destroy_handle(atom.handle)
}

function sync_wait_group_destroy(group: SyncWaitGroup) -> Result<unit, Error> {
    return sync_destroy_handle(group.handle)
}

function sync_once_destroy(once: SyncOnce) -> Result<unit, Error> {
    return sync_destroy_handle(once.handle)
}

function sync_atomic_integer_or(atom: SyncAtomicInteger, mask: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    let mutable done = false
    let mutable previous = 0
    while not done {
        let loaded = sync_atomic_integer_load(atom, order)
        when loaded is {
            Result.ok(value: current) => {
                let exchanged = sync_atomic_integer_compare_exchange(atom, current, current | mask, order)
                when exchanged is {
                    Result.ok(value: result) => {
                        if result.swapped then {
                            previous = current
                            done = true
                        }
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: previous)
}

function sync_atomic_integer_and(atom: SyncAtomicInteger, mask: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    let mutable done = false
    let mutable previous = 0
    while not done {
        let loaded = sync_atomic_integer_load(atom, order)
        when loaded is {
            Result.ok(value: current) => {
                let exchanged = sync_atomic_integer_compare_exchange(atom, current, current & mask, order)
                when exchanged is {
                    Result.ok(value: result) => {
                        if result.swapped then {
                            previous = current
                            done = true
                        }
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: previous)
}

function sync_atomic_integer_xor(atom: SyncAtomicInteger, mask: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    let mutable done = false
    let mutable previous = 0
    while not done {
        let loaded = sync_atomic_integer_load(atom, order)
        when loaded is {
            Result.ok(value: current) => {
                let exchanged = sync_atomic_integer_compare_exchange(atom, current, current ^ mask, order)
                when exchanged is {
                    Result.ok(value: result) => {
                        if result.swapped then {
                            previous = current
                            done = true
                        }
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: previous)
}

function sync_atomic_integer_add_i32(atom: SyncAtomicInteger, delta: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<integer, Error> {
    return sync_atomic_integer_add(atom, delta, order)
}

function sync_atomic_integer_compare_exchange_weak(atom: SyncAtomicInteger, expected: integer, desired: integer, order: MemoryOrder = MemoryOrder.sequential) -> Result<SyncCompareExchange, Error> {
    return sync_atomic_integer_compare_exchange(atom, expected, desired, order)
}
