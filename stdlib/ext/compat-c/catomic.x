// X standard library: C23 <stdatomic.h> fence and dependency helpers (module
// catomic)
//
// X's atomic objects are sync.SyncAtomicInteger and sync.SyncAtomicBoolean
// (implemented with platform lock-free atomics).  The initialisation, load,
// store, exchange and compare-exchange operations map directly to sync.*;
// this module adds the remaining C23 operations:
//   * catomic_thread_fence(order)   full memory fence (sync/threadx)
//   * catomic_signal_fence(order)   compiler fence (valid stronger barrier)
//   * catomic_is_lock_free(obj)     whether the atomic object is lock-free
//   * catomic_kill_dependency(x)    identity in X's sequentially consistent
//                                   memory model

module catomic

import errors
import sync
import threadx

// All X atomic objects (64-bit integers and booleans) are implemented with
// hardware/OS lock-free primitives, so they are always lock-free.
function catomic_is_lock_free<T>(object: T) -> boolean {
    return true
}

// atomic_thread_fence: establishes an ordering fence with the given memory
// order (all orders execute as a sequentially consistent fence).
function catomic_thread_fence(order: MemoryOrder) -> Result<unit, Error> {
    return threadx.fence(order)
}

// atomic_signal_fence: compiler-only ordering barrier relative to signal
// handlers; X's runtime implements it as a full fence, which is a valid
// stronger ordering.
function catomic_signal_fence(order: MemoryOrder) -> Result<unit, Error> {
    return threadx.fence(order)
}

// kill_dependency: terminates a data dependency chain; X has no dependency
// reordering optimisations, so the value is returned unchanged.
function catomic_kill_dependency<T>(value: T) -> T {
    return value
}
