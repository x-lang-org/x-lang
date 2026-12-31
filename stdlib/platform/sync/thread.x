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

// Raw thread handle primitives.  These are the single boundary for the
// runtime's _runtime_thread_* handle family; typed wrappers such as
// threadx.JoinHandle build on them.

function thread_spawn<T>(action: function() -> T) -> integer {
    return _runtime_thread_spawn(action)
}

function thread_spawn_with_stack<T>(action: function() -> T, stack_size: integer) -> integer {
    return _runtime_thread_spawn_with_stack(action, stack_size)
}

function thread_join(handle: integer) -> (integer, any) {
    return _runtime_thread_join(handle)
}

function thread_detach(handle: integer) -> (integer, any) {
    return _runtime_thread_detach(handle)
}

function thread_is_finished(handle: integer) -> boolean {
    return _runtime_thread_is_finished(handle)
}

function thread_sleep(duration: Duration) {
    time.sleep(duration)
}
