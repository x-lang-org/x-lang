// X standard library: lock-protected reference and value atomics
// (module atomic_ext)
//
// X values are garbage-collected references without raw pointers; these
// generic containers provide the memory-safe equivalent of Go's
// sync/atomic.Pointer[T] and sync/atomic.Value: an Option<T> cell guarded by
// a native mutex, with Load/Store/Swap/CompareAndSwap semantics.

module atomic_ext

import sync
import errors

record AtomicRef<T> {
    mutex: SyncMutex,
    value: Option<T>,
}

record AtomicValue<T> {
    mutex: SyncMutex,
    value: Option<T>,
}

function atomic_ext_lock(mutex: SyncMutex) {
    let locked = sync.mutex_lock(mutex)
    when locked is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { errors.panic("atomic_ext: lock failed: " + e.message) }
    }
}

function atomic_ext_unlock(mutex: SyncMutex) {
    let unlocked = sync.mutex_unlock(mutex)
    when unlocked is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { errors.panic("atomic_ext: unlock failed: " + e.message) }
    }
}

function atomic_ext_option_equal<T>(left: Option<T>, right: Option<T>) -> boolean {
    when left is {
        Option.some(value: a) => {
            when right is {
                Option.some(value: b) => { return a == b }
                Option.none => { return false }
            }
        }
        Option.none => {
            when right is {
                Option.some(value: ignored) => { return false }
                Option.none => { return true }
            }
        }
    }
}

function atomic_ext_pointer<T>() -> AtomicRef<T> {
    return AtomicRef(mutex: sync.mutex(), value: Option.none)
}

function atomic_ext_pointer_with<T>(initial: T) -> AtomicRef<T> {
    return AtomicRef(mutex: sync.mutex(), value: Option.some(value: initial))
}

function atomic_ext_load<T>(reference: AtomicRef<T>) -> Option<T> {
    atomic_ext_lock(reference.mutex)
    let result = reference.value
    atomic_ext_unlock(reference.mutex)
    return result
}

function atomic_ext_store<T>(mutable reference: AtomicRef<T>, value: Option<T>) {
    atomic_ext_lock(reference.mutex)
    reference.value = value
    atomic_ext_unlock(reference.mutex)
}

function atomic_ext_swap<T>(mutable reference: AtomicRef<T>, desired: Option<T>) -> Option<T> {
    atomic_ext_lock(reference.mutex)
    let previous = reference.value
    reference.value = desired
    atomic_ext_unlock(reference.mutex)
    return previous
}

function atomic_ext_compare_and_swap<T>(mutable reference: AtomicRef<T>, expected: Option<T>, desired: Option<T>) -> boolean {
    atomic_ext_lock(reference.mutex)
    let mutable swapped = false
    if atomic_ext_option_equal(reference.value, expected) then {
        reference.value = desired
        swapped = true
    }
    atomic_ext_unlock(reference.mutex)
    return swapped
}

function atomic_ext_value<T>() -> AtomicValue<T> {
    return AtomicValue(mutex: sync.mutex(), value: Option.none)
}

function atomic_ext_value_with<T>(initial: T) -> AtomicValue<T> {
    return AtomicValue(mutex: sync.mutex(), value: Option.some(value: initial))
}

function atomic_ext_value_load<T>(cell: AtomicValue<T>) -> Option<T> {
    atomic_ext_lock(cell.mutex)
    let result = cell.value
    atomic_ext_unlock(cell.mutex)
    return result
}

function atomic_ext_value_store<T>(mutable cell: AtomicValue<T>, value: Option<T>) {
    atomic_ext_lock(cell.mutex)
    cell.value = value
    atomic_ext_unlock(cell.mutex)
}

function atomic_ext_value_swap<T>(mutable cell: AtomicValue<T>, desired: Option<T>) -> Option<T> {
    atomic_ext_lock(cell.mutex)
    let previous = cell.value
    cell.value = desired
    atomic_ext_unlock(cell.mutex)
    return previous
}

function atomic_ext_value_compare_and_swap<T>(mutable cell: AtomicValue<T>, expected: Option<T>, desired: Option<T>) -> boolean {
    atomic_ext_lock(cell.mutex)
    let mutable swapped = false
    if atomic_ext_option_equal(cell.value, expected) then {
        cell.value = desired
        swapped = true
    }
    atomic_ext_unlock(cell.mutex)
    return swapped
}
