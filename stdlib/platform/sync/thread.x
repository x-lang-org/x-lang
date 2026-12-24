// X standard library: execution threads and scheduling primitives
// (module thread)
//
// Language-level concurrency is provided by `concurrently` and `Channel<T>`,
// backed by OS threads, a runtime lock that protects the garbage-collected
// heap, and task groups joined when a function returns.  This module exposes
// the scheduling and introspection primitives that map directly to the
// runtime: current thread identity, cooperative yielding (releasing the
// runtime lock), sleeping (through the time module) and available
// parallelism.  A library-level thread.spawn/join handle API is not yet
// exposed.

module thread

import time

function thread_current_id() -> integer {
    return _runtime_thread_current_id()
}

function thread_yield() {
    _runtime_thread_yield()
}

function thread_available_parallelism() -> integer {
    return _runtime_thread_available_parallelism()
}

function thread_sleep(duration: Duration) {
    time.sleep(duration)
}
